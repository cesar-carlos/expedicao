import 'package:app_expedicao/src/model/expedicao_situacao_model.dart';
import 'package:app_expedicao/src/model/falta_estoque_quantidade.dart';

typedef SeparacaoQuantidadeItem = ({
  int codProduto,
  String codUnidadeMedida,
  double quantidade,
});

/// Valores do Socket em decimal(18,4), inclusive acima da precisão de double.
typedef SeparacaoQuantidadeLote = ({
  int codProduto,
  String codUnidadeMedida,
  String quantidade,
});

abstract class SeparacaoCarrinhoValidacao {
  /// O SP não identifica a linha pedida. Abate cada scan e QE uma vez
  /// no grupo correspondente, mesmo com várias linhas do mesmo produto.
  static List<SeparacaoQuantidadeLote> pendentesParaSepararTudo({
    required Iterable<SeparacaoQuantidadeLote> pedido,
    required Iterable<SeparacaoQuantidadeLote> ativos,
  }) {
    final saldo = <(int, String), int>{};
    void somar(SeparacaoQuantidadeLote item, int sinal) {
      final chave = (item.codProduto, item.codUnidadeMedida);
      final valor = FaltaEstoqueQuantidade.paraEscala4Int(item.quantidade);
      if (valor == null) {
        throw const FormatException('Quantidade inválida no lote.');
      }
      saldo[chave] = (saldo[chave] ?? 0) + sinal * valor;
    }

    for (final item in pedido) {
      somar(item, 1);
    }
    for (final item in ativos) {
      somar(item, -1);
    }
    return [
      for (final entry in saldo.entries)
        if (entry.value > 0)
          (
            codProduto: entry.key.$1,
            codUnidadeMedida: entry.key.$2,
            quantidade: FaltaEstoqueQuantidade.deEscala4Int(entry.value),
          ),
    ];
  }

  static bool quantidadeDentroDoPedido({
    required Iterable<SeparacaoQuantidadeItem> separados,
    required Iterable<SeparacaoQuantidadeItem> aSeparar,
    Iterable<SeparacaoQuantidadeItem>? somenteItensDoCarrinho,
  }) {
    final totaisSeparados = _somarPorProdutoUnidade(separados);
    final totaisASeparar = _somarPorProdutoUnidade(aSeparar);

    final chaves = somenteItensDoCarrinho != null
        ? _somarPorProdutoUnidade(somenteItensDoCarrinho).keys
        : totaisSeparados.keys;

    for (final chave in chaves) {
      final separado = totaisSeparados[chave] ?? 0.00;
      final previsto = totaisASeparar[chave] ?? 0.00;
      if (separado > previsto) {
        return false;
      }
    }

    return true;
  }

  /// Falta (`QE`) nunca pode passar da quantidade do item, somando o físico.
  static String? inconsistenciaFaltaEstoque({
    required Iterable<SeparacaoQuantidadeItem> aSeparar,
    required Iterable<SeparacaoQuantidadeItem> fisico,
    required Iterable<SeparacaoQuantidadeItem> faltas,
  }) {
    final totaisFalta = _somarPorProdutoUnidade(faltas);
    if (totaisFalta.isEmpty) return null;

    final totaisPedido = _somarPorProdutoUnidade(aSeparar);
    final totaisFisico = _somarPorProdutoUnidade(fisico);

    for (final chave in totaisFalta.keys) {
      final demanda = totaisPedido[chave] ?? 0.00;
      final separado = totaisFisico[chave] ?? 0.00;
      final falta = totaisFalta[chave] ?? 0.00;
      if (FaltaEstoqueQuantidade.cabeNaLinhaNumeros(
        demanda: demanda,
        fisico: separado,
        falta: falta,
      )) {
        continue;
      }
      return FaltaEstoqueQuantidade.motivoExcesso(
        demanda: FaltaEstoqueQuantidade.paraContrato(
          demanda.toStringAsFixed(4),
        ),
        fisico: FaltaEstoqueQuantidade.paraContrato(
          separado.toStringAsFixed(4),
        ),
      );
    }

    return null;
  }

  static Map<(int, String), double> _somarPorProdutoUnidade(
    Iterable<SeparacaoQuantidadeItem> itens,
  ) {
    final totais = <(int, String), int>{};
    for (final item in itens) {
      final chave = (item.codProduto, item.codUnidadeMedida);
      totais[chave] = (totais[chave] ?? 0) + (item.quantidade * 10000).round();
    }
    return totais.map((chave, valor) => MapEntry(chave, valor / 10000));
  }

  static bool podeReabrir({
    required String situacaoSeparacao,
    required String situacaoCarrinho,
  }) {
    return situacaoSeparacao == ExpedicaoSituacaoModel.separando &&
        situacaoCarrinho == ExpedicaoSituacaoModel.separado;
  }

  /// F11 da tela inicial. Documento encerrado (`SEPARADO`,
  /// `SEPARADO PARCIAL`, `PENDENCIA ESTOQUE`, `CANCELADA`) não reabre estágio.
  static bool podeRecuperarCarrinho({required String situacaoSeparacao}) {
    return situacaoSeparacao == ExpedicaoSituacaoModel.separando;
  }

  /// `QE` nunca entra em `QuantidadeSeparacao`. Remover a marca não altera o físico.
  static double quantidadeSeparacaoAposRemover({
    required double quantidadeSeparacao,
    required double quantidadeItem,
    required bool ehQuebra,
  }) {
    if (ehQuebra) return quantidadeSeparacao;
    final restante = quantidadeSeparacao - quantidadeItem;
    return restante < 0 ? 0.00 : restante;
  }
}
