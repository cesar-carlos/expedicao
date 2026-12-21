import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_dialog_route.dart';
import '../../app/app_socket_config.dart';
import '../../app/app_error.dart';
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
    AppSocketConfig socket,
    Future<List<OperacaoConferencia>> Function() consultar,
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
          child: ValueListenableBuilder<Object?>(
            valueListenable: socket.conexaoAtual,
            builder: (_, sessao, _) => _Historico(
              key: ValueKey(sessao),
              conectado: sessao != null,
              consultar: consultar,
              builder: (conteudo, atualizar) => AlertDialog(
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
                      Expanded(child: conteudo),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: atualizar,
                    child: const Text('Atualizar'),
                  ),
                  ButtonFormElement(
                    name: 'Fechar',
                    focusNode: c.confirmationFocusNode,
                    onPressed: c.confirmationOnPressed,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static Widget _lista(List<OperacaoConferencia> linhas) => linhas.isEmpty
      ? const Center(child: Text('Nenhuma operação encontrada.'))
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
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        r.aplicada ? 'Aplicada' : 'Não aplicada',
                        style: TextStyle(
                          color: r.aplicada
                              ? Colors.green.shade800
                              : Colors.deepOrange.shade900,
                        ),
                      ),
                      Text('Operador ${r.autor}'),
                      if (r.acao == 'F4')
                        Text('Carrinho ${r.carrinho ?? "indisponível"}'),
                      Text('Percurso ${r.percurso ?? "indisponível"}'),
                      if (r.estagio != null) Text('Estágio ${r.estagio}'),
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
        );
}

class _Historico extends StatefulWidget {
  final bool conectado;
  final Future<List<OperacaoConferencia>> Function() consultar;
  final Widget Function(Widget, VoidCallback?) builder;
  const _Historico({
    super.key,
    required this.conectado,
    required this.consultar,
    required this.builder,
  });
  @override
  State<_Historico> createState() => _HistoricoState();
}

class _HistoricoState extends State<_Historico> {
  bool carregando = false;
  Widget conteudo = const Center(
    child: Text('Sem conexão. O histórico será atualizado ao reconectar.'),
  );

  @override
  void initState() {
    super.initState();
    if (widget.conectado) _atualizar();
  }

  Future<void> _atualizar() async {
    if (carregando) return;
    setState(() {
      carregando = true;
      conteudo = const Center(child: Text('Consultando operações…'));
    });
    Widget resultado;
    try {
      resultado = OperacoesConferenciaDialog._lista(await widget.consultar());
    } catch (erro) {
      resultado = Center(child: Text(AppError.display(erro)));
    }
    if (!mounted) return;
    setState(() {
      carregando = false;
      conteudo = resultado;
    });
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    conteudo,
    carregando || !widget.conectado ? null : _atualizar,
  );
}
