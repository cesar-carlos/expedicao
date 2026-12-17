import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_dialog_close.dart';
import '../../app/app_dialog_route.dart';
import '../../app/app_raw_keyboard.dart';
import '../../model/retirada_recuperacao.dart';
import '../../repository/expedicao_carrinho_percurso/recuperacao_carrinho_repository.dart';
import '../../service/sessao_revisao_recuperacao.dart';
import '../common/form_element/button_form_element.dart';

class RetiradaRecuperacaoDialog extends StatefulWidget {
  final SessaoRevisaoRecuperacao sessao;
  final ItemRecuperacao item;
  final String produto;
  const RetiradaRecuperacaoDialog._(this.sessao, this.item, this.produto);

  static Future<String?> mostrar(
    BuildContext context,
    SessaoRevisaoRecuperacao sessao,
    ItemRecuperacao item,
    String produto,
  ) => showAppDialog<String>(
    context: context,
    canCloseWindow: false,
    exclusivo: RetiradaRecuperacaoDialog,
    builder: (_) => RetiradaRecuperacaoDialog._(sessao, item, produto),
  );

  @override
  State<RetiradaRecuperacaoDialog> createState() => _RetiradaState();
}

class _RetiradaState extends State<RetiradaRecuperacaoDialog> {
  final _foco = FocusNode();
  final _total = TextEditingController();
  final _fechar = DialogCloseGuard();
  String? _erro;

  @override
  void dispose() {
    _foco.dispose();
    _total.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.sessao,
    builder: (context, _) {
      final progresso = widget.sessao.atual.progresso(widget.item)!;
      final numero = RetiradaRecuperacao.exibir;
      final unidade = widget.item.unidade;
      final falha = widget.sessao.falha;
      final contar = widget.sessao.contando;
      final acumulado = contar
          ? progresso.totalPelaContagem(_total.text)
          : null;
      final ativo = !widget.sessao.ocupada && falha == null;
      void fechar() => _fechar.close<String>(context: context);
      void confirmar() {
        if (!ativo) return;
        final valor = contar
            ? progresso.totalPelaContagem(_total.text)
            : progresso.normalizarTotal(_total.text);
        if (valor == null) {
          setState(
            () => _erro = contar
                ? 'Confira a sobra. Informe de 0 a ${numero(progresso.pendente)} $unidade, com até 4 casas decimais. Se houver mais, solicite supervisão.'
                : 'Informe mais de ${numero(progresso.retirada)} e até ${numero(progresso.prevista)}, com até 4 casas decimais.',
          );
          return;
        }
        _fechar.close<String>(
          context: context,
          result: contar ? _total.text : valor,
        );
      }

      return AppKeyboardListener(
        focusNode: _foco,
        onKey: (evento) {
          final tecla = evento.logicalKey;
          if (tecla == LogicalKeyboardKey.f12 ||
              tecla == LogicalKeyboardKey.escape) {
            if (isRawKeyDown(evento)) {
              if (tecla == LogicalKeyboardKey.escape) {
                fechar();
              } else {
                confirmar();
              }
            }
            return KeyEventResult.handled;
          }
          if (tecla == LogicalKeyboardKey.enter ||
              tecla == LogicalKeyboardKey.numpadEnter) {
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: AlertDialog(
          title: Text(
            contar ? 'Conferir a sobra física' : 'Registrar retirada',
          ),
          content: SizedBox(
            width: 430,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.produto,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  if (falha != null)
                    Text('Pare a retirada. $falha')
                  else ...[
                    Text(
                      'Sobra de ${numero(progresso.prevista)} $unidade · Já registrado ${numero(progresso.retirada)} $unidade',
                    ),
                    const SizedBox(height: 10),
                    Text(
                      contar
                          ? 'Restam ${numero(progresso.pendente)} $unidade pelo sistema. Conte somente o excesso que ainda está no carrinho. Mantenha os produtos do pedido no lugar.'
                          : 'Confira o carrinho. Informe o total já retirado, incluindo o que registrou antes.',
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _total,
                      autofocus: true,
                      onChanged: (_) => setState(() => _erro = null),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: contar
                            ? 'Sobra ainda no carrinho ($unidade)'
                            : 'Total retirado ($unidade)',
                        border: const OutlineInputBorder(),
                        helperText: acumulado == null
                            ? null
                            : 'Ao confirmar, o total retirado será de ${numero(acumulado)} $unidade.',
                        helperMaxLines: 2,
                        errorText: _erro,
                        errorMaxLines: 3,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            ButtonFormElement(name: 'Voltar', onPressed: fechar),
            if (ativo)
              ButtonFormElement(
                name: contar ? 'Confirmar contagem' : 'Registrar total',
                onPressed: confirmar,
              ),
          ],
        ),
      );
    },
  );
}
