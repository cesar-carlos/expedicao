import 'package:uuid/uuid.dart';

import '../model/expedicao_situacao_model.dart';
import '../app/app_error.dart';
import '../app/app_socket_config.dart';

/// Identidade congelada para uma confirmação. A recuperação só faz consultas.
class FinalizacaoDocumentoRepository {
  final AppSocketConfig socket;
  final String sessao;
  final String? versaoPausa;
  final Map<String, int> _ids;
  final String operacao;

  FinalizacaoDocumentoRepository({
    required this.socket,
    required this.sessao,
    required int empresa,
    int? conferencia,
    this.versaoPausa,
    String? operacao,
    required int separacao,
    required int percurso,
    required int usuario,
  }) : operacao = operacao ?? const Uuid().v4(),
       _ids = {
         'CodEmpresa': empresa,
         'CodConferir': ?conferencia,
         'CodSepararEstoque': separacao,
         'CodCarrinhoPercurso': percurso,
         'CodUsuario': usuario,
       };

  bool get _co => _ids.containsKey('CodConferir');
  String get _evento => _co ? 'conferencia.finalizar' : 'separacao.finalizar';
  String? _situacao;
  String? get situacao => _situacao;

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  bool _valido(dynamic r, {required bool propria}) {
    if (r is! Map ||
        r.length != _ids.length + 2 ||
        (_co
            ? r['Situacao'] != 'CONFERIDO'
            : !ExpedicaoSituacaoModel.resultadosSeparacao.contains(
                r['Situacao'],
              )) ||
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

  Map<String, dynamic> get dados => {
    ..._ids,
    'Operacao': operacao,
    if (versaoPausa != null) ...{
      'RetomarPausa': true,
      'VersaoPausa': versaoPausa,
    },
  };

  Future<void> executar() async {
    if ((versaoPausa != null &&
            (!_co || !RegExp(r'^[A-F0-9]{64}$').hasMatch(versaoPausa!))) ||
        sessao.isEmpty ||
        socket.sessionId != sessao ||
        _ids.values.any((n) => n <= 0 || n > 2147483647)) {
      throw AppError('Confira a sessão e a identificação do documento.');
    }
    final resposta = await socket.request(
      eventSuffix: _evento,
      payload: {
        'Mutation': [dados],
      },
    );
    final rows = resposta['Mutation'];
    if (socket.sessionId != sessao ||
        resposta['Session'] != sessao ||
        rows is! List ||
        !_valido(rows.singleOrNull, propria: true)) {
      socket.recovery.mutationUncertain();
      throw AppError(
        '[50092] Recibo incompatível com a finalização do documento.',
      );
    }
    _situacao = rows.single['Situacao'] as String;
    socket.mutationOperation.recorded();
  }

  /// Só atribui o fechamento ao operador local se o UUID for o da confirmação.
  Future<bool> verificarRecibo({
    required bool fechado,
    required bool confirmado,
    String? esperado,
  }) async {
    final atual = socket.sessionId;
    final resposta = await socket.request(
      eventSuffix: '$_evento.recibo',
      payload: {
        'Where': [
          for (final campo in [
            'CodEmpresa',
            _co ? 'CodConferir' : 'CodSepararEstoque',
          ])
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
            ? !_valido(rows.singleOrNull, propria: confirmado) ||
                  (esperado != null && rows.single['Situacao'] != esperado) ||
                  (_situacao != null && rows.single['Situacao'] != _situacao)
            : rows.isNotEmpty)) {
      throw AppError(
        '[50092] O recibo não confirma o estado do documento e do percurso.',
      );
    }
    return fechado &&
        rows.single['Operacao'].toString().toLowerCase() == operacao;
  }
}
