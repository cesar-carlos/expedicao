import '../../app/bloqueios_f11.dart';
import '../../service/pendencia_exclusao_qe.dart';
import '../../model/falta_estoque_quantidade.dart';
import '../separarado_carrinhos/grid/separarado_carrinho_grid_controller.dart';
import '../../app/bloqueio_cancelamento_se.dart';
import 'supervisao_recuperacao_dialog.dart';
import 'previa_recuperacao_dialog.dart';
import 'revisao_recuperacao_dialog.dart';
import '../../service/pendencia_recuperacao.dart';
import '../../service/pendencia_leitura.dart';
import '../../repository/expedicao_separar/finalizacao_separacao_repository.dart';
import '../../model/expedicao_carrinho_percurso_estagio_model.dart';

import 'package:app_expedicao/src/app/app_helper.dart';

import '../../service/socket_mutation_action.dart';

import 'package:app_expedicao/src/service/carrinho_recovery_validation.dart';
import 'package:app_expedicao/src/repository/expedicao_cancelamento/cancelamento_carrinho_event_repository.dart';

import 'dart:async';
import 'dart:io';

import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/app/app_error.dart';

import 'package:get/get.dart';
import 'package:uuid/uuid.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:app_expedicao/src/app/app_encerrar.dart';
import 'package:app_expedicao/src/routes/app_router.dart';
import 'package:app_expedicao/src/model/expedicao_separar_model.dart';
import 'package:app_expedicao/src/service/percurso_separacao.dart';
import 'package:app_expedicao/src/model/repository_event_listener_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_situacao_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_item_consulta_model.dart';
import 'package:app_expedicao/src/pages/common/carrinho_dialog/carrinho_dialog_view.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/pages/common/confirmation_dialog/confirmation_dialog_view.dart';
import 'package:app_expedicao/src/pages/separarado_carrinhos/separarado_carrinhos_controller.dart';
import 'package:app_expedicao/src/pages/common/observacao_dialog/model/observacao_dialog_view_model.dart';
import 'package:app_expedicao/src/repository/expedicao_separar_item/separar_item_event_repository.dart';
import 'package:app_expedicao/src/pages/common/Identificacao_dialog/identificacao_dialog_view.dart';
import 'package:app_expedicao/src/pages/common/widget/loading_process_dialog_generic_widget.dart';
import 'package:app_expedicao/src/pages/common/observacao_dialog/observacao_dialog_view.dart';
import 'package:app_expedicao/src/repository/expedicao_separar/separar_event_repository.dart';
import 'package:app_expedicao/src/service/carrinho_percurso_estagio_adicionar_service.dart';
import 'package:app_expedicao/src/pages/common/message_dialog/message_dialog_view.dart';
import 'package:app_expedicao/src/pages/separar/grid/separar_grid_controller.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_consulta_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_consulta_model.dart';
import 'package:app_expedicao/src/service/separar_consultas_services.dart';
import 'package:app_expedicao/src/service/separar_finalizar_service.dart';
import 'package:app_expedicao/src/service/pendencia_carrinho.dart';
import 'package:app_expedicao/src/service/pendencia_lote_separacao.dart';

import 'package:app_expedicao/src/repository/expedicao_separacao_item/edicao_carrinho_separacao_repository.dart';
import 'package:app_expedicao/src/service/estagios_separacao.dart';

import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_model.dart';
import 'package:app_expedicao/src/model/expedicao_situacao_model.dart';
import 'package:app_expedicao/src/service/separacao_carrinho_validacao.dart';
import 'package:app_expedicao/src/service/separar_services.dart';
import 'package:app_expedicao/src/app/app_socket_listen_log.dart';
import 'package:app_expedicao/src/app/app_setor_log.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';

class SepararController extends GetxController {
  final Directory? diretorioPendencias;
  SepararController({this.diretorioPendencias});
  int? _carrinhoEmAbertura;

  late String _expedicaoSituacao;
  late SepararGridController _separarGridController;
  late SepararConsultaServices _separarConsultaServices;
  late SeparadoCarrinhosController _separarCarrinhosController;

  final List<RepositoryEventListenerModel> _pageListerner = [];
  late ExpedicaoSepararConsultaModel _separarConsulta;
  late ProcessoExecutavelModel _processoExecutavel;
  late FocusNode formFocusNode;

  ExpedicaoCarrinhoPercursoModel? _carrinhoPercurso;

  ExpedicaoSepararConsultaModel get separarConsulta => _separarConsulta;

  int? get codSetorEstoque => _processoExecutavel.codSetorEstoque;

  String get expedicaoSituacaoModel => _expedicaoSituacao;

  bool get iniciada => _carrinhoPercurso != null;

  bool get cancelada => _expedicaoSituacao == ExpedicaoSituacaoModel.cancelada;

  BloqueioCancelamentoSE? _monitor;
  BloqueiosF11? get _restricoes => _protecaoF11.value;
  PendenciaRecuperacao? _recuperacao;
  void retomarRevisaoAdiada() {
    final registro = _recuperacao;
    if (registro != null && registro.arquivo.revisaoAdiada.existsSync()) {
      registro.agendar();
    }
  }
  final _protecaoF11 = Rxn<BloqueiosF11>();
  bool restritoF11(int carrinho) =>
      _protecaoF11.value?.restrito(carrinho) ?? false;

  void _publicarRestricoes() {
    if (isClosed) return;
    _protecaoF11.refresh();
    update();
  }

