import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:socket_io_client/src/manager.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';

class MemorySocket extends io.Socket {
  final sent = <Map<String, dynamic>>[];
  void Function(Map<String, dynamic>)? respond;

  MemorySocket()
    : super(
        Manager(
          uri: 'http://localhost',
          options: {'autoConnect': false, 'reconnection': false},
        ),
        '/',
        {},
      );

  @override
  void emit(String event, [dynamic data]) {
    final body = Map<String, dynamic>.from(jsonDecode(data as String) as Map);
    sent.add({'event': event, ...body});
    respond?.call(body);
  }

  @override
  void packet(Map packet) {} // Sem rede ou servidor real.

  // Eco normal do servidor. Campos fornecidos pelo teste prevalecem.
  void reply(Map<String, dynamic> body, Object response) {
    replyRaw(
      body,
      response is Map
          ? {
              'Session': body['Session'],
              'ResponseIn': body['ResponseIn'],
              ...response,
            }
          : response,
    );
  }

  void replyRaw(Map<String, dynamic> body, Object response) {
    emitEvent([body['ResponseIn'], response]);
  }
}

class _ServidorTeste extends AppSocketConfig {
  _ServidorTeste(MemorySocket socket) : super(socketFactory: (_, _) => socket);
  @override
  String servidor = 'http://LOCALHOST:3001';
}

