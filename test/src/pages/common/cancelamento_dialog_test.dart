import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_event_state.dart';
import 'package:app_expedicao/src/pages/common/confirmation_dialog/confirmation_dialog_view.dart';
import 'package:app_expedicao/src/pages/common/widget/loading_process_dialog_generic_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  tearDown(() => Get.reset());
  testWidgets('lista de faltas permite rolar e sair com Esc sem confirmar', (
    tester,
  ) async {
    Get.put(AppEventState());
    await tester.pumpWidget(
      GetMaterialApp(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const Scaffold(body: Text('Carrinho')),
      ),
    );
    final confirmacao = ConfirmationDialogView.show(
      context: tester.element(find.text('Carrinho')),
      message: 'Cancelar o carrinho?',
      lista: true,
      detail: List.generate(48, (i) => 'Produto $i · 3,000 UN').join('\n'),
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -280),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(await confirmacao, isFalse);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'falha de versão fecha o carregamento e chega ao chamador uma vez',
    (tester) async {
      final estado = Get.put(AppEventState());
      await tester.pumpWidget(
        GetMaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Scaffold(body: Text('Carrinho')),
        ),
      );
      final processo = LoadingProcessDialogGenericWidget.show<void>(
        context: tester.element(find.text('Carrinho')),
        process: () async {
          throw AppError('[50092] Versão da quebra mudou.');
        },
      );
      final verificacao = expectLater(processo, throwsA(isA<AppError>()));
      await tester.pumpAndSettle();
      await verificacao;
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(estado.canCloseWindow, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
    },
  );
}
