import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app_expedicao/src/pages/common/form_element/button_form_element.dart';
import 'package:app_expedicao/src/pages/common/confirmation_dialog/confirmation_dialog_controller.dart';
import 'package:app_expedicao/src/app/app_event_state.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';

class ConfirmationDialogView {
  static const double _widthForm = 350;
  static const double _heightForm = 200;

  static Future<bool?> show({
    required BuildContext context,
    required String message,
    required String detail,
    bool lista = false,
    bool canCloseWindow = false,
  }) async {
    final appEventState = Get.find<AppEventState>();
    final permitirFecharAoSair = appEventState.canCloseWindow;
    appEventState.canCloseWindow = canCloseWindow;
    return await showDialog<bool>(
      barrierDismissible: false,
      context: context,
      builder: (BuildContext context) {
        // Uma nova confirmação pode abrir durante a animação de saída da
        // anterior. O foco e a trava de fechamento pertencem a cada rota.
        return GetBuilder<ConfirmationDialogController>(
          global: false,
          autoRemove: false,
          init: ConfirmationDialogController(
            permitirFecharAoSair: permitirFecharAoSair,
          ),
          dispose: (state) => state.controller?.onDelete(),
          builder: (ConfirmationDialogController controller) {
            return AppKeyboardListener(
              focusNode: controller.formFocusNode,
              onKey: controller.handleKeyEvent,
              child: Dialog(
                child: Container(
                  width: _widthForm,
                  height: lista ? 360 : _heightForm,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(7),
                    color: Colors.white,
                  ),
                  child: SizedBox.expand(
                    child: Padding(
                      padding: const EdgeInsets.only(
                        left: 20,
                        right: 15,
                        top: 30,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.start,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(message, style: const TextStyle(fontSize: 20)),
                          const SizedBox(height: 10),
                          Expanded(
                            child: SingleChildScrollView(child: Text(detail)),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              ButtonFormElement(
                                name: '0 - Não',
                                padding: EdgeInsets.only(right: 5, bottom: 10),
                                focusNode: controller.notConfirmationFocusNode,
                                onPressed: controller.notConfirmationOnPressed,
                              ),
                              ButtonFormElement(
                                name: '1 - Sim',
                                padding: EdgeInsets.only(right: 5, bottom: 10),
                                focusNode: controller.confirmationFocusNode,
                                onPressed: controller.confirmationOnPressed,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
