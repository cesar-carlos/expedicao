import 'dart:async';

import 'package:get/get.dart';
import 'package:uuid/uuid.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:app_expedicao/src/app/app_dialog.dart';
import 'package:app_expedicao/src/app/app_dialog_close.dart';
import 'package:app_expedicao/src/model/expedicao_origem_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_situacao_model.dart';
import 'package:app_expedicao/src/pages/common/widget/message_dialog_widget.dart';
import 'package:app_expedicao/src/pages/common/message_dialog/message_dialog_view.dart';
import 'package:app_expedicao/src/service/conferencia_situacao_carrinho_service.dart';
import 'package:app_expedicao/src/repository/expedicao_carrinhos/carrinho_consulta_repository.dart';
import 'package:app_expedicao/src/pages/common/carrinho_dialog/model/carrinho_dialog_view_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_consulta_model.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';

class CarrinhoController extends GetxController {
  Uuid uuid = const Uuid();
  late FocusNode formFocusNode;
  late ProcessoExecutavelModel _processoExecutavel;

  CarrinhoDialogViewModel get carrinho => _carrinho;

  final CarrinhoDialogViewModel _carrinho = CarrinhoDialogViewModel.empty();
  final repotory = CarrinhoConsultaRepository();

  late TextEditingController textControllerCodigoCarrinho;
  late FocusNode focusNodeBtnAdicionarCarrinho;
  late FocusNode focusNodeCodigoCarrinho;
  final _closeGuard = DialogCloseGuard();
  bool _buscando = false;

  CarrinhoController() {
    _processoExecutavel = Get.find<ProcessoExecutavelModel>();
    textControllerCodigoCarrinho = TextEditingController();
    focusNodeBtnAdicionarCarrinho = FocusNode();
    focusNodeCodigoCarrinho = FocusNode();
  }

  @override
  void onInit() {
    super.onInit();

    formFocusNode = FocusNode();
  }

  @override
  void onClose() {
    focusNodeCodigoCarrinho.dispose();
    textControllerCodigoCarrinho.dispose();
    focusNodeBtnAdicionarCarrinho.dispose();
    formFocusNode.dispose();
    super.onClose();
  }

  KeyEventResult handleKeyEvent(AppRawKeyEvent event) {
    if (isRawKeyDown(event)) {
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        cancelar();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f12) {
        addCarrinho();
        return KeyEventResult.handled;
      }

      return KeyEventResult.ignored;
    }

    return KeyEventResult.ignored;
  }

  void cancelar() {
    _closeGuard.close(context: formFocusNode.context);
  }

  void onSubmittedForm(String text) async {
    addCarrinho();
  }

  void onChangedCodigoCarrinho(String text) async {}

  Future<
    ({ExpedicaoCarrinhoConsultaModel? carrinhoConsulta, AppDialog? dialog})?
  >
  getCarrinho(String codigoBarras) async {
    final queryBuilder = QueryBuilder()
        .equals('CodEmpresa', _processoExecutavel.codEmpresa)
        .equals('CodigoBarras', codigoBarras);

    final List<ExpedicaoCarrinhoConsultaModel> carrinhos = await repotory
        .select(queryBuilder);

    if (carrinhos.isEmpty) {
      final appDialog = AppDialog(
        title: 'Carrinho',
        message: 'Carrinho não encontrado',
      );

      return (carrinhoConsulta: null, dialog: appDialog);
    }

    return (carrinhoConsulta: carrinhos.first, dialog: null);
  }

  Future<void> addCarrinho() async {
    if (_buscando || isClosed || _closeGuard.isClosing) return;
    _buscando = true;
    try {
      await _consultarCarrinho();
    } catch (erro) {
      final context = formFocusNode.context;
      if (!isClosed &&
          !_closeGuard.isClosing &&
          context != null &&
          context.mounted) {
        await MessageDialogView.showError(context: context, error: erro);
      }
    } finally {
      _buscando = false;
    }
  }

  Future<void> _consultarCarrinho() async {
    final codigoBarras = textControllerCodigoCarrinho.text;
    bool vigente() =>
        !isClosed &&
        !_closeGuard.isClosing &&
        textControllerCodigoCarrinho.text == codigoBarras;
    final output = await getCarrinho(codigoBarras);
    if (!vigente()) return;

    if (output?.dialog != null) {
      await customDialog(
        Get.context!,
        canCloseWindow: false,
        title: 'Carrinho',
        message: 'Carrinho não encontrado!',
      );

      if (!vigente()) return;
      focusNodeCodigoCarrinho.requestFocus();
      update();
      return;
    }

    viewFromCarrinhoConsulta(output!.carrinhoConsulta!);
    update();

    String? validMsg;
    if (_processoExecutavel.origem == ExpedicaoOrigemModel.separacao) {
      validMsg = await validCarrinhoSeparacao(output.carrinhoConsulta!);
    }

    if (_processoExecutavel.origem == ExpedicaoOrigemModel.conferencia) {
      validMsg = await validCarrinhoConferencia(output.carrinhoConsulta!);
    }

    if (!vigente()) return;
    if (validMsg != null) {
      await customDialog(
        Get.context!,
        canCloseWindow: false,
        title: 'Carrinho',
        message: validMsg,
      );

      if (!vigente()) return;
      textControllerCodigoCarrinho.selection = TextSelection(
        baseOffset: 0,
        extentOffset: textControllerCodigoCarrinho.text.length,
      );

      focusNodeCodigoCarrinho.requestFocus();
      return;
    }

    _closeGuard.close(
      result: output.carrinhoConsulta!,
      context: formFocusNode.context,
    );
  }

  void viewFromCarrinhoConsulta(ExpedicaoCarrinhoConsultaModel input) {
    _carrinho.codCarrinho = input.codCarrinho;
    _carrinho.descricaoCarrinho = input.descricaoCarrinho;
    _carrinho.situacao = input.situacao;
    _carrinho.local = ExpedicaoOrigemModel.getDescricao(input.origem ?? '');
    _carrinho.setor = input.nomeSetorEstoque ?? '';
    _carrinho.observacao = '';
    _carrinho.codigoBarras = input.codigoBarras;
  }

  FutureOr<String?> validCarrinhoSeparacao(
    ExpedicaoCarrinhoConsultaModel input,
  ) {
    if (input.ativo != 'S') {
      return 'Selecione um carrinho ativo para a separação.';
    }
    if (input.situacao != ExpedicaoCarrinhoSituacaoModel.liberado) {
      return 'Carrinho não está liberado. Somente carrinhos liberados podem ser adicionados.';
    }

    return null;
  }

  Future<String?> validCarrinhoConferencia(
    ExpedicaoCarrinhoConsultaModel input,
  ) async {
    final carrinhoConsulta = await ConferenciaSituacaoCarrinhoService(
      codEmpresa: _processoExecutavel.codEmpresa,
      codConferir: _processoExecutavel.codOrigem,
    ).consulta(input.codCarrinho);

    if (carrinhoConsulta == null) {
      return 'Carrinho não listado para esta conferência.';
    }

    final situacaoInfalidas = [
      ExpedicaoCarrinhoSituacaoModel.liberado,
      ExpedicaoCarrinhoSituacaoModel.conferido,
      ExpedicaoCarrinhoSituacaoModel.conferindo,
      ExpedicaoCarrinhoSituacaoModel.agrupado,
    ];

    if (situacaoInfalidas.contains(
      carrinhoConsulta.situacaoCarrinhoConferencia,
    )) {
      return 'Carrinho com situação inválida. Situacao carrinho: ${carrinhoConsulta.situacaoCarrinhoConferencia}';
    }

    return null;
  }
}
