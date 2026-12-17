import 'package:flutter/foundation.dart' show mapEquals;

import '../../model/retirada_recuperacao.dart';
import '../../app/app_error.dart';
import '../../app/app_socket_config.dart';
import 'recuperacao_carrinho_repository.dart';

const _evento = 'separacao.carrinho.recuperar';

Never _invalida() => throw AppError(
  '[50092] A revisão do F11 diverge da recuperação confirmada. Confira o histórico do carrinho.',
);

String _versao(Object? valor) =>
    valor is String && RegExp(r'^[A-F0-9]{64}$').hasMatch(valor)
    ? valor
    : _invalida();

Map<ItemRecuperacao, String> _retiradas(
  PlanoRecuperacao plano,
  dynamic linhas,
) {
  final sobras = {
    for (final item in plano.keys)
      if (item.retirar != '0.0000') (item.produto, item.unidade): item,
  };
  if (linhas is! List || linhas.length != sobras.length) _invalida();
  final resultado = <ItemRecuperacao, String>{};
  for (final linha in linhas) {
    if (linha is! Map ||
        linha.length != 3 ||
        linha['CodProduto'] is! int ||
        linha['CodUnidadeMedida'] is! String) {
      _invalida();
    }
    final item = sobras.remove((
      linha['CodProduto'],
      linha['CodUnidadeMedida'],
    ));
    final total = linha['QuantidadeRetirada'];
    if (item == null ||
        total is! String ||
        RetiradaRecuperacao.ler(item.retirar, total) == null) {
      _invalida();
    }
    resultado[item] = total;
  }
  return Map.unmodifiable(resultado);
}

class RevisaoRecuperacao {
  final TentativaRecuperacao tentativa;
  final DestinoRecuperado? destino;
  final PlanoRecuperacao itens;
  final bool revisada, alterada;
  final String versao;
  final bool emUso, minhaSessao, podeRevisar, teveReserva;
  final int segundosReserva;
  bool get reservadaPorOutra => emUso && !minhaSessao;
  final Map<ItemRecuperacao, String> retiradas;
  // Com histórico alterado e sobra, até o autor precisa de supervisão.
  bool get exigeSupervisao => alterada && retiradas.isNotEmpty;
  bool get completa =>
      alterada || retiradas.entries.every((e) => e.key.retirar == e.value);
  RetiradaRecuperacao? progresso(ItemRecuperacao item) {
    final total = retiradas[item];
    return total == null ? null : RetiradaRecuperacao.ler(item.retirar, total);
  }

  String get operacao => (tentativa.chave['Operacao'] as String).toLowerCase();

  RevisaoRecuperacao._(
    this.tentativa,
    this.destino,
    this.itens,
    this.revisada,
    this.alterada,
    this.versao,
    this.emUso,
    this.minhaSessao,
    this.retiradas,
    this.podeRevisar,
    this.segundosReserva,
    this.teveReserva,
  );

