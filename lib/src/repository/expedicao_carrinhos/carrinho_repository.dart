import 'package:get/get.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_model.dart';

import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_model.dart';

class CarrinhoRepository {
  final _socket = Get.find<AppSocketConfig>();

  Future<List<ExpedicaoCarrinhoModel>> select(QueryBuilder queryBuilder) {
    return _socket.queryMapped(
      eventSuffix: 'carrinho.select',
      queryBuilder: queryBuilder,
      fromJson: ExpedicaoCarrinhoModel.fromJson,
    );
  }

  Future<List<ExpedicaoCarrinhoModel>> insert(ExpedicaoCarrinhoModel entity) {
    return _socket.mutateMapped(
      eventSuffix: 'carrinho.insert',
      mutation: entity.toJson(),
      fromJson: ExpedicaoCarrinhoModel.fromJson,
    );
  }

  Future<List<ExpedicaoCarrinhoModel>> update(
    ExpedicaoCarrinhoModel entity, {
    ExpedicaoCarrinhoPercursoEstagioModel? confirmacaoCO,
  }) {
    final mutation = entity.toJson();
    if (confirmacaoCO != null) {
      final co = confirmacaoCO;
      if (co.origem != 'CO' ||
          co.situacao != 'CONFERIDO' ||
          entity.situacao != co.situacao ||
          co.codEmpresa <= 0 ||
          co.codEmpresa != entity.codEmpresa ||
          co.codCarrinho <= 0 ||
          co.codCarrinho != entity.codCarrinho ||
          co.codOrigem <= 0 ||
          co.codCarrinhoPercurso <= 0 ||
          !RegExp(r'^[0-9]{5}$').hasMatch(co.item) ||
          co.item == '00000') {
        throw AppError(
          'Carrinho ou estágio inválido para confirmar a conferência.',
        );
      }
      mutation.addAll({
        'CodConferir': co.codOrigem,
        'CodCarrinhoPercurso': co.codCarrinhoPercurso,
        'ItemCarrinhoPercurso': co.item,
      });
    }
    return _socket.mutateMapped(
      eventSuffix: 'carrinho.update',
      mutation: mutation,
      fromJson: ExpedicaoCarrinhoModel.fromJson,
    );
  }

  Future<List<ExpedicaoCarrinhoModel>> delete(ExpedicaoCarrinhoModel entity) {
    return _socket.mutateMapped(
      eventSuffix: 'carrinho.delete',
      mutation: entity.toJson(),
      fromJson: ExpedicaoCarrinhoModel.fromJson,
    );
  }
}
