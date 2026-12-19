import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/pages/separar/grid/separar_grid_controller.dart';

import 'package:app_expedicao/src/model/expedicao_separar_item_consulta_model.dart';

ExpedicaoSepararItemConsultaModel _linha({
  double qtd = 10,
  double sep = 0,
  double falta = 0,
}) {
  return ExpedicaoSepararItemConsultaModel(
    codEmpresa: 1,
    codSepararEstoque: 1,
    item: '00001',
    origem: 'PED',
    codOrigem: 1,
    codProduto: 41946,
    nomeProduto: 'CABO',
    ativo: 'S',
    codTipoProduto: 'PA',
    codUnidadeMedida: 'UN',
    nomeUnidadeMedida: 'Unidade',
    codGrupoProduto: 1,
    nomeGrupoProduto: 'Grupo',
    codLocalArmazenagem: 1,
    nomeLocaArmazenagem: 'Local',
    quantidade: qtd,
    quantidadeInterna: qtd,
    quantidadeExterna: 0,
    quantidadeSeparacao: sep,
    quantidadeFaltaEstoque: falta,
  );
}

void main() {
  test('Pedido mantém quatro casas no limite decimal, inclusive na cópia e no JSON', () {
    final json = {
      ..._linha().toJson(),
      'Quantidade': '99999999999999.0002',
      'QuantidadeSeparacao': '99999999999999.0001',
      'QuantidadeFaltaEstoque': '0.0000',
    };
    final linha = ExpedicaoSepararItemConsultaModel.fromJson(json);
    expect(linha.quantidade, linha.quantidadeSeparacao);
    expect(linha.saldoEscala4, 1);
    final atualizada = ExpedicaoSepararItemConsultaModel.fromJson({
      ...json,
      'QuantidadeSeparacao': '99999999999999.0002',
    });
    expect(atualizada.isCompleto, isTrue);
    expect(atualizada.toJson()['QuantidadeSeparacao'], '99999999999999.0002');
    expect(linha.aindaPendente, isTrue);
    expect(linha.comportaScan(0.0001), isTrue);
    expect(linha.comportaScan(0.0002), isFalse);
    final completa = linha.copyWith(quantidadeFaltaEstoque: 0.0001);
    expect(completa.isCompleto, isTrue);
    expect(completa.toJson()['Quantidade'], json['Quantidade']);
    expect(
      completa.toJson()['QuantidadeSeparacao'],
      json['QuantidadeSeparacao'],
    );
    expect(completa.copyWith(quantidadeFaltaEstoque: 0.0002).excedido, isTrue);
    expect(
      () => ExpedicaoSepararItemConsultaModel.fromJson({
        ...json,
        'QuantidadeSeparacao': '1.00001',
      }),
      throwsFormatException,
    );
  });

  test('scan usa o saldo da linha mesmo com produto e barras repetidos', () {
    Get.put(ProcessoExecutavelModel.empty());
    addTearDown(() => Get.reset());
    final grid = SepararGridController();
    final primeira = _linha(sep: 7, falta: 3).copyWith(codigoBarras: '789001');
    final segunda = primeira.copyWith(item: '00002', quantidadeFaltaEstoque: 0);
    grid.addAllGrid([primeira, segunda]);
    grid.highlightedItem = primeira.item;
    for (final codigo in ['41946', '789001']) {
      expect(grid.linhaParaScan(codigo, 30000), same(segunda));
      expect(grid.linhaParaScan(codigo, 40000)!.comportaScan(4), isFalse);
    }
  });
  group('ExpedicaoSepararItemConsultaModel conclusão (regra 31)', () {
    test('físico igual à demanda conclui sem quebra', () {
      final linha = _linha(sep: 10);
      expect(linha.isCompleto, isTrue);
      expect(linha.aindaPendente, isFalse);
      expect(linha.excedido, isFalse);
    });

    test('7 físicas + 3 de quebra concluem a linha de 10', () {
      final linha = _linha(sep: 7, falta: 3);
      expect(linha.quantidadeTratada, 10);
      expect(linha.isCompleto, isTrue);
      expect(linha.aindaPendente, isFalse);
      expect(linha.excedido, isFalse);
    });

    test('F12 compara físico e falta na precisão decimal do servidor', () {
      final linha = _linha(qtd: 0.3, sep: 0.1, falta: 0.2);
      expect(linha.isCompleto, isTrue);
      expect(linha.excedido, isFalse);
      expect(linha.aindaPendente, isFalse);
      expect(_linha(qtd: 0.3001, sep: 0.1, falta: 0.2).aindaPendente, isTrue);
      expect(_linha(qtd: 0.2999, sep: 0.1, falta: 0.2).excedido, isTrue);
    });

    test('quebra total conclui a linha', () {
      final linha = _linha(sep: 0, falta: 10);
      expect(linha.isCompleto, isTrue);
      expect(linha.aindaPendente, isFalse);
      expect(linha.temFaltaRegistrada, isTrue);
    });

    test('sem quebra não tem falta registrada', () {
      expect(_linha(sep: 8).temFaltaRegistrada, isFalse);
    });

    test('físico sem quebra suficiente permanece pendente', () {
      final linha = _linha(sep: 8, falta: 0);
      expect(linha.isCompleto, isFalse);
      expect(linha.aindaPendente, isTrue);
      expect(linha.excedido, isFalse);
    });

    test('7 físicas + 2 de quebra ainda deixam 1 pendente', () {
      final linha = _linha(sep: 7, falta: 2);
      expect(linha.isCompleto, isFalse);
      expect(linha.aindaPendente, isTrue);
    });

    test('físico + quebra acima da demanda é excesso, não conclusão', () {
      final linha = _linha(sep: 8, falta: 3);
      expect(linha.isCompleto, isFalse);
      expect(linha.aindaPendente, isFalse);
      expect(linha.excedido, isTrue);
    });
  });
}