  Future<void> consultarF11({int? carrinho}) async {
    final regras = _restricoes;
    if (regras == null || cancelada) return;
    try {
      await regras.consultar();
    } catch (erro) {
      AppSocketListenLog.error('F11.bloqueios', erro);
      if (carrinho != null) rethrow;
    } finally {
      _publicarRestricoes();
    }
    if (carrinho != null && regras.restrito(carrinho)) {
      throw AppError('Carrinho com sobra pendente. Conclua a revisão física pelo F11.');
    }
  }
  int get revisaoERP => _monitor?.revisao ?? 0;
  bool get temporario => !cancelada && _monitor?.temporario == true;
  bool get bloqueada =>
      !ExpedicaoSituacaoModel.permiteEdicaoSE(_expedicaoSituacao) ||
      _monitor?.bloqueado == true;
  bool get bloqueiaCarrinho => bloqueada || _expedicaoSituacao != 'SEPARANDO';
  String? get avisoERP {
    if (temporario) return _monitor?.aviso;
    if (!cancelada && bloqueada) return '$_expedicaoSituacao. Apenas consulta.';
    return null;
  }

  void Function()? get tentarNovamente =>
      !cancelada && (_monitor?.erro == true || (!temporario && bloqueada))
      ? _monitor?.consultar
      : null;

  String get expedicaoSituacaoDisplay {
    if (cancelada) return 'Separação cancelada. Apenas consulta.';
    return avisoERP ?? _expedicaoSituacao;
  }

  void aplicarSituacao(String situacao) {
    if (situacao.isEmpty ||
        ExpedicaoSituacaoModel.retrocedeSeparacao(
          _expedicaoSituacao,
          situacao,
        )) {
      return;
    }
    if (situacao != ExpedicaoSituacaoModel.cancelada) {
      _monitor?.restringir(situacao);
    }
    if (_monitor?.bloqueado == true &&
        ExpedicaoSituacaoModel.permiteEdicaoSE(situacao) &&
        !ExpedicaoSituacaoModel.permiteEdicaoSE(_expedicaoSituacao)) {
      _separarConsulta.situacao = _expedicaoSituacao;
      Get.find<ExpedicaoSepararConsultaModel>().situacao = _expedicaoSituacao;
      return;
    }
    if (ExpedicaoSituacaoModel.encerrada(situacao) || situacao == 'CONFERIDO') {
      _carrinhoPercurso = null;
    }
    if (_expedicaoSituacao == situacao &&
        _separarConsulta.situacao == situacao) {
      AppSocketListenLog.applied(
        origem: 'SepararController',
        situacao: situacao,
        extra: 'sem mudanca',
      );
      return;
    }

    _expedicaoSituacao = situacao;
    _separarConsulta.situacao = situacao;
    // F5 e as releituras podem substituir a cópia local do cabeçalho.
    final compartilhado = Get.find<ExpedicaoSepararConsultaModel>();
    if (compartilhado.codEmpresa == _separarConsulta.codEmpresa &&
        compartilhado.codSepararEstoque == _separarConsulta.codSepararEstoque) {
      compartilhado.situacao = situacao;
    }
    if (cancelada) _bloquearCancelada();
    AppSocketListenLog.applied(origem: 'SepararController', situacao: situacao);
    _atualizarBloqueio();
  }

  void _atualizarBloqueio() {
    if (Get.isRegistered<SeparadoCarrinhoGridController>()) {
      final grade = Get.find<SeparadoCarrinhoGridController>();
      grade.bloqueioERP = temporario;
      grade.update();
    }
    update();
  }

  void _bloquearCancelada() {
    Get.find<AppSocketConfig>().cancelarDocumentoSE(
      _separarConsulta.codEmpresa,
      _separarConsulta.codSepararEstoque,
    );
  }

  Color get colorIndicator {
    if (temporario) return Colors.deepOrange;
    switch (_expedicaoSituacao) {
      case ExpedicaoSituacaoModel.cancelada:
        return Colors.red;
      case ExpedicaoSituacaoModel.separado:
        return Colors.green;
      case ExpedicaoSituacaoModel.separadoParcial:
        return Colors.indigo;
      case ExpedicaoSituacaoModel.pendenciaEstoque:
        return Colors.deepOrange;
      default:
        return Colors.orange;
    }
  }

  @override
  void onInit() {
    super.onInit();
    _processoExecutavel = Get.find<ProcessoExecutavelModel>();
    _separarConsulta = Get.find<ExpedicaoSepararConsultaModel>();
    _separarCarrinhosController = Get.find<SeparadoCarrinhosController>();
    _separarGridController = Get.find<SepararGridController>();
    _expedicaoSituacao = _separarConsulta.situacao;
    if (cancelada) _bloquearCancelada();
    if (!cancelada) {
      _monitor = Get.find<AppSocketConfig>().monitorarSE(
        _separarConsulta.codEmpresa,
        _separarConsulta.codSepararEstoque,
        () {
          if (!isClosed) _atualizarBloqueio();
        },
        receberCancelamento,
        aplicarSituacao: aplicarSituacao,
      );
      _monitor!.restringir(_expedicaoSituacao);
      final regras = _protecaoF11.value = BloqueiosF11(
        Get.find<AppSocketConfig>(), _separarConsulta.codEmpresa,
        _separarConsulta.codSepararEstoque, (percurso, item) =>
          Get.find<SeparadoCarrinhoGridController>().itens.where((e) =>
            e.codEmpresa == _separarConsulta.codEmpresa &&
            e.codOrigem == _separarConsulta.codSepararEstoque &&
            e.origem == 'SE' && e.codCarrinhoPercurso == percurso &&
            AppHelper.sameGridItem(e.item, item)).singleOrNull?.codCarrinho,
      );
      _monitor!.protegerF11 = (evento, dados) async {
        try {
          await regras.autorizar(evento, dados);
        } finally {
          _publicarRestricoes();
        }
      };
    }
    formFocusNode = FocusNode()..requestFocus();

    _separarConsultaServices = SepararConsultaServices(
      codEmpresa: _processoExecutavel.codEmpresa,
      codSepararEstoque: _processoExecutavel.codOrigem,
    );
  }

