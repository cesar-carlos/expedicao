import 'package:app_expedicao/src/pages/separarado_carrinhos/separarado_carrinhos_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Confirmação de salvamento do carrinho', () {
    final resumo = SeparadoCarrinhosController.resumoSalvamento;

    test('informa quando não há faltas e ignora cancelados', () {
      expect(
        resumo(['SP', 'FN', 'CA']),
        '2 registros de separação\nNenhuma falta de estoque',
      );
    });

    test('mostra separação e falta no singular sem somá-las', () {
      expect(
        resumo(['SP', 'QE']),
        '1 registro de separação\n1 falta de estoque',
      );
    });

    test('identifica um carrinho somente com faltas', () {
      expect(
        resumo(['QE', 'QE']),
        'Nenhum produto separado\n2 faltas de estoque',
      );
    });
  });
}
