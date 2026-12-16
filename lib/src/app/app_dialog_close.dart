import 'dart:async';

import 'package:flutter/widgets.dart';

/// Evita dois [Navigator.pop] no mesmo Enter: o [AppKeyboardListener] e o
/// [ActivateIntent] do botão focado. Sem isso, o segundo pop fecha o modal
/// de baixo.
class DialogCloseGuard {
  bool _closing = false;

  bool get isClosing => _closing;

  void close<T>({T? result, required BuildContext? context}) {
    if (_closing) return;
    _closing = true;
    scheduleMicrotask(() {
      if (context != null && context.mounted) {
        popPage(context: context, result: result);
      }
    });
  }

  /// Nunca feche um aviso mais recente ou a tela de trás por engano.
  static void popPage<T>({required BuildContext context, T? result}) {
    if (!context.mounted) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive || route.isFirst) return;
    final navigator = Navigator.of(context);
    if (route.isCurrent) {
      navigator.pop<T>(result);
    } else {
      navigator.removeRoute(route, result);
    }
  }
}