  Future<bool> revisarLote(
    OperacaoLote lote,
    bool recebido,
    bool impedido,
  ) async {
    final empresa = lote.chave['CodEmpresa'] as int;
    final documento = lote.chave['CodSepararEstoque'] as int;
    final percurso = lote.chave['CodCarrinhoPercurso'] as int;
    final carrinho = lote.chave['CodCarrinho'] as int;
    final etapas = await EstagiosSeparacao.consultar(empresa, documento);
    etapas.exigir(
      percurso,
      lote.chave['ItemCarrinhoPercurso'] as String,
      carrinho: carrinho,
    );
    final doc = await _separarConsultaServices.separar();
    if (doc == null ||
        doc.codEmpresa != empresa ||
        doc.codSepararEstoque != documento ||
        doc.origem != _separarConsulta.origem ||
        doc.codOrigem != _separarConsulta.codOrigem) {
      throw AppError('[50092] A separação não corresponde ao lote original.');
    }
    await SepararFinalizarService.validarPercurso(
      doc,
      doc.situacao,
      esperado: percurso,
    );
    await _separarConsultaServices.validarTotaisDocumento(
      emEdicao: doc.situacao == 'SEPARANDO',
    );
    if (SepararFinalizarService.fechados.contains(doc.situacao)) {
      await SepararFinalizarService(
        documento: doc,
        percurso: percurso,
        usuario: lote.chave['CodUsuario'] as int,
        sessao: Get.find<AppSocketConfig>().sessionId ?? '',
      ).verificarFechamento(doc.situacao);
    }
    if (recebido || impedido) return true;
    if (Get.context == null || !Get.isRegistered<SepararController>()) {
      return false;
    }
    final atual = Get.find<SepararController>()._processoExecutavel;
    if (atual.codEmpresa != empresa ||
        atual.codOrigem != documento ||
        atual.codUsuario != lote.chave['CodUsuario']) {
      return false;
    }
    return await ConfirmationDialogView.show(
          context: Get.context!,
          lista: true,
          message: 'Concluiu a revisão do ${lote.acao} no carrinho $carrinho?',
          detail:
              'A separação $documento está sem recibo para este lote. Escolha Sim para confirmar a operação se já foi gravada ou impedir a gravação tardia se ainda não ocorreu. Escolha Não para manter a pendência.',
        ) ==
        true;
  }

  @override
  void onReady() async {
    super.onReady();
    Get.find<AppSocketConfig>().recovery.register(
      this,
      _reloadAfterConnection,
      confereSaldo: (linha) {
        if (isClosed) return false;
        final item = _separarGridController.itens
            .where((e) => e.item == linha['Item'])
            .singleOrNull;
        return item != null &&
            item.codEmpresa == linha['CodEmpresa'] &&
            item.codSepararEstoque == linha['CodSepararEstoque'] &&
            item.codProduto == linha['CodProduto'] &&
            item.codUnidadeMedida == linha['CodUnidadeMedida'] &&
            item.demandaEscala4 ==
                FaltaEstoqueQuantidade.paraEscala4Int(linha['Quantidade']) &&
            item.fisicoEscala4 ==
                FaltaEstoqueQuantidade.paraEscala4Int(linha['QuantidadeSeparacao']) &&
            item.faltaEscala4 ==
                FaltaEstoqueQuantidade.paraEscala4Int(linha['QuantidadeFaltaEstoque']);
      },
    );
    Get.find<AppSocketConfig>().recovery.registerValidator(this, () async {
      if (isClosed || cancelada) return;
      await CarrinhoRecoveryValidation.reloadAndValidate(
        codEmpresa: _processoExecutavel.codEmpresa,
        codDocumento: _processoExecutavel.codOrigem,
        conferencia: false,
        carrinhoEmAbertura: _carrinhoEmAbertura,
      );
      _carrinhoEmAbertura = null;
    });
    _liteners();
    try {
      final socket = Get.find<AppSocketConfig>();
      if (socket.servidor.isNotEmpty) {
        final registro = PendenciaCarrinho(
          servidor: socket.servidor,
          documento: _separarConsulta.copyWith(),
          diretorio: diretorioPendencias,
          usuario: _processoExecutavel.codUsuario,
        );
        final recuperacao = PendenciaRecuperacao(
          socket,
          _processoExecutavel.codEmpresa,
          _processoExecutavel.codOrigem,
          _processoExecutavel.codUsuario,
          diretorio: diretorioPendencias,
          revisar: RevisaoRecuperacaoDialog.mostrar,
          solicitarSupervisao: RevisaoRecuperacaoDialog.solicitarSupervisao,
          confirmarLeitura: RevisaoRecuperacaoDialog.confirmarLeitura,
        );
        if (recuperacao.arquivo.temRecuperacao) recuperacao.agendar();
        _recuperacao = recuperacao;
        socket.recovery.registerReview(this, recuperacao.revisarRemotas);
        PendenciaExclusaoQE(socket, _processoExecutavel.codEmpresa,
            _processoExecutavel.codOrigem, _processoExecutavel.codUsuario,
            AppHelper.setorEstoqueUsuario(_processoExecutavel.codSetorEstoque),
            diretorio: diretorioPendencias).agendar();
        PendenciaLeitura(
          socket,
          _processoExecutavel.codEmpresa,
          _processoExecutavel.codOrigem,
          _processoExecutavel.codUsuario,
          setor: AppHelper.setorEstoqueUsuario(_processoExecutavel.codSetorEstoque),
          diretorio: diretorioPendencias,
        ).agendar();
        PendenciaLoteSeparacao(
          socket,
          _processoExecutavel.codEmpresa,
          _processoExecutavel.codOrigem,
          _processoExecutavel.codUsuario,
          diretorio: diretorioPendencias,
          revisar: revisarLote,
        ).agendar();
        if (registro.existe) {
          socket.recovery.requireCheck(
            () => SepararFinalizarService.restaurar(registro),
          );
        }
      }
      if (socket.recovery.needsRefresh) {
        await socket.recovery.refresh();
        return;
      }
      await _monitor?.consultar();
      await consultarF11();
      if (isClosed) return;
      await _fillGridSepararItens();
      if (!isClosed) await _fillCarrinhoPercurso();
      if (!isClosed && _expedicaoSituacao == 'SEPARANDO') {
        // Uma reabertura legada com FN também deve ser detectada após reiniciar.
        await CarrinhoRecoveryValidation.reloadAndValidate(
          codEmpresa: _processoExecutavel.codEmpresa,
          codDocumento: _processoExecutavel.codOrigem,
          conferencia: false,
        );
      }
    } on AvisoSupervisaoAdiado {
      return;
    } catch (error) {
      Get.find<AppSocketConfig>().recovery.invalidate();
      if (!isClosed) {
        await MessageDialogView.showError(context: Get.context!, error: error);
      }
    }
  }

