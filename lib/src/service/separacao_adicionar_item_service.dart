import 'socket_mutation_action.dart';

import 'package:get/get.dart';

import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_consulta_model.dart';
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
}
