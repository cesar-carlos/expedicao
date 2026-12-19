import '../separar/revisao_recuperacao_dialog.dart';
import '../separar/previa_recuperacao_dialog.dart';
import '../../service/lote_separacao.dart';
import '../../service/percurso_separacao.dart';
import '../../service/socket_mutation_action.dart';

import 'package:get/get.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:uuid/uuid.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:app_expedicao/src/app/app_helper.dart';
import 'package:app_expedicao/src/model/falta_estoque_quantidade.dart';
import 'package:app_expedicao/src/app/app_scan_quantidade.dart';
import 'package:app_expedicao/src/app/app_dialog_close.dart';

import 'package:app_expedicao/src/model/expedicao_origem_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_consulta_model.dart';
import 'package:app_expedicao/src/pages/separar/separar_controller.dart';
import 'package:app_expedicao/src/service/separacao_carrinho_validacao.dart';
import 'package:app_expedicao/src/model/expedicao_situacao_model.dart';
import 'package:app_expedicao/src/model/expedicao_item_situacao_model.dart';
import 'package:app_expedicao/src/pages/separar/falta_estoque/falta_estoque_dialog_view.dart';
import 'package:app_expedicao/src/service/separar_consultas_services.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_model.dart';
import 'package:app_expedicao/src/model/repository_event_listener_model.dart';
import 'package:app_expedicao/src/service/separacao_remover_item_service.dart';
import 'package:app_expedicao/src/pages/separar/grid/separar_grid_controller.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_consulta_model.dart';
import 'package:app_expedicao/src/repository/expedicao_separar/separar_event_repository.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/pages/common/widget/loading_process_dialog_generic_widget.dart';
import 'package:app_expedicao/src/pages/separarado_carrinhos/separarado_carrinhos_controller.dart';
import 'package:app_expedicao/src/repository/expedicao_separacao_item/separacao_item_event_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_carrinho_percurso/carrinho_percurso_estagio_event_repository.dart';
import 'package:app_expedicao/src/pages/separacao/grid_separacao/separacao_carrinho_grid_controller.dart';
import 'package:app_expedicao/src/pages/common/Identificacao_dialog/identificacao_dialog_view.dart';
import 'package:app_expedicao/src/pages/common/confirmation_dialog/confirmation_dialog_view.dart';
import 'package:app_expedicao/src/pages/common/message_dialog/message_dialog_view.dart';
import 'package:app_expedicao/src/service/carrinho_percurso_estagio_services.dart';
import 'package:app_expedicao/src/service/separacao_adicionar_item_service.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/service/cancelamento_service.dart';
import 'package:app_expedicao/src/app/app_audio_helper.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/app/app_socket_listen_log.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';

class SeparacaoController extends GetxController {
  final RxBool _viewMode = false.obs;

  void setViewMode({bool value = true}) {
    _viewMode.value = value;
    indicator.value = colorIndicator;
  }

  late ExpedicaoCarrinhoPercursoEstagioConsultaModel percursoEstagioConsulta;
  final List<RepositoryEventListenerModel> _pageListerner = [];

  late ProcessoExecutavelModel _processoExecutavel;
  late SepararGridController _separarGridController;
  late SeparadoCarrinhosController _separadoCarrinhosController;
  late SeparacaoCarrinhoGridController _separacaoGridController;
  late SepararConsultaServices _separarConsultaServices;
  Rx<Color> indicator = Colors.white.obs;

  late TextEditingController quantidadeController;
  late TextEditingController displayController;
  late TextEditingController scanController;

  late FocusNode formFocusNode;
  final _closeGuard = DialogCloseGuard();
  late FocusNode quantidadeFocusNode;
  late FocusNode displayFocusNode;
  late FocusNode scanFocusNode;

  bool _isComplit = false;
  bool _processando = false;
  bool get isComplit => _isComplit;

  SeparacaoController(this.percursoEstagioConsulta);

  String get title {
    return _edicaoImpedida || _viewMode.value
        ? 'Separação  - Visualização'
        : 'Separação - Edição';
  }

  String get fullCartName {
    return '${percursoEstagioConsulta.codCarrinho} - ${percursoEstagioConsulta.nomeCarrinho}';
  }

  bool _cancelada = false;
  ExpedicaoSepararConsultaModel? get _documento {
    if (!Get.isRegistered<ExpedicaoSepararConsultaModel>()) return null;
    final doc = Get.find<ExpedicaoSepararConsultaModel>();
    return doc.codEmpresa == percursoEstagioConsulta.codEmpresa &&
            doc.codSepararEstoque == percursoEstagioConsulta.codOrigem &&
            percursoEstagioConsulta.origem == ExpedicaoOrigemModel.separacao
        ? doc
        : null;
  }

  bool get documentoCancelado =>
      _cancelada || _documento?.situacao == ExpedicaoSituacaoModel.cancelada;

  SepararController? get _tela =>
      _documento != null && Get.isRegistered<SepararController>()
      ? Get.find<SepararController>()
      : null;
  int get _revisaoERP => _tela?.revisaoERP ?? 0;
  bool get temporario => _tela?.temporario == true;
  bool get _edicaoImpedida =>
      documentoCancelado ||
      _tela?.bloqueiaCarrinho == true ||
      (_documento != null && _documento!.situacao != 'SEPARANDO');
  void Function()? get tentarNovamente => _tela?.tentarNovamente;
  String get displaySituacao {
    if (documentoCancelado) return 'Separação cancelada. Apenas consulta.';
    return _tela?.avisoERP ?? percursoEstagioConsulta.situacao;
  }

