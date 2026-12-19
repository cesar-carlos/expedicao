import 'package:app_expedicao/src/model/falta_estoque_quantidade.dart';
import 'package:material_ui/material_ui.dart';

class SeparacaoCarrinhoGridCells {
  static TextStyle textStyleCell() {
    return const TextStyle(
      color: Colors.black,
      fontSize: 12,
    );
  }

  static Container defaultCells<T>(T value, {alignment = Alignment.centerLeft}) {
    return Container(
      padding: const EdgeInsets.all(2),
      alignment: alignment,
      decoration: BoxDecoration(
        border: Border.all(
          color: Colors.grey,
          width: 0.2,
        ),
      ),
      child: Text(
        value == null ? '' : value.toString(),
        style: SeparacaoCarrinhoGridCells.textStyleCell(),
      ),
    );
  }

  static Container defaultIntCell(int value) {
    return Container(
      padding: const EdgeInsets.all(10),
      alignment: Alignment.centerRight,
      decoration: BoxDecoration(
        border: Border.all(
          color: Colors.grey,
          width: 0.2,
        ),
      ),
      child: Text(
        value.toString(),
        style: SeparacaoCarrinhoGridCells.textStyleCell(),
      ),
    );
  }

  static Container defaultMoneyCell(int value) {
    final display = FaltaEstoqueQuantidade.paraExibicao(FaltaEstoqueQuantidade.deEscala4Int(value));

    return Container(
      padding: const EdgeInsets.all(10),
      alignment: Alignment.centerRight,
      decoration: BoxDecoration(
        border: Border.all(
          color: Colors.grey,
          width: 0.2,
        ),
      ),
      child: Text(
        display,
        style: SeparacaoCarrinhoGridCells.textStyleCell(),
      ),
    );
  }

  static SizedBox defaultWidgetCell(Widget value) {
    return SizedBox(
      child: Container(
        child: value,
      ),
    );
  }
}
