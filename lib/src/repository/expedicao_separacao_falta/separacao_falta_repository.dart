import 'package:get/get.dart';

import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_contexto_model.dart';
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
}
