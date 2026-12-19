import 'falta_estoque_quantidade.dart';

import 'package:app_expedicao/src/app/app_helper.dart';

class ExpedicaoConferirItemConsultaModel {
  final int codEmpresa;
  final int codConferir;
  final String item;
  final String origem;
  final int codOrigem;
  final int codCarrinhoPercurso;
  final String itemCarrinhoPercurso;
  final String situacaoCarrinhoPercurso;
  final int codCarrinho;
  final int codProduto;
  final String nomeProduto;
  final String codUnidadeMedida;
  final String nomeUnidadeMedida;
  final int codGrupoProduto;
  final String nomeGrupoProduto;
  final int? codMarca;
  final String? nomeMarca;
  final int? codSetorEstoque;
  final String? nomeSetorEstoque;
  final String? codigoBarras;
  final String? codigoBarras2;
  final String? codigoReferencia;
  final String? codigoFornecedor;
  final String? codigoFabricante;
  final String? codigoOriginal;
  final String? endereco;
  final String? enderecoDescricao;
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

  ExpedicaoConferirItemConsultaModel({
    required this.codEmpresa,
    required this.codConferir,
    required this.item,
    required this.origem,
    required this.codOrigem,
    required this.codCarrinhoPercurso,
    required this.itemCarrinhoPercurso,
    required this.situacaoCarrinhoPercurso,
    required this.codCarrinho,
    required this.codProduto,
    required this.nomeProduto,
    required this.codUnidadeMedida,
    required this.nomeUnidadeMedida,
    required this.codGrupoProduto,
    required this.nomeGrupoProduto,
    this.codMarca,
    this.nomeMarca,
    this.codSetorEstoque,
    this.nomeSetorEstoque,
    this.codigoBarras,
    this.codigoBarras2,
    this.codigoReferencia,
    this.codigoFornecedor,
    this.codigoFabricante,
    this.codigoOriginal,
    this.endereco,
    this.enderecoDescricao,
    required this.quantidade,
    this.quantidadeOriginal,
    required this.quantidadeConferida,
    this.quantidadeConferidaOriginal,
  });

  ExpedicaoConferirItemConsultaModel copyWith({
    int? codEmpresa,
    int? codConferir,
    String? item,
    String? origem,
    int? codOrigem,
    int? codCarrinhoPercurso,
    String? itemCarrinhoPercurso,
    String? situacaoCarrinhoPercurso,
    int? codCarrinho,
    int? codProduto,
    String? nomeProduto,
    String? codTipoProduto,
    String? codUnidadeMedida,
    String? nomeUnidadeMedida,
    int? codGrupoProduto,
    String? nomeGrupoProduto,
    int? codMarca,
    String? nomeMarca,
    int? codSetorEstoque,
    String? nomeSetorEstoque,
    String? codigoBarras,
    String? codigoBarras2,
    String? codigoReferencia,
    String? codigoFornecedor,
    String? codigoFabricante,
    String? codigoOriginal,
    String? endereco,
    String? enderecoDescricao,
    double? quantidade,
    double? quantidadeConferida,
  }) {
    return ExpedicaoConferirItemConsultaModel(
      codEmpresa: codEmpresa ?? this.codEmpresa,
      codConferir: codConferir ?? this.codConferir,
      item: item ?? this.item,
      origem: origem ?? this.origem,
      codOrigem: codOrigem ?? this.codOrigem,
      codCarrinhoPercurso: codCarrinhoPercurso ?? this.codCarrinhoPercurso,
      itemCarrinhoPercurso: itemCarrinhoPercurso ?? this.itemCarrinhoPercurso,
      situacaoCarrinhoPercurso:
          situacaoCarrinhoPercurso ?? this.situacaoCarrinhoPercurso,
      codCarrinho: codCarrinho ?? this.codCarrinho,
      codProduto: codProduto ?? this.codProduto,
      nomeProduto: nomeProduto ?? this.nomeProduto,
      codUnidadeMedida: codUnidadeMedida ?? this.codUnidadeMedida,
      nomeUnidadeMedida: nomeUnidadeMedida ?? this.nomeUnidadeMedida,
      codGrupoProduto: codGrupoProduto ?? this.codGrupoProduto,
      nomeGrupoProduto: nomeGrupoProduto ?? this.nomeGrupoProduto,
      codMarca: codMarca ?? this.codMarca,
      nomeMarca: nomeMarca ?? this.nomeMarca,
      codSetorEstoque: codSetorEstoque ?? this.codSetorEstoque,
      nomeSetorEstoque: nomeSetorEstoque ?? this.nomeSetorEstoque,
      codigoBarras: codigoBarras ?? this.codigoBarras,
      codigoBarras2: codigoBarras2 ?? this.codigoBarras2,
      codigoReferencia: codigoReferencia ?? this.codigoReferencia,
      codigoFornecedor: codigoFornecedor ?? this.codigoFornecedor,
      codigoFabricante: codigoFabricante ?? this.codigoFabricante,
      codigoOriginal: codigoOriginal ?? this.codigoOriginal,
      endereco: endereco ?? this.endereco,
      enderecoDescricao: enderecoDescricao ?? this.enderecoDescricao,
      quantidade: quantidade ?? this.quantidade,
      quantidadeOriginal: quantidade == null ? quantidadeOriginal : null,
      quantidadeConferida: quantidadeConferida ?? this.quantidadeConferida,
      quantidadeConferidaOriginal: quantidadeConferida == null
          ? quantidadeConferidaOriginal
          : null,
    );
  }

