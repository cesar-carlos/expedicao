import 'package:flutter_test/flutter_test.dart';

import 'package:app_expedicao/src/model/falta_estoque_quantidade.dart';

void main() {
  group('FaltaEstoqueQuantidade.paraContrato', () {
    test('converte digitação brasileira para string 14+4', () {
      expect(FaltaEstoqueQuantidade.paraContrato('3,000'), '3.0000');
      expect(FaltaEstoqueQuantidade.paraContrato('3'), '3.0000');
      expect(FaltaEstoqueQuantidade.paraContrato('10.5000'), '10.5000');
    });

    test('recusa sinal, expoente e precisão além de 4 casas', () {
      expect(FaltaEstoqueQuantidade.paraContrato('1,0000.1'), '');
      expect(FaltaEstoqueQuantidade.paraContrato('1.234,5678'), '1234.5678');
      expect(FaltaEstoqueQuantidade.paraContrato('-1'), '');
      expect(FaltaEstoqueQuantidade.paraContrato('1e3'), '');
      expect(FaltaEstoqueQuantidade.paraContrato('1.00001'), '');
    });

    test('positiva exige dígito 1-9', () {
      expect(FaltaEstoqueQuantidade.positiva('3.0000'), isTrue);
      expect(FaltaEstoqueQuantidade.positiva('0.0000'), isFalse);
      expect(FaltaEstoqueQuantidade.positiva('0.1000'), isTrue);
      expect(FaltaEstoqueQuantidade.positiva(''), isFalse);
    });

    test('restante é demanda menos físico', () {
      expect(FaltaEstoqueQuantidade.restante('10.0000', '7.0000'), '3.0000');
      expect(FaltaEstoqueQuantidade.restante('7.0000', '7.0000'), isNull);
    });

    test('semValorDigitado trata vazio e zero do formatador', () {
      expect(FaltaEstoqueQuantidade.semValorDigitado(''), isTrue);
      expect(FaltaEstoqueQuantidade.semValorDigitado('0,000'), isTrue);
      expect(FaltaEstoqueQuantidade.semValorDigitado('0.0000'), isTrue);
      expect(FaltaEstoqueQuantidade.semValorDigitado('3,000'), isFalse);
    });

    test('cabeNaLinha recusa falta maior que o restante e que a demanda', () {
      expect(
        FaltaEstoqueQuantidade.cabeNaLinha(
          demanda: '10.0000',
          fisico: '7.0000',
          falta: '3.0000',
        ),
        isTrue,
      );
      expect(
        FaltaEstoqueQuantidade.cabeNaLinha(
          demanda: '10.0000',
          fisico: '7.0000',
          falta: '4.0000',
        ),
        isFalse,
      );
      expect(
        FaltaEstoqueQuantidade.cabeNaLinha(
          demanda: '10.0000',
          fisico: '0.0000',
          falta: '11.0000',
        ),
        isFalse,
      );
    });
  });
}
