import 'package:material_ui/material_ui.dart';

import '../../app/app_dialog_route.dart';
import '../../app/app_raw_keyboard.dart';
import '../../repository/expedicao_carrinho_percurso/recuperacao_carrinho_repository.dart';
import '../common/confirmation_dialog/confirmation_dialog_controller.dart';
import '../common/form_element/button_form_element.dart';

class PreviaRecuperacaoDialog extends StatelessWidget {
  final PreviaRecuperacao previa;
  final Map<int, String> nomes;
  final ConfirmationDialogController controller;
  const PreviaRecuperacaoDialog._(this.previa, this.nomes, this.controller);

  static Future<bool> mostrar(
    BuildContext context,
    PreviaRecuperacao previa,
    Map<int, String> nomes,
  ) async {
    late final controller = ConfirmationDialogController();
    final resposta = await showAppDialog<bool>(
      context: context,
      canCloseWindow: false,
      builder: (_) => LocalDialogBuilder<ConfirmationDialogController>(
        init: controller,
        builder: (c) => PreviaRecuperacaoDialog._(previa, nomes, c),
      ),
    );
    return resposta == true && previa.total > 0;
  }

  static String _numero(String valor) =>
      valor.replaceFirst(RegExp(r'\.?0+$'), '').replaceFirst('.', ',');

  @override
  Widget build(BuildContext context) {
    final permitido = previa.total > 0;
    final titulo = previa.interno
        ? 'Recuperar itens no carrinho'
        : 'Recuperar o carrinho';
    final retirar = previa.retiradas;
    final txtRecuperar = previa.total == 1
        ? '1 produto para recuperar'
        : '${previa.total} produtos para recuperar';
    final txtRetirar = retirar == 1
        ? '1 produto com sobra'
        : '$retirar produtos com sobra';
    return AppKeyboardListener(
      focusNode: controller.formFocusNode,
      onKey: controller.handleKeyEvent,
      child: Dialog(
        insetPadding: const EdgeInsets.all(18),
        backgroundColor: Colors.white,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 710, maxHeight: 490),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  permitido
                      ? '$titulo ${previa.carrinho}?'
                      : 'Carrinho ${previa.carrinho} sem saldo para recuperar',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  previa.origem == previa.documento
                      ? 'Separação ${previa.documento} · Uso anterior cancelado'
                      : 'Da separação ${previa.origem} para a separação ${previa.documento}',
                ),
                if (previa.iniciar && permitido)
                  const Text('Ao confirmar, você também inicia a separação.'),
                const SizedBox(height: 10),
                Text(
                  permitido
                      ? '$txtRecuperar${retirar > 0 ? " · $txtRetirar" : ""}'
                      : 'Nenhum item pode ser incluído. O carrinho permanecerá como está.',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                _linha('Produto', 'UN', 'Recuperar', 'Retirar', titulo: true),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: previa.itens.length,
                    itemBuilder: (_, index) {
                      final i = previa.itens[index];
                      final nome = nomes[i.produto];
                      return _linha(
                        nome == null ? '${i.produto}' : '${i.produto}  $nome',
                        i.unidade,
                        _numero(i.recuperar),
                        _numero(i.retirar),
                        destaque: i.retirar != '0.0000',
                        par: index.isEven,
                      );
                    },
                  ),
                ),
                if (permitido)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: Text(
                      'Confira o conteúdo do carrinho. Este estágio só pode ser recuperado uma vez.',
                    ),
                  ),
                if (retirar > 0 && permitido)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      'Após a confirmação do servidor, retire do carrinho as quantidades indicadas em “Retirar”.',
                      style: TextStyle(
                        color: Color(0xff8a4200),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ButtonFormElement(
                      name: permitido ? '0 - Não' : 'Fechar',
                      focusNode: controller.notConfirmationFocusNode,
                      onPressed: controller.notConfirmationOnPressed,
                    ),
                    if (permitido) ...[
                      const SizedBox(width: 8),
                      ButtonFormElement(
                        name: '1 - Sim',
                        focusNode: controller.confirmationFocusNode,
                        onPressed: controller.confirmationOnPressed,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _linha(
    String produto,
    String unidade,
    String recuperar,
    String retirar, {
    bool titulo = false,
    bool destaque = false,
    bool par = false,
  }) {
    Widget celula(
      String texto,
      int flex, {
      bool numero = false,
      bool alerta = false,
    }) => Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: Text(
          texto,
          textAlign: numero ? TextAlign.right : TextAlign.left,
          style: TextStyle(
            fontWeight: titulo || alerta ? FontWeight.w600 : FontWeight.normal,
            color: titulo
                ? Colors.white
                : alerta
                ? const Color(0xff8a4200)
                : Colors.black87,
          ),
        ),
      ),
    );
    return Container(
      color: titulo
          ? const Color(0xff296581)
          : destaque
          ? const Color(0xfffff3df)
          : par
          ? const Color(0xfff0f5f7)
          : Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
      child: Row(
        children: [
          celula(produto, 5),
          celula(unidade, 1),
          celula(recuperar, 2, numero: true),
          celula(retirar, 2, numero: true, alerta: destaque),
        ],
      ),
    );
  }
}