  set setSituacao(String situacao) {
    percursoEstagioConsulta.situacao = situacao;
    indicator.value = colorIndicator;
  }

  void Function()? _removerObservador;

  void _aplicarSituacaoDocumento(String situacao) {
    if (isClosed || _cancelada) return;
    if (situacao == ExpedicaoSituacaoModel.cancelada) {
      _cancelada = true;
      Get.find<AppSocketConfig>().cancelarDocumentoSE(
        percursoEstagioConsulta.codEmpresa,
        percursoEstagioConsulta.codOrigem,
      );
      setViewMode();
      scanController.clear();
      scanFocusNode.unfocus();
      quantidadeFocusNode.unfocus();
      update();
    }
    final doc = _documento;
    if (doc != null) {
      if (ExpedicaoSituacaoModel.retrocedeSeparacao(doc.situacao, situacao)) {
        return;
      }
      doc.situacao = situacao;
    }
    if (doc != null && Get.isRegistered<SepararController>()) {
      final tela = Get.find<SepararController>();
      if (_cancelada) {
        tela.receberCancelamento();
      } else {
        tela.aplicarSituacao(situacao);
      }
    }
    AppSocketListenLog.applied(
      origem: 'SeparacaoController.documento',
      situacao: situacao,
    );
  }

  Color get colorIndicator {
    if (documentoCancelado) return Colors.red;
    if (temporario) return Colors.deepOrange;
    final isComplit = _separarGridController.isComplit();
    if (isComplit) return Colors.green;

    switch (percursoEstagioConsulta.situacao) {
      case ExpedicaoSituacaoModel.cancelada:
        return Colors.red;
      case ExpedicaoSituacaoModel.separado:
        return Colors.green;
      case ExpedicaoSituacaoModel.separando:
        return Colors.blueGrey;
      default:
        return Colors.orange;
    }
  }

  @override
  void onInit() {
    super.onInit();
    Get.lazyPut(() => SeparacaoCarrinhoGridController());

    _separarGridController = Get.find<SepararGridController>();
    _separacaoGridController = Get.find<SeparacaoCarrinhoGridController>();
    _separadoCarrinhosController = Get.find<SeparadoCarrinhosController>();
    _processoExecutavel = Get.find<ProcessoExecutavelModel>();

    scanController = TextEditingController();
    displayController = TextEditingController(text: '');
    quantidadeController = TextEditingController(text: '1,000');

    formFocusNode = FocusNode();
    scanFocusNode = FocusNode();
    quantidadeFocusNode = FocusNode();
    displayFocusNode = FocusNode();

    _separarConsultaServices = SepararConsultaServices(
      codEmpresa: _processoExecutavel.codEmpresa,
      codSepararEstoque: _processoExecutavel.codOrigem,
    );

    _separarGridController.isComplitListiner.listen((value) {
      if (_isComplit != value) {
        _isComplit = value;
        indicator.value = colorIndicator;
      }
    });
  }

  @override
  void onReady() async {
    super.onReady();
    Get.find<AppSocketConfig>().recovery.register(this, _reloadAfterConnection);

    _liteners();
    if (Get.isRegistered<SepararController>()) {
      final tela = Get.find<SepararController>();
      void conferirDocumento() {
        if (isClosed) return;
        if (_edicaoImpedida) {
          scanController.clear();
          quantidadeController.text = '1,000';
          scanFocusNode.unfocus();
          quantidadeFocusNode.unfocus();
        }
        indicator.value = colorIndicator;
        update();
        if (!isClosed && documentoCancelado) {
          _aplicarSituacaoDocumento(ExpedicaoSituacaoModel.cancelada);
        }
      }

      _removerObservador = tela.addListener(conferirDocumento);
      conferirDocumento();
    }
    await _fillGridSeparacaoItens();
    if (isClosed) return;

    if (_viewMode.value) {
      formFocusNode.requestFocus();
    } else {
      _focarLeitor();
    }

    _onRemoveItemSeparacaoGrid();
    _listenFocusNode();
  }

  @override
  void onClose() {
    Get.find<AppSocketConfig>().recovery.unregister(this);
    _removerObservador?.call();
    _viewMode.close();
    scanController.dispose();
    quantidadeController.dispose();
    displayController.dispose();

    formFocusNode.dispose();
    quantidadeFocusNode.dispose();
    displayFocusNode.dispose();
    scanFocusNode.dispose();
    _removeliteners();

    indicator.close();
    if (Get.isRegistered<SeparacaoCarrinhoGridController>()) {
      Get.delete<SeparacaoCarrinhoGridController>();
    }
    super.onClose();
  }

  KeyEventResult handleKeyEvent(AppRawKeyEvent event) {
    if (isRawKeyDown(event)) {
      if (_processando) {
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f7) {
        onSepararTudo();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f8) {
        onReconferirTudo();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f9) {
        btnRegistrarFalta();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f11) {
        onRecuperarItens();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f6) {
        onReopenCarrinho();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f12) {
        onSaveCarrinho();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.escape) {
        onPressedCloseBar();
        return KeyEventResult.handled;
      }

      return KeyEventResult.ignored;
    }

    return KeyEventResult.ignored;
  }

