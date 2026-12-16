import 'dart:async';

import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_dialog_route.dart';
import 'package:app_expedicao/src/app/app_dialog_close.dart';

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
    var processStarted = false;

    await showAppDialog<void>(
      canCloseWindow: canCloseWindow,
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
                    DialogCloseGuard.popPage(context: dialogContext);
                  }
                } catch (e) {
                  final appError = AppError.fromUnknown(e);
                  if (!resultado.isCompleted) resultado.completeError(appError);
                  if (dialogContext.mounted) {
                    DialogCloseGuard.popPage(context: dialogContext);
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
