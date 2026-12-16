import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_dialog_route.dart';
import '../../app/app_socket_config.dart';
import '../../app/app_raw_keyboard.dart';
import '../../model/processo_executavel_model.dart';
import '../../repository/expedicao_carrinho_percurso/revisao_recuperacao_repository.dart';
import '../common/confirmation_dialog/confirmation_dialog_controller.dart';
import '../common/form_element/button_form_element.dart';
import '../common/message_dialog/message_dialog_view.dart';
import 'grid/previa_recuperacao_grid.dart';
import 'grid/separar_grid_controller.dart';

class RevisaoRecuperacaoDialog extends StatelessWidget {
  final RevisaoRecuperacao revisao;
  final ConfirmationDialogController controller;
  const RevisaoRecuperacaoDialog._(this.revisao, this.controller);

  // F11 volta à revisão adiada sem pedir a etiqueta nem preparar outra operação.
  static Future<bool> tratarPendencia() async {
    final recovery = Get.find<AppSocketConfig>().recovery;
    if (!recovery.blocksMutation) return false;
    if (recovery.isRefreshing) return true;
    try {
      await recovery.beforeMutation();
    } catch (erro) {
      if (Get.context != null) {
        await MessageDialogView.showError(context: Get.context!, error: erro);
      }
    }
    return true;
  }

  static Future<bool> mostrar(RevisaoRecuperacao revisao) async {
    final chave = revisao.tentativa.chave;
    bool confere() {
      if (!Get.isRegistered<ProcessoExecutavelModel>() ||
          !Get.isRegistered<SepararGridController>()) {
        return false;
      }
      final p = Get.find<ProcessoExecutavelModel>();
      return p.codEmpresa == chave['CodEmpresa'] &&
          p.codOrigem == chave['CodSepararEstoque'] &&
          p.codUsuario == chave['CodUsuario'] &&
          p.origem == 'SE';
    }

    if (!confere() || Get.context == null) return false;
    late final controller = ConfirmationDialogController();
    final ok = await showAppDialog<bool>(
      context: Get.context!,
      canCloseWindow: false,
      exclusivo: RevisaoRecuperacaoDialog,
      builder: (_) => LocalDialogBuilder<ConfirmationDialogController>(
        init: controller,
        builder: (c) => RevisaoRecuperacaoDialog._(revisao, c),
      ),
    );
    return ok == true && confere();
  }

  @override
  Widget build(BuildContext context) {
    final chave = revisao.tentativa.chave;
    final destino = revisao.destino;
    final itens = revisao.itens.keys.toList();
    final sobra = itens.any((i) => i.retirar != '0.0000');
    final texto = switch ((destino, itens.isEmpty, revisao.alterada, sobra)) {
      (null, _, _, _) => 'O servidor impediu esta recuperação. Nenhum item foi incluído pelo F11. Não retire produtos por esta tentativa.',
      (_, true, _, _) => 'Esta recuperação antiga não tem a lista de produtos registrada. Confira manualmente o carrinho e o histórico antes de continuar.',
      (_, _, true, _) => 'O carrinho mudou depois da recuperação. Esta grade mostra o histórico. Confira a situação atual antes de movimentar produtos.',
      (_, _, _, true) => 'Confira o conteúdo do carrinho e retire apenas as sobras indicadas em “Retirar”. Se já as retirou, não retire novamente.',
      _ => 'Confira os produtos recuperados no carrinho. Não há sobras para retirar.',
    };
    final acao = destino == null
        ? 'Entendi'
        : itens.isEmpty
        ? 'Conferi manualmente'
        : revisao.alterada
        ? 'Conferi o histórico'
        : sobra
        ? 'Conferi e retirei as sobras'
        : 'Conferi os produtos';
    return AppKeyboardListener(
      focusNode: controller.formFocusNode,
      onKey: (event) {
        // Um código de barras seguido de Enter não pode registrar ciência.
        if (event.logicalKey == LogicalKeyboardKey.f12 ||
            event.logicalKey == LogicalKeyboardKey.escape) {
          return controller.handleKeyEvent(event);
        }
        if (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter) {
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Dialog(
        insetPadding: const EdgeInsets.all(18),
        backgroundColor: Colors.white,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000, maxHeight: 600),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Carrinho ${chave['CodCarrinho']} · ${destino == null ? 'Recuperação não aplicada' : 'Recuperação confirmada'}',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Da separação ${chave['CodSepararEstoqueOrigem']} para a separação ${chave['CodSepararEstoque']}${destino == null ? "" : " · Percurso ${destino.percurso} · Estágio ${destino.item}"}',
                ),
                const SizedBox(height: 10),
                Text(
                  texto,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: revisao.alterada || sobra
                        ? const Color(0xff8a4200)
                        : Colors.black87,
                  ),
                ),
                if (itens.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Flexible(
                    child: PreviaRecuperacaoGrid(
                      itens: itens,
                      nomes: {
                        for (final i in Get.find<SepararGridController>().itens)
                          i.codProduto: i.nomeProduto,
                      },
                      confirmada: true,
                      historico: revisao.alterada,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Focus(
                  skipTraversal: true,
                  onKeyEvent: (_, event) =>
                      event.logicalKey == LogicalKeyboardKey.enter ||
                          event.logicalKey == LogicalKeyboardKey.numpadEnter
                      ? KeyEventResult.handled
                      : KeyEventResult.ignored,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ButtonFormElement(
                        name: 'Revisar depois',
                        focusNode: controller.notConfirmationFocusNode,
                        onPressed: controller.notConfirmationOnPressed,
                      ),
                      const SizedBox(width: 8),
                      ButtonFormElement(
                        name: acao,
                        focusNode: controller.confirmationFocusNode,
                        onPressed: controller.confirmationOnPressed,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
