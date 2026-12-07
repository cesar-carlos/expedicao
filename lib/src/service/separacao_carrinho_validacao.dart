import 'package:app_expedicao/src/model/expedicao_situacao_model.dart';
import 'package:app_expedicao/src/model/falta_estoque_quantidade.dart';

typedef SeparacaoQuantidadeItem = ({
  int codProduto,
  String codUnidadeMedida,
  double quantidade,
});

abstract class SeparacaoCarrinhoValidacao {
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
    final totais = <(int, String), double>{};
    for (final item in itens) {
      final chave = (item.codProduto, item.codUnidadeMedida);
      totais[chave] = (totais[chave] ?? 0.00) + item.quantidade;
    }
    return totais;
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
    return !ExpedicaoSituacaoModel.encerrada(situacaoSeparacao);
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
