import 'package:flutter_test/flutter_test.dart';

import 'package:app_expedicao/src/app/app_helper.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_consulta_model.dart';

Map<String, dynamic> _json({Object? itemCarrinhoPercurso = '00007'}) {
  return {
    'CodEmpresa': 1,
    'CodSepararEstoque': 71,
    'Item': '00009',
    'SessionId': 'abc',
    'Situacao': 'SP',
    'CodCarrinho': 7,
    'NomeCarrinho': 'CARRINHO 7',
    'CodigoBarrasCarrinho': '7',
    'CodCarrinhoPercurso': 100,
    'ItemCarrinhoPercurso': itemCarrinhoPercurso,
    'CodProduto': 41946,
    'NomeProduto': 'CABO',
    'CodUnidadeMedida': 'UN',
    'NomeUnidadeMedida': 'Unidade',
    'CodGrupoProduto': 1,
    'NomeGrupoProduto': 'Grupo',
    'CodSeparador': 1,
    'NomeSeparador': 'Administrador',
    'DataSeparacao': '2026-12-04',
    'HoraSeparacao': '14:32:20',
    'Quantidade': '1.0000',
  };
}

void main() {
  test(
    'fromJson aceita ItemCarrinhoPercurso numérico e compara com o estágio',
    () {
      final linha = ExpedicaSeparacaoItemConsultaModel.fromJson(
        _json(itemCarrinhoPercurso: 7),
      );
      expect(linha.itemCarrinhoPercurso, '7');
      expect(
        AppHelper.sameGridItem(linha.itemCarrinhoPercurso, '00007'),
        isTrue,
      );
    },
  );

  test('fromJson aceita ItemCarrinhoPercurso já formatado', () {
    final linha = ExpedicaSeparacaoItemConsultaModel.fromJson(_json());
    expect(AppHelper.sameGridItem(linha.itemCarrinhoPercurso, '7'), isTrue);
  });

  test('pertenceAoEstagio trata 7 e 00007 como o mesmo estágio', () {
    final linha = ExpedicaSeparacaoItemConsultaModel.fromJson(_json());
    expect(
      linha.pertenceAoEstagio(
        codEmpresa: 1,
        codCarrinhoPercurso: 100,
        item: '00007',
        codCarrinho: 6,
      ),
      isTrue,
    );
    expect(
      linha.pertenceAoEstagio(
        codEmpresa: 1,
        codCarrinhoPercurso: 100,
        item: '7',
        codCarrinho: 6,
      ),
      isTrue,
    );
  });

  test('não mistura estágios do mesmo carrinho e percurso', () {
    final linha = ExpedicaSeparacaoItemConsultaModel.fromJson(_json());
    expect(
      linha.pertenceAoEstagio(
        codEmpresa: 1,
        codCarrinhoPercurso: 100,
        item: '00008',
        codCarrinho: 7,
      ),
      isFalse,
    );
  });

  test('pertenceAoEstagio não mistura outro percurso', () {
    final linha = ExpedicaSeparacaoItemConsultaModel.fromJson(_json());
    expect(
      linha.pertenceAoEstagio(
        codEmpresa: 1,
        codCarrinhoPercurso: 99,
        item: '00007',
        codCarrinho: 7,
      ),
      isFalse,
    );
  });

  test('fromJson não quebra se o JOIN do carrinho vier nulo', () {
    final linha = ExpedicaSeparacaoItemConsultaModel.fromJson(
      _json()
        ..['CodCarrinho'] = null
        ..['NomeCarrinho'] = null
        ..['CodigoBarrasCarrinho'] = null,
    );
    expect(linha.codCarrinho, 0);
    expect(linha.nomeCarrinho, '');
    expect(AppHelper.sameGridItem(linha.itemCarrinhoPercurso, '00007'), isTrue);
  });
}
