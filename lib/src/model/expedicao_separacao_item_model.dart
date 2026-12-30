import 'falta_estoque_quantidade.dart';

import 'package:app_expedicao/src/app/app_helper.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_consulta_model.dart';

class ExpedicaoSeparacaoItemModel {
  final int codEmpresa;
  final int codSepararEstoque;
  final String item;
  final String sessionId;
  // Somente leitura. O servidor resolve a ocorrência vinculada à marca.
  final String? itemSolicitadoQE;
  final String situacao;
  final int codCarrinhoPercurso;
  final String itemCarrinhoPercurso;
  final int codSeparador;
  final String nomeSeparador;
  final DateTime dataSeparacao;
  final String horaSeparacao;
  final int codProduto;
  final String codUnidadeMedida;
  final double quantidade;
  // A precisão de decimal(18,4) pode exceder a de double.
  final String? quantidadeOriginal;

  ExpedicaoSeparacaoItemModel({
    required this.codEmpresa,
    required this.codSepararEstoque,
    required this.item,
    required this.sessionId,
    this.itemSolicitadoQE,
    required this.situacao,
    required this.codCarrinhoPercurso,
    required this.itemCarrinhoPercurso,
    required this.codSeparador,
    required this.nomeSeparador,
    required this.dataSeparacao,
    required this.horaSeparacao,
    required this.codProduto,
    required this.codUnidadeMedida,
    required this.quantidade,
    this.quantidadeOriginal,
  });

  ExpedicaoSeparacaoItemModel copyWith({
    int? codEmpresa,
    int? codSepararEstoque,
    String? item,
    String? sessionId,
    String? situacao,
    int? codCarrinhoPercurso,
    String? itemCarrinhoPercurso,
    int? codSeparador,
    String? nomeSeparador,
    DateTime? dataSeparacao,
    String? horaSeparacao,
    int? codProduto,
    String? codUnidadeMedida,
    double? quantidade,
  }) {
    return ExpedicaoSeparacaoItemModel(
      codEmpresa: codEmpresa ?? this.codEmpresa,
      codSepararEstoque: codSepararEstoque ?? this.codSepararEstoque,
      item: item ?? this.item,
      sessionId: sessionId ?? this.sessionId,
      itemSolicitadoQE: itemSolicitadoQE,
      situacao: situacao ?? this.situacao,
      codCarrinhoPercurso: codCarrinhoPercurso ?? this.codCarrinhoPercurso,
      itemCarrinhoPercurso: itemCarrinhoPercurso ?? this.itemCarrinhoPercurso,
      codSeparador: codSeparador ?? this.codSeparador,
      nomeSeparador: nomeSeparador ?? this.nomeSeparador,
      dataSeparacao: dataSeparacao ?? this.dataSeparacao,
      horaSeparacao: horaSeparacao ?? this.horaSeparacao,
      codProduto: codProduto ?? this.codProduto,
      codUnidadeMedida: codUnidadeMedida ?? this.codUnidadeMedida,
      quantidade: quantidade ?? this.quantidade,
      quantidadeOriginal: quantidade == null ? quantidadeOriginal : null,
    );
  }

  factory ExpedicaoSeparacaoItemModel.fromConsulta(
    ExpedicaSeparacaoItemConsultaModel model,
  ) {
    return ExpedicaoSeparacaoItemModel(
      codEmpresa: model.codEmpresa,
      codSepararEstoque: model.codSepararEstoque,
      item: AppHelper.itemSequenceKey(model.item),
      sessionId: model.sessionId,
      situacao: model.situacao,
      codCarrinhoPercurso: model.codCarrinhoPercurso,
      itemCarrinhoPercurso: model.itemCarrinhoPercurso,
      codSeparador: model.codSeparador,
      nomeSeparador: model.nomeSeparador,
      dataSeparacao: model.dataSeparacao,
      horaSeparacao: model.horaSeparacao,
      codProduto: model.codProduto,
      codUnidadeMedida: model.codUnidadeMedida,
      quantidade: model.quantidade,
      quantidadeOriginal: model.quantidadeOriginal,
    );
  }

