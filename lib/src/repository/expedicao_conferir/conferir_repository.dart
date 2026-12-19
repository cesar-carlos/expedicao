import 'package:get/get.dart';

import '../../app/app_error.dart';

import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_conferir_model.dart';

class ConferirRepository {
  final _socket = Get.find<AppSocketConfig>();

  Future<List<ExpedicaoConferirModel>> select(QueryBuilder queryBuilder) {
    return _socket.queryMapped(
      eventSuffix: 'conferir.select',
      queryBuilder: queryBuilder,
      fromJson: ExpedicaoConferirModel.fromJson,
    );
  }

  Future<List<ExpedicaoConferirModel>> insert(ExpedicaoConferirModel entity) {
    return _socket.mutateMapped(
      eventSuffix: 'conferir.insert',
      mutation: entity.toJson(),
      fromJson: ExpedicaoConferirModel.fromJson,
    );
  }

  Future<void> observacao(ExpedicaoConferirModel doc, int usuario) async {
    final historico = doc.historico ?? '';
    final observacao = doc.observacao ?? '';
    if (!const {'EM CONFERENCIA', 'EM ANDAMENTO'}.contains(doc.situacao) ||
        [
          usuario,
          doc.codEmpresa,
          doc.codConferir,
        ].any((id) => id <= 0 || id > 2147483647) ||
        historico.length > 50 ||
        observacao.length > 2001) {
      throw AppError(
        'Confira a situação, o operador e os limites de texto do histórico (50) e da observação (2001).',
      );
    }
    final dados = {
      'CodEmpresa': doc.codEmpresa,
      'CodConferir': doc.codConferir,
      'CodUsuario': usuario,
      'Historico': historico,
      'Observacao': observacao,
    };
    final sessao = _socket.sessionId;
    final resposta = await _socket.request(
      eventSuffix: 'conferencia.observacao',
      payload: {
        'Mutation': [dados],
      },
    );
    _socket.mutationOperation.recorded();
    final lista = resposta['Mutation'];
    final eco = lista is List ? lista.singleOrNull : null;
    if (sessao == null ||
        sessao != _socket.sessionId ||
        resposta['Session'] != sessao ||
        eco is! Map ||
        eco.length != dados.length ||
        dados.keys.any(
          (k) => eco[k] != dados[k] || (dados[k] is int && eco[k] is! int),
        )) {
      throw AppError('O servidor não confirmou os textos da conferência.');
    }
  }

  Future<List<ExpedicaoConferirModel>> delete(ExpedicaoConferirModel entity) {
    return _socket.mutateMapped(
      eventSuffix: 'conferir.delete',
      mutation: entity.toJson(),
      fromJson: ExpedicaoConferirModel.fromJson,
    );
  }
}
