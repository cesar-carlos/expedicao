import 'package:get/get.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:app_expedicao/src/app/app_dialog_close.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/model/expedicao_situacao_model.dart';
import 'package:app_expedicao/src/service/carrinho_percurso_estagio_agrupar_service.dart';
import 'package:app_expedicao/src/pages/common/widget/loading_process_dialog_generic_widget.dart';
import 'package:app_expedicao/src/pages/carrinho_agrupar_assistente/model/carrinhos_agrupar_assistente_view_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_agrupamento_consulta_model.dart';
import 'package:app_expedicao/src/pages/common/message_dialog/message_dialog_view.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';

class CarrinhosAgruparAssistenteController extends GetxController {
  String descricaoCarrinho = '';
  String situacaoCarrinho = '';
  String estagioCarrinho = '';
  String setorEstoque = '';

  late FocusNode formFocusNode;
  late FocusNode focusNodeCodigoCarrinho;
  late FocusNode focusNodeButtonContinuar;

  late TextEditingController controllerCodigoCarrinho;

  late CarrinhosAgruparAssistenteViewModel input;

  ExpedicaoCarrinhoPercursoAgrupamentoConsultaModel?
  _carrinhoPercursoAgrupamentoConsulta;
  final _closeGuard = DialogCloseGuard();

  CarrinhosAgruparAssistenteController(this.input);

  String get title => 'Assistente de Agrupamento';

  @override
  void onInit() {
    formFocusNode = FocusNode();
    focusNodeCodigoCarrinho = FocusNode();
    controllerCodigoCarrinho = TextEditingController();
    focusNodeButtonContinuar = FocusNode();
    super.onInit();
  }

  @override
  void onClose() {
    formFocusNode.dispose();
    focusNodeCodigoCarrinho.dispose();
    controllerCodigoCarrinho.dispose();
    focusNodeButtonContinuar.dispose();
    super.onClose();
  }

  KeyEventResult handleKeyEvent(AppRawKeyEvent event) {
    if (isRawKeyDown(event)) {
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        onPressedCancelar();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.f12) {
        onPressedContinuar();
        return KeyEventResult.handled;
      }
    }

    return KeyEventResult.ignored;
  }

  Future<void> fillFormFromExpedicaoCarrinhoPercursoAgrupamentoConsultaModel(
    ExpedicaoCarrinhoPercursoAgrupamentoConsultaModel model,
  ) async {
    descricaoCarrinho = model.nomeCarrinho;
    situacaoCarrinho = model.situacao;
    estagioCarrinho = model.descricaoPercursoEstagio ?? '';
    //setorEstoque = model.nomeSetorEstoque ?? '';

    _carrinhoPercursoAgrupamentoConsulta = model;
    update();

    await Future.delayed(Duration(milliseconds: 100));
  }

  void formClear() {
    _carrinhoPercursoAgrupamentoConsulta = null;
    descricaoCarrinho = '';
    situacaoCarrinho = '';
    estagioCarrinho = '';
    setorEstoque = '';

    controllerCodigoCarrinho.clear();
    focusNodeCodigoCarrinho.requestFocus();
    update();
  }

  Future<ExpedicaoCarrinhoPercursoAgrupamentoConsultaModel?> faindCart(
    String codigoCarrinho,
  ) async {
    return await LoadingProcessDialogGenericWidget.show<
      ExpedicaoCarrinhoPercursoAgrupamentoConsultaModel?
    >(
      context: Get.context!,
      process: () async {
        try {
          final queryBuilder = QueryBuilder()
              .equals('CodEmpresa', input.codEmpresa)
              .equals('Origem', input.origem)
              .equals('CodOrigem', input.codOrigem)
              .equals('CodigoBarrasCarrinho', codigoCarrinho.trim())
              .notEquals('Situacao', ExpedicaoSituacaoModel.cancelada);

          final result = await CarrinhoPercursoEstagioAgruparService.consulta(
            queryBuilder,
          );

          if (result.isEmpty) return null;
          if (result.length != 1 ||
              result.single.codigoBarrasCarrinho.trim() !=
                  codigoCarrinho.trim() ||
              result.single.codEmpresa != input.codEmpresa ||
              result.single.origem != 'CO' ||
              result.single.codOrigem != input.codOrigem) {
            throw AppError('Etiqueta de destino ambígua ou incompatível.');
          }
          return result.single;
        } catch (err) {
          throw AppError.fromUnknown(err);
        }
      },
    );
  }

  Future<bool> validAddCart(
    ExpedicaoCarrinhoPercursoAgrupamentoConsultaModel? model,
  ) async {
    if (model == null) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho não encontrado.',
        detail: 'Carrinho não encontrado. Verifique o código do carrinho.',
      );

      return false;
    }

    if (model.situacao != ExpedicaoSituacaoModel.conferido) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho não disponível',
        detail: 'O carrinho informado com situacao ${model.situacao}.',
      );

      return false;
    }

    return true;
  }

  bool _buscando = false;
  void onChangedCodigoCarrinho(String text) {
    _carrinhoPercursoAgrupamentoConsulta = null;
    descricaoCarrinho = '';
    situacaoCarrinho = '';
    estagioCarrinho = '';
    update();
  }

  void onSubmittedCodigoCarrinho(String text) async {
    if (_buscando || text.trim().isEmpty || isClosed || _closeGuard.isClosing) {
      return;
    }
    _buscando = true;
    try {
      _carrinhoPercursoAgrupamentoConsulta = null;
      final result = await faindCart(text);
      if (isClosed ||
          _closeGuard.isClosing ||
          text.trim() != controllerCodigoCarrinho.text.trim()) {
        return;
      }
      final isValid = await validAddCart(result);
      if (isClosed || _closeGuard.isClosing) return;

      if (isValid) {
        await fillFormFromExpedicaoCarrinhoPercursoAgrupamentoConsultaModel(
          result!,
        );
        if (!isClosed && !_closeGuard.isClosing) {
          focusNodeButtonContinuar.requestFocus();
        }
      } else {
        formClear();
      }
    } catch (_) {
      if (!isClosed && !_closeGuard.isClosing) formClear();
    } finally {
      _buscando = false;
    }
  }

  void onPressedCloseBar() {
    _closeGuard.close(context: formFocusNode.context);
  }

  void onPressedCancelar() {
    _closeGuard.close(context: formFocusNode.context);
  }

  void onPressedContinuar() {
    if (_buscando) return;
    if (_carrinhoPercursoAgrupamentoConsulta == null ||
        controllerCodigoCarrinho.text.trim() !=
            _carrinhoPercursoAgrupamentoConsulta!.codigoBarrasCarrinho.trim()) {
      MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho não encontrado.',
        detail: 'Carrinho não encontrado. Verifique o código do carrinho.',
      );

      return;
    }

    _closeGuard.close(
      result: _carrinhoPercursoAgrupamentoConsulta,
      context: formFocusNode.context,
    );
  }
}
