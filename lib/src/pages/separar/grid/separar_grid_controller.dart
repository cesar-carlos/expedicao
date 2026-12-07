import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:syncfusion_flutter_datagrid/datagrid.dart';

import 'package:app_expedicao/src/app/app_color.dart';
import 'package:app_expedicao/src/app/app_data_grid.dart';
import 'package:app_expedicao/src/app/app_helper.dart';
import 'package:app_expedicao/src/model/expedicao_situacao_model.dart';
import 'package:app_expedicao/src/model/expedicao_item_situacao_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_item_consulta_model.dart';
import 'package:app_expedicao/src/pages/separar/grid/separar_grid_source.dart';
import 'package:app_expedicao/src/model/expedicao_separar_item_unidade_medida_consulta_model.dart';
import 'package:app_expedicao/src/repository/expedicao_separacao_item/separacao_item_repository.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';

class SepararGridController extends GetxController {
  static const gridName = 'separarGrid';
  static const footerId = 'separarGridFooter';

  final iconSize = 19.0;

  final isComplitListiner = false.obs;
  Color selectedRowColor = AppColor.gridRowSelectedRowColor;

  final List<ExpedicaoSepararItemConsultaModel> _itens = [];
  final List<ExpedicaoSepararItemConsultaModel> _itensSort = [];
  final List<SepararSource> _sources = [];
  final List<ExpedicaoSepararItemUnidadeMedidaConsultaModel> _itemUnids = [];

  final _processoExecutavel = Get.find<ProcessoExecutavelModel>();
  final dataGridController = DataGridController();
  final dataGridControllerSeparacao = DataGridController();

  String? highlightedItem;

  List<DataGridRow> get selectedoRows => dataGridController.selectedRows;
  int get selectedIndex => dataGridController.selectedIndex;

  ExpedicaoSepararItemConsultaModel? get selectedItem {
    if (highlightedItem != null) {
      final match = _itensSort.where((el) => el.item == highlightedItem);
      if (match.isNotEmpty) return match.first;
    }

    final indexSeparacao = dataGridControllerSeparacao.selectedIndex;
    if (indexSeparacao >= 0 && indexSeparacao < _itensSort.length) {
      return _itensSort[indexSeparacao];
    }

    final index = dataGridController.selectedIndex;
    if (index < 0 || index >= _itensSort.length) return null;
    return _itensSort[index];
  }

  List<ExpedicaoSepararItemConsultaModel> get itens => _itens;
  List<ExpedicaoSepararItemConsultaModel> get itensSort => _itensSort;

  void attachSource(SepararSource source) {
    if (_sources.contains(source)) {
      return;
    }
    _sources.add(source);
    source.setRows(_itensSort);
  }

  void detachSource(SepararSource source) {
    _sources.remove(source);
  }

  @override
  void onClose() {
    isComplitListiner.close();
    super.onClose();
  }

  List<ExpedicaoSepararItemConsultaModel> getItensSort(int? codSetorEstoque) {
    if (!AppHelper.setorDefinido(codSetorEstoque)) return itensSort;

    return itensSort.where((el) {
      return AppHelper.setorPermitido(codSetorEstoque, el.codSetorEstoque);
    }).toList();
  }

  dynamic get itensSortSetor {
    return getItensSort(_processoExecutavel.codSetorEstoque);
  }

  void addGrid(ExpedicaoSepararItemConsultaModel item) {
    _itens.add(item);
    final index = _sortedInsertIndex(item.item);
    _itensSort.insert(index, item);
    for (final source in _sources) {
      source.insertRow(index, item);
    }
    isComplitListiner.value = isComplit();
    update([footerId]);
  }

  void addAllGrid(List<ExpedicaoSepararItemConsultaModel> itens) {
    _itens.addAll(itens);
    _rebuildSort();
    _syncAll();
    isComplitListiner.value = isComplit();
    update([footerId]);
  }

