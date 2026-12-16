import 'package:flutter/foundation.dart' show mapEquals;

import '../../app/app_error.dart';
import '../../app/app_socket_config.dart';
import 'recuperacao_carrinho_repository.dart';

const _evento = 'separacao.carrinho.recuperar';

Never _invalida() => throw AppError(
  '[50092] A revisão do F11 diverge da recuperação confirmada. Confira o histórico do carrinho.',
);

class RevisaoRecuperacao {
  final TentativaRecuperacao tentativa;
  final DestinoRecuperado? destino;
  final PlanoRecuperacao itens;
  final bool revisada, alterada;
  String get operacao => (tentativa.chave['Operacao'] as String).toLowerCase();

  RevisaoRecuperacao._(
    this.tentativa,
    this.destino,
    this.itens,
    this.revisada,
    this.alterada,
  );

  // Decisão negativa ou operação antiga sem plano auditado.
  RevisaoRecuperacao.semPlano(
    TentativaRecuperacao tentativa,
    DestinoRecuperado? destino,
  ) : this._(tentativa, destino, const {}, false, true);

  void conferir(PlanoRecuperacao plano, {required bool comIdentidade}) {
    if (comIdentidade
        ? !mapEquals(plano, itens)
        : plano.length != itens.length ||
              !plano.keys.every(itens.containsKey)) {
      _invalida();
    }
  }
}

class RevisaoRecuperacaoRepository {
  final AppSocketConfig socket;
  final int empresa, documento, usuario;
  RevisaoRecuperacaoRepository(
    this.socket,
    this.empresa,
    this.documento,
    this.usuario,
  );

  Map<String, Object> _chave(String? operacao) => {
    'CodEmpresa': empresa,
    'CodSepararEstoque': documento,
    'CodUsuario': usuario,
    'Operacao': ?operacao,
  };

  Future<List<RevisaoRecuperacao>> _consultar(
    TentativaRecuperacao? tentativa,
  ) async {
    final sessao = socket.sessionId;
    final servidor = socket.servidor;
    final resposta = await socket.request(
      eventSuffix: '$_evento.revisao',
      payload: {
        'Where': [
          for (final e in _chave(
            tentativa?.chave['Operacao'] as String?,
          ).entries)
            {'key': e.key, 'value': e.value},
        ],
      },
    );
    final dados = resposta['Data'];
    if (sessao == null ||
        sessao != socket.sessionId ||
        servidor != socket.servidor ||
        dados is! List ||
        (tentativa != null && dados.length > 1)) {
      _invalida();
    }
    final vistos = <String>{};
    final lista = <RevisaoRecuperacao>[];
    for (final linha in dados) {
      if (linha is! Map ||
          linha.length != 4 ||
          linha['Revisada'] is! bool ||
          linha['Alterada'] is! bool ||
          (tentativa == null && linha['Revisada'] == true)) {
        _invalida();
      }
      final recibo = linha['Recibo'];
      if (recibo is! Map) _invalida();
      final itens = lerPlanoRecuperacao(linha['Itens'], comIdentidade: true);
      final total = itens.values.whereType<String>().length;
      final id =
          tentativa ??
          TentativaRecuperacao({
            ..._chave(null),
            for (final k in [
              'CodCarrinho',
              'CodSepararEstoqueOrigem',
              'CodCarrinhoPercursoOrigem',
              'ItemCarrinhoPercursoOrigem',
              'Operacao',
            ])
              k: recibo[k] ?? _invalida(),
          }, total);
      final destino = id.validarRecibo(recibo);
      final revisao = RevisaoRecuperacao._(
        id,
        destino,
        itens,
        linha['Revisada'],
        linha['Alterada'],
      );
      if (total != id.total ||
          !vistos.add(revisao.operacao) ||
          !_chave(null).entries.every((e) => id.chave[e.key] == e.value)) {
        _invalida();
      }
      lista.add(revisao);
    }
    return lista;
  }

  Future<List<RevisaoRecuperacao>> pendentes() => _consultar(null);

  Future<RevisaoRecuperacao> consultar(
    TentativaRecuperacao tentativa,
    DestinoRecuperado destino, {
    bool legado = false,
  }) async {
    final dados = await _consultar(tentativa);
    if (legado && dados.isEmpty) {
      return RevisaoRecuperacao.semPlano(tentativa, destino);
    }
    if (dados.isEmpty || dados.single.destino != destino) _invalida();
    return dados.single;
  }

  Future<void> registrarCiencia(RevisaoRecuperacao revisao) async {
    final chave = _chave(revisao.operacao);
    if (revisao.itens.isEmpty ||
        revisao.revisada ||
        !_chave(null).entries
            .every((e) => revisao.tentativa.chave[e.key] == e.value)) {
      _invalida();
    }
    final sessao = socket.sessionId;
    final servidor = socket.servidor;
    final resposta = await socket.request(
      eventSuffix: '$_evento.revisar',
      payload: {
        'Mutation': [chave],
      },
    );
    final dados = resposta['Mutation'];
    if (sessao == null ||
        sessao != socket.sessionId ||
        servidor != socket.servidor ||
        dados is! List ||
        dados.length != 1 ||
        dados.single is! Map) {
      _invalida();
    }
    final linha = dados.single as Map;
    if (linha.length != 5 ||
        linha['Revisada'] != true ||
        linha['Operacao'] is! String ||
        linha['Operacao'].toLowerCase() != revisao.operacao ||
        !_chave(null).entries
            .every((e) => linha[e.key] is int && linha[e.key] == e.value)) {
      _invalida();
    }
  }
}