void main() {
  late MemorySocket socket;
  late AppSocketConfig config;
  var reads = 0;
  setUp(() {
    reads = 0;
    socket = MemorySocket();
    config = _ServidorTeste(socket);
    config.initSocket();
    config.recovery.register('documento', () async {
      reads++;
    });
    socket.onconnect('session-1', null);
  });
  tearDown(() {
    config.onClose();
  });

  Future<Map<String, dynamic>> mutate({
    Object mutation = const {'Item': '1'},
  }) => config.request(
    eventSuffix: 'separacao.item.insert',
    payload: {'Mutation': mutation},
    timeout: const Duration(milliseconds: 10),
  );

  const chave = {'CodEmpresa': 1, 'CodSepararEstoque': 71};
  const livre = {
    ...chave,
    'Situacao': 'SEPARANDO',
    'Bloqueado': false,
    'SegundosRestantes': 0,
  };
  for (final canal in [
    'separacao.falta.registro.listen',
    'separacao.falta.correcao.listen',
    'separacao.item.delete.listen',
  ]) {
    test(
      '$canal relê documento e carrinho da outra sessão sem reenvio',
      () async {
        final monitor = config.monitorarSE(1, 71, () {}, () {});
        var carrinho = 0;
        config.recovery.register('carrinho', () async {
          carrinho++;
        });
        void emitir({
          int empresa = 1,
          int doc = 71,
          String sessao = 'outra',
          String tipo = 'QE',
          bool erro = false,
          String uuid = '1b37ae03-588c-4e79-be98-7de14217b8a5',
        }) {
          socket.emitEvent([
            canal,
            jsonEncode({
              'Session': sessao,
              if (erro) 'Error': 'falha',
              'ResponseIn': 'resposta',
              'Mutation': [
                {
                  'CodEmpresa': empresa,
                  'CodSepararEstoque': doc,
                  'Item': '00001',
                  if (canal.contains('delete'))
                    'Situacao': tipo
                  else
                    'Operacao': uuid,
                },
              ],
            }),
          ]);
        }

        emitir(erro: true);
        emitir(empresa: 2);
        emitir(doc: 72);
        emitir(sessao: 'session-1');
        if (canal.contains('delete')) emitir(tipo: 'SP');
        expect(config.recovery.needsRefresh, isFalse);
        emitir();
        await config.recovery.refresh();
        emitir();
        await config.recovery.refresh();
        expect([reads, carrinho], [1, 1]);
        if (!canal.contains('delete')) {
          emitir(sessao: 'nova', uuid: '1B37AE03-588C-4E79-BE98-7DE14217B8A5');
          await config.recovery.refresh();
          expect([reads, carrinho], [1, 1]);
        }
        emitir(sessao: 'nova', uuid: '1b37ae03-588c-4e79-be98-7de14217b8a6');
        await config.recovery.refresh();
        expect([reads, carrinho], [2, 2]);
        expect(monitor.bloqueado, isTrue);
        expect(config.recovery.blocksMutation, isTrue);
        expect(socket.sent, isEmpty);
        config.removerMonitorSE(monitor);
        emitir(sessao: 'terceira');
        await config.recovery.refresh();
        expect(reads, 2);
      },
    );
  }

  test(
    'falha na releitura F9 mantém pendências e exige revisão sem emitir',
    () async {
      config.monitorarSE(1, 71, () {}, () {});
      var verificada = false;
      config.recovery.requireCheck(() async {
        verificada = true;
      });
      config.recovery.register(
        'carrinho',
        () async => throw AppError('offline'),
      );
      socket.emitEvent([
        'separacao.falta.registro.listen',
        {
          'Session': 'outra',
          'ResponseIn': 'resp',
          'Mutation': [
            {
              ...chave,
              'Item': '00001',
              'Operacao': '1b37ae03-588c-4e79-be98-7de14217b8a5',
            },
          ],
        },
      ]);
      await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
      expect(config.recovery.blocksMutation, isTrue);
      expect(verificada, isFalse);
      config.recovery.unregister('carrinho');
      await expectLater(
        config.recovery.beforeMutation(),
        throwsA(isA<AppError>()),
      );
      expect(verificada, isTrue);
      expect(socket.sent, isEmpty);
    },
  );

  final trava = {...livre, 'Bloqueado': true, 'SegundosRestantes': 10};
  void aviso(Map linha) => socket.emitEvent([
    'separacao.cancelamento.listen',
    jsonEncode({
      'Data': [linha],
    }),
  ]);

  test(
    'aviso perdido com sessão ativa impede bipagem na consulta preventiva',
    () async {
      final monitor = config.monitorarSE(1, 71, () {}, () {});
      socket.respond = (body) => socket.reply(body, {
        'Data': [livre],
      });
      await monitor.consultar();
      socket.respond = (body) => socket.reply(body, {
        'Data': [trava],
      });
      await expectLater(mutate(mutation: chave), throwsA(isA<AppError>()));
      expect(monitor.bloqueado, isTrue);
      expect(socket.sent, hasLength(2));
      expect(
        socket.sent.every(
          (p) => p['event'] == 'session-1 separacao.cancelamento.consulta',
        ),
        isTrue,
      );
      config.removerMonitorSE(monitor);
    },
  );

  test(
    'uma consulta por documento antes da emissão, inclusive em lote',
    () async {
      final monitor = config.monitorarSE(1, 71, () {}, () {});
      socket.respond = (body) => socket.reply(
        body,
        body.containsKey('Mutation')
            ? {'Mutation': body['Mutation']}
            : {
                'Data': [livre],
              },
      );
      await monitor.consultar();
      await mutate(mutation: [chave, chave]);
      expect(socket.sent.map((p) => p['event']), [
        'session-1 separacao.cancelamento.consulta',
        'session-1 separacao.cancelamento.consulta',
        'session-1 separacao.item.insert',
      ]);
    },
  );

  for (final estado in [
    'SEPARADO',
    'SEPARADO PARCIAL',
    'PENDENCIA ESTOQUE',
    'CONFERIDO',
    'EM PAUSA',
  ]) {
    testWidgets('sem reserva, $estado mantém a separação em consulta', (
      tester,
    ) async {
      String? local;
      final m = config.monitorarSE(
        1,
        71,
        () {},
        () {},
        aplicarSituacao: (s) => local = s,
      );
      final linha = {...livre, 'Situacao': estado};
      socket.respond = (body) => socket.reply(body, {
        'Data': [linha],
      });
      await m.consultar();
      expect(local, estado);
      expect(m.bloqueado, isTrue);
      aviso(trava);
      aviso(livre);
      aviso(livre);
      await tester.pump();
      expect(m.temporario, isFalse);
      expect(m.bloqueado, isTrue);
      aviso(trava);
      await tester.pump(const Duration(seconds: 10));
      expect(m.temporario, isFalse);
      expect(m.bloqueado, isTrue);
      m.desconectar();
      await m.consultar();
      expect(m.bloqueado, isTrue);
      await expectLater(mutate(mutation: chave), throwsA(isA<AppError>()));
      expect(socket.sent.where((p) => p.containsKey('Mutation')), isEmpty);
    });

    test(
      'consulta preventiva impede bipagem após mudança para $estado',
      () async {
        final m = config.monitorarSE(1, 71, () {}, () {});
        var atual = 'SEPARANDO';
        socket.respond = (body) => socket.reply(body, {
          'Data': [
            {...livre, 'Situacao': atual},
          ],
        });
        await m.consultar();
        atual = estado;
        await expectLater(mutate(mutation: chave), throwsA(isA<AppError>()));
        expect(m.bloqueado, isTrue);
        expect(socket.sent.where((p) => p.containsKey('Mutation')), isEmpty);
      },
    );
  }

  testWidgets(
    'pausa invalida liberação em curso e preserva a consulta após o prazo',
    (tester) async {
      final m = config.monitorarSE(1, 71, () {}, () {});
      aviso(trava);
      await tester.pump(const Duration(seconds: 10));
      final antiga = socket.sent.single;
      m.restringir('EM PAUSA');
      await tester.pump();
      socket.reply(antiga, {
        'Data': [livre],
      });
      await tester.pump();
      expect(m.bloqueado, isTrue);
      socket.reply(socket.sent.last, {
        'Data': [
          {...livre, 'Situacao': 'EM PAUSA'},
        ],
      });
      await tester.pump();
      expect(m.temporario, isFalse);
      expect(m.bloqueado, isTrue);
      socket.respond = (body) => socket.reply(body, {
        'Data': [livre],
      });
      await m.consultar();
      expect(m.bloqueado, isFalse);
    },
  );

  test('AGUARDANDO permite início, mas não bipagem', () async {
    final m = config.monitorarSE(1, 71, () {}, () {});
    socket.respond = (body) => socket.reply(
      body,
      body.containsKey('Mutation')
          ? {
              'Mutation': [chave],
            }
          : {
              'Data': [
                {...livre, 'Situacao': 'AGUARDANDO'},
              ],
            },
    );
    await m.consultar();
    expect(m.bloqueado, isFalse);
    await expectLater(mutate(mutation: chave), throwsA(isA<AppError>()));
    await config.request(
      eventSuffix: 'separacao.iniciar',
      payload: {
        'Mutation': [chave],
      },
    );
    expect(
      socket.sent.where((p) => p.containsKey('Mutation')).single['event'],
      'session-1 separacao.iniciar',
    );
  });

  test(
    'SEPARADO avança para CONFERIDO e mantém revisão física e resolução F11',
    () async {
      final m = config.monitorarSE(1, 71, () {}, () {});
      var atual = 'SEPARADO';
      socket.respond = (body) => socket.reply(
        body,
        body.containsKey('Mutation')
            ? {
                'Mutation': [chave],
              }
            : {
                'Data': [
                  {...livre, 'Situacao': atual},
                ],
              },
      );
      await m.consultar();
      atual = 'CONFERIDO';
      await m.consultar();
      expect(m.erro, isFalse);
      for (final acao in [
        'resolver',
        'reservar',
        'progresso',
        'revisar',
        'liberar',
      ]) {
        await config.request(
          eventSuffix: 'separacao.carrinho.recuperar.$acao',
          payload: {
            'Mutation': [chave],
          },
        );
        expect(m.bloqueado, isTrue);
      }
      await expectLater(mutate(mutation: chave), throwsA(isA<AppError>()));
      expect(socket.sent.where((p) => p.containsKey('Mutation')), hasLength(5));
      atual = 'SEPARANDO';
      await m.consultar();
      expect(m.bloqueado, isTrue);
    },
  );

  testWidgets('troca de sessão invalida até CANCELADA da sessão antiga', (
    tester,
  ) async {
    var cancelou = false;
    final monitor = config.monitorarSE(1, 71, () {}, () {
      cancelou = true;
    });
    final leitura = monitor.consultar();
    await tester.pump();
    socket.onconnect('session-2', null);
    socket.reply(socket.sent.first, {
      'Data': [
        {...livre, 'Situacao': 'CANCELADA'},
      ],
    });
    await leitura;
    expect(cancelou, isFalse);
    expect(monitor.bloqueado, isTrue);
    await tester.pump();
  });

  test('F11 revalida a reserva e mantém a liberação disponível', () async {
    final monitor = config.monitorarSE(1, 71, () {}, () {});
    socket.respond = (body) => socket.reply(body, {
      'Data': [livre],
    });
    await monitor.consultar();
    socket.respond = (body) => socket.reply(
      body,
      body.containsKey('Mutation')
          ? {
              'Mutation': [chave],
            }
          : {
              'Data': [trava],
            },
    );
    config.recovery.registerReview('revisao', () async {
      Future<void> enviar(String acao) async {
        await config.request(
          eventSuffix: 'separacao.carrinho.recuperar.$acao',
          payload: {
            'Mutation': [chave],
          },
        );
      }

      for (final acao in ['reservar', 'progresso', 'revisar']) {
        await expectLater(enviar(acao), throwsA(isA<AppError>()));
      }
      await enviar('liberar');
    });
    await config.recovery.refresh();
    expect(monitor.bloqueado, isTrue);
    expect(
      socket.sent.where((p) => p.containsKey('Mutation')).single['event'],
      'session-1 separacao.carrinho.recuperar.liberar',
    );
    config.removerMonitorSE(monitor);
  });

  test('queda na leitura preventiva não envia a gravação', () async {
    final monitor = config.monitorarSE(1, 71, () {}, () {});
    socket.respond = (body) => socket.reply(body, {
      'Data': [livre],
    });
    await monitor.consultar();
    socket.respond = (_) => socket.onclose('transport close');
    await expectLater(mutate(mutation: chave), throwsA(isA<AppError>()));
    expect(monitor.bloqueado, isTrue);
    expect(socket.sent.where((p) => p.containsKey('Mutation')), isEmpty);
  });

  testWidgets(
    'CANCELADA tardia na mesma sessão prevalece sobre liberação duplicada',
    (tester) async {
      var encerramentos = 0;
      final monitor = config.monitorarSE(1, 71, () {}, () {
        encerramentos++;
        config.cancelarDocumentoSE(1, 71);
      });
      final anterior = monitor.consultar();
      await tester.pump();
      aviso(livre);
      aviso(livre);
      await tester.pump();
      socket.reply(socket.sent.last, {
        'Data': [livre],
      });
      await tester.pump();
      socket.reply(socket.sent.first, {
        'Data': [
          {...livre, 'Situacao': 'CANCELADA'},
        ],
      });
      await anterior;
      aviso(livre);
      await tester.pump();
      expect(encerramentos, 1);
      await expectLater(mutate(mutation: chave), throwsA(isA<AppError>()));
      expect(socket.sent, hasLength(2));
    },
  );

  testWidgets('10s disparam consulta e nunca liberam por conta própria', (
    tester,
  ) async {
    final monitor = config.monitorarSE(1, 71, () {}, () {});
    expect(monitor.bloqueado, isTrue);
    socket.respond = (body) => socket.reply(body, {
      'Data': [livre],
    });
    await monitor.consultar();
    final pedido = socket.sent.single;
    expect(pedido['event'], 'session-1 separacao.cancelamento.consulta');
    expect(pedido['Session'], 'session-1');
    expect(pedido['ResponseIn'], isNotEmpty);
    expect(pedido['Where'], [
      {'key': 'CodEmpresa', 'value': 1},
      {'key': 'CodSepararEstoque', 'value': 71},
    ]);
    aviso({...trava, 'CodEmpresa': 2});
    aviso({...trava, 'CodSepararEstoque': 72});
    expect(monitor.bloqueado, isFalse);
    final envio = mutate(mutation: [chave]);
    aviso(trava);
    await expectLater(envio, throwsA(isA<AppError>()));
    expect(monitor.bloqueado, isTrue);
    await tester.pump(const Duration(seconds: 9));
    aviso(trava);
    expect(socket.sent, hasLength(1));
    socket.respond = null;
    await tester.pump(const Duration(seconds: 1));
    expect(socket.sent, hasLength(2));
    expect(monitor.bloqueado, isTrue);
    aviso(trava);
    socket.reply(socket.sent.last, {
      'Data': [livre],
    });
    await tester.pump();
    expect(monitor.bloqueado, isTrue);
    aviso(livre);
    await tester.pump();
    expect(monitor.bloqueado, isTrue);
    socket.reply(socket.sent.last, {
      'Data': [livre],
    });
    await tester.pump();
    expect(monitor.bloqueado, isFalse);
    expect(socket.sent.where((m) => m.containsKey('Mutation')), isEmpty);
    config.removerMonitorSE(monitor);
  });

  test(
    'respostas inválidas bloqueiam até nova consulta e CANCELADA prevalece',
    () async {
      final monitor = config.monitorarSE(
        1,
        71,
        () {},
        () => config.cancelarDocumentoSE(1, 71),
      );
      for (final data in [
        [],
        [livre, livre],
        [
          {...livre, 'Situacao': 'DESCONHECIDA'},
        ],
        [
          {...livre, 'CodEmpresa': 2},
        ],
        [
          {...livre, 'Bloqueado': 0},
        ],
        [
          {...trava, 'SegundosRestantes': 11},
        ],
      ]) {
        socket.respond = (body) => socket.reply(body, {'Data': data});
        await monitor.consultar();
        expect(monitor.erro, isTrue);
        await expectLater(mutate(mutation: chave), throwsA(isA<AppError>()));
      }
      socket.respond = (body) => socket.reply(body, {
        'Data': [livre],
      });
      await monitor.consultar();
      expect(monitor.erro, isFalse);
      aviso({...livre, 'Situacao': 'CANCELADA'});
      aviso(livre);
      await expectLater(mutate(mutation: chave), throwsA(isA<AppError>()));
    },
  );

  test('isolamento por endereço e documento durante a reserva ERP', () async {
    final monitor = config.monitorarSE(1, 71, () {}, () {});
    socket.respond = (body) => socket.reply(body, {
      'Mutation': [chave],
    });
    await expectLater(mutate(mutation: chave), throwsA(isA<AppError>()));
    await mutate(mutation: {...chave, 'CodEmpresa': 2});
    await mutate(mutation: {...chave, 'CodSepararEstoque': 72});
    (config as _ServidorTeste).servidor = 'http://outra:3001';
    await mutate(mutation: chave);
    (config as _ServidorTeste).servidor = 'http://localhost:3001';
    await expectLater(mutate(mutation: chave), throwsA(isA<AppError>()));
    config.removerMonitorSE(monitor);
  });

  test(
    'cancelamento do ERP barra inclusive ação pendente, só na própria SE',
    () async {
      const linha = {'CodEmpresa': 1, 'CodSepararEstoque': 71};
      socket.respond = (body) => socket.reply(body, {
        'Mutation': [linha],
      });
      final pendente = mutate(mutation: linha);
      config.cancelarDocumentoSE(1, 71);
      await expectLater(pendente, throwsA(isA<AppError>()));
      for (final canal in [
        'separar.update',
        'separacao.carrinho.salvar',
        'separacao.item.delete',
        'separacao.falta.registro',
        'separacao.carrinho.recuperar.itens',
        'separacao.finalizar',
        'carrinho.percurso.insert',
      ]) {
        await expectLater(
          config.request(
            eventSuffix: canal,
            payload: {
              'Mutation': [
                canal == 'carrinho.percurso.insert'
                    ? {'CodEmpresa': 1, 'Origem': 'SE', 'CodOrigem': 71}
                    : linha,
              ],
            },
          ),
          throwsA(isA<AppError>()),
        );
      }
      expect(socket.sent, isEmpty);
      await mutate(mutation: {...linha, 'CodEmpresa': 2});
      await mutate(mutation: {...linha, 'CodSepararEstoque': 72});
      for (final canal in [
        'separacao.carrinho.salvar.resolver',
        'conferencia.finalizar',
      ]) {
        await config.request(
          eventSuffix: canal,
          payload: {
            'Mutation': [linha],
          },
        );
      }
      expect(socket.sent, hasLength(4));
    },
  );

  test('cancelamento acompanha a API e independe do id da sessão', () async {
    final api = config as _ServidorTeste;
    const linha = {'CodEmpresa': 1, 'CodSepararEstoque': 71};
    socket.respond = (body) => socket.reply(body, {
      'Mutation': [linha],
    });
    api.cancelarDocumentoSE(1, 71);
    api.servidor = 'http://localhost:3002';
    await mutate(mutation: linha);
    api.servidor = 'http://localhost:3001';
    socket.onconnect('session-2', null);
    await expectLater(mutate(mutation: linha), throwsA(isA<AppError>()));
    await expectLater(mutate(mutation: linha), throwsA(isA<AppError>()));
    expect(socket.sent, hasLength(1));
  });

  test(
    'timeout de mutação não reenvia e exige releitura antes de nova ação',
    () async {
      await expectLater(mutate(), throwsA(isA<AppError>()));
      expect(socket.sent, hasLength(1));
      expect(config.recovery.needsRefresh, isTrue);
      await expectLater(mutate(), throwsA(isA<AppError>()));
      expect(reads, 1);
      expect(socket.sent, hasLength(1));
      socket.respond = (body) => socket.reply(body, {
        'Mutation': [
          {'Item': '2'},
        ],
      });
      await mutate();
      expect(socket.sent, hasLength(2));
    },
  );

  test(
    'queda após emit aborta pendente; reconnect não repete gravação',
    () async {
      socket.respond = (_) => socket.onclose('transport close');
      await expectLater(mutate(), throwsA(isA<AppError>()));
      socket.respond = null;
      socket.onconnect('session-2', null);
      await config.recovery.refresh();
      expect(reads, 1);
      expect(socket.sent, hasLength(1));
      await expectLater(mutate(), throwsA(isA<AppError>()));
      expect(socket.sent, hasLength(1));
    },
  );

  test('timeout de consulta não marca mutação incerta', () async {
    await expectLater(
      config.request(
        eventSuffix: 'separar.consulta',
        timeout: const Duration(milliseconds: 10),
      ),
      throwsA(isA<AppError>()),
    );
    expect(config.recovery.needsRefresh, isFalse);
    expect(reads, 0);
  });

  test(
    'recarga consulta servidor com a sessão nova e substitui estado local',
    () async {
      final grid = [1, 1];
      config.recovery.register('documento', () async {
        final snapshot = await config.request(eventSuffix: 'separar.consulta');
        grid
          ..clear()
          ..addAll((snapshot['Data'] as List).cast<int>());
      });
      socket.respond = (body) => socket.reply(body, {
        'Data': [2, 3],
      });
      socket.onclose('transport close');
      socket.onconnect('session-2', null);
      await config.recovery.refresh();
      expect(grid, [2, 3]);
      expect(socket.sent.single['event'], 'session-2 separar.consulta');
      await expectLater(mutate(), throwsA(isA<AppError>()));
      expect(socket.sent, hasLength(1));
    },
  );

  test(
    'falha de consulta na reconciliação não libera próximo insert',
    () async {
      config.recovery.register('documento', () async {
        await config.request(eventSuffix: 'separar.consulta');
      });
      await expectLater(mutate(), throwsA(isA<AppError>()));
      socket.respond = (body) => socket.reply(body, {
        'Error': ['[SQL-CONN] Falha.'],
      });
      await expectLater(mutate(), throwsA(isA<AppError>()));
      await expectLater(mutate(), throwsA(isA<AppError>()));
      expect(
        socket.sent.where((event) => event['Mutation'] != null),
        hasLength(1),
      );
      expect(config.recovery.needsRefresh, isTrue);
    },
  );

  test(
    'lote com erro pode ter commits parciais; erro de regra único não',
    () async {
      socket.respond = (body) => socket.reply(body, {
        'Error': ['[50014] Regra.'],
      });
      await expectLater(mutate(), throwsA(isA<AppError>()));
      expect(config.recovery.needsRefresh, isFalse);
      await expectLater(
        mutate(
          mutation: [
            {'Item': '1'},
            {'Item': '2'},
          ],
        ),
        throwsA(isA<AppError>()),
      );
      expect(config.recovery.needsRefresh, isTrue);
    },
  );

  test('SQL-CONN e resposta inválida exigem conferir gravação', () async {
    socket.respond = (body) => socket.reply(body, {
      'Error': ['[SQL-CONN] Falha.'],
    });
    await expectLater(mutate(), throwsA(isA<AppError>()));
    expect(config.recovery.needsRefresh, isTrue);
    await expectLater(mutate(), throwsA(isA<AppError>()));
    socket.respond = (body) => socket.reply(body, 'inválido');
    await expectLater(mutate(), throwsA(isA<AppError>()));
    expect(config.recovery.needsRefresh, isTrue);
  });

  test('emergência impede tráfego e não dispara recarga automática', () async {
    config.pauseForServerDisconnect();
    socket.onclose('io server disconnect');
    await expectLater(mutate(), throwsA(isA<AppError>()));
    expect(socket.sent, isEmpty);
    expect(reads, 0);
    expect(socket.io.reconnection, isFalse);
  });
}
