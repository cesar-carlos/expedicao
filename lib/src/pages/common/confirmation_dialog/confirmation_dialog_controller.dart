import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:app_expedicao/src/app/app_dialog_close.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';

class ConfirmationDialogController extends GetxController {
  ConfirmationDialogController({this.permitirFecharAoSair = true});

  final bool permitirFecharAoSair;
  late FocusNode formFocusNode;
  late FocusNode notConfirmationFocusNode;
  late FocusNode confirmationFocusNode;
  final _closeGuard = DialogCloseGuard();

  @override
  void onInit() {
    super.onInit();
    formFocusNode = FocusNode();
    notConfirmationFocusNode = FocusNode();
    confirmationFocusNode = FocusNode()..requestFocus();
  }

  @override
  void onClose() {
    formFocusNode.dispose();
    notConfirmationFocusNode.dispose();
    confirmationFocusNode.dispose();
    super.onClose();
  }

  KeyEventResult handleKeyEvent(AppRawKeyEvent event) {
    if (isRawKeyDown(event)) {
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        _pop(false);
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.numpad1 ||
          event.logicalKey == LogicalKeyboardKey.digit1 ||
          event.logicalKey == LogicalKeyboardKey.enter ||
          event.logicalKey == LogicalKeyboardKey.f12) {
        _pop(true);
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.numpad0 ||
          event.logicalKey == LogicalKeyboardKey.digit0) {
        _pop(false);
        return KeyEventResult.handled;
      }

      return KeyEventResult.ignored;
    }

    return KeyEventResult.ignored;
  }

  void notConfirmationOnPressed() => _pop(false);

  void confirmationOnPressed() => _pop(true);

  void _pop(bool result) {
    if (isClosed) return;
    _closeGuard.close(
      result: result,
      canCloseWindow: permitirFecharAoSair,
      context: formFocusNode.context,
    );
  }
}