  factory ExpedicaoConferirItemConsultaModel.fromJson(
    Map<String, dynamic> json,
  ) {
    try {
      return ExpedicaoConferirItemConsultaModel(
        codEmpresa: json['CodEmpresa'],
        codConferir: json['CodConferir'],
        item: json['Item'],
        origem: json['Origem'],
        codOrigem: json['CodOrigem'],
        codCarrinhoPercurso: json['CodCarrinhoPercurso'],
        itemCarrinhoPercurso: json['ItemCarrinhoPercurso'],
        situacaoCarrinhoPercurso: json['SituacaoCarrinhoPercurso'],
        codCarrinho: json['CodCarrinho'],
        codProduto: json['CodProduto'],
        nomeProduto: json['NomeProduto'],
        codUnidadeMedida: json['CodUnidadeMedida'],
        nomeUnidadeMedida: json['NomeUnidadeMedida'],
        codGrupoProduto: json['CodGrupoProduto'],
        nomeGrupoProduto: json['NomeGrupoProduto'],
        codMarca: json['CodMarca'],
        nomeMarca: json['NomeMarca'],
        codSetorEstoque: json['CodSetorEstoque'],
        nomeSetorEstoque: json['NomeSetorEstoque'],
        codigoBarras: json['CodigoBarras'],
        codigoBarras2: json['CodigoBarras2'],
        codigoReferencia: json['CodigoReferencia'],
        codigoFornecedor: json['CodigoFornecedor'],
        codigoFabricante: json['CodigoFabricante'],
        codigoOriginal: json['CodigoOriginal'],
        endereco: json['Endereco'],
        enderecoDescricao: json['EnderecoDescricao'],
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
    return {
      'CodEmpresa': codEmpresa,
      'CodConferir': codConferir,
      'Item': item,
      'Origem': origem,
      'CodOrigem': codOrigem,
      'CodCarrinhoPercurso': codCarrinhoPercurso,
      'ItemCarrinhoPercurso': itemCarrinhoPercurso,
      'SituacaoCarrinhoPercurso': situacaoCarrinhoPercurso,
      'CodCarrinho': codCarrinho,
      'CodProduto': codProduto,
      'NomeProduto': nomeProduto,
      'CodUnidadeMedida': codUnidadeMedida,
      'NomeUnidadeMedida': nomeUnidadeMedida,
      'CodGrupoProduto': codGrupoProduto,
      'NomeGrupoProduto': nomeGrupoProduto,
      'CodMarca': codMarca,
      'NomeMarca': nomeMarca,
      'CodSetorEstoque': codSetorEstoque,
      'NomeSetorEstoque': nomeSetorEstoque,
      'CodigoBarras': codigoBarras,
      'CodigoBarras2': codigoBarras2,
      'CodigoReferencia': codigoReferencia,
      'CodigoFornecedor': codigoFornecedor,
      'CodigoFabricante': codigoFabricante,
      'CodigoOriginal': codigoOriginal,
      'Endereco': endereco,
      'EnderecoDescricao': enderecoDescricao,
      'Quantidade': quantidadeExata,
      'QuantidadeConferida': quantidadeConferidaExata,
    };
  }

  bool isComplited() {
    return quantidadeEscala == quantidadeConferidaEscala;
  }

  @override
  String toString() {
    return '''
      ExpedicaoConferirItemConsultaModel(
        codEmpresa: $codEmpresa, 
        codConferir: $codConferir, 
        item: $item, 
        origem: $origem, 
        codOrigem: $codOrigem, 
        codCarrinhoPercurso: $codCarrinhoPercurso, 
        itemCarrinhoPercurso: $itemCarrinhoPercurso, 
        situacaoCarrinhoPercurso: $situacaoCarrinhoPercurso,
        codCarrinho: $codCarrinho, 
        codProduto: $codProduto, 
        nomeProduto: $nomeProduto, 
        codUnidadeMedida: $codUnidadeMedida, 
        nomeUnidadeMedida: $nomeUnidadeMedida, 
        codGrupoProduto: $codGrupoProduto, 
        nomeGrupoProduto: $nomeGrupoProduto, 
        codMarca: $codMarca, 
        nomeMarca: $nomeMarca, 
        codSetorEstoque: $codSetorEstoque, 
        nomeSetorEstoque: $nomeSetorEstoque, 
        codigoBarras: $codigoBarras, 
        codigoBarras2: $codigoBarras2, 
        codigoReferencia: $codigoReferencia, 
        codigoFornecedor: $codigoFornecedor, 
        codigoFabricante: $codigoFabricante, 
        codigoOriginal: $codigoOriginal, 
        endereco: $endereco, 
        enderecoDescricao: $enderecoDescricao, 
        quantidade: $quantidade, 
        quantidadeConferida: $quantidadeConferida
    )''';
  }
}
