import 'package:get/get.dart';

import '../app/app_socket_config.dart';
import '../repository/expedicao_separacao_item/edicao_carrinho_separacao_repository.dart';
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
import '../repository/expedicao_separar/separar_repository.dart';
import 'cancelamento_service.dart';
import 'carrinho_recovery_validation.dart';
import 'percurso_separacao.dart';

/// Dados da confirmação original. Nenhuma referência à grade ou ao controlador.
class RecuperacaoOperacaoCarrinho {
  final ExpedicaoCarrinhoPercursoEstagioModel etapa;
  final int usuario;
  final String? versaoEdicao;
  final bool cancelamento;
  final List<ExpedicaoSeparacaoItemModel> itens;

  RecuperacaoOperacaoCarrinho({
    required this.etapa,
    required this.usuario,
    this.versaoEdicao,
    required this.cancelamento,
    required Iterable<ExpedicaoSeparacaoItemModel> confirmados,
  }) : itens = List.unmodifiable(confirmados) {
    if ((versaoEdicao != null &&
            !RegExp(r'^[0-9A-F]{64}$').hasMatch(versaoEdicao!)) ||
        etapa.origem != 'SE' ||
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
    final contexto = PercursoSeparacao(etapa.codEmpresa, etapa.codOrigem);
    // F7 ou F8 pode mudar as SP durante a queda. O servidor impede que uma
    // tentativa com versão vencida atinja o novo conjunto. Só dar a tentativa
    // sem recibo por superada se a versão for estável no mesmo estágio aberto.
    if (!exigirConfirmacao &&
        versaoEdicao != null &&
        historico.any(
          (e) =>
              e.codCarrinhoPercurso == etapa.codCarrinhoPercurso &&
              AppHelper.sameGridItem(e.item, etapa.item) &&
              e.situacao == 'SEPARANDO',
        )) {
      final edicao = EdicaoCarrinhoSeparacaoRepository.pendencia(
        Get.find<AppSocketConfig>(),
        etapa,
      );
      final versao = await edicao.consultarVersao();
      final atuais = await consultarItens(etapa);
      final (aberto, _) = _validar(
        historico,
        atuais,
        auditoria,
        permitirMovimentoSP: versao != versaoEdicao,
      );
      await contexto.validarEstagio(aberto);
      if (await edicao.consultarVersao() != versao) {
        _divergencia('Edição instável após atualização do carrinho');
      }
      return;
    }
    final registros = await consultarItens(etapa);
    final (atual, ultimo) = _validar(historico, registros, auditoria);
    if (atual.situacao == 'SEPARANDO') {
      if (exigirConfirmacao) {
        _divergencia('Estágio aberto após confirmação do servidor');
      }
      await contexto.validarEstagio(atual);
    } else if (!identical(atual, ultimo)) {
      final estados = switch ((ultimo.origem, ultimo.situacao)) {
        ('SE', 'SEPARANDO') => const {'EM SEPARACAO'},
        ('SE', 'SEPARADO') => await _cadastroSeparado(ultimo),
        ('SE', 'CANCELADA') => const {'LIBERADO'},
        ('CO', 'CONFERINDO') => const {'EM CONFERENCIA'},
        ('CO', 'CONFERIDO') => const {'CONFERIDO'},
        ('CO', 'CANCELADA') => const {'SEPARADO'},
        _ => _divergencia('Uso posterior incompatível'),
      };
      await contexto.validarCarrinho(etapa.codCarrinho, estados);
    } else {
      await contexto.validarCarrinho(
        etapa.codCarrinho,
        // A trigger de armazenagem CP libera o cadastro no mesmo commit.
        cancelamento || armazenagem ? const {'LIBERADO'} : const {'SEPARADO'},
      );
    }
  }

  Future<Set<String>> _cadastroSeparado(
    ExpedicaoCarrinhoPercursoEstagioModel uso,
  ) async {
    final doc = (await SepararRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', uso.codEmpresa)
          .equals('CodSepararEstoque', uso.codOrigem),
    )).singleOrNull;
    if (doc == null ||
        doc.codEmpresa != uso.codEmpresa ||
        doc.codSepararEstoque != uso.codOrigem ||
        doc.codOrigem <= 0 ||
        !const {'CP', 'OB'}.contains(doc.origem) ||
        !const {
          'SEPARANDO',
          'SEPARADO',
          'SEPARADO PARCIAL',
          'PENDENCIA ESTOQUE',
        }.contains(doc.situacao)) {
      _divergencia('Separação do uso posterior ausente ou incompatível');
    }
    final armazenado =
        doc.origem == 'CP' &&
        const {'SEPARADO', 'SEPARADO PARCIAL'}.contains(doc.situacao);
    return armazenado ? const {'LIBERADO'} : const {'SEPARADO'};
  }

