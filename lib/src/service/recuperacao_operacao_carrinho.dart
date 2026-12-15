import '../app/app_error.dart';
import '../app/app_helper.dart';
import '../model/expedicao_cancelamento_model.dart';
import '../model/expedicao_carrinho_percurso_estagio_model.dart';
import '../model/expedicao_origem_model.dart';
import '../model/expedicao_separacao_item_model.dart';
import '../model/falta_estoque_quantidade.dart';
import '../model/pagination/query_builder.dart';
import '../repository/expedicao_carrinho_percurso/carrinho_percurso_estagio_repository.dart';
import '../repository/expedicao_separacao_item/separacao_item_repository.dart';
import 'cancelamento_service.dart';
import 'carrinho_recovery_validation.dart';
import 'percurso_separacao.dart';

/// Dados da confirmação original. Nenhuma referência à grade ou ao controlador.
class RecuperacaoOperacaoCarrinho {
  final ExpedicaoCarrinhoPercursoEstagioModel etapa;
  final int usuario;
  final bool cancelamento;
  final List<ExpedicaoSeparacaoItemModel> itens;

  RecuperacaoOperacaoCarrinho({
    required this.etapa,
    required this.usuario,
    required this.cancelamento,
    required Iterable<ExpedicaoSeparacaoItemModel> confirmados,
  }) : itens = List.unmodifiable(confirmados) {
    if (etapa.origem != 'SE' ||
        etapa.situacao != 'SEPARANDO' ||
        usuario <= 0 ||
        (!cancelamento && itens.isEmpty)) {
      _divergencia('Confirmação inválida');
    }
    _indexar(itens);
  }

  Never _divergencia(String causa) => throw AppError(
    '[50092] $causa no carrinho ${etapa.codCarrinho}, percurso '
    '${etapa.codCarrinhoPercurso}/${etapa.item}. Confira o estágio original antes de continuar.',
  );

  String _quantidade(ExpedicaoSeparacaoItemModel item) =>
      FaltaEstoqueQuantidade.quantidadeItem(
        item.quantidadeOriginal,
        item.quantidade,
      );

  Map<String, ExpedicaoSeparacaoItemModel> _indexar(
    Iterable<ExpedicaoSeparacaoItemModel> linhas,
  ) {
    final mapa = <String, ExpedicaoSeparacaoItemModel>{};
    for (final i in linhas) {
      final chave = AppHelper.itemSequenceKey(i.item);
      if (i.codEmpresa != etapa.codEmpresa ||
          i.codSepararEstoque != etapa.codOrigem ||
          i.codCarrinhoPercurso != etapa.codCarrinhoPercurso ||
          !AppHelper.sameGridItem(i.itemCarrinhoPercurso, etapa.item) ||
          !RegExp(r'^\d{5}$').hasMatch(chave) ||
          chave == '00000' ||
          (i.situacao != 'CA' && _quantidade(i).isEmpty) ||
          !const {'SP', 'FN', 'QE', 'CA'}.contains(i.situacao) ||
          mapa.containsKey(chave)) {
        _divergencia('Item duplicado ou incompatível');
      }
      mapa[chave] = i;
    }
    return mapa;
  }

  static Future<List<ExpedicaoSeparacaoItemModel>> consultarItens(
    ExpedicaoCarrinhoPercursoEstagioModel etapa,
  ) => SeparacaoItemRepository().select(
    QueryBuilder()
        .equals('CodEmpresa', etapa.codEmpresa)
        .equals('CodSepararEstoque', etapa.codOrigem)
        .equals('CodCarrinhoPercurso', etapa.codCarrinhoPercurso)
        .equals('ItemCarrinhoPercurso', AppHelper.itemSequenceKey(etapa.item))
        .allRows(),
  );

