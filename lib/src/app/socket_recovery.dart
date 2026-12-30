import 'dart:async';

import 'package:flutter/foundation.dart' show ValueNotifier, ValueListenable;

import 'package:app_expedicao/src/app/app_error.dart';

class AvisoRecuperacao {
  final String mensagem;
  final Future<void> Function() confirmar;
  AvisoRecuperacao(this.mensagem, this.confirmar);
}

class SocketRecovery {
  // O aplicativo abre um único processo por janela. A decisão é anterior às
  // grades. O resultado só fica disponível depois de validar todo o processo.
  final _aviso = ValueNotifier<AvisoRecuperacao?>(null);
  ValueListenable<AvisoRecuperacao?> get aviso => _aviso;
  Future<void> Function()? _resolver;
  Future<AvisoRecuperacao?> Function()? _conferir;
  String? _chave;
  bool _confirmando = false;

  void resolverAntesDasGrades(
    String chave,
    Future<void> Function() resolver,
    Future<AvisoRecuperacao?> Function() conferir,
  ) {
    if (_chave != null && _chave != chave) {
      throw AppError(
        'Confira o resultado da operação anterior antes de continuar.',
      );
    }
    _chave = chave;
    _resolver = resolver;
    _conferir = conferir;
    invalidate();
  }

  void _encerrarResolucao() {
    _resolver = null;
    _conferir = null;
    _chave = null;
  }

  Future<void> confirmarLeitura(AvisoRecuperacao exibido) async {
    if (_confirmando) return;
    if (_dirty || isRefreshing || !canRead() || exibido != _aviso.value) {
      await refresh();
      throw AppError(
        'Confira a situação atualizada antes de confirmar a leitura.',
      );
    }
    _confirmando = true;
    try {
      await exibido.confirmar();
      if (_aviso.value == exibido) {
        _encerrarResolucao();
        _aviso.value = null;
        if (!_dirty && !isRefreshing && _avisoLote == null) {
          _reviewRequired = false;
        }
      }
    } catch (_) {
      invalidate();
      rethrow;
    } finally {
      _confirmando = false;
    }
  }

  Future<void> Function()? revalidarPerfil;
  final bool Function() canRead;
  final Map<Object, Future<void> Function()> _readers = {};
  final Map<Object, Future<void> Function()> _validators = {};
  final Map<Object, Future<void> Function()> _reviews = {};
  Future<void>? _refreshing;
  int _revision = 0;
  String? _avisoLote;
  void registrarResultadoLote(String aviso) {
    _avisoLote = aviso;
    _reviewRequired = true;
  }

  bool _dirty = false;
  bool _reviewRequired = false;
  int _uncertainties = 0;
  final List<Future<void> Function()> _pendingChecks = [];

  SocketRecovery({required this.canRead});

  int get revision => _revision;
  bool get needsRefresh => _dirty;
  bool get isRefreshing => _refreshing != null;
  bool get blocksMutation =>
      _dirty ||
      isRefreshing ||
      _reviewRequired ||
      _aviso.value != null ||
      _confirmando;

  final _saldos = <Object, bool Function(Map<String, dynamic>)>{};

  void conferirSaldo(Map<String, dynamic> linha) {
    if (_saldos.isEmpty || _saldos.values.any((confere) => !confere(linha))) {
      throw AppError('A grade diverge do saldo atual. Atualize a separação.');
    }
  }

  void register(
    Object owner,
    Future<void> Function() reload, {
    bool Function(Map<String, dynamic>)? confereSaldo,
  }) {
    if (confereSaldo != null) _saldos[owner] = confereSaldo;
    _readers[owner] = reload;
    if (isRefreshing) invalidate();
  }

  void unregister(Object owner) {
    _readers.remove(owner);
    _saldos.remove(owner);
    _validators.remove(owner);
    _reviews.remove(owner);
    if (isRefreshing) invalidate();
  }

  void registerValidator(Object owner, Future<void> Function() validate) {
    _validators[owner] = validate;
    if (isRefreshing) invalidate();
  }

