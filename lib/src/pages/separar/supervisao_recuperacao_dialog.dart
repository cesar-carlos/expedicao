import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_dialog_close.dart';
import '../../app/app_dialog_route.dart';
import '../../app/app_raw_keyboard.dart';
import '../../repository/expedicao_carrinho_percurso/revisao_recuperacao_repository.dart';
import '../common/form_element/button_form_element.dart';

class SupervisaoRecuperacaoDialog extends StatefulWidget {
  final List<RevisaoRecuperacao> lista;
  const SupervisaoRecuperacaoDialog._(this.lista);

  static Future<RevisaoRecuperacao?> escolher(List<RevisaoRecuperacao> lista) =>
      showAppDialog<RevisaoRecuperacao>(
        context: Get.context!,
        canCloseWindow: false,
        exclusivo: SupervisaoRecuperacaoDialog,
        builder: (_) => SupervisaoRecuperacaoDialog._(lista),
      );

  @override
  State<SupervisaoRecuperacaoDialog> createState() => _SupervisaoState();
}

class _SupervisaoState extends State<SupervisaoRecuperacaoDialog> {
  final _foco = FocusNode();
  final _guarda = DialogCloseGuard();
  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  void _fechar([RevisaoRecuperacao? escolha]) =>
      _guarda.close<RevisaoRecuperacao>(context: context, result: escolha);

  @override
  Widget build(BuildContext context) => AppKeyboardListener(
    focusNode: _foco,
    onKey: (evento) {
      if (evento.logicalKey == LogicalKeyboardKey.escape) {
        if (isRawKeyDown(evento)) _fechar();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
    child: AlertDialog(
      title: const Text('Supervisão das recuperações'),
      content: SizedBox(
        width: 570,
        height: 350,
        child: ListView.builder(
          itemCount: widget.lista.length,
          itemBuilder: (context, index) {
            final r = widget.lista[index];
            final chave = r.tentativa.chave;
            final indisponivel = r.emUso && !r.minhaSessao;
            return ListTile(
              title: Text(
                'Carrinho ${chave['CodCarrinho']} · Estágio ${r.destino!.item}',
              ),
              subtitle: Text(
                'Da separação ${chave['CodSepararEstoqueOrigem']} para ${chave['CodSepararEstoque']}\n${r.alterada
                    ? "Histórico alterado"
                    : r.retiradas.isEmpty
                    ? "Sem sobras"
                    : "Com sobras"}',
              ),
              trailing: indisponivel
                  ? ButtonFormElement(
                      name: 'Consultar reserva',
                      onPressed: () => _fechar(r),
                    )
                  : ButtonFormElement(
                      name: 'Revisar',
                      onPressed: () => _fechar(r),
                    ),
            );
          },
        ),
      ),
      actions: [ButtonFormElement(name: 'Voltar', onPressed: () => _fechar())],
    ),
  );
}
