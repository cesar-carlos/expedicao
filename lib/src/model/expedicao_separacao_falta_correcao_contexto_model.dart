import 'package:app_expedicao/src/app/app_helper.dart';
import 'package:app_expedicao/src/model/falta_estoque_quantidade.dart';

class ExpedicaoSeparacaoFaltaCorrecaoContextoModel {
  final int codEmpresa;
  final int codSepararEstoque;
  final String item;
  final String revisao;
  final String? versaoQuebra;
  final int codProduto;
  final String codUnidadeMedida;
  final int local;
  final String demanda;
  final String fisico;
  final String falta;
  final String ocorrencia;
  final String itemMarca;
  final int codCarrinho;
  final int codCarrinhoPercurso;
  final String itemCarrinhoPercurso;
  final String? motivo;
  final String? descricaoProduto;

  ExpedicaoSeparacaoFaltaCorrecaoContextoModel({
    required this.codEmpresa,
    required this.codSepararEstoque,
    required this.item,
    required this.revisao,
    this.versaoQuebra,
    required this.codProduto,
    required this.codUnidadeMedida,
    required this.local,
    required this.demanda,
    required this.fisico,
    required this.falta,
    required this.ocorrencia,
    required this.itemMarca,
    required this.codCarrinho,
    required this.codCarrinhoPercurso,
    required this.itemCarrinhoPercurso,
    this.motivo,
    this.descricaoProduto,
  });

  bool get pronta {
    if (codEmpresa <= 0 || codSepararEstoque <= 0) return false;
    if (item == AppHelper.itemSequenceKey(0)) return false;
    if (revisao.trim().isEmpty) return false;
    if (ocorrencia.trim().isEmpty) return false;
    if (itemMarca == AppHelper.itemSequenceKey(0)) return false;
    if (codCarrinho <= 0 ||
        codCarrinhoPercurso <= 0 ||
        itemCarrinhoPercurso == AppHelper.itemSequenceKey(0)) {
      return false;
    }
    if (!FaltaEstoqueQuantidade.positiva(falta)) return false;
    return true;
  }

  bool correspondeA({
    required int codEmpresa,
    required int codSepararEstoque,
    required String item,
  }) {
    return this.codEmpresa == codEmpresa &&
        this.codSepararEstoque == codSepararEstoque &&
        this.item == AppHelper.itemSequenceKey(item);
  }

  factory ExpedicaoSeparacaoFaltaCorrecaoContextoModel.fromJson(
    Map<String, dynamic> json,
  ) {
    return ExpedicaoSeparacaoFaltaCorrecaoContextoModel(
      codEmpresa: AppHelper.toIntOrZero(json['CodEmpresa']),
      codSepararEstoque: AppHelper.toIntOrZero(json['CodSepararEstoque']),
      item: AppHelper.itemSequenceKey(json['Item']),
      revisao: json['Revisao']?.toString() ?? '',
      versaoQuebra: json['VersaoQuebra'] is String
          ? json['VersaoQuebra'] as String
          : null,
      codProduto: AppHelper.toIntOrZero(json['CodProduto']),
      codUnidadeMedida: json['CodUnidadeMedida']?.toString() ?? '',
      local: AppHelper.toIntOrZero(json['Local']),
      demanda: json['Demanda']?.toString() ?? '',
      fisico: json['Fisico']?.toString() ?? '',
      falta: json['Falta']?.toString() ?? '',
      ocorrencia: json['Ocorrencia']?.toString() ?? '',
      itemMarca: AppHelper.itemSequenceKey(json['ItemMarca']),
      codCarrinho: AppHelper.toIntOrZero(json['CodCarrinho']),
      codCarrinhoPercurso: AppHelper.toIntOrZero(json['CodCarrinhoPercurso']),
      itemCarrinhoPercurso: AppHelper.itemSequenceKey(
        json['ItemCarrinhoPercurso'],
      ),
      motivo: json['Motivo']?.toString(),
      descricaoProduto: json['DescricaoProduto']?.toString(),
    );
  }
}
