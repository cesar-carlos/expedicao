import 'estagios_separacao.dart';
import 'carrinho_recovery_validation.dart';
import '../model/falta_estoque_quantidade.dart';
import '../repository/expedicao_separacao_item/separar_tudo_repository.dart';
import 'socket_mutation_action.dart';
import 'separacao_carrinho_validacao.dart';

import 'package:get/get.dart';

import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_consulta_model.dart';
import 'package:app_expedicao/src/repository/expedicao_separar_item/separar_item_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_separacao_item/separacao_item_consulta_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_separacao_item/separacao_item_repository.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/model/expedicao_item_situacao_model.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_helper.dart';

class SeparacaoAdicionarItemService {
  final _socket = Get.find<AppSocketConfig>();
  final _processo = Get.find<ProcessoExecutavelModel>();

  final separacaoItemRepository = SeparacaoItemRepository();
  final ExpedicaoCarrinhoPercursoEstagioConsultaModel percursoEstagioConsulta;
  final separacaoItemConsultaRepository = SeparacaoItemConsultaRepository();
  final separarItemRepository = SepararItemRepository();

  SeparacaoAdicionarItemService({required this.percursoEstagioConsulta});

  Future<ExpedicaSeparacaoItemConsultaModel?> add({
    required int codProduto,
    required String codUnidadeMedida,
    required double quantidade,
  }) async {
    return runSocketMutation(() async {
      try {
        final itemSeparacao = ExpedicaoSeparacaoItemModel(
          codEmpresa: percursoEstagioConsulta.codEmpresa,
          codSepararEstoque: percursoEstagioConsulta.codOrigem,
          item: '',
          sessionId: _socket.sessionId ?? '',
          situacao: ExpedicaoItemSituacaoModel.separado,
          codCarrinhoPercurso: percursoEstagioConsulta.codCarrinhoPercurso,
          itemCarrinhoPercurso: AppHelper.itemSequenceKey(
            percursoEstagioConsulta.item,
          ),
          codSeparador: _processo.codUsuario,
          nomeSeparador: _processo.nomeUsuario,
          dataSeparacao: DateTime.now(),
          horaSeparacao: DateTime.now().toIso8601String().substring(11, 19),
          codProduto: codProduto,
          codUnidadeMedida: codUnidadeMedida,
          quantidade: quantidade,
        );

        final newSeparacaoItem = await separacaoItemRepository.insert(
          itemSeparacao,
        );

        if (newSeparacaoItem.isEmpty) {
          throw AppError('Gravação sem confirmação dos itens.');
        }

        final queryBuilder = QueryBuilder()
            .equals('CodEmpresa', newSeparacaoItem.first.codEmpresa)
            .equals(
              'CodSepararEstoque',
              newSeparacaoItem.first.codSepararEstoque,
            )
            .equals(
              'Item',
              AppHelper.itemSequenceKey(newSeparacaoItem.first.item),
            );

        final list = await separacaoItemConsultaRepository.select(queryBuilder);
        if (list.length != 1 ||
            !AppHelper.sameGridItem(
              list.single.item,
              newSeparacaoItem.single.item,
            )) {
          throw AppError('Item gravado, mas a consulta não confirmou a linha.');
        }
        return list.first;
      } catch (e) {
        throw AppError.fromUnknown(e);
      }
    });
  }

