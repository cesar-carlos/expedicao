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

  test('conta o excesso restante na retomada sem reduzir o acumulado', () {
    final p = RetiradaRecuperacao.ler('10.0000', '4.0000')!;
    expect(p.totalPelaContagem('3'), '7.0000');
    expect(p.totalPelaContagem('0'), '10.0000');
    expect(p.totalPelaContagem('6,0000'), '4.0000');
    expect(p.totalPelaContagem('0,0001'), '9.9999');
    for (final invalido in ['6.0001', '0,00001', '-1', '', 'NaN', '1e0']) {
      expect(p.totalPelaContagem(invalido), isNull);
    }
    final grande = RetiradaRecuperacao.ler(
      '999999999999999999999999.9999',
      '0.0000',
    )!;
    expect(grande.totalPelaContagem('999999999999999999999999.9998'), '0.0001');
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
