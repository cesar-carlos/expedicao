import 'socket_mutation_action.dart';
import 'percurso_separacao.dart';
import '../model/expedicao_carrinho_percurso_model.dart';

import 'package:app_expedicao/src/model/expedicao_item_situacao_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_model.dart';

import 'package:app_expedicao/src/repository/expedicao_separacao_item/separacao_item_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_separar/separar_repository.dart';
import 'package:app_expedicao/src/service/expedicao_percurso_adicionar_service.dart';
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

  Future<ExpedicaoCarrinhoPercursoModel> iniciar() => runSocketMutation(
    () async {
      final contexto = PercursoSeparacao(
        separar.codEmpresa,
        separar.codSepararEstoque,
      );
      final existente = await contexto.aberto();
      var atual = await contexto.cabecalho(iniciar: true);
      var codigo = existente?.codCarrinhoPercurso;
      if (existente == null) {
        try {
          codigo = (await ExpedicaoPercursoAdicionarService(
            codEmpresa: separar.codEmpresa,
            origem: ExpedicaoOrigemModel.separacao,
            codOrigem: separar.codSepararEstoque,
            situacao: ExpedicaoSituacaoModel.emSeparacao,
          ).execute()).codCarrinhoPercurso;
        } on AppError catch (e) {
          if (e.identifier != '50092') rethrow;
          // Outro operador pode ter criado o percurso. Nunca repetir o insert.
          final concorrente = await contexto.aberto();
          if (concorrente == null) rethrow;
          codigo = concorrente.codCarrinhoPercurso;
        }
        atual = await contexto.cabecalho(iniciar: true);
      }
      final percurso = await contexto.exigirAberto(codigo);
      if (atual.situacao == ExpedicaoSituacaoModel.aguardando) {
        await separarRepository.update(
          atual.copyWith(situacao: ExpedicaoSituacaoModel.separando),
        );
        await contexto.cabecalho();
      }
      return percurso;
    },
  );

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
