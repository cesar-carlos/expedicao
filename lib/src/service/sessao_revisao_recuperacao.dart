import 'dart:async';

import 'package:flutter/foundation.dart';

import '../app/app_error.dart';
import '../repository/expedicao_carrinho_percurso/recuperacao_carrinho_repository.dart';
import '../repository/expedicao_carrinho_percurso/revisao_recuperacao_repository.dart';

class RevisaoExigeSupervisor extends AppError {
  RevisaoExigeSupervisor()
    : super(
        'O carrinho mudou. Solicite a conferência física pelo menu Supervisão F11.',
      );
}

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
  bool get supervisao => repositorio.supervisao || atual.exigeSupervisao;

  final bool _retomada;
  final _contados = <ItemRecuperacao>{};
  bool get contando =>
      _retomada && !atual.alterada && _contados.length < atual.retiradas.length;
  bool contado(ItemRecuperacao item) => _contados.contains(item);
  int get faltamContar => atual.retiradas.length - _contados.length;
  bool get disponivel =>
      !ocupada &&
      falha == null &&
      !contando &&
      atual.podeRevisar &&
      atual.completa;

  SessaoRevisaoRecuperacao(
    this.repositorio,
    this._atual, {
    bool retomada = true,
  }) : _retomada = retomada || _atual.teveReserva,
       _sessao = repositorio.socket.sessionId,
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

  // O relógio da tela é informativo. Só uma nova consulta pode liberar a espera.
  Future<bool> atualizarReserva() async {
    _validar();
    final nova = await repositorio.consultar(atual.tentativa, atual.destino!);
    _validar();
    nova.conferir(atual.itens, comIdentidade: true);
    _atual = nova;
    return nova.revisada || !nova.reservadaPorOutra;
  }

  Future<void> contar(ItemRecuperacao item, String restante) async {
    if (_renovando) {
      try {
        await _envio;
      } catch (_) {
        return;
      }
    }
    final progresso = atual.progresso(item);
    final total = progresso?.totalPelaContagem(restante);
    if (ocupada ||
        !contando ||
        contado(item) ||
        total == null ||
        !atual.minhaSessao ||
        !atual.podeRevisar) {
      return;
    }
    try {
      _validar();
      if (progresso!.retirada != total) {
        await _registrar(item: item, total: total);
        _validar();
      }
      if (atual.progresso(item)?.retirada == total) {
        _contados.add(item);
        notifyListeners();
      }
    } catch (erro) {
      _interromper(erro);
    }
  }

  Future<void> registrar(ItemRecuperacao item, String total) async {
    if (contando ||
        !atual.podeRevisar ||
        atual.alterada ||
        !atual.minhaSessao) {
      return;
    }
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

  Future<Never> _semPermissao(RevisaoRecuperacao revisao) async {
    if (revisao.minhaSessao) await repositorio.liberar(revisao);
    _validar();
    if (revisao.exigeSupervisao) throw RevisaoExigeSupervisor();
    throw AppError('Confira a autorização para a revisão deste carrinho.');
  }

  Future<bool> executar(
    Future<bool> Function(SessaoRevisaoRecuperacao) mostrar, {
    Future<void> Function(RevisaoRecuperacao)? antesDaCiencia,
  }) async {
    _validar();
    if (atual.itens.isEmpty) {
      final ok = await mostrar(this);
      _validar();
      return ok;
    }
    if (!atual.podeRevisar) await _semPermissao(atual);
    if (atual.reservadaPorOutra) {
      final continuar = await mostrar(this);
      _validar();
      if (!continuar) return false;
      if (atual.revisada) return true;
      if (atual.reservadaPorOutra) {
        throw AppError('A revisão continua reservada em outra estação.');
      }
      if (!atual.podeRevisar) await _semPermissao(atual);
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
    if (!disponivel) {
      throw AppError(
        'Ainda há sobras pendentes. Confira os produtos antes de concluir.',
      );
    }
    final ultima = await repositorio.consultar(atual.tentativa, atual.destino!);
    ultima.conferir(atual.itens, comIdentidade: true);
    _validar();
    if (ultima.revisada) return true;
    if (!ultima.podeRevisar) await _semPermissao(ultima);
    if (!ultima.minhaSessao ||
        ultima.versao != atual.versao ||
        ultima.alterada != atual.alterada ||
        !mapEquals(ultima.retiradas, atual.retiradas)) {
      throw AppError(
        'O carrinho ou a reserva mudou durante a revisão. Confira novamente pelo F11.',
      );
    }
    if (antesDaCiencia != null) {
      await antesDaCiencia(ultima);
      _validar();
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
