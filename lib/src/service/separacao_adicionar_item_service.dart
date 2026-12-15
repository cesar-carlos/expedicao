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

  Future<List<ExpedicaSeparacaoItemConsultaModel>> addAll() async {
    return runSocketMutation(() async {
      try {
        final queryBuilder = QueryBuilder()
            .equals('CodEmpresa', percursoEstagioConsulta.codEmpresa)
            .equals('CodSepararEstoque', percursoEstagioConsulta.codOrigem)
            .allRows();

        final separarItens = await separarItemRepository.select(queryBuilder);
        final separacaoItens = await separacaoItemRepository.select(
          queryBuilder,
        );

        final List<ExpedicaoSeparacaoItemModel> separacaoItensInsert = [];

        final pendentes = SeparacaoCarrinhoValidacao.pendentesParaSepararTudo(
          pedido: separarItens.map(
            (item) => (
              codProduto: item.codProduto,
              codUnidadeMedida: item.codUnidadeMedida,
              quantidade: item.quantidade,
            ),
          ),
          ativos: separacaoItens
              .where(
                (el) =>
                    el.codEmpresa == percursoEstagioConsulta.codEmpresa &&
                    el.codSepararEstoque == percursoEstagioConsulta.codOrigem &&
                    el.situacao != ExpedicaoItemSituacaoModel.cancelado,
              )
              .map(
                (el) => (
                  codProduto: el.codProduto,
                  codUnidadeMedida: el.codUnidadeMedida,
                  quantidade: el.quantidade,
                ),
              ),
        );
        for (final item in pendentes) {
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
            codProduto: item.codProduto,
            codUnidadeMedida: item.codUnidadeMedida,
            quantidade: item.quantidade,
          );

          separacaoItensInsert.add(itemSeparacao);
        }

        if (separacaoItensInsert.isEmpty) {
          return [];
        }

        final separacaoItensResponse = await separacaoItemRepository.insertAll(
          separacaoItensInsert,
        );

        if (separacaoItensResponse.isEmpty) {
          return [];
        }

        final firstItem = separacaoItensResponse.first;
        final consultaQuery = QueryBuilder()
            .equals('CodEmpresa', firstItem.codEmpresa)
            .equals('CodSepararEstoque', firstItem.codSepararEstoque)
            .equals(
              'CodCarrinhoPercurso',
              percursoEstagioConsulta.codCarrinhoPercurso,
            )
            .equals(
              'ItemCarrinhoPercurso',
              AppHelper.itemSequenceKey(percursoEstagioConsulta.item),
            )
            .allRows();

        final allItems = await separacaoItemConsultaRepository.select(
          consultaQuery,
        );

        final insertedItems = allItems.where((item) {
          return separacaoItensResponse.any(
            (inserted) => AppHelper.sameGridItem(inserted.item, item.item),
          );
        }).toList();

        if (insertedItems.length != separacaoItensResponse.length ||
            separacaoItensResponse.any(
              (inserted) =>
                  insertedItems
                      .where(
                        (row) =>
                            AppHelper.sameGridItem(row.item, inserted.item),
                      )
                      .length !=
                  1,
            )) {
          throw AppError(
            'Itens gravados, mas a consulta não retornou as linhas.',
          );
        }

        return insertedItems;
      } catch (e) {
        throw AppError.fromUnknown(e);
      }
    });
  }
}
