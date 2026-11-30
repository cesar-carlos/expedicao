import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app_expedicao/src/pages/separarado_carrinhos/grid/separarado_carrinho_grid_controller.dart';

class SeparadoCarrinhoGridFooter extends StatelessWidget {
  const SeparadoCarrinhoGridFooter({super.key});

  @override
  Widget build(BuildContext context) {
    return GetBuilder<SeparadoCarrinhoGridController>(
      builder: (controller) {
        return Container(
          height: 30,
          color: Colors.grey[200],
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(
              'Total de Itens: ${controller.itens.length}',
              style: const TextStyle(
                color: Colors.black,
                fontSize: 12,
              ),
            ),
          ]),
        );
      },
    );
  }
}
