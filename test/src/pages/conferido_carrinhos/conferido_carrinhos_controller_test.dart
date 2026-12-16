import 'package:app_expedicao/src/pages/conferido_carrinhos/conferido_carrinhos_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Confirmação do carrinho na conferência', () {
    final resumo = ConferidoCarrinhosController.resumoConfirmacao;

    test('salvamento com uma leitura avisa sobre o modo de consulta', () {
      expect(
        resumo(cancelar: false, leituras: 1),
        '1 leitura será salva.\nO carrinho ficará em modo de consulta.',
      );
    });

    test('salvamento mostra o total de leituras no plural', () {
      expect(
        resumo(cancelar: false, leituras: 5),
        '5 leituras serão salvas.\nO carrinho ficará em modo de consulta.',
      );
    });

    test('cancelamento sem leituras permite nova conferência', () {
      expect(
        resumo(cancelar: true, leituras: 0),
        'Nenhuma leitura registrada.\nO carrinho poderá ser conferido novamente.',
      );
    });

    test('cancelamento de uma leitura usa o singular', () {
      expect(
        resumo(cancelar: true, leituras: 1),
        '1 leitura será cancelada.\nO carrinho poderá ser conferido novamente.',
      );
    });

    test('cancelamento no limite do lote informa todas as leituras', () {
      expect(
        resumo(cancelar: true, leituras: 1500),
        '1500 leituras serão canceladas.\nO carrinho poderá ser conferido novamente.',
      );
    });
  });
}
