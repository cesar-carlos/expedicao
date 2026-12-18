import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:bootstrap_icons/bootstrap_icons.dart';

import 'package:app_expedicao/src/app/app_dialog_route.dart';
import 'package:app_expedicao/src/pages/separacao/separacao_controller.dart';
import 'package:app_expedicao/src/pages/separacao/widget/indicator_widget.dart';
import 'package:app_expedicao/src/pages/common/footer_dialog/footer_dialog.dart';
import 'package:app_expedicao/src/pages/common/form_element/button_head_form_element.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/pages/common/form_element/space_button_head_form_element.dart';
import 'package:app_expedicao/src/pages/separacao/grid_separacao/separacao_carrinho_grid.dart';
import 'package:app_expedicao/src/pages/separacao/widget/scan_separacao_item_widget.dart';
import 'package:app_expedicao/src/pages/common/form_element/bar_head_form_element.dart';
import 'package:app_expedicao/src/pages/separar/grid/separar_grid.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';

class SeparacaoPage {
  static const double _spaceHeadlement = 30;

  SeparacaoPage._();

  static Future<void> show({
    required Size size,
    required bool canCloseWindow,
    required BuildContext context,
    required ExpedicaoCarrinhoPercursoEstagioConsultaModel
    percursoEstagioConsulta,
  }) async {
    late final controller = SeparacaoController(percursoEstagioConsulta);
    await showAppDialog<void>(
      canCloseWindow: canCloseWindow,
      exclusivo: SeparacaoController,
      context: context,
      builder: (BuildContext context) {
        return GetBuilder<SeparacaoController>(
          init: controller,
          builder: (SeparacaoController controller) {
            return AppKeyboardListener(
              focusNode: controller.formFocusNode,
              onKey: controller.handleKeyEvent,
              child: Dialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SizedBox(
                  width: size.width * 0.95,
                  height: size.height * 0.80,
                  child: Column(
                    children: [
                      BarHeadFormElement(
                        title: controller.title,
                        widthBar: size.width,
                        onPressedCloseBar: controller.onPressedCloseBar,
                      ),
                      SizedBox(
                        width: size.width * 0.95,
                        height: size.height * 0.8 - _spaceHeadlement,
                        child: Column(
                          children: [
                            SpaceButtonsHeadFormElement(
                              width: double.infinity,
                              children: [
                                ButtonHeadForm(
                                  title: 'Reabrir Carrinho',
                                  shortCut: 'F6',
                                  shortCutActive: controller.canReopenCarrinho,
                                  onPressed: controller.canReopenCarrinho
                                      ? controller.onReopenCarrinho
                                      : null,
                                  icon: Icon(
                                    BootstrapIcons.unlock,
                                    color: controller.canReopenCarrinho
                                        ? Colors.white
                                        : Colors.white54,
                                    size: 33,
                                  ),
                                ),
                                ButtonHeadForm(
                                  title: 'Separar tudo',
                                  shortCut: 'F7',
                                  shortCutActive: !controller.viewMode,
                                  onPressed: controller.viewMode
                                      ? null
                                      : controller.onSepararTudo,
                                  icon: const Icon(
                                    BootstrapIcons.list_check,
                                    color: Colors.white,
                                    size: 33,
                                  ),
                                ),
                                ButtonHeadForm(
                                  title: 'Reconferir tudo',
                                  shortCut: 'F8',
                                  shortCutActive: !controller.viewMode,
                                  onPressed: controller.viewMode
                                      ? null
                                      : controller.onReconferirTudo,
                                  icon: const Icon(
                                    BootstrapIcons.list_task,
                                    color: Colors.white,
                                    size: 33,
                                  ),
                                ),
                                ButtonHeadForm(
                                  title: 'Registrar falta',
                                  shortCut: 'F9',
                                  shortCutActive: controller.podeRegistrarFalta,
                                  onPressed: controller.podeRegistrarFalta
                                      ? controller.btnRegistrarFalta
                                      : null,
                                  icon: Icon(
                                    BootstrapIcons.exclamation_triangle_fill,
                                    color: controller.podeRegistrarFalta
                                        ? Colors.white
                                        : Colors.white54,
                                    size: 33,
                                  ),
                                ),
                                ButtonHeadForm(
                                  title: 'Recuperar Itens',
                                  shortCut: 'F11',
                                  shortCutActive: !controller.viewMode,
                                  onPressed: controller.viewMode
                                      ? null
                                      : controller.onRecuperarItens,
                                  icon: const Icon(
                                    BootstrapIcons.recycle,
                                    color: Colors.white,
                                    size: 33,
                                  ),
                                ),
                                ButtonHeadForm(
                                  title: 'Finalizar Carrinho',
                                  onPressed: controller.viewMode
                                      ? null
                                      : controller.onSaveCarrinho,
                                  icon: Icon(
                                    BootstrapIcons.cart_check_fill,
                                    color: controller.viewMode
                                        ? Colors.white54
                                        : Colors.white,
                                    size: 33,
                                  ),
                                ),
                              ],
                            ),

                            ScanSeparacaoItemWidget(
                              percursoEstagioConsulta,
                              size: size,
                            ),

                            Obx(
                              () => GestureDetector(
                                onTap: controller.tentarNovamente,
                                child: IndicatorWidget(
                                  size: size,
                                  indicatorColor: controller.indicator.value,
                                  indicatorText: controller.displaySituacao,
                                ),
                              ),
                            ),

                            //TAB VIEW
                            Expanded(
                              child: ClipRRect(
                                borderRadius: const BorderRadius.only(
                                  bottomLeft: Radius.circular(10),
                                  bottomRight: Radius.circular(10),
                                ),
                                child: DefaultTabController(
                                  initialIndex: controller.viewMode ? 0 : 1,
                                  length: 2,
                                  animationDuration: const Duration(
                                    milliseconds: 500,
                                  ),
                                  child: Column(
                                    children: [
                                      Container(
                                        color: Colors.white,
                                        constraints:
                                            const BoxConstraints.expand(
                                              height: 40,
                                            ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                        ),
                                        child: TabBar(
                                          indicatorColor: Colors.black45,
                                          overlayColor: WidgetStateProperty.all(
                                            Colors.black12,
                                          ),
                                          indicatorPadding: EdgeInsets.zero,
                                          tabs: [
                                            Row(
                                              children: [
                                                Icon(
                                                  size: 20,
                                                  BootstrapIcons.list_task,
                                                ),
                                                Spacer(),
                                                Text(
                                                  controller.fullCartName,
                                                  style: TextStyle(
                                                    fontSize: 16,
                                                    color: Colors.black87,
                                                  ),
                                                ),
                                                Spacer(),
                                              ],
                                            ),
                                            Row(
                                              children: [
                                                Icon(
                                                  size: 20,
                                                  BootstrapIcons.list_check,
                                                ),
                                                Spacer(),
                                                Text(
                                                  'Separação',
                                                  style: TextStyle(
                                                    fontSize: 16,
                                                    color: Colors.black87,
                                                  ),
                                                ),
                                                Spacer(),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      Expanded(
                                        child: TabBarView(
                                          children: [
                                            Container(
                                              color: Colors.white70,
                                              child: SeparacaoCarrinhoGrid(
                                                percursoEstagioConsulta,
                                              ),
                                            ),
                                            Container(
                                              color: Colors.white70,
                                              child: const SepararGrid(
                                                forSeparacao: true,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      FooterDialog(
                                        leftWidgets: [
                                          // Text(
                                          //   controller.fullCartName,
                                          //   style: TextStyle(
                                          //     color: Colors.white,
                                          //     fontWeight: FontWeight.bold,
                                          //     fontSize: 9,
                                          //   ),
                                          // ),
                                          // Container(
                                          //   height: 12,
                                          //   child: VerticalDivider(
                                          //     color: Colors.white,
                                          //     thickness: 2,
                                          //     width: 20,
                                          //   ),
                                          // ),
                                        ],
                                        rightWidgets: [
                                          Text(
                                            '',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 9,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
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
