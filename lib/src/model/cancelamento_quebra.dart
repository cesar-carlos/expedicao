import '../app/app_error.dart';
import '../app/app_helper.dart';
import 'expedicao_item_situacao_model.dart';
import 'expedicao_separacao_falta_correcao_contexto_model.dart';
import 'expedicao_separacao_item_model.dart';
import 'falta_estoque_quantidade.dart';

/// O contexto e a versão confirmados pelo operador não mudam durante a exclusão.
class CancelamentoQuebra {
  final ExpedicaoSeparacaoItemModel marca;
  final ExpedicaoSeparacaoFaltaCorrecaoContextoModel contexto;

  CancelamentoQuebra({
    required this.marca,
    required this.contexto,
    required int carrinho,
    required int usuario,
  }) {
    if (!RegExp(r'^0x[0-9a-fA-F]{16}$').hasMatch(contexto.versaoQuebra ?? '')) {
      throw AppError(
        'A API não informou uma versão válida da falta. Atualize o servidor antes de cancelar.',
      );
    }
    if (usuario <= 0 || usuario != marca.codSeparador) {
      throw AppError('Somente o autor pode cancelar a falta.');
    }
    if (!contexto.pronta ||
        contexto.codCarrinho != carrinho ||
        !corresponde(marca)) {
      throw AppError(
        '[50092] A falta mudou. Confira o carrinho e confirme novamente.',
      );
    }
  }

  bool corresponde(ExpedicaoSeparacaoItemModel m) =>
      ExpedicaoItemSituacaoModel.isQuebra(m.situacao) &&
      m.codEmpresa == contexto.codEmpresa &&
      m.codSepararEstoque == contexto.codSepararEstoque &&
      m.codProduto == contexto.codProduto &&
      m.codUnidadeMedida.trim() == contexto.codUnidadeMedida.trim() &&
      m.codSeparador == marca.codSeparador &&
      m.codCarrinhoPercurso == contexto.codCarrinhoPercurso &&
      AppHelper.sameGridItem(
        m.itemCarrinhoPercurso,
        contexto.itemCarrinhoPercurso,
      ) &&
      AppHelper.sameGridItem(m.item, contexto.itemMarca) &&
      m.quantidadeExata.isNotEmpty &&
      m.quantidadeExata ==
          FaltaEstoqueQuantidade.paraContrato(contexto.falta);

  String get resumo =>
      'Item ${contexto.item} · Produto ${marca.codProduto} · '
      '${FaltaEstoqueQuantidade.paraExibicao(contexto.falta)} ${marca.codUnidadeMedida}';

  Map<String, dynamic> toJson() => {
    ...marca.toJson(),
    'VersaoQuebra': contexto.versaoQuebra,
  };
}
