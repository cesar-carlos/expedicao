import 'package:get/get.dart';

import '../app/app_error.dart';
import '../app/app_socket_config.dart';
import '../model/expedicao_carrinho_percurso_estagio_model.dart';
import '../model/expedicao_conferencia_item_model.dart';
import '../model/pagination/query_builder.dart';
import '../repository/expedicao_carrinho_percurso/carrinho_percurso_estagio_repository.dart';
import '../repository/expedicao_carrinhos/carrinho_repository.dart';
import '../repository/expedicao_conferencia_item/conferencia_item_repository.dart';
import '../repository/expedicao_conferir/salvamento_conferencia_repository.dart';
import 'cancelamento_service.dart';
import 'conferir_consultas_services.dart';
import 'carrinho_recovery_validation.dart';
import 'socket_mutation_action.dart';

class CarrinhoPercursoEstagioFinalizarService {
  final ExpedicaoCarrinhoPercursoEstagioModel co;
  final bool cancelar;
  final int usuario;
  final String sessao;
  final List<ExpedicaoConferenciaItemModel> itens;

  CarrinhoPercursoEstagioFinalizarService({
    required this.co,
    this.cancelar = false,
    required this.usuario,
    required this.sessao,
    required List<ExpedicaoConferenciaItemModel> itens,
  }) : itens = List.unmodifiable(itens);

  Future<void> execute({
    required Future<void> Function() atualizarTelas,
  }) async {
    final socket = Get.find<AppSocketConfig>();
    // Uma segunda tentativa não deve invalidar a leitura do envio em curso.
    socket.mutationOperation.checkAccess();
    var confirmado = false;
    try {
      await runSocketMutation(() async {
        await CarrinhoRecoveryValidation.assertLatestStage(
          co,
          situacao: 'CONFERINDO',
        );
        await socket.recovery.monitorMutation(() async {
          await SalvamentoConferenciaRepository(socket).executar(
            cancelar: cancelar,
            co: co,
            usuario: usuario,
            sessao: sessao,
            itens: itens,
          );
          confirmado = true;
          try {
            await reconciliar(exigirConfirmacao: true);
            await atualizarTelas();
          } catch (_) {
            socket.recovery.mutationUncertain();
            rethrow;
          }
        }, reconcile: () => reconciliar(exigirConfirmacao: confirmado));
      });
    } catch (_) {
      socket.recovery.invalidate();
      try {
        await socket.recovery.refresh();
      } catch (_) {
        // A recuperação fica pendente. Preserve a causa original.
      }
      rethrow;
    }
  }

