import '../../app/app_error.dart';
import '../../app/app_socket_config.dart';

/// Identidade imutável que sobrevive à troca de sessão.
class OperacaoCarrinhoSE {
  final String canal;
  final Map<String, Object> chave;
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  OperacaoCarrinhoSE(this.canal, Map<String, Object> identidade)
    : chave = Map.unmodifiable(identidade) {
    final item = chave['ItemCarrinhoPercurso'];
    final id = chave['Operacao'];
    if (chave.length != 7 ||
        !AppSocketConfig.resolucoesSE.contains('$canal.resolver') ||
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
      throw AppError('[50092] Identificação inválida da operação do carrinho.');
    }
  }

  bool corresponde(Object? linha) =>
      linha is Map &&
      linha.length == 8 &&
      chave.entries.every((e) {
        final valor = linha[e.key];
        if (e.key == 'Operacao') {
          return valor is String &&
              valor.toLowerCase() == e.value.toString().toLowerCase();
        }
        return valor == e.value && (e.value is! int || valor is int);
      });

  Future<Map> _executar(
    AppSocketConfig socket,
    String evento,
    Map<String, Object> dados,
  ) async {
    final sessao = socket.sessionId;
    if (sessao == null || sessao.isEmpty) {
      throw AppError('Reconecte para conferir o carrinho.');
    }
    if (evento == canal) {
      AppSocketConfig.validarPacoteSocket(evento, sessao, {
        'Mutation': [dados],
      });
    }
    final resposta = await socket.request(
      eventSuffix: evento,
      payload: {
        'Mutation': [dados],
      },
    );
    final lista = resposta['Mutation'];
    final linha = lista is List ? lista.singleOrNull : null;
    if (socket.sessionId != sessao ||
        resposta['Session'] != sessao ||
        linha is! Map ||
        !corresponde(linha)) {
      socket.recovery.mutationUncertain();
      throw AppError(
        '[50092] Recibo divergente. Confira a operação do carrinho.',
      );
    }
    return linha;
  }

  /// O servidor confirma o commit ou impede definitivamente a aplicação deste UUID.
  Future<bool> resolver(AppSocketConfig socket) async {
    final linha = await _executar(socket, '$canal.resolver', chave);
    final aplicada = linha['Aplicada'];
    if (aplicada is! bool) {
      throw AppError('[50092] Resolução do carrinho inválida.');
    }
    return aplicada;
  }

  Future<void> encerrar(
    AppSocketConfig socket,
    String versao,
    List<Map<String, dynamic>> itens,
  ) async {
    final cancelar = canal == 'separacao.carrinho.cancelar';
    if (!cancelar && canal != 'separacao.carrinho.salvar') {
      throw AppError('Ação inválida para o encerramento do carrinho.');
    }
    final linha = await _executar(socket, canal, {
      ...chave,
      'VersaoEdicao': versao,
      (cancelar ? 'Quebras' : 'Itens'): itens,
    });
    if (linha['Situacao'] != (cancelar ? 'CANCELADA' : 'SEPARADO')) {
      socket.recovery.mutationUncertain();
      throw AppError(
        '[50092] Situação divergente após o encerramento do carrinho.',
      );
    }
    socket.mutationOperation.recorded();
  }
}
