import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:syncfusion_flutter_datagrid/datagrid.dart';

import 'package:app_expedicao/src/app/app_helper.dart';
import 'package:app_expedicao/src/model/expedicao_item_situacao_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_consulta_model.dart';
import 'package:app_expedicao/src/pages/separacao/grid_separacao/separacao_carrinho_grid_cells.dart';
import 'package:app_expedicao/src/pages/separacao/grid_separacao/separacao_carrinho_grid_controller.dart';

class SeparacaoCarrinhoGridSource extends DataGridSource {
  var controller = Get.find<SeparacaoCarrinhoGridController>();
  List<DataGridRow> _itens = [];

  void setRows(List<ExpedicaSeparacaoItemConsultaModel> itens) {
    _itens = itens.map(_row).toList();
    notifyListeners();
  }

  void insertRow(int index, ExpedicaSeparacaoItemConsultaModel item) {
    final row = _row(item);
    if (index < 0 || index > _itens.length) {
      _itens.add(row);
    } else {
      _itens.insert(index, row);
    }
    notifyListeners();
  }

  void replaceRow(int index, ExpedicaSeparacaoItemConsultaModel item) {
    if (index < 0 || index >= _itens.length) {
      return;
    }
    _itens[index] = _row(item);
    notifyListeners();
  }

  void removeRowAt(int index) {
    if (index < 0 || index >= _itens.length) {
      return;
    }
    _itens.removeAt(index);
    notifyListeners();
  }

  void refresh() {
    notifyListeners();
  }

  DataGridRow _row(ExpedicaSeparacaoItemConsultaModel i) {
    return DataGridRow(cells: [
              DataGridCell<int>(
                columnName: 'codEmpresa',
                value: i.codEmpresa,
              ),
              DataGridCell<int>(
                columnName: 'codSepararEstoque',
                value: i.codSepararEstoque,
              ),
              DataGridCell<String>(
                columnName: 'item',
                value: i.item,
              ),
              DataGridCell<String>(
                columnName: 'sessionId',
                value: i.sessionId,
              ),
              DataGridCell<String>(
                columnName: 'situacao',
                value: ExpedicaoItemSituacaoModel.getDescricao(i.situacao),
              ),
              DataGridCell<int>(
                columnName: 'codCarrinho',
                value: i.codCarrinho,
              ),
              DataGridCell<String>(
                columnName: 'nomeCarrinho',
                value: i.nomeCarrinho,
              ),
              DataGridCell<String>(
                columnName: 'codigoBarrasCarrinho',
                value: i.codigoBarrasCarrinho,
              ),
              DataGridCell<int>(
                columnName: 'codProduto',
                value: i.codProduto,
              ),
              DataGridCell<String>(
                columnName: 'nomeProduto',
                value: i.nomeProduto,
              ),
              DataGridCell<String>(
                columnName: 'codUnidadeMedida',
                value: i.codUnidadeMedida,
              ),
              DataGridCell<String>(
                columnName: 'nomeUnidadeMedida',
                value: i.nomeUnidadeMedida,
              ),
              DataGridCell<int>(
                columnName: 'codGrupoProduto',
                value: i.codGrupoProduto,
              ),
              DataGridCell<String>(
                columnName: 'nomeGrupoProduto',
                value: i.nomeGrupoProduto,
              ),
              DataGridCell<int>(
                columnName: 'codMarca',
                value: i.codMarca,
              ),
              DataGridCell<String>(
                columnName: 'nomeMarca',
                value: i.nomeMarca,
              ),
              DataGridCell<int>(
                columnName: 'codSetorEstoque',
                value: i.codSetorEstoque,
              ),
              DataGridCell<String>(
                columnName: 'nomeSetorEstoque',
                value: i.nomeSetorEstoque,
              ),
              DataGridCell<String>(
                columnName: 'codigoBarras',
                value: i.codigoBarras,
              ),
              DataGridCell<String>(
                columnName: 'codigoBarras2',
                value: i.codigoBarras2,
              ),
              DataGridCell<String>(
                columnName: 'codigoReferencia',
                value: i.codigoReferencia,
              ),
              DataGridCell<String>(
                columnName: 'codigoFornecedor',
                value: i.codigoFornecedor,
              ),
              DataGridCell<String>(
                columnName: 'codigoFabricante',
                value: i.codigoFabricante,
              ),
              DataGridCell<String>(
                columnName: 'codigoOriginal',
                value: i.codigoOriginal,
              ),
              DataGridCell<String>(
                columnName: 'endereco',
                value: i.endereco,
              ),
              DataGridCell<String>(
                columnName: 'EnderecoDescricao',
                value: i.enderecoDescricao,
              ),
              DataGridCell<int>(
                columnName: 'codSeparador',
                value: i.codSeparador,
              ),
              DataGridCell<String>(
                columnName: 'nomeSeparador',
                value: i.nomeSeparador,
              ),
              DataGridCell<String>(
                columnName: 'dataSeparacao',
                value: AppHelper.formatarData(i.dataSeparacao),
              ),
              DataGridCell<String>(
                columnName: 'horaSeparacao',
                value: i.horaSeparacao,
              ),
              DataGridCell<int>(
                columnName: 'quantidade',
                value: i.quantidadeEscala4,
              ),
              DataGridCell<Widget>(
                columnName: 'actions',
                value: _actions(i),
              ),
            ]);
  }

  Widget _actions(ExpedicaSeparacaoItemConsultaModel i) {
    final delete = IconButton(
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      visualDensity: VisualDensity.compact,
      onPressed: () {
        controller.onRemoveItem(this, i);
      },
      icon: const Icon(
        size: 17,
        Icons.delete,
        color: Colors.red,
      ),
    );

    if (!ExpedicaoItemSituacaoModel.isQuebra(i.situacao)) {
      return delete;
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Tooltip(
          message: 'Quebra de estoque',
          child: Icon(
            BootstrapIcons.exclamation_triangle_fill,
            size: 16,
            color: Color.fromARGB(255, 230, 126, 34),
          ),
        ),
        delete,
      ],
    );
  }

  @override
  List<DataGridRow> get rows => _itens;

  @override
  DataGridRowAdapter buildRow(DataGridRow row) {
    final itemValue = row
            .getCells()
            .where((cell) => cell.columnName == 'item')
            .map((cell) => cell.value?.toString() ?? '')
            .firstOrNull ??
        '';
    final item = controller.findItem(itemValue);

    return DataGridRowAdapter(
        color: item == null ? Colors.white : controller.rowColor(item),
        cells: row.getCells().map<Widget>((cell) {
          if (cell.columnName == 'quantidade') {
            return SeparacaoCarrinhoGridCells.defaultMoneyCell(cell.value);
          }

          if (cell.value is int) {
            return SeparacaoCarrinhoGridCells.defaultIntCell(cell.value);
          }

          if (cell.value is Widget) {
            return SeparacaoCarrinhoGridCells.defaultWidgetCell(cell.value);
          }

          if (cell.columnName == 'item' ||
              cell.columnName == 'codUnidadeMedida') {
            return SeparacaoCarrinhoGridCells.defaultCells(
              cell.value,
              alignment: Alignment.center,
            );
          }
          return SeparacaoCarrinhoGridCells.defaultCells(cell.value);
        }).toList());
  }
}
