import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_dialog_route.dart';
import '../../app/app_socket_config.dart';
import '../../app/app_raw_keyboard.dart';
import '../../model/processo_executavel_model.dart';
import '../../repository/expedicao_carrinho_percurso/recuperacao_carrinho_repository.dart';
import '../../service/pendencia_recuperacao.dart';
import '../../service/sessao_revisao_recuperacao.dart';
import '../common/confirmation_dialog/confirmation_dialog_controller.dart';
import '../common/form_element/button_form_element.dart';
import '../common/message_dialog/message_dialog_view.dart';
import 'grid/previa_recuperacao_grid.dart';
import 'reserva_recuperacao_dialog.dart';
import 'grid/separar_grid_controller.dart';

class RevisaoRecuperacaoDialog extends StatelessWidget {
  final SessaoRevisaoRecuperacao sessao;
  final ConfirmationDialogController controller;
  const RevisaoRecuperacaoDialog._(this.sessao, this.controller);

  // F11 volta à revisão adiada sem pedir a etiqueta nem preparar outra operação.
  static Future<bool> tratarPendencia() async {
    final recovery = Get.find<AppSocketConfig>().recovery;
    if (!recovery.blocksMutation) return false;
    if (recovery.isRefreshing) return true;
    try {
      await recovery.beforeMutation();
    } on AvisoSupervisaoAdiado {
      return true;
    } catch (erro) {
      if (Get.context != null) {
        await MessageDialogView.showError(context: Get.context!, error: erro);
      }
    }
    return true;
  }

