import 'package:app_expedicao/src/model/retirada_recuperacao.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mantém precisão de 24 inteiros e quatro casas sem usar double', () {
    final progresso = RetiradaRecuperacao.ler(
      '999999999999999999999999.9999',
      '999999999999999999999999.9998',
    )!;
    expect(progresso.pendente, '0.0001');
    expect(
      progresso.normalizarTotal('999999999999999999999999,9999'),
      progresso.prevista,
    );
    expect(RetiradaRecuperacao.exibir('120.0000'), '120');
    expect(RetiradaRecuperacao.exibir('1.2300'), '1,23');
  });

  test('normaliza o acumulado e recusa redução, repetição e excesso', () {
    final progresso = RetiradaRecuperacao.ler('4.0000', '2.0000')!;
    expect(progresso.normalizarTotal('2,0001'), '2.0001');
    expect(progresso.normalizarTotal('4'), '4.0000');
    for (final erro in [
      '2',
      '1',
      '0',
      '4.0001',
      '1.234,5',
      '2,00001',
      '-3',
      '3e0',
      '3.',
      '',
    ]) {
      expect(progresso.normalizarTotal(erro), isNull, reason: erro);
    }
  });
}
