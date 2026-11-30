import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syncfusion_flutter_core/theme.dart';

import 'package:app_expedicao/src/pages/conferir/grid/conferir_grid_controller.dart';
import 'package:app_expedicao/src/app/app_color.dart';

class ConferirGridTheme {
  final controller = Get.find<ConferirGridController>();

  SfDataGridThemeData get theme {
    return SfDataGridThemeData.raw(
      gridLineStrokeWidth: 1,
      brightness: Brightness.dark,
      rowHoverColor: Colors.transparent,
      selectionColor: AppColor.gridRowSelectedRowColor,
    );
  }
}
