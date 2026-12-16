import 'dart:async';

import 'package:app_expedicao/src/app/app_dialog_route.dart';
import 'package:app_expedicao/src/app/app_dialog_close.dart';
import 'package:app_expedicao/src/pages/common/widget/loading_process_dialog_generic_widget.dart';
import 'package:app_expedicao/src/app/app_event_state.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/app/servidor_emergencia_service.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/pages/common/confirmation_dialog/confirmation_dialog_view.dart';
import 'package:app_expedicao/src/pages/common/message_dialog/message_dialog_view.dart';
import 'package:app_expedicao/src/pages/common/widget/message_dialog_widget.dart';
import 'package:app_expedicao/src/pages/common/Identificacao_dialog/identificacao_dialog_view.dart';
import 'package:app_expedicao/src/pages/common/observacao_dialog/observacao_dialog_view.dart';
import 'package:app_expedicao/src/pages/common/observacao_dialog/model/observacao_dialog_view_model.dart';
import 'package:app_expedicao/src/pages/common/carrinho_dialog/carrinho_dialog_view.dart';
import 'package:app_expedicao/src/pages/separar/falta_estoque/falta_estoque_dialog_view.dart';
import 'package:app_expedicao/src/pages/carrinho_agrupar_assistente/carrinhos_agrupar_assistente_view.dart';
import 'package:app_expedicao/src/pages/carrinho_agrupar_assistente/model/carrinhos_agrupar_assistente_view_model.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_socket_recovery_test.dart' show MemorySocket;

Future<BuildContext> montar(WidgetTester t) async {
  t.view.physicalSize = const Size(1250, 720);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  Get.testMode = true;
  Get.put(AppEventState());
  Get.put(ProcessoExecutavelModel.empty());
  final socket = MemorySocket();
  Get.put(AppSocketConfig(socketFactory: (_, _) => socket)..initSocket());
  socket.onconnect('teste', null);
  await t.pumpWidget(
    GetMaterialApp(
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const Scaffold(body: Text('Base')),
    ),
  );

  return t.element(find.text('Base'));
}

class _Edicao extends GetxController {}

