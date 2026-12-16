import 'package:get/get.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../conferir/conferir_controller.dart';

import 'package:app_expedicao/src/model/expedicao_situacao_model.dart';
import 'package:app_expedicao/src/pages/common/widget/loading_process_dialog_generic_widget.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_agrupamento_consulta_model.dart';
import 'package:app_expedicao/src/pages/carrinho_agrupar/grid/carrinhos_agrupar_grid_controller.dart';
import 'package:app_expedicao/src/service/carrinho_percurso_estagio_agrupar_service.dart';
import 'package:app_expedicao/src/pages/common/message_dialog/message_dialog_view.dart';
import 'package:app_expedicao/src/app/app_dialog_close.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';

class CarrinhosAgruparController extends GetxController {
  late FocusNode formFocusNode;
  final _closeGuard = DialogCloseGuard();
  final RxBool _viewMode = false.obs;
  bool _processando = false;

  ExpedicaoCarrinhoPercursoAgrupamentoConsultaModel carrinhoPercursoAgrupamento;
  bool _pronto = false;
  int _revisao = 0;
  Future<void> _fila = Future.value();

  late CarrinhosAgruparGridController _carrinhosAgruparGridController;
  late CarrinhoPercursoEstagioAgruparService _carrinhoAgruparService;

  bool get viewMode => _viewMode.value;

  String get title => viewMode
      ? 'Visualizar - Agrupar Carrinhos'
      : 'Incluir - Agrupar Carrinhos';

  final controllerNomeCarrinho = TextEditingController();
  final controllerCodigoBarras = TextEditingController();
  final controllerCarrinhoSituacao = TextEditingController();
  final controllerScanCarrinho = TextEditingController();
  final focusScanCarrinho = FocusNode();

  CarrinhosAgruparController(
    this.carrinhoPercursoAgrupamento, [
    bool viewMode = false,
  ]) {
    _viewMode.value = viewMode;
  }

  @override
  void onInit() {
    formFocusNode = FocusNode();
    _carrinhosAgruparGridController = CarrinhosAgruparGridController();
    Get.put(_carrinhosAgruparGridController);

    _carrinhoAgruparService = CarrinhoPercursoEstagioAgruparService(
      codEmpresa: carrinhoPercursoAgrupamento.codEmpresa,
      codCarrinhoPercurso: carrinhoPercursoAgrupamento.codCarrinhoPercurso,
    );

    controllerNomeCarrinho.text = carrinhoPercursoAgrupamento.nomeCarrinho;
    controllerCodigoBarras.text =
        carrinhoPercursoAgrupamento.codigoBarrasCarrinho;
    controllerCarrinhoSituacao.text = carrinhoPercursoAgrupamento.situacao;

    _evetsCarrinhoGrid();
    super.onInit();
  }

