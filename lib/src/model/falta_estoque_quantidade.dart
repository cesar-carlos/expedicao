/// Quantidade do contrato `separacao.falta.*`: string decimal 14+4.
/// Sem vírgula, expoente ou sinal. Nunca JSON number.
abstract final class FaltaEstoqueQuantidade {
  /// Mantém o decimal textual recebido, inclusive no limite de decimal(18,4).
  static int escalaConferencia(String? original, double valor) {
    final texto = original ?? valor.toString();
    final escala = paraEscala4Int(texto);
    if (!_contrato.hasMatch(texto) ||
        escala == null ||
        double.tryParse(texto) != valor) {
      throw const FormatException('Quantidade de conferência inválida.');
    }
    return escala;
  }

  static final _contrato = RegExp(r'^(0|[1-9]\d{0,13})(\.\d{1,4})?$');
  static final _digitoPositivo = RegExp(r'[1-9]');

  /// Converte digitação da tela (`3,000` / `3.0000`) para `"3.0000"`.
  /// Inválido → string vazia.
  static String paraContrato(String display) {
    var texto = display.trim().replaceAll(' ', '');
    if (texto.isEmpty) return '';
    if (texto.startsWith('+') || texto.startsWith('-')) return '';
    if (texto.contains('e') || texto.contains('E')) return '';

    if (texto.contains(',') && texto.contains('.')) {
      if (!RegExp(r'^\d{1,3}(\.\d{3})+,\d+$').hasMatch(texto)) return '';
      texto = texto.replaceAll('.', '').replaceAll(',', '.');
    } else if (texto.contains(',')) {
      texto = texto.replaceAll(',', '.');
    }

    return _escala4(texto);
  }

  static String paraExibicao(String contrato) {
    final normalizado = _escala4(contrato.trim());
    if (normalizado.isEmpty) return contrato;
    final partes = normalizado.split('.');
    final casas = partes[1].endsWith('0') ? 3 : 4;
    return '${partes[0]},${partes[1].substring(0, casas)}';
  }

  static bool positiva(String contrato) {
    return _contrato.hasMatch(contrato) && _digitoPositivo.hasMatch(contrato);
  }

  /// Preserva as quatro casas do Socket inclusive acima da precisão do double.
  static String quantidadeItem(String? original, double valor) {
    final texto = original ?? valor.toStringAsFixed(4);
    if (!positiva(texto) || double.tryParse(texto) != valor) return '';
    return _escala4(texto);
  }

  static bool zero(String contrato) {
    final normalizado = _escala4(contrato.trim());
    return normalizado == '0.0000';
  }

  /// Campo vazio, lixo do formatador (`0,000`) ou zero de contrato.
  static bool semValorDigitado(String display) {
    final contrato = paraContrato(display);
    return contrato.isEmpty || zero(contrato);
  }

  /// Sugestão: demanda − físico, se positivo.
  static String? restante(String demanda, String fisico) {
    final d = paraEscala4Int(demanda);
    final f = paraEscala4Int(fisico);
    if (d == null || f == null) return null;
    final resto = d - f;
    if (resto <= 0) return null;
    return deEscala4Int(resto);
  }

  /// `falta <= demanda` e `físico + falta <= demanda`.
  static bool cabeNaLinha({
    required String demanda,
    required String fisico,
    required String falta,
  }) {
    final d = paraEscala4Int(demanda);
    final f = paraEscala4Int(fisico);
    final q = paraEscala4Int(falta);
    if (d == null || f == null || q == null) return false;
    if (q > d) return false;
    if (f + q > d) return false;
    return true;
  }

  static bool cabeNaLinhaNumeros({
    required double demanda,
    required double fisico,
    required double falta,
  }) {
    return cabeNaLinha(
      demanda: paraContrato(demanda.toStringAsFixed(4)),
      fisico: paraContrato(fisico.toStringAsFixed(4)),
      falta: paraContrato(falta.toStringAsFixed(4)),
    );
  }

  static String motivoExcesso({
    required String demanda,
    required String fisico,
  }) {
    final resto = restante(demanda, fisico);
    if (resto == null) {
      return 'Não há quantidade restante neste item para registrar falta.';
    }
    return 'A quantidade faltando não pode ser maior que a quantidade a separar '
        '(${paraExibicao(demanda)}), considerando o já separado '
        '(${paraExibicao(fisico)}). Máximo: ${paraExibicao(resto)}.';
  }

  static String _escala4(String texto) {
    if (texto.isEmpty) return '';
    final ponto = texto.indexOf('.');
    var inteira = ponto < 0 ? texto : texto.substring(0, ponto);
    var frac = ponto < 0 ? '' : texto.substring(ponto + 1);
    if (inteira.isEmpty || !RegExp(r'^\d+$').hasMatch(inteira)) return '';
    if (frac.isNotEmpty && !RegExp(r'^\d+$').hasMatch(frac)) return '';
    if (frac.length > 4) return '';

    inteira = inteira.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (inteira.isEmpty) inteira = '0';
    if (inteira.length > 14) return '';
    frac = frac.padRight(4, '0');
    final resultado = '$inteira.$frac';
    if (!_contrato.hasMatch(resultado)) return '';
    return resultado;
  }

  static int? paraEscala4Int(String contrato) {
    final n = _escala4(contrato);
    if (n.isEmpty) return null;
    final partes = n.split('.');
    return int.parse(partes[0]) * 10000 + int.parse(partes[1]);
  }

  static String deEscala4Int(int valor) {
    final inteira = valor ~/ 10000;
    final frac = (valor % 10000).toString().padLeft(4, '0');
    return '$inteira.$frac';
  }
}
