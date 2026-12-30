import 'package:get/get.dart';

import '../../app/app_error.dart';
import '../../app/app_helper.dart';

import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_model.dart';

class CarrinhoPercursoEstagioRepository {
  final _socket = Get.find<AppSocketConfig>();

  Future<List<ExpedicaoCarrinhoPercursoEstagioModel>> select(
    QueryBuilder queryBuilder, {
    bool exigirDatasCancelamento = false,
  }) {
    return _socket.queryMapped(
      eventSuffix: 'carrinho.percurso.estagio.select',
      queryBuilder: queryBuilder,
      fromJson: (linha) {
        // A prova do ERP exige o dia original, sem a normalização de DateTime.parse.
        if (exigirDatasCancelamento &&
            (AppHelper.dataCancelamento(linha['DataInicio']) == null ||
                AppHelper.dataCancelamento(linha['DataFinalizacao']) == null)) {
          throw AppError('[50092] Confira as datas do estágio cancelado.');
        }
        return ExpedicaoCarrinhoPercursoEstagioModel.fromJson(linha);
      },
    );
  }

  Future<List<ExpedicaoCarrinhoPercursoEstagioModel>> insert(
    ExpedicaoCarrinhoPercursoEstagioModel entity,
  ) {
    if (entity.origem == 'CO') {
      throw AppError('Use a abertura transacional da conferência.');
    }
    return _socket.mutateMapped(
      eventSuffix: 'carrinho.percurso.estagio.insert',
      mutation: entity.toJson(),
      fromJson: ExpedicaoCarrinhoPercursoEstagioModel.fromJson,
    );
  }

  Future<List<ExpedicaoCarrinhoPercursoEstagioModel>> update(
    ExpedicaoCarrinhoPercursoEstagioModel entity,
  ) {
    return _socket.mutateMapped(
      eventSuffix: 'carrinho.percurso.estagio.update',
      mutation: entity.toJson(),
      fromJson: ExpedicaoCarrinhoPercursoEstagioModel.fromJson,
    );
  }

  Future<List<ExpedicaoCarrinhoPercursoEstagioModel>> delete(
    ExpedicaoCarrinhoPercursoEstagioModel entity,
  ) {
    return _socket.mutateMapped(
      eventSuffix: 'carrinho.percurso.estagio.delete',
      mutation: entity.toJson(),
      fromJson: ExpedicaoCarrinhoPercursoEstagioModel.fromJson,
    );
  }
}
