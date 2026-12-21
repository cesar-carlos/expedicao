import '../../app/app_error.dart';
import '../../app/app_socket_config.dart';

class AberturaCarrinhoRepository {
  final AppSocketConfig socket;
  AberturaCarrinhoRepository(this.socket);

  static final _versao = RegExp(r'^[0-9A-F]{64}$');
  static bool _item(dynamic value) =>
      value is String &&
      RegExp(r'^[0-9]{5}$').hasMatch(value) &&
      value != '00000';

  static Map _linha(dynamic rows, Map<String, int> chave, int campos) {
    if (rows is List && rows.length == 1 && rows.single is Map) {
      final linha = rows.single as Map;
      if (linha.length == campos &&
          chave.entries.every(
            (e) => linha[e.key] is int && linha[e.key] == e.value,
          )) {
        return linha;
      }
    }
    throw AppError('[50092] Resposta incompatível com o carrinho selecionado.');
  }

  Future<String> consultarVersao(int empresa, int carrinho) async {
    final cadastro = {'CodEmpresa': empresa, 'CodCarrinho': carrinho};
    final contexto = await socket.request(
      eventSuffix: 'separacao.carrinho.contexto',
      payload: {
        'Where': [
          for (final e in cadastro.entries) {'key': e.key, 'value': e.value},
        ],
      },
    );
    final versao = _linha(contexto['Data'], cadastro, 3)['VersaoCarrinho'];
    if (versao is! String || !_versao.hasMatch(versao)) {
      throw AppError('[50092] Versão inválida do carrinho. Atualize os dados.');
    }
    return versao;
  }

  Future<({int percurso, String item})> executar({
    required int empresa,
    required int documento,
    required int carrinho,
    required int percurso,
    required int usuario,
    bool conferencia = false,
    bool retomarPausa = false,
    String? item,
    void Function()? antesDeEnviar,
  }) async {
    if ((conferencia && item != null) || (!conferencia && retomarPausa)) {
      throw AppError('Operação inválida para a conferência.');
    }
    final cadastro = {'CodEmpresa': empresa, 'CodCarrinho': carrinho};
    final chave = {
      ...cadastro,
      if (conferencia)
        'CodConferir': documento
      else
        'CodSepararEstoque': documento,
      'CodCarrinhoPercurso': percurso,
    };
    final sessao = socket.sessionId;
    if (usuario <= 0 ||
        chave.values.any((v) => v <= 0) ||
        (item != null && !_item(item))) {
      throw AppError(
        'Confira a identificação do operador, do carrinho e do percurso.',
      );
    }
    final versao = await consultarVersao(empresa, carrinho);
    if (conferencia && sessao != socket.sessionId) {
      throw AppError('Sessão alterada. Confira o carrinho.');
    }
    antesDeEnviar?.call();
    final resposta = await socket.request(
      eventSuffix: item != null
          ? 'separacao.carrinho.reabrir'
          : conferencia
          ? 'conferencia.carrinho.abrir'
          : 'separacao.carrinho.abrir',
      payload: {
        'Mutation': [
          {
            ...chave,
            'CodUsuario': usuario,
            'VersaoCarrinho': versao,
            if (retomarPausa) 'RetomarPausa': true,
            'ItemCarrinhoPercurso': ?item,
          },
        ],
      },
    );
    try {
      final recibo = _linha(resposta['Mutation'], {
        ...chave,
        if (conferencia) 'CodUsuario': usuario,
      }, conferencia ? 7 : 6);
      final destino = recibo['CodCarrinhoPercurso'];
      if (destino is! int || destino <= 0) {
        throw AppError('[50092] Percurso inválido no recibo do carrinho.');
      }
      final recebido = recibo['ItemCarrinhoPercurso'];
      if (!_item(recebido) ||
          (item != null && recebido != item) ||
          recibo['Situacao'] != (conferencia ? 'CONFERINDO' : 'SEPARANDO')) {
        throw AppError(
          '[50092] A abertura do estágio não foi confirmada. Releia o carrinho.',
        );
      }
      socket.mutationOperation.recorded();
      return (percurso: destino, item: recebido as String);
    } catch (_) {
      socket.recovery.mutationUncertain();
      rethrow;
    }
  }
}
