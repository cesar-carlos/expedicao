import '../model/cancelamento_quebra.dart';
import '../model/processo_executavel_model.dart';
import 'separacao_falta_estoque_service.dart';
import 'separar_consultas_services.dart';
import 'socket_mutation_action.dart';

import 'package:app_expedicao/src/model/expedicao_separacao_item_model.dart';
import 'package:app_expedicao/src/repository/expedicao_separacao_item/separacao_item_consulta_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_separacao_item/separacao_item_repository.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/model/expedicao_item_situacao_model.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_helper.dart';

class SeparacaoRemoverItemService {
  final ExpedicaoCarrinhoPercursoEstagioConsultaModel percursoEstagioConsulta;
  final separacaoItemConsultaRepository = SeparacaoItemConsultaRepository();
  final separacaoItemRepository = SeparacaoItemRepository();

  SeparacaoRemoverItemService({required this.percursoEstagioConsulta});

  Future<void> remove({required String item}) async {
    return runSocketMutation(() async {
      try {
        final itemKey = AppHelper.itemSequenceKey(item);
        final queryBuilder = QueryBuilder()
            .equals('CodEmpresa', percursoEstagioConsulta.codEmpresa)
            .equals('CodSepararEstoque', percursoEstagioConsulta.codOrigem)
            .equals('Item', itemKey);

        final response = await separacaoItemRepository.select(queryBuilder);
        if (response.isEmpty) {
          throw AppError(
            'Item não encontrado para exclusão.',
            details: 'Item=$itemKey',
          );
        }

        for (var el in response) {
          await separacaoItemRepository.delete(el);
        }
      } catch (e) {
        throw AppError.fromUnknown(e);
      }
    });
  }

  Future<void> removeAll() async {
    return runSocketMutation(() async {
      try {
        final queryBuilder = QueryBuilder()
            .equals('CodEmpresa', percursoEstagioConsulta.codEmpresa)
            .equals('CodSepararEstoque', percursoEstagioConsulta.codOrigem)
            .allRows();

        final response = await separacaoItemRepository.select(queryBuilder);
        await separacaoItemRepository.deleteAll(response);
      } catch (e) {
        throw AppError.fromUnknown(e);
      }
    });
  }

  Future<void> removeAllItensCart() async {
    return runSocketMutation(() async {
      try {
        final queryBuilder = QueryBuilder()
            .equals('CodEmpresa', percursoEstagioConsulta.codEmpresa)
            .equals('CodSepararEstoque', percursoEstagioConsulta.codOrigem)
            .equals(
              'CodCarrinhoPercurso',
              percursoEstagioConsulta.codCarrinhoPercurso,
            )
            .equals('ItemCarrinhoPercurso', percursoEstagioConsulta.item)
            .allRows();

        final separacaoItensConsulta = await separacaoItemConsultaRepository
            .select(queryBuilder);

        final itensDel = separacaoItensConsulta
            .where((el) => !ExpedicaoItemSituacaoModel.isQuebra(el.situacao))
            .map(ExpedicaoSeparacaoItemModel.fromConsulta)
            .toList();

        if (itensDel.isEmpty) return;
        await separacaoItemRepository.deleteAll(itensDel);
      } catch (e) {
        throw AppError.fromUnknown(e);
      }
    });
  }

  Future<List<ExpedicaoSeparacaoItemModel>> _quebras() async {
    final etapa = percursoEstagioConsulta;
    final itens = await separacaoItemConsultaRepository.select(
      QueryBuilder()
          .equals('CodEmpresa', etapa.codEmpresa)
          .equals('CodSepararEstoque', etapa.codOrigem)
          .equals('CodCarrinhoPercurso', etapa.codCarrinhoPercurso)
          .equals('ItemCarrinhoPercurso', etapa.item)
          .allRows(),
    );
    return itens
        .where((e) => ExpedicaoItemSituacaoModel.isQuebra(e.situacao))
        .map(ExpedicaoSeparacaoItemModel.fromConsulta)
        .toList();
  }

  Future<List<CancelamentoQuebra>> prepararQuebras(
    ProcessoExecutavelModel operador, {
    ExpedicaoSeparacaoItemModel? escolhida,
  }) async {
    final etapa = percursoEstagioConsulta;
    final marcas = escolhida == null ? await _quebras() : [escolhida];
    if (marcas.isEmpty) return [];
    final linhas = await SepararConsultaServices(
      codEmpresa: etapa.codEmpresa,
      codSepararEstoque: etapa.codOrigem,
    ).itensSaparar();
    final faltas = SeparacaoFaltaEstoqueService();
    final confirmacoes = <CancelamentoQuebra>[];
    final vistas = <String>{};
    for (final marca in marcas) {
      if (marca.codEmpresa != etapa.codEmpresa ||
          marca.codSepararEstoque != etapa.codOrigem ||
          marca.codCarrinhoPercurso != etapa.codCarrinhoPercurso ||
          !AppHelper.sameGridItem(marca.itemCarrinhoPercurso, etapa.item) ||
          !vistas.add(AppHelper.itemSequenceKey(marca.item))) {
        throw AppError(
          'Marca de falta inválida ou duplicada. Atualize o carrinho.',
        );
      }
      // O produto só seleciona candidatos. A chave da marca vem do contexto.
      final candidatos = linhas.where(
        (l) =>
            l.temFaltaRegistrada &&
            l.codProduto == marca.codProduto &&
            l.codEmpresa == etapa.codEmpresa &&
            l.codSepararEstoque == etapa.codOrigem,
      );
      CancelamentoQuebra? encontrada;
      for (final linha in candidatos) {
        final contexto = await faltas.consultarCorrecao(
          codEmpresa: etapa.codEmpresa,
          codSepararEstoque: etapa.codOrigem,
          item: linha.item,
          codUsuario: operador.codUsuario,
          codSetorEstoque: operador.codSetorEstoque,
        );
        if (!AppHelper.sameGridItem(contexto.itemMarca, marca.item)) continue;
        if (encontrada != null) {
          throw AppError('Mais de uma linha vinculada à mesma falta.');
        }
        encontrada = CancelamentoQuebra(
          marca: marca,
          contexto: contexto,
          carrinho: etapa.codCarrinho,
          usuario: operador.codUsuario,
        );
      }
      if (encontrada == null) {
        throw AppError(
          '[50092] A falta não corresponde à linha pedida. Atualize o carrinho.',
        );
      }
      confirmacoes.add(encontrada);
    }
    return confirmacoes;
  }

  Future<void> cancelarQuebra(CancelamentoQuebra confirmada) =>
      separacaoItemRepository.cancelarQuebra(confirmada);
}
