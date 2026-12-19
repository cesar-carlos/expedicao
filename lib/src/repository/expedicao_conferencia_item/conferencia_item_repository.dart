import 'package:get/get.dart';

import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_conferencia_item_model.dart';

class ConferenciaItemRepository {
  final _socket = Get.find<AppSocketConfig>();

  Future<List<ExpedicaoConferenciaItemModel>> select(
    QueryBuilder queryBuilder,
  ) {
    return _socket.queryMapped(
      eventSuffix: 'conferencia.item.select',
      queryBuilder: queryBuilder,
      fromJson: ExpedicaoConferenciaItemModel.fromJson,
    );
  }
}
