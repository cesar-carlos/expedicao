import 'falta_estoque_quantidade.dart';

import 'package:app_expedicao/src/app/app_helper.dart';
import 'package:app_expedicao/src/model/expedicao_conferir_item_consulta_model.dart';

class ExpedicaoConferirItemModel {
  final int codEmpresa;
  final int codConferir;
  final String item;
  final int codCarrinhoPercurso;
  final String itemCarrinhoPercurso;
  final int codProduto;
  final String codUnidadeMedida;
  final double quantidade;
  final String? quantidadeOriginal;
  int get quantidadeEscala =>
      FaltaEstoqueQuantidade.escalaConferencia(quantidadeOriginal, quantidade);
  String get quantidadeExata =>
      FaltaEstoqueQuantidade.deEscala4Int(quantidadeEscala);
  final double quantidadeConferida;
  final String? quantidadeConferidaOriginal;
  int get quantidadeConferidaEscala => FaltaEstoqueQuantidade.escalaConferencia(
    quantidadeConferidaOriginal,
    quantidadeConferida,
  );
  String get quantidadeConferidaExata =>
      FaltaEstoqueQuantidade.deEscala4Int(quantidadeConferidaEscala);

  ExpedicaoConferirItemModel({
    required this.codEmpresa,
    required this.codConferir,
    required this.item,
    required this.codCarrinhoPercurso,
    required this.itemCarrinhoPercurso,
    required this.codProduto,
    required this.codUnidadeMedida,
    required this.quantidade,
    this.quantidadeOriginal,
    required this.quantidadeConferida,
    this.quantidadeConferidaOriginal,
  });

  ExpedicaoConferirItemModel copyWith({
    int? codEmpresa,
    int? codConferir,
    String? item,
    int? codCarrinhoPercurso,
    String? itemCarrinhoPercurso,
    int? codProduto,
    String? codUnidadeMedida,
    double? quantidade,
    double? quantidadeConferida,
  }) {
    return ExpedicaoConferirItemModel(
      codEmpresa: codEmpresa ?? this.codEmpresa,
      codConferir: codConferir ?? this.codConferir,
      item: item ?? this.item,
      codCarrinhoPercurso: codCarrinhoPercurso ?? this.codCarrinhoPercurso,
      itemCarrinhoPercurso: itemCarrinhoPercurso ?? this.itemCarrinhoPercurso,
      codProduto: codProduto ?? this.codProduto,
      codUnidadeMedida: codUnidadeMedida ?? this.codUnidadeMedida,
      quantidade: quantidade ?? this.quantidade,
      quantidadeOriginal: quantidade == null ? quantidadeOriginal : null,
      quantidadeConferida: quantidadeConferida ?? this.quantidadeConferida,
      quantidadeConferidaOriginal: quantidadeConferida == null
          ? quantidadeConferidaOriginal
          : null,
    );
  }

  factory ExpedicaoConferirItemModel.fromConsulta(
    ExpedicaoConferirItemConsultaModel item,
  ) {
    return ExpedicaoConferirItemModel(
      codEmpresa: item.codEmpresa,
      codConferir: item.codConferir,
      item: AppHelper.itemSequenceKey(item.item),
      codCarrinhoPercurso: item.codCarrinhoPercurso,
      itemCarrinhoPercurso: AppHelper.itemSequenceKey(
        item.itemCarrinhoPercurso,
      ),
      codProduto: item.codProduto,
      codUnidadeMedida: item.codUnidadeMedida,
      quantidade: item.quantidade,
      quantidadeOriginal: item.quantidadeOriginal,
      quantidadeConferida: item.quantidadeConferida,
      quantidadeConferidaOriginal: item.quantidadeConferidaOriginal,
    );
  }

  factory ExpedicaoConferirItemModel.fromJson(Map<String, dynamic> json) {
    try {
      return ExpedicaoConferirItemModel(
        codEmpresa: json['CodEmpresa'],
        codConferir: json['CodConferir'],
        item: AppHelper.itemSequenceKey(json['Item']),
        codCarrinhoPercurso: json['CodCarrinhoPercurso'],
        itemCarrinhoPercurso: AppHelper.itemSequenceKey(
          json['ItemCarrinhoPercurso'],
        ),
        codProduto: json['CodProduto'],
        codUnidadeMedida: json['CodUnidadeMedida'],
        quantidadeOriginal: json['Quantidade']?.toString(),
        quantidade: AppHelper.stringToDouble(json['Quantidade']),
        quantidadeConferidaOriginal: json['QuantidadeConferida']?.toString(),
        quantidadeConferida: AppHelper.stringToDouble(
          json['QuantidadeConferida'],
        ),
      );
    } catch (_) {
      rethrow;
    }
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['CodEmpresa'] = codEmpresa;
    data['CodConferir'] = codConferir;
    data['Item'] = AppHelper.itemSequenceKey(item);
    data['CodCarrinhoPercurso'] = codCarrinhoPercurso;
    data['ItemCarrinhoPercurso'] = AppHelper.itemSequenceKey(
      itemCarrinhoPercurso,
    );
    data['CodProduto'] = codProduto;
    data['CodUnidadeMedida'] = codUnidadeMedida;
    data['Quantidade'] = quantidadeExata;
    data['QuantidadeConferida'] = quantidadeConferidaExata;
    return data;
  }

  @override
  String toString() {
    return '''ExpedicaoConferirItemModel(
      codEmpresa: $codEmpresa, 
      codConferir: $codConferir, 
      item: $item, 
      codCarrinhoPercurso: $codCarrinhoPercurso, 
      itemCarrinhoPercurso: $itemCarrinhoPercurso, 
      codProduto: $codProduto, 
      codUnidadeMedida: $codUnidadeMedida, 
      quantidade: $quantidade, 
      quantidadeConferida: $quantidadeConferida
    )''';
  }
}
