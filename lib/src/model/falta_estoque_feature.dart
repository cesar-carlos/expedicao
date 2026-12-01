import 'package:flutter/foundation.dart';

/// Gate da falta de estoque neste coletor.
///
/// Release de cliente: desligado. Debug local: ligado. Instalador de teste:
/// `--dart-define=FALTA_ESTOQUE_TESTE=true`.
abstract final class FaltaEstoqueFeature {
  static const bool testeInterno = bool.fromEnvironment(
    'FALTA_ESTOQUE_TESTE',
    defaultValue: false,
  );

  static bool get habilitada => kDebugMode || testeInterno;
}
