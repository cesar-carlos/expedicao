import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app_expedicao/src/app/app_color.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_consulta_model.dart';
import 'package:app_expedicao/src/pages/separacao/grid_separacao/separacao_carrinho_grid_controller.dart';

ExpedicaSeparacaoItemConsultaModel _item(
  String item, {
  String estagio = '7',
  String situacao = 'SP',
}) {
  return ExpedicaSeparacaoItemConsultaModel(
    codEmpresa: 1,
    codSepararEstoque: 71,
    item: item,
    sessionId: 's',
    situacao: situacao,
    codCarrinho: 7,
    nomeCarrinho: 'CARRINHO 7',
    codigoBarrasCarrinho: '7',
    codCarrinhoPercurso: 100,
    itemCarrinhoPercurso: estagio,
    codProduto: 1,
    nomeProduto: 'P',
    codUnidadeMedida: 'UN',
    nomeUnidadeMedida: 'Unidade',
    codGrupoProduto: 1,
    nomeGrupoProduto: 'G',
    codSeparador: 1,
    nomeSeparador: 'A',
    dataSeparacao: DateTime(2026, 12, 4),
    horaSeparacao: '14:00:00',
    quantidade: 1,
  );
}

void main() {
  test('replaceAllGrid recoloca os itens ao reabrir o carrinho', () {
    final controller = SeparacaoCarrinhoGridController();
    controller.addAllGrid([_item('9'), _item('8')]);
    expect(controller.itens, hasLength(2));

    controller.replaceAllGrid([_item('6'), _item('4'), _item('3')]);
    expect(controller.itens.map((el) => el.item), ['6', '4', '3']);
  });

  test('replaceAllGrid vazio zera a grade', () {
    final controller = SeparacaoCarrinhoGridController();
    controller.addAllGrid([_item('9')]);
    controller.replaceAllGrid(const []);
    expect(controller.itens, isEmpty);
  });

  test('rowColor pinta a quebra de estoque e deixa o scan branco', () {
    final controller = SeparacaoCarrinhoGridController();
    expect(
      controller.rowColor(_item('22', situacao: 'QE')),
      AppColor.gridRowQuebraEstoque,
    );
    expect(controller.rowColor(_item('9')), Colors.white);
    expect(
      AppColor.gridRowQuebraEstoque,
      isNot(AppColor.gridRowSelectedComplit),
    );
  });
}