  void updateGrid(ExpedicaoSepararItemConsultaModel item) {
    final index = _itens.indexWhere((el) => el.item == item.item);
    if (index < 0) {
      return;
    }

    final previous = _itens[index];
    _itens[index] = item;
    final sortIndex = _itensSort.indexWhere((el) => el.item == item.item);
    if (sortIndex < 0) {
      return;
    }
    _itensSort[sortIndex] = item;
    _syncRow(sortIndex);

    final wasComplete = previous.isCompleto;
    final nowComplete = item.isCompleto;
    if (wasComplete != nowComplete) {
      isComplitListiner.value = isComplit();
    }
  }

  void updateAllGrid(List<ExpedicaoSepararItemConsultaModel> itens) {
    for (var el in itens) {
      final index = _itens.indexWhere((i) => i.item == el.item);
      if (index < 0) {
        continue;
      }
      _itens[index] = el;
      final sortIndex = _itensSort.indexWhere((i) => i.item == el.item);
      if (sortIndex >= 0) {
        _itensSort[sortIndex] = el;
      }
    }

    _syncAll();
    isComplitListiner.value = isComplit();
  }

  void removeGrid(ExpedicaoSepararItemConsultaModel item) {
    final sortIndex = _itensSort.indexWhere((el) => el.item == item.item);
    _itens.removeWhere(
      (el) =>
          el.codEmpresa == item.codEmpresa &&
          el.codSepararEstoque == item.codSepararEstoque &&
          el.item == item.item,
    );
    if (sortIndex >= 0) {
      _itensSort.removeAt(sortIndex);
      for (final source in _sources) {
        source.removeRowAt(sortIndex);
      }
    }
    if (highlightedItem == item.item) {
      highlightedItem = null;
    }

    isComplitListiner.value = isComplit();
    update([footerId]);
  }

  void removeAllGrid() {
    _itens.clear();
    _itensSort.clear();
    highlightedItem = null;
    _syncAll();
    isComplitListiner.value = false;
    update([footerId]);
  }

  void addUnidade(ExpedicaoSepararItemUnidadeMedidaConsultaModel item) {
    _itemUnids.add(item);
  }

  void addAllUnidade(
    List<ExpedicaoSepararItemUnidadeMedidaConsultaModel> itens,
  ) {
    _itemUnids
      ..clear()
      ..addAll(itens);
  }

  void updateUnidade(ExpedicaoSepararItemUnidadeMedidaConsultaModel item) {
    final index = _itemUnids.indexWhere((el) => el.item == item.item);
    if (index < 0) {
      return;
    }
    _itemUnids[index] = item;
  }

  void updateAllUnidade(
    List<ExpedicaoSepararItemUnidadeMedidaConsultaModel> itens,
  ) {
    for (var el in itens) {
      final index = _itemUnids.indexWhere((i) => i.item == el.item);
      if (index < 0) {
        continue;
      }
      _itemUnids[index] = el;
    }
  }

  void removeUnidade(ExpedicaoSepararItemUnidadeMedidaConsultaModel item) {
    _itemUnids.removeWhere(
      (el) =>
          el.codEmpresa == item.codEmpresa &&
          el.codSepararEstoque == item.codSepararEstoque &&
          el.item == item.item,
    );
  }

  bool _applyingSelection = false;
  bool get applyingSelection => _applyingSelection;

  void setSelectedRow(
    int index, {
    bool scroll = true,
    bool scrollMain = true,
    bool scrollSeparacao = true,
  }) {
    _applySelectedRow(dataGridController, index, scroll: scroll && scrollMain);
    _applySelectedRow(
      dataGridControllerSeparacao,
      index,
      scroll: scroll && scrollSeparacao,
    );
  }