  // Decisão negativa ou operação antiga sem plano auditado.
  RevisaoRecuperacao.semPlano(
    TentativaRecuperacao tentativa,
    DestinoRecuperado? destino,
  ) : this._(
        tentativa,
        destino,
        const {},
        false,
        true,
        '',
        false,
        false,
        const {},
        true,
        0,
        false,
      );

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
    this.usuario, {
    this.supervisao = false,
  });

  final bool supervisao;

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
          if (supervisao) {'key': 'Supervisao', 'value': 'S'},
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
          linha.length != 11 ||
          linha['TeveReserva'] is! bool ||
          (linha['EmUso'] == true && linha['TeveReserva'] != true) ||
          linha['PodeRevisar'] is! bool ||
          linha['SegundosReserva'] is! int ||
          linha['SegundosReserva'] < 0 ||
          linha['SegundosReserva'] > 120 ||
          (linha['SegundosReserva'] > 0) != linha['EmUso'] ||
          linha['EmUso'] is! bool ||
          linha['MinhaSessao'] is! bool ||
          (linha['MinhaSessao'] == true && linha['EmUso'] != true) ||
          (linha['EmUso'] == true && linha['Revisada'] == true) ||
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
        _versao(linha['VersaoRevisao']),
        linha['EmUso'],
        linha['MinhaSessao'],
        _retiradas(itens, linha['Retiradas']),
        linha['PodeRevisar'],
        linha['SegundosReserva'],
        linha['TeveReserva'],
      );
      if ((!revisao.teveReserva &&
              revisao.retiradas.values.any((q) => q != '0.0000')) ||
          total != id.total ||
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

  Future<RevisaoRecuperacao> reservar(RevisaoRecuperacao revisao) =>
      _alterar('reservar', revisao);
  Future<void> liberar(RevisaoRecuperacao revisao) async {
    await _alterar('liberar', revisao);
  }

  Future<RevisaoRecuperacao> progresso(
    RevisaoRecuperacao revisao,
    ItemRecuperacao item,
    String total,
  ) {
    if (revisao.alterada ||
        revisao.progresso(item)?.normalizarTotal(total) != total) {
      _invalida();
    }
    return _alterar('progresso', revisao, item: item, total: total);
  }

  Future<void> registrarCiencia(RevisaoRecuperacao revisao) async {
    if (!revisao.completa) _invalida();
    await _alterar('revisar', revisao);
  }

  Future<RevisaoRecuperacao> _alterar(
    String acao,
    RevisaoRecuperacao revisao, {
    ItemRecuperacao? item,
    String? total,
  }) async {
    final chave = _chave(revisao.operacao);
    if (revisao.itens.isEmpty ||
        revisao.revisada ||
        !_chave(null).entries
            .every((e) => revisao.tentativa.chave[e.key] == e.value)) {
      _invalida();
    }
    if (!revisao.podeRevisar && acao != 'liberar') {
      throw AppError('Solicite a conferência física a um supervisor.');
    }
    if (revisao.reservadaPorOutra) {
      throw AppError(
        'A revisão deste carrinho está aberta em outra estação. Aguarde a liberação antes de retirar produtos.',
      );
    }
    if (acao != 'reservar' && !revisao.minhaSessao) _invalida();
    final sessao = socket.sessionId;
    final servidor = socket.servidor;
    if (sessao == null) _invalida();
    final resposta = await socket.request(
      eventSuffix: '$_evento.$acao',
      payload: {
        'Mutation': [
          {
            ...chave,
            'VersaoRevisao': _versao(revisao.versao),
            if (item != null) ...{
              'CodProduto': item.produto,
              'CodUnidadeMedida': item.unidade,
              'QuantidadeRetirada': total,
            },
          },
        ],
      },
    );
    final dados = resposta['Mutation'];
    if (sessao != socket.sessionId ||
        servidor != socket.servidor ||
        dados is! List ||
        dados.length != 1 ||
        dados.single is! Map) {
      _invalida();
    }
    final linha = dados.single as Map;
    if (linha.length != 5 ||
        linha['Operacao'] is! String ||
        linha['Operacao'].toLowerCase() != revisao.operacao ||
        !_chave(null).entries
            .every((e) => linha[e.key] is int && linha[e.key] == e.value)) {
      _invalida();
    }
    if (acao == 'revisar') {
      if (linha['Revisada'] != true) _invalida();
      return revisao;
    }
    final versao = _versao(linha['VersaoRevisao']);
    if (versao == revisao.versao) _invalida();
    final reservada = acao != 'liberar';
    return RevisaoRecuperacao._(
      revisao.tentativa,
      revisao.destino,
      revisao.itens,
      false,
      revisao.alterada,
      versao,
      reservada,
      reservada,
      item == null
          ? revisao.retiradas
          : Map.unmodifiable({...revisao.retiradas, item: total!}),
      revisao.podeRevisar,
      reservada ? 120 : 0,
      true,
    );
  }
}
