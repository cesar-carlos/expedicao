import '../app/app_error.dart';
import '../app/app_helper.dart';
import '../model/expedicao_separacao_item_consulta_model.dart';
import '../model/falta_estoque_quantidade.dart';

typedef _Item = ({int produto, String quantidade, String situacao});

/// O servidor reabre os itens na mesma transação do estágio.
class SeparacaoReabrirItemService {
  final Map<String, _Item> _esperados;

  SeparacaoReabrirItemService(List<ExpedicaSeparacaoItemConsultaModel> itens)
    : _esperados = _indexar(itens, antes: true);

  static Map<String, _Item> _indexar(
    List<ExpedicaSeparacaoItemConsultaModel> itens, {
    required bool antes,
  }) {
    final mapa = <String, _Item>{};
    for (final i in itens) {
      final chave = AppHelper.itemSequenceKey(i.item);
      final qtd = FaltaEstoqueQuantidade.quantidadeItem(
        i.quantidadeOriginal,
        i.quantidade,
      );
      if (mapa.containsKey(chave) ||
          qtd.isEmpty ||
          !RegExp(r'^[0-9]{5}$').hasMatch(chave) ||
          chave == '00000' ||
          i.codProduto <= 0 ||
          (i.situacao != 'QE' && i.situacao != (antes ? 'FN' : 'SP'))) {
        throw AppError(
          '[50092] Item incompatível com a reabertura do carrinho.',
        );
      }
      mapa[chave] = (
        produto: i.codProduto,
        quantidade: qtd,
        situacao: i.situacao == 'QE' ? 'QE' : 'SP',
      );
    }
    return mapa;
  }

  void conferir(List<ExpedicaSeparacaoItemConsultaModel> itens) {
    final atuais = _indexar(itens, antes: false);
    if (atuais.length != _esperados.length ||
        _esperados.entries.any((e) => atuais[e.key] != e.value)) {
      throw AppError(
        '[50092] Os itens ou as faltas mudaram na reabertura. Atualize o carrinho.',
      );
    }
  }
}
