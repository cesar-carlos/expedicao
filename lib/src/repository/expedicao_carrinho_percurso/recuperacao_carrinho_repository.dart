import 'package:uuid/uuid.dart';

import '../../app/app_error.dart';
import '../../app/app_socket_config.dart';
import 'abertura_carrinho_repository.dart';

typedef DestinoRecuperado = ({int percurso, String item});
typedef ItemRecuperacao = ({
  int produto,
  String unidade,
  String recuperar,
  String retirar,
});

const _evento = 'separacao.carrinho.recuperar';
final _decimal = RegExp(r'^(0|[1-9][0-9]{0,23})\.[0-9]{4}$');
final _uuid = RegExp(
  r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
  caseSensitive: false,
);
bool _codigo(Object? valor) => valor is int && valor > 0;
bool _item(Object? valor) =>
    valor is String && valor != '00000' && RegExp(r'^\d{5}$').hasMatch(valor);

Map _linha(dynamic linhas) {
  if (linhas is List && linhas.length == 1 && linhas.single is Map) {
    return linhas.single as Map;
  }
  throw AppError('[50092] Resposta inválida para a recuperação do carrinho.');
}

typedef PlanoRecuperacao = Map<ItemRecuperacao, String?>;

List<Map<String, Object?>> serializarPlano(
  PlanoRecuperacao itens, {
  required bool comIdentidade,
}) => [
  for (final e in itens.entries)
    {
      'CodProduto': e.key.produto,
      'CodUnidadeMedida': e.key.unidade,
      'QuantidadeRecuperar': e.key.recuperar,
      'QuantidadeRetirar': e.key.retirar,
      if (comIdentidade) 'Item': e.value,
    },
];

PlanoRecuperacao lerPlanoRecuperacao(
  dynamic grupos, {
  bool comIdentidade = false,
}) {
  if (grupos is! List || grupos.isEmpty || grupos.length > 99999) {
    throw AppError('[50092] Lista de produtos inválida na recuperação.');
  }
  final ids = <String>{};
  final chaves = <(int, String)>{};
  final itens = <ItemRecuperacao, String?>{};
  for (final grupo in grupos) {
    if (grupo
        case {
          'CodProduto': int produto,
          'CodUnidadeMedida': String unidade,
          'QuantidadeRecuperar': String recuperar,
          'QuantidadeRetirar': String retirar,
        }
        when grupo.length == (comIdentidade ? 5 : 4) &&
            produto > 0 &&
            unidade.trim().isNotEmpty &&
            unidade.length <= 6 &&
            _decimal.hasMatch(recuperar) &&
            _decimal.hasMatch(retirar) &&
            chaves.add((produto, unidade.trim().toUpperCase()))) {
      final id = grupo['Item'];
      if (comIdentidade &&
          (!grupo.containsKey('Item') ||
              (recuperar == '0.0000'
                  ? id != null
                  : !_item(id) || !ids.add(id)))) {
        throw AppError(
          '[50092] Identificação de leitura inválida na recuperação.',
        );
      }
      itens[(
            produto: produto,
            unidade: unidade,
            recuperar: recuperar,
            retirar: retirar,
          )] =
          id;
    } else {
      throw AppError('[50092] Produto inválido ou repetido na recuperação.');
    }
  }

  return Map.unmodifiable(itens);
}

/// As versões e a sessão são usadas somente enquanto a prévia está aberta.
class PreviaRecuperacao {
  final Map<String, Object> chave;
  final String _sessao, _servidor, _versao, _versaoPrevia;
  final List<ItemRecuperacao> itens;
  final int total, retiradas;
  int get carrinho => chave['CodCarrinho'] as int;
  int get origem => chave['CodSepararEstoqueOrigem'] as int;
  int get documento => chave['CodSepararEstoque'] as int;
  bool get iniciar => !chave.containsKey('CodCarrinhoPercurso');
  bool get interno => chave.containsKey('ItemCarrinhoPercurso');

