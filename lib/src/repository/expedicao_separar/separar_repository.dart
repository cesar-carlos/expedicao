import '../../app/app_error.dart';

import 'package:get/get.dart';

import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_separar_model.dart';

import 'finalizacao_separacao_repository.dart';

class SepararRepository {
  final _socket = Get.find<AppSocketConfig>();

  Future<List<ExpedicaoSepararModel>> select(QueryBuilder queryBuilder) {
    return _socket.queryMapped(
      eventSuffix: 'separar.select',
      queryBuilder: queryBuilder,
      fromJson: ExpedicaoSepararModel.fromJson,
    );
  }

  Future<int> iniciar({
    required int empresa,
    required int documento,
    required int usuario,
    required int setor,
  }) async {
    final pedido = {
      'CodEmpresa': empresa,
      'CodSepararEstoque': documento,
      'CodUsuario': usuario,
      'CodSetorEstoque': setor,
    };
    if (empresa <= 0 ||
        documento <= 0 ||
        usuario <= 0 ||
        setor < 0 ||
        pedido.values.any((codigo) => codigo > 2147483647)) {
      throw AppError(
        'Confira a separação, o operador e o setor antes de iniciar.',
      );
    }
    final resposta = await _socket.request(
      eventSuffix: 'separacao.iniciar',
      payload: {
        'Mutation': [pedido],
      },
    );
    final linhas = resposta['Mutation'];
    final recibo = linhas is List && linhas.length == 1 ? linhas.single : null;
    final percurso = recibo is Map ? recibo['CodCarrinhoPercurso'] : null;
    if (recibo is! Map ||
        recibo.length != 6 ||
        percurso is! int ||
        percurso <= 0 ||
        percurso > 2147483647 ||
        recibo['Situacao'] != 'SEPARANDO' ||
        pedido.entries.any(
          (p) => recibo[p.key] is! int || recibo[p.key] != p.value,
        )) {
      _socket.recovery.mutationUncertain();
      throw AppError(
        'O servidor não confirmou o início da separação. Consulte o documento.',
      );
    }
    _socket.mutationOperation.recorded();
    return percurso;
  }

  Future<List<ExpedicaoSepararModel>> insert(
    ExpedicaoSepararModel entity,
  ) async {
    FinalizacaoSeparacaoRepository.validarCrud(entity.situacao);
    return _socket.mutateMapped(
      eventSuffix: 'separar.insert',
      mutation: entity.toJson(),
      fromJson: ExpedicaoSepararModel.fromJson,
    );
  }

  Future<List<ExpedicaoSepararModel>> update(
    ExpedicaoSepararModel entity,
  ) async {
    FinalizacaoSeparacaoRepository.validarCrud(entity.situacao);
    return _socket.mutateMapped(
      eventSuffix: 'separar.update',
      mutation: entity.toJson(),
      fromJson: ExpedicaoSepararModel.fromJson,
    );
  }

  Future<List<ExpedicaoSepararModel>> delete(ExpedicaoSepararModel entity) {
    return _socket.mutateMapped(
      eventSuffix: 'separar.delete',
      mutation: entity.toJson(),
      fromJson: ExpedicaoSepararModel.fromJson,
    );
  }
}
