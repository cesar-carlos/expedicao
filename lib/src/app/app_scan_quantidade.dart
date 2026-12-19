import 'package:app_expedicao/src/app/app_helper.dart';
import 'package:app_expedicao/src/model/falta_estoque_quantidade.dart';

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
  double? get quantidade => original == null ? null : double.parse(original!);
  final String? original;

  /// Whether the operator typed a quantity prefix without a code (`5*`).
  final bool atalhoSemCodigo;

  /// Whether the operator typed a non-positive quantity prefix (`0*123`).
  final bool atalhoQuantidadeInvalida;

  const AppScanQuantidade({
    required this.codigo,
    this.original,
    this.atalhoSemCodigo = false,
    this.atalhoQuantidadeInvalida = false,
  });

  /// Whether the reader text used the `quantidade*codigo` form.
  bool get usouAtalho =>
      original != null || atalhoSemCodigo || atalhoQuantidadeInvalida;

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
    final original = _parseQuantidade(esquerda);
    if (original == null) {
      return AppScanQuantidade(codigo: texto);
    }

    if (!RegExp(r'[1-9]').hasMatch(original)) {
      return AppScanQuantidade(codigo: direita, atalhoQuantidadeInvalida: true);
    }

    if (direita.isEmpty) {
      return const AppScanQuantidade(codigo: '', atalhoSemCodigo: true);
    }

    return AppScanQuantidade(codigo: direita, original: original);
  }

  /// A escala de saída é 10⁴. A divisão deve ser exata inclusive após conversão.
  int? quantidadeSeparacao(
    String campo, {
    String fator = '1',
    bool multiplicar = true,
  }) {
    final entrada = original ?? _parseQuantidade(campo);
    if (entrada == null || atalhoQuantidadeInvalida || atalhoSemCodigo) {
      return null;
    }
    final valor = FaltaEstoqueQuantidade.paraEscala4Int(entrada);
    if (valor == null ||
        valor <= 0 ||
        !RegExp(r'^\d{1,14}(\.\d{1,14})?$').hasMatch(fator)) {
      return null;
    }
    final partes = fator.split('.');
    final divisor = BigInt.from(10)
        .pow(partes.length == 1 ? 0 : partes.last.length);
    final numero = BigInt.parse(partes.join());
    if (numero == BigInt.zero) return null;
    final produto = BigInt.from(valor) * (multiplicar ? numero : divisor);
    final base = multiplicar ? divisor : numero;
    if (produto % base != BigInt.zero) return null;
    final resultado = produto ~/ base;
    if (resultado >= BigInt.from(10).pow(18)) return null;
    return resultado.toInt();
  }

  static String? _parseQuantidade(String raw) {
    var texto = raw.replaceAll(' ', '');
    if (texto.isEmpty) return null;
    if (texto.startsWith('+') || texto.startsWith('-')) return null;
    if (texto.contains('e') || texto.contains('E')) return null;

    final virgula = texto.lastIndexOf(',');
    final ponto = texto.lastIndexOf('.');
    if (virgula >= 0 && ponto >= 0) {
      if (virgula > ponto) {
        if (!RegExp(r'^\d{1,3}(\.\d{3})+,\d+$').hasMatch(texto)) return null;
        texto = texto.replaceAll('.', '').replaceAll(',', '.');
      } else {
        if (!RegExp(r'^\d{1,3}(,\d{3})+\.\d+$').hasMatch(texto)) return null;
        texto = texto.replaceAll(',', '');
      }
    } else if (virgula >= 0) {
      texto = texto.replaceAll(',', '.');
    }

    if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(texto)) return null;
    return texto;
  }
}
