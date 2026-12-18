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

  void reply(Map<String, dynamic> body, Object response) {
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
