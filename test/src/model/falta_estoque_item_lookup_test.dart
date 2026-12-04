import 'package:flutter_test/flutter_test.dart';

import 'package:app_expedicao/src/model/expedicao_separar_item_consulta_model.dart';
import 'package:app_expedicao/src/model/falta_estoque_item_lookup.dart';

ExpedicaoSepararItemConsultaModel _linha({
  String item = '00001',
  int produto = 100,
  int? setor,
  double qtd = 10,
  double sep = 0,
  double falta = 0,
  String? barras,
}) {
  return ExpedicaoSepararItemConsultaModel(
    codEmpresa: 1,
    codSepararEstoque: 1,
    item: item,
    origem: 'PED',
    codOrigem: 1,
    codProduto: produto,
    nomeProduto: 'Produto $produto',
    ativo: 'S',
    codTipoProduto: 'PA',
    codUnidadeMedida: 'UN',
    nomeUnidadeMedida: 'Unidade',
    codGrupoProduto: 1,
    nomeGrupoProduto: 'Grupo',
    codSetorEstoque: setor,
    codigoBarras: barras,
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
  group('FaltaEstoqueItemLookup.encontrar', () {
    test('recusa código vazio', () {
      final resultado = FaltaEstoqueItemLookup.encontrar(
        codigo: '  ',
        itens: [_linha()],
      );
      expect(resultado.status, FaltaEstoqueItemLookupStatus.vazio);
      expect(resultado.ok, isFalse);
    });

    test('não encontra código ausente da separação', () {
      final resultado = FaltaEstoqueItemLookup.encontrar(
        codigo: '999',
        itens: [_linha(produto: 100)],
      );
      expect(resultado.status, FaltaEstoqueItemLookupStatus.naoEncontrado);
    });

    test('localiza pelo item da separação (00001 ou 1)', () {
      final itens = [_linha(item: '00001', produto: 29826)];
      expect(
        FaltaEstoqueItemLookup.encontrar(
          codigo: '00001',
          itens: itens,
        ).linha?.item,
        '00001',
      );
      expect(
        FaltaEstoqueItemLookup.encontrar(codigo: '1', itens: itens).linha?.item,
        '00001',
      );
    });

    test('localiza pelo código de produto', () {
      final resultado = FaltaEstoqueItemLookup.encontrar(
        codigo: '29826',
        itens: [_linha(item: '00003', produto: 29826)],
      );
      expect(resultado.ok, isTrue);
      expect(resultado.linha?.codProduto, 29826);
    });

    test('localiza pelo código de barras', () {
      final resultado = FaltaEstoqueItemLookup.encontrar(
        codigo: '789100',
        itens: [_linha(item: '00002', produto: 50, barras: '789100')],
      );
      expect(resultado.ok, isTrue);
      expect(resultado.linha?.item, '00002');
    });

    test(
      'recusa quando usuário e produto têm CodSetorEstoque > 0 e diferentes',
      () {
        final resultado = FaltaEstoqueItemLookup.encontrar(
          codigo: '100',
          itens: [_linha(produto: 100, setor: 2)],
          codSetorEstoque: 3,
        );
        expect(resultado.status, FaltaEstoqueItemLookupStatus.foraDoSetor);
      },
    );

    test('aceita quando usuário e produto têm o mesmo CodSetorEstoque > 0', () {
      final resultado = FaltaEstoqueItemLookup.encontrar(
        codigo: '100',
        itens: [_linha(produto: 100, setor: 3)],
        codSetorEstoque: 3,
      );
      expect(resultado.ok, isTrue);
    });

    test('não faz bind quando o CodSetorEstoque do usuário é 0', () {
      final resultado = FaltaEstoqueItemLookup.encontrar(
        codigo: '100',
        itens: [_linha(produto: 100, setor: 7)],
        codSetorEstoque: 0,
      );
      expect(resultado.ok, isTrue);
      expect(resultado.linha?.codProduto, 100);
    });

    test('não faz bind quando o CodSetorEstoque do produto é 0', () {
      final resultado = FaltaEstoqueItemLookup.encontrar(
        codigo: '100',
        itens: [_linha(produto: 100, setor: 0)],
        codSetorEstoque: 3,
      );
      expect(resultado.ok, isTrue);
    });

    test('não faz bind quando o CodSetorEstoque do produto é nulo', () {
      final resultado = FaltaEstoqueItemLookup.encontrar(
        codigo: '100',
        itens: [_linha(produto: 100)],
        codSetorEstoque: 3,
      );
      expect(resultado.ok, isTrue);
    });

    test('ambíguo quando o produto tem duas linhas pendentes', () {
      final resultado = FaltaEstoqueItemLookup.encontrar(
        codigo: '100',
        itens: [
          _linha(item: '00001', produto: 100, qtd: 10, sep: 0),
          _linha(item: '00002', produto: 100, qtd: 5, sep: 0),
        ],
      );
      expect(resultado.status, FaltaEstoqueItemLookupStatus.ambiguo);
    });

    test('escolhe a linha pendente quando a outra já foi separada', () {
      final resultado = FaltaEstoqueItemLookup.encontrar(
        codigo: '100',
        itens: [
          _linha(item: '00001', produto: 100, qtd: 10, sep: 10),
          _linha(item: '00002', produto: 100, qtd: 5, sep: 0),
        ],
      );
      expect(resultado.ok, isTrue);
      expect(resultado.linha?.item, '00002');
    });

    test('linha coberta por físico + falta não conta como pendente', () {
      final resultado = FaltaEstoqueItemLookup.encontrar(
        codigo: '100',
        itens: [
          _linha(item: '00001', produto: 100, qtd: 10, sep: 7, falta: 3),
          _linha(item: '00002', produto: 100, qtd: 5, sep: 0),
        ],
      );
      expect(resultado.ok, isTrue);
      expect(resultado.linha?.item, '00002');
    });

    test('ambíguo quando o mesmo código de barras aponta duas linhas', () {
      final resultado = FaltaEstoqueItemLookup.encontrar(
        codigo: '789100',
        itens: [
          _linha(item: '00001', produto: 50, barras: '789100'),
          _linha(item: '00002', produto: 50, barras: '789100'),
        ],
      );
      expect(resultado.status, FaltaEstoqueItemLookupStatus.ambiguo);
    });
  });

  test('consulta sem QuantidadeFaltaEstoque assume zero', () {
    final linha = ExpedicaoSepararItemConsultaModel.fromJson({
      'CodEmpresa': 1,
      'CodSepararEstoque': 1,
      'Item': '00001',
      'Origem': 'PED',
      'CodOrigem': 1,
      'CodProduto': 100,
      'NomeProduto': 'Produto',
      'Ativo': 'S',
      'CodTipoProduto': 'PA',
      'CodUnidadeMedida': 'UN',
      'NomeUnidadeMedida': 'Unidade',
      'CodGrupoProduto': 1,
      'NomeGrupoProduto': 'Grupo',
      'CodLocalArmazenagem': 1,
      'NomeLocaArmazenagem': 'Local',
      'Quantidade': '10.0000',
      'QuantidadeInterna': '10.0000',
      'QuantidadeExterna': '0.0000',
      'QuantidadeSeparacao': '7.0000',
    });
    expect(linha.quantidadeFaltaEstoque, 0);
    expect(linha.aindaPendente, isTrue);
  });
}
