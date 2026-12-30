import 'package:flutter/foundation.dart' show mapEquals;
import 'package:get/get.dart';

import '../app/app_socket_config.dart';
import '../repository/expedicao_separacao_item/operacao_carrinho_se.dart';
import '../repository/expedicao_separacao_item/edicao_carrinho_separacao_repository.dart';
import '../app/app_error.dart';
import '../app/app_helper.dart';
import '../model/expedicao_cancelamento_model.dart';
import '../model/expedicao_carrinho_percurso_estagio_model.dart';
import '../model/expedicao_origem_model.dart';
import '../model/expedicao_separacao_item_model.dart';
import '../model/falta_estoque_quantidade.dart';
import '../model/pagination/query_builder.dart';
import '../repository/expedicao_carrinho_percurso/carrinho_percurso_estagio_consulta_repository.dart';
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
  // Ausente apenas em pendências gravadas antes da V29.
  final String? operacao;
  final bool impedidaPersistida;
  late final OperacaoCarrinhoSE? tentativa;
  final List<ExpedicaoSeparacaoItemModel> itens;

  RecuperacaoOperacaoCarrinho({
    required this.etapa,
    required this.usuario,
    this.versaoEdicao,
    this.operacao,
    this.impedidaPersistida = false,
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
    if (operacao != null && versaoEdicao == null) {
      _divergencia('Operação sem versão');
    }
    tentativa = operacao == null
        ? null
        : OperacaoCarrinhoSE(
            cancelamento
                ? 'separacao.carrinho.cancelar'
                : 'separacao.carrinho.salvar',
            {
              'CodEmpresa': etapa.codEmpresa,
              'CodSepararEstoque': etapa.codOrigem,
              'CodCarrinhoPercurso': etapa.codCarrinhoPercurso,
              'CodCarrinho': etapa.codCarrinho,
              'ItemCarrinhoPercurso': AppHelper.itemSequenceKey(etapa.item),
              'CodUsuario': usuario,
              'Operacao': operacao!,
            },
          );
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

  Future<List<ExpedicaoCancelamentoModel>> _lerAuditoriaCP() =>
      CancelamentoService().selectOrigem(
        codEmpresa: etapa.codEmpresa,
        origem: ExpedicaoOrigemModel.carrinhoPercurso,
        codOrigem: etapa.codCarrinhoPercurso,
        itemOrigem: AppHelper.itemSequenceKey(etapa.item),
      );

  bool _mesmaOrigem(ExpedicaoCarrinhoPercursoEstagioModel atual) =>
      atual.origem == 'SE' &&
      atual.codOrigem == etapa.codOrigem &&
      atual.codPercursoEstagio == etapa.codPercursoEstagio &&
      atual.codUsuarioInicio == etapa.codUsuarioInicio &&
      atual.dataInicio == etapa.dataInicio &&
      atual.horaInicio == etapa.horaInicio;

  /// O ERP pode preservar SP e FN. A situação do cadastro físico já pode
  /// refletir outro uso e não serve de prova do cancelamento original.
  Future<void> conferirCancelamentoERP({
    required bool aplicada,
    required ExpedicaoCancelamentoModel auditoria,
  }) async {
    final original = (await CarrinhoPercursoEstagioRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', etapa.codEmpresa)
          .equals('CodCarrinhoPercurso', etapa.codCarrinhoPercurso)
          .equals('Item', AppHelper.itemSequenceKey(etapa.item)),
      exigirDatasCancelamento: true,
    )).singleOrNull;
    if (operacao == null ||
        original == null ||
        original.codEmpresa != etapa.codEmpresa ||
        original.codCarrinhoPercurso != etapa.codCarrinhoPercurso ||
        !AppHelper.sameGridItem(original.item, etapa.item) ||
        original.codCarrinho != etapa.codCarrinho ||
        !_mesmaOrigem(original) ||
        original.situacao != 'CANCELADA' ||
        original.codUsuarioInicio <= 0 ||
        (original.codUsuarioFinalizacao ?? 0) <= 0) {
      _divergencia('Estágio do cancelamento pelo ERP incompatível');
    }
    // Mesmo um UUID impedido exige prova do encerramento do estágio original.
    final (_, fim) = _periodo(original);
    final limite = _instante(
      auditoria.dataCancelamento,
      auditoria.horaCancelamento,
    );
    if (fim.isAfter(limite)) {
      _divergencia('Estágio encerrado após o cancelamento da separação');
    }
    if (!aplicada) return;
    if (cancelamento) {
      final linhas = await consultarItens(etapa);
      validar([original], linhas, await _lerAuditoriaCP());
      _exigirMesmasLeituras(linhas, _indexar(await consultarItens(etapa)));
      return;
    }
    final repo = EdicaoCarrinhoSeparacaoRepository.pendencia(
      Get.find<AppSocketConfig>(),
      etapa,
    );
    if (!await repo.reaberto(usuario, versaoEdicao!)) {
      _divergencia(
        'Salvamento sem prova de reabertura anterior ao cancelamento',
      );
    }
  }

  Future<void> conferir({
    bool exigirConfirmacao = false,
    bool armazenagem = false,
    bool impedida = false,
    Future<({bool fechado, bool armazenagem})> Function()? relerDocumento,
  }) async {
    final socket = Get.find<AppSocketConfig>();
    final revisao = socket.recovery.revision;
    final servidor = socket.servidor;
    final edicao = versaoEdicao == null
        ? null
        : EdicaoCarrinhoSeparacaoRepository.pendencia(socket, etapa);
    final prova = operacao == null
        ? null
        : await edicao!.consultarVersao(recuperacao: true);
    final documento = await relerDocumento?.call();
    await _conferir(
      edicao,
      exigirConfirmacao: exigirConfirmacao || documento?.fechado == true,
      armazenagem: documento?.armazenagem ?? armazenagem,
      confirmado: exigirConfirmacao,
      impedida: impedida,
    );
    if (prova != null &&
        (await edicao!.consultarVersao(recuperacao: true) != prova ||
            socket.servidor != servidor ||
            socket.documentoCanceladoSE(etapa.codEmpresa, etapa.codOrigem) ||
            socket.recovery.revision != revisao)) {
      _divergencia('A separação mudou durante a recuperação');
    }
  }

  Future<void> _conferir(
    EdicaoCarrinhoSeparacaoRepository? edicao, {
    required bool exigirConfirmacao,
    required bool armazenagem,
    required bool confirmado,
    required bool impedida,
  }) async {
    Future<List<ExpedicaoCarrinhoPercursoEstagioModel>> lerHistorico() =>
        CarrinhoPercursoEstagioRepository().select(
          QueryBuilder()
              .equals('CodEmpresa', etapa.codEmpresa)
              .equals('CodCarrinho', etapa.codCarrinho)
              .allRows(orderField: 'CodCarrinhoPercurso', thenBy: ['Item']),
        );
    final historico = await lerHistorico();
    final original = historico
        .where(
          (e) =>
              e.codCarrinhoPercurso == etapa.codCarrinhoPercurso &&
              AppHelper.sameGridItem(e.item, etapa.item),
        )
        .singleOrNull;
    if (original == null) _divergencia('Estágio original ausente ou duplicado');
    final aberto = original.situacao == 'SEPARANDO';
    if ((impedida && (operacao == null || confirmado)) ||
        (operacao != null && !confirmado && !impedida)) {
      _divergencia('Resolução incompatível com a tentativa');
    }
    final contexto = PercursoSeparacao(etapa.codEmpresa, etapa.codOrigem);
    // O F6 registra a versão exata que foi salva. A prova do ciclo anterior
    // não substitui a conferência do vínculo, do cadastro e do ciclo atual.
    final reaberto =
        !cancelamento &&
        edicao != null &&
        await edicao.reaberto(usuario, versaoEdicao!);
    final remoto =
        !aberto &&
        !confirmado &&
        edicao != null &&
        (impedida || original.codUsuarioFinalizacao != usuario) &&
        !reaberto;
    final conferirCP = operacao != null || cancelamento || remoto || reaberto;
    final auditoria = conferirCP
        ? await _lerAuditoriaCP()
        : <ExpedicaoCancelamentoModel>[];
    if (aberto && edicao != null && (!exigirConfirmacao || reaberto)) {
      final versao = await edicao.consultarVersao();
      if (reaberto && versao == versaoEdicao) {
        _divergencia('Ciclo de edição não avançou');
      }
      final atuais = await consultarItens(etapa);
      final (atual, _) = _validar(
        historico,
        atuais,
        auditoria,
        permitirMovimentoSP: versao != versaoEdicao,
        impedida: impedida,
        reaberto: reaberto,
      );
      await contexto.validarEstagio(atual);
      if (operacao != null) {
        _exigirMesmasLeituras(atuais, _indexar(await consultarItens(etapa)));
      }
      if (await edicao.consultarVersao() != versao) {
        _divergencia('Edição instável após atualização do carrinho');
      }
      return;
    }
    final registros = await consultarItens(etapa);
    final (atual, ultimo) = _validar(
      historico,
      registros,
      auditoria,
      remoto: remoto,
      impedida: impedida,
      reaberto: reaberto,
    );
    if (atual.situacao == 'SEPARANDO') {
      if (exigirConfirmacao) {
        _divergencia('Estágio aberto após confirmação do servidor');
      }
      await contexto.validarEstagio(atual);
      return;
    }
    Future<(String, int?)?> validarCadastro() async {
      (String, int?)? vinculo;
      if (!identical(atual, ultimo)) {
        final estados = switch ((ultimo.origem, ultimo.situacao)) {
          ('SE', 'SEPARANDO') => const {'EM SEPARACAO'},
          ('SE', 'SEPARADO') => await _cadastroSeparado(ultimo),
          ('SE', 'CANCELADA') => const {'LIBERADO'},
          ('CO', 'CONFERINDO') => const {'EM CONFERENCIA'},
          ('CO', 'CONFERIDO') => const {'CONFERIDO'},
          ('CO', 'AGRUPADO') => const {'LIBERADO'},
          ('CO', 'CANCELADA') => const {'SEPARADO'},
          _ => _divergencia('Uso posterior incompatível'),
        };
        if (ultimo.origem == 'CO' &&
            const {'CONFERIDO', 'AGRUPADO'}.contains(ultimo.situacao)) {
          vinculo = await _vinculoCO(ultimo);
        }
        await contexto.validarCarrinho(etapa.codCarrinho, estados);
      } else {
        await contexto.validarCarrinho(
          etapa.codCarrinho,
          // A trigger de armazenagem CP libera o cadastro no mesmo commit.
          atual.situacao == 'CANCELADA' || armazenagem
              ? const {'LIBERADO'}
              : const {'SEPARADO'},
        );
      }
      return vinculo;
    }

    final vinculo = await validarCadastro();
    if (operacao != null || remoto || reaberto || vinculo != null) {
      final segunda = _indexar(await consultarItens(etapa));
      final cp = conferirCP ? await _lerAuditoriaCP() : auditoria;
      final usos = await lerHistorico();
      final (fim, uso) = _validar(
        usos,
        segunda.values.toList(),
        cp,
        remoto: remoto,
        impedida: impedida,
        reaberto: reaberto,
      );
      _exigirMesmasLeituras(registros, segunda);
      if (cp.length != auditoria.length ||
          (cp.isNotEmpty &&
              !mapEquals(cp.single.toJson(), auditoria.single.toJson())) ||
          !mapEquals(atual.toJson(), fim.toJson()) ||
          !mapEquals(ultimo.toJson(), uso.toJson())) {
        _divergencia('Encerramento instável');
      }
      if (await validarCadastro() != vinculo) {
        _divergencia('Agrupamento alterado durante a revisão');
      }
    }
  }

  void _exigirMesmasLeituras(
    List<ExpedicaoSeparacaoItemModel> primeira,
    Map<String, ExpedicaoSeparacaoItemModel> segunda,
  ) {
    if (segunda.length != primeira.length ||
        primeira.any((i) {
          final outro = segunda[AppHelper.itemSequenceKey(i.item)];
          return outro == null || !i.mesmaLeitura(outro);
        })) {
      _divergencia('Leituras alteradas durante a revisão');
    }
  }

  Future<(String, int?)> _vinculoCO(
    ExpedicaoCarrinhoPercursoEstagioModel uso,
  ) async {
    final linha = (await CarrinhoPercursoEstagioConsultaRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', uso.codEmpresa)
          .equals('CodCarrinhoPercurso', uso.codCarrinhoPercurso)
          .equals('Item', AppHelper.itemSequenceKey(uso.item))
          .equals('Origem', 'CO')
          .equals('CodOrigem', uso.codOrigem)
          .equals('CodCarrinho', uso.codCarrinho),
    )).singleOrNull;
    if (linha == null ||
        linha.codEmpresa != uso.codEmpresa ||
        linha.codCarrinhoPercurso != uso.codCarrinhoPercurso ||
        !AppHelper.sameGridItem(linha.item, uso.item) ||
        linha.codPercursoEstagio != uso.codPercursoEstagio ||
        linha.codCarrinho != uso.codCarrinho ||
        linha.origem != 'CO' ||
        linha.codOrigem != uso.codOrigem ||
        linha.situacao != uso.situacao ||
        linha.codUsuarioInicio != uso.codUsuarioInicio ||
        linha.dataInicio != uso.dataInicio ||
        linha.horaInicio != uso.horaInicio ||
        linha.dataFinalizacao == null ||
        linha.dataFinalizacao != uso.dataFinalizacao ||
        linha.horaFinalizacao != uso.horaFinalizacao ||
        linha.codUsuarioFinalizacao != uso.codUsuarioFinalizacao ||
        linha.ativo != 'S' ||
        !linha.vinculoCOValido ||
        !const {'S', 'N'}.contains(linha.carrinhoAgrupador)) {
      _divergencia('Vínculo da conferência ausente ou inválido');
    }
    final destino = linha.codCarrinhoAgrupador;
    if (uso.situacao == 'AGRUPADO'
        ? linha.carrinhoAgrupador != 'N' ||
              (destino ?? 0) <= 0 ||
              destino == uso.codCarrinho
        : destino != null) {
      _divergencia('Destino do agrupamento incompatível');
    }
    return (linha.carrinhoAgrupador, destino);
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
    bool remoto = false,
    bool impedida = false,
    bool reaberto = false,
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
    final outroCiclo = remoto || reaberto;
    final cancelado = atual.situacao == 'CANCELADA';
    if (outroCiclo &&
        !aberto &&
        (!const {'SEPARADO', 'CANCELADA'}.contains(atual.situacao) ||
            (atual.codUsuarioFinalizacao ?? 0) <= 0 ||
            (remoto && !impedida && atual.codUsuarioFinalizacao == usuario))) {
      _divergencia('Encerramento remoto sem autor ou situação válida');
    }
    if (!_mesmaOrigem(atual) ||
        (aberto &&
            (atual.codUsuarioFinalizacao != null ||
                atual.dataFinalizacao != null ||
                atual.horaFinalizacao != null)) ||
        (!aberto &&
            !outroCiclo &&
            (atual.situacao != (cancelamento ? 'CANCELADA' : 'SEPARADO') ||
                atual.codUsuarioFinalizacao != usuario))) {
      _divergencia('Vínculo, situação ou autor divergente');
    }
    if (cancelado) {
      if (auditoria.length != 1) {
        _divergencia('Auditoria CP ausente ou duplicada');
      }
      final a = auditoria.single;
      if (a.codEmpresa != etapa.codEmpresa ||
          a.origem != ExpedicaoOrigemModel.carrinhoPercurso ||
          a.codOrigem != etapa.codCarrinhoPercurso ||
          !AppHelper.sameGridItem(a.itemOrigem, etapa.item) ||
          a.codUsuarioCancelamento != atual.codUsuarioFinalizacao ||
          ((outroCiclo || operacao != null) &&
              (a.dataCancelamento != atual.dataFinalizacao ||
                  a.horaCancelamento.trim() !=
                      atual.horaFinalizacao?.trim())) ||
          a.codMotivoCancelamento != 1 ||
          a.codCancelamento <= 0) {
        _divergencia('Auditoria CP divergente');
      }
    } else if (auditoria.isNotEmpty) {
      _divergencia('Auditoria inesperada');
    }

    final persistidos = _indexar(registros);
    final aceitarQE = impedida && (remoto || permitirMovimentoSP);
    if (operacao != null) _validarMarcas(registros);
    if (outroCiclo) {
      final permitidos = aberto
          ? const {'CA', 'SP', 'QE'}
          : cancelado
          ? const {'CA'}
          : const {'CA', 'FN', 'QE'};
      if (registros.any(
            (i) =>
                !permitidos.contains(i.situacao) ||
                (i.situacao != 'CA' &&
                    (i.codProduto <= 0 ||
                        i.codSeparador <= 0 ||
                        i.codUnidadeMedida.trim().isEmpty ||
                        (i.situacao != 'QE' && i.sessionId.trim().isEmpty))),
          ) ||
          (!aberto &&
              !cancelado &&
              !registros.any((i) => i.situacao != 'CA'))) {
        _divergencia('Leituras incompatíveis com o ciclo atual');
      }
      if (reaberto) return (atual, usos.last);
    }
    // O F12 confirma somente os ativos. No cancelamento a foto inclui os CA anteriores.
    if (!cancelamento && !remoto) {
      persistidos.removeWhere((_, i) => i.situacao == 'CA');
    }
    for (final i in itens) {
      if (cancelado && i.situacao == 'QE') {
        if (persistidos.containsKey(AppHelper.itemSequenceKey(i.item))) {
          _divergencia('Quebra cancelada ainda presente');
        }
        continue;
      }
      final encontrado = persistidos.remove(AppHelper.itemSequenceKey(i.item));
      if (aceitarQE && i.situacao == 'QE') {
        if (encontrado != null &&
            (encontrado.situacao != 'QE' ||
                encontrado.codProduto != i.codProduto ||
                encontrado.codUnidadeMedida != i.codUnidadeMedida)) {
          _divergencia('Identidade da marca de falta alterada');
        }
        continue;
      }
      if (((permitirMovimentoSP && aberto) || remoto) &&
          encontrado == null &&
          i.situacao == 'SP') {
        continue;
      }
      final esperado = switch ((aberto, cancelado, i.situacao)) {
        (true, _, _) => i.situacao,
        (_, true, _) || (_, _, 'CA') => 'CA',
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
    if (aceitarQE) persistidos.removeWhere((_, i) => i.situacao == 'QE');
    if (remoto) {
      persistidos.removeWhere(
        (_, i) => i.situacao == 'CA' || i.situacao == 'FN',
      );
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

  // A prova do servidor também cobre a remoção da última marca. Para QEs
  // do mesmo produto, a identidade da demanda é a linha, não o produto.
  void _validarMarcas(List<ExpedicaoSeparacaoItemModel> itens) {
    final linhas = <String>{};
    final produtos = <(int, String), bool>{};
    for (final i in itens.where((i) => i.situacao == 'QE')) {
      final linha = i.itemSolicitadoQE;
      final produto = (i.codProduto, i.codUnidadeMedida);
      if (i.codProduto <= 0 ||
          i.codSeparador <= 0 ||
          i.codUnidadeMedida.trim().isEmpty ||
          (linha != null &&
              (!RegExp(r'^(?!00000)\d{5}$').hasMatch(linha) ||
                  !linhas.add(linha))) ||
          (produtos.containsKey(produto) &&
              (produtos[produto] != true || linha == null))) {
        _divergencia('Marca de falta sem vínculo inequívoco');
      }
      produtos[produto] = linha != null;
    }
  }

  DateTime _instante(DateTime? dia, String? hora) {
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

  (DateTime, DateTime) _periodo(
    ExpedicaoCarrinhoPercursoEstagioModel original,
  ) {
    final inicio = _instante(original.dataInicio, original.horaInicio);
    final fim = original.situacao == 'SEPARANDO'
        ? inicio
        : _instante(original.dataFinalizacao, original.horaFinalizacao);
    if (fim.isBefore(inicio)) _divergencia('Encerramento anterior ao início');
    return (inicio, fim);
  }

  // Apenas na releitura. O envio ainda exige que o estágio seja o último uso.
  void _validarCronologia(
    ExpedicaoCarrinhoPercursoEstagioModel original,
    List<ExpedicaoCarrinhoPercursoEstagioModel> usos,
  ) {
    final (inicio, fim) = _periodo(original);
    final aberto = original.situacao == 'SEPARANDO';
    var anterior = fim;
    var precedente = original;
    for (final uso in usos) {
      if (identical(uso, original)) continue;
      final data = _instante(uso.dataInicio, uso.horaInicio);
      if (data.isBefore(inicio)) continue;
      final mesmoPercurso =
          uso.codCarrinhoPercurso == original.codCarrinhoPercurso;
      if (data == inicio &&
          mesmoPercurso &&
          int.parse(uso.item) < int.parse(original.item)) {
        if (_instante(uso.dataFinalizacao, uso.horaFinalizacao) != inicio) {
          _divergencia('Encerramento incompatível com o desempate');
        }
        continue;
      }
      final desempate =
          data == anterior &&
          uso.codCarrinhoPercurso == precedente.codCarrinhoPercurso &&
          int.parse(uso.item) > int.parse(precedente.item);
      if (aberto ||
          data.isBefore(anterior) ||
          (data == anterior && !desempate)) {
        _divergencia('Uso simultâneo ou sobreposto');
      }
      precedente = uso;
      anterior = data;
      if (!identical(uso, usos.last)) {
        anterior = _instante(uso.dataFinalizacao, uso.horaFinalizacao);
        if (anterior.isBefore(data)) {
          _divergencia('Uso posterior inválido');
        }
      }
    }
  }
}
