import '../../model/expedicao_carrinho_percurso_estagio_model.dart';

import 'package:app_expedicao/src/app/app_helper.dart';

import '../../service/socket_mutation_action.dart';

import 'package:app_expedicao/src/service/carrinho_recovery_validation.dart';
import 'package:app_expedicao/src/repository/expedicao_cancelamento/cancelamento_carrinho_event_repository.dart';

import 'dart:async';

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
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_model.dart';
import 'package:app_expedicao/src/model/expedicao_situacao_model.dart';
import 'package:app_expedicao/src/service/separacao_carrinho_validacao.dart';
import 'package:app_expedicao/src/service/separar_services.dart';
import 'package:app_expedicao/src/app/app_socket_listen_log.dart';
import 'package:app_expedicao/src/app/app_setor_log.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';

class SepararController extends GetxController {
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

  String get expedicaoSituacaoDisplay {
    return _expedicaoSituacao;
  }

  void aplicarSituacao(String situacao) {
    if (situacao.isEmpty) return;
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
    AppSocketListenLog.applied(origem: 'SepararController', situacao: situacao);
    update();
  }

  Color get colorIndicator {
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
    formFocusNode = FocusNode()..requestFocus();

    _separarConsultaServices = SepararConsultaServices(
      codEmpresa: _processoExecutavel.codEmpresa,
      codSepararEstoque: _processoExecutavel.codOrigem,
    );
  }

  @override
  void onReady() async {
    super.onReady();
    Get.find<AppSocketConfig>().recovery.register(this, _reloadAfterConnection);
    Get.find<AppSocketConfig>().recovery.registerValidator(this, () async {
      if (isClosed) return;
      await CarrinhoRecoveryValidation.reloadAndValidate(
        codEmpresa: _processoExecutavel.codEmpresa,
        codDocumento: _processoExecutavel.codOrigem,
        conferencia: false,
        carrinhoEmAbertura: _carrinhoEmAbertura,
      );
      _carrinhoEmAbertura = null;
    });
    _fillGridSepararItens();
    _liteners();
    try {
      await _fillCarrinhoPercurso();
    } catch (error) {
      if (!isClosed) {
        await MessageDialogView.showError(context: Get.context!, error: error);
      }
    }
  }

  @override
  void onClose() {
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

  Future<void> _reloadAfterConnection() async {
    final documento = await _separarConsultaServices.separar();
    if (isClosed) return;
    if (documento == null) {
      throw AppError('Documento de separação não encontrado. Reabra a tela.');
    }
    _separarConsulta = documento;
    Get.find<ExpedicaoSepararConsultaModel>().situacao = documento.situacao;
    aplicarSituacao(documento.situacao);
    await _fillGridSepararItens();
    if (isClosed) return;
    await _separarCarrinhosController.reloadFromServer();
    if (isClosed) return;
    await _fillCarrinhoPercurso();
  }

  Future<void> _fillGridSepararItens() async {
    final separarItens = await _separarConsultaServices.itensSaparar();
    final separarUnid = await _separarConsultaServices.itensSapararUnidades();

    if (isClosed) return;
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

  Future<void> _fillCarrinhoPercurso() async {
    _carrinhoPercurso = null;
    final aberto = await _contexto.aberto();
    if (!isClosed) _carrinhoPercurso = aberto;
  }

  Future<ExpedicaoCarrinhoPercursoModel> iniciarSeparacao() async {
    final separar = ExpedicaoSepararModel.fromConsulta(_separarConsulta);
    final atual = await SepararServices(separar).iniciar();
    if (isClosed) throw AppError('A tela de separação foi fechada.');
    _carrinhoPercurso = atual;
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
    if (_abrindoCarrinho) return;
    _abrindoCarrinho = true;
    try {
      await _selecionarCarrinho();
    } finally {
      _abrindoCarrinho = false;
    }
  }

  Future<void> _selecionarCarrinho() async {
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
    final carrinho = ExpedicaoCarrinhoModel.fromConsulta(carrinhoConsulta);
    if (carrinho.codEmpresa != _contexto.empresa ||
        carrinho.codCarrinho <= 0 ||
        carrinho.ativo != 'S' ||
        carrinho.situacao != ExpedicaoCarrinhoSituacaoModel.liberado) {
      throw AppError('[50090] Selecione um carrinho ativo e liberado.');
    }
    await _contexto.validarCarrinho(carrinho.codCarrinho, const {'LIBERADO'});
    final percurso = await iniciarSeparacao();

    final percursoEstagio = await CarrinhoPercursoEstagioAdicionarService(
      carrinho: carrinho,
      carrinhoPercurso: percurso,
      antesDeReservar: () => _carrinhoEmAbertura = carrinho.codCarrinho,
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
      _separarCarrinhosController.addCart(percursoEstagioConsulta.single);
      _separarCarrinhosController.update();
      update();

      return percursoEstagioConsulta.single;
    }

    return null;
  }

  Future<void> btnEditarCarrinho() async {
    await _separarCarrinhosController.editCartFromShortcut();
  }

  Future<void> btnSalvarCarrinho() async {
    await _separarCarrinhosController.saveCartFromShortcut();
  }

  Future<void> btnReabrirCarrinho() async {
    await _separarCarrinhosController.reopenCartFromShortcut();
  }

  Future<void> btnExcluirCarrinho() async {
    await _separarCarrinhosController.removeCartFromShortcut();
  }

  Future<void> recuperarCarrinho() async {
    if (_abrindoCarrinho) return;
    _abrindoCarrinho = true;
    try {
      await _recuperarCarrinho();
    } finally {
      _abrindoCarrinho = false;
    }
  }

  Future<void> _recuperarCarrinho() async {
    if (!SeparacaoCarrinhoValidacao.podeRecuperarCarrinho(
      situacaoSeparacao: _expedicaoSituacao,
    )) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Não é possível recuperar carrinho.',
        detail: 'O documento precisa estar em SEPARANDO.',
      );
      return;
    }
    final escolhido = await CarrinhoDialogView.show(
      context: Get.context!,
      title: 'Recuperar Carrinho',
    );
    if (escolhido == null || isClosed) return;
    try {
      final etapa =
          await LoadingProcessDialogGenericWidget.show<
            ExpedicaoCarrinhoPercursoEstagioConsultaModel?
          >(
            context: Get.context!,
            process: () => runSocketMutation(() async {
              if (escolhido.codEmpresa != _contexto.empresa ||
                  escolhido.ativo != 'S' ||
                  escolhido.situacao !=
                      ExpedicaoCarrinhoSituacaoModel.liberado) {
                throw AppError('Selecione um carrinho ativo e liberado.');
              }
              final destino = await _contexto.recuperar(
                socket: Get.find<AppSocketConfig>(),
                carrinho: escolhido.codCarrinho,
                usuario: _processoExecutavel.codUsuario,
                antesDeEnviar: () =>
                    _carrinhoEmAbertura = escolhido.codCarrinho,
              );
              await _fillGridSepararItens();
              return _exibirCarrinho(destino);
            }),
          );
      if (etapa != null && !isClosed) {
        _separarCarrinhosController.editCart(etapa);
      }
    } catch (_) {
      await _reconciliarFalha();
    }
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

    final currentSeparar = await _separarConsultaServices.separar();
    if (currentSeparar == null) return;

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

    if (result != null) {
      _separarConsulta = _separarConsulta.copyWith(
        historico: result.historico,
        observacao: result.observacao,
      );

      final separar = ExpedicaoSepararModel.fromConsulta(_separarConsulta);
      SepararServices.atualizar(separar);
    }
  }

