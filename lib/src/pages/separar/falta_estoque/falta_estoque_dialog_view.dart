import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:bootstrap_icons/bootstrap_icons.dart';

import 'package:app_expedicao/src/app/app_color.dart';
import 'package:app_expedicao/src/app/app_event_state.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';
import 'package:app_expedicao/src/pages/common/form_element/bar_head_form_element.dart';
import 'package:app_expedicao/src/pages/common/form_element/button_form_element.dart';
import 'package:app_expedicao/src/pages/common/widget/quantity_widget.dart';
import 'package:app_expedicao/src/pages/separar/falta_estoque/falta_estoque_dialog_controller.dart';

class FaltaEstoqueDialogView {
  static const double _widthForm = 640;

  static Future<bool?> show({
    required BuildContext context,
    required int codUsuario,
    required int codCarrinho,
    required int codCarrinhoPercurso,
    required String itemCarrinhoPercurso,
    int? codSetorEstoque,
    bool canCloseWindow = false,
  }) async {
    return showDialog<bool>(
      barrierDismissible: false,
      context: context,
      builder: (BuildContext context) {
        final appEventState = Get.find<AppEventState>();
        appEventState.canCloseWindow = canCloseWindow;

        return GetBuilder<FaltaEstoqueDialogController>(
          init: FaltaEstoqueDialogController(
            codUsuario: codUsuario,
            codSetorEstoque: codSetorEstoque,
            codCarrinho: codCarrinho,
            codCarrinhoPercurso: codCarrinhoPercurso,
            itemCarrinhoPercurso: itemCarrinhoPercurso,
          ),
          builder: (controller) {
            return AppKeyboardListener(
              focusNode: controller.formFocusNode,
              onKey: controller.handleKeyEvent,
              child: Dialog(
                clipBehavior: Clip.antiAlias,
                insetPadding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: _widthForm,
                    maxHeight: MediaQuery.sizeOf(context).height - 32,
                  ),
                  child: SizedBox(
                    width: _widthForm,
                    child: FocusTraversalGroup(
                      policy: OrderedTraversalPolicy(),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ExcludeFocus(
                            child: BarHeadFormElement(
                              widthBar: _widthForm,
                              title: controller.titulo,
                              onPressedCloseBar: controller.cancelar,
                            ),
                          ),
                          Flexible(
                            child: Container(
                              width: _widthForm,
                              decoration: BoxDecoration(
                                borderRadius: const BorderRadius.vertical(
                                  bottom: Radius.circular(10),
                                ),
                                color: Color(Colors.white.toARGB32()),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: SingleChildScrollView(
                                      padding: const EdgeInsets.only(
                                        left: 30,
                                        top: 12,
                                        right: 30,
                                        bottom: 8,
                                      ),
                                      child: _body(controller),
                                    ),
                                  ),
                                  _footer(controller),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  static Widget _body(FaltaEstoqueDialogController controller) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Código do item',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 5),
        _ordem(
          1,
          TextField(
            enabled: !controller.enviando,
            controller: controller.codigoController,
            focusNode: controller.codigoFocusNode,
            onSubmitted: controller.onSubmittedCodigo,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.only(left: 10, right: 10),
              prefixIcon: const Icon(
                size: 20,
                BootstrapIcons.upc,
                color: Colors.black87,
              ),
              border: const OutlineInputBorder(),
              enabledBorder: OutlineInputBorder(
                borderSide: BorderSide(
                  color: controller.codigoErro == null
                      ? Colors.black38
                      : Colors.red,
                ),
                borderRadius: BorderRadius.circular(5),
              ),
              labelText: 'Item, produto ou código de barras',
              labelStyle: const TextStyle(fontSize: 12, color: Colors.black87),
            ),
          ),
        ),
        if (controller.codigoErro != null) ...[
          const SizedBox(height: 8),
          _avisoErro(controller.codigoErro!),
        ],
        if (controller.itemValidado) ...[
          const SizedBox(height: 12),
          Text(
            '${controller.linha!.codProduto}  ${controller.tituloProduto}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ],
        if (controller.carregando) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
        ],
        if (controller.erroCarregar != null &&
            !controller.modoLegadoComOcorrencia) ...[
          const SizedBox(height: 8),
          _avisoErro(
            controller.erroCarregar!,
            acao: ExcludeFocus(
              child: ButtonFormElement(
                name: 'Tentar de novo',
                onPressed: controller.carregarContexto,
              ),
            ),
          ),
        ],
        if (controller.resumoSaldos != null) ...[
          const SizedBox(height: 8),
          Text(controller.resumoSaldos!),
        ],
        if (controller.modoLegadoComOcorrencia) ...[
          const SizedBox(height: 8),
          _avisoErro(
            controller.erroCarregar ?? 'Linha já possui ocorrência.',
          ),
        ],
        if (controller.modoCorrecao) ...[
          const SizedBox(height: 8),
          const Text(
            'O total substitui a falta atual, não soma. Zero cancela pela lixeira.',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          controller.modoCorrecao
              ? 'Novo total da falta'
              : 'Quantidade faltando',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 5),
        _ordem(
          2,
          QuantityWidget(
            casasDecimais: 4,
            viewMode: controller.podeEditarDados,
            qtdController: controller.totalController,
            qtdFocusNode: controller.totalFocusNode,
            textInputAction: TextInputAction.next,
            onSubmittedQtd: (_) => controller.focarObservacao(),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Observação',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 5),
        _ordem(
          3,
          TextField(
            maxLines: 3,
            maxLength: 1000,
            enabled: controller.podeEditarDados,
            focusNode: controller.motivoFocusNode,
            controller: controller.motivoController,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => controller.confirmar(),
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.all(10),
              border: const OutlineInputBorder(),
              enabledBorder: OutlineInputBorder(
                borderSide: BorderSide(
                  color: controller.motivoErro == null
                      ? Colors.black38
                      : Colors.red,
                ),
                borderRadius: BorderRadius.circular(5),
              ),
              focusedBorder: OutlineInputBorder(
                borderSide: BorderSide(
                  color: controller.motivoErro == null
                      ? Colors.black87
                      : Colors.red,
                ),
                borderRadius: BorderRadius.circular(5),
              ),
              counterText: '',
            ),
          ),
        ),
        if (controller.motivoErro != null) ...[
          const SizedBox(height: 8),
          _avisoErro(controller.motivoErro!),
        ],
      ],
    );
  }

  static Widget _ordem(double ordem, Widget child) {
    return FocusTraversalOrder(
      order: NumericFocusOrder(ordem),
      child: child,
    );
  }

  static Widget _avisoErro(String texto, {Widget? acao}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: AppColor.errorColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AppColor.errorColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            texto,
            style: const TextStyle(color: Colors.red),
          ),
          if (acao != null) ...[const SizedBox(height: 8), acao],
        ],
      ),
    );
  }

  static Widget _footer(FaltaEstoqueDialogController controller) {
    return Container(
      padding: const EdgeInsets.only(right: 30, bottom: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (controller.enviando)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          _ordem(
            5,
            ButtonFormElement(
              name: 'Cancelar',
              padding: const EdgeInsets.only(left: 5),
              onPressed: controller.enviando ? null : controller.cancelar,
            ),
          ),
          _ordem(
            4,
            ButtonFormElement(
              name: '  Confirmar  ',
              padding: const EdgeInsets.only(left: 5),
              onPressed: controller.enviando ? null : controller.confirmar,
            ),
          ),
        ],
      ),
    );
  }
}
