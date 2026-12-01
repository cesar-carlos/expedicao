import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app_expedicao/src/app/app_event_state.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';
import 'package:app_expedicao/src/model/expedicao_separar_item_consulta_model.dart';
import 'package:app_expedicao/src/model/falta_estoque_quantidade.dart';
import 'package:app_expedicao/src/pages/common/form_element/bar_head_form_element.dart';
import 'package:app_expedicao/src/pages/common/form_element/button_form_element.dart';
import 'package:app_expedicao/src/pages/common/widget/quantity_widget.dart';
import 'package:app_expedicao/src/pages/separar/falta_estoque/falta_estoque_dialog_controller.dart';

class FaltaEstoqueDialogView {
  static const double _barHeadHeight = 30;
  static const double _widthForm = 640;
  static const double _heightForm = 430;

  static Future<bool?> show({
    required BuildContext context,
    required ExpedicaoSepararItemConsultaModel linha,
    required int codUsuario,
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
            linha: linha,
            codUsuario: codUsuario,
          ),
          builder: (controller) {
            return AppKeyboardListener(
              focusNode: controller.formFocusNode,
              onKey: controller.handleKeyEvent,
              child: Dialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SizedBox(
                  width: _widthForm,
                  height: _heightForm,
                  child: Column(
                    children: [
                      BarHeadFormElement(
                        widthBar: _widthForm,
                        title: 'Registrar falta',
                        onPressedCloseBar: controller.cancelar,
                      ),
                      Container(
                        width: _widthForm,
                        height: _heightForm - _barHeadHeight,
                        decoration: BoxDecoration(
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(10),
                          ),
                          color: Color(Colors.white.toARGB32()),
                        ),
                        child: Column(
                          children: [
                            Expanded(child: _body(controller)),
                            _footer(controller),
                          ],
                        ),
                      ),
                    ],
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
    if (controller.carregando) {
      return const Center(child: CircularProgressIndicator());
    }

    if (controller.erroCarregar != null) {
      return Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(controller.erroCarregar!),
            const SizedBox(height: 16),
            ButtonFormElement(
              name: 'Tentar de novo',
              onPressed: controller.carregarContexto,
            ),
          ],
        ),
      );
    }

    final contexto = controller.contexto;
    return Padding(
      padding: const EdgeInsets.only(left: 30, top: 12, right: 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${controller.linha.codProduto}  ${controller.tituloProduto}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Item ${controller.linha.item}  ·  UN ${controller.unidade}  ·  Local ${controller.localDisplay}',
          ),
          if (contexto != null) ...[
            const SizedBox(height: 12),
            Text(
              'Pedida ${FaltaEstoqueQuantidade.paraExibicao(contexto.demanda)}'
              '  ·  Separada ${FaltaEstoqueQuantidade.paraExibicao(contexto.fisico)}'
              '  ·  Falta ${FaltaEstoqueQuantidade.paraExibicao(contexto.falta)}',
            ),
          ],
          if (controller.jaTemOcorrencia) ...[
            const SizedBox(height: 8),
            const Text(
              'Esta linha já tem falta registrada.',
              style: TextStyle(color: Colors.red),
            ),
          ],
          const SizedBox(height: 16),
          const Text(
            'Total não encontrado',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 5),
          QuantityWidget(
            viewMode: !controller.enviando && !controller.jaTemOcorrencia,
            qtdController: controller.totalController,
            qtdFocusNode: controller.totalFocusNode,
            onSubmittedQtd: (_) => controller.motivoFocusNode.requestFocus(),
          ),
          const SizedBox(height: 12),
          const Text(
            'Motivo',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 5),
          SizedBox(
            width: double.infinity,
            height: 90,
            child: TextField(
              maxLines: 4,
              maxLength: 1000,
              enabled: !controller.enviando,
              focusNode: controller.motivoFocusNode,
              controller: controller.motivoController,
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.all(10),
                border: const OutlineInputBorder(),
                enabledBorder: OutlineInputBorder(
                  borderSide: const BorderSide(color: Colors.black38),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
          ),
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
          ButtonFormElement(
            name: 'Cancelar',
            padding: const EdgeInsets.only(left: 5),
            onPressed: controller.enviando ? null : controller.cancelar,
          ),
          ButtonFormElement(
            name: '  Confirmar  ',
            padding: const EdgeInsets.only(left: 5),
            onPressed: controller.enviando || controller.jaTemOcorrencia
                ? null
                : controller.confirmar,
          ),
        ],
      ),
    );
  }
}
