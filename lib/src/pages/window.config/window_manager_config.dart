import 'dart:async';
import 'dart:ui' show Size;

import 'package:get/get.dart';
import 'package:window_manager/window_manager.dart';

import 'package:app_expedicao/src/app/app_encerrar.dart';
import 'package:app_expedicao/src/app/app_event_state.dart';

class WindowManagerConfig {
  static const _tamanho = Size(1250, 720);

  Future<void> config() async {
    final window = await _aguardarJanela();

    window.title = 'Expedição Estoque';
    window.setSize(_tamanho.toNative(), false);
    window.minimumSize = _tamanho.toNative();
    window.titleBarStyle = TitleBarStyle.normal;
    window.isVisibleInTaskbar = true;
    window.isMaximizable = false;
    window.isMinimizable = false;
    window.center();

    window.addListener((event) {
      if (event is! WindowCloseRequestedEvent) return;
      if (AppEncerrar.estaEncerrando) return;
      event.request.cancel();
      if (!Get.isRegistered<AppEventState>()) return;
      if (!Get.find<AppEventState>().canCloseWindow) return;
      unawaited(AppEncerrar.agora());
    });

    window.show();
    window.focus();
  }

  Future<Window> _aguardarJanela() async {
    for (var i = 0; i < 80; i++) {
      final atual = WindowManager.instance.getCurrent();
      if (atual != null) return atual;
      final todas = WindowManager.instance.getAll();
      if (todas.isNotEmpty) return todas.first;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    throw StateError('Janela do aplicativo não encontrada.');
  }
}