  /// Após perda de resposta só são seguros o estado original integral
  /// ou o fechamento integral pelo operador que confirmou esta foto.
  Future<void> reconciliar({required bool exigirConfirmacao}) async {
    Never conflito() => throw AppError(
      '[50092] Operação de conferência divergente no carrinho ${co.codCarrinho}, percurso ${co.codCarrinhoPercurso}/${co.item}. Confira cadastro, estágio, leituras e totais.',
    );
    final atual = (await CarrinhoPercursoEstagioRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', co.codEmpresa)
          .equals('CodCarrinhoPercurso', co.codCarrinhoPercurso)
          .equals('Item', co.item),
    )).singleOrNull;
    if (atual == null ||
        atual.codEmpresa != co.codEmpresa ||
        atual.origem != 'CO' ||
        atual.codOrigem != co.codOrigem ||
        atual.codCarrinhoPercurso != co.codCarrinhoPercurso ||
        atual.item != co.item ||
        atual.codCarrinho != co.codCarrinho ||
        atual.codPercursoEstagio != co.codPercursoEstagio ||
        atual.codUsuarioInicio != co.codUsuarioInicio) {
      conflito();
    }
    final fechado = atual.situacao == (cancelar ? 'CANCELADA' : 'CONFERIDO');
    if (cancelar) {
      if (atual.dataInicio != co.dataInicio ||
          atual.horaInicio != co.horaInicio ||
          (fechado
              ? (atual.horaFinalizacao ?? '').trim().isEmpty
              : atual.horaFinalizacao != null ||
                    atual.codUsuarioFinalizacao != null)) {
        conflito();
      }
      await CarrinhoRecoveryValidation.assertLatestStage(
        atual,
        situacao: atual.situacao,
      );
      final auditoria = await CancelamentoService().selectOrigem(
        codEmpresa: co.codEmpresa,
        origem: 'CP',
        codOrigem: co.codCarrinhoPercurso,
        itemOrigem: co.item,
      );
      if (fechado) {
        final cp = auditoria.singleOrNull;
        if (cp == null ||
            cp.codEmpresa != co.codEmpresa ||
            cp.origem != 'CP' ||
            cp.codOrigem != co.codCarrinhoPercurso ||
            cp.itemOrigem != co.item ||
            cp.codUsuarioCancelamento != usuario ||
            cp.codMotivoCancelamento != 1 ||
            cp.codCancelamento <= 0) {
          conflito();
        }
      } else if (auditoria.isNotEmpty) {
        conflito();
      }
    }
    if (fechado
        ? atual.dataFinalizacao == null ||
              atual.codUsuarioFinalizacao != usuario
        : exigirConfirmacao ||
              atual.situacao != 'CONFERINDO' ||
              atual.dataFinalizacao != null) {
      conflito();
    }
    final cadastro = (await CarrinhoRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', co.codEmpresa)
          .equals('CodCarrinho', co.codCarrinho),
    )).singleOrNull;
    if (cadastro == null ||
        cadastro.codEmpresa != co.codEmpresa ||
        cadastro.codCarrinho != co.codCarrinho ||
        cadastro.situacao !=
            (fechado
                ? (cancelar ? 'SEPARADO' : 'CONFERIDO')
                : 'EM CONFERENCIA')) {
      conflito();
    }
    final rows = await ConferenciaItemRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', co.codEmpresa)
          .equals('CodConferir', co.codOrigem)
          .equals('CodCarrinhoPercurso', co.codCarrinhoPercurso)
          .equals('ItemCarrinhoPercurso', co.item)
          .allRows(),
    );
    final esperados = {for (final i in itens) i.item: i};
    final itensConfirmados = esperados.keys.toSet();
    for (final i in rows) {
      if (i.situacao == 'CA' &&
          !(cancelar && fechado && itensConfirmados.contains(i.item))) {
        continue;
      }
      final original = esperados.remove(i.item);
      if (original == null ||
          i.codEmpresa != co.codEmpresa ||
          i.codConferir != co.codOrigem ||
          i.codCarrinhoPercurso != co.codCarrinhoPercurso ||
          i.itemCarrinhoPercurso != co.item ||
          i.situacao != (fechado ? (cancelar ? 'CA' : 'FN') : 'CO') ||
          i.codProduto != original.codProduto ||
          i.codConferente != original.codConferente ||
          i.codUnidadeMedida != original.codUnidadeMedida ||
          i.sessionId != original.sessionId ||
          i.quantidadeExata != original.quantidadeExata) {
        conflito();
      }
    }
    if (esperados.isNotEmpty) conflito();
    if (cancelar && fechado) {
      final demanda = await ConferirConsultaServices(
        codEmpresa: co.codEmpresa,
        codConferir: co.codOrigem,
      ).itensConferir(codCarrinho: co.codCarrinho);
      if (demanda.isEmpty ||
          demanda.any(
            (d) =>
                d.codEmpresa != co.codEmpresa ||
                d.codConferir != co.codOrigem ||
                d.codCarrinhoPercurso != co.codCarrinhoPercurso ||
                d.codCarrinho != co.codCarrinho ||
                d.quantidadeConferidaEscala != 0,
          )) {
        conflito();
      }
    }
  }
}
