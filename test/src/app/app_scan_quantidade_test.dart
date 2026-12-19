import 'package:flutter_test/flutter_test.dart';
import 'package:app_expedicao/src/model/expedicao_separar_item_unidade_medida_consulta_model.dart';

import 'package:app_expedicao/src/app/app_scan_quantidade.dart';

void main() {
  test('fator textual não perde dígitos na unidade de separação', () {
    final unidade = ExpedicaoSepararItemUnidadeMedidaConsultaModel.fromJson({
      'CodEmpresa': 1,
      'CodSepararEstoque': 2,
      'Item': '00001',
      'CodProduto': 3,
      'ItemUnidadeMedida': '00001',
      'CodUnidadeMedida': 'UN',
      'UnidadeMedidaDescricao': 'Unidade',
      'FatorConversao': '99999999999999.0001',
    });
    expect(unidade.toJson()['FatorConversao'], '99999999999999.0001');
    expect(
      AppScanQuantidade.parse('1*123')
          .quantidadeSeparacao('2', fator: unidade.fatorConversao),
      999999999999990001,
    );
  });
  test('SE preserva 14+4 no campo, no atalho e na conversão', () {
    final leitura = AppScanQuantidade.parse('123');
    expect(
      leitura.quantidadeSeparacao('99999999999999,9999'),
      999999999999999999,
    );
    expect(
      AppScanQuantidade.parse('99999999999999.0001*123')
          .quantidadeSeparacao('1'),
      999999999999990001,
    );
    expect(
      leitura.quantidadeSeparacao('0,0001', fator: '99999999999999.0000'),
      99999999999999,
    );
    expect(
      leitura.quantidadeSeparacao('0,3', fator: '0.1', multiplicar: false),
      30000,
    );
    expect(
      leitura.quantidadeSeparacao('99999999999999.9999', fator: '1.00000000'),
      999999999999999999,
    );
  });

  test('SE rejeita excesso de escala, fator inválido e divisão não exata', () {
    final leitura = AppScanQuantidade.parse('123');
    for (final entrada in ['0', '1,00001', '100000000000000', '-1']) {
      expect(leitura.quantidadeSeparacao(entrada), isNull);
    }
    expect(
      AppScanQuantidade.parse('1,00001*123').quantidadeSeparacao('1'),
      isNull,
    );
    expect(
      leitura.quantidadeSeparacao('1', fator: '3', multiplicar: false),
      isNull,
    );
    expect(leitura.quantidadeSeparacao('0,0001', fator: '0.5'), isNull);
    expect(leitura.quantidadeSeparacao('99999999999999', fator: '2'), isNull);
    for (final fator in ['0', '', '-1', 'NaN']) {
      expect(leitura.quantidadeSeparacao('1', fator: fator), isNull);
    }
  });

  group('AppScanQuantidade.parse', () {
    test('sem asterisco usa o texto inteiro e deixa a quantidade do campo', () {
      final leitura = AppScanQuantidade.parse('789123');

      expect(leitura.codigo, '789123');
      expect(leitura.quantidade, isNull);
      expect(leitura.usouAtalho, isFalse);
      expect(leitura.quantidadeDigitada('1,000'), 1);
    });

    test('corta espaco nas pontas do codigo', () {
      expect(AppScanQuantidade.parse('  43174  ').codigo, '43174');
    });

    test('atalho inteiro X*codigo', () {
      final leitura = AppScanQuantidade.parse('5*789123');

      expect(leitura.codigo, '789123');
      expect(leitura.quantidade, 5);
      expect(leitura.usouAtalho, isTrue);
      expect(leitura.quantidadeDigitada('1,000'), 5);
    });

    test('3*54150 separa quantidade 3 e codigo 54150', () {
      final leitura = AppScanQuantidade.parse('3*54150');

      expect(leitura.codigo, '54150');
      expect(leitura.quantidade, 3);
      expect(leitura.quantidadeDigitada('1,000'), 3);
    });

    test('atalho com codigo de barras', () {
      final leitura = AppScanQuantidade.parse('10*7891234567890');

      expect(leitura.codigo, '7891234567890');
      expect(leitura.quantidade, 10);
    });

    test('aceita espaco em volta do asterisco', () {
      final leitura = AppScanQuantidade.parse('  3 * 456  ');

      expect(leitura.codigo, '456');
      expect(leitura.quantidade, 3);
    });

    test('aceita decimal com virgula', () {
      final leitura = AppScanQuantidade.parse('2,5*123');

      expect(leitura.codigo, '123');
      expect(leitura.quantidade, 2.5);
    });

    test('aceita decimal com ponto', () {
      final leitura = AppScanQuantidade.parse('1.5*123');

      expect(leitura.quantidade, 1.5);
      expect(leitura.codigo, '123');
    });

    test('aceita formato brasileiro 1.234,5', () {
      final leitura = AppScanQuantidade.parse('1.234,5*99');

      expect(leitura.quantidade, 1234.5);
      expect(leitura.codigo, '99');
    });

    test('quantidade 5,000 do atalho e 5, nao mil', () {
      final leitura = AppScanQuantidade.parse('5,000*123');

      expect(leitura.quantidade, 5);
    });

    test('atalho vence o campo quantidade', () {
      expect(AppScanQuantidade.parse('8*10').quantidadeDigitada('3,000'), 8);
    });

    test('sem atalho usa o campo quantidade', () {
      expect(AppScanQuantidade.parse('10').quantidadeDigitada('3,000'), 3);
    });

    test('5* sem codigo e atalho incompleto', () {
      final leitura = AppScanQuantidade.parse('5*');

      expect(leitura.codigo, isEmpty);
      expect(leitura.quantidade, isNull);
      expect(leitura.atalhoSemCodigo, isTrue);
      expect(leitura.usouAtalho, isTrue);
    });

    test('0*codigo recusa a quantidade do atalho', () {
      final leitura = AppScanQuantidade.parse('0*123');

      expect(leitura.codigo, '123');
      expect(leitura.quantidade, isNull);
      expect(leitura.atalhoQuantidadeInvalida, isTrue);
    });

    test('esquerda que nao e quantidade deixa o texto inteiro como codigo', () {
      final leitura = AppScanQuantidade.parse('ABC*123');

      expect(leitura.codigo, 'ABC*123');
      expect(leitura.quantidade, isNull);
      expect(leitura.usouAtalho, isFalse);
    });

    test('asterisco no comeco nao e atalho', () {
      final leitura = AppScanQuantidade.parse('*123');

      expect(leitura.codigo, '*123');
      expect(leitura.usouAtalho, isFalse);
    });

    test('texto vazio devolve codigo vazio', () {
      expect(AppScanQuantidade.parse('').codigo, isEmpty);
      expect(AppScanQuantidade.parse('   ').codigo, isEmpty);
    });
  });
}
