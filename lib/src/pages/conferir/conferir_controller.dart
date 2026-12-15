import '../../repository/expedicao_conferir/salvamento_conferencia_repository.dart';
import '../conferencia/conferencia_controller.dart';

import 'package:app_expedicao/src/service/carrinho_recovery_validation.dart';

import 'dart:async';

import '../carrinho_agrupar/carrinhos_agrupar_controller.dart';
import '../../service/carrinho_percurso_estagio_agrupar_service.dart';
import '../../repository/expedicao_carrinho_percurso_agrupamento/agrupamento_conferencia_event_repository.dart';

import '../../model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import '../../repository/expedicao_conferir/abertura_conferencia_event_repository.dart';

import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/app/app_error.dart';

import 'package:get/get.dart';
import 'package:uuid/uuid.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:app_expedicao/src/app/app_encerrar.dart';
import 'package:app_expedicao/src/app/app_event_state.dart';
import 'package:app_expedicao/src/service/conferir_services.dart';

import 'package:app_expedicao/src/model/expedicao_situacao_model.dart';
import 'package:app_expedicao/src/model/repository_event_listener_model.dart';
import 'package:app_expedicao/src/model/expedicao_conferir_consulta_model.dart';

import 'package:app_expedicao/src/pages/common/observacao_dialog/observacao_dialog_view.dart';
import 'package:app_expedicao/src/repository/expedicao_conferir/conferir_event_repository.dart';
import 'package:app_expedicao/src/pages/conferido_carrinhos/conferido_carrinhos_controller.dart';
import 'package:app_expedicao/src/pages/common/widget/loading_process_dialog_generic_widget.dart';
import 'package:app_expedicao/src/pages/carrinho_agrupar_assistente/carrinhos_agrupar_assistente_view.dart';
import 'package:app_expedicao/src/pages/carrinho_agrupar_assistente/model/carrinhos_agrupar_assistente_view_model.dart';
import 'package:app_expedicao/src/pages/common/observacao_dialog/model/observacao_dialog_view_model.dart';
import 'package:app_expedicao/src/pages/common/confirmation_dialog/confirmation_dialog_view.dart';
import 'package:app_expedicao/src/pages/conferir_carrinhos/conferir_carrinhos_controller.dart';
import 'package:app_expedicao/src/pages/common/carrinho_dialog/carrinho_dialog_view.dart';
import 'package:app_expedicao/src/pages/common/message_dialog/message_dialog_view.dart';
import 'package:app_expedicao/src/pages/carrinho_agrupar/carrinhos_agrupar_page.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_model.dart';

import 'package:app_expedicao/src/service/conferencia_finalizar_service.dart';
import 'package:app_expedicao/src/service/conferir_consultas_services.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/model/expedicao_conferir_model.dart';
import 'package:app_expedicao/src/app/app_socket_listen_log.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';

class ConferirController extends GetxController {
  bool _iniciada = false;
  bool _processando = false;

  late FocusNode formFocusNode;
  final List<RepositoryEventListenerModel> _pageListerner = [];

  late String _expedicaoSituacao;
  late ConferirConsultaServices _conferirConsultaServices;
  late ConferirCarrinhosController _conferirCarrinhosController;
  late ConferidoCarrinhosController _conferidoCarrinhosController;

  late ExpedicaoConferirConsultaModel _conferirConsulta;
  late ProcessoExecutavelModel _processoExecutavel;

  ExpedicaoCarrinhoPercursoModel? _carrinhoPercurso;

  ExpedicaoConferirConsultaModel get conferirConsulta => _conferirConsulta;

  bool get iniciada {
    if (_carrinhoPercurso == null) {
      _iniciada = false;
      return _iniciada;
    } else {
      _iniciada = true;
      return _iniciada;
    }
  }

  String get expedicaoSituacaoModel => _expedicaoSituacao;

