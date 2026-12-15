import 'package:uuid/uuid.dart';

import '../../app/app_error.dart';
import '../../app/app_socket_config.dart';
import '../../model/repository_event_listener_model.dart';
import '../socket_event_repository.dart';

class FinalizacaoConferenciaEventRepository extends SocketEventRepository {
  static final instancia = FinalizacaoConferenciaEventRepository._();

  FinalizacaoConferenciaEventRepository._() {
    bind('conferencia.finalizar.listen', Event.update);
  }
}

/// Identidade congelada para uma confirmação. A recuperação só faz consultas.
class FinalizacaoConferenciaRepository {
  final AppSocketConfig socket;
  final String sessao;
  final Map<String, int> _ids;
  final String operacao = const Uuid().v4();

  FinalizacaoConferenciaRepository({
    required this.socket,
    required this.sessao,
    required int empresa,
    required int conferencia,
    required int separacao,
    required int percurso,
    required int usuario,
  }) : _ids = {
         'CodEmpresa': empresa,
         'CodConferir': conferencia,
         'CodSepararEstoque': separacao,
         'CodCarrinhoPercurso': percurso,
         'CodUsuario': usuario,
       };

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  bool _valido(dynamic r, {required bool propria}) {
    if (r is! Map ||
        r.length != _ids.length + 2 ||
        r['Situacao'] != 'CONFERIDO' ||
        r['Operacao'] is! String ||
        !_uuid.hasMatch(r['Operacao'])) {
      return false;
    }
    final mesma = r['Operacao'].toString().toLowerCase() == operacao;
    if (propria && !mesma) return false;
    return _ids.entries.every((e) {
      final valor = r[e.key];
      return valor is int &&
          valor > 0 &&
          valor <= 2147483647 &&
          (valor == e.value || (!mesma && e.key == 'CodUsuario'));
    });
  }

  Future<void> executar() async {
    if (sessao.isEmpty ||
        socket.sessionId != sessao ||
        _ids.values.any((n) => n <= 0 || n > 2147483647)) {
      throw AppError('Confira a sessão e a identificação da conferência.');
    }
    final resposta = await socket.request(
      eventSuffix: 'conferencia.finalizar',
      payload: {
        'Mutation': [
          {..._ids, 'Operacao': operacao},
        ],
      },
    );
    final rows = resposta['Mutation'];
    if (socket.sessionId != sessao ||
        resposta['Session'] != sessao ||
        rows is! List ||
        !_valido(rows.singleOrNull, propria: true)) {
      socket.recovery.mutationUncertain();
      throw AppError(
        '[50092] Recibo incompatível com a finalização da conferência.',
      );
    }
    socket.mutationOperation.recorded();
  }

  Future<void> verificarRecibo({
    required bool fechado,
    required bool confirmado,
  }) async {
    final atual = socket.sessionId;
    final resposta = await socket.request(
      eventSuffix: 'conferencia.finalizar.recibo',
      payload: {
        'Where': [
          for (final campo in ['CodEmpresa', 'CodConferir'])
            {'key': campo, 'value': _ids[campo]},
        ],
      },
    );
    final rows = resposta['Data'];
    if (atual == null ||
        atual != socket.sessionId ||
        resposta['Session'] != atual ||
        rows is! List ||
        (fechado
            ? !_valido(rows.singleOrNull, propria: confirmado)
            : rows.isNotEmpty)) {
      throw AppError(
        '[50092] O recibo não confirma o estado do documento e do percurso.',
      );
    }
  }
}