  // Uma revisão remota só pode ocorrer após resolver as tentativas locais.
  // A primeira leitura também deve terminar antes de liberar gravações.
  void registerReview(Object owner, Future<void> Function() review) {
    _reviews[owner] = review;
    _dirty = true;
    if (isRefreshing) invalidate();
  }

  void invalidate() {
    _revision++;
    _dirty = true;
    _reviewRequired = true;
  }

  void mutationUncertain() {
    _uncertainties++;
    _reviewRequired = true;
    invalidate();
  }

  void requireCheck(Future<void> Function() check) {
    _pendingChecks.add(check);
    invalidate();
  }

  /// Guarda apenas a releitura, nunca a mutação. A operação de escrita é
  /// serializada por SocketMutationOperation e pode sobreviver à tela.
  Future<void> monitorMutation(
    Future<void> Function() send, {
    required Future<void> Function() reconcile,
    Future<void> Function()? onRejected,
  }) async {
    final before = _uncertainties;
    try {
      await send();
    } catch (_) {
      if (_uncertainties != before) {
        requireCheck(reconcile);
      } else {
        await onRejected?.call();
      }
      rethrow;
    }
  }

  void receivedChange() {
    if (isRefreshing) invalidate();
  }

  Future<void> refresh() {
    if (!_dirty) return Future.value();
    return _refreshing ??= Future<void>.microtask(_reload)
        .whenComplete(() => _refreshing = null);
  }

  // Na confirmação do F9, atualizar as telas sem executar conciliações
  // recursivas enquanto o arquivo da própria operação está sob trava.
  Future<void> relerGrades() async {
    if (_readers.isEmpty) {
      throw AppError(
        'Abra o documento para conferir o estado gravado antes de continuar.',
      );
    }
    for (final entry in Map.of(_readers).entries) {
      if (_readers[entry.key] != entry.value) continue;
      await entry.value();
    }
  }

  Future<void> _reload() async {
    // Uma nova leitura só é tentada se houve mudança durante o snapshot.
    for (var attempt = 0; attempt < 3; attempt++) {
      if (!canRead()) {
        throw AppError('Reconecte ao servidor para atualizar os dados.');
      }
      final revision = _revision;
      if (_resolver != null) await _resolver!();
      if (revision != _revision) continue;
      await relerGrades();
      if (revision != _revision) continue;
      // Primeiro atualiza todas as telas, depois decide se pode liberar a ação.
      for (final entry in Map.of(_validators).entries) {
        if (_validators[entry.key] != entry.value) continue;
        await entry.value();
      }
      if (revision != _revision) continue;
      for (final check in List.of(_pendingChecks)) {
        await check();
      }
      if (revision != _revision) continue;
      await revalidarPerfil?.call();
      if (revision != _revision) continue;
      for (final entry in Map.of(_reviews).entries) {
        if (_reviews[entry.key] != entry.value) continue;
        await entry.value();
      }
      if (revision != _revision) continue;
      final aviso = _conferir == null ? null : await _conferir!();
      if (!canRead()) {
        throw AppError('A conexão caiu durante a atualização dos dados.');
      }
      if (revision == _revision) {
        if (_conferir != null) {
          // Uma reconexão antes da ciência exige resolver o mesmo UUID novamente.
          if (aviso == null) _encerrarResolucao();
          _aviso.value = aviso;
        }
        _pendingChecks.clear();
        _dirty = false;
        return;
      }
    }
    throw AppError('Os dados mudaram durante a atualização. Tente novamente.');
  }

  Future<void> beforeMutation() async {
    final stale = blocksMutation;
    if (!stale) return;
    await refresh();
    if (_aviso.value != null || _confirmando) {
      throw AppError(
        'Confirme a leitura do resultado na tela da conferência. Esta tentativa não foi enviada.',
      );
    }
    _reviewRequired = false;
    final aviso = _avisoLote;
    _avisoLote = null;
    // Nunca aproveitar um payload calculado antes da releitura das grades.
    throw AppError(
      '${aviso == null ? "" : "$aviso "}O estado gravado foi consultado e as grades foram atualizadas. '
      'Confira os itens e a situação antes de iniciar uma nova ação. '
      'Esta tentativa não foi enviada.',
    );
  }
}
