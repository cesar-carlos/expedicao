import 'package:material_ui/material_ui.dart';

import 'package:app_expedicao/src/model/expedicao_carrinho_consulta_model.dart';
import 'package:app_expedicao/src/pages/common/form_element/button_form_element.dart';
import 'package:app_expedicao/src/pages/common/carrinho_dialog/carrinho_controller.dart';
import 'package:app_expedicao/src/pages/common/form_element/bar_head_form_element.dart';
import 'package:app_expedicao/src/app/app_dialog_route.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';

class CarrinhoDialogView {
  static const double _widthForm = 600;
  static const double _heightForm = 400;
  static const double _spaceBarHeadForm = 30.5;

  static Future<ExpedicaoCarrinhoConsultaModel?> show({
    required BuildContext context,
    String title = 'Adicionar Carrinho',
    String confirmLabel = 'Adicionar',
    bool canCloseWindow = false,
  }) async {
    late final controller = CarrinhoController();
    return await showAppDialog<ExpedicaoCarrinhoConsultaModel>(
      canCloseWindow: canCloseWindow,
      context: context,
      builder: (BuildContext context) {
        return LocalDialogBuilder<CarrinhoController>(
          init: controller,
          builder: (CarrinhoController controller) {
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
                        widthBar: _widthForm + 80,
                        title: title,
                        onPressedCloseBar: controller.cancelar,
                      ),
                      Container(
                        width: _widthForm,
                        height: _heightForm - _spaceBarHeadForm,
                        decoration: BoxDecoration(
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(10),
                          ),
                          color: Color(Colors.white.toARGB32()),
                        ),
                        child: Column(
                          children: [
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.only(
                                  left: 30,
                                  top: 5,
                                  right: 30,
                                ),
                                child: ListenableBuilder(
                                  listenable: controller,
                                  builder: (_, _) {
                                    return SingleChildScrollView(
                                      child: Column(
                                        children: [
                                          Container(
                                            alignment: Alignment.center,
                                            child: Text(
                                              title.toUpperCase(),
                                              style: TextStyle(
                                                fontSize: 20,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                          Container(
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              'Descrição: ${controller.carrinho.descricaoCarrinho}',
                                            ),
                                          ),
                                          Container(
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              'Situação: ${controller.carrinho.situacao}',
                                            ),
                                          ),
                                          Container(
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              'Local: ${controller.carrinho.local}',
                                            ),
                                          ),
                                          Container(
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              'Setor: ${controller.carrinho.setor}',
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                          Container(
                                            width: double.infinity,
                                            height: 120,
                                            decoration: BoxDecoration(
                                              border: Border.all(
                                                color: Colors.grey,
                                              ),
                                              color: Color(
                                                Colors.white.toARGB32(),
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                            ),
                                            child: const Column(
                                              children: [
                                                Text('Observação'),
                                                SizedBox(height: 2),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            Container(
                              height: 70,
                              padding: const EdgeInsets.only(
                                left: 30,
                                right: 30,
                              ),
                              child: TextField(
                                autofocus: true,
                                autocorrect: false,
                                focusNode: controller.focusNodeCodigoCarrinho,
                                controller:
                                    controller.textControllerCodigoCarrinho,
                                keyboardType: TextInputType.number,
                                onChanged: controller.onChangedCodigoCarrinho,
                                onSubmitted: controller.onSubmittedForm,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 27,
                                  color: Colors.black,
                                ),
                                decoration: const InputDecoration(
                                  hintText: 'Código Carrinho',
                                  border: OutlineInputBorder(),
                                  contentPadding: EdgeInsets.all(8),
                                  isDense: true,
                                  filled: true,
                                  fillColor: Colors.white,
                                  focusedBorder: OutlineInputBorder(
                                    borderSide: BorderSide(color: Colors.grey),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderSide: BorderSide(color: Colors.grey),
                                  ),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.only(
                                right: 30,
                                bottom: 10,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  ButtonFormElement(
                                    name: 'Cancelar',
                                    padding: const EdgeInsets.only(left: 5),
                                    onPressed: controller.cancelar,
                                  ),

                                  //ADD NER CART
                                  ButtonFormElement(
                                    name: confirmLabel,
                                    focusNode: controller
                                        .focusNodeBtnAdicionarCarrinho,
                                    padding: const EdgeInsets.only(left: 5),
                                    onPressed: () => controller.addCarrinho(),
                                  ),
                                ],
                              ),
                            ),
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
}
