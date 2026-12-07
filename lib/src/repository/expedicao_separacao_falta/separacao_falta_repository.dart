import 'package:get/get.dart';

import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_correcao_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_correcao_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_registro_model.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';

class SeparacaoFaltaRepository {
  final AppSocketConfig? _socket;

  SeparacaoFaltaRepository({AppSocketConfig? this._socket});

  AppSocketConfig get socket => _socket ?? Get.find<AppSocketConfig>();

  Future<ExpedicaoSeparacaoFaltaContextoModel> consultar(
    QueryBuilder queryBuilder,
  ) async {
    final rows = await socket.queryMapped(
      eventSuffix: 'separacao.falta.contexto',
      queryBuilder: queryBuilder,
      fromJson: ExpedicaoSeparacaoFaltaContextoModel.fromJson,
    );
    if (rows.isEmpty) {
      throw AppError('[NOT_FOUND] Contexto da falta não retornou dados.');
    }
    return rows.first;
  }

  Future<ExpedicaoSeparacaoFaltaCorrecaoContextoModel> consultarCorrecao(
    QueryBuilder queryBuilder,
  ) async {
    final rows = await socket.queryMapped(
      eventSuffix: 'separacao.falta.correcao.contexto',
      queryBuilder: queryBuilder,
      fromJson: ExpedicaoSeparacaoFaltaCorrecaoContextoModel.fromJson,
    );
    if (rows.isEmpty) {
      throw AppError(
        '[NOT_FOUND] Contexto da correção da falta não retornou dados.',
      );
    }
    if (rows.length != 1) {
      throw AppError(
        '[INVALID_PAYLOAD] Contexto da correção retornou mais de uma linha.',
      );
    }
    return rows.first;
  }

  Future<ExpedicaoSeparacaoFaltaRegistroResultadoModel> registrar(
    ExpedicaoSeparacaoFaltaRegistroModel comando,
  ) async {
    final rows = await socket.mutateMapped(
      eventSuffix: 'separacao.falta.registro',
      mutation: comando.toJson(),
      fromJson: ExpedicaoSeparacaoFaltaRegistroResultadoModel.fromJson,
    );
    return rows.first;
  }

  Future<ExpedicaoSeparacaoFaltaRegistroResultadoModel> corrigir(
    ExpedicaoSeparacaoFaltaCorrecaoModel comando,
  ) async {
    final rows = await socket.mutateMapped(
      eventSuffix: 'separacao.falta.correcao',
      mutation: comando.toJson(),
      fromJson: ExpedicaoSeparacaoFaltaRegistroResultadoModel.fromJson,
    );
    return rows.first;
  }
}
