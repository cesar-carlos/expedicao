import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_dialog_close.dart';
import '../../app/app_error.dart';
import '../../app/app_raw_keyboard.dart';
import '../../service/sessao_revisao_recuperacao.dart';
import '../common/form_element/button_form_element.dart';

class ReservaRecuperacaoDialog extends StatefulWidget {
  const ReservaRecuperacaoDialog(this.sessao, {super.key});
  final SessaoRevisaoRecuperacao sessao;

  @override
  State<ReservaRecuperacaoDialog> createState() => _ReservaState();
}

class _ReservaState extends State<ReservaRecuperacaoDialog> {
  final _foco = FocusNode();
  final _guarda = DialogCloseGuard();
  late Timer _timer;
  late int _segundos;
  bool _consultando = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _reiniciar();
  }

  void _reiniciar() {
    _segundos = widget.sessao.atual.segundosReserva;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(
        () => _segundos = (widget.sessao.atual.segundosReserva - timer.tick)
            .clamp(0, 120),
      );
      if (_segundos == 0) timer.cancel();
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _foco.dispose();
    super.dispose();
  }

  void _fechar() {
    if (!_consultando) _guarda.close<bool>(context: context, result: false);
  }

  Future<void> _atualizar() async {
    if (_consultando || _erro != null) return;
    setState(() => _consultando = true);
    _timer.cancel();
    try {
      final liberada = await widget.sessao.atualizarReserva();
      if (!mounted) return;
      if (liberada) {
        _guarda.close<bool>(context: context, result: true);
        return;
      }
      _reiniciar();
    } catch (erro) {
      if (!mounted) return;
      _erro = AppError.display(erro);
    }
    setState(() => _consultando = false);
  }

  @override
  Widget build(BuildContext context) => AppKeyboardListener(
    focusNode: _foco,
    onKey: (evento) {
      final tecla = evento.logicalKey;
      if (tecla == LogicalKeyboardKey.f12 ||
          tecla == LogicalKeyboardKey.escape) {
        if (isRawKeyDown(evento)) {
          if (tecla == LogicalKeyboardKey.escape) {
            _fechar();
          } else {
            _atualizar();
          }
        }
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
    child: AlertDialog(
      title: Text(
        'Carrinho ${widget.sessao.atual.tentativa.chave['CodCarrinho']} em revisão',
      ),
      content: SizedBox(
        width: 430,
        child: Text(
          _erro ??
              (_consultando
                  ? 'Consultando a reserva…'
                  : _segundos == 0
                  ? 'O prazo estimado terminou. Atualize para verificar se a outra sessão renovou a reserva. Aguarde a liberação antes de retirar produtos.'
                  : 'Outra sessão reservou o carrinho por mais $_segundos s e pode renovar o prazo. Não retire produtos. Atualize para verificar se a revisão já está disponível.'),
        ),
      ),
      actions: [
        ButtonFormElement(
          name: 'Voltar',
          onPressed: _consultando ? null : _fechar,
        ),
        if (_erro == null)
          ButtonFormElement(
            name: 'Atualizar',
            onPressed: _consultando ? null : _atualizar,
          ),
      ],
    ),
  );
}