  Future<void> btnFinalizarSeparacao() async {
    final isComplete = await _separarConsultaServices.isComplete();
    final existsOpenCart = await _separarConsultaServices.existsOpenCart();

    final notValidFinalize = ExpedicaoSituacaoModel.encerrada(
      _expedicaoSituacao,
    );

    if (notValidFinalize) {
      await MessageDialogView.show(
        context: Get.context!,
        message: '$_expedicaoSituacao!',
        detail: '$_expedicaoSituacao, não é possível finalizar.',
      );

      return;
    }

    if (!isComplete) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Separação não finalizada!',
        detail: 'Separação não finalizada, existem itens não separados.',
      );

      return;
    }

    if (existsOpenCart) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Separação não finalizada!',
        detail: 'Separação não finalizada, existem carrinhos em aberto.',
      );

      return;
    }

    // Valida quantidade de todos os carrinhos antes de finalizar
    final carrinhosPercurso = await _separarConsultaServices
        .carrinhosPercurso();
    final carrinhosParaValidar = carrinhosPercurso
        .where((el) => el.situacao != ExpedicaoSituacaoModel.cancelada)
        .toList();

    for (var carrinho in carrinhosParaValidar) {
      final cartIsValid = await _separarConsultaServices.cartIsValid(
        carrinho.codCarrinho,
        itemCarrinhoPercurso: carrinho.item,
        codCarrinhoPercurso: carrinho.codCarrinhoPercurso,
      );

      if (!cartIsValid) {
        final itens = await _separarConsultaServices.itensSaparar();
        _separarGridController.updateAllGrid(itens);
        _separarGridController.update();

        await MessageDialogView.show(
          context: Get.context!,
          message: 'Separação não pode ser finalizada!',
          detail:
              'Carrinho "${carrinho.nomeCarrinho}" (${carrinho.codCarrinho}) possui quantidade separada maior que a quantidade a separar. Verifique e corrija antes de finalizar.',
        );

        return;
      }
    }

    final bool? confirmation = await ConfirmationDialogView.show(
      context: Get.context!,
      message: 'Deseja realmente finalizar?',
      detail: 'Não será possível adicionar ou alterar mais os carrinhos.',
    );

    if (confirmation != null && confirmation) {
      await finalizarSeparacao();
      update();
    }
  }

  Future<void> finalizarSeparacao() async {
    try {
      final situacao = await SepararFinalizarService(
        separarConsulta: _separarConsulta,
        carrinhoPercurso: await _contexto.exigirAberto(
          _carrinhoPercurso?.codCarrinhoPercurso,
        ),
      ).execute();

      if (isClosed) return;
      aplicarSituacao(situacao);
      Get.find<ExpedicaoSepararConsultaModel>().situacao = situacao;
    } catch (e) {
      await _reconciliarFalha();
      if (isClosed) return;
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Erro ao finalizar separação!',
        detail: e.toString(),
      );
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

          aplicarSituacao(situacao);
        }
      },
    );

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
