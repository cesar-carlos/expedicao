import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/service/usuario_service.dart';
import 'package:app_expedicao/src/app/app_event_state.dart';
import 'package:app_expedicao/src/app/socket_recovery.dart';
import 'package:app_expedicao/src/pages/conferir/conferir_page.dart';
import 'package:app_expedicao/src/pages/conferir/operacoes_conferencia_dialog.dart';
import 'package:app_expedicao/src/repository/expedicao_conferir/operacoes_conferencia_repository.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../app/app_socket_recovery_test.dart' show MemorySocket;
import '../../app/socket_retomada.dart';

void main() {
  late MemorySocket socket;
  late SocketRetomada config;
  late OperacoesConferenciaRepository repo;
  const uuid = '02e0fb08-69b7-4886-a08a-4ff5f52edac3';
  const linha = {
    'CodEmpresa': 1,
    'CodConferir': 10,
    'CodUsuario': 3,
    'CodCarrinho': 8,
    'CodCarrinhoPercurso': 9,
    'Acao': 'F4',
    'Aplicada': true,
    'Operacao': uuid,
    'ItemCarrinhoPercurso': '00003',
    'RegistradoEm': '2026-12-21T16:55:10.001Z',
  };
  setUp(() {
    socket = MemorySocket();
    config = SocketRetomada(socket)..initSocket();
    socket.onconnect('nova', null);
    repo = OperacoesConferenciaRepository(config);
  });
  tearDown(() => Get.reset());
  Future<List<OperacaoConferencia>> consultar(List<dynamic> dados) {
    socket.respond = (body) =>
        socket.reply(body, {'Session': 'nova', 'Data': dados});
    return repo.consultar(1, 10, 9);
  }

  test('consulta do operador usa a empresa do processo CO', () async {
    Get.put<AppSocketConfig>(config);
    socket.respond = (body) => socket.reply(body, {'Data': []});
    await UsuarioService.selectConsulta(9, codEmpresa: 1);
    final filtros = socket.sent.single['Where'] as List;
    expect(
      {for (final e in filtros) e['key']: e['value']},
      {'CodUsuario': 9, 'CodEmpresa': 1},
    );
  });

  test(
    'consulta separa supervisor e autor sem gravar nem liberar pendência',
    () async {
      config.recovery.invalidate();
      final lista = await consultar([
        linha,
        {
          ...linha,
          'Operacao': '02e0fb08-69b7-4886-a08a-4ff5f52edac4',
          'Acao': 'F12',
          'CodCarrinho': null,
          'Aplicada': false,
          'ItemCarrinhoPercurso': null,
        },
      ]);
      expect(lista.first.autor, 3);
      expect(lista.last.aplicada, false);
      expect(config.recovery.blocksMutation, true);
      final pedido = socket.sent.single;
      expect(pedido['event'], 'nova conferencia.operacoes.detalhes.consulta');
      expect(pedido.containsKey('Mutation'), false);
      expect(pedido['Where'], [
        {'key': 'CodEmpresa', 'value': 1},
        {'key': 'CodConferir', 'value': 10},
        {'key': 'CodUsuario', 'value': 9},
      ]);
      expect(await consultar([]), isEmpty);
      final antiga = await consultar([
        {...linha, 'CodCarrinho': null, 'CodCarrinhoPercurso': null},
      ]);
      expect(antiga.single.carrinho, isNull);
      expect(lista.first.percurso, 9);
    },
  );
  test('recusa histórico divergente, ambíguo ou excessivo', () async {
    for (final alteracao in [
      {'CodConferir': 11},
      {'CodEmpresa': 2},
      {'CodUsuario': 0},
      {'CodCarrinho': 0},
      {'CodCarrinhoPercurso': null},
      {'CodCarrinhoPercurso': '9'},
      {'Acao': 'F12', 'ItemCarrinhoPercurso': null},
      {'Acao': 'F12'},
      {'Aplicada': false},
      {'ItemCarrinhoPercurso': '00000'},
      {'Operacao': 'x'},
      {'RegistradoEm': 'ontem'},
      {'Extra': 1},
    ]) {
      await expectLater(
        consultar([
          {...linha, ...alteracao},
        ]),
        throwsA(isA<AppError>()),
      );
    }
    await expectLater(consultar([linha, linha]), throwsA(isA<AppError>()));
    await expectLater(
      consultar(List.filled(51, linha)),
      throwsA(isA<AppError>()),
    );
  });
  test('permissão negada não tem consulta alternativa', () async {
    socket.respond = (body) => socket.reply(body, {
      'Session': 'nova',
      'Error': ['[50090] Sem autorização.'],
    });
    await expectLater(repo.consultar(1, 10, 9), throwsA(isA<AppError>()));
    expect(socket.sent, hasLength(1));
  });
  testWidgets('aviso exige clique explícito e exibe o resultado', (
    tester,
  ) async {
    var lido = false;
    final aviso = AvisoRecuperacao(
      'F4 · Abertura do carrinho 8 confirmada.',
      () async {
        lido = true;
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AvisoConferencia(aviso: aviso, confirmar: (a) => a.confirmar()),
        ),
      ),
    );
    expect(find.text(aviso.mensagem), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(lido, false);
    await tester.tap(find.text('Li e conferi'));
    await tester.pumpAndSettle();
    expect(lido, true);
  });
  testWidgets('histórico descarta a sessão antiga e revalida a permissão', (
    tester,
  ) async {
    Get.testMode = true;
    Get.put(AppEventState());
    await tester.pumpWidget(
      GetMaterialApp(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const Scaffold(),
      ),
    );
    socket.respond = (body) => socket.reply(body, {
      'Session': body['Session'],
      'Data': [linha],
    });
    final aberta = OperacoesConferenciaDialog.show(
      10,
      config,
      () => repo.consultar(1, 10, 9),
    );
    await tester.pumpAndSettle();
    expect(find.text('Carrinho 8'), findsOneWidget);
    expect(find.text('Percurso 9'), findsOneWidget);
    socket.respond = (_) {};
    await tester.tap(find.text('Atualizar'));
    await tester.pumpAndSettle();
    expect(find.text('Carrinho 8'), findsNothing);
    expect(socket.sent, hasLength(2));
    socket.onclose('transport close');
    await tester.pumpAndSettle();
    expect(find.textContaining('Sem conexão'), findsOneWidget);
    socket.respond = (body) => socket.reply(body, {
      'Session': body['Session'],
      'Error': ['[50090] Sem autorização.'],
    });
    socket.onconnect('outra', null);
    await tester.pumpAndSettle();
    expect(
      socket.sent.last['event'],
      'outra conferencia.operacoes.detalhes.consulta',
    );
    expect(find.text('Carrinho 8'), findsNothing);
    socket.respond = (body) => socket.reply(body, {
      'Session': body['Session'],
      'Data': [linha],
    });
    socket.onconnect('terceira', null);
    await tester.pumpAndSettle();
    expect(find.text('Carrinho 8'), findsOneWidget);
    socket.onclose('transport close');
    socket.onconnect('terceira', null);
    await tester.pumpAndSettle();
    expect(socket.sent, hasLength(5));
    await tester.tap(find.text('Fechar'));
    await tester.pumpAndSettle();
    await aberta;
    socket.onconnect('quarta', null);
    await tester.pumpAndSettle();
    expect(socket.sent, hasLength(5));
  });
  testWidgets('histórico com 50 linhas permite rolar, fechar e reabrir', (
    tester,
  ) async {
    Get.testMode = true;
    Get.put(AppEventState());
    await tester.pumpWidget(
      GetMaterialApp(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const Scaffold(),
      ),
    );
    final dados = await consultar([
      for (var i = 1; i <= 50; i++)
        {
          ...linha,
          'Operacao':
              '02e0fb08-69b7-4886-a08a-${i.toString().padLeft(12, "0")}',
          'CodUsuario': i,
        },
    ]);
    for (final esc in [true, false]) {
      final aberta = OperacoesConferenciaDialog.show(
        10,
        config,
        () async => dados,
      );
      await tester.pumpAndSettle();
      expect(find.text('Operador 1'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -6000));
      await tester.pumpAndSettle();
      expect(find.text('Operador 50'), findsOneWidget);
      if (esc) {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      } else {
        await tester.tap(find.text('Fechar'));
      }
      await tester.pumpAndSettle();
      await aberta;
      expect(find.byType(AlertDialog), findsNothing);
    }
  });
}