  @override
  void onClose() {
    if (_monitor != null) {
      Get.find<AppSocketConfig>().removerMonitorSE(_monitor!);
    }
    Get.find<AppSocketConfig>().recovery.unregister(this);
    _removeAllliteners();
    formFocusNode.dispose();
    super.onClose();
  }

  KeyEventResult handleKeyEvent(AppRawKeyEvent event) {
    if (isRawKeyDown(event)) {
      if (event.logicalKey == LogicalKeyboardKey.f4) {
        onAdicionarCarrinho();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f5) {
        btnAdicionarObservacao();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f6) {
        btnReabrirCarrinho();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f9) {
        btnEditarCarrinho();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f10) {
        btnSalvarCarrinho();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.delete) {
        btnExcluirCarrinho();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f11) {
        recuperarCarrinho();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f12) {
        btnFinalizarSeparacao();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.escape) {
        ConfirmationDialogView.show(
          canCloseWindow: false,
          context: Get.context!,
          message: 'Deseja realmente sair?',
          detail: 'A tela será fechada e a separação não será  cancelada.',
        ).then((value) {
          if (value != null && value) unawaited(AppEncerrar.agora());
        });
        return KeyEventResult.handled;
      }

      return KeyEventResult.ignored;
    }

    return KeyEventResult.ignored;
  }

  void receberCancelamento() {
    if (isClosed || cancelada) return;
    aplicarSituacao(ExpedicaoSituacaoModel.cancelada);
    final recovery = Get.find<AppSocketConfig>().recovery;
    recovery.invalidate();
    recovery.refresh().catchError((Object erro) {
      AppSocketListenLog.error('SepararController.cancelamentoERP', erro);
    });
  }

  Future<void> _reloadAfterConnection() async {
    final jaCancelada = cancelada;
    await _monitor?.consultar();
    // O cancelamento já invalidou a rodada e agendou a releitura integral.
    if (isClosed || (!jaCancelada && cancelada)) return;
    final documento = await _separarConsultaServices.separar();
    if (isClosed) return;
    if (documento == null ||
        documento.codEmpresa != _processoExecutavel.codEmpresa ||
        documento.codSepararEstoque != _processoExecutavel.codOrigem ||
        ExpedicaoSituacaoModel.retrocedeSeparacao(
          _expedicaoSituacao,
          documento.situacao,
        )) {
      throw AppError('Documento de separação não encontrado. Reabra a tela.');
    }
    _separarConsulta = documento;
    Get.find<ExpedicaoSepararConsultaModel>().situacao = documento.situacao;
    aplicarSituacao(documento.situacao);
    await _fillGridSepararItens();
    if (isClosed) return;
    await _separarCarrinhosController.reloadFromServer();
    await consultarF11();
    if (isClosed) return;
    await _fillCarrinhoPercurso();
  }

  Future<void> _fillGridSepararItens() async {
    final jaCancelada = cancelada;
    final separarItens = await _separarConsultaServices.itensSaparar();
    final separarUnid = await _separarConsultaServices.itensSapararUnidades();

    if (isClosed || jaCancelada != cancelada) return;
    _separarGridController.removeAllGrid();
    _separarGridController.addAllGrid(separarItens);
    _separarGridController.addAllUnidade(separarUnid);
    _separarGridController.update();
    AppSetorLog.gradeSeparacao(
      setorUsuario: _processoExecutavel.codSetorEstoque,
      itens: separarItens,
    );
  }

  PercursoSeparacao get _contexto => PercursoSeparacao(
    _processoExecutavel.codEmpresa,
    _processoExecutavel.codOrigem,
  );

  // Preserva a chave mesmo se a faixa fechar antes da releitura. Uma
  // separação histórica já fechada ao entrar na tela pode não ter recibo.
  int? _percursoObservado;

  Future<void> _fillCarrinhoPercurso() async {
    _carrinhoPercurso = null;
    if (cancelada) return;
    if (SepararFinalizarService.fechados.contains(_expedicaoSituacao)) {
      final observado = _percursoObservado;
      final estado = _expedicaoSituacao;
      await SepararFinalizarService.validarPercurso(
        _separarConsulta,
        estado,
        esperado: observado,
      );
      if (observado != null) {
        await SepararFinalizarService(
          documento: _separarConsulta,
          percurso: observado,
          usuario: _processoExecutavel.codUsuario,
          sessao: Get.find<AppSocketConfig>().sessionId ?? '',
        ).verificarFechamento(estado);
        _percursoObservado = null;
      }
      return;
    }
    final aberto = await _contexto.aberto();
    if (isClosed || ExpedicaoSituacaoModel.encerrada(_expedicaoSituacao)) {
      return;
    }
    if (_expedicaoSituacao == 'SEPARANDO' && aberto == null) {
      throw AppError('[50092] Separação em andamento sem percurso aberto.');
    }
    _carrinhoPercurso = aberto;
    if (aberto != null) _percursoObservado = aberto.codCarrinhoPercurso;
  }

