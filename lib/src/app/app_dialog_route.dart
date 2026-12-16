import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'app_event_state.dart';

/// A permissão de fechar a janela acompanha o diálogo visível, mesmo se uma
/// operação assíncrona terminar por baixo de um aviso do servidor.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required bool canCloseWindow,
  Color? barrierColor,
  Type? exclusivo,
}) async {
  final estado = Get.find<AppEventState>();
  final chave = exclusivo ?? Object();
  if (!estado.abrirDialogo(chave, canCloseWindow)) return null;
  try {
    ModalRoute<dynamic>? rota;
    final resultado = await showDialog<T>(
      context: context,
      barrierDismissible: false,
      barrierColor: barrierColor,
      builder: (context) {
        if (exclusivo != null) rota ??= ModalRoute.of(context);
        return builder(context);
      },
    );
    // Edição e agrupamento têm grades registradas por tipo no GetX. Só
    // permita reabri-las quando os widgets da rota anterior forem descartados.
    if (rota != null) await rota!.completed;
    return resultado;
  } finally {
    estado.fecharDialogo(chave);
  }
}

/// Um controlador por abertura. O GetX não descarta por conta própria
/// controladores locais que não foram registrados no contêiner global.
class LocalDialogBuilder<T extends GetxController> extends GetBuilder<T> {
  LocalDialogBuilder({super.key, required T init, required super.builder})
    : super(
        global: false,
        autoRemove: false,
        init: init,
        dispose: (state) => state.controller?.onDelete(),
      );
}
