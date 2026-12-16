import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../app/app_error.dart';
import '../../model/expedicao_carrinho_percurso_estagio_model.dart';
import '../../app/app_socket_config.dart';
import '../../model/expedicao_carrinho_percurso_estagio_consulta_model.dart';

/// Versão do estágio antes da confirmação de F7, F8, salvamento ou cancelamento.
class EdicaoCarrinhoSeparacaoRepository {
  final AppSocketConfig socket;
  final String sessao;
  final Map<String, Object> _chave;

  EdicaoCarrinhoSeparacaoRepository(
    this.socket,
    ExpedicaoCarrinhoPercursoEstagioConsultaModel etapa,
  ) : sessao = socket.sessionId ?? '',
      _chave = {
        'CodEmpresa': etapa.codEmpresa,
        'CodSepararEstoque': etapa.codOrigem,
        'CodCarrinhoPercurso': etapa.codCarrinhoPercurso,
        'CodCarrinho': etapa.codCarrinho,
        'ItemCarrinhoPercurso': etapa.item,
      } {
    if (sessao.trim().isEmpty ||
        sessao.length > 1000 ||
        _chave.values.whereType<int>().any((id) => id <= 0) ||
        etapa.origem != 'SE' ||
        etapa.situacao != 'SEPARANDO' ||
        !RegExp(r'^\d{5}$').hasMatch(etapa.item) ||
        etapa.item == '00000') {
      throw AppError('[50092] Confira o estágio e a sessão do carrinho.');
    }
  }

  EdicaoCarrinhoSeparacaoRepository.pendencia(
    this.socket,
    ExpedicaoCarrinhoPercursoEstagioModel etapa,
  ) : sessao = socket.sessionId ?? '',
      _chave = {
        'CodEmpresa': etapa.codEmpresa,
        'CodSepararEstoque': etapa.codOrigem,
        'CodCarrinhoPercurso': etapa.codCarrinhoPercurso,
        'CodCarrinho': etapa.codCarrinho,
        'ItemCarrinhoPercurso': etapa.item,
      };

  bool _corresponde(Object? linha, Map<String, Object> chave) =>
      linha is Map &&
      linha.length == chave.length + 1 &&
      chave.entries.every(
        (e) =>
            linha[e.key] == e.value && (e.value is! int || linha[e.key] is int),
      );

  Future<String> consultarVersao() async {
    final versao = await _consultar(_chave, 'VersaoEdicao');
    if (versao is! String || !RegExp(r'^[0-9A-F]{64}$').hasMatch(versao)) {
      throw AppError('[50092] Versão de edição inválida. Atualize o carrinho.');
    }
    return versao;
  }

  Future<bool> reaberto(int usuario, String anterior) async {
    final valor = await _consultar({
      ..._chave,
      'CodUsuario': usuario,
      'VersaoAnterior': anterior,
    }, 'Reaberto');
    if (valor is! bool) {
      throw AppError('[50092] Histórico de reabertura inválido.');
    }
    return valor;
  }

  Future<Object?> _consultar(Map<String, Object> chave, String campo) async {
    if (sessao.isEmpty || socket.sessionId != sessao) {
      throw AppError('Sessão de edição alterada.');
    }
    final resposta = await socket.request(
      eventSuffix: 'separacao.carrinho.edicao',
      payload: {
        'Where': [
          for (final e in chave.entries) {'key': e.key, 'value': e.value},
        ],
      },
    );
    final lista = resposta['Data'];
    final linha = lista is List ? lista.singleOrNull : null;
    if (socket.sessionId != sessao ||
        resposta['Session'] != sessao ||
        !_corresponde(linha, chave) ||
        linha is! Map ||
        !linha.containsKey(campo)) {
      throw AppError(
        '[50092] Resposta de edição inválida. Atualize o carrinho.',
      );
    }
    return linha[campo];
  }

  OperacaoLote prepararLote({
    required bool reconferir,
    required int usuario,
    required String versao,
    required List<Map<String, Object>> itens,
  }) {
    if (sessao != socket.sessionId ||
        socket.recovery.blocksMutation ||
        !RegExp(r'^[0-9A-F]{64}$').hasMatch(versao)) {
      throw AppError('[50092] Confira a sessão e o lote antes de continuar.');
    }
    final operacao = OperacaoLote(reconferir, {
      ..._chave,
      'CodUsuario': usuario,
      'Operacao': const Uuid().v4(),
    }, itens.length);
    operacao.validarTamanho(sessao, versao, itens);
    return operacao;
  }
}

