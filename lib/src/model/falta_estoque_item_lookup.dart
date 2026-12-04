import 'package:app_expedicao/src/app/app_helper.dart';
import 'package:app_expedicao/src/model/expedicao_separar_item_consulta_model.dart';

enum FaltaEstoqueItemLookupStatus {
  vazio,
  naoEncontrado,
  foraDoSetor,
  ambiguo,
  ok,
}

class FaltaEstoqueItemLookupResultado {
  const FaltaEstoqueItemLookupResultado._({required this.status, this.linha});

  final FaltaEstoqueItemLookupStatus status;
  final ExpedicaoSepararItemConsultaModel? linha;

  bool get ok => status == FaltaEstoqueItemLookupStatus.ok && linha != null;

  factory FaltaEstoqueItemLookupResultado.vazio() {
    return const FaltaEstoqueItemLookupResultado._(
      status: FaltaEstoqueItemLookupStatus.vazio,
    );
  }

  factory FaltaEstoqueItemLookupResultado.naoEncontrado() {
    return const FaltaEstoqueItemLookupResultado._(
      status: FaltaEstoqueItemLookupStatus.naoEncontrado,
    );
  }

  factory FaltaEstoqueItemLookupResultado.foraDoSetor() {
    return const FaltaEstoqueItemLookupResultado._(
      status: FaltaEstoqueItemLookupStatus.foraDoSetor,
    );
  }

  factory FaltaEstoqueItemLookupResultado.ambiguo() {
    return const FaltaEstoqueItemLookupResultado._(
      status: FaltaEstoqueItemLookupStatus.ambiguo,
    );
  }

  factory FaltaEstoqueItemLookupResultado.encontrado(
    ExpedicaoSepararItemConsultaModel linha,
  ) {
    return FaltaEstoqueItemLookupResultado._(
      status: FaltaEstoqueItemLookupStatus.ok,
      linha: linha,
    );
  }

  String get mensagem {
    switch (status) {
      case FaltaEstoqueItemLookupStatus.vazio:
        return 'Informe o código do item.';
      case FaltaEstoqueItemLookupStatus.naoEncontrado:
        return 'Este item não está na lista de separação.';
      case FaltaEstoqueItemLookupStatus.foraDoSetor:
        return 'Este item não pertence ao setor do processo.';
      case FaltaEstoqueItemLookupStatus.ambiguo:
        return 'Há mais de uma linha deste produto. Informe o item da separação (ex.: 00001).';
      case FaltaEstoqueItemLookupStatus.ok:
        return '';
    }
  }
}

/// Localiza a linha do pedido a partir do código digitado no modal de falta.
/// Aceita item da separação (`00001`), código de produto e código de barras.
///
/// Bind de setor: `CodSetorEstoque` do usuário × `CodSetorEstoque` do
/// produto. Só compara quando **os dois** são `> 0`. `null` ou `0` em
/// qualquer lado libera.
abstract final class FaltaEstoqueItemLookup {
  static FaltaEstoqueItemLookupResultado encontrar({
    required String codigo,
    required List<ExpedicaoSepararItemConsultaModel> itens,
    int? codSetorEstoque,
    ExpedicaoSepararItemConsultaModel? Function(String codigo)? porBarras,
  }) {
    final texto = codigo.trim();
    if (texto.isEmpty) {
      return FaltaEstoqueItemLookupResultado.vazio();
    }

    final porItem = itens
        .where((el) => AppHelper.sameGridItem(el.item, texto))
        .toList();
    if (porItem.isNotEmpty) {
      return _noSetor(porItem, codSetorEstoque);
    }

    final barras = porBarras != null
        ? porBarras(texto)
        : _porCodigoBarras(itens, texto);
    if (barras != null) {
      return _noSetor([barras], codSetorEstoque);
    }

    final codProduto = int.tryParse(texto);
    if (codProduto != null) {
      final porProduto = itens
          .where((el) => el.codProduto == codProduto)
          .toList();
      if (porProduto.isNotEmpty) {
        return _noSetor(porProduto, codSetorEstoque);
      }
    }

    return FaltaEstoqueItemLookupResultado.naoEncontrado();
  }

  static FaltaEstoqueItemLookupResultado _noSetor(
    List<ExpedicaoSepararItemConsultaModel> candidatos,
    int? codSetorEstoque,
  ) {
    final permitidos = candidatos
        .where(
          (el) => AppHelper.setorPermitido(codSetorEstoque, el.codSetorEstoque),
        )
        .toList();
    if (permitidos.isEmpty) {
      return FaltaEstoqueItemLookupResultado.foraDoSetor();
    }
    if (permitidos.length == 1) {
      return FaltaEstoqueItemLookupResultado.encontrado(permitidos.first);
    }

    final pendentes = permitidos
        .where((el) => el.quantidade > el.quantidadeSeparacao)
        .toList();
    if (pendentes.length == 1) {
      return FaltaEstoqueItemLookupResultado.encontrado(pendentes.first);
    }
    if (pendentes.length > 1 || permitidos.length > 1) {
      return FaltaEstoqueItemLookupResultado.ambiguo();
    }

    return FaltaEstoqueItemLookupResultado.encontrado(permitidos.first);
  }

  static ExpedicaoSepararItemConsultaModel? _porCodigoBarras(
    List<ExpedicaoSepararItemConsultaModel> itens,
    String codigo,
  ) {
    final match = itens.where(
      (el) =>
          AppHelper.sameBarCode(el.codigoBarras, codigo) ||
          AppHelper.sameBarCode(el.codigoBarras2, codigo),
    );
    if (match.isEmpty) return null;
    return match.first;
  }
}
