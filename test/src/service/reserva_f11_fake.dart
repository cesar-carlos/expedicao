import 'package:flutter_test/flutter_test.dart';

import '../app/app_socket_recovery_test.dart' show MemorySocket;

class ReservaF11Fake {
  int sequencia = 1;
  String get versao =>
      sequencia.toRadixString(16).padLeft(64, '0').toUpperCase();
  bool teveReserva = false;
  String? _dona;
  String? get dona => _dona;
  set dona(String? valor) {
    if (valor != null) teveReserva = true;
    _dona = valor;
  }

  bool podeRevisar = true;
  int segundos = 120;
  bool perderProgresso = false;
  bool rejeitarReserva = false;
  final retiradas = <(int, String), String>{};

  Map<String, dynamic> campos(
    List<Map<String, dynamic>> itens,
    String? sessao,
    bool revisada,
  ) => {
    'TeveReserva': teveReserva || retiradas.isNotEmpty,
    'PodeRevisar': podeRevisar,
    'SegundosReserva': !revisada && dona != null ? segundos : 0,
    'VersaoRevisao': versao,
    'EmUso': !revisada && dona != null,
    'MinhaSessao': !revisada && dona != null && dona == sessao,
    'Retiradas': [
      for (final item in itens)
        if (item['QuantidadeRetirar'] != '0.0000')
          {
            'CodProduto': item['CodProduto'],
            'CodUnidadeMedida': item['CodUnidadeMedida'],
            'QuantidadeRetirada':
                retiradas[(item['CodProduto'], item['CodUnidadeMedida'])] ??
                '0.0000',
          },
    ],
  };

  bool responder(
    MemorySocket socket,
    Map<String, dynamic> body,
    String evento,
  ) {
    final acao = evento.split('.').last;
    if (!['reservar', 'liberar', 'progresso', 'revisar'].contains(acao)) {
      return false;
    }
    final dados = Map<String, dynamic>.from(body['Mutation'].single);
    expectSync(dados.remove('VersaoRevisao'), versao);
    if (acao == 'reservar') {
      if (rejeitarReserva || (dona != null && dona != body['Session'])) {
        socket.reply(body, {
          'Error': ['[50092] Revisão já reservada.'],
        });
        return true;
      }
      dona = body['Session'];
    } else {
      expectSync(dona, body['Session']);
      if (acao == 'liberar' || acao == 'revisar') dona = null;
    }
    if (acao == 'revisar') return false;
    sequencia++;
    if (acao == 'progresso') {
      final int produto = dados.remove('CodProduto');
      final String unidade = dados.remove('CodUnidadeMedida');
      retiradas[(produto, unidade)] = dados.remove('QuantidadeRetirada');
      if (perderProgresso) {
        dona = null;
        socket.onclose('transport close');
        return true;
      }
    }
    expectSync(
      dados.keys,
      unorderedEquals([
        'CodEmpresa',
        'CodSepararEstoque',
        'CodUsuario',
        'Operacao',
      ]),
    );
    socket.reply(body, {
      'Mutation': [
        {...dados, 'VersaoRevisao': versao},
      ],
    });
    return true;
  }
}