  @override
  void onReady() {
    super.onReady();
    Get.find<AppSocketConfig>().recovery.register(this, _reloadAfterConnection);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (isClosed) return;
      try {
        await _reloadAfterConnection();
      } catch (e) {
        if (isClosed) return;
        Get.find<AppSocketConfig>().recovery.invalidate();
        await MessageDialogView.showError(context: Get.context!, error: e);
        return;
      }
      if (isClosed) return;
      if (viewMode) {
        return;
      }

      if (focusScanCarrinho.canRequestFocus) {
        focusScanCarrinho.requestFocus();
      }
    });
  }

  @override
  void onClose() {
    Get.find<AppSocketConfig>().recovery.unregister(this);
    controllerNomeCarrinho.dispose();
    controllerCodigoBarras.dispose();
    controllerCarrinhoSituacao.dispose();
    controllerScanCarrinho.dispose();
    focusScanCarrinho.dispose();
    formFocusNode.dispose();
    Get.delete<CarrinhosAgruparGridController>();
    _viewMode.close();
    super.onClose();
  }

  KeyEventResult handleKeyEvent(AppRawKeyEvent event) {
    if (isRawKeyDown(event)) {
      if (_processando) {
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.escape ||
          event.logicalKey == LogicalKeyboardKey.f12) {
        onPressedCloseBar();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f7) {
        onAgruparTudo();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f8) {
        onDesabruparTudo();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f6) {
        onAgruparLinha();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.delete) {
        if (focusScanCarrinho.hasFocus) {
          return KeyEventResult.ignored;
        }

        onDesagruparLinha();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f4 ||
          event.logicalKey == LogicalKeyboardKey.f5 ||
          event.logicalKey == LogicalKeyboardKey.f9 ||
          event.logicalKey == LogicalKeyboardKey.f10) {
        return KeyEventResult.handled;
      }

      return KeyEventResult.ignored;
    }

    return KeyEventResult.ignored;
  }

  Future<void> _reloadAfterConnection() {
    _pronto = false;
    final revisao = ++_revisao;
    final leitura = _fila.then((_) async {
      if (isClosed) return;
      final dados = await _carrinhoAgruparService.ler(
        carrinhoPercursoAgrupamento,
      );
      final aberto = await _carrinhoAgruparService.aberto();
      if (isClosed || revisao != _revisao) return;
      final destino = dados.destino;
      carrinhoPercursoAgrupamento = destino;
      controllerNomeCarrinho.text = destino.nomeCarrinho;
      controllerCodigoBarras.text = destino.codigoBarrasCarrinho;
      controllerCarrinhoSituacao.text = destino.situacao;
      if (!aberto || destino.situacao != 'CONFERIDO') _viewMode.value = true;
      _carrinhosAgruparGridController.removeAllGrid();
      if (destino.codCarrinhoAgrupador == null) {
        _carrinhosAgruparGridController.addAllGrid(dados.linhas);
      }
      _carrinhosAgruparGridController.update();
      _carrinhosAgruparGridController.highlightFirstRow();
      _pronto = true;
      update();
    });
    _fila = leitura.catchError((Object _) {});
    return leitura;
  }

  Future<void> atualizarAgrupamento() => _reloadAfterConnection();

  Future<void> onSubmittedScan(String? value) async {
    if (_processando) {
      return;
    }

    if (viewMode) {
      return;
    }

    final codigoBarras = value?.trim() ?? '';
    if (codigoBarras.isEmpty) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Valor invalido!',
        detail: 'Digite o codigo de barras do para fazer a pesquisa!',
      );

      focusScanCarrinho.requestFocus();
      controllerScanCarrinho.clear();
      return;
    }

    final carrinhoAgrupar = _carrinhosAgruparGridController.findCodigoBarras(
      codigoBarras,
    );

    if (carrinhoAgrupar == null) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho não encontrado!',
        detail: 'Carrinho não encontrado na lista de carrinhos disponiveis para agrupamento!',
      );

      focusScanCarrinho.requestFocus();
      controllerScanCarrinho.clear();
      return;
    }

    if (carrinhoAgrupar.situacao == ExpedicaoSituacaoModel.agrupado) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho já agrupado!',
        detail: 'Carrinho já foi agrupado!',
      );

      focusScanCarrinho.requestFocus();
      controllerScanCarrinho.clear();
      return;
    }

    if (carrinhoAgrupar.situacao != ExpedicaoSituacaoModel.conferido) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho ${carrinhoAgrupar.situacao.toLowerCase()}!',
        detail:
            'Não é possível agrupar um carrinho que esteja ${carrinhoAgrupar.situacao}!',
      );

      focusScanCarrinho.requestFocus();
      controllerScanCarrinho.clear();
      return;
    }

    await _addItemGroup(carrinhoAgrupar);
    if (isClosed) return;
    controllerScanCarrinho.clear();
    focusScanCarrinho.requestFocus();
  }

  Future<void> onAgruparTudo() async {
    if (_processando) {
      return;
    }

    if (viewMode) {
      MessageDialogView.show(
        context: Get.context!,
        message: 'Operação não permitida!',
        detail: 'Operação não permitida em modo de visualização!',
      );

      return;
    }

    final itensAgrupar = _carrinhosAgruparGridController.itens
        .where((el) => el.situacao == ExpedicaoSituacaoModel.conferido)
        .where((el) => el.carrinhoAgrupador == 'N')
        .toList();

    if (itensAgrupar.isEmpty) {
      MessageDialogView.show(
        context: Get.context!,
        message: 'Nenhum carrinho para agrupar!',
        detail: 'Não existe carrinhos para serem agrupados na lista!',
      );

      return;
    }

    await _executar(itensAgrupar, desfazer: false, todos: true);
  }

  void onPressedCloseBar() {
    if (!_processando && !isClosed) {
      _closeGuard.close(context: formFocusNode.context);
    }
  }

  Future<void> onDesabruparTudo() async {
    if (_processando) {
      return;
    }

    if (viewMode) {
      MessageDialogView.show(
        context: Get.context!,
        message: 'Operação não permitida!',
        detail: 'Operação não permitida em modo de visualização!',
      );

      return;
    }

    final itensAgrupar = _carrinhosAgruparGridController.itens
        .where((el) => el.situacao == ExpedicaoSituacaoModel.agrupado)
        .toList();

    if (itensAgrupar.isEmpty) {
      MessageDialogView.show(
        context: Get.context!,
        message: 'Nenhum carrinho encontrado!',
        detail: 'Não existe carrinhos para serem desagrupado na lista!',
      );

      return;
    }

    await _executar(itensAgrupar, desfazer: true, todos: true);
  }

  Future<void> onAgruparLinha() async {
    if (_processando) {
      return;
    }

    if (viewMode) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Operação não permitida!',
        detail: 'Operação não permitida em modo de visualização!',
      );
      return;
    }

    final item = _carrinhoParaAtalhoAgrupar();
    if (item == null) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Nenhum carrinho!',
        detail: 'Não existe carrinho conferido para agrupar.',
      );
      return;
    }

    if (item.situacao != ExpedicaoSituacaoModel.conferido) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho ${item.situacao.toLowerCase()}!',
        detail:
            'Não é possível agrupar um carrinho que esteja ${item.situacao}!',
      );
      return;
    }

    await _addItemGroup(item);
  }

  Future<void> onDesagruparLinha() async {
    if (_processando) {
      return;
    }

    if (viewMode) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Operação não permitida!',
        detail: 'Operação não permitida em modo de visualização!',
      );
      return;
    }

    final item = _carrinhoParaAtalhoDesagrupar();
    if (item == null) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Nenhum carrinho!',
        detail: 'Não existe carrinho agrupado para desagrupar.',
      );
      return;
    }

    if (item.situacao != ExpedicaoSituacaoModel.agrupado) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho ${item.situacao.toLowerCase()}!',
        detail:
            'Não é possível desagrupar um carrinho que esteja ${item.situacao}!',
      );
      return;
    }

    await _removeItemGroup(item);
  }

  ExpedicaoCarrinhoPercursoAgrupamentoConsultaModel?
  _carrinhoParaAtalhoAgrupar() {
    final itens = _carrinhosAgruparGridController.itens;
    if (itens.isEmpty) {
      return null;
    }

    final selecionado = _carrinhosAgruparGridController.selectedItem;
    if (selecionado != null) {
      return selecionado;
    }

    final conferidos = itens.where(
      (el) => el.situacao == ExpedicaoSituacaoModel.conferido,
    );
    if (conferidos.isNotEmpty) {
      return conferidos.first;
    }

    return itens.first;
  }

  ExpedicaoCarrinhoPercursoAgrupamentoConsultaModel?
  _carrinhoParaAtalhoDesagrupar() {
    final itens = _carrinhosAgruparGridController.itens;
    if (itens.isEmpty) {
      return null;
    }

    final selecionado = _carrinhosAgruparGridController.selectedItem;
    if (selecionado != null) {
      return selecionado;
    }

    final agrupados = itens.where(
      (el) => el.situacao == ExpedicaoSituacaoModel.agrupado,
    );
    if (agrupados.isNotEmpty) {
      return agrupados.first;
    }

    return itens.first;
  }

  void _evetsCarrinhoGrid() {
    _carrinhosAgruparGridController.onPressedRemove = (item) async {
      if (item.situacao != ExpedicaoSituacaoModel.agrupado) return;
      _removeItemGroup(item);
    };

    _carrinhosAgruparGridController.onPressedGroup = (item) async {
      if (item.situacao != ExpedicaoSituacaoModel.conferido) return;
      _addItemGroup(item);
    };
  }

  Future<void> _removeItemGroup(
    ExpedicaoCarrinhoPercursoAgrupamentoConsultaModel item,
  ) => _executar([item], desfazer: true, todos: false);
  Future<void> _addItemGroup(
    ExpedicaoCarrinhoPercursoAgrupamentoConsultaModel item,
  ) => _executar([item], desfazer: false, todos: false);

  Future<void> _executar(
    List<ExpedicaoCarrinhoPercursoAgrupamentoConsultaModel> origens, {
    required bool desfazer,
    required bool todos,
  }) async {
    if (_processando || viewMode || !_pronto || isClosed) return;
    _processando = true;
    final destino = carrinhoPercursoAgrupamento;
    final revisao = _revisao;
    final recovery = Get.find<AppSocketConfig>().recovery;
    final revisando = recovery.blocksMutation;
    try {
      await LoadingProcessDialogGenericWidget.show<bool>(
        context: Get.context!,
        process: () async {
          await _carrinhoAgruparService.executar(
            destino: destino,
            origens: origens,
            desfazer: desfazer,
            todos: todos,
            ativo: () => !isClosed && !viewMode && revisao == _revisao,
            atualizar: () =>
                Get.find<ConferirController>().atualizarAgrupamento(),
          );
          return true;
        },
      );
    } catch (_) {
      // A mensagem original já foi apresentada pelo loading.
      if (revisando) return;
      recovery.invalidate();
      try {
        await recovery.refresh();
      } catch (_) {
        // Mantém o bloqueio até a próxima leitura completa.
      }
    } finally {
      _processando = false;
    }
  }
}
