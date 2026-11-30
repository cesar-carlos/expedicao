import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syncfusion_flutter_datagrid/datagrid.dart';

// ignore: depend_on_referenced_packages
import 'package:syncfusion_flutter_core/theme.dart';

import 'package:app_expedicao/src/pages/conferido_carrinhos/grid/conferido_carrinho_grid_columns.dart';
import 'package:app_expedicao/src/pages/conferido_carrinhos/grid/conferido_carrinho_grid_controller.dart';
import 'package:app_expedicao/src/pages/conferido_carrinhos/grid/conferido_carrinho_grid_event.dart';
import 'package:app_expedicao/src/pages/conferido_carrinhos/grid/conferido_carrinho_grid_footer.dart';
import 'package:app_expedicao/src/pages/conferido_carrinhos/grid/conferido_carrinho_grid_source.dart';
import 'package:app_expedicao/src/pages/conferido_carrinhos/grid/conferido_carrinho_grid_theme.dart';

class ConferidoCarrinhoGrid extends StatelessWidget {
  const ConferidoCarrinhoGrid({super.key});

  @override
  Widget build(BuildContext context) {
    return GetBuilder<ConferidoCarrinhoGridController>(
      //tag: ConferidoCarrinhoGridController.gridName,
      builder: (controller) {
        return Focus(
          focusNode: controller.gridFocusNode,
          onKeyEvent: controller.handleGridKeyEvent,
          child: SfDataGridTheme(
            data: ConferidoCarrinhoGridTheme().theme,
            child: SfDataGrid(
              columnWidthMode: ColumnWidthMode.fill,
              controller: controller.dataGridController,
              source: ConferidoCarrinhoGridSource(itens: controller.itensSort),
              onCellDoubleTap: ConferidoCarrinhoGridEvent.onCellDoubleTap,
              onSelectionChanged: ConferidoCarrinhoGridEvent.onSelectionChanged,
              columns: ConferidoCarrinhoGridColumns().columns,
              selectionMode: SelectionMode.single,
              navigationMode: GridNavigationMode.row,
              footer: const ConferidoCarrinhoGridFooter(),
              highlightRowOnHover: false,
              showColumnHeaderIconOnHover: true,
              isScrollbarAlwaysShown: true,
              headerRowHeight: 30,
              rowHeight: 40,
            ),
          ),
        );
      },
    );
  }
}