  factory ExpedicaoSeparacaoItemModel.fromJson(Map<String, dynamic> json) {
    try {
      return ExpedicaoSeparacaoItemModel(
        codEmpresa: json['CodEmpresa'],
        codSepararEstoque: json['CodSepararEstoque'],
        item: AppHelper.itemSequenceKey(json['Item']),
        sessionId: json['SessionId'],
        itemSolicitadoQE: json['ItemSolicitadoQE'],
        situacao: json['Situacao'],
        codCarrinhoPercurso: json['CodCarrinhoPercurso'],
        itemCarrinhoPercurso: json['ItemCarrinhoPercurso'],
        codSeparador: json['CodSeparador'],
        nomeSeparador: json['NomeSeparador'],
        dataSeparacao: AppHelper.tryStringToDate(json['DataSeparacao']),
        horaSeparacao: json['HoraSeparacao'] ?? '00:00:00',
        codProduto: json['CodProduto'],
        codUnidadeMedida: json['CodUnidadeMedida'],
        quantidade: AppHelper.stringToDouble(json['Quantidade']),
        quantidadeOriginal: json['Quantidade'],
      );
    } catch (_) {
      rethrow;
    }
  }

  String get quantidadeExata =>
      FaltaEstoqueQuantidade.quantidadeItem(quantidadeOriginal, quantidade);

  bool mesmaLeitura(ExpedicaoSeparacaoItemModel outra) =>
      codEmpresa == outra.codEmpresa &&
      codSepararEstoque == outra.codSepararEstoque &&
      AppHelper.sameGridItem(item, outra.item) &&
      codCarrinhoPercurso == outra.codCarrinhoPercurso &&
      AppHelper.sameGridItem(
        itemCarrinhoPercurso,
        outra.itemCarrinhoPercurso,
      ) &&
      situacao == outra.situacao &&
      codProduto == outra.codProduto &&
      codUnidadeMedida == outra.codUnidadeMedida &&
      codSeparador == outra.codSeparador &&
      sessionId == outra.sessionId &&
      itemSolicitadoQE == outra.itemSolicitadoQE &&
      dataSeparacao == outra.dataSeparacao &&
      horaSeparacao == outra.horaSeparacao &&
      quantidadeExata == outra.quantidadeExata;

  Map<String, dynamic> toJson() {
    return {
      "CodEmpresa": codEmpresa,
      "CodSepararEstoque": codSepararEstoque,
      "Item": AppHelper.itemSequenceKey(item),
      "SessionId": sessionId,
      "Situacao": situacao,
      "CodCarrinhoPercurso": codCarrinhoPercurso,
      "ItemCarrinhoPercurso": AppHelper.itemSequenceKey(itemCarrinhoPercurso),
      "CodSeparador": codSeparador,
      "NomeSeparador": nomeSeparador,
      "DataSeparacao": dataSeparacao.toIso8601String(),
      "HoraSeparacao": horaSeparacao,
      "CodProduto": codProduto,
      "CodUnidadeMedida": codUnidadeMedida,
      "Quantidade": quantidadeOriginal ?? quantidade.toStringAsFixed(4),
    };
  }

  @override
  String toString() {
    return '''
      ExpedicaoSeparacaoItemModel(
        codEmpresa: $codEmpresa, 
        codSepararEstoque: $codSepararEstoque, 
        item: $item, 
        sessionId: $sessionId, 
        situacao: $situacao, 
        codCarrinhoPercurso: $codCarrinhoPercurso, 
        itemCarrinhoPercurso: $itemCarrinhoPercurso, 
        codSeparador: $codSeparador, 
        nomeSeparador: $nomeSeparador, 
        dataSeparacao: $dataSeparacao, 
        horaSeparacao: $horaSeparacao, 
        codProduto: $codProduto, 
        codUnidadeMedida: $codUnidadeMedida, 
        quantidade: $quantidade
    )''';
  }
}
