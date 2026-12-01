import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:app_expedicao/src/app/app_dialog_close.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_item_consulta_model.dart';
import 'package:app_expedicao/src/model/falta_estoque_quantidade.dart';
import 'package:app_expedicao/src/pages/common/message_dialog/message_dialog_view.dart';
import 'package:app_expedicao/src/service/separacao_falta_estoque_service.dart';

class FaltaEstoqueDialogController extends GetxController {
  FaltaEstoqueDialogController({
    required this.linha,
    required this.codUsuario,
    SeparacaoFaltaEstoqueService? service,
  }) : _service = service ?? SeparacaoFaltaEstoqueService();

  final ExpedicaoSepararItemConsultaModel linha;
  final int codUsuario;
  final SeparacaoFaltaEstoqueService _service;
  final _closeGuard = DialogCloseGuard();

  late FocusNode formFocusNode;
  late FocusNode totalFocusNode;
  late FocusNode motivoFocusNode;
  late TextEditingController totalController;
  late TextEditingController motivoController;

  ExpedicaoSeparacaoFaltaContextoModel? contexto;
  String? erroCarregar;
  bool carregando = true;
  bool enviando = false;

  String get tituloProduto {
    final descricao = contexto?.descricaoProduto?.trim();
    if (descricao != null && descricao.isNotEmpty) return descricao;
    return linha.nomeProduto;
  }

  String get unidade =>
      contexto?.codUnidadeMedida.isNotEmpty == true
          ? contexto!.codUnidadeMedida
          : linha.codUnidadeMedida;

  String get localDisplay =>
      contexto == null ? '${linha.codLocalArmazenagem}' : '${contexto!.local}';

  bool get jaTemOcorrencia {
    final falta = contexto?.falta;
    if (falta == null) return false;
    final contrato = FaltaEstoqueQuantidade.paraContrato(falta);
    return FaltaEstoqueQuantidade.positiva(contrato);
  }

  @override
  void onInit() {
    super.onInit();
    formFocusNode = FocusNode();
    totalFocusNode = FocusNode();
    motivoFocusNode = FocusNode();
    totalController = TextEditingController();
    motivoController = TextEditingController();
  }

  @override
  void onReady() {
    super.onReady();
    carregarContexto();
  }

  @override
  void onClose() {
    formFocusNode.dispose();
    totalFocusNode.dispose();
    motivoFocusNode.dispose();
    totalController.dispose();
    motivoController.dispose();
    super.onClose();
  }

  KeyEventResult handleKeyEvent(AppRawKeyEvent event) {
    if (!isRawKeyDown(event)) return KeyEventResult.ignored;

    if (event.logicalKey == LogicalKeyboardKey.f12) {
      confirmar();
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.escape) {
      cancelar();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  Future<void> carregarContexto() async {
    carregando = true;
    erroCarregar = null;
    update();

    try {
      contexto = await _service.consultar(
        codEmpresa: linha.codEmpresa,
        codSepararEstoque: linha.codSepararEstoque,
        item: linha.item,
        codUsuario: codUsuario,
      );
      _sugerirTotal();
      carregando = false;
      update();
      totalFocusNode.requestFocus();
    } catch (e) {
      carregando = false;
      erroCarregar = AppError.display(e);
      update();
    }
  }

  void _sugerirTotal() {
    final atual = contexto;
    if (atual == null) return;
    final resto = FaltaEstoqueQuantidade.restante(atual.demanda, atual.fisico);
    if (resto == null) return;
    if (totalController.text.trim().isNotEmpty) return;
    totalController.text = FaltaEstoqueQuantidade.paraExibicao(resto);
  }

  void cancelar() {
    if (enviando) return;
    _closeGuard.close(result: false, context: formFocusNode.context);
  }

  Future<void> confirmar() async {
    if (enviando || _closeGuard.isClosing || carregando) return;
    if (contexto == null) {
      await carregarContexto();
      return;
    }
    if (jaTemOcorrencia) {
      await _mostrarErro(
        AppError('[50090] Esta linha já tem falta registrada.'),
      );
      return;
    }

    enviando = true;
    update();

    try {
      await _service.registrar(
        contexto: contexto!,
        totalDisplay: totalController.text,
        motivo: motivoController.text,
        codUsuario: codUsuario,
      );
      _closeGuard.close(result: true, context: formFocusNode.context);
    } catch (e) {
      final error = AppError.fromUnknown(e);
      enviando = false;
      update();

      if (error.identifier == '50092') {
        await carregarContexto();
        await _mostrarErro(error);
        return;
      }

      await _mostrarErro(error);
    }
  }

  Future<void> _mostrarErro(Object error) async {
    final context = formFocusNode.context ?? Get.context;
    if (context == null) return;
    await MessageDialogView.showError(context: context, error: error);
  }
}
