import 'package:app_expedicao/src/app/app_event_state.dart';
import 'package:app_expedicao/src/pages/common/confirmation_dialog/confirmation_dialog_view.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  tearDown(() => Get.reset());
  for (final (opcao, tecla, esperado) in [
    ('0 - Não', null, false),
    ('1 - Sim', null, true),
    ('Esc', LogicalKeyboardKey.escape, false),
    ('0', LogicalKeyboardKey.digit0, false),
    ('1', LogicalKeyboardKey.digit1, true),
    ('0 numérico', LogicalKeyboardKey.numpad0, false),
    ('1 numérico', LogicalKeyboardKey.numpad1, true),
    ('Enter', LogicalKeyboardKey.enter, true),
    ('F12', LogicalKeyboardKey.f12, true),
  ]) {
    testWidgets('F12 da conferência com resposta imediata aceita $opcao', (
      tester,
    ) async {
      final estado = Get.put(AppEventState());
      await tester.pumpWidget(
        GetMaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Scaffold(body: Text('Conferência')),
        ),
      );
      final context = tester.element(find.text('Conferência'));
      var envios = 0;
      bool? fechar;
      Future<void> finalizar() async {
        final confirmou = await ConfirmationDialogView.show(
          context: context,
          message: 'Finalizar a conferência 184585?',
          detail: '3 itens conferidos',
        );
        if (confirmou != true || !context.mounted) return;
        envios++;
        // A resposta chega antes de terminar a animação do primeiro diálogo.
        fechar = await ConfirmationDialogView.show(
          context: context,
          message: 'Conferência finalizada',
          detail: 'Deseja fechar o formulário de conferência?',
        );
      }

      final fim = finalizar();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.f12);
      await tester.pumpAndSettle();
      expect(find.text('Conferência finalizada'), findsOneWidget);
      expect(estado.canCloseWindow, isFalse);
      if (tecla == null) {
        await tester.tap(find.text(opcao));
      } else {
        await tester.sendKeyEvent(tecla);
      }
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(fechar, esperado);
      expect(envios, 1);
      expect(estado.canCloseWindow, isTrue);
      expect(find.text('Conferência'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await fim;
    });
  }

  testWidgets('sair da confirmação preserva o bloqueio da janela de origem', (
    tester,
  ) async {
    final estado = Get.put(AppEventState()..canCloseWindow = false);
    await tester.pumpWidget(
      GetMaterialApp(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const Scaffold(body: Text('Carrinho')),
      ),
    );
    final resposta = ConfirmationDialogView.show(
      context: tester.element(find.text('Carrinho')),
      message: 'Salvar o carrinho 3?',
      detail: '1 leitura será salva.',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('0 - Não'));
    await tester.pumpAndSettle();
    expect(await resposta, isFalse);
    expect(estado.canCloseWindow, isFalse);
    expect(find.byType(Dialog), findsNothing);
  });
}
