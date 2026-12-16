/// Quantidade acumulada de uma sobra do F11, na precisão do plano SQL.
class RetiradaRecuperacao {
  final String prevista;
  final String retirada;
  const RetiradaRecuperacao._(this.prevista, this.retirada);

  static final _decimal = RegExp(r'^(0|[1-9][0-9]{0,23})\.[0-9]{4}$');
  static BigInt _valor(String texto) =>
      BigInt.parse(texto.replaceFirst('.', ''));
  static String _texto(BigInt valor) {
    final n = valor.toString().padLeft(5, '0');
    return '${n.substring(0, n.length - 4)}.${n.substring(n.length - 4)}';
  }

  static RetiradaRecuperacao? ler(String prevista, String retirada) {
    if (!_decimal.hasMatch(prevista) ||
        !_decimal.hasMatch(retirada) ||
        prevista == '0.0000' ||
        _valor(retirada) > _valor(prevista)) {
      return null;
    }
    return RetiradaRecuperacao._(prevista, retirada);
  }

  bool get concluida => prevista == retirada;
  String get pendente => _texto(_valor(prevista) - _valor(retirada));

  /// A quantidade informada já inclui o que foi registrado em outra sessão.
  String? normalizarTotal(String entrada) {
    final valor = entrada.trim().replaceFirst(',', '.');
    if (!RegExp(r'^[0-9]{1,24}(?:\.[0-9]{1,4})?$').hasMatch(valor)) return null;
    final partes = valor.split('.');
    final n = BigInt.parse(
      partes.first + (partes.length == 1 ? '' : partes.last).padRight(4, '0'),
    );
    if (n <= _valor(retirada) || n > _valor(prevista)) return null;
    return _texto(n);
  }

  static String exibir(String valor) =>
      valor.replaceFirst(RegExp(r'\.?0+$'), '').replaceFirst('.', ',');
}