  static bool _confere(TentativaRecuperacao tentativa) {
    final chave = tentativa.chave;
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

  static Future<void> solicitarSupervisao(TentativaRecuperacao tentativa) async {
    if (!_confere(tentativa) || Get.context == null) return;
    await MessageDialogView.show(
      context: Get.context!,
      message: 'Carrinho ${tentativa.chave["CodCarrinho"]} recuperado. Revisão pendente.',
      detail: 'O conteúdo mudou. Não retire mais itens. Solicite a conferência '
          'física pelo menu Supervisão F11. Você pode continuar nos outros carrinhos disponíveis.',
    );
  }

  static Future<bool> confirmarLeitura(
    TentativaRecuperacao tentativa,
    DestinoRecuperado destino,
  ) async {
    if (!_confere(tentativa) || Get.context == null) return false;
    final chave = tentativa.chave;
    late final controller = ConfirmationDialogController();
    final leu = await showAppDialog<bool>(
      context: Get.context!,
      canCloseWindow: false,
      exclusivo: RevisaoRecuperacaoDialog,
      builder: (_) => LocalDialogBuilder<ConfirmationDialogController>(
        init: controller,
        builder: (c) => AppKeyboardListener(
          focusNode: c.formFocusNode,
          onKey: (event) {
            if (event.logicalKey == LogicalKeyboardKey.escape ||
                event.logicalKey == LogicalKeyboardKey.f12) {
              return c.handleKeyEvent(event);
            }
            return KeyEventResult.ignored;
          },
          child: Focus(
            skipTraversal: true,
            onKeyEvent: (_, event) =>
                event.logicalKey == LogicalKeyboardKey.enter ||
                    event.logicalKey == LogicalKeyboardKey.numpadEnter
                ? KeyEventResult.handled
                : KeyEventResult.ignored,
            child: AlertDialog(
              title: const Text('Revisão confirmada'),
              content: SizedBox(
                width: 420,
                child: SingleChildScrollView(
                  child: Text(
                    'O servidor confirmou a revisão do carrinho ${chave['CodCarrinho']} '
                    'na separação ${chave['CodSepararEstoque']}.\n'
                    'Percurso ${destino.percurso} · Estágio ${destino.item}\n\n'
                    'Não repita as retiradas. Se escolher ler depois, use F11 para voltar a este aviso.',
                  ),
                ),
              ),
              actions: [
                ButtonFormElement(
                  name: 'Ler depois',
                  focusNode: c.notConfirmationFocusNode,
                  onPressed: c.notConfirmationOnPressed,
                ),
                ButtonFormElement(
                  name: 'Li o aviso',
                  focusNode: c.confirmationFocusNode,
                  onPressed: c.confirmationOnPressed,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return leu == true && _confere(tentativa);
  }

  static Future<bool> mostrar(SessaoRevisaoRecuperacao sessao) async {
    final revisao = sessao.atual;
    bool confere() => _confere(revisao.tentativa);
    if (!confere() || Get.context == null) return false;
    sessao.contextoValido = confere;
    if (revisao.reservadaPorOutra) {
      final continuar = await showAppDialog<bool>(
        context: Get.context!,
        canCloseWindow: false,
        exclusivo: ReservaRecuperacaoDialog,
        builder: (_) => ReservaRecuperacaoDialog(sessao),
      );
      return continuar == true && confere();
    }
    late final controller = ConfirmationDialogController();
    final ok = await showAppDialog<bool>(
      context: Get.context!,
      canCloseWindow: false,
      exclusivo: RevisaoRecuperacaoDialog,
      builder: (_) => LocalDialogBuilder<ConfirmationDialogController>(
        init: controller,
        builder: (c) => ListenableBuilder(
          listenable: sessao,
          builder: (_, _) => RevisaoRecuperacaoDialog._(sessao, c),
        ),
      ),
    );
    return ok == true && confere();
  }

  @override
  Widget build(BuildContext context) {
    final revisao = sessao.atual;
    final disponivel = sessao.disponivel;
    final chave = revisao.tentativa.chave;
    final destino = revisao.destino;
    final itens = revisao.itens.keys.toList();
    final sobra = itens.any((i) => i.retirar != '0.0000');
    final texto = switch ((destino, itens.isEmpty, revisao.alterada, sobra)) {
      (null, _, _, _) => 'O servidor impediu esta recuperação. Nenhum item foi incluído pelo F11. Não retire produtos por esta tentativa.',
      (_, true, _, _) => 'Esta recuperação antiga não tem a lista de produtos registrada. Confira manualmente o carrinho e o histórico antes de continuar.',
      (_, _, true, _) =>
        sobra
            ? 'O carrinho mudou. Esta grade é histórica. Não repita retiradas. Um supervisor deve conferir o conteúdo físico antes de concluir.'
            : 'O carrinho mudou depois da recuperação. Confira a situação atual antes de movimentar produtos.',
      (_, _, _, true) when sessao.contando =>
        'Antes de retirar produtos, conte a sobra que ainda está no carrinho. Confirme a contagem de cada linha, inclusive quando for zero. Linhas a conferir (${sessao.faltamContar}).',
      (_, _, _, true) =>
        revisao.completa
            ? 'Todas as sobras foram registradas. Confira o conteúdo do carrinho antes de concluir.'
            : 'Confira o carrinho antes de retirar produtos. Registre o total já retirado de cada produto, mesmo que parcial. Não repita retiradas.',
      _ => 'Confira os produtos recuperados no carrinho. Não há sobras para retirar.',
    };
    final acao = destino == null
        ? 'Entendi'
        : itens.isEmpty
        ? 'Conferi manualmente'
        : revisao.alterada
        ? (sobra ? 'Conferi o carrinho e o histórico' : 'Conferi o histórico')
        : sobra
        ? 'Conferi e retirei as sobras'
        : 'Conferi os produtos';
    return AppKeyboardListener(
      focusNode: controller.formFocusNode,
      onKey: (event) {
        // Um código de barras seguido de Enter não pode registrar ciência.
        if (event.logicalKey == LogicalKeyboardKey.f12 ||
            event.logicalKey == LogicalKeyboardKey.escape) {
          if (sessao.ocupada ||
              (event.logicalKey == LogicalKeyboardKey.f12 && !disponivel)) {
            return KeyEventResult.handled;
          }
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
          constraints: const BoxConstraints(maxWidth: 1120, maxHeight: 620),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${sessao.supervisao ? "Supervisão · " : ""}Carrinho ${chave['CodCarrinho']} · ${destino == null ? 'Recuperação não aplicada' : 'Recuperação confirmada'}',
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
                  sessao.falha == null
                      ? texto
                      : 'Pare a retirada. ${sessao.falha} Feche esta tela e consulte a revisão novamente.',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: revisao.alterada || sobra
                        ? const Color(0xff8a4200)
                        : Colors.black87,
                  ),
                ),
                if (sessao.ocupada) const LinearProgressIndicator(),
                if (itens.isNotEmpty && sessao.falha == null) ...[
                  const SizedBox(height: 10),
                  Flexible(
                    child: PreviaRecuperacaoGrid(
                      itens: itens,
                      nomes: {
                        for (final i in Get.find<SepararGridController>().itens)
                          i.codProduto: i.nomeProduto,
                      },
                      confirmada: true,
                      sessao: sessao,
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
                        name: sessao.falha == null
                            ? 'Revisar depois'
                            : 'Fechar',
                        focusNode: controller.notConfirmationFocusNode,
                        onPressed: sessao.ocupada
                            ? null
                            : controller.notConfirmationOnPressed,
                      ),
                      const SizedBox(width: 8),
                      if (disponivel)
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
