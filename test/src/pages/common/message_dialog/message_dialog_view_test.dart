import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app_expedicao/src/app/app_event_state.dart';
import 'package:app_expedicao/src/pages/common/form_element/button_form_element.dart';
import 'package:app_expedicao/src/pages/common/message_dialog/message_dialog_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(Get.reset);

  testWidgets(
    'botão Ok permanece dentro do aviso quando o título quebra em duas linhas',
    (tester) async {
      Get.put(AppEventState());

      await tester.pumpWidget(
        GetMaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () {
                  MessageDialogView.show(
                    context: context,
                    message: 'Linha comercial diverge da separação.',
                    detail: 'Linha comercial diverge da separação.',
                  );
                },
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      final dialog = tester.getRect(find.byType(Dialog));
      final okButton = tester.getRect(find.byType(ButtonFormElement));

      expect(find.text('Ok'), findsOneWidget);
      expect(okButton.bottom, lessThanOrEqualTo(dialog.bottom));
      expect(okButton.top, greaterThanOrEqualTo(dialog.top));
      expect(okButton.right, lessThanOrEqualTo(dialog.right));
    },
  );
}
