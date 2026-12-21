import 'package:app_expedicao/src/service/leitura_conferencia.dart';

import '../../repository/expedicao_conferir/finalizacao_conferencia_repository.dart';
import '../../repository/expedicao_conferencia_item/conferencia_item_event_repository.dart';
import '../../repository/expedicao_conferir/salvamento_conferencia_repository.dart';
import '../conferencia/conferencia_controller.dart';

import 'package:app_expedicao/src/service/carrinho_recovery_validation.dart';

import 'dart:async';

import '../carrinho_agrupar/carrinhos_agrupar_controller.dart';
import '../../service/carrinho_percurso_estagio_agrupar_service.dart';
import '../../service/retomada_conferencia.dart';
import '../../app/socket_recovery.dart';
import '../../model/usuario_consulta.dart';
import '../../repository/expedicao_conferir/operacoes_conferencia_repository.dart';
import 'operacoes_conferencia_dialog.dart';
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
  String? _aberturaEmCurso;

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
        fecharConferencia: _conferirConsulta.situacao == 'CONFERIDO',
        percursoConferencia: _conferirConsulta.codCarrinhoPercurso,
      );
    }

    Get.find<AppSocketConfig>().recovery.registerValidator(
      this,
      validarCarrinhos,
    );
    _liteners();
    formFocusNode.requestFocus();
    try {
      final socket = Get.find<AppSocketConfig>();
      if (socket.servidor.isEmpty) {
        await socket.ensureStarted();
        if (isClosed) return;
      }
      if (socket.servidor.isNotEmpty) {
        RetomadaConferencia(
          socket,
          _processoExecutavel.codEmpresa,
          _processoExecutavel.codOrigem,
          _processoExecutavel.codUsuario,
        ).agendar();
        LeituraConferencia(
          socket,
          _processoExecutavel.codEmpresa,
          _processoExecutavel.codOrigem,
          _processoExecutavel.codUsuario,
        ).agendar();
      }
      if (socket.recovery.needsRefresh) {
        await socket.recovery.refresh();
      } else {
        await _reloadAfterConnection();
        await validarCarrinhos();
      }
    } catch (erro) {
      if (isClosed) return;
      Get.find<AppSocketConfig>().recovery.invalidate();
      await MessageDialogView.showError(context: Get.context!, error: erro);
    }
    if (isClosed) return;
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
    await _fillCarrinhoPercurso(documento);
    if (isClosed) return;
    _conferirConsulta = documento;
    Get.find<ExpedicaoConferirConsultaModel>().situacao = documento.situacao;
    aplicarSituacao(documento.situacao);
    await _fillCarrinhoConferir();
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

  Future<void> _fillCarrinhoPercurso(
    ExpedicaoConferirConsultaModel documento,
  ) async {
    final esperado =
        _carrinhoPercurso?.codCarrinhoPercurso ?? documento.codCarrinhoPercurso;
    final atual = await ConferirServices(
      ExpedicaoConferirModel.fromConsulta(documento),
    ).percursoUnico(esperado: esperado);
    if (isClosed) return;
    ConferirFinalizarService.validarPar(documento.situacao, atual?.situacao);
    _carrinhoPercurso = atual;
  }

  Future<void> pausarConferencia() async {
    await MessageDialogView.show(
      context: Get.context!,
      message: 'Não implementado!',
      detail: 'Não é possível pausar, funcionalidade não foi implementada.',
    );
  }

  SocketRecovery get recuperacao => Get.find<AppSocketConfig>().recovery;

  bool get podeConsultarOperacoes {
    if (!Get.isRegistered<UsuarioConsultaMoldel>()) return false;
    final usuario = Get.find<UsuarioConsultaMoldel>();
    return _processoExecutavel.origem == 'CO' &&
        _processoExecutavel.codOrigem == _conferirConsulta.codConferir &&
        _processoExecutavel.codEmpresa == _conferirConsulta.codEmpresa &&
        usuario.codEmpresa == _processoExecutavel.codEmpresa &&
        usuario.codUsuario == _processoExecutavel.codUsuario &&
        usuario.ativo == 'S' &&
        usuario.salvaCarrinhoOutroUsuario == 'S' &&
        usuario.editaCarrinhoOutroUsuario == 'S';
  }

  Future<void> consultarOperacoes() async {
    if (_processando ||
        _conferidoCarrinhosController.processando ||
        !podeConsultarOperacoes) {
      return;
    }
    _processando = true;
    try {
      final doc = _conferirConsulta.codConferir;
      final usuario = _processoExecutavel.codUsuario;
      final socket = Get.find<AppSocketConfig>();
      final servidor = socket.servidor;
      final empresa = _conferirConsulta.codEmpresa;
      void validar() {
        if (isClosed ||
            !podeConsultarOperacoes ||
            servidor != socket.servidor ||
            empresa != _conferirConsulta.codEmpresa ||
            doc != _conferirConsulta.codConferir ||
            usuario != _processoExecutavel.codUsuario) {
          throw AppError(
            'Reabra a conferência e confira a autorização do operador.',
          );
        }
      }

      await OperacoesConferenciaDialog.show(doc, socket, () async {
        validar();
        final linhas = await OperacoesConferenciaRepository(socket)
            .consultar(empresa, doc, usuario);
        validar();
        return linhas;
      });
    } catch (erro) {
      if (!isClosed) {
        await MessageDialogView.showError(context: Get.context!, error: erro);
      }
    } finally {
      _processando = false;
      if (!isClosed) formFocusNode.requestFocus();
    }
  }

  Future<void> confirmarLeitura(AvisoRecuperacao aviso) async {
    if (_processando || _conferidoCarrinhosController.processando) return;
    _processando = true;
    try {
      await recuperacao.confirmarLeitura(aviso);
    } catch (erro) {
      if (!isClosed) {
        await MessageDialogView.showError(context: Get.context!, error: erro);
      }
    } finally {
      _processando = false;
      if (!isClosed) formFocusNode.requestFocus();
    }
  }

  Future<void> btnConferirCarrinho() async {
    if (_processando || _conferidoCarrinhosController.processando) return;
    _processando = true;
    try {
      await _selecionarCarrinho();
    } finally {
      _aberturaEmCurso = null;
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
    late final String? versaoPausa;
    final socket = Get.find<AppSocketConfig>();
    final sessao = socket.sessionId;
    try {
      await recovery.beforeMutation();
      await _reloadAfterConnection();
      if (isClosed) return;
      versaoPausa = await RetomadaConferencia.consultarPausa(
        socket,
        _conferirConsulta.codEmpresa,
        _conferirConsulta.codConferir,
        _expedicaoSituacao,
      );
      if (isClosed) return;
      if (versaoPausa != null) {
        final confirmar = await ConfirmationDialogView.show(
          context: Get.context!,
          message: 'Retomar a conferência ${_conferirConsulta.codConferir}?',
          detail:
              'A conferência está em pausa. Deseja continuar com o carrinho ${carrinhoConsulta.codCarrinho}?',
        );
        if (confirmar != true || isClosed) return;
      }
    } catch (erro) {
      if (!isClosed) {
        await MessageDialogView.showError(context: Get.context!, error: erro);
      }
      return;
    }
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
              if (socket.sessionId != sessao ||
                  processo.origem != 'CO' ||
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
              final operacao = const Uuid().v4();
              _aberturaEmCurso = operacao;
              return ConferirServices(ExpedicaoConferirModel.fromConsulta(doc))
                  .abrirCarrinho(
                    operacao: operacao,
                    versaoPausa: versaoPausa,
                    percursoEsperado: doc.codCarrinhoPercurso,
                    carrinho: carrinhoConsulta.codCarrinho,
                    usuario: processo.codUsuario,
                    telaAtiva: () => !isClosed,
                    atualizarTelas: _reloadAfterConnection,
                  );
            },
          );
    } catch (erro) {
      // O loading exibe o erro original. A recuperação resolve o UUID sem repetir a abertura.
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
      const {'EM CONFERENCIA', 'EM ANDAMENTO'}.contains(_expedicaoSituacao);

  Future<void> btnAdicionarObservacao() async {
    if (_processando || _conferidoCarrinhosController.processando) return;
    _processando = true;
    try {
      if (!podeEditarObservacao) {
        throw AppError(
          'Inicie ou retome a conferência antes de editar o histórico e a observação.',
        );
      }
      final socket = Get.find<AppSocketConfig>();
      await socket.recovery.beforeMutation();
      final sessao = socket.sessionId;
      final servidor = socket.servidor;
      Future<ExpedicaoConferirConsultaModel> ler() async {
        final doc = await _conferirConsultaServices.conferir();
        if (isClosed ||
            doc == null ||
            doc.situacao != _expedicaoSituacao ||
            !podeEditarObservacao ||
            doc.codEmpresa != _processoExecutavel.codEmpresa ||
            doc.codConferir != _processoExecutavel.codOrigem ||
            doc.codCarrinhoPercurso != _conferirConsulta.codCarrinhoPercurso ||
            sessao != socket.sessionId ||
            servidor != socket.servidor) {
          throw AppError(
            'A conferência mudou. Confira o documento antes de editar.',
          );
        }
        return doc;
      }

      final original = await ler();
      final result = await ObservacaoDialogView.show(
        context: Get.context!,
        viewModel: ObservacaoDialogViewModel(
          title: 'Adicionar Observação',
          historico: original.historico,
          observacao: original.observacao,
        ),
      );
      if (result == null || isClosed) return;
      final atual = await ler();
      if (atual.historico != original.historico ||
          atual.observacao != original.observacao) {
        throw AppError(
          'Outra estação alterou os textos. Reabra o histórico antes de salvar.',
        );
      }
      await ConferirServices.atualizar(
        ExpedicaoConferirModel.fromConsulta(
          atual,
        ).copyWith(historico: result.historico, observacao: result.observacao),
        _processoExecutavel.codUsuario,
      );
      await _reloadAfterConnection();
    } catch (erro) {
      if (isClosed) return;
      await _atualizarPorEvento();
      if (!isClosed) {
        await MessageDialogView.showError(context: Get.context!, error: erro);
      }
    } finally {
      _processando = false;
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
    if (_processando || _conferidoCarrinhosController.processando) return;
    _processando = true;
    try {
      final socket = Get.find<AppSocketConfig>();
      await socket.recovery.beforeMutation();
      await _reloadAfterConnection();
      if (isClosed) return;
      final doc = _conferirConsulta;
      final processo = _processoExecutavel;
      if (processo.origem != 'CO' ||
          doc.origem != 'SE' ||
          processo.codEmpresa != doc.codEmpresa ||
          processo.codOrigem != doc.codConferir ||
          !ConferirFinalizarService.podeFinalizar(
            doc.situacao,
            _carrinhoPercurso?.situacao,
          ) ||
          doc.codCarrinhoPercurso != _carrinhoPercurso?.codCarrinhoPercurso) {
        throw AppError(
          'Confira o documento e o percurso. A conferência precisa estar em andamento ou em pausa.',
        );
      }
      final versaoPausa = await RetomadaConferencia.consultarPausa(
        socket,
        doc.codEmpresa,
        doc.codConferir,
        doc.situacao,
      );
      if (isClosed) return;
      final servico = ConferirFinalizarService(
        versaoPausa: versaoPausa,
        codSepararEstoque: doc.codOrigem,
        codCarrinhoPercurso: doc.codCarrinhoPercurso,
        codEmpresa: doc.codEmpresa,
        codConferir: doc.codConferir,
        codUsuario: processo.codUsuario,
        sessao: socket.sessionId ?? '',
      );
      final total = await _conferirConsultaServices.validarTotaisDocumento();
      if (await _conferirConsultaServices.existsOpenCart()) {
        throw AppError(
          'Finalize os carrinhos em aberto antes de concluir a conferência.',
        );
      }
      if (isClosed) return;
      final resumo = total == 1
          ? '1 item conferido'
          : '$total itens conferidos';
      final confirmar = await ConfirmationDialogView.show(
        context: Get.context!,
        message: versaoPausa != null
            ? 'Retomar e finalizar a conferência ${doc.codConferir}?'
            : 'Finalizar a conferência ${doc.codConferir}?',
        detail:
            '$resumo\n'
            'Os carrinhos não poderão ser alterados.\n'
            'Percurso ${servico.codCarrinhoPercurso} · Separação ${servico.codSepararEstoque}',
      );
      if (confirmar != true || isClosed) return;
      await servico.execute(atualizarTelas: _atualizarFinalizacao);
      if (isClosed) return;
      final fechar = await ConfirmationDialogView.show(
        context: Get.context!,
        message: 'Conferência finalizada',
        detail: 'Deseja fechar o formulário de conferência?',
      );
      if (fechar == true && !isClosed) await AppEncerrar.agora();
    } catch (erro) {
      if (!isClosed) {
        await MessageDialogView.showError(context: Get.context!, error: erro);
      }
    } finally {
      _processando = false;
    }
  }

  Future<void> _atualizarFinalizacao() async {
    await atualizarSalvamento();
    if (!isClosed &&
        (_conferirConsulta.situacao != 'CONFERIDO' ||
            !ConferirFinalizarService.percursoConcluido.contains(
              _carrinhoPercurso?.situacao,
            ))) {
      throw AppError('[50092] Atualize a conferência e confira o percurso.');
    }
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
              situacao == null ||
              ExpedicaoSituacaoModel.retrocedeConferencia(
                _expedicaoSituacao,
                situacao,
              )) {
            continue;
          }

          aplicarSituacao(situacao);
        }
      },
    );

    final finalizacao = RepositoryEventListenerModel(
      id: uuid.v4(),
      event: Event.update,
      allEvent: true,
      callback: (data) async {
        if (isClosed) return;
        final socket = Get.find<AppSocketConfig>();
        // Durante o envio a origem relê pelo recibo. Um aviso que chega
        // depois de um timeout ainda precisa atualizar a tela aberta.
        if (data.session == socket.sessionId &&
            (_expedicaoSituacao == 'CONFERIDO' ||
                (_processando && !socket.recovery.blocksMutation))) {
          return;
        }
        if (!data.mutation.any(
          (m) =>
              m['CodEmpresa'] == _processoExecutavel.codEmpresa &&
              m['CodConferir'] == _processoExecutavel.codOrigem,
        )) {
          return;
        }
        try {
          await _atualizarFinalizacao();
        } catch (erro) {
          if (!isClosed) {
            Get.find<AppSocketConfig>().recovery.invalidate();
            AppSocketListenLog.error('conferencia.finalizar.listen', erro);
          }
        }
      },
    );
    FinalizacaoConferenciaEventRepository.instancia.addListener(finalizacao);
    _pageListerner.add(finalizacao);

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
    ConferenciaItemEventRepository.instancia.addListener(salvamento);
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
      allEvent: true,
      callback: (data) async {
        final socket = Get.find<AppSocketConfig>();
        if (data.session == socket.sessionId &&
            _aberturaEmCurso != null &&
            data.mutation.singleOrNull?['Operacao']?.toString().toLowerCase() ==
                _aberturaEmCurso &&
            !socket.recovery.blocksMutation) {
          return;
        }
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
    ConferenciaItemEventRepository.instancia.removeListeners(_pageListerner);
    SalvamentoConferenciaEventRepository.instancia.removeListeners(
      _pageListerner,
    );
    FinalizacaoConferenciaEventRepository.instancia.removeListeners(
      _pageListerner,
    );
    conferirEvent.removeListeners(_pageListerner);
    _pageListerner.clear();
  }
}
