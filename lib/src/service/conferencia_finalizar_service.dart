import 'package:get/get.dart';

import '../app/app_error.dart';
import '../app/app_socket_config.dart';
import '../repository/expedicao_conferir/finalizacao_conferencia_repository.dart';
import '../model/expedicao_situacao_model.dart';
import '../model/pagination/query_builder.dart';
import '../repository/expedicao_conferir/conferir_repository.dart';
import 'carrinho_recovery_validation.dart';
import 'conferir_services.dart';
import 'socket_mutation_action.dart';

class ConferirFinalizarService {
  final int codEmpresa;
  final int codConferir;
  final int codSepararEstoque;
  final int codCarrinhoPercurso;
  final int codUsuario;
  final String sessao;
  final bool retomarPausa;
  final conferirRepository = ConferirRepository();

  ConferirFinalizarService({
    required this.codEmpresa,
    required this.codUsuario,
    required this.sessao,
    this.retomarPausa = false,
    required this.codConferir,
    required this.codSepararEstoque,
    required this.codCarrinhoPercurso,
  });

  static bool podeFinalizar(String documento, String? percurso) =>
      ExpedicaoSituacaoModel.pausasConferencia.contains(documento)
      ? ExpedicaoSituacaoModel.retomaveisCO.contains(percurso)
      : ExpedicaoSituacaoModel.emCursoCO.contains(documento) &&
            ExpedicaoSituacaoModel.emCursoCO.contains(percurso);

  // O percurso pode ter avançado entre o commit e a reconexão.
  static const percursoConcluido = {
    'CONFERIDO',
    'EM EMBALAGEM',
    'EMBALANDO',
    'EMBALADO',
    'EM ENTREGA',
    'ENTREGUE',
    'FINALIZADA',
  };

  // Antes da abertura o percurso pode ainda estar SEPARADO. Uma vez
  // encerrada a conferência, as duas situações precisam concordar.
  static void validarPar(String documento, String? percurso) {
    if ((documento == 'CONFERIDO' && !percursoConcluido.contains(percurso)) ||
        (documento != 'CONFERIDO' && percurso == 'CONFERIDO') ||
        (ExpedicaoSituacaoModel.retomaveisCO.contains(documento) &&
            !podeFinalizar(documento, percurso))) {
      throw AppError(
        '[50092] A situação da conferência diverge do percurso original.',
      );
    }
  }

  Future<bool> _consultar({required bool? fechado}) async {
    final socket = Get.find<AppSocketConfig>();
    final inicio = socket.sessionId;
    final doc = (await conferirRepository.select(
      QueryBuilder()
          .equals('CodEmpresa', codEmpresa)
          .equals('CodConferir', codConferir),
    )).singleOrNull;
    if (doc == null ||
        doc.codEmpresa != codEmpresa ||
        doc.codConferir != codConferir ||
        doc.origem != 'SE' ||
        doc.codOrigem != codSepararEstoque) {
      throw AppError('[50092] Documento ou separação de origem divergente.');
    }
    final percurso = await ConferirServices(doc)
        .percursoUnico(esperado: codCarrinhoPercurso);

    if (inicio == null || inicio != socket.sessionId) {
      throw AppError('A conexão mudou durante a consulta da conferência.');
    }
    final completos =
        doc.situacao == 'CONFERIDO' &&
        percursoConcluido.contains(percurso?.situacao);
    final pendentes = podeFinalizar(doc.situacao, percurso?.situacao);
    // Na reconciliação outra sessão pode ter pausado ou retomado sem fechar.
    if (fechado == false &&
        ExpedicaoSituacaoModel.pausasConferencia.contains(doc.situacao) !=
            retomarPausa) {
      throw AppError(
        '[50092] A pausa da conferência mudou. Confira a situação e confirme novamente.',
      );
    }
    if (!((fechado != false && completos) || (fechado != true && pendentes))) {
      throw AppError(
        '[50092] Confira a situação da conferência e do percurso original.',
      );
    }
    return completos;
  }

  Future<void> execute({
    required Future<void> Function() atualizarTelas,
  }) async {
    final socket = Get.find<AppSocketConfig>();
    socket.mutationOperation.checkAccess();
    final recovery = socket.recovery;
    final comando = FinalizacaoConferenciaRepository(
      socket: socket,
      sessao: sessao,
      empresa: codEmpresa,
      conferencia: codConferir,
      separacao: codSepararEstoque,
      percurso: codCarrinhoPercurso,
      usuario: codUsuario,
      retomarPausa: retomarPausa,
    );
    var confirmado = false;
    try {
      await runSocketMutation(() async {
        await _consultar(fechado: false);
        await CarrinhoRecoveryValidation.reloadAndValidate(
          codEmpresa: codEmpresa,
          codDocumento: codConferir,
          conferencia: true,
          percursoConferencia: codCarrinhoPercurso,
          fecharConferencia: true,
        );
        await recovery.monitorMutation(
          () async {
            await comando.executar();
            confirmado = true;
            try {
              await _consultar(fechado: true);
              await atualizarTelas();
            } catch (_) {
              recovery.mutationUncertain();
              rethrow;
            }
          },
          reconcile: () async {
            final fechado = await _consultar(fechado: confirmado ? true : null);
            await comando.verificarRecibo(
              fechado: fechado,
              confirmado: confirmado,
            );
          },
        );
      });
    } catch (_) {
      recovery.invalidate();
      try {
        await recovery.refresh();
      } catch (_) {
        // Mantém o bloqueio e preserva o erro que interrompeu a operação.
      }
      rethrow;
    }
  }
}
