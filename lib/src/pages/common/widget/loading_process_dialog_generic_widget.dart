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
    final completer = Completer<T>();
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
                  final result = await process();
                  if (!completer.isCompleted) {
                    completer.complete(result);
                  }

                  if (dialogContext.mounted) {
                    Navigator.of(dialogContext).pop();
                  }
                } catch (e) {
                  if (dialogContext.mounted) {
                    Navigator.of(dialogContext).pop();
                  }

                  final appError = AppError.fromUnknown(e);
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
                        if (!completer.isCompleted) {
                          completer.completeError(AppError.fromUnknown(e));
                        }
                      },
                      child: const Text(
                        'OK',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  );

                  if (!completer.isCompleted) {
                    completer.completeError(AppError.fromUnknown(e));
                  }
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

    return completer.future;
  }
}
