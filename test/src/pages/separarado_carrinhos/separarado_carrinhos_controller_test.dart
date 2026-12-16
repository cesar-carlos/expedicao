import 'package:app_expedicao/src/pages/separarado_carrinhos/separarado_carrinhos_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Confirmação de cancelamento do carrinho', () {
    final resumo = SeparadoCarrinhosController.resumoCancelamento;

    test('informa a liberação quando não há registros ativos', () {
      const vazio = 'O carrinho está vazio e será liberado.';
      expect(resumo([]), vazio);
      expect(resumo(['CA']), vazio);
    });

    test('conta os registros físicos sem incluir os cancelados', () {
      expect(
        resumo(['SP', 'CA', 'FN']),
        'O carrinho será liberado.\n2 registros de separação serão cancelados.',
      );
    });

    test('distingue uma separação de uma falta', () {
      expect(
        resumo(['SP', 'QE']),
        'O carrinho será liberado.\n'
        '1 registro de separação será cancelado.\n'
        '1 falta de estoque será cancelada.',
      );
    });

    test('avisa quando somente faltas serão canceladas', () {
      expect(
        resumo(['QE', 'CA', 'QE']),
        'O carrinho será liberado.\n2 faltas de estoque serão canceladas.',
      );
    });
  });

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