/// Identidade persistível. Nunca contém leituras nem instruções para reenvio.
class OperacaoLote {
  final bool reconferir;
  final Map<String, Object> chave;
  final int total;
  String get acao => reconferir ? 'F8' : 'F7';
  String get canal =>
      'separacao.carrinho.${reconferir ? "reconferirTudo" : "separarTudo"}';
  String get contador => reconferir ? 'ItensRemovidos' : 'ItensAdicionados';
  static const limiteBytes = 8 * 1024 * 1024;
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  OperacaoLote(this.reconferir, Map<String, Object> identidade, this.total)
    : chave = Map.unmodifiable(identidade) {
    final item = chave['ItemCarrinhoPercurso'];
    final id = chave['Operacao'];
    if (chave.length != 7 ||
        total < 1 ||
        total > 99999 ||
        [
          'CodEmpresa',
          'CodSepararEstoque',
          'CodCarrinhoPercurso',
          'CodCarrinho',
          'CodUsuario',
        ].any((k) {
          final v = chave[k];
          return v is! int || v <= 0;
        }) ||
        item is! String ||
        !RegExp(r'^[0-9]{5}$').hasMatch(item) ||
        item == '00000' ||
        id is! String ||
        !_uuid.hasMatch(id)) {
      throw AppError(
        '[50092] Identificação ou quantidade de leituras do lote inválida.',
      );
    }
  }

  Map<String, dynamic> _pedido(
    String versao,
    List<Map<String, Object>> itens,
  ) => {
    'Mutation': [
      {...chave, 'VersaoEdicao': versao, 'Itens': itens},
    ],
  };

  // O Flutter envia o JSON como texto dentro do pacote 42 do WebSocket.
  void validarTamanho(
    String sessao,
    String versao,
    List<Map<String, Object>> itens,
  ) {
    final texto = jsonEncode({
      ..._pedido(versao, itens),
      'Session': sessao,
      'ResponseIn': chave['Operacao'],
    });
    final tamanho =
        2 + utf8.encode(jsonEncode(['$sessao $canal', texto])).length;
    if (tamanho > limiteBytes) {
      throw AppError(
        'O lote excede 8 MiB. Nenhum item foi enviado. Confira o documento com o responsável.',
      );
    }
  }

  bool _valido(Object? linha) =>
      linha is Map &&
      linha.length == 8 &&
      linha[contador] is int &&
      linha[contador] == total &&
      chave.entries.every((e) {
        final valor = linha[e.key];
        if (e.key == 'Operacao') {
          return valor is String &&
              valor.toLowerCase() == e.value.toString().toLowerCase();
        }
        return valor == e.value && (e.value is! int || valor is int);
      });

  Future<void> enviar(
    AppSocketConfig socket,
    String sessao,
    String versao,
    List<Map<String, Object>> itens,
  ) async {
    if (socket.sessionId != sessao ||
        socket.recovery.blocksMutation ||
        itens.length != total) {
      throw AppError('[50092] A sessão ou o lote mudou.');
    }
    final resposta = await socket.request(
      eventSuffix: canal,
      payload: _pedido(versao, itens),
    );
    final lista = resposta['Mutation'];
    if (socket.sessionId != sessao ||
        resposta['Session'] != sessao ||
        lista is! List ||
        !_valido(lista.singleOrNull)) {
      socket.recovery.mutationUncertain();
      throw AppError('[50092] Recibo do lote divergente. Confira o carrinho.');
    }
    socket.mutationOperation.recorded();
  }

  Future<bool> consultar(AppSocketConfig socket) async {
    final sessao = socket.sessionId;
    if (sessao == null || sessao.isEmpty) {
      throw AppError('Reconecte para consultar o lote.');
    }
    final resposta = await socket.request(
      eventSuffix: '$canal.recibo',
      payload: {
        'Where': [
          for (final e in chave.entries) {'key': e.key, 'value': e.value},
        ],
      },
    );
    final dados = resposta['Data'];
    if (socket.sessionId != sessao ||
        resposta['Session'] != sessao ||
        dados is! List ||
        (dados.isNotEmpty && !_valido(dados.singleOrNull))) {
      throw AppError('[50092] Recibo do $acao divergente. Confira o carrinho.');
    }
    return dados.isNotEmpty;
  }
}
