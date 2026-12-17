import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app_expedicao/src/pages/splash/splash_controller.dart';
import 'package:app_expedicao/src/pages/splash/widget/carregando_widget.dart';
import 'package:app_expedicao/src/pages/splash/widget/aviso_versao.dart';
import 'package:app_expedicao/src/routes/app_router.dart';
import 'package:app_expedicao/src/app/app_encerrar.dart';

class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    return GetBuilder<SplashController>(
      builder: (controller) => controller.mostrarAviso
          ? AvisoVersao(
              instalada: controller.instalada,
              politica: controller.politica,
              responder: controller.responderAviso,
              configurar: () => Get.offAllNamed(AppRouter.login),
              sair: AppEncerrar.agora,
            )
          : const CarregandoWidget(),
    );
  }
}