  Future<ExpedicaoCarrinhoPercursoModel> iniciarSeparacao() async {
    final separar = ExpedicaoSepararModel.fromConsulta(_separarConsulta);
    final atual = await SepararServices(separar).iniciar();
    if (isClosed) throw AppError('A tela de separação foi fechada.');
    if (cancelada) throw AppError('Separação cancelada.');
    _carrinhoPercurso = atual;
    _percursoObservado = atual.codCarrinhoPercurso;
    aplicarSituacao(ExpedicaoSituacaoModel.separando);
    return atual;
  }

  Future<void> _reconciliarFalha() async {
    if (isClosed) return;
    final recovery = Get.find<AppSocketConfig>().recovery;
    try {
      if (recovery.needsRefresh) {
        await recovery.refresh();
      } else {
        _carrinhoEmAbertura = null;
        await recarregarDocumento();
      }
    } catch (erro) {
      recovery.invalidate();
      if (!isClosed) {
        await MessageDialogView.showError(context: Get.context!, error: erro);
      }
    }
  }

  Future<void> recarregarDocumento() => _reloadAfterConnection();

  Future<void> pausarSeparacao() async {
    await MessageDialogView.show(
      context: Get.context!,
      message: 'Não implementado!',
      detail: 'Não é possível pausar, funcionalidade não foi implementada.',
    );
  }

  bool _abrindoCarrinho = false;

  Future<void> onAdicionarCarrinho() async {
    if (bloqueada) return;
    if (_abrindoCarrinho || _finalizando) return;
    _abrindoCarrinho = true;
    try {
      await _selecionarCarrinho();
    } finally {
      _abrindoCarrinho = false;
    }
  }

  Future<void> _selecionarCarrinho() async {
    final revisao = revisaoERP;
    if (_expedicaoSituacao == ExpedicaoSituacaoModel.separado ||
        ExpedicaoSituacaoModel.fechadaComFalta(_expedicaoSituacao)) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Separação já finalizada!',
        detail: 'Separação já finalizada, não é possível finalizar novamente.',
      );

