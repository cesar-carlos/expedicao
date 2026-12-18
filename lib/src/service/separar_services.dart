import 'package:get/get.dart';

import '../model/processo_executavel_model.dart';
import 'socket_mutation_action.dart';
import 'percurso_separacao.dart';
import '../model/expedicao_carrinho_percurso_model.dart';

import 'package:app_expedicao/src/model/expedicao_item_situacao_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_model.dart';

import 'package:app_expedicao/src/repository/expedicao_separacao_item/separacao_item_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_separar/separar_repository.dart';
import 'package:app_expedicao/src/model/expedicao_situacao_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_model.dart';
import 'package:app_expedicao/src/model/expedicao_origem_model.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/app/app_error.dart';

class SepararServices {
  final ExpedicaoSepararModel separar;
  final separacaoItemRepository = SeparacaoItemRepository();
  final separarRepository = SepararRepository();

  SepararServices(this.separar);

  Future<ExpedicaoCarrinhoPercursoModel> iniciar() =>
      runSocketMutation(() async {
        final contexto = PercursoSeparacao(
          separar.codEmpresa,
          separar.codSepararEstoque,
        );
        final existente = await contexto.aberto();
        final atual = await contexto.cabecalho(iniciar: true);
        if (atual.situacao == ExpedicaoSituacaoModel.separando &&
            existente == null) {
          throw AppError(
            'Separação em andamento sem percurso aberto. Confira o documento.',
          );
        }
        final processo = Get.find<ProcessoExecutavelModel>();
        if (processo.origem != ExpedicaoOrigemModel.separacao ||
            processo.codEmpresa != separar.codEmpresa ||
            processo.codOrigem != separar.codSepararEstoque) {
          throw AppError('O processo não corresponde à separação aberta.');
        }
        final codigo = await separarRepository.iniciar(
          empresa: separar.codEmpresa,
          documento: separar.codSepararEstoque,
          usuario: processo.codUsuario,
          setor: processo.codSetorEstoque ?? 0,
        );
        if (existente != null && codigo != existente.codCarrinhoPercurso) {
          throw AppError('O percurso mudou durante o início da separação.');
        }
        await contexto.cabecalho();
        return contexto.exigirAberto(codigo);
      });

  Future<List<ExpedicaoSeparacaoItemModel>> separacaoItem() async {
    try {
      final queryBuilder = QueryBuilder()
          .equals('CodEmpresa', separar.codEmpresa)
          .equals('CodSepararEstoque', separar.codSepararEstoque)
          .equals('Situacao', ExpedicaoItemSituacaoModel.separado)
          .allRows();

      return await separacaoItemRepository.select(queryBuilder);
    } catch (e) {
      throw AppError.fromUnknown(e);
    }
  }

  Future<void> pausa() async {
    throw UnimplementedError('Método pausa ainda não implementado');
  }

  Future<void> retomar() async {
    throw UnimplementedError('Método retomar ainda não implementado');
  }

  Future<void> finalizar() async {
    throw UnimplementedError('Método finalizar ainda não implementado');
  }

  static Future<void> atualizar(ExpedicaoSepararModel separar) async {
    try {
      await SepararRepository().update(separar);
    } catch (e) {
      throw AppError.fromUnknown(e);
    }
  }
}
