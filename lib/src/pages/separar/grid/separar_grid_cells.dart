import 'package:app_expedicao/src/model/falta_estoque_quantidade.dart';
import 'package:material_ui/material_ui.dart';

class SepararGridCell {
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
        style: SepararGridCell.textStyleCell(),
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
        style: SepararGridCell.textStyleCell(),
      ),
    );
  }

  static Container defaultMoneyCell(int value, {bool destacar = false}) {
    final style = textStyleCell();
    final decimal = FaltaEstoqueQuantidade.deEscala4Int(value);
    final display = decimal.replaceFirst(RegExp(r'0{1,3}$'), '');
    return Container(
      padding: const EdgeInsets.all(10),
      alignment: Alignment.centerRight,
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey, width: 0.2),
      ),
      child: Text(
        display,
        style: destacar
            ? style.copyWith(
                color: Colors.red.shade900,
                fontWeight: FontWeight.bold,
              )
            : style,
      ),
    );
  }

  static SizedBox defaultImageCell(Image value) {
    return SizedBox(
      child: Container(
        padding: const EdgeInsets.all(10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border.all(
            color: Colors.grey,
            width: 0.2,
          ),
        ),
        child: value,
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