  Future<void> addAll() => runSocketMutation(() async {
    final alvo = percursoEstagioConsulta;
    final sessao = _socket.sessionId ?? '';
    final usuario = _processo.codUsuario;
    final consulta = QueryBuilder()
        .equals('CodEmpresa', alvo.codEmpresa)
        .equals('CodSepararEstoque', alvo.codOrigem)
        .allRows();
    final pedido = await separarItemRepository.select(consulta);
    final leituras = await separacaoItemRepository.select(consulta);
    final etapas = await EstagiosSeparacao.consultar(
      alvo.codEmpresa,
      alvo.codOrigem,
    );
    final etapa = etapas.exigir(
      alvo.codCarrinhoPercurso,
      alvo.item,
      carrinho: alvo.codCarrinho,
    );
    if (etapa.situacao != 'SEPARANDO' ||
        etapa.codUsuarioInicio != alvo.codUsuarioInicio ||
        etapa.codPercursoEstagio != alvo.codPercursoEstagio ||
        alvo.codEmpresa != _processo.codEmpresa ||
        alvo.codOrigem != _processo.codOrigem) {
      throw AppError(
        '[50092] O carrinho selecionado mudou. Atualize a separação.',
      );
    }
    await CarrinhoRecoveryValidation.assertLatestStage(
      etapa,
      situacao: 'SEPARANDO',
    );
    final produtos = <int, String>{};
    final linhas = <String>{};
    for (final p in pedido) {
      if (p.codEmpresa != alvo.codEmpresa ||
          p.codSepararEstoque != alvo.codOrigem ||
          !linhas.add(AppHelper.itemSequenceKey(p.item)) ||
          p.codProduto <= 0 ||
          produtos.containsKey(p.codProduto) ||
          (p.quantidade != 0 &&
              FaltaEstoqueQuantidade.quantidadeItem(
                null,
                p.quantidade,
              ).isEmpty)) {
        throw AppError(
          '[50092] Pedido duplicado, inválido ou com unidades ambíguas.',
        );
      }
      produtos[p.codProduto] = p.codUnidadeMedida;
    }
    final anteriores = <String>{};
    final ativos = <SeparacaoQuantidadeItem>[];
    for (final i in leituras) {
      if (i.codEmpresa != alvo.codEmpresa ||
          i.codSepararEstoque != alvo.codOrigem ||
          !anteriores.add(i.item)) {
        throw AppError('[50092] Leitura duplicada ou de outra separação.');
      }
      if (i.situacao == 'CA' ||
          etapas
                  .exigir(i.codCarrinhoPercurso, i.itemCarrinhoPercurso)
                  .situacao ==
              'CANCELADA') {
        continue;
      }
      if (!const {'SP', 'FN', 'QE'}.contains(i.situacao) ||
          produtos[i.codProduto] != i.codUnidadeMedida ||
          FaltaEstoqueQuantidade.quantidadeItem(
            i.quantidadeOriginal,
            i.quantidade,
          ).isEmpty) {
        throw AppError('[50092] Leitura divergente. Confira o documento.');
      }
      ativos.add((
        codProduto: i.codProduto,
        codUnidadeMedida: i.codUnidadeMedida,
        quantidade: i.quantidade,
      ));
    }
    final saldos = SeparacaoCarrinhoValidacao.pendentesParaSepararTudo(
      pedido: pedido.map(
        (p) => (
          codProduto: p.codProduto,
          codUnidadeMedida: p.codUnidadeMedida,
          quantidade: p.quantidade,
        ),
      ),
      ativos: ativos,
    );
    if (saldos.isEmpty) throw AppError('Não há saldo para separar.');
    await SepararTudoRepository(
      _socket,
    ).executar(etapa: alvo, usuario: usuario, sessao: sessao, saldos: saldos);
    final esperados = {
      for (final s in saldos) (s.codProduto, s.codUnidadeMedida): s.quantidade,
    };
    final gravados = await separacaoItemRepository.select(consulta);
    for (final i in gravados) {
      if (anteriores.contains(i.item) ||
          i.sessionId != sessao ||
          i.codCarrinhoPercurso != alvo.codCarrinhoPercurso ||
          !AppHelper.sameGridItem(i.itemCarrinhoPercurso, alvo.item)) {
        continue;
      }
      if (i.codEmpresa != alvo.codEmpresa ||
          i.codSepararEstoque != alvo.codOrigem ||
          i.situacao != 'SP' ||
          i.codSeparador != usuario ||
          esperados.remove((i.codProduto, i.codUnidadeMedida)) !=
              i.quantidade) {
        throw AppError('[50092] Leitura divergente após separar tudo.');
      }
    }
    if (esperados.isNotEmpty) {
      throw AppError('[50092] A releitura não confirmou o lote completo.');
    }
  });
}
