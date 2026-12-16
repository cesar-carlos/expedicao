import 'package:flutter_test/flutter_test.dart';

import 'package:app_expedicao/src/service/separacao_carrinho_validacao.dart';
import 'package:app_expedicao/src/model/expedicao_situacao_model.dart';

void main() {
  group('SeparacaoCarrinhoValidacao', () {
    SeparacaoQuantidadeItem item({
      int produto = 1,
      String unidade = 'UN',
      double quantidade = 1,
    }) {
      return (
        codProduto: produto,
        codUnidadeMedida: unidade,
        quantidadeEscala4: (quantidade * 10000).round(),
      );
    }

    SeparacaoQuantidadeLote lote({
      int produto = 1,
      String unidade = 'UN',
      double quantidade = 1,
    }) => (
      codProduto: produto,
      codUnidadeMedida: unidade,
      quantidade: quantidade.toStringAsFixed(4),
    );

    test('F7 abate QE uma vez e mantém unidades independentes', () {
      final saldo = SeparacaoCarrinhoValidacao.pendentesParaSepararTudo(
        pedido: [
          lote(quantidade: 5),
          lote(quantidade: 5),
          lote(unidade: 'CX', quantidade: 3),
        ],
        ativos: [
          lote(quantidade: 2),
          lote(unidade: 'CX'),
        ],
      );
      expect(saldo, [lote(quantidade: 8), lote(unidade: 'CX', quantidade: 2)]);
    });
    test('F7 não reinsere saldo coberto por físico e falta', () {
      expect(
        SeparacaoCarrinhoValidacao.pendentesParaSepararTudo(
          pedido: [lote(quantidade: 0.3), lote(produto: 2, quantidade: 2.0001)],
          ativos: [
            lote(quantidade: 0.1),
            lote(quantidade: 0.2),
            lote(produto: 2, quantidade: 2),
          ],
        ),
        [lote(produto: 2, quantidade: 0.0001)],
      );
    });
    test('F12 soma leituras fracionadas na mesma escala do F7', () {
      expect(
        SeparacaoCarrinhoValidacao.quantidadeDentroDoPedido(
          separados: [item(quantidade: 0.1), item(quantidade: 0.2)],
          aSeparar: [item(quantidade: 0.3)],
        ),
        isTrue,
      );
    });

    test('aceita quando a quantidade separada não excede o pedido', () {
      final valido = SeparacaoCarrinhoValidacao.quantidadeDentroDoPedido(
        separados: [item(quantidade: 5)],
        aSeparar: [item(quantidade: 8)],
      );

      expect(valido, isTrue);
    });

    test('rejeita quando um carrinho sozinho excede o pedido', () {
      final valido = SeparacaoCarrinhoValidacao.quantidadeDentroDoPedido(
        separados: [item(quantidade: 9)],
        aSeparar: [item(quantidade: 8)],
      );

      expect(valido, isFalse);
    });

    test('soma todos os carrinhos do mesmo produto e unidade', () {
      final valido = SeparacaoCarrinhoValidacao.quantidadeDentroDoPedido(
        separados: [item(quantidade: 5), item(quantidade: 5)],
        aSeparar: [item(quantidade: 8)],
        somenteItensDoCarrinho: [item(quantidade: 5)],
      );

      expect(valido, isFalse);
    });

    test('não mistura unidades diferentes do mesmo produto', () {
      final valido = SeparacaoCarrinhoValidacao.quantidadeDentroDoPedido(
        separados: [item(unidade: 'UN', quantidade: 11)],
        aSeparar: [
          item(unidade: 'UN', quantidade: 10),
          item(unidade: 'CX', quantidade: 2),
        ],
        somenteItensDoCarrinho: [item(unidade: 'UN', quantidade: 11)],
      );

      expect(valido, isFalse);
    });

    test('valida só os produtos do carrinho informado', () {
      final valido = SeparacaoCarrinhoValidacao.quantidadeDentroDoPedido(
        separados: [
          item(produto: 1, quantidade: 10),
          item(produto: 2, quantidade: 1),
        ],
        aSeparar: [
          item(produto: 1, quantidade: 8),
          item(produto: 2, quantidade: 5),
        ],
        somenteItensDoCarrinho: [item(produto: 2, quantidade: 1)],
      );

      expect(valido, isTrue);
    });

    test(
      'Antes de salvar, compara físico e QE em dez milésimos no limite de 14+4',
      () {
        SeparacaoQuantidadeItem exato(int valor) =>
            (codProduto: 1, codUnidadeMedida: 'UN', quantidadeEscala4: valor);
        final pedido = [exato(999999999999999999)];
        final fisico = [exato(999999999999999998)];
        expect(
          SeparacaoCarrinhoValidacao.inconsistenciaFaltaEstoque(
            aSeparar: pedido,
            fisico: fisico,
            faltas: [exato(1)],
          ),
          isNull,
        );
        expect(
          SeparacaoCarrinhoValidacao.inconsistenciaFaltaEstoque(
            aSeparar: pedido,
            fisico: fisico,
            faltas: [exato(2)],
          ),
          isNotNull,
        );
        expect(
          SeparacaoCarrinhoValidacao.quantidadeDentroDoPedido(
            separados: [...fisico, exato(2)],
            aSeparar: pedido,
          ),
          isFalse,
        );
        expect(
          SeparacaoCarrinhoValidacao.quantidadeDentroDoPedido(
            separados: List.filled(20, pedido.single),
            aSeparar: pedido,
          ),
          isFalse,
        );
      },
    );

    test('recusa QE maior que o restante do pedido', () {
      final erro = SeparacaoCarrinhoValidacao.inconsistenciaFaltaEstoque(
        aSeparar: [item(quantidade: 10)],
        fisico: [item(quantidade: 7)],
        faltas: [item(quantidade: 4)],
      );

      expect(erro, isNotNull);
    });

    test('aceita QE que completa o pedido sem ultrapassar', () {
      final erro = SeparacaoCarrinhoValidacao.inconsistenciaFaltaEstoque(
        aSeparar: [item(quantidade: 10)],
        fisico: [item(quantidade: 7)],
        faltas: [item(quantidade: 3)],
      );

      expect(erro, isNull);
    });

    test('remover QE não altera a quantidade física da demanda', () {
      expect(
        SeparacaoCarrinhoValidacao.quantidadeSeparacaoAposRemover(
          quantidadeSeparacao: 12,
          quantidadeItem: 16,
          ehQuebra: true,
        ),
        12,
      );
    });

    test('remover scan físico abate a quantidade da demanda', () {
      expect(
        SeparacaoCarrinhoValidacao.quantidadeSeparacaoAposRemover(
          quantidadeSeparacao: 12,
          quantidadeItem: 4,
          ehQuebra: false,
        ),
        8,
      );
    });

    test('remover scan maior que o total físico limita a zero', () {
      expect(
        SeparacaoCarrinhoValidacao.quantidadeSeparacaoAposRemover(
          quantidadeSeparacao: 2,
          quantidadeItem: 5,
          ehQuebra: false,
        ),
        0,
      );
    });

    test('carrinho vazio é considerado válido', () {
      final valido = SeparacaoCarrinhoValidacao.quantidadeDentroDoPedido(
        separados: [item(quantidade: 10)],
        aSeparar: [item(quantidade: 8)],
        somenteItensDoCarrinho: const [],
      );

      expect(valido, isTrue);
    });
  });

  group('SeparacaoCarrinhoValidacao.podeReabrir', () {
    test('permite reabrir carrinho SEPARADO com separação SEPARANDO', () {
      expect(
        SeparacaoCarrinhoValidacao.podeReabrir(
          situacaoSeparacao: ExpedicaoSituacaoModel.separando,
          situacaoCarrinho: ExpedicaoSituacaoModel.separado,
        ),
        isTrue,
      );
    });

    test('bloqueia quando a separação está SEPARADO PARCIAL', () {
      expect(
        SeparacaoCarrinhoValidacao.podeReabrir(
          situacaoSeparacao: ExpedicaoSituacaoModel.separadoParcial,
          situacaoCarrinho: ExpedicaoSituacaoModel.separado,
        ),
        isFalse,
      );
    });

    test('bloqueia quando a separação já está SEPARADO', () {
      expect(
        SeparacaoCarrinhoValidacao.podeReabrir(
          situacaoSeparacao: ExpedicaoSituacaoModel.separado,
          situacaoCarrinho: ExpedicaoSituacaoModel.separado,
        ),
        isFalse,
      );
    });

    test('bloqueia quando a separação está CANCELADA', () {
      expect(
        SeparacaoCarrinhoValidacao.podeReabrir(
          situacaoSeparacao: ExpedicaoSituacaoModel.cancelada,
          situacaoCarrinho: ExpedicaoSituacaoModel.separado,
        ),
        isFalse,
      );
    });

    test('bloqueia carrinho ainda SEPARANDO', () {
      expect(
        SeparacaoCarrinhoValidacao.podeReabrir(
          situacaoSeparacao: ExpedicaoSituacaoModel.separando,
          situacaoCarrinho: ExpedicaoSituacaoModel.separando,
        ),
        isFalse,
      );
    });

    test('bloqueia carrinho CANCELADA', () {
      expect(
        SeparacaoCarrinhoValidacao.podeReabrir(
          situacaoSeparacao: ExpedicaoSituacaoModel.separando,
          situacaoCarrinho: ExpedicaoSituacaoModel.cancelada,
        ),
        isFalse,
      );
    });
  });

  group('SeparacaoCarrinhoValidacao.podeRecuperarCarrinho', () {
    test('permite AGUARDANDO somente no F11 da tela inicial', () {
      expect(
        SeparacaoCarrinhoValidacao.podeRecuperarCarrinho(
          situacaoSeparacao: ExpedicaoSituacaoModel.aguardando,
        ),
        isTrue,
      );
    });

    test('permite com documento SEPARANDO', () {
      expect(
        SeparacaoCarrinhoValidacao.podeRecuperarCarrinho(
          situacaoSeparacao: ExpedicaoSituacaoModel.separando,
        ),
        isTrue,
      );
    });

    test('bloqueia SEPARADO PARCIAL antes de abrir o modal', () {
      expect(
        SeparacaoCarrinhoValidacao.podeRecuperarCarrinho(
          situacaoSeparacao: ExpedicaoSituacaoModel.separadoParcial,
        ),
        isFalse,
      );
    });

    test('bloqueia PENDENCIA ESTOQUE', () {
      expect(
        SeparacaoCarrinhoValidacao.podeRecuperarCarrinho(
          situacaoSeparacao: ExpedicaoSituacaoModel.pendenciaEstoque,
        ),
        isFalse,
      );
    });

    test('bloqueia SEPARADO', () {
      expect(
        SeparacaoCarrinhoValidacao.podeRecuperarCarrinho(
          situacaoSeparacao: ExpedicaoSituacaoModel.separado,
        ),
        isFalse,
      );
    });

    test('bloqueia CANCELADA', () {
      expect(
        SeparacaoCarrinhoValidacao.podeRecuperarCarrinho(
          situacaoSeparacao: ExpedicaoSituacaoModel.cancelada,
        ),
        isFalse,
      );
    });
  });
}
