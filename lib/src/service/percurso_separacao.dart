import '../model/expedicao_carrinho_model.dart';
import '../app/app_error.dart';
import '../model/expedicao_carrinho_percurso_model.dart';
import '../model/expedicao_carrinho_percurso_estagio_model.dart';
import '../model/expedicao_separar_model.dart';
import '../model/expedicao_situacao_model.dart';
import '../model/pagination/query_builder.dart';
import '../repository/expedicao_carrinho_percurso/carrinho_percurso_repository.dart';
import '../repository/expedicao_separar/separar_repository.dart';
import '../repository/expedicao_carrinhos/carrinho_repository.dart';
import 'carrinho_recovery_validation.dart';

class PercursoSeparacao {
  final int empresa;
  final int documento;
  const PercursoSeparacao(this.empresa, this.documento);

  Future<ExpedicaoSepararModel> cabecalho({bool iniciar = false}) async {
    final rows = await SepararRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', empresa)
          .equals('CodSepararEstoque', documento),
    );
    if (rows.length != 1 ||
        rows.single.codEmpresa != empresa ||
        rows.single.codSepararEstoque != documento ||
        (rows.single.situacao != ExpedicaoSituacaoModel.separando &&
            !(iniciar &&
                rows.single.situacao == ExpedicaoSituacaoModel.aguardando))) {
      throw AppError(
        'A separação não permite esta operação. Atualize o documento.',
      );
    }
    return rows.single;
  }

  Future<ExpedicaoCarrinhoPercursoModel?> aberto() async {
    final rows = await CarrinhoPercursoRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', empresa)
          .equals('Origem', 'SE')
          .equals('CodOrigem', documento)
          .equals('Situacao', ExpedicaoSituacaoModel.emSeparacao)
          .paginate(limit: 2),
    );
    if (rows.isEmpty) return null;
    if (rows.length != 1) {
      throw AppError(
        'Há mais de um percurso aberto para a separação. Confira os percursos antes de continuar.',
      );
    }
    final p = rows.single;
    if (p.codEmpresa != empresa ||
        p.origem != 'SE' ||
        p.codOrigem != documento ||
        p.codCarrinhoPercurso <= 0 ||
        p.situacao != ExpedicaoSituacaoModel.emSeparacao) {
      throw AppError('Percurso incompatível com a separação.');
    }
    return p;
  }

  Future<ExpedicaoCarrinhoPercursoModel> exigirAberto([int? codigo]) async {
    final p = await aberto();
    if (p == null || (codigo != null && p.codCarrinhoPercurso != codigo)) {
      throw AppError(
        '[50090] O percurso original não está aberto nesta separação. Atualize o documento.',
      );
    }
    return p;
  }

  Future<ExpedicaoCarrinhoModel> validarCarrinho(
    int codigo,
    Set<String> situacoes,
  ) async {
    final rows = await CarrinhoRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', empresa)
          .equals('CodCarrinho', codigo),
    );
    if (rows.length != 1 ||
        rows.single.codEmpresa != empresa ||
        rows.single.codCarrinho != codigo ||
        rows.single.ativo != 'S' ||
        !situacoes.contains(rows.single.situacao)) {
      throw AppError(
        '[50092] O cadastro do carrinho mudou. Confira a situação antes de continuar.',
      );
    }
    return rows.single;
  }

  Future<void> validarEstagio(
    ExpedicaoCarrinhoPercursoEstagioModel etapa,
  ) async {
    if (etapa.codEmpresa != empresa ||
        (int.tryParse(etapa.item) ?? 0) <= 0 ||
        etapa.codOrigem != documento ||
        etapa.origem != 'SE' ||
        etapa.situacao != 'SEPARANDO') {
      throw AppError('Estágio incompatível com a separação em andamento.');
    }
    await CarrinhoRecoveryValidation.assertLatestStage(
      etapa,
      situacao: 'SEPARANDO',
    );
    await validarCarrinho(etapa.codCarrinho, const {'EM SEPARACAO', 'EM USO'});
    await cabecalho();
    await exigirAberto(etapa.codCarrinhoPercurso);
  }
}