      return;
    }

    if (_expedicaoSituacao == ExpedicaoSituacaoModel.cancelada) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Separação cancelada!',
        detail: 'Separação cancelada, não é possível adicionar carrinho.',
      );

      return;
    }

    final carrinhoConsulta = await CarrinhoDialogView.show(
      context: Get.context!,
    );

    if (isClosed || bloqueada || revisao != revisaoERP) return;
    if (carrinhoConsulta != null) {
      try {
        final carrinhoPercursoEstagioConsulta = await adicionarCarrinho(
          carrinhoConsulta,
        );

        if (carrinhoPercursoEstagioConsulta != null) {
          _separarCarrinhosController.editCart(carrinhoPercursoEstagioConsulta);
        } else {
          await MessageDialogView.show(
            context: Get.context!,
            message: 'Erro ao adicionar carrinho!',
            detail: 'Erro ao adicionar carrinho, verifique.',
          );
        }
      } catch (_) {
        await _reconciliarFalha();
      }
    }
  }

  Future<ExpedicaoCarrinhoPercursoEstagioConsultaModel?> adicionarCarrinho(
    ExpedicaoCarrinhoConsultaModel carrinhoConsulta,
  ) async {
    return await LoadingProcessDialogGenericWidget.show<
      ExpedicaoCarrinhoPercursoEstagioConsultaModel?
    >(
      context: Get.context!,
      process: () =>
          runSocketMutation(() => _adicionarCarrinho(carrinhoConsulta)),
    );
  }

  Future<ExpedicaoCarrinhoPercursoEstagioConsultaModel?> _adicionarCarrinho(
    ExpedicaoCarrinhoConsultaModel carrinhoConsulta,
  ) async {
    final revisao = revisaoERP;
    final usuario = _processoExecutavel.codUsuario;
    final setor = codSetorEstoque;
    void validarAbertura() {
      if (isClosed ||
          bloqueada ||
          revisao != revisaoERP ||
          usuario != _processoExecutavel.codUsuario ||
          setor != codSetorEstoque) {
        throw AppError(
          'A separação mudou. Confira os dados e selecione o carrinho novamente.',
        );
      }
    }

    validarAbertura();
    final carrinho = ExpedicaoCarrinhoModel.fromConsulta(carrinhoConsulta);
    if (carrinho.codEmpresa != _contexto.empresa ||
        carrinho.codCarrinho <= 0 ||
        carrinho.ativo != 'S' ||
        carrinho.situacao != ExpedicaoCarrinhoSituacaoModel.liberado) {
      throw AppError('[50090] Selecione um carrinho ativo e liberado.');
    }
    await _contexto.validarCarrinho(carrinho.codCarrinho, const {'LIBERADO'});
    validarAbertura();
    final percurso = await iniciarSeparacao();
    validarAbertura();

    final percursoEstagio = await CarrinhoPercursoEstagioAdicionarService(
      carrinho: carrinho,
      carrinhoPercurso: percurso,
      antesDeReservar: () {
        validarAbertura();
        _carrinhoEmAbertura = carrinho.codCarrinho;
      },
    ).execute();

    return _exibirCarrinho(percursoEstagio);
  }

  Future<ExpedicaoCarrinhoPercursoEstagioConsultaModel?> _exibirCarrinho(
    ExpedicaoCarrinhoPercursoEstagioModel? percursoEstagio,
  ) async {
    if (percursoEstagio != null) {
      final percursoEstagioConsulta =
          (await _separarConsultaServices.carrinhosPercurso(
                codCarrinhoPercurso: percursoEstagio.codCarrinhoPercurso,
                item: percursoEstagio.item,
              ))
              .where(
                (el) =>
                    AppHelper.sameGridItem(el.item, percursoEstagio.item) &&
                    el.codEmpresa == percursoEstagio.codEmpresa &&
                    el.codOrigem == percursoEstagio.codOrigem &&
                    el.origem == 'SE' &&
                    el.codUsuarioInicio == percursoEstagio.codUsuarioInicio &&
                    el.codPercursoEstagio ==
                        percursoEstagio.codPercursoEstagio &&
                    el.codCarrinho == percursoEstagio.codCarrinho &&
                    el.codCarrinhoPercurso ==
                        percursoEstagio.codCarrinhoPercurso &&
                    el.situacao == ExpedicaoSituacaoModel.separando,
              )
              .toList();
      if (percursoEstagioConsulta.length != 1) {
        throw AppError(
          'A abertura do carrinho não foi confirmada na consulta.',
        );
      }

      _carrinhoEmAbertura = null;
      if (isClosed || bloqueada) return null;
      _separarCarrinhosController.addCart(percursoEstagioConsulta.single);
      _separarCarrinhosController.update();
      update();

      return percursoEstagioConsulta.single;
    }

    return null;
  }

  Future<void> btnEditarCarrinho() async {
    if (temporario) return;
    await _separarCarrinhosController.editCartFromShortcut();
  }

  Future<void> btnSalvarCarrinho() async {
    if (bloqueada) return;
    await _separarCarrinhosController.saveCartFromShortcut();
  }

  Future<void> btnReabrirCarrinho() async {
    if (bloqueada) return;
    await _separarCarrinhosController.reopenCartFromShortcut();
  }

  Future<void> btnExcluirCarrinho() async {
    if (bloqueada) return;
    await _separarCarrinhosController.removeCartFromShortcut();
  }

  Future<void> supervisionarRecuperacoes() async {
    if (temporario) return;
    if (_abrindoCarrinho ||
        _finalizando ||
        _separarCarrinhosController.processando) {
      return;
    }
    _abrindoCarrinho = true;
    try {
      retomarRevisaoAdiada();
      if (await RevisaoRecuperacaoDialog.tratarPendencia() || isClosed) return;
      final pendencias = PendenciaRecuperacao(
        Get.find<AppSocketConfig>(),
        _contexto.empresa,
        _contexto.documento,
        _processoExecutavel.codUsuario,
        diretorio: diretorioPendencias,
        revisar: RevisaoRecuperacaoDialog.mostrar,
        confirmarLeitura: RevisaoRecuperacaoDialog.confirmarLeitura,
      );
      await runSocketMutation(
        () => pendencias.supervisionar((lista) async {
          if (isClosed) return null;
          return SupervisaoRecuperacaoDialog.escolher(lista);
        }),
      );
    } on AvisoSupervisaoAdiado {
      return;
    } catch (erro) {
      if (!isClosed) {
        await MessageDialogView.showError(context: Get.context!, error: erro);
      }
    } finally {
      _abrindoCarrinho = false;
    }
  }

  Future<void> recuperarCarrinho() async {
    if (temporario || cancelada) return;
    if (_abrindoCarrinho ||
        _finalizando ||
        _separarCarrinhosController.processando) {
      return;
    }
    _abrindoCarrinho = true;
    try {
      retomarRevisaoAdiada();
      if (await RevisaoRecuperacaoDialog.tratarPendencia() ||
          bloqueada ||
          isClosed) {
        return;
      }
      await _recuperarCarrinho();
    } finally {
      _abrindoCarrinho = false;
    }
  }

  Future<void> _recuperarCarrinho() async {
    final revisao = revisaoERP;
    final situacao = _expedicaoSituacao;
    if (!SeparacaoCarrinhoValidacao.podeRecuperarCarrinho(
      situacaoSeparacao: situacao,
    )) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Não é possível recuperar carrinho.',
        detail: 'A separação precisa estar em AGUARDANDO ou SEPARANDO.',
      );
      return;
    }
    final escolhido = await CarrinhoDialogView.show(
      context: Get.context!,
      title: situacao == ExpedicaoSituacaoModel.aguardando
          ? 'Iniciar separação e recuperar'
          : 'Recuperar Carrinho',
      confirmLabel: 'Continuar',
    );
    if (escolhido == null || isClosed || bloqueada || revisao != revisaoERP) {
      return;
    }
    ExpedicaoCarrinhoPercursoEstagioConsultaModel? etapa;
    try {
      final usuario = _processoExecutavel.codUsuario;
      final contexto = _contexto;
      final preparacao =
          await LoadingProcessDialogGenericWidget.show<RecuperacaoPreparada>(
            context: Get.context!,
            process: () async {
              if (escolhido.codEmpresa != contexto.empresa ||
                  escolhido.ativo != 'S' ||
                  escolhido.situacao !=
                      ExpedicaoCarrinhoSituacaoModel.liberado) {
                throw AppError('Selecione um carrinho ativo e liberado.');
              }
              return contexto.prepararRecuperacao(
                revisar: RevisaoRecuperacaoDialog.mostrar,
                solicitarSupervisao: RevisaoRecuperacaoDialog.solicitarSupervisao,
                confirmarLeitura: RevisaoRecuperacaoDialog.confirmarLeitura,
                socket: Get.find<AppSocketConfig>(),
                carrinho: escolhido.codCarrinho,
                usuario: usuario,
                situacaoEsperada: situacao,
                diretorio: diretorioPendencias,
              );
            },
          );
      if (isClosed ||
          bloqueada ||
          revisao != revisaoERP ||
          !await PreviaRecuperacaoDialog.mostrar(
            Get.context!,
            preparacao.previa,
            {
              for (final i in _separarGridController.itens)
                i.codProduto: i.nomeProduto,
            },
          ) ||
          isClosed) {
        return;
      }
      final editar = await LoadingProcessDialogGenericWidget.show<bool>(
        context: Get.context!,
        process: () => runSocketMutation(
          () => preparacao.confirmar(
            antesDeEnviar: () {
              if (isClosed ||
                  bloqueada ||
                  revisao != revisaoERP ||
                  _expedicaoSituacao != situacao ||
                  _processoExecutavel.codUsuario != usuario ||
                  _contexto.empresa != contexto.empresa ||
                  _contexto.documento != contexto.documento) {
                throw AppError(
                  '[50092] Confira a separação antes de recuperar o carrinho.',
                );
              }
              _carrinhoEmAbertura = escolhido.codCarrinho;
            },
            atualizar: (destino) async {
              await recarregarDocumento();
              if (isClosed ||
                  _expedicaoSituacao != ExpedicaoSituacaoModel.separando ||
                  _carrinhoPercurso?.codCarrinhoPercurso !=
                      destino.codCarrinhoPercurso) {
                throw AppError(
                  '[50092] O percurso da separação mudou após a recuperação.',
                );
              }
              etapa = await _exibirCarrinho(destino);
            },
          ),
        ),
      );
      if (!editar) return;
    } catch (_) {
      await _reconciliarFalha();
      return;
    }
    if (etapa == null || isClosed) return;
    try {
      await _separarCarrinhosController.editCart(etapa!);
    } catch (erro) {
      await _reconciliarFalha();
      if (!isClosed) {
        await MessageDialogView.showError(context: Get.context!, error: erro);
      }
    }
  }

  bool get podeEditarObservacao =>
      !bloqueada &&
      !ExpedicaoSituacaoModel.bloqueiaObservacao(_expedicaoSituacao);

  Future<void> btnAdicionarObservacao() async {
    final revisao = revisaoERP;
    if (!podeEditarObservacao) {
      await MessageDialogView.show(
        context: Get.context!,
        message: '$_expedicaoSituacao!',
        detail: 'Não é possível alterar histórico/observação.',
      );
      return;
    }

    final currentSeparar = await _separarConsultaServices.separar();
    if (isClosed ||
        currentSeparar == null ||
        currentSeparar.codEmpresa != _processoExecutavel.codEmpresa ||
        currentSeparar.codSepararEstoque != _processoExecutavel.codOrigem) {
      return;
    }
    if (currentSeparar.situacao == ExpedicaoSituacaoModel.cancelada) {
      receberCancelamento();
      return;
    }
    if (!podeEditarObservacao || _finalizando) {
      return;
    }

    _separarConsulta = _separarConsulta.copyWith(
      historico: currentSeparar.historico,
      observacao: currentSeparar.observacao,
    );

    final result = await ObservacaoDialogView.show(
      context: Get.context!,
      viewModel: ObservacaoDialogViewModel(
        title: 'Adicionar Observação',
        historico: currentSeparar.historico,
        observacao: currentSeparar.observacao,
      ),
    );

    if (result != null &&
        revisao == revisaoERP &&
        !isClosed &&
        podeEditarObservacao &&
        !_finalizando &&
        currentSeparar.situacao == _expedicaoSituacao) {
      _separarConsulta = _separarConsulta.copyWith(
        historico: result.historico,
        observacao: result.observacao,
      );

      final separar = ExpedicaoSepararModel.fromConsulta(_separarConsulta);
      try {
        await SepararServices.atualizar(separar);
      } catch (erro) {
        await _reconciliarFalha();
        if (!isClosed) {
          await MessageDialogView.showError(context: Get.context!, error: erro);
        }
      }
    }
  }

  bool _finalizando = false;

  Future<void> btnFinalizarSeparacao() async {
    final revisao = revisaoERP;
    if (bloqueada) return;
    if (_finalizando ||
        _abrindoCarrinho ||
        _separarCarrinhosController.processando) {
      return;
    }
    _finalizando = true;
    try {
      final socket = Get.find<AppSocketConfig>();
      await socket.recovery.beforeMutation();
      if (isClosed) return;
      final doc = _separarConsulta;
      final processo = _processoExecutavel;
      final percurso = _carrinhoPercurso;
      if (processo.origem != 'SE' ||
          processo.codEmpresa != doc.codEmpresa ||
          processo.codOrigem != doc.codSepararEstoque ||
          percurso == null ||
          doc.situacao != 'SEPARANDO' ||
          _expedicaoSituacao != doc.situacao) {
        throw AppError(
          'Confira o documento e o percurso. A separação precisa estar em andamento.',
        );
      }
      final servico = SepararFinalizarService(
        documento: doc,
        percurso: percurso.codCarrinhoPercurso,
        usuario: processo.codUsuario,
        sessao: socket.sessionId ?? '',
      );
      if (await _separarConsultaServices.existsOpenCart()) {
        throw AppError(
          'Finalize os carrinhos em aberto antes de concluir a separação.',
        );
      }
      final ativos = await _separarConsultaServices.validarTotaisDocumento();
      if (isClosed ||
          bloqueada ||
          revisao != revisaoERP ||
          _expedicaoSituacao != 'SEPARANDO') {
        return;
      }
      final resumo = SeparadoCarrinhosController.resumoSalvamento(
        ativos.map((registro) => registro.situacao),
      );
      final confirmar = await ConfirmationDialogView.show(
        context: Get.context!,
        message: 'Finalizar a separação ${doc.codSepararEstoque}?',
        detail:
            '$resumo\n'
            'Os carrinhos não poderão ser alterados.\n'
            'Percurso ${servico.percurso}',
      );
      if (isClosed || bloqueada || revisao != revisaoERP || confirmar != true) {
        return;
      }
      if (processo.codUsuario != servico.usuario ||
          _expedicaoSituacao != 'SEPARANDO' ||
          _carrinhoPercurso?.codCarrinhoPercurso != servico.percurso) {
        throw AppError('O contexto da separação mudou. Confira o documento.');
      }
      await servico.execute(
        atualizarTelas: (estado) async {
          if (isClosed) return;
          await recarregarDocumento();
          if (!isClosed && _expedicaoSituacao != estado) {
            throw AppError(
              '[50092] O resultado do F12 diverge da separação consultada.',
            );
          }
        },
      );
    } catch (erro) {
      if (!isClosed) {
        await MessageDialogView.showError(context: Get.context!, error: erro);
      }
    } finally {
      _finalizando = false;
    }
  }

  Future<void> configuracao() async {
    final confirmation = await IdentificacaoDialogView.show(
      context: Get.context!,
    );

    if (confirmation != null) {
      Get.offNamed(AppRouter.apiConfig);
    }
  }

  void _removeAllliteners() {
    final separarEvent = SepararEventRepository.instancia;
    final carrinhoPercursoEvent = SepararItemEventRepository.instancia;

    FinalizacaoSeparacaoEventRepository.instancia.removeListeners(
      _pageListerner,
    );
    separarEvent.removeListeners(_pageListerner);
    carrinhoPercursoEvent.removeListeners(_pageListerner);
    CancelamentoCarrinhoEventRepository.instancia.removeListeners(
      _pageListerner,
    );
    _pageListerner.clear();
  }

  void _liteners() {
    const uuid = Uuid();
    final separarEvent = SepararEventRepository.instancia;
    final carrinhoPercursoEvent = SepararItemEventRepository.instancia;

    final separarItemConsulta = RepositoryEventListenerModel(
      id: uuid.v4(),
      event: Event.update,
      allEvent: false,
      callback: (data) async {
        if (isClosed || cancelada) return;
        for (var el in data.mutation) {
          try {
            final item = ExpedicaoSepararItemConsultaModel.fromJson(el);

            if (_separarConsulta.codEmpresa == item.codEmpresa &&
                _separarConsulta.codSepararEstoque == item.codSepararEstoque) {
              _separarGridController.updateGrid(item);
              _separarGridController.update();
            }
          } catch (error) {
            AppSocketListenLog.error('SepararController.item', error);
          }
        }
      },
    );

    final separar = RepositoryEventListenerModel(
      id: uuid.v4(),
      event: Event.update,
      allEvent: true,
      callback: (data) async {
        for (var el in data.mutation) {
          final codEmpresa = AppSocketListenLog.asInt(el['CodEmpresa']);
          final codSepararEstoque = AppSocketListenLog.asInt(
            el['CodSepararEstoque'],
          );
          final situacao = AppSocketListenLog.asString(el['Situacao']);

          if (codEmpresa != _separarConsulta.codEmpresa ||
              codSepararEstoque != _separarConsulta.codSepararEstoque ||
              situacao == null) {
            continue;
          }

          if (situacao == ExpedicaoSituacaoModel.cancelada) {
            receberCancelamento();
          } else {
            aplicarSituacao(situacao);
          }
        }
      },
    );

    final finalizacao = RepositoryEventListenerModel(
      id: uuid.v4(),
      event: Event.update,
      allEvent: true,
      callback: (data) async {
        if (isClosed ||
            !data.mutation.any(
              (m) =>
                  m['CodEmpresa'] == _processoExecutavel.codEmpresa &&
                  m['CodSepararEstoque'] == _processoExecutavel.codOrigem,
            )) {
          return;
        }
        final socket = Get.find<AppSocketConfig>();
        if (data.session == socket.sessionId &&
            (SepararFinalizarService.fechados.contains(_expedicaoSituacao) ||
                (_finalizando && !socket.recovery.blocksMutation))) {
          return;
        }
        socket.recovery.invalidate();
        try {
          await socket.recovery.refresh();
        } catch (erro) {
          AppSocketListenLog.error('SepararController.finalizacao', erro);
        }
      },
    );
    FinalizacaoSeparacaoEventRepository.instancia.addListener(finalizacao);
    _pageListerner.add(finalizacao);

    // O recibo contém a situação do estágio, não a situação do documento.
    final alteracaoCarrinho = RepositoryEventListenerModel(
      id: uuid.v4(),
      event: Event.update,
      allEvent: false,
      callback: (data) async {
        if (isClosed ||
            !data.mutation.any(
              (m) =>
                  m['CodEmpresa'] == _separarConsulta.codEmpresa &&
                  m['CodSepararEstoque'] ==
                      _separarConsulta.codSepararEstoque &&
                  (m['ItensAdicionados'] is int ||
                      m['ItensRemovidos'] is int ||
                      m['Situacao'] == ExpedicaoSituacaoModel.separando ||
                      m['Situacao'] == ExpedicaoSituacaoModel.cancelada ||
                      m['Situacao'] == ExpedicaoSituacaoModel.separado),
            )) {
          return;
        }
        final recovery = Get.find<AppSocketConfig>().recovery;
        recovery.invalidate();
        try {
          await recovery.refresh();
        } catch (erro) {
          AppSocketListenLog.error('SepararController.alteracaoCarrinho', erro);
        }
      },
    );
    CancelamentoCarrinhoEventRepository.instancia.addListener(
      alteracaoCarrinho,
    );
    _pageListerner.add(alteracaoCarrinho);
    carrinhoPercursoEvent.addListener(separarItemConsulta);
    separarEvent.addListener(separar);

    _pageListerner.add(separar);
    _pageListerner.add(separarItemConsulta);
  }
}