  /// Um único foco de row: scan posiciona e rola; clique do usuário só troca a row.
  /// [scrollMain] rola a grid da tela Separar (atrás do modal).
  /// [scrollSeparacao] rola a grid visível dentro do modal de separação.
  void highlightItem(
    String item, {
    bool scroll = true,
    bool scrollMain = true,
    bool scrollSeparacao = true,
  }) {
    if (highlightedItem == item && !scroll) {
      return;
    }

    _applyingSelection = true;
    highlightedItem = item;
    _refreshVisible();
    setSelectedRow(
      findIndexItem(item),
      scroll: scroll,
      scrollMain: scrollMain,
      scrollSeparacao: scrollSeparacao,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _applyingSelection = false;
    });
  }

  void _applySelectedRow(
    DataGridController target,
    int index, {
    bool scroll = true,
  }) {
    final rowCount = itensSort.length;
    if (index < 0 || index >= rowCount) {
      return;
    }

    target.selectAndScrollToRow(index, scroll: scroll, rowCount: rowCount);
  }

  int _sortedInsertIndex(String item) {
    var index = 0;
    while (index < _itensSort.length &&
        _itensSort[index].item.compareTo(item) < 0) {
      index++;
    }
    return index;
  }

  void _rebuildSort() {
    _itensSort
      ..clear()
      ..addAll(_itens)
      ..sort((a, b) => a.item.compareTo(b.item));
  }

  void _syncAll() {
    for (final source in _sources) {
      source.setRows(_itensSort);
    }
  }

  void _syncRow(int index) {
    if (index < 0 || index >= _itensSort.length) {
      _syncAll();
      return;
    }

    final item = _itensSort[index];
    for (final source in _sources) {
      if (source.rows.length == _itensSort.length) {
        source.replaceRow(index, item);
      } else {
        source.setRows(_itensSort);
      }
    }
  }

  void _refreshVisible() {
    for (final source in _sources) {
      source.refresh();
    }
  }

  double totalQuantity() {
    return _itens.fold<double>(0.00, (acm, el) => acm + el.quantidade);
  }

  double totalQuantitySeparetion() {
    return _itens.fold<double>(0.00, (acm, el) => acm + el.quantidadeSeparacao);
  }

  double totalQtdProduct(int codProduto) {
    return _itens
        .where((el) => el.codProduto == codProduto)
        .fold<double>(0.00, (acm, el) => acm + el.quantidade);
  }

  double totalQtdProductInternal(int codProduto) {
    return _itens
        .where((el) => el.codProduto == codProduto)
        .fold<double>(0.00, (acm, el) => acm + el.quantidadeInterna);
  }

  double totalQtdProductExternal(int codProduto) {
    return _itens
        .where((el) => el.codProduto == codProduto)
        .fold<double>(0.00, (acm, el) => acm + el.quantidadeExterna);
  }

  double totalQtdProductSeparation(int codProduto) {
    return _itens
        .where((el) => el.codProduto == codProduto)
        .fold<double>(0.00, (acm, el) => acm + el.quantidadeSeparacao);
  }

  ExpedicaoSepararItemConsultaModel? findItem(String item) {
    final el = _itens.where((el) => el.item == item);
    if (el.isEmpty) {
      return null;
    }
    return el.first;
  }

  bool existsBarCode(String barCode) {
    return _itemUnids.any(
      (el) => AppHelper.sameBarCode(el.codigoBarras, barCode),
    );
  }

  bool existsCodProduto(int codProduto) {
    final el = _itens.where((el) => el.codProduto == codProduto).toList();
    if (el.isEmpty) return false;
    return true;
  }

  int? findCodProdutoFromBarCode(String barCode) {
    return findUnidadeByCodigo(barCode)?.codProduto;
  }

  ExpedicaoSepararItemUnidadeMedidaConsultaModel? findUnidadeByCodigo(
    String codigo,
  ) {
    ExpedicaoSepararItemUnidadeMedidaConsultaModel? padrao;
    for (final el in _itemUnids) {
      if (!AppHelper.sameBarCode(el.codigoBarras, codigo)) continue;
      if (el.unidadeMedidaPadrao != 'S') return el;
      padrao ??= el;
    }
    return padrao;
  }

  int findIndexCodProduto(int codProduto) {
    return itensSort.indexWhere((el) => el.codProduto == codProduto);
  }

  int findIndexItem(String item) {
    return itensSort.indexWhere((el) => el.item == item);
  }

  ExpedicaoSepararItemConsultaModel? linhaParaScan(String codigo, double quantidade) {
    final unidade = findUnidadeByCodigo(codigo);
    final porBarras = _itens.where((linha) =>
        AppHelper.sameBarCode(linha.codigoBarras, codigo) ||
        AppHelper.sameBarCode(linha.codigoBarras2, codigo));
    final candidatas = unidade != null
        ? _itens.where((linha) => linha.codProduto == unidade.codProduto)
        : porBarras.isNotEmpty
            ? porBarras
            : _itens.where((linha) => linha.codProduto == int.tryParse(codigo));
    final permitidas = candidatas.where((linha) => AppHelper.setorPermitido(
        _processoExecutavel.codSetorEstoque, linha.codSetorEstoque));
    final comSaldo = permitidas.where((linha) => linha.comportaScan(quantidade));
    final selecionada = selectedItem;
    if (selecionada != null && comSaldo.contains(selecionada)) return selecionada;
    return comSaldo.firstOrNull ?? permitidas.firstOrNull ?? candidatas.firstOrNull;
  }

  ExpedicaoSepararItemConsultaModel? findBarCode(String barCode) {
    final unidade = findUnidadeByCodigo(barCode);
    if (unidade != null) {
      final el = _itens.where((el) => el.codProduto == unidade.codProduto);
      if (el.isNotEmpty) return el.first;
    }

    final el = _itens.where(
      (el) =>
          AppHelper.sameBarCode(el.codigoBarras, barCode) ||
          AppHelper.sameBarCode(el.codigoBarras2, barCode),
    );
    if (el.isEmpty) {
      return null;
    }
    return el.first;
  }

  ExpedicaoSepararItemConsultaModel? findCodProduto(int codProduto) {
    final el = _itens.where((el) => el.codProduto == codProduto);
    if (el.isEmpty) {
      return null;
    }
    return el.first;
  }

  List<ExpedicaoSepararItemUnidadeMedidaConsultaModel>? findUnidadesProduto(
    int codProduto,
  ) {
    final el = _itemUnids.where((el) => el.codProduto == codProduto).toList();
    return el;
  }

  //
  Future<void> recalc() async {
    final repository = SeparacaoItemRepository();
    List<ExpedicaoSepararItemConsultaModel> separarItem = [];

    for (var el in _itens) {
      final queryBuilder = QueryBuilder()
          .equals('CodEmpresa', el.codEmpresa)
          .equals('CodSepararEstoque', el.codSepararEstoque)
          .equals('CodProduto', el.codProduto)
          .notEquals('Situacao', ExpedicaoSituacaoModel.cancelada)
          .allRows();

      final separacaoItens = await repository.select(queryBuilder);

      if (separacaoItens.isEmpty) {
        separarItem.add(el.copyWith(quantidadeSeparacao: 0.00));
        continue;
      }

      double totalSeparado = separacaoItens
          .where((element) =>
              ExpedicaoItemSituacaoModel.isFisicoAtivo(element.situacao))
          .fold<double>(
            0.00,
            (previousValue, element) => previousValue + element.quantidade,
          );

      separarItem.add(el.copyWith(quantidadeSeparacao: totalSeparado));
    }

    for (var el in separarItem) {
      updateGrid(el);
    }
  }

  bool isComplit() {
    for (var el in _itens) {
      if (!el.isCompleto) return false;
    }

    return true;
  }

  Color rowColor(
    DataGridRow dataGridRow,
    ExpedicaoSepararItemConsultaModel el,
  ) {
    if (highlightedItem != null && el.item == highlightedItem) {
      return AppColor.gridRowSelectedRowColor;
    }

    if (el.isCompleto) {
      return AppColor.gridRowSelectedComplit;
    }

    return Colors.white;
  }

  Icon iconIndicator(ExpedicaoSepararItemConsultaModel item) {
    if (item.isCompleto) {
      return Icon(
        BootstrapIcons.check_circle_fill,
        color: Colors.green,
        size: iconSize,
      );
    }

    if (item.excedido) {
      return Icon(
        BootstrapIcons.exclamation_circle_fill,
        color: Colors.red,
        size: iconSize,
      );
    }

    if (!AppHelper.setorPermitido(
      _processoExecutavel.codSetorEstoque,
      item.codSetorEstoque,
    )) {
      return Icon(BootstrapIcons.ban, color: Colors.red, size: iconSize);
    }

    return Icon(
      BootstrapIcons.box,
      color: Theme.of(Get.context!).primaryColor,
      size: iconSize,
    );
  }
}