  Future<void> conferir({
    bool exigirConfirmacao = false,
    bool armazenagem = false,
  }) async {
    final registros = await consultarItens(etapa);
    final auditoria = cancelamento
        ? await CancelamentoService().selectOrigem(
            codEmpresa: etapa.codEmpresa,
            origem: ExpedicaoOrigemModel.carrinhoPercurso,
            codOrigem: etapa.codCarrinhoPercurso,
            itemOrigem: AppHelper.itemSequenceKey(etapa.item),
          )
        : <ExpedicaoCancelamentoModel>[];
    final historico = await CarrinhoPercursoEstagioRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', etapa.codEmpresa)
          .equals('CodCarrinho', etapa.codCarrinho)
          .allRows(orderField: 'CodCarrinhoPercurso', thenBy: ['Item']),
    );
    final atual = validar(historico, registros, auditoria);
    final contexto = PercursoSeparacao(etapa.codEmpresa, etapa.codOrigem);
    if (atual.situacao == 'SEPARANDO') {
      if (exigirConfirmacao) {
        _divergencia('Estágio aberto após confirmação do servidor');
      }
      await contexto.validarEstagio(atual);
    } else {
      await contexto.validarCarrinho(
        etapa.codCarrinho,
        // A trigger de armazenagem CP libera o cadastro no mesmo commit.
        cancelamento || armazenagem ? const {'LIBERADO'} : const {'SEPARADO'},
      );
    }
  }

  ExpedicaoCarrinhoPercursoEstagioModel validar(
    List<ExpedicaoCarrinhoPercursoEstagioModel> historico,
    List<ExpedicaoSeparacaoItemModel> registros,
    List<ExpedicaoCancelamentoModel> auditoria,
  ) {
    final usos = historico.toList();
    CarrinhoRecoveryValidation.ordenarHistorico(usos, apenasUltimo: true);
    bool original(ExpedicaoCarrinhoPercursoEstagioModel e) =>
        e.codEmpresa == etapa.codEmpresa &&
        e.codCarrinho == etapa.codCarrinho &&
        e.codCarrinhoPercurso == etapa.codCarrinhoPercurso &&
        AppHelper.sameGridItem(e.item, etapa.item);
    if (usos.where(original).length != 1 || !original(usos.last)) {
      _divergencia('Histórico ausente, duplicado ou com uso posterior');
    }
    final atual = usos.last;
    final aberto = atual.situacao == 'SEPARANDO';
    if (atual.origem != 'SE' ||
        atual.codOrigem != etapa.codOrigem ||
        atual.codPercursoEstagio != etapa.codPercursoEstagio ||
        atual.codUsuarioInicio != etapa.codUsuarioInicio ||
        atual.dataInicio != etapa.dataInicio ||
        atual.horaInicio != etapa.horaInicio ||
        (aberto &&
            (atual.codUsuarioFinalizacao != null ||
                atual.dataFinalizacao != null ||
                atual.horaFinalizacao != null)) ||
        (!aberto &&
            (atual.situacao != (cancelamento ? 'CANCELADA' : 'SEPARADO') ||
                atual.codUsuarioFinalizacao != usuario))) {
      _divergencia('Vínculo, situação ou autor divergente');
    }
    if (cancelamento && !aberto) {
      if (auditoria.length != 1) {
        _divergencia('Auditoria CP ausente ou duplicada');
      }
      final a = auditoria.single;
      if (a.codEmpresa != etapa.codEmpresa ||
          a.origem != ExpedicaoOrigemModel.carrinhoPercurso ||
          a.codOrigem != etapa.codCarrinhoPercurso ||
          !AppHelper.sameGridItem(a.itemOrigem, etapa.item) ||
          a.codUsuarioCancelamento != usuario ||
          a.codMotivoCancelamento != 1 ||
          a.codCancelamento <= 0) {
        _divergencia('Auditoria CP divergente');
      }
    } else if (auditoria.isNotEmpty) {
      _divergencia('Auditoria inesperada');
    }

    final persistidos = _indexar(registros);
    // O F12 confirma somente os ativos. No cancelamento a foto inclui os CA anteriores.
    if (!cancelamento) persistidos.removeWhere((_, i) => i.situacao == 'CA');
    for (final i in itens) {
      if (!aberto && cancelamento && i.situacao == 'QE') continue;
      final encontrado = persistidos.remove(AppHelper.itemSequenceKey(i.item));
      final esperado = switch ((aberto, cancelamento, i.situacao)) {
        (true, _, _) => i.situacao,
        (_, true, _) => 'CA',
        (_, _, 'QE') => 'QE',
        _ => 'FN',
      };
      if (encontrado == null ||
          encontrado.situacao != esperado ||
          encontrado.codProduto != i.codProduto ||
          encontrado.codSeparador != i.codSeparador ||
          encontrado.codUnidadeMedida != i.codUnidadeMedida ||
          _quantidade(encontrado) != _quantidade(i)) {
        _divergencia('Item ${i.item} ausente ou divergente');
      }
    }
    if (persistidos.isNotEmpty) _divergencia('Itens inesperados');
    return atual;
  }
}