  void onPressedCloseBar() {
    if (!_processando &&
        !isClosed &&
        !_separadoCarrinhosController.processando) {
      _closeGuard.close(context: formFocusNode.context);
    }
  }

  ExpedicaoCarrinhoPercursoEstagioConsultaModel get percursoEstagio =>
      percursoEstagioConsulta;

  void _focarLeitor() {
    if (!isClosed && !viewMode && scanFocusNode.canRequestFocus) {
      scanFocusNode.requestFocus();
    }
  }

  void _listenFocusNode() {
    quantidadeFocusNode.addListener(() {
      quantidadeController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: quantidadeController.text.length,
      );
    });

    displayFocusNode.addListener(() {
      _focarLeitor();
    });
  }

  Future<void> _reloadAfterConnection() async {
    final stages = await CarrinhoPercursoEstagioServices().select(
      QueryBuilder()
          .equals('CodEmpresa', percursoEstagioConsulta.codEmpresa)
          .equals(
            'CodCarrinhoPercurso',
            percursoEstagioConsulta.codCarrinhoPercurso,
          )
          .equals(
            'Item',
            AppHelper.itemSequenceKey(percursoEstagioConsulta.item),
          ),
    );
    if (isClosed) return;
    if (stages.length != 1 ||
        stages.single.codEmpresa != percursoEstagioConsulta.codEmpresa ||
        stages.single.codOrigem != percursoEstagioConsulta.codOrigem ||
        stages.single.origem != percursoEstagioConsulta.origem ||
        stages.single.codCarrinho != percursoEstagioConsulta.codCarrinho ||
        stages.single.codCarrinhoPercurso !=
            percursoEstagioConsulta.codCarrinhoPercurso ||
        !AppHelper.sameGridItem(
          stages.single.item,
          percursoEstagioConsulta.item,
        )) {
      _viewMode.value = true;
      update();
      throw AppError(
        'Não foi possível confirmar o estágio original. Feche o carrinho e confira o documento.',
      );
    }
    setSituacao = stages.single.situacao;
    _viewMode.value =
        documentoCancelado ||
        !(stages.single.situacao == ExpedicaoSituacaoModel.separando ||
            stages.single.situacao == ExpedicaoSituacaoModel.emAndamento ||
            stages.single.situacao == ExpedicaoSituacaoModel.emSeparacao);
    await _fillGridSeparacaoItens(propagarErro: true);
    if (!isClosed) update();
  }

  Future<void> _fillGridSeparacaoItens({bool propagarErro = false}) async {
    try {
      final separar = await _separarConsultaServices.separar();
      if (propagarErro &&
          (separar == null ||
              separar.codEmpresa != percursoEstagioConsulta.codEmpresa ||
              separar.codSepararEstoque != percursoEstagioConsulta.codOrigem)) {
        throw AppError(
          'Não foi possível confirmar o documento do carrinho. Atualize a separação.',
        );
      }
      if (isClosed) return;
      if (separar != null &&
          separar.codEmpresa == percursoEstagioConsulta.codEmpresa &&
          separar.codSepararEstoque == percursoEstagioConsulta.codOrigem &&
          !ExpedicaoSituacaoModel.permiteEdicaoSE(separar.situacao)) {
        _aplicarSituacaoDocumento(separar.situacao);
      }
      final jaCancelada = documentoCancelado;
      final separacaoItens = await _separarConsultaServices.itensSeparacao();

      final separacaoItensFiltrados = separacaoItens
          .where(
            (el) => el.pertenceAoEstagio(
              codEmpresa: percursoEstagioConsulta.codEmpresa,
              codCarrinhoPercurso: percursoEstagioConsulta.codCarrinhoPercurso,
              item: percursoEstagioConsulta.item,
              codCarrinho: percursoEstagioConsulta.codCarrinho,
            ),
          )
          .toList();

      if (isClosed || jaCancelada != documentoCancelado) return;
      _separacaoGridController.replaceAllGrid(separacaoItensFiltrados);
      _isComplit = _separarGridController.isComplit();

      indicator.value = colorIndicator;

      if (separar != null &&
          ExpedicaoSituacaoModel.encerrada(separar.situacao)) {
        _viewMode.value = true;
      }

      if (!isClosed) update();
    } catch (e) {
      if (propagarErro) rethrow;
      if (isClosed) return;
      await MessageDialogView.showError(context: Get.context!, error: e);
    }
  }

  bool get viewMode {
    if (_edicaoImpedida) return true;
    if (Get.isRegistered<ExpedicaoSepararConsultaModel>()) {
      final situacao = Get.find<ExpedicaoSepararConsultaModel>().situacao;
      if (ExpedicaoSituacaoModel.encerrada(situacao)) {
        return true;
      }
    }
    if (percursoEstagioConsulta.situacao == ExpedicaoSituacaoModel.cancelada ||
        percursoEstagioConsulta.situacao == ExpedicaoSituacaoModel.separado) {
      _viewMode.value = true;
    } else if (percursoEstagioConsulta.situacao ==
            ExpedicaoSituacaoModel.separando ||
        percursoEstagioConsulta.situacao ==
            ExpedicaoSituacaoModel.emAndamento ||
        percursoEstagioConsulta.situacao ==
            ExpedicaoSituacaoModel.emSeparacao) {
      _viewMode.value = false;
    }

    return _viewMode.value;
  }

  bool get podeRegistrarFalta {
    if (viewMode) return false;
    if (Get.isRegistered<ExpedicaoSepararConsultaModel>()) {
      final situacao = Get.find<ExpedicaoSepararConsultaModel>().situacao;
      if (ExpedicaoSituacaoModel.encerrada(situacao)) return false;
    }
    return true;
  }

  bool get canReopenCarrinho {
    if (_edicaoImpedida) return false;
    if (!Get.isRegistered<ExpedicaoSepararConsultaModel>()) {
      return false;
    }

    return SeparacaoCarrinhoValidacao.podeReabrir(
      situacaoSeparacao: Get.find<ExpedicaoSepararConsultaModel>().situacao,
      situacaoCarrinho: percursoEstagioConsulta.situacao,
    );
  }

  Future<void> btnRegistrarFalta() async {
    if (!podeRegistrarFalta) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Não é possível registrar falta',
        detail: viewMode
            ? 'O carrinho está em modo de visualização.'
            : 'Não é possível registrar falta nesta situação.',
      );
      _retomarLeitor();
      return;
    }

    final gravou = await FaltaEstoqueDialogView.show(
      context: Get.context!,
      codUsuario: _processoExecutavel.codUsuario,
      codSetorEstoque: _processoExecutavel.codSetorEstoque,
      codCarrinho: percursoEstagioConsulta.codCarrinho,
      codCarrinhoPercurso: percursoEstagioConsulta.codCarrinhoPercurso,
      itemCarrinhoPercurso: percursoEstagioConsulta.item,
    );

    if (gravou == true) {
      if (Get.isRegistered<SepararController>()) {
        await Get.find<SepararController>().recarregarDocumento();
      }
      if (!isClosed) await _fillGridSeparacaoItens();
    }
    _retomarLeitor();
  }

  /// Depois do F9 o modal e a recarga da grade tiram o cursor do leitor.
  void _retomarLeitor() {
    if (isClosed || viewMode) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isClosed || viewMode) return;
      if (scanFocusNode.canRequestFocus) {
        _focarLeitor();
      }
    });
  }

  Future<void> onSubmittedScan(String? value) async {
    if (value != null && !isClosed && !viewMode) await _addItemSeparacao();
  }

  Future<void> onSubmittedQuantity(String? value) async {
    if (value != null && !isClosed && !viewMode) await _addItemSeparacao();
  }

  Future<void> _addItemSeparacao() async {
    final revisao = _revisaoERP;
    try {
      await Get.find<AppSocketConfig>().recovery.beforeMutation();
    } catch (e) {
      if (!isClosed) {
        await MessageDialogView.showError(context: Get.context!, error: e);
      }
      return;
    }
    if (isClosed || viewMode) return;
    if (revisao != _revisaoERP) return;
    final scanValue = scanController.text;
    final textQuantityValue = quantidadeController.text;
    final leitura = AppScanQuantidade.parse(scanValue);

    if (scanValue.isEmpty) {
      AppAudioHelper().play('/error.wav');
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Valor invalido!',
        detail: 'Digite o codigo de barras do produto para fazer a pesquisa!',
      );

      displayController.text = '';
      _focarLeitor();
      return;
    }

    if (leitura.atalhoSemCodigo) {
      AppAudioHelper().play('/error.wav');
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Valor invalido!',
        detail: 'Informe o codigo apos a quantidade, por exemplo 5*12345.',
      );

      displayController.text = '';
      _focarLeitor();
      return;
    }

    if (leitura.atalhoQuantidadeInvalida) {
      AppAudioHelper().play('/error.wav');
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Valor invalido!',
        detail: 'A quantidade do atalho deve ser maior que zero.',
      );

      displayController.text = '';
      _focarLeitor();
      return;
    }

    if (!leitura.usouAtalho && textQuantityValue.isEmpty) {
      AppAudioHelper().play('/error.wav');
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Valor invalido!',
        detail: 'Digite a quantidade do produto para fazer a separação!',
      );

      quantidadeController.text = '1,000';
      quantidadeFocusNode.requestFocus();
      return;
    }

    final scanText = leitura.codigo;
    final unidade = _separarGridController.findUnidadeByCodigo(scanText);
    final escala = leitura.quantidadeSeparacao(
      textQuantityValue,
      fator: unidade?.fatorConversao ?? '1',
      multiplicar: unidade == null || unidade.tipoFatorConversao == 'M',
    );
    if (escala == null) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Quantidade inválida',
        detail: 'Informe um valor positivo com até 14 dígitos inteiros e 4 casas decimais. A conversão de unidade também deve respeitar esse limite, sem arredondamento.',
      );
      _focarLeitor();
      return;
    }
    final contrato = FaltaEstoqueQuantidade.deEscala4Int(escala);
    final itemSepararConsulta = _separarGridController.linhaParaScan(
      scanText,
      escala,
    );

    if (itemSepararConsulta == null) {
      AppAudioHelper().play('/error.wav');
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Produto não encontrado!',
        detail: 'Este produto não esta na lista de separação!',
      );

      displayController.text = '';
      _focarLeitor();
      scanController.clear();
      return;
    }

    if (!AppHelper.setorPermitido(
      _processoExecutavel.codSetorEstoque,
      itemSepararConsulta.codSetorEstoque,
    )) {
      AppAudioHelper().play('/error.wav');
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Produto fora do setor estoque!',
        detail: 'Este produto não esta no seu setor de setor estoque!',
      );

      displayController.text = '';
      _focarLeitor();
      scanController.clear();
      return;
    }

    final carrinhoPercursoAdicionarItemService = SeparacaoAdicionarItemService(
      percursoEstagioConsulta: percursoEstagioConsulta,
    );

    if (!itemSepararConsulta.comportaEscala4(escala)) {
      AppAudioHelper().play('/error.wav');
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Quantidade invalida!',
        detail: itemSepararConsulta.temFaltaRegistrada
            ? 'A quantidade informada ${FaltaEstoqueQuantidade.paraExibicao(contrato)} mais a falta de estoque ultrapassa a quantidade a separar.'
            : 'A quantidade informada ${FaltaEstoqueQuantidade.paraExibicao(contrato)}, é maior que a quantidade a separar!',
      );

      quantidadeController.text = '1,000';

      scanController.clear();
      _focarLeitor();

      return;
    }

    //ADD ITEM DATABASE
    try {
      final separacaoItemConsulta = await carrinhoPercursoAdicionarItemService
          .add(
            codProduto: itemSepararConsulta.codProduto,
            codUnidadeMedida: itemSepararConsulta.codUnidadeMedida,
            quantidade: contrato,
          );

      if (isClosed || viewMode) return;
      if (separacaoItemConsulta == null) {
        AppAudioHelper().play('/error.wav');
        await MessageDialogView.show(
          canCloseWindow: false,
          context: Get.context!,
          message: 'Não foi possível adicionar o item',
          detail: 'O servidor não devolveu o item separado. Tente novamente. Se o problema continuar, verifique a conexão.',
        );

        displayController.text = '';
        _focarLeitor();
        scanController.clear();
        return;
      }

      displayController.text = itemSepararConsulta.nomeProduto;
      _separacaoGridController.addGrid(separacaoItemConsulta);

      scanController.clear();
      final repetido =
          _separarGridController.itens
              .where(
                (linha) => linha.codProduto == itemSepararConsulta.codProduto,
              )
              .length >
          1;
      if (repetido || !_separarGridController.itens.contains(itemSepararConsulta)) {
        // O scan SP identifica o produto. A distribuição física vem da API.
        final linhas = await _separarConsultaServices.itensSaparar();
        if (isClosed || viewMode) return;
        _separarGridController.updateAllGrid(linhas);
      } else {
        _separarGridController.updateGrid(
          itemSepararConsulta.somarFisico(separacaoItemConsulta.quantidadeEscala4),
        );
      }
      _separarGridController.highlightItem(
        itemSepararConsulta.item,
        scrollMain: false,
      );

      _separacaoGridController.setSelectedRow(
        _separacaoGridController.findIndexItem(separacaoItemConsulta.item),
        scroll: false,
      );

      scanController.clear();
      quantidadeController.text = '1,000';
      _focarLeitor();

      AppAudioHelper().play('/success.wav');
    } catch (e) {
      if (isClosed || viewMode) return;
      AppAudioHelper().play('/error.wav');
      await MessageDialogView.showError(context: Get.context!, error: e);
      _focarLeitor();
    }
  }

  Future<void> _cancelarFalta(ExpedicaoSeparacaoItemModel marca) async {
    final revisao = _revisaoERP;
    if (_processando) return;
    _processando = true;
    final remocao = SeparacaoRemoverItemService(
      percursoEstagioConsulta: percursoEstagioConsulta,
    );
    try {
      final faltas = await LoadingProcessDialogGenericWidget.show(
        context: Get.context!,
        process: () =>
            remocao.prepararQuebras(_processoExecutavel, marcas: [marca]),
      );
      if (isClosed || !podeRegistrarFalta) return;
      final confirmou = await ConfirmationDialogView.show(
        context: Get.context!,
        message: 'Cancelar falta de estoque?',
        detail: faltas.single.resumo,
      );
      if (revisao != _revisaoERP ||
          confirmou != true ||
          isClosed ||
          !podeRegistrarFalta) {
        return;
      }
      await LoadingProcessDialogGenericWidget.show(
        context: Get.context!,
        process: () =>
            runSocketMutation(() => remocao.cancelarQuebra(faltas.single)),
      );
    } catch (_) {
      // O diálogo informa o erro. Não repetir com uma nova versão.
    } finally {
      try {
        if (!isClosed && Get.isRegistered<SepararController>()) {
          await Get.find<SepararController>().recarregarDocumento();
        }
        if (!isClosed) await _fillGridSeparacaoItens();
      } catch (erro) {
        if (!isClosed) {
          await MessageDialogView.showError(context: Get.context!, error: erro);
        }
      } finally {
        _processando = false;
        _retomarLeitor();
      }
    }
  }

  Future<void> _onRemoveItemSeparacaoGrid() async {
    _separacaoGridController.onPressedRemoveItem = (el) async {
      if (viewMode) {
        await MessageDialogView.show(
          context: Get.context!,
          message: 'Não é possivel remover!',
          detail: 'O carrinho esta em modo de visualização..',
        );

        return;
      }

      if (!AppHelper.setorPermitido(
        _processoExecutavel.codSetorEstoque,
        el.codSetorEstoque,
      )) {
        await MessageDialogView.show(
          context: Get.context!,
          message: 'Não é possivel remover!',
          detail: 'O produto não esta no seu setor estoque!',
        );

        return;
      }

      if (ExpedicaoItemSituacaoModel.isQuebra(el.situacao)) {
        await _cancelarFalta(ExpedicaoSeparacaoItemModel.fromConsulta(el));
        return;
      }
      final revisao = _revisaoERP;
      final bool? confirmation = await ConfirmationDialogView.show(
        context: Get.context!,
        message: 'Deseja realmente excluir o item?',
        detail: 'O item será removido do carrinho.',
      );

      if (revisao == _revisaoERP &&
          confirmation == true &&
          !isClosed &&
          !viewMode) {
        try {
          await LoadingProcessDialogGenericWidget.show<bool>(
            context: Get.context!,
            process: () => runSocketMutation(() async {
              await SeparacaoRemoverItemService(
                percursoEstagioConsulta: percursoEstagioConsulta,
              ).remove(el);
              await _relerAposAlteracao();
              return true;
            }),
          );
        } catch (_) {
          await _recarregarAposFalha();
        }
      }
      if (isClosed) return;
      if (scanFocusNode.canRequestFocus) {
        _focarLeitor();
      }
    };
  }

  Future<void> _relerAposAlteracao() async {
    final recovery = Get.find<AppSocketConfig>().recovery;
    if (recovery.needsRefresh) {
      await recovery.refresh();
      return;
    }
    if (Get.isRegistered<SepararController>()) {
      await Get.find<SepararController>().recarregarDocumento();
    }
    if (!isClosed) await _reloadAfterConnection();
  }

  Future<void> _recarregarAposFalha() async {
    final recovery = Get.find<AppSocketConfig>().recovery;
    recovery.invalidate();
    try {
      await recovery.refresh();
    } catch (e) {
      AppSocketListenLog.error('SeparacaoController.recarregar', e);
    }
  }

  Future<void> onSepararTudo() => _executarLote(reconferir: false);

  Future<void> onReconferirTudo() => _executarLote(reconferir: true);

  Future<void> _executarLote({required bool reconferir}) async {
    final revisao = _revisaoERP;
    if (_processando || isClosed) return;
    _processando = true;
    final recovery = Get.find<AppSocketConfig>().recovery;
    try {
      if (viewMode) {
        await MessageDialogView.show(
          context: Get.context!,
          message: 'O carrinho está em modo de visualização.',
          detail: 'Abra o carrinho para edição antes de continuar.',
        );
        return;
      }
      try {
        await recovery.beforeMutation();
      } catch (erro) {
        if (!isClosed) {
          await MessageDialogView.showError(context: Get.context!, error: erro);
        }
        return;
      }
      if (isClosed || viewMode) return;
      final alvo = percursoEstagioConsulta;
      final visiveis = _separacaoGridController.itens.toList();
      final lote = await LoadingProcessDialogGenericWidget.show<LoteSeparacao>(
        context: Get.context!,
        process: () => LoteSeparacao.preparar(
          alvo,
          reconferir: reconferir,
          visiveis: visiveis,
          atualizarTelas: _relerAposAlteracao,
          revisar: Get.find<SepararController>().revisarLote,
        ),
      );
      if (isClosed || viewMode || alvo != percursoEstagioConsulta) return;
      final confirmation = await IdentificacaoDialogView.show(
        context: Get.context!,
      );
      if (revisao != _revisaoERP ||
          confirmation == null ||
          isClosed ||
          viewMode ||
          alvo != percursoEstagioConsulta) {
        return;
      }
      await LoadingProcessDialogGenericWidget.show<bool>(
        context: Get.context!,
        process: () => runSocketMutation(() async {
          await lote.executar();
          return true;
        }),
      );
    } on LoteSemItens {
      // A consulta encerrou sem candidatos e sem escrita. O aviso já foi exibido.
      return;
    } catch (_) {
      await _recarregarAposFalha();
    } finally {
      _processando = false;
      _focarLeitor();
    }
  }

  Future<void> onRecuperarItens() async {
    final revisao = _revisaoERP;
    if (_processando || isClosed) return;
    _processando = true;
    try {
      if (viewMode) {
        await MessageDialogView.show(
          context: Get.context!,
          message: 'O carrinho está em modo de visualização.',
          detail: 'Abra o carrinho para edição antes de recuperar os itens.',
        );
        return;
      }
      if (await RevisaoRecuperacaoDialog.tratarPendencia()) return;
      final alvo = percursoEstagioConsulta;
      final usuario = _processoExecutavel.codUsuario;
      final contexto = PercursoSeparacao(
        _processoExecutavel.codEmpresa,
        _processoExecutavel.codOrigem,
      );
      final preparacao =
          await LoadingProcessDialogGenericWidget.show<RecuperacaoPreparada>(
            context: Get.context!,
            process: () => contexto.prepararRecuperacao(
              revisar: RevisaoRecuperacaoDialog.mostrar,
              confirmarLeitura: RevisaoRecuperacaoDialog.confirmarLeitura,
              socket: Get.find<AppSocketConfig>(),
              usuario: usuario,
              carrinho: alvo.codCarrinho,
              destino: alvo,
              situacaoEsperada: 'SEPARANDO',
              diretorio: Get.isRegistered<SepararController>()
                  ? Get.find<SepararController>().diretorioPendencias
                  : null,
            ),
          );
      if (isClosed ||
          viewMode ||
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
      await LoadingProcessDialogGenericWidget.show<bool>(
        context: Get.context!,
        process: () => runSocketMutation(
          () => preparacao.confirmar(
            antesDeEnviar: () {
              if (isClosed ||
                  viewMode ||
                  revisao != _revisaoERP ||
                  alvo != percursoEstagioConsulta ||
                  alvo.situacao != 'SEPARANDO' ||
                  _processoExecutavel.codUsuario != usuario ||
                  _processoExecutavel.codOrigem != contexto.documento ||
                  _processoExecutavel.codEmpresa != contexto.empresa ||
                  alvo.codCarrinho != preparacao.previa.carrinho ||
                  alvo.codCarrinhoPercurso !=
                      preparacao.previa.chave['CodCarrinhoPercurso'] ||
                  alvo.item.padLeft(5, '0') !=
                      preparacao.previa.chave['ItemCarrinhoPercurso']) {
                throw AppError(
                  '[50092] O carrinho mudou. Confira a separação antes de recuperar os itens.',
                );
              }
            },
            atualizar: (_) async {
              if (isClosed) {
                throw AppError('Reabra o carrinho para conferir os itens.');
              }
              await _relerAposAlteracao();
            },
          ),
        ),
      );
    } catch (_) {
      // Se a revisão já foi exibida, não recriar o bloqueio a cada F11.
      try {
        if (!isClosed) await _relerAposAlteracao();
      } catch (erro) {
        Get.find<AppSocketConfig>().recovery.invalidate();
        AppSocketListenLog.error('SeparacaoController.recuperarItens', erro);
      }
    } finally {
      _processando = false;
      _focarLeitor();
    }
  }

  Future<void> onSaveCarrinho() async {
    if (viewMode) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Não é possível salvar!',
        detail: 'O carrinho está em modo de visualização.',
      );
      return;
    }

    final result = await _separadoCarrinhosController.saveCart(
      percursoEstagioConsulta,
    );

    if (result && !isClosed) {
      _closeGuard.close(context: formFocusNode.context);
    }
  }

  Future<void> onReopenCarrinho() async {
    if (!canReopenCarrinho) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Não é possível reabrir!',
        detail: 'Só é possível reabrir um carrinho finalizado enquanto a separação estiver em andamento.',
      );
      return;
    }

    final result = await _separadoCarrinhosController.reopenCart(
      percursoEstagioConsulta,
    );

    if (result && !isClosed && !documentoCancelado) {
      percursoEstagioConsulta = percursoEstagioConsulta.reabrir();
      _viewMode.value = false;
      indicator.value = colorIndicator;
      update();
    }
  }

  void _liteners() {
    const uuid = Uuid();
    final carrinhoPercursoEvent =
        CarrinhoPercursoEstagioEventRepository.instancia;

    final separacaoItemEvent = SeparacaoItemEventRepository.instancia;
    final separarEvent = SepararEventRepository.instancia;

    final updateCarrinhoPercurso = RepositoryEventListenerModel(
      id: uuid.v4(),
      event: Event.update,
      allEvent: true,
      callback: (data) async {
        if (isClosed || documentoCancelado) return;
        final propriaSessao = AppSocketListenLog.isOwnSession(
          envelopeSession: data.session,
          socketId: Get.find<AppSocketConfig>().sessionId,
        );

        for (var el in data.mutation) {
          if (isClosed || documentoCancelado) return;
          late final ExpedicaoCarrinhoPercursoEstagioConsultaModel itemConsulta;
          try {
            itemConsulta =
                ExpedicaoCarrinhoPercursoEstagioConsultaModel.fromJson(el);
          } catch (error) {
            AppSocketListenLog.error('SeparacaoController.carrinho', error);
            continue;
          }

          if (itemConsulta.codEmpresa != percursoEstagioConsulta.codEmpresa ||
              itemConsulta.origem != percursoEstagioConsulta.origem ||
              itemConsulta.codOrigem != percursoEstagioConsulta.codOrigem ||
              itemConsulta.codCarrinho != percursoEstagioConsulta.codCarrinho ||
              itemConsulta.codCarrinhoPercurso !=
                  percursoEstagioConsulta.codCarrinhoPercurso ||
              itemConsulta.item != percursoEstagioConsulta.item) {
            continue;
          }

          setSituacao = itemConsulta.situacao;
          AppSocketListenLog.applied(
            origem: 'SeparacaoController.carrinho',
            situacao: itemConsulta.situacao,
            extra:
                'carrinho=${itemConsulta.codCarrinho} item=${itemConsulta.item} propriaSessao=$propriaSessao',
          );

          if (itemConsulta.situacao == ExpedicaoSituacaoModel.separando ||
              itemConsulta.situacao == ExpedicaoSituacaoModel.emAndamento ||
              itemConsulta.situacao == ExpedicaoSituacaoModel.emSeparacao) {
            _viewMode.value = false;
            update();
          }

          if (itemConsulta.situacao == ExpedicaoSituacaoModel.separado) {
            _viewMode.value = true;
            update();

            if (!propriaSessao) {
              await MessageDialogView.show(
                context: Get.context!,
                message: 'Carrinho finalizado!',
                detail:
                    'finalizado pelo usuario ${itemConsulta.nomeUsuarioFinalizacao}!',
              );
            }
          }

          if (itemConsulta.situacao == ExpedicaoSituacaoModel.cancelada) {
            _viewMode.value = true;
            update();

            if (!propriaSessao) {
              final cancelamentos = await CancelamentoService()
                  .selectOrigemWithItem(
                    codEmpresa: itemConsulta.codEmpresa,
                    origem: ExpedicaoOrigemModel.carrinhoPercurso,
                    codOrigem: itemConsulta.codCarrinhoPercurso,
                    itemOrigem: itemConsulta.item,
                  );

              if (isClosed || documentoCancelado) return;
              if (cancelamentos != null) {
                await MessageDialogView.show(
                  context: Get.context!,
                  message: 'Carrinho cancelado!',
                  detail:
                      'Cancelado pelo usuario: ${cancelamentos.nomeUsuarioCancelamento}!',
                );
              } else {
                await MessageDialogView.show(
                  context: Get.context!,
                  message: 'Carrinho cancelado!',
                  detail: 'O carrinho cancelado. Não possivel identificar usuario cancelamento!',
                );
              }
            }
          }

          update();
        }
      },
    );

    final insertSeparacaoItem = RepositoryEventListenerModel(
      id: uuid.v4(),
      event: Event.insert,
      allEvent: false,
      callback: (data) async {
        if (isClosed || documentoCancelado) return;
        for (var el in data.mutation) {
          final itemConsulta = ExpedicaSeparacaoItemConsultaModel.fromJson(el);
          if (AppSocketListenLog.isOwnSession(
            envelopeSession: data.session,
            socketId: Get.find<AppSocketConfig>().sessionId,
            rowSessionId: itemConsulta.sessionId,
          )) {
            continue;
          }
          if (itemConsulta.codEmpresa == percursoEstagioConsulta.codEmpresa &&
              ExpedicaoOrigemModel.separacao ==
                  percursoEstagioConsulta.origem &&
              itemConsulta.codSepararEstoque ==
                  percursoEstagioConsulta.codOrigem &&
              itemConsulta.codCarrinho == percursoEstagioConsulta.codCarrinho) {
            final alreadyInGrid = _separacaoGridController.itens.any(
              (el) => AppHelper.sameGridItem(el.item, itemConsulta.item),
            );
            if (alreadyInGrid) {
              continue;
            }

            _separacaoGridController.addGrid(itemConsulta);
          }
        }
      },
    );

    final deleteSeparacaoItem = RepositoryEventListenerModel(
      id: uuid.v4(),
      event: Event.delete,
      allEvent: false,
      callback: (data) async {
        if (isClosed || documentoCancelado) return;
        for (var el in data.mutation) {
          // A exclusão de QE já aciona releitura integral no socket.
          if (el['Situacao'] == 'QE' ||
              el['CodEmpresa'] != percursoEstagioConsulta.codEmpresa ||
              el['CodSepararEstoque'] != percursoEstagioConsulta.codOrigem ||
              el['CodCarrinhoPercurso'] != percursoEstagioConsulta.codCarrinhoPercurso ||
              !AppHelper.sameGridItem(el['ItemCarrinhoPercurso'], percursoEstagioConsulta.item)) {
            continue;
          }
          final sep = ExpedicaSeparacaoItemConsultaModel.fromJson(el);
          _separacaoGridController.removeGrid(sep);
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

          if (codEmpresa != percursoEstagioConsulta.codEmpresa ||
              codSepararEstoque != percursoEstagioConsulta.codOrigem ||
              percursoEstagioConsulta.origem !=
                  ExpedicaoOrigemModel.separacao ||
              situacao == null) {
            continue;
          }

          if (isClosed || _cancelada) return;
          _aplicarSituacaoDocumento(situacao);
          if (_cancelada && !Get.isRegistered<SepararController>()) {
            final recovery = Get.find<AppSocketConfig>().recovery;
            recovery.invalidate();
            recovery.refresh().catchError((Object erro) {
              AppSocketListenLog.error(
                'SeparacaoController.cancelamentoERP',
                erro,
              );
            });
          }

          if (ExpedicaoSituacaoModel.encerrada(situacao)) {
            setViewMode();
          }

          update();
        }
      },
    );

    carrinhoPercursoEvent.addListener(updateCarrinhoPercurso);
    separacaoItemEvent.addListener(insertSeparacaoItem);
    separacaoItemEvent.addListener(deleteSeparacaoItem);
    separarEvent.addListener(separar);

    _pageListerner.add(updateCarrinhoPercurso);
    _pageListerner.add(insertSeparacaoItem);
    _pageListerner.add(deleteSeparacaoItem);
    _pageListerner.add(separar);
  }

  void _removeliteners() {
    final carrinhoPercursoEvent =
        CarrinhoPercursoEstagioEventRepository.instancia;
    final separacaoItemEvent = SeparacaoItemEventRepository.instancia;
    final separarEvent = SepararEventRepository.instancia;

    carrinhoPercursoEvent.removeListeners(_pageListerner);
    separacaoItemEvent.removeListeners(_pageListerner);
    separarEvent.removeListeners(_pageListerner);
    _pageListerner.clear();
  }
}
