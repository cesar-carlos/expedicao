import 'package:app_expedicao/src/app/app_helper.dart';

class ExpedicaoSeparacaoFaltaRegistroModel {
  final int codEmpresa;
  final int codSepararEstoque;
  final String item;
  final String operacao;
  final String total;
  final String revisaoEsperada;
  final String motivo;
  final int codUsuario;

  ExpedicaoSeparacaoFaltaRegistroModel({
    required this.codEmpresa,
    required this.codSepararEstoque,
    required this.item,
    required this.operacao,
    required this.total,
    required this.revisaoEsperada,
    required this.motivo,
    required this.codUsuario,
  });

  Map<String, dynamic> toJson() {
    return {
      'CodEmpresa': codEmpresa,
      'CodSepararEstoque': codSepararEstoque,
      'Item': item,
      'Operacao': operacao,
      'Total': total,
      'RevisaoEsperada': revisaoEsperada,
      'Motivo': motivo,
      'CodUsuario': codUsuario,
    };
  }
}

class ExpedicaoSeparacaoFaltaRegistroResultadoModel {
  final String ocorrencia;
  final int codEmpresa;
  final int codSepararEstoque;
  final String item;
  final String operacao;
  final String falta;

  ExpedicaoSeparacaoFaltaRegistroResultadoModel({
    required this.ocorrencia,
    required this.codEmpresa,
    required this.codSepararEstoque,
    required this.item,
    required this.operacao,
    required this.falta,
  });

  factory ExpedicaoSeparacaoFaltaRegistroResultadoModel.fromJson(
    Map<String, dynamic> json,
  ) {
    return ExpedicaoSeparacaoFaltaRegistroResultadoModel(
      ocorrencia: json['Ocorrencia']?.toString() ?? '',
      codEmpresa: AppHelper.toIntOrZero(json['CodEmpresa']),
      codSepararEstoque: AppHelper.toIntOrZero(json['CodSepararEstoque']),
      item: AppHelper.itemSequenceKey(json['Item']),
      operacao: json['Operacao']?.toString() ?? '',
      falta: json['Falta']?.toString() ?? '',
    );
  }
}
