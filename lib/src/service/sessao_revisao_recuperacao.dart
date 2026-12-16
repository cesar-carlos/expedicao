import 'dart:async';

import 'package:flutter/foundation.dart';

import '../app/app_error.dart';
import '../repository/expedicao_carrinho_percurso/recuperacao_carrinho_repository.dart';
import '../repository/expedicao_carrinho_percurso/revisao_recuperacao_repository.dart';

/// A reserva pertence ao socket. Nenhum total é aplicado otimisticamente.
class SessaoRevisaoRecuperacao extends ChangeNotifier {
  final RevisaoRecuperacaoRepository repositorio;
  final String? _sessao;
  final int _revisao;
  final String _servidor;
  // O callback de um botão Flutter pode rodar fora da zona da gravação do F11.
  final _zona = Zone.current;
  RevisaoRecuperacao _atual;
  RevisaoRecuperacao get atual => _atual;
  final _tempo = Stopwatch();
  Timer? _timer;
  Future<void>? _envio;
  bool _encerrada = false;
  bool _renovando = false;
  bool Function()? contextoValido;
  bool get ocupada => _envio != null;
  String? _falha;
  String? get falha => _falha;
  bool get supervisao => repositorio.supervisao;

  SessaoRevisaoRecuperacao(this.repositorio, this._atual)
    : _sessao = repositorio.socket.sessionId,
      _revisao = repositorio.socket.recovery.revision,
      _servidor = repositorio.socket.servidor;

  void _validar() {
    final socket = repositorio.socket;
    if (_encerrada ||
        _falha != null ||
        contextoValido?.call() == false ||
        _sessao == null ||
        socket.sessionId != _sessao ||
        socket.servidor != _servidor ||
        socket.recovery.revision != _revisao ||
        !socket.recovery.canRead() ||
        _tempo.elapsed >= const Duration(seconds: 100)) {
      throw AppError(
        _falha ?? 'A revisão foi interrompida. Pare a retirada e confira o carrinho novamente pelo F11.',
      );
    }
  }

  void _interromper(Object erro) {
    _timer?.cancel();
    if (_encerrada || _falha != null) return;
    _falha = AppError.display(erro);
    notifyListeners();
  }

  Future<void> _enviar({ItemRecuperacao? item, String? total}) async {
    _validar();
    if (item == null) {
      // Conta desde o pedido, sem estender o prazo local pela latência.
      _tempo
        ..reset()
        ..start();
    }
    final nova = item == null
        ? await repositorio.reservar(_atual)
        : await repositorio.progresso(_atual, item, total!);
    _validar();
    _atual = nova;
  }

  Future<void> _registrar({ItemRecuperacao? item, String? total}) async {
    if (ocupada || _encerrada) return;
    _envio = _zona.run(() => _enviar(item: item, total: total));
    notifyListeners();
    try {
      await _envio;
    } catch (erro) {
      _interromper(erro);
    } finally {
      _envio = null;
      if (!_encerrada) notifyListeners();
    }
  }

  Future<void> registrar(ItemRecuperacao item, String total) async {
    if (_renovando) {
      try {
        await _envio;
      } catch (_) {
        // A renovação sinaliza a interrupção. Não transmitir o progresso.
        return;
      }
    }
    if (_falha == null) await _registrar(item: item, total: total);
  }

  Future<bool> executar(
    Future<bool> Function(SessaoRevisaoRecuperacao) mostrar,
  ) async {
    _validar();
    if (atual.itens.isEmpty) {
      final ok = await mostrar(this);
      _validar();
      return ok;
    }
    await _enviar();
    var proximaRenovacao = 40;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      try {
        _validar();
        if (!ocupada && timer.tick >= proximaRenovacao) {
          proximaRenovacao = timer.tick + 40;
          _renovando = true;
          unawaited(_registrar().whenComplete(() => _renovando = false));
        }
      } catch (erro) {
        _interromper(erro);
      }
    });
    final confirmar = await mostrar(this);
    _timer?.cancel();
    await _envio;
    _validar();
    if (!confirmar) {
      await repositorio.liberar(atual);
      return false;
    }
    if (!atual.completa) {
      throw AppError(
        'Ainda há sobras pendentes. Confira os produtos antes de concluir.',
      );
    }
    final ultima = await repositorio.consultar(atual.tentativa, atual.destino!);
    ultima.conferir(atual.itens, comIdentidade: true);
    _validar();
    if (ultima.revisada) return true;
    if (!ultima.minhaSessao ||
        ultima.versao != atual.versao ||
        ultima.alterada != atual.alterada ||
        !mapEquals(ultima.retiradas, atual.retiradas)) {
      throw AppError(
        'O carrinho ou a reserva mudou durante a revisão. Confira novamente pelo F11.',
      );
    }
    await repositorio.registrarCiencia(ultima);
    _validar();
    return true;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _encerrada = true;
    super.dispose();
  }
}
