import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_dialog_route.dart';
import '../../app/app_raw_keyboard.dart';
import '../../repository/expedicao_conferir/operacoes_conferencia_repository.dart';
import '../common/confirmation_dialog/confirmation_dialog_controller.dart';
import '../common/form_element/button_form_element.dart';

class OperacoesConferenciaDialog {
  static String _local(DateTime utc) {
    final data = utc.toLocal();
    String dois(int n) => n.toString().padLeft(2, '0');
    return '${dois(data.day)}/${dois(data.month)}/${data.year}  ${dois(data.hour)}:${dois(data.minute)}:${dois(data.second)}';
  }

  static Future<void> show(
    int documento,
    List<OperacaoConferencia> linhas,
  ) async {
    await showAppDialog<bool>(
      context: Get.context!,
      canCloseWindow: false,
      exclusivo: OperacoesConferenciaDialog,
      builder: (_) => LocalDialogBuilder<ConfirmationDialogController>(
        init: ConfirmationDialogController(),
        builder: (c) => AppKeyboardListener(
          focusNode: c.formFocusNode,
          onKey: c.handleKeyEvent,
          child: AlertDialog(
            title: Text('Operações da conferência $documento'),
            content: SizedBox(
              width: 690,
              height: 410,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Até 50 operações recentes · Horário local · Somente consulta',
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Se uma operação não aparecer, confira a situação atual antes de agir.',
                  ),
                  const Divider(),
                  Expanded(
                    child: linhas.isEmpty
                        ? const Center(
                            child: Text('Nenhuma operação encontrada.'),
                          )
                        : Scrollbar(
                            child: ListView.separated(
                              itemCount: linhas.length,
                              separatorBuilder: (_, _) => const Divider(),
                              itemBuilder: (_, i) {
                                final r = linhas[i];
                                final acao = r.acao == 'F4'
                                    ? 'F4 · Abertura'
                                    : 'F12 · Finalização';
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 14,
                                      runSpacing: 3,
                                      children: [
                                        Text(_local(r.registradaEm)),
                                        Text(
                                          acao,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          r.aplicada
                                              ? 'Aplicada'
                                              : 'Não aplicada',
                                          style: TextStyle(
                                            color: r.aplicada
                                                ? Colors.green.shade800
                                                : Colors.deepOrange.shade900,
                                          ),
                                        ),
                                        Text('Operador ${r.autor}'),
                                        if (r.estagio != null)
                                          Text('Estágio ${r.estagio}'),
                                      ],
                                    ),
                                    SelectableText(
                                      'UUID ${r.operacao}',
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              ButtonFormElement(
                name: 'Fechar',
                focusNode: c.confirmationFocusNode,
                onPressed: c.confirmationOnPressed,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
