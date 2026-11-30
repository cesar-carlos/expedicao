import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app_expedicao/src/pages/separar/grid/separar_grid_controller.dart';

class SepararGridFooter extends StatelessWidget {
  const SepararGridFooter({super.key});

  @override
  Widget build(BuildContext context) {
    return GetBuilder<SepararGridController>(
      id: SepararGridController.footerId,
      builder: (controller) {
      return Container(
        height: 30,
        color: Colors.grey[200],
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(
            'Total de Itens: ${controller.itensSort.length}',
            style: const TextStyle(
              color: Colors.black,
              fontSize: 12,
            ),
          ),
        ]),
      );
    });
  }
}
