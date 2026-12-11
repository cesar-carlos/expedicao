import 'package:app_expedicao/src/app/app_helper.dart';

/// Reading from the barcode field, with an optional `quantidade*codigo` shortcut.
///
/// Does not replace the Quantidade field. `5*12345` in the reader supplies
/// quantity `5` and code `12345`. A scan without `*` still uses the field.
/// Sector bind, unit conversion and remaining-quantity checks stay on the
/// callers and must run after [parse].
class AppScanQuantidade {
  /// Product code or barcode after stripping a quantity prefix.
  final String codigo;

  /// Quantity from `X*codigo`. `null` means use the Quantidade field.
  final double? quantidade;

  /// Whether the operator typed a quantity prefix without a code (`5*`).
  final bool atalhoSemCodigo;

  /// Whether the operator typed a non-positive quantity prefix (`0*123`).
  final bool atalhoQuantidadeInvalida;

  const AppScanQuantidade({
    required this.codigo,
    this.quantidade,
    this.atalhoSemCodigo = false,
    this.atalhoQuantidadeInvalida = false,
  });

  /// Whether the reader text used the `quantidade*codigo` form.
  bool get usouAtalho =>
      quantidade != null || atalhoSemCodigo || atalhoQuantidadeInvalida;

  /// Quantity to send through conversion and remaining-qty checks.
  ///
  /// Uses the shortcut when present; otherwise [quantidadeCampo] (`1,000`).
  double quantidadeDigitada(String quantidadeCampo) {
    return quantidade ?? AppHelper.qtdDisplayToDouble(quantidadeCampo);
  }

  /// Splits `quantidade*codigo` on the first `*`.
  ///
  /// The left side must look like a quantity. Otherwise the whole string is
  /// the code, so a barcode that happens to contain `*` still matches.
  static AppScanQuantidade parse(String raw) {
    final texto = raw.trim();
    if (texto.isEmpty) {
      return const AppScanQuantidade(codigo: '');
    }

    final separador = texto.indexOf('*');
    if (separador < 0) {
      return AppScanQuantidade(codigo: texto);
    }

    final esquerda = texto.substring(0, separador).trim();
    final direita = texto.substring(separador + 1).trim();
    final qtd = _parseQuantidade(esquerda);
    if (qtd == null) {
      return AppScanQuantidade(codigo: texto);
    }

    if (qtd <= 0) {
      return AppScanQuantidade(
        codigo: direita,
        atalhoQuantidadeInvalida: true,
      );
    }

    if (direita.isEmpty) {
      return const AppScanQuantidade(codigo: '', atalhoSemCodigo: true);
    }

    return AppScanQuantidade(codigo: direita, quantidade: qtd);
  }

  static double? _parseQuantidade(String raw) {
    var texto = raw.replaceAll(' ', '');
    if (texto.isEmpty) return null;
    if (texto.startsWith('+') || texto.startsWith('-')) return null;
    if (texto.contains('e') || texto.contains('E')) return null;

    final virgula = texto.lastIndexOf(',');
    final ponto = texto.lastIndexOf('.');
    if (virgula >= 0 && ponto >= 0) {
      if (virgula > ponto) {
        texto = texto.replaceAll('.', '').replaceAll(',', '.');
      } else {
        texto = texto.replaceAll(',', '');
      }
    } else if (virgula >= 0) {
      texto = texto.replaceAll(',', '.');
    }

    if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(texto)) return null;
    return double.tryParse(texto);
  }
}
