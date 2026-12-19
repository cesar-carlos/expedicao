import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:app_expedicao/src/service/leitura_conferencia.dart';

import 'package:app_expedicao/src/app/app_scan_quantidade.dart';
import 'package:app_expedicao/src/model/expedicao_conferir_item_consulta_model.dart';
import 'package:app_expedicao/src/model/expedicao_conferir_item_unidade_medida_consulta_model.dart';
import 'package:app_expedicao/src/pages/conferir/grid/conferir_grid_controller.dart';

ExpedicaoConferirItemConsultaModel _linha({
  int codProduto = 54150,
  String item = '00001',
  String? codigoBarras,
  double qtd = 3,
  double conferida = 0,
}) {
  return ExpedicaoConferirItemConsultaModel(
    codEmpresa: 1,
    codConferir: 1,
    item: item,
    origem: 'PED',
    codOrigem: 1,
    codCarrinhoPercurso: 1,
    itemCarrinhoPercurso: '00001',
    situacaoCarrinhoPercurso: 'CONFERINDO',
    codCarrinho: 15,
    codProduto: codProduto,
    nomeProduto: 'OLEO LUB',
    codUnidadeMedida: 'L',
    nomeUnidadeMedida: 'Litro',
    codGrupoProduto: 1,
    nomeGrupoProduto: 'Grupo',
    codigoBarras: codigoBarras,
    quantidade: qtd,
    quantidadeConferida: conferida,
  );
}

ExpedicaoConferirItemUnidadeMedidaConsultaModel _unidade({
  int codProduto = 54150,
  String item = '00001',
  String itemUnidade = '00001',
  String padrao = 'S',
  String? codigoBarras,
}) {
  return ExpedicaoConferirItemUnidadeMedidaConsultaModel(
    codEmpresa: 1,
    codConferir: 1,
    item: item,
    codProduto: codProduto,
    itemUnidadeMedida: itemUnidade,
    codUnidadeMedida: 'L',
    unidadeMedidaDescricao: 'Litro',
    unidadeMedidaPadrao: padrao,
    tipoFatorConversao: 'M',
    fatorConversao: 1,
    codigoBarras: codigoBarras,
  );
}

void main() {
  late ConferirGridController grid;

  setUp(() {
    Get.testMode = true;
    grid = ConferirGridController();
  });

  tearDown(Get.reset);

  test('separa unidades e recusa produto sem unidade inequívoca', () {
    final litro = _linha(qtd: 5, conferida: 1);
    final caixa = litro.copyWith(
      item: '00002',
      codUnidadeMedida: 'CX',
      quantidade: 3,
      quantidadeConferida: 2,
    );
    grid.addAllGrid([litro, caixa]);
    grid.addAllUnidade([
      _unidade(codigoBarras: '987'),
      _unidade(item: '00002', codigoBarras: '987'),
    ]);
    expect(grid.linhaParaScan('54150'), isNull);
    expect(grid.linhaParaScan('987'), same(litro));
    expect(LeituraConferencia.saldos(grid.itens), [
      LeituraConferencia.bipar(54150, 'L', 40000),
      LeituraConferencia.bipar(54150, 'CX', 10000),
    ]);
    expect(() => LeituraConferencia.saldos([litro, litro]), throwsA(anything));
  });

  test('mesmo double mantém saldo textual de 0,0001', () {
    final valor = ExpedicaoConferirItemConsultaModel.fromJson({
      ..._linha().toJson(),
      'Quantidade': '99999999999999.9999',
      'QuantidadeConferida': '99999999999999.9998',
    });
    expect(valor.isComplited(), false);
    expect(LeituraConferencia.saldos([valor]).single['Quantidade'], '0.0001');
    expect(
      () => LeituraConferencia.validarGrade([valor], []),
      throwsA(anything),
    );
  });

  group('linhaParaScan com atalho X*codigo', () {
    test('3*54150 acha o produto 54150 e usa quantidade 3', () {
      grid.addAllGrid([_linha()]);

      final leitura = AppScanQuantidade.parse('3*54150');
      final item = grid.linhaParaScan(leitura.codigo);

      expect(leitura.codigo, '54150');
      expect(leitura.quantidadeDigitada('1,000'), 3);
      expect(item, isNotNull);
      expect(item!.codProduto, 54150);
    });

    test('codigo de produto sem barras ainda encontra a linha', () {
      grid.addAllGrid([_linha(codigoBarras: null)]);

      expect(grid.linhaParaScan('54150')!.codProduto, 54150);
    });

    test('codigo de barras da linha encontra o produto', () {
      grid.addAllGrid([_linha(codigoBarras: '78954150')]);

      expect(grid.linhaParaScan('78954150')!.codProduto, 54150);
    });

    test('ConversaoUnidadeMedida.Codigo encontra o produto', () {
      grid.addAllGrid([_linha()]);
      grid.addAllUnidade([_unidade(padrao: 'N', codigoBarras: '43174')]);

      expect(grid.linhaParaScan('43174')!.codProduto, 54150);
    });

    test('atalho com codigo de barras usa a quantidade do prefixo', () {
      grid.addAllGrid([_linha(codigoBarras: '78954150')]);

      final leitura = AppScanQuantidade.parse('3*78954150');
      final item = grid.linhaParaScan(leitura.codigo);

      expect(leitura.quantidade, 3);
      expect(item!.codProduto, 54150);
    });

    test('sem parse, 3*54150 nao e codigo de produto', () {
      grid.addAllGrid([_linha()]);

      expect(grid.linhaParaScan('3*54150'), isNull);
    });
  });
}