  String get expedicaoSituacaoDisplay {
    if (_expedicaoSituacao == ExpedicaoSituacaoModel.conferido) {
      return ExpedicaoSituacaoModel.finalizada;
    }

    if (_expedicaoSituacao == ExpedicaoSituacaoModel.agrupado) {
      return ExpedicaoSituacaoModel.agrupado;
    }

    return ExpedicaoSituacaoModel.situacao[_expedicaoSituacao] ?? '';
  }

  void aplicarSituacao(String situacao) {
    if (situacao.isEmpty) return;
    if (_expedicaoSituacao == situacao &&
        _conferirConsulta.situacao == situacao) {
      AppSocketListenLog.applied(
        origem: 'ConferirController',
        situacao: situacao,
        extra: 'sem mudanca',
      );
      return;
    }

    _expedicaoSituacao = situacao;
    _conferirConsulta.situacao = situacao;
    AppSocketListenLog.applied(
      origem: 'ConferirController',
      situacao: situacao,
    );
    update();

    if (Get.isRegistered<ConferirCarrinhosController>()) {
      Get.find<ConferirCarrinhosController>().aplicarSituacao(situacao);
    }
  }

  @override
  onInit() async {
    super.onInit();
    formFocusNode = FocusNode();
    _processoExecutavel = Get.find<ProcessoExecutavelModel>();
    _conferirConsulta = Get.find<ExpedicaoConferirConsultaModel>();
    _conferirCarrinhosController = Get.find<ConferirCarrinhosController>();
    _conferidoCarrinhosController = Get.find<ConferidoCarrinhosController>();
    _expedicaoSituacao = _conferirConsulta.situacao;

    _conferirConsultaServices = ConferirConsultaServices(
      codEmpresa: _processoExecutavel.codEmpresa,
      codConferir: _processoExecutavel.codOrigem,
    );
  }

  @override
  onReady() async {
    Get.find<AppSocketConfig>().recovery.register(this, _reloadAfterConnection);
    Future<void> validarCarrinhos() async {
      if (isClosed) return;
      await CarrinhoRecoveryValidation.reloadAndValidate(
        codEmpresa: _processoExecutavel.codEmpresa,
        codDocumento: _processoExecutavel.codOrigem,
        conferencia: true,
        percursoConferencia: _conferirConsulta.codCarrinhoPercurso,
      );
    }

    Get.find<AppSocketConfig>().recovery.registerValidator(
      this,
      validarCarrinhos,
    );
    formFocusNode.requestFocus();
    try {
      await Future.wait([_fillCarrinhoConferir(), _fillCarrinhoPercurso()]);
      await validarCarrinhos();
    } catch (erro) {
      if (isClosed) return;
      Get.find<AppSocketConfig>().recovery.invalidate();
      await MessageDialogView.showError(context: Get.context!, error: erro);
    }
    if (isClosed) return;
    _liteners();
    super.onReady();
  }

  @override
  onClose() {
    Get.find<AppSocketConfig>().recovery.unregister(this);
    _removeAllliteners();
    formFocusNode.dispose();
    Get.find<AppEventState>().canCloseWindow = true;
    super.onClose();
  }

