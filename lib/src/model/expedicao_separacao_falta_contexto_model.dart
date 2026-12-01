import 'package:app_expedicao/src/app/app_helper.dart';

class ExpedicaoSeparacaoFaltaContextoModel {
  final int codEmpresa;
  final int codSepararEstoque;
  final String item;
  final String revisao;
  final int codProduto;
  final String codUnidadeMedida;
  final int local;
  final String demanda;
  final String fisico;
  final String falta;
  final String? descricaoProduto;

  ExpedicaoSeparacaoFaltaContextoModel({
    required this.codEmpresa,
    required this.codSepararEstoque,
    required this.item,
    required this.revisao,
    required this.codProduto,
    required this.codUnidadeMedida,
    required this.local,
    required this.demanda,
    required this.fisico,
    required this.falta,
    this.descricaoProduto,
  });

  factory ExpedicaoSeparacaoFaltaContextoModel.fromJson(
    Map<String, dynamic> json,
  ) {
    return ExpedicaoSeparacaoFaltaContextoModel(
      codEmpresa: AppHelper.toIntOrZero(json['CodEmpresa']),
      codSepararEstoque: AppHelper.toIntOrZero(json['CodSepararEstoque']),
      item: AppHelper.itemSequenceKey(json['Item']),
      revisao: json['Revisao']?.toString() ?? '',
      codProduto: AppHelper.toIntOrZero(json['CodProduto']),
      codUnidadeMedida: json['CodUnidadeMedida']?.toString() ?? '',
      local: AppHelper.toIntOrZero(json['Local']),
      demanda: json['Demanda']?.toString() ?? '',
      fisico: json['Fisico']?.toString() ?? '',
      falta: json['Falta']?.toString() ?? '',
      descricaoProduto: json['DescricaoProduto']?.toString(),
    );
  }
}
