class ExpedicaoSeparacaoFaltaCorrecaoModel {
  final int codEmpresa;
  final int codSepararEstoque;
  final String item;
  final String ocorrencia;
  final String itemMarca;
  final int codCarrinho;
  final int codCarrinhoPercurso;
  final String itemCarrinhoPercurso;
  final int codUsuario;
  final int codSetorEstoqueUsuario;
  final String operacao;
  final String total;
  final String revisaoEsperada;
  final String motivo;
  final String sessionId;

  ExpedicaoSeparacaoFaltaCorrecaoModel({
    required this.codEmpresa,
    required this.codSepararEstoque,
    required this.item,
    required this.ocorrencia,
    required this.itemMarca,
    required this.codCarrinho,
    required this.codCarrinhoPercurso,
    required this.itemCarrinhoPercurso,
    required this.codUsuario,
    required this.codSetorEstoqueUsuario,
    required this.operacao,
    required this.total,
    required this.revisaoEsperada,
    required this.motivo,
    required this.sessionId,
  });

  Map<String, dynamic> toJson() {
    return {
      'CodEmpresa': codEmpresa,
      'CodSepararEstoque': codSepararEstoque,
      'Item': item,
      'Ocorrencia': ocorrencia,
      'ItemMarca': itemMarca,
      'CodCarrinho': codCarrinho,
      'CodCarrinhoPercurso': codCarrinhoPercurso,
      'ItemCarrinhoPercurso': itemCarrinhoPercurso,
      'CodUsuario': codUsuario,
      'CodSetorEstoqueUsuario': codSetorEstoqueUsuario,
      'Operacao': operacao,
      'Total': total,
      'RevisaoEsperada': revisaoEsperada,
      'Motivo': motivo,
      'SessionId': sessionId,
    };
  }
}