void main() {
  tearDown(() => Get.reset());
  testWidgets(
    'avisos Socket.IO consecutivos preservam a ordem e o diálogo local',
    (t) async {
      final ctx = await montar(t);
      final socket = Get.find<AppSocketConfig>().socket as MemorySocket;
      Get.put(ServidorEmergenciaService());
      final local = MessageDialogView.show(
        context: ctx,
        message: 'Local',
        detail: 'Detalhes',
      );
      await t.pumpAndSettle();
      void avisar(String mensagem) => socket.emitEvent([
        'servidor.emergencia.listen',
        {
          'Data': [
            {'Nivel': 'aviso', 'Mensagem': mensagem, 'Acao': 'nenhuma'},
          ],
        },
      ]);
      avisar('Primeiro aviso');
      avisar('Segundo aviso');
      await t.pumpAndSettle();
      expect(find.text('Primeiro aviso'), findsOneWidget);
      expect(find.text('Segundo aviso'), findsNothing);
      await t.tap(find.text('Ok').last);
      await t.pumpAndSettle();
      expect(find.text('Segundo aviso'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.text('Local'), findsOneWidget);
      expect(Get.find<AppEventState>().canCloseWindow, isFalse);
      await t.tap(find.text('Ok'));
      await t.pumpAndSettle();
      expect(await local, isTrue);
      avisar('Aviso em exibição');
      await t.pumpAndSettle();
      avisar('Aviso pendente da sessão anterior');
      socket.emitEvent([
        'servidor.emergencia.listen',
        {
          'Data': [
            {
              'Nivel': 'desconectar',
              'Mensagem': 'Manutenção',
              'Acao': 'desconectar',
              'PrazoMs': 0,
            },
          ],
        },
      ]);
      expect(Get.find<AppSocketConfig>().trafficPaused.value, isTrue);
      socket.onclose('io server disconnect');
      await t.pumpAndSettle();
      await t.tap(find.text('Ok'));
      await t.pumpAndSettle();
      expect(find.text('Aviso pendente da sessão anterior'), findsNothing);
      expect(find.text('Servidor encerrou a sessão'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.text('Reconectar'), findsOneWidget);
      // Simula o retorno da conexão sem abrir uma conexão externa.
      Get.find<AppSocketConfig>().isConnect.value = true;
      await t.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(socket.sent, isEmpty);
    },
  );

  testWidgets('F4 ignora duplo envio e resposta de uma janela já fechada', (
    t,
  ) async {
    final ctx = await montar(t);
    final socket = Get.find<AppSocketConfig>().socket as MemorySocket;
    final primeiro = CarrinhoDialogView.show(context: ctx);
    await t.pumpAndSettle();
    await t.enterText(find.byType(EditableText), '123');
    await t.tap(find.text('Adicionar'));
    await t.sendKeyEvent(LogicalKeyboardKey.f12);
    await t.pump();
    expect(socket.sent, hasLength(1));
    await t.tap(find.text('Cancelar'));
    await t.pump();
    await primeiro;
    final segundo = CarrinhoDialogView.show(context: ctx);
    await t.pumpAndSettle();
    socket.reply(socket.sent.single, {'Data': []});
    await t.pumpAndSettle();
    expect(find.text('Carrinho não encontrado!'), findsNothing);
    expect(find.byType(Dialog), findsOneWidget);
    expect(
      t.widget<EditableText>(find.byType(EditableText)).controller.text,
      isEmpty,
    );
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(await segundo, isNull);
    expect(t.takeException(), isNull);
  });
  for (final nome in [
    'aviso',
    'carrinho',
    'observacao',
    'identificacao',
    'falta',
    'assistente',
    'confirmacao',
    'custom',
  ]) {
    for (final esc in [false, true]) {
      testWidgets(
        '$nome reaberto durante a animação responde a ${esc ? "Esc" : "clique"}',
        (t) async {
          final ctx = await montar(t);
          Future<dynamic> abrir() => switch (nome) {
            'aviso' => MessageDialogView.show(
              context: ctx,
              message: 'Aviso',
              detail: 'Teste',
            ),
            'carrinho' => CarrinhoDialogView.show(context: ctx),
            'observacao' => ObservacaoDialogView.show(
              context: ctx,
              viewModel: ObservacaoDialogViewModel(
                title: 'Histórico',
                historico: 'A',
                observacao: 'B',
              ),
            ),
            'identificacao' => IdentificacaoDialogView.show(context: ctx),
            'falta' => FaltaEstoqueDialogView.show(
              context: ctx,
              codUsuario: 7,
              codCarrinho: 1,
              codCarrinhoPercurso: 10,
              itemCarrinhoPercurso: '00001',
            ),
            'assistente' => CarrinhosAgruparAssistenteView.show(
              context: ctx,
              input: CarrinhosAgruparAssistenteViewModel(
                codEmpresa: 1,
                origem: 'CO',
                codOrigem: 71,
              ),
            ),
            'confirmacao' => ConfirmationDialogView.show(
              context: ctx,
              message: 'Confirmar?',
              detail: 'Teste',
            ),
            _ => customDialog(
              ctx,
              title: 'Aviso',
              message: 'Teste',
              canCloseWindow: false,
            ),
          };
          final btn = switch (nome) {
            'aviso' => 'Ok',
            'confirmacao' => '0 - Não',
            'custom' => 'OK',
            _ => 'Cancelar',
          };

          final primeiro = abrir();
          await t.pumpAndSettle();
          final foco = t
              .widget<AppKeyboardListener>(find.byType(AppKeyboardListener))
              .focusNode;
          await t.tap(find.text(btn));
          await t.pump();
          await t.pump(const Duration(milliseconds: 30));
          await primeiro;
          final segundo = abrir();
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          expect(
            t
                .widget<AppKeyboardListener>(find.byType(AppKeyboardListener))
                .focusNode,
            isNot(same(foco)),
          );
          expect(Get.find<AppEventState>().canCloseWindow, isFalse);
          if (esc) {
            await t.sendKeyEvent(LogicalKeyboardKey.escape);
          } else {
            await t.tap(find.text(btn));
          }
          await t.pumpAndSettle();
          expect(find.byType(AppKeyboardListener), findsNothing);
          await segundo;
          expect(Get.find<AppEventState>().canCloseWindow, isTrue);
          expect(t.takeException(), isNull);
        },
      );
    }
  }
  testWidgets(
    'aviso remoto sobre aviso local preserva o primeiro e sua permissão',
    (t) async {
      final ctx = await montar(t);
      final estado = Get.find<AppEventState>();
      final local = MessageDialogView.show(
        context: ctx,
        message: 'Local',
        detail: 'Teste',
      );
      await t.pumpAndSettle();
      final remoto = MessageDialogView.show(
        context: ctx,
        message: 'Servidor',
        detail: 'Outro aviso',
        canCloseWindow: true,
      );
      await t.pumpAndSettle();
      expect(estado.canCloseWindow, isTrue);
      await t.tap(find.text('Ok').last);
      await t.pumpAndSettle();
      expect(await remoto, isTrue);
      expect(find.text('Local'), findsOneWidget);
      expect(estado.canCloseWindow, isFalse);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(await local, isTrue);
      expect(estado.canCloseWindow, isTrue);
    },
  );

  testWidgets('fim do carregamento sob aviso não fecha o aviso', (t) async {
    final ctx = await montar(t);
    final resposta = Completer<int>();
    final processo = LoadingProcessDialogGenericWidget.show<int>(
      context: ctx,
      process: () => resposta.future,
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    final aviso = MessageDialogView.show(
      context: ctx,
      message: 'Servidor',
      detail: 'Teste',
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    resposta.complete(7);
    await t.pumpAndSettle();
    expect(find.text('Servidor'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(await processo, 7);
    expect(Get.find<AppEventState>().canCloseWindow, isFalse);
    await t.sendKeyEvent(LogicalKeyboardKey.f12);
    await t.pumpAndSettle();
    expect(await aviso, isTrue);
    expect(Get.find<AppEventState>().canCloseWindow, isTrue);
  });

  testWidgets('F12 durante carregamento não confirma a pergunta de trás', (
    t,
  ) async {
    final ctx = await montar(t);
    final pergunta = ConfirmationDialogView.show(
      context: ctx,
      message: 'Finalizar?',
      detail: 'Conferência',
    );
    await t.pumpAndSettle();
    final resposta = Completer<void>();
    final processo = LoadingProcessDialogGenericWidget.show<void>(
      context: ctx,
      process: () => resposta.future,
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    await t.sendKeyEvent(LogicalKeyboardKey.f12);
    await t.pump();
    resposta.complete();
    await t.pumpAndSettle();
    await processo;
    expect(find.text('Finalizar?'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(await pergunta, isFalse);
  });

  testWidgets('F5 reaberto salva o conteúdo da segunda janela pelo F12', (
    t,
  ) async {
    final ctx = await montar(t);
    Future<ObservacaoDialogViewModel?> abrir(String conteudo) =>
        ObservacaoDialogView.show(
          context: ctx,
          viewModel: ObservacaoDialogViewModel(
            title: 'Histórico',
            historico: conteudo,
          ),
        );
    final primeira = abrir('PRIMEIRA');
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(await primeira, isNull);
    final segunda = abrir('SEGUNDA');
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.f12);
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect((await segunda)?.historico, 'SEGUNDA');
  });

  testWidgets(
    'edição exclusiva mantém o vínculo da grade até o descarte da rota',
    (t) async {
      final ctx = await montar(t);
      var criados = 0;
      Future<void> abrir() => showAppDialog<void>(
        context: ctx,
        canCloseWindow: false,
        exclusivo: _Edicao,
        builder: (context) => GetBuilder<_Edicao>(
          init: _Edicao(),
          initState: (_) => criados++,
          builder: (_) => Dialog(
            child: TextButton(
              onPressed: () => DialogCloseGuard.popPage(context: context),
              child: const Text('Sair'),
            ),
          ),
        ),
      );
      final primeira = abrir();
      await abrir();
      await t.pumpAndSettle();
      final antigo = Get.find<_Edicao>();
      expect(criados, 1);
      await t.tap(find.text('Sair'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 30));
      await abrir();
      await t.pumpAndSettle();
      await primeira;
      expect(antigo.isClosed, isTrue);
      expect(criados, 1);
      final segunda = abrir();
      await t.pumpAndSettle();
      expect(Get.find<_Edicao>(), isNot(same(antigo)));
      expect(criados, 2);
      await t.tap(find.text('Sair'));
      await t.pumpAndSettle();
      await segunda;
      expect(Get.isRegistered<_Edicao>(), isFalse);
    },
  );
}
