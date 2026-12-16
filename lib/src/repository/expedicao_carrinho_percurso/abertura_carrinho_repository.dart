import 'package:uuid/uuid.dart';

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

  Future<({int percurso, String item})> executar({
    required int empresa,
    required int documento,
    required int carrinho,
    required int? percurso,
    required int usuario,
    bool conferencia = false,
    String? item,
    ({int percurso, String item})? origem,
    void Function()? antesDeEnviar,
  }) async {
    if (conferencia && (item != null || origem != null)) {
      throw AppError('Operação inválida para a conferência.');
    }
    // Somente o F11 inicial em AGUARDANDO deixa o destino para o servidor.
    if (percurso == null && (origem == null || item != null)) {
      throw AppError('Informe o percurso aberto para esta operação.');
    }
    final cadastro = {'CodEmpresa': empresa, 'CodCarrinho': carrinho};
    final chave = {
      ...cadastro,
      if (conferencia)
        'CodConferir': documento
      else
        'CodSepararEstoque': documento,
      'CodCarrinhoPercurso': ?percurso,
    };
    final sessao = socket.sessionId;
    if (origem != null &&
        (origem.percurso <= 0 ||
            !_item(origem.item) ||
            sessao == null ||
            sessao.trim().isEmpty ||
            (origem.percurso == percurso && origem.item == item))) {
      throw AppError('Confira a origem e a sessão da recuperação.');
    }
    if (usuario <= 0 ||
        chave.values.any((v) => v <= 0) ||
        (item != null && !_item(item))) {
      throw AppError(
        'Confira a identificação do operador, do carrinho e do percurso.',
      );
    }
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
    if ((conferencia || origem != null) && sessao != socket.sessionId) {
      throw AppError('Sessão alterada. Confira o carrinho.');
    }
    final recuperacao = <String, dynamic>{
      if (origem != null) ...{
        'CodCarrinhoPercursoOrigem': origem.percurso,
        'ItemCarrinhoPercursoOrigem': origem.item,
        'Operacao': const Uuid().v4(),
      },
    };
    antesDeEnviar?.call();
    final resposta = await socket.request(
      eventSuffix: switch ((origem != null, item != null)) {
        (true, true) => 'separacao.carrinho.recuperar.itens',
        (true, false) => 'separacao.carrinho.recuperar',
        (false, true) => 'separacao.carrinho.reabrir',
        (false, false) =>
          conferencia
              ? 'conferencia.carrinho.abrir'
              : 'separacao.carrinho.abrir',
      },
      payload: {
        'Mutation': [
          {
            ...chave,
            'CodUsuario': usuario,
            'VersaoCarrinho': versao,
            'ItemCarrinhoPercurso': ?item,
            ...recuperacao,
            if (origem != null) 'SessionId': sessao,
          },
        ],
      },
    );
    try {
      final recibo = _linha(resposta['Mutation'], {
        ...chave,
        if (conferencia) 'CodUsuario': usuario,
      }, conferencia ? 7 : (origem == null ? 6 : 10));
      final destino = recibo['CodCarrinhoPercurso'];
      if (destino is! int || destino <= 0) {
        throw AppError('[50092] Percurso inválido no recibo do carrinho.');
      }
      if (origem != null &&
          (recuperacao.entries.any((e) => recibo[e.key] != e.value) ||
              recibo['CodCarrinhoPercursoOrigem'] is! int ||
              recibo['ItensRecuperados'] is! int ||
              recibo['ItensRecuperados'] <= 0 ||
              recibo['ItensRecuperados'] > 99999 ||
              (origem.percurso == destino &&
                  recibo['ItemCarrinhoPercurso'] == origem.item))) {
        throw AppError(
          '[50092] Recuperação não confirmada. Confira o carrinho.',
        );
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