  KeyEventResult handleKeyEvent(AppRawKeyEvent event) {
    if (isRawKeyDown(event)) {
      if (_processando || _conferidoCarrinhosController.processando) {
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f4) {
        btnConferirCarrinho();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f5) {
        btnAdicionarObservacao();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f6) {
        btnAgruparCarrinho();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f7) {
        btnAssistenteAgrupamento();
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

      if (event.logicalKey == LogicalKeyboardKey.f12) {
        btnFinalizarConferencia();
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

  Future<void> _filaLeituras = Future.value();

  Future<void> _reloadAfterConnection() {
    final leitura = _filaLeituras.then((_) => _relerConferencia());
    _filaLeituras = leitura.catchError((Object _) {});
    return leitura;
  }

  Future<void> _relerConferencia() async {
    if (isClosed) return;
    final documento = await _conferirConsultaServices.conferir();
    if (isClosed) return;
    if (documento == null ||
        documento.codEmpresa != _processoExecutavel.codEmpresa ||
        documento.codConferir != _processoExecutavel.codOrigem ||
        documento.origem != _conferirConsulta.origem ||
        documento.codOrigem != _conferirConsulta.codOrigem ||
        (_conferirConsulta.codCarrinhoPercurso > 0 &&
            documento.codCarrinhoPercurso !=
                _conferirConsulta.codCarrinhoPercurso)) {
      throw AppError('Documento de conferência não encontrado. Reabra a tela.');
    }
    _conferirConsulta = documento;
    Get.find<ExpedicaoConferirConsultaModel>().situacao = documento.situacao;
    aplicarSituacao(documento.situacao);
    await _fillCarrinhoConferir();
    if (isClosed) return;
    await _fillCarrinhoPercurso();
    if (isClosed) return;
    await _conferidoCarrinhosController.reloadFromServer();
  }

  Future<void> _fillCarrinhoConferir() async {
    final carrinhoConferirConsulta = await _conferirConsultaServices
        .carrinhosConferir();
    if (isClosed) return;
    _conferirCarrinhosController.replaceCarrinhos(carrinhoConferirConsulta);

    _conferirCarrinhosController.update();
  }

  Future<void> _fillCarrinhoPercurso() async {
    final esperado =
        _carrinhoPercurso?.codCarrinhoPercurso ??
        _conferirConsulta.codCarrinhoPercurso;
    final atual = await ConferirServices(
      ExpedicaoConferirModel.fromConsulta(_conferirConsulta),
    ).percursoUnico(esperado: esperado);
    if (isClosed) return;
    if (_conferirConsulta.situacao == ExpedicaoSituacaoModel.emConverencia &&
        atual?.situacao != ExpedicaoSituacaoModel.emConverencia) {
      throw AppError('Não foi possível confirmar um percurso em conferência.');
    }
    _carrinhoPercurso = atual;
  }

  Future<void> pausarConferencia() async {
    await MessageDialogView.show(
      context: Get.context!,
      message: 'Não implementado!',
      detail: 'Não é possível pausar, funcionalidade não foi implementada.',
    );
  }

  Future<void> btnConferirCarrinho() async {
    if (_processando || _conferidoCarrinhosController.processando) return;
    _processando = true;
    try {
      await _selecionarCarrinho();
    } finally {
      _processando = false;
    }
  }

  Future<void> _selecionarCarrinho() async {
    if (_expedicaoSituacao == ExpedicaoSituacaoModel.conferido) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Conferencia já finalizada!',
        detail: 'Conferencia já finalizada, não é possível finalizar.',
      );

      return;
    }

    if (_expedicaoSituacao == ExpedicaoSituacaoModel.embalando) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Conferencia já embalada!',
        detail: 'Conferencia embalada, não é possível adicionar carrinhos.',
      );

      return;
    }

    if (_expedicaoSituacao == ExpedicaoSituacaoModel.emEntrega) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Conferencia em entrega!',
        detail: 'Conferencia em entrega, não é possível adicionar carrinhos.',
      );