  PreviaRecuperacao._(
    this.chave,
    this._sessao,
    this._servidor,
    this._versao,
    this._versaoPrevia,
    this.itens,
  ) : total = itens.where((i) => i.recuperar != '0.0000').length,
      retiradas = itens.where((i) => i.retirar != '0.0000').length;

  static Future<PreviaRecuperacao> consultar(
    AppSocketConfig socket, {
    required int empresa,
    required int documento,
    required int usuario,
    required int carrinho,
    required int documentoOrigem,
    required int percursoOrigem,
    required String itemOrigem,
    required int? percurso,
    required String? item,
  }) async {
    final servidor = socket.servidor;
    final sessao = socket.sessionId;
    final chave = <String, Object>{
      'CodEmpresa': empresa,
      'CodSepararEstoque': documento,
      'CodUsuario': usuario,
      'CodCarrinho': carrinho,
      'CodSepararEstoqueOrigem': documentoOrigem,
      'CodCarrinhoPercursoOrigem': percursoOrigem,
      'ItemCarrinhoPercursoOrigem': itemOrigem,
      'CodCarrinhoPercurso': ?percurso,
      'ItemCarrinhoPercurso': ?item,
    };
    if (sessao == null || sessao.trim().isEmpty || !_chaveValida(chave)) {
      throw AppError('Confira a origem, o destino e a sessão da recuperação.');
    }
    final versao = await AberturaCarrinhoRepository(socket)
        .consultarVersao(empresa, carrinho);
    void validarSessao() {
      if (socket.sessionId != sessao || socket.servidor != servidor) {
        throw AppError('A conexão mudou. Consulte novamente o carrinho.');
      }
    }

    validarSessao();
    final dados = await socket.request(
      eventSuffix: '$_evento.previa',
      payload: {
        'Where': [
          for (final e in chave.entries) {'key': e.key, 'value': e.value},
          {'key': 'VersaoCarrinho', 'value': versao},
        ],
      },
    );
    validarSessao();
    final linha = _linha(dados['Data']);
    final token = linha['VersaoPrevia'];
    final grupos = linha['Itens'];
    if (linha.length != 2 ||
        token is! String ||
        !RegExp(r'^[0-9A-F]{64}$').hasMatch(token) ||
        grupos is! List) {
      throw AppError(
        '[50092] Prévia de recuperação inválida. Confira o carrinho.',
      );
    }
    final itens = lerPlanoRecuperacao(grupos).keys;
    return PreviaRecuperacao._(
      Map.unmodifiable(chave),
      sessao,
      servidor,
      versao,
      token,
      List.unmodifiable(itens),
    );
  }

  TentativaRecuperacao? _confirmada;
  bool _enviada = false;
  TentativaRecuperacao confirmar() {
    if (_confirmada != null || total == 0) {
      throw AppError('Consulte novamente o saldo do carrinho.');
    }
    return _confirmada = TentativaRecuperacao({
      ...chave,
      'Operacao': const Uuid().v4(),
    }, total);
  }

  Future<DestinoRecuperado> enviar(
    AppSocketConfig socket,
    TentativaRecuperacao tentativa,
  ) async {
    if (_enviada ||
        !identical(tentativa, _confirmada) ||
        socket.sessionId != _sessao ||
        socket.servidor != _servidor) {
      throw AppError(
        'A prévia mudou ou a conexão foi interrompida. Confira o carrinho.',
      );
    }
    _enviada = true;
    final resposta = await socket.request(
      eventSuffix: interno ? '$_evento.itens' : _evento,
      payload: {
        'Mutation': [
          {
            ...tentativa.chave,
            'SessionId': _sessao,
            'VersaoCarrinho': _versao,
            'VersaoPrevia': _versaoPrevia,
          },
        ],
      },
    );
    try {
      final destino = tentativa.validarRecibo(_linha(resposta['Mutation']));
      socket.mutationOperation.recorded();
      return destino;
    } catch (_) {
      socket.recovery.mutationUncertain();
      rethrow;
    }
  }
}

