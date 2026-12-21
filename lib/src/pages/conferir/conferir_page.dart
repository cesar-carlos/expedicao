import 'package:get/get.dart';

import '../../app/socket_recovery.dart';

import 'package:material_ui/material_ui.dart';
import 'package:bootstrap_icons/bootstrap_icons.dart';

import 'package:app_expedicao/src/pages/common/footer_page/footer_page.dart';
import 'package:app_expedicao/src/pages/common/form_element/button_head_form_element.dart';
import 'package:app_expedicao/src/pages/common/form_element/space_button_head_form_element.dart';
import 'package:app_expedicao/src/pages/conferido_carrinhos/conferido_carrinhos_page.dart';
import 'package:app_expedicao/src/pages/conferir_carrinhos/conferir_carrinhos_page.dart';
import 'package:app_expedicao/src/pages/conferir/conferir_controller.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';

class ConferirPage extends StatelessWidget {
  const ConferirPage({super.key});

  @override
  Widget build(BuildContext context) {
    return GetBuilder<ConferirController>(
      builder: (ConferirController controller) {
        return AppKeyboardListener(
          focusNode: controller.formFocusNode,
          onKey: controller.handleKeyEvent,
          child: Scaffold(
            body: SizedBox.expand(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SpaceButtonsHeadFormElement(
                    width: double.infinity,
                    children: [
                      ButtonHeadForm(
                        title: 'Conferir Carrinho',
                        shortCut: 'F4',
                        shortCutActive: true,
                        onPressed: controller.btnConferirCarrinho,
                        icon: const Icon(
                          BootstrapIcons.cart4,
                          color: Colors.white,
                          size: 33,
                        ),
                      ),

                      ButtonHeadForm(
                        title: 'Histórico/Observação',
                        shortCut: 'F5',
                        shortCutActive: controller.podeEditarObservacao,
                        onPressed: controller.btnAdicionarObservacao,
                        icon: const Icon(
                          BootstrapIcons.file_text_fill,
                          color: Colors.white,
                          size: 33,
                        ),
                      ),

                      ButtonHeadForm(
                        title: 'Ass. Agrupamento',
                        onPressed: controller.btnAssistenteAgrupamento,
                        shortCut: 'F7',
                        shortCutActive: true,
                        icon: const Icon(
                          BootstrapIcons.grid_3x3_gap_fill,
                          color: Colors.white,
                          size: 33,
                        ),
                      ),

                      ButtonHeadForm(
                        title: 'Finalizar Conferencia',
                        onPressed: controller.btnFinalizarConferencia,
                        shortCut: 'F12',
                        shortCutActive: true,
                        icon: const Icon(
                          BootstrapIcons.clipboard_check_fill,
                          color: Colors.white,
                          size: 33,
                        ),
                      ),
                      if (controller.podeConsultarOperacoes)
                        ButtonHeadForm(
                          title: 'Operações F4/F12',
                          onPressed: controller.consultarOperacoes,
                          icon: const Icon(
                            BootstrapIcons.clock_history,
                            color: Colors.white,
                            size: 33,
                          ),
                        ),
                    ],
                  ),
                  ValueListenableBuilder<AvisoRecuperacao?>(
                    valueListenable: controller.recuperacao.aviso,
                    builder: (_, aviso, _) => aviso == null
                        ? const SizedBox.shrink()
                        : AvisoConferencia(
                            aviso: aviso,
                            confirmar: controller.confirmarLeitura,
                          ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (_, limites) {
                        final largura = limites.maxWidth;
                        final altura = limites.maxHeight;
                        return Column(
                          children: [
                            ConferirCarrinhoPage(
                              size: Size(largura, altura * .43),
                            ),
                            ConferidoCarrinhoPage(
                              size: Size(largura, altura * .57),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  //** FOOTER **//
                  const FooterPage(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class AvisoConferencia extends StatelessWidget {
  final AvisoRecuperacao aviso;
  final ValueChanged<AvisoRecuperacao> confirmar;
  const AvisoConferencia({
    super.key,
    required this.aviso,
    required this.confirmar,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xfffff3cd),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          const Icon(Icons.info_outline, color: Color(0xff684d00)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              aviso.mensagem,
              style: const TextStyle(color: Color(0xff463700)),
            ),
          ),
          const SizedBox(width: 12),
          FilledButton(
            onPressed: () => confirmar(aviso),
            child: const Text('Li e conferi'),
          ),
        ],
      ),
    ),
  );
}
