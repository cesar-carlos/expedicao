import 'dart:async';

import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_event_state.dart';

class LoadingProcessDialogGenericWidget {
  static Future<T> show<T>({
    required BuildContext context,
    required Future<T> Function() process,
    bool canCloseWindow = false,
  }) async {
    final resultado = Completer<T>();
    // O processo pode falhar antes de showDialog retornar. O chamador
    // ainda recebe a falha original ao aguardar o resultado abaixo.
    resultado.future.ignore();
    final appEventState = Get.find<AppEventState>();
    appEventState.canCloseWindow = canCloseWindow;
    var processStarted = false;

    await showDialog<void>(
      barrierDismissible: false,
      context: context,
      builder: (dialogContext) {
        return PopScope(
          canPop: false,
          child: Builder(
            builder: (_) {
              WidgetsBinding.instance.addPostFrameCallback((_) async {
                if (processStarted) {
                  return;
                }
                processStarted = true;

                try {
                  final valor = await process();
                  resultado.complete(valor);

                  if (dialogContext.mounted) {
                    Navigator.of(dialogContext).pop();
                  }
                } catch (e) {
                  final appError = AppError.fromUnknown(e);
                  if (!resultado.isCompleted) resultado.completeError(appError);
                  if (dialogContext.mounted) {
                    Navigator.of(dialogContext).pop();
                  }

                  Get.rawSnackbar(
                    titleText: Text(
                      appError.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    messageText: Text(
                      appError.userDetail,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w300,
                        fontSize: 14,
                      ),
                    ),
                    maxWidth: 500,
                    borderRadius: 7,
                    backgroundColor: Colors.red[600]!,
                    duration: const Duration(seconds: 15),
                    snackPosition: SnackPosition.BOTTOM,
                    margin: const EdgeInsets.only(bottom: 40),
                    mainButton: TextButton(
                      onPressed: () {
                        Get.closeCurrentSnackbar();
                      },
                      child: const Text(
                        'OK',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  );
                } finally {
                  appEventState.canCloseWindow = true;
                }
              });

              return const Center(
                child: CircularProgressIndicator(color: Colors.white),
              );
            },
          ),
        );
      },
    );

    return resultado.future;
  }
}