  ExpedicaoCarrinhoPercursoEstagioModel validar(
    List<ExpedicaoCarrinhoPercursoEstagioModel> historico,
    List<ExpedicaoSeparacaoItemModel> registros,
    List<ExpedicaoCancelamentoModel> auditoria,
  ) {
    return _validar(historico, registros, auditoria).$1;
  }

  (ExpedicaoCarrinhoPercursoEstagioModel, ExpedicaoCarrinhoPercursoEstagioModel)
  _validar(
    List<ExpedicaoCarrinhoPercursoEstagioModel> historico,
    List<ExpedicaoSeparacaoItemModel> registros,
    List<ExpedicaoCancelamentoModel> auditoria, {
    bool permitirMovimentoSP = false,
  }) {
    final usos = historico.toList();
    final chaves = <(int, String)>{};
    for (final uso in usos) {
      if (uso.codEmpresa != etapa.codEmpresa ||
          uso.codCarrinho != etapa.codCarrinho ||
          uso.codOrigem <= 0 ||
          uso.codUsuarioInicio <= 0 ||
          uso.codCarrinhoPercurso <= 0 ||
          !chaves.add((
            uso.codCarrinhoPercurso,
            AppHelper.itemSequenceKey(uso.item),
          ))) {
        _divergencia('Histórico inválido ou duplicado');
      }
    }
    CarrinhoRecoveryValidation.ordenarHistorico(usos, apenasUltimo: true);
    bool original(ExpedicaoCarrinhoPercursoEstagioModel e) =>
        e.codEmpresa == etapa.codEmpresa &&
        e.codCarrinho == etapa.codCarrinho &&
        e.codCarrinhoPercurso == etapa.codCarrinhoPercurso &&
        AppHelper.sameGridItem(e.item, etapa.item);
    final atual = usos.where(original).singleOrNull;
    if (atual == null) _divergencia('Estágio original ausente');
    _validarCronologia(atual, usos);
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
      if (permitirMovimentoSP &&
          aberto &&
          encontrado == null &&
          i.situacao == 'SP') {
        continue;
      }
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
    if (permitirMovimentoSP && aberto) {
      persistidos.removeWhere(
        (_, i) =>
            i.situacao == 'SP' &&
            i.codProduto > 0 &&
            i.codSeparador > 0 &&
            i.sessionId.trim().isNotEmpty &&
            i.codUnidadeMedida.trim().isNotEmpty,
      );
    }
    if (persistidos.isNotEmpty) _divergencia('Itens inesperados');
    return (atual, usos.last);
  }

  // Apenas na releitura. O envio ainda exige que o estágio seja o último uso.
  void _validarCronologia(
    ExpedicaoCarrinhoPercursoEstagioModel original,
    List<ExpedicaoCarrinhoPercursoEstagioModel> usos,
  ) {
    DateTime instante(DateTime? dia, String? hora) {
      final valor = hora?.trim() ?? '';
      if (dia == null ||
          !RegExp(r'^([01]\d|2[0-3]):[0-5]\d:[0-5]\d$').hasMatch(valor)) {
        _divergencia('Data ou hora inválida no histórico');
      }
      final partes = valor.split(':').map(int.parse).toList();
      return DateTime.utc(
        dia.year,
        dia.month,
        dia.day,
        partes[0],
        partes[1],
        partes[2],
      );
    }

    final inicio = instante(original.dataInicio, original.horaInicio);
    final aberto = original.situacao == 'SEPARANDO';
    final fim = aberto
        ? inicio
        : instante(original.dataFinalizacao, original.horaFinalizacao);
    if (fim.isBefore(inicio)) _divergencia('Encerramento anterior ao início');
    var anterior = fim;
    for (final uso in usos) {
      if (identical(uso, original)) continue;
      final data = instante(uso.dataInicio, uso.horaInicio);
      if (data.isBefore(inicio)) continue;
      if (aberto || !data.isAfter(anterior)) {
        _divergencia('Uso simultâneo ou sobreposto');
      }
      anterior = data;
    }
  }
}
