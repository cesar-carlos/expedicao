import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:syncfusion_flutter_datagrid/datagrid.dart';

import 'package:app_expedicao/src/model/expedicao_situacao_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_consulta_model.dart';
import 'package:app_expedicao/src/service/separacao_carrinho_validacao.dart';
import 'package:app_expedicao/src/pages/separarado_carrinhos/grid/separarado_carrinho_grid_source.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/app/app_color.dart';
import 'package:app_expedicao/src/app/app_data_grid.dart';

class SeparadoCarrinhoGridController extends GetxController {
  static const gridName = 'separadoCarrinhoGrid';

  final iconSize = 19.0;
  final DataGridController dataGridController = DataGridController();
  final gridFocusNode = FocusNode();
  late final List<ExpedicaoCarrinhoPercursoEstagioConsultaModel> _itens = [];

  List<ExpedicaoCarrinhoPercursoEstagioConsultaModel> get itens => _itens;
  List<ExpedicaoCarrinhoPercursoEstagioConsultaModel> get itensSort =>
      _itens.toList()..sort((a, b) => b.item.compareTo(a.item));

  (int, int, String, int, int)? _selecionado;

  static (int, int, String, int, int) chave(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel i,
  ) =>
      (i.codEmpresa, i.codOrigem, i.item, i.codCarrinhoPercurso, i.codCarrinho);

  ExpedicaoCarrinhoPercursoEstagioConsultaModel? linha(DataGridRow row) {
    final valores = {
      for (final cell in row.getCells()) cell.columnName: cell.value,
    };
    return _itens
        .where(
          (i) =>
              chave(i) ==
              (
                valores['codEmpresa'],
                valores['codOrigem'],
                valores['item'],
                valores['codCarrinhoPercurso'],
                valores['codCarrinho'],
              ),
        )
        .firstOrNull;
  }

  bool _applyingSelection = false;
  bool get applyingSelection => _applyingSelection;

  void Function(ExpedicaoCarrinhoPercursoEstagioConsultaModel item)?
  onPressedRemove;

  void Function(ExpedicaoCarrinhoPercursoEstagioConsultaModel item)?
  onPressedEdit;

  void Function(ExpedicaoCarrinhoPercursoEstagioConsultaModel item)?
  onPressedSave;

  void Function(ExpedicaoCarrinhoPercursoEstagioConsultaModel item)?
  onPressedReopen;

  @override
  void onClose() {
    gridFocusNode.dispose();
    super.onClose();
  }

  void addGrid(ExpedicaoCarrinhoPercursoEstagioConsultaModel item) {
    final alreadyInGrid = _itens.any(
      (el) =>
          el.codCarrinhoPercurso == item.codCarrinhoPercurso &&
          el.item == item.item,
    );
    if (alreadyInGrid) {
      updateGrid(item);
      return;
    }
    _itens.add(item);
  }

  void addAllGrid(List<ExpedicaoCarrinhoPercursoEstagioConsultaModel> itens) {
    _itens.addAll(itens);
  }

  void updateGrid(ExpedicaoCarrinhoPercursoEstagioConsultaModel item) {
    final index = _itens.indexWhere((el) => chave(el) == chave(item));
    if (index < 0) {
      return;
    }
    _itens[index] = item;
  }

  void updateAllGrid(
    List<ExpedicaoCarrinhoPercursoEstagioConsultaModel> itens,
  ) {
    for (var el in itens) {
      updateGrid(el);
    }
  }

  void removeGrid(ExpedicaoCarrinhoPercursoEstagioConsultaModel item) {
    _itens.removeWhere((el) => chave(el) == chave(item));
  }

  void removeAllGrid() {
    _itens.clear();
  }

  Future<void> onRemoveItem(
    SeparadoCarrinhoGridSource grid,
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item,
  ) async {
    onPressedRemove?.call(item);
  }

  void onEditItem(
    SeparadoCarrinhoGridSource grid,
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item,
  ) {
    onPressedEdit?.call(item);
  }

  Future<void> onSavetem(
    SeparadoCarrinhoGridSource grid,
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item,
  ) async {
    onPressedSave?.call(item);
  }

  Future<void> onReopenItem(
    SeparadoCarrinhoGridSource grid,
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item,
  ) async {
    onPressedReopen?.call(item);
  }

  Icon iconIndicator(ExpedicaoCarrinhoPercursoEstagioConsultaModel item) {
    return Icon(
      BootstrapIcons.file_earmark_arrow_down_fill,
      color: Theme.of(Get.context!).primaryColor,
      size: iconSize,
    );
  }

