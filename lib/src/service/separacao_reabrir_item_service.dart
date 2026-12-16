import '../app/app_error.dart';
import '../app/app_helper.dart';
import '../model/expedicao_carrinho_percurso_estagio_model.dart';
import '../model/expedicao_separacao_item_model.dart';
import '../model/falta_estoque_quantidade.dart';
import '../model/pagination/query_builder.dart';
import '../repository/expedicao_carrinho_percurso/carrinho_percurso_estagio_repository.dart';
import 'percurso_separacao.dart';
import 'carrinho_recovery_validation.dart';
import 'recuperacao_operacao_carrinho.dart';

typedef _Item = ({
  int produto,
  String unidade,
  String quantidade,
  String situacao,
  int separador,
  String nomeSeparador,
  String sessao,
  DateTime data,
  String hora,
});

/// O F6 altera só FN para SP. A consulta por estágio também inclui linhas CA.
class SeparacaoReabrirItemService {
  final ExpedicaoCarrinhoPercursoEstagioModel etapa;
  final Map<String, _Item> _esperados;

  SeparacaoReabrirItemService(
    this.etapa,
    List<ExpedicaoSeparacaoItemModel> itens,
  ) : _esperados = _indexar(etapa, itens, aberto: false);

  static Map<String, _Item> _indexar(
    ExpedicaoCarrinhoPercursoEstagioModel etapa,
    List<ExpedicaoSeparacaoItemModel> itens, {
    required bool aberto,
  }) {
    final mapa = <String, _Item>{};
    for (final i in itens) {
      final chave = AppHelper.itemSequenceKey(i.item);
      final qtd = FaltaEstoqueQuantidade.quantidadeItem(
        i.quantidadeOriginal,
        i.quantidade,
      );
      if (i.codEmpresa != etapa.codEmpresa ||
          i.codSepararEstoque != etapa.codOrigem ||
          i.codCarrinhoPercurso != etapa.codCarrinhoPercurso ||
          !AppHelper.sameGridItem(i.itemCarrinhoPercurso, etapa.item) ||
          mapa.containsKey(chave) ||
          (i.situacao != 'CA' && (qtd.isEmpty || i.codSeparador <= 0)) ||
          !RegExp(r'^[0-9]{5}$').hasMatch(chave) ||
          chave == '00000' ||
          i.codProduto <= 0 ||
          i.codUnidadeMedida.trim().isEmpty ||
          !{'QE', 'CA', aberto ? 'SP' : 'FN'}.contains(i.situacao)) {
        throw AppError(
          '[50092] Item ${i.item} incompatível com a reabertura do carrinho ${etapa.codCarrinho}.',
        );
      }
      mapa[chave] = (
        produto: i.codProduto,
        unidade: i.codUnidadeMedida,
        quantidade: qtd.isEmpty
            ? (i.quantidadeOriginal ?? i.quantidade.toString())
            : qtd,
        separador: i.codSeparador,
        nomeSeparador: i.nomeSeparador,
        sessao: i.sessionId,
        data: i.dataSeparacao,
        hora: i.horaSeparacao,
        situacao: i.situacao == 'FN' ? 'SP' : i.situacao,
      );
    }
    if (!mapa.values.any((i) => i.situacao != 'CA')) {
      throw AppError('[50092] Carrinho sem leituras ativas para reabrir.');
    }
    return mapa;
  }

  void conferir(List<ExpedicaoSeparacaoItemModel> itens, {bool aberto = true}) {
    final atuais = _indexar(etapa, itens, aberto: aberto);
    if (atuais.length != _esperados.length ||
        _esperados.entries.any((e) => atuais[e.key] != e.value)) {
      throw AppError(
        '[50092] As leituras do carrinho ${etapa.codCarrinho} mudaram na reabertura. Confira os itens antes de continuar.',
      );
    }
  }

  void conferirEstagio(
    ExpedicaoCarrinhoPercursoEstagioModel atual, {
    bool aberto = true,
  }) {
    final esperado = aberto ? etapa.reabrir() : etapa;
    if (atual.codEmpresa != etapa.codEmpresa ||
        atual.codOrigem != etapa.codOrigem ||
        atual.origem != 'SE' ||
        atual.codCarrinho != etapa.codCarrinho ||
        atual.codCarrinhoPercurso != etapa.codCarrinhoPercurso ||
        !AppHelper.sameGridItem(atual.item, etapa.item) ||
        atual.codUsuarioInicio != etapa.codUsuarioInicio ||
        atual.codPercursoEstagio != etapa.codPercursoEstagio ||
        atual.dataInicio != etapa.dataInicio ||
        atual.horaInicio != etapa.horaInicio ||
        atual.situacao != esperado.situacao ||
        atual.dataFinalizacao != esperado.dataFinalizacao ||
        atual.horaFinalizacao != esperado.horaFinalizacao ||
        atual.codUsuarioFinalizacao != esperado.codUsuarioFinalizacao ||
        atual.nomeUsuarioFinalizacao != esperado.nomeUsuarioFinalizacao) {
      throw AppError(
        '[50092] O estágio relido diverge da reabertura do carrinho ${etapa.codCarrinho}.',
      );
    }
  }

  /// Após perda de resposta, o estágio pode continuar fechado. Nunca repete F6.
  Future<void> reconciliar({required bool confirmado}) async {
    final rows = await CarrinhoPercursoEstagioRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', etapa.codEmpresa)
          .equals('CodCarrinhoPercurso', etapa.codCarrinhoPercurso)
          .equals('Item', AppHelper.itemSequenceKey(etapa.item)),
    );
    final atual = rows.singleOrNull;
    if (atual == null) {
      throw AppError('[50092] Estágio do F6 ausente ou ambíguo.');
    }
    final contexto = PercursoSeparacao(etapa.codEmpresa, etapa.codOrigem);
    if (!confirmado && atual.situacao == 'SEPARADO') {
      conferirEstagio(atual, aberto: false);
      await CarrinhoRecoveryValidation.assertLatestStage(
        atual,
        situacao: 'SEPARADO',
      );
      await contexto.validarCarrinho(etapa.codCarrinho, const {
        'SEPARADO',
        'LIBERADO',
      });
    } else {
      conferirEstagio(atual);
      await contexto.validarEstagio(atual);
    }
    conferir(
      await RecuperacaoOperacaoCarrinho.consultarItens(etapa),
      aberto: atual.situacao == 'SEPARANDO',
    );
  }
}
