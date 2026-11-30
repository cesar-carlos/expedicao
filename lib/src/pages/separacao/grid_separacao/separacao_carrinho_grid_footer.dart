import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app_expedicao/src/pages/separacao/grid_separacao/separacao_carrinho_grid_controller.dart';

class SeparacaoCarrinhoGridFooter extends StatelessWidget {
  final int codCarrinho;
  final String item;

  const SeparacaoCarrinhoGridFooter({
    super.key,
    required this.codCarrinho,
    required this.item,
  });

  @override
  Widget build(BuildContext context) {
    return GetBuilder<SeparacaoCarrinhoGridController>(
      id: SeparacaoCarrinhoGridController.footerId,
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
    });
  }
}