      return;
    }

    if (_expedicaoSituacao == ExpedicaoSituacaoModel.cancelada) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Conferencia cancelada!',
        detail: 'Conferencia cancelada, não é possível adicionar carrinhos.',
      );

      return;
    }

    if (_expedicaoSituacao == ExpedicaoSituacaoModel.entregue) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Conferencia entregue!',
        detail: 'Conferencia entregue, não é possível adicionar carrinhos.',
      );

      return;
    }

    final carrinhoConsulta = await CarrinhoDialogView.show(
      context: Get.context!,
    );

    if (carrinhoConsulta == null || isClosed) return;
    final recovery = Get.find<AppSocketConfig>().recovery;
    late final ExpedicaoCarrinhoPercursoEstagioConsultaModel etapa;
    try {
      etapa =
          await LoadingProcessDialogGenericWidget.show<
            ExpedicaoCarrinhoPercursoEstagioConsultaModel
          >(
            context: Get.context!,
            process: () async {
              final doc = _conferirConsulta;
              final processo = _processoExecutavel;
              if (processo.origem != 'CO' ||
                  processo.codEmpresa != doc.codEmpresa ||
                  processo.codOrigem != doc.codConferir ||
                  carrinhoConsulta.codEmpresa != doc.codEmpresa ||
                  carrinhoConsulta.ativo != 'S' ||
                  doc.codCarrinhoPercurso <= 0 ||
                  (_carrinhoPercurso != null &&
                      _carrinhoPercurso!.codCarrinhoPercurso !=
                          doc.codCarrinhoPercurso)) {
                throw AppError(
                  'Confira o documento, o percurso e o carrinho selecionado.',
                );
              }
              return ConferirServices(ExpedicaoConferirModel.fromConsulta(doc))
                  .abrirCarrinho(
                    percursoEsperado: doc.codCarrinhoPercurso,
                    carrinho: carrinhoConsulta.codCarrinho,
                    usuario: processo.codUsuario,
                    telaAtiva: () => !isClosed,
                    atualizarTelas: _reloadAfterConnection,
                  );
            },
          );
    } catch (erro) {
      // O loading exibe o erro original. A recuperação repete apenas leituras.
      if (isClosed) return;
      if (recovery.needsRefresh) {
        try {
          await recovery.refresh();
        } catch (_) {
          // A revisão continua obrigatória após a reconexão.
        }
      } else if (AppError.contractCodeOf(erro) != null ||
          const {
            '50090',
            '50092',
          }.contains(AppError.fromUnknown(erro).identifier)) {
        await _atualizarPorEvento();
      }
      return;
    }
    if (isClosed || recovery.blocksMutation) return;
    try {
      await _conferidoCarrinhosController.editCart(etapa);
    } catch (erro) {
      recovery.invalidate();
      if (!isClosed) {
        await MessageDialogView.showError(context: Get.context!, error: erro);
      }
    }
  }

  Future<void> _atualizarPorEvento() async {
    try {
      await _reloadAfterConnection();
    } catch (_) {
      if (!isClosed) Get.find<AppSocketConfig>().recovery.invalidate();
    }
  }

  Future<void> btnEditarCarrinho() async {
    await _conferidoCarrinhosController.editCartFromShortcut();
  }

  Future<void> btnSalvarCarrinho() async {
    await _conferidoCarrinhosController.saveCartFromShortcut();
  }

  Future<void> btnExcluirCarrinho() async {
    await _conferidoCarrinhosController.removeCartFromShortcut();
  }

  Future<void> btnAgruparCarrinho() async {
    await _conferidoCarrinhosController.groupCartFromShortcut();
  }

  bool get podeEditarObservacao =>
      !ExpedicaoSituacaoModel.bloqueiaObservacao(_expedicaoSituacao);

  Future<void> btnAdicionarObservacao() async {
    if (!podeEditarObservacao) {
      await MessageDialogView.show(
        context: Get.context!,
        message: '$_expedicaoSituacao!',
        detail: 'Não é possível alterar histórico/observação.',
      );
      return;
    }

    final currentConferir = await _conferirConsultaServices.conferir();
    if (currentConferir == null) return;

    _conferirConsulta = _conferirConsulta.copyWith(
      historico: currentConferir.historico,
      observacao: currentConferir.observacao,
    );

    final result = await ObservacaoDialogView.show(
      context: Get.context!,
      viewModel: ObservacaoDialogViewModel(
        title: 'Adicionar Observação',
        historico: currentConferir.historico,
        observacao: currentConferir.observacao,
      ),
    );

    if (result != null) {
      _conferirConsulta = _conferirConsulta.copyWith(
        historico: result.historico,
        observacao: result.observacao,
      );

      final separar = ExpedicaoConferirModel.fromConsulta(_conferirConsulta);
      ConferirServices.atualizar(separar);
    }
  }

  Future<void> btnAssistenteAgrupamento() async {
    if (_processando || _conferidoCarrinhosController.processando) return;
    _processando = true;
    try {
      if (!CarrinhoPercursoEstagioAgruparService.abertos.contains(
        conferirConsulta.situacao,
      )) {
        await MessageDialogView.show(
          context: Get.context!,
          message: '$_expedicaoSituacao!',
          detail: 'Conferencia $_expedicaoSituacao, não é possível agrupar.',
        );

        return;
      }

      final result = await CarrinhosAgruparAssistenteView.show(
        context: Get.context!,
        input: CarrinhosAgruparAssistenteViewModel(
          codEmpresa: _processoExecutavel.codEmpresa,
          origem: _processoExecutavel.origem,
          codOrigem: _processoExecutavel.codOrigem,
        ),
      );

      if (result != null && !isClosed) {
        final servico = CarrinhoPercursoEstagioAgruparService(
          codEmpresa: result.codEmpresa,
          codCarrinhoPercurso: result.codCarrinhoPercurso,
        );
        if (result.codCarrinhoPercurso !=
                _conferirConsulta.codCarrinhoPercurso ||
            !await servico.aberto()) {
          throw AppError(
            'A conferência ou o percurso não permite agrupamento.',
          );
        }
        final atual = await servico.ler(result);
        if (atual.destino.situacao != 'CONFERIDO') {
          throw AppError('O destino deixou de estar conferido.');
        }
        if (isClosed) return;
        await CarrinhosAgruparPage.show(
          size: Get.size,
          viewMode: false,
          context: Get.context!,
          carrinhoPercursoAgrupamento: atual.destino,
        );
      }
    } catch (e) {
      if (!isClosed) {
        await MessageDialogView.showError(context: Get.context!, error: e);
      }
    } finally {
      _processando = false;
    }
  }

  Future<void> atualizarSalvamento() async {
    await atualizarAgrupamento();
    if (!isClosed && Get.isRegistered<ConferenciaController>()) {
      await Get.find<ConferenciaController>().atualizarSalvamento();
    }
  }

  Future<void> atualizarAgrupamento() async {
    await _reloadAfterConnection();
    if (!isClosed && Get.isRegistered<CarrinhosAgruparController>()) {
      await Get.find<CarrinhosAgruparController>().atualizarAgrupamento();
    }
  }

  Future<void> btnFinalizarConferencia() async {
    final isComplete = await _conferirConsultaServices.isComplete();
    final existsOpenCart = await _conferirConsultaServices.existsOpenCart();

    final notValidFinalize = [
      ExpedicaoSituacaoModel.conferido,
      ExpedicaoSituacaoModel.cancelada,
      ExpedicaoSituacaoModel.embalando,
      ExpedicaoSituacaoModel.embalado,
      ExpedicaoSituacaoModel.emEntrega,
      ExpedicaoSituacaoModel.entregue,
    ].contains(_expedicaoSituacao);

    if (notValidFinalize) {
      await MessageDialogView.show(
        context: Get.context!,
        message: '$_expedicaoSituacao!',
        detail: 'Conferencia $_expedicaoSituacao, não é possível finalizar.',
      );

      return;
    }

    if (!isComplete) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Conferencia não finalizada!',
        detail: 'Conferencia não finalizada, existem itens não separados.',
      );

      return;
    }

    if (existsOpenCart) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Conferencia não finalizada!',
        detail: 'Conferencia não finalizada, existem carrinhos em aberto.',
      );

      return;
    }

    final bool? confirmationFinish = await ConfirmationDialogView.show(
      context: Get.context!,
      message: 'Deseja realmente finalizar?',
      detail: 'Não será possível adicionar ou alterar mais os carrinhos.',
    );

    if (confirmationFinish != null && confirmationFinish) {
      _processando = true;
      try {
        await finalizarConferencia();
      } finally {
        _processando = false;
      }
    }

    await Future.delayed(Duration(milliseconds: 500));

    final bool? confirmationCloseForm = await ConfirmationDialogView.show(
      context: Get.context!,
      message: 'Fechar formulario?',
      detail: 'Deseja fechar o formulario de conferencia?',
    );

    if (confirmationCloseForm != null && confirmationCloseForm) {
      await AppEncerrar.agora();
    }
  }

  Future<void> finalizarConferencia() async {
    await ConferirFinalizarService(
      codSepararEstoque: _conferirConsulta.codOrigem,
      codCarrinhoPercurso: _conferirConsulta.codCarrinhoPercurso,
      codEmpresa: _conferirConsulta.codEmpresa,
      codConferir: _conferirConsulta.codConferir,
    ).execute();

    aplicarSituacao(ExpedicaoSituacaoModel.conferido);
  }

  void _liteners() {
    const uuid = Uuid();
    final conferirEvent = ConferirEventRepository.instancia;

    final conferir = RepositoryEventListenerModel(
      id: uuid.v4(),
      event: Event.update,
      allEvent: true,
      callback: (data) async {
        for (var el in data.mutation) {
          final codEmpresa = AppSocketListenLog.asInt(el['CodEmpresa']);
          final codConferir = AppSocketListenLog.asInt(el['CodConferir']);
          final situacao = AppSocketListenLog.asString(el['Situacao']);

          if (codEmpresa != _conferirConsulta.codEmpresa ||
              codConferir != _conferirConsulta.codConferir ||
              situacao == null) {
            continue;
          }

          aplicarSituacao(situacao);
        }
      },
    );

    final salvamento = RepositoryEventListenerModel(
      id: uuid.v4(),
      event: Event.update,
      callback: (data) async {
        if (isClosed ||
            !data.mutation.any(
              (m) =>
                  m['CodEmpresa'] == _processoExecutavel.codEmpresa &&
                  m['CodConferir'] == _processoExecutavel.codOrigem,
            )) {
          return;
        }
        try {
          await atualizarSalvamento();
        } catch (_) {
          if (!isClosed) Get.find<AppSocketConfig>().recovery.invalidate();
        }
      },
    );
    SalvamentoConferenciaEventRepository.instancia.addListener(salvamento);
    _pageListerner.add(salvamento);
    final agrupamento = RepositoryEventListenerModel(
      id: uuid.v4(),
      event: Event.update,
      callback: (data) async {
        if (isClosed ||
            !data.mutation.any(
              (m) =>
                  m['CodEmpresa'] == _processoExecutavel.codEmpresa &&
                  m['CodConferir'] == _processoExecutavel.codOrigem,
            )) {
          return;
        }
        try {
          await atualizarAgrupamento();
        } catch (_) {
          if (!isClosed) Get.find<AppSocketConfig>().recovery.invalidate();
        }
      },
    );
    AgrupamentoConferenciaEventRepository.instancia.addListener(agrupamento);
    _pageListerner.add(agrupamento);
    final abertura = RepositoryEventListenerModel(
      id: uuid.v4(),
      event: Event.insert,
      callback: (data) async {
        if (isClosed ||
            !data.mutation.any(
              (e) =>
                  e['CodEmpresa'] == _processoExecutavel.codEmpresa &&
                  e['CodConferir'] == _processoExecutavel.codOrigem,
            )) {
          return;
        }
        await _atualizarPorEvento();
      },
    );
    AberturaConferenciaEventRepository.instancia.addListener(abertura);
    _pageListerner.add(abertura);
    conferirEvent.addListener(conferir);
    _pageListerner.add(conferir);
  }

  void _removeAllliteners() {
    final conferirEvent = ConferirEventRepository.instancia;
    AberturaConferenciaEventRepository.instancia.removeListeners(
      _pageListerner,
    );
    AgrupamentoConferenciaEventRepository.instancia.removeListeners(
      _pageListerner,
    );
    SalvamentoConferenciaEventRepository.instancia.removeListeners(
      _pageListerner,
    );
    conferirEvent.removeListeners(_pageListerner);
    _pageListerner.clear();
  }
}
