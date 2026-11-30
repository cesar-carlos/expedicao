import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app_expedicao/src/pages/splash/splash_controller.dart';
import 'package:app_expedicao/src/pages/splash/widget/carregando_widget.dart';

class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    return GetBuilder<SplashController>(
      builder: (_) => const CarregandoWidget(),
    );
  }
}
