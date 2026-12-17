import 'package:package_info_plus/package_info_plus.dart';

/// Versão publicada pelo Flutter (x.y.z+build) ou pelo Windows (x.y.z.build).
class VersaoApp implements Comparable<VersaoApp> {
  final int major, minor, patch, build;

  const VersaoApp._(this.major, this.minor, this.patch, this.build);

  static final _formato = RegExp(
    r'^(\d{1,5})\.(\d{1,5})\.(\d{1,5})(?:[+.](\d{1,5}))?$',
  );

  factory VersaoApp.parse(String texto) {
    final partes = _formato.firstMatch(texto.trim());
    if (partes == null) throw const FormatException('Versão inválida');
    int numero(int indice) {
      final n = int.parse(partes[indice] ?? '0');
      if (n > 65535) throw const FormatException('Versão fora do limite');
      return n;
    }

    return VersaoApp._(numero(1), numero(2), numero(3), numero(4));
  }

  static Future<VersaoApp> instalada() async {
    final info = await PackageInfo.fromPlatform();
    return VersaoApp.parse('${info.version}+${info.buildNumber}');
  }

  @override
  int compareTo(VersaoApp other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);
    return build.compareTo(other.build);
  }

  @override
  String toString() => '$major.$minor.$patch+$build';
}

class PoliticaVersao {
  final VersaoApp? minima;
  final VersaoApp? disponivel;
  const PoliticaVersao({this.minima, this.disponivel});

  bool bloqueia(VersaoApp instalada) =>
      minima != null && instalada.compareTo(minima!) < 0;

  bool recomenda(VersaoApp instalada) =>
      disponivel != null && instalada.compareTo(disponivel!) < 0;
}