  bool bloqueioERP = false;
  bool get _somenteConsulta =>
      Get.isRegistered<ExpedicaoSepararConsultaModel>() &&
      Get.find<ExpedicaoSepararConsultaModel>().situacao !=
          ExpedicaoSituacaoModel.separando;

  bool canRemove(ExpedicaoCarrinhoPercursoEstagioConsultaModel item) {
    return !bloqueioERP &&
        !_somenteConsulta &&
        item.situacao != ExpedicaoSituacaoModel.cancelada &&
        item.situacao != ExpedicaoSituacaoModel.separado;
  }

  bool canSave(ExpedicaoCarrinhoPercursoEstagioConsultaModel item) {
    return !bloqueioERP &&
        !_somenteConsulta &&
        item.situacao != ExpedicaoSituacaoModel.cancelada &&
        item.situacao != ExpedicaoSituacaoModel.separado;
  }

  bool canReopen(ExpedicaoCarrinhoPercursoEstagioConsultaModel item) {
    if (!Get.isRegistered<ExpedicaoSepararConsultaModel>()) {
      return false;
    }

    return !bloqueioERP &&
        SeparacaoCarrinhoValidacao.podeReabrir(
          situacaoSeparacao: Get.find<ExpedicaoSepararConsultaModel>().situacao,
          situacaoCarrinho: item.situacao,
        );
  }

  Icon iconRemove(ExpedicaoCarrinhoPercursoEstagioConsultaModel item) {
    return Icon(
      size: iconSize,
      Icons.delete,
      color: canRemove(item) ? Colors.red : Colors.grey,
    );
  }

  Icon iconEdit(ExpedicaoCarrinhoPercursoEstagioConsultaModel item) {
    Color color = Colors.blue;

    switch (item.situacao) {
      case ExpedicaoSituacaoModel.cancelada:
        color = Colors.red;
      case ExpedicaoSituacaoModel.separando:
        color = Colors.lightBlue;
      case ExpedicaoSituacaoModel.separado:
        color = Colors.green;
    }

    return Icon(
      size: iconSize,
      item.situacao != ExpedicaoSituacaoModel.cancelada &&
              item.situacao != ExpedicaoSituacaoModel.separado
          ? Icons.edit
          : Icons.visibility,
      color: color,
    );
  }

  Icon iconSave(ExpedicaoCarrinhoPercursoEstagioConsultaModel item) {
    if (canReopen(item)) {
      return Icon(size: iconSize, Icons.lock_open, color: Colors.orange);
    }

    return Icon(
      size: iconSize,
      Icons.save,
      color: canSave(item) ? Colors.green : Colors.grey,
    );
  }

  ExpedicaoCarrinhoPercursoEstagioConsultaModel? get selectedItem =>
      _itens.where((i) => chave(i) == _selecionado).firstOrNull;

  void setSelectedRow(int index, {bool scroll = true}) {
    dataGridController.selectAndScrollToRow(
      index,
      scroll: scroll,
      rowCount: itensSort.length,
    );
  }

  void highlightFirstRow() {
    if (itensSort.isEmpty) {
      return;
    }

    highlightItem(itensSort.first);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (gridFocusNode.canRequestFocus) {
        gridFocusNode.requestFocus();
      }
    });
  }

  void highlightAdjacentRow(int delta) {
    final itens = itensSort;
    if (itens.isEmpty) {
      return;
    }

    var current = itens.indexWhere((i) => chave(i) == _selecionado);
    if (current < 0) {
      current = delta > 0 ? -1 : 0;
    }

    final next = (current + delta).clamp(0, itens.length - 1);
    highlightItem(itens[next]);
  }

  KeyEventResult handleGridKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      highlightAdjacentRow(1);
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      highlightAdjacentRow(-1);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void highlightItem(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item, {
    bool scroll = true,
  }) {
    if (_selecionado == chave(item) && !scroll) {
      return;
    }

    _applyingSelection = true;
    _selecionado = chave(item);
    update();
    setSelectedRow(
      itensSort.indexWhere((i) => chave(i) == _selecionado),
      scroll: scroll,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _applyingSelection = false;
    });
  }

  Color rowColor(ExpedicaoCarrinhoPercursoEstagioConsultaModel item) {
    if (_selecionado == chave(item)) {
      return AppColor.gridRowSelectedRowColor;
    }

    return Colors.white;
  }
}