bool _chaveValida(Map<String, Object> chave) {
  final percurso = chave['CodCarrinhoPercurso'];
  final item = chave['ItemCarrinhoPercurso'];
  return [
        'CodEmpresa',
        'CodSepararEstoque',
        'CodUsuario',
        'CodCarrinho',
        'CodSepararEstoqueOrigem',
        'CodCarrinhoPercursoOrigem',
      ].every((k) => _codigo(chave[k])) &&
      _item(chave['ItemCarrinhoPercursoOrigem']) &&
      (percurso == null || _codigo(percurso)) &&
      (item == null || (percurso != null && _item(item))) &&
      (percurso != chave['CodCarrinhoPercursoOrigem'] ||
          (chave['CodSepararEstoque'] == chave['CodSepararEstoqueOrigem'] &&
              item != chave['ItemCarrinhoPercursoOrigem']));
}

/// Identidade persistível da tentativa. Não contém sessão nem versões para reenvio.
class TentativaRecuperacao {
  final Map<String, Object> chave;
  final int total;
  TentativaRecuperacao(Map<String, Object> dados, this.total)
    : chave = Map.unmodifiable(dados) {
    if (!_chaveValida(chave) ||
        total < 1 ||
        total > 99999 ||
        chave.length !=
            8 +
                (chave.containsKey('CodCarrinhoPercurso') ? 1 : 0) +
                (chave.containsKey('ItemCarrinhoPercurso') ? 1 : 0) ||
        chave['Operacao'] is! String ||
        !_uuid.hasMatch(chave['Operacao'] as String)) {
      throw AppError('[50092] Identificação inválida da recuperação pendente.');
    }
  }

  DestinoRecuperado validarRecibo(dynamic recibo) {
    final percurso = recibo is Map ? recibo['CodCarrinhoPercurso'] : null;
    final item = recibo is Map ? recibo['ItemCarrinhoPercurso'] : null;
    if (recibo is! Map ||
        recibo.length != 11 ||
        !_codigo(percurso) ||
        !_item(item) ||
        recibo['Situacao'] != 'SEPARANDO' ||
        recibo['ItensRecuperados'] is! int ||
        recibo['ItensRecuperados'] != total ||
        recibo['Operacao'] is! String ||
        recibo['Operacao'].toLowerCase() !=
            chave['Operacao'].toString().toLowerCase() ||
        !chave.entries
            .where((e) => e.key != 'CodUsuario' && e.key != 'Operacao')
            .every(
              (e) =>
                  recibo[e.key] == e.value &&
                  (e.value is! int || recibo[e.key] is int),
            ) ||
        (percurso == chave['CodCarrinhoPercursoOrigem'] &&
            (item == chave['ItemCarrinhoPercursoOrigem'] ||
                chave['CodSepararEstoqueOrigem'] !=
                    chave['CodSepararEstoque']))) {
      throw AppError(
        '[50092] O recibo diverge da recuperação confirmada. Confira o carrinho.',
      );
    }
    return (percurso: percurso as int, item: item as String);
  }

  Future<DestinoRecuperado?> resolver(AppSocketConfig socket) async {
    final resposta = await socket.request(
      eventSuffix: '$_evento.resolver',
      payload: {
        'Mutation': [
          {
            for (final k in [
              'CodEmpresa',
              'CodSepararEstoque',
              'CodCarrinho',
              'CodUsuario',
              'Operacao',
            ])
              k: chave[k],
          },
        ],
      },
    );
    final linha = _linha(resposta['Mutation']);
    if (linha.length == 2 && linha.containsKey('Recibo')) {
      if (linha['Aplicada'] == true) return validarRecibo(linha['Recibo']);
      if (linha['Aplicada'] == false && linha['Recibo'] == null) return null;
    }
    throw AppError('[50092] O servidor não confirmou o resultado do F11.');
  }
}
