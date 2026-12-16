import 'dart:async';

import 'package:app_expedicao/src/app/app_error.dart';

class SocketRecovery {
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
  bool get blocksMutation => _dirty || isRefreshing || _reviewRequired;

  void register(Object owner, Future<void> Function() reload) {
    _readers[owner] = reload;
    if (isRefreshing) invalidate();
  }

  void unregister(Object owner) {
    _readers.remove(owner);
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

  Future<void> _reload() async {
    // Uma nova leitura só é tentada se houve mudança durante o snapshot.
    for (var attempt = 0; attempt < 3; attempt++) {
      if (!canRead()) {
        throw AppError('Reconecte ao servidor para atualizar os dados.');
      }
      if (_readers.isEmpty) {
        throw AppError(
          'Abra o documento para conferir o estado gravado antes de continuar.',
        );
      }
      final revision = _revision;
      for (final entry in Map.of(_readers).entries) {
        if (_readers[entry.key] != entry.value) continue;
        await entry.value();
      }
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
      for (final entry in Map.of(_reviews).entries) {
        if (_reviews[entry.key] != entry.value) continue;
        await entry.value();
      }
      if (!canRead()) {
        throw AppError('A conexão caiu durante a atualização dos dados.');
      }
      if (revision == _revision) {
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
