import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:app_expedicao/src/app/app_dialog_close.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_item_consulta_model.dart';
import 'package:app_expedicao/src/model/falta_estoque_item_lookup.dart';
import 'package:app_expedicao/src/model/falta_estoque_quantidade.dart';
import 'package:app_expedicao/src/pages/common/message_dialog/message_dialog_view.dart';
import 'package:app_expedicao/src/pages/separar/grid/separar_grid_controller.dart';
import 'package:app_expedicao/src/service/separacao_falta_estoque_service.dart';

class FaltaEstoqueDialogController extends GetxController {
  FaltaEstoqueDialogController({
    required this.codUsuario,
    this.codSetorEstoque,
    this._grid,
    SeparacaoFaltaEstoqueService? service,
  }) : _service = service ?? SeparacaoFaltaEstoqueService();

  final int codUsuario;
  final int? codSetorEstoque;
  final SepararGridController? _grid;
  final SeparacaoFaltaEstoqueService _service;
  final _closeGuard = DialogCloseGuard();

  late FocusNode formFocusNode;
  late FocusNode codigoFocusNode;
  late FocusNode totalFocusNode;
  late FocusNode motivoFocusNode;
  late TextEditingController codigoController;
  late TextEditingController totalController;
  late TextEditingController motivoController;

  ExpedicaoSepararItemConsultaModel? linha;
  ExpedicaoSeparacaoFaltaContextoModel? contexto;
  String? codigoErro;
  String? erroCarregar;
  String? _codigoValidado;
  bool carregando = false;
  bool enviando = false;

  bool get itemValidado => linha != null;
  bool get podeEditarDados => itemValidado && !enviando && !jaTemOcorrencia;

  String get tituloProduto {
    if (linha == null) return '';
    final descricao = contexto?.descricaoProduto?.trim();
    if (descricao != null && descricao.isNotEmpty) return descricao;
    return linha!.nomeProduto;
  }

  bool get jaTemOcorrencia {
    final falta = contexto?.falta;
    if (falta == null) return false;
    final contrato = FaltaEstoqueQuantidade.paraContrato(falta);
    return FaltaEstoqueQuantidade.positiva(contrato);
  }

  SepararGridController get _gridAtual {
    return _grid ?? Get.find<SepararGridController>();
  }

  @override
  void onInit() {
    super.onInit();
    formFocusNode = FocusNode();
    codigoFocusNode = FocusNode();
    totalFocusNode = FocusNode();
    motivoFocusNode = FocusNode();
    codigoController = TextEditingController();
    totalController = TextEditingController();
    motivoController = TextEditingController();
    codigoController.addListener(_onCodigoDigitado);
  }

  @override
  void onReady() {
    super.onReady();
    codigoFocusNode.requestFocus();
  }

  @override
  void onClose() {
    codigoController.removeListener(_onCodigoDigitado);
    formFocusNode.dispose();
    codigoFocusNode.dispose();
    totalFocusNode.dispose();
    motivoFocusNode.dispose();
    codigoController.dispose();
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

  void _onCodigoDigitado() {
    if (!itemValidado) return;
    if (codigoController.text.trim() == _codigoValidado) return;
    linha = null;
    contexto = null;
    erroCarregar = null;
    codigoErro = null;
    _codigoValidado = null;
    totalController.clear();
    update();
  }

  Future<void> onSubmittedCodigo(String? value) async {
    await validarCodigo();
  }

  Future<bool> validarCodigo() async {
    if (enviando) return false;

    final resultado = FaltaEstoqueItemLookup.encontrar(
      codigo: codigoController.text,
      itens: _gridAtual.itens,
      codSetorEstoque: codSetorEstoque,
      porBarras: _gridAtual.findBarCode,
    );

    if (!resultado.ok) {
      linha = null;
      contexto = null;
      erroCarregar = null;
      codigoErro = resultado.mensagem;
      _codigoValidado = null;
      update();
      codigoFocusNode.requestFocus();
      return false;
    }

    linha = resultado.linha;
    codigoErro = null;
    _codigoValidado = codigoController.text.trim();
    _gridAtual.highlightItem(linha!.item, scrollMain: false);
    update();
    await carregarContexto();
    return contexto != null;
  }

  Future<void> carregarContexto() async {
    final atual = linha;
    if (atual == null) return;

    carregando = true;
    erroCarregar = null;
    update();

    try {
      contexto = await _service.consultar(
        codEmpresa: atual.codEmpresa,
        codSepararEstoque: atual.codSepararEstoque,
        item: atual.item,
        codUsuario: codUsuario,
        codSetorEstoque: codSetorEstoque,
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

    if (!itemValidado) {
      final ok = await validarCodigo();
      if (!ok) return;
    }

    if (contexto == null) {
      await carregarContexto();
      if (contexto == null) return;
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
        codSetorEstoque: codSetorEstoque,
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
