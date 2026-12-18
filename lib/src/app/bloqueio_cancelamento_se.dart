import 'dart:async';
import 'dart:convert';

import 'app_socket_listen_log.dart';

/// Um monitor por servidor, empresa e separação. O prazo serve apenas para
/// agendar uma leitura. Somente uma resposta atual pode liberar a edição.
class BloqueioCancelamentoSE {
  BloqueioCancelamentoSE(
    this.empresa,
    this.documento,
    this.ler,
    this.atualizar,
    this.cancelar,
  );
  final int empresa, documento;
  final Future<dynamic> Function() ler;
  final void Function() atualizar, cancelar;
  Timer? _prazo;
  int _versao = 0;
  bool _encerrado = false;
  // Invalida também confirmações abertas que sobreviveram à liberação.
  int _revisao = 0;
  int get revisao => _revisao;
  bool _bloqueado = true;
  bool get bloqueado => _bloqueado;
  void _bloquear(bool valor) {
    if (valor && !_bloqueado) _revisao++;
    _bloqueado = valor;
  }

  bool erro = false;
  String aviso = 'Consultando a situação da separação…';

  void encerrar() {
    _encerrado = true;
    _prazo?.cancel();
    _versao++;
  }

  void desconectar() {
    if (_encerrado) return;
    _versao++;
    _prazo?.cancel();
    _bloquear(true);
    erro = true;
    aviso = 'Conexão interrompida. Clique aqui para consultar novamente.';
    atualizar();
  }

  bool _mesmaChave(dynamic linha) =>
      linha is Map &&
      linha['CodEmpresa'] is int &&
      linha['CodEmpresa'] == empresa &&
      linha['CodSepararEstoque'] is int &&
      linha['CodSepararEstoque'] == documento;

  void receber(dynamic evento) {
    if (_encerrado) return;
    try {
      final dados = evento is String ? jsonDecode(evento) : evento;
      if (dados is! Map || dados['Data'] is! List) return;
      for (final linha in dados['Data'] as List) {
        if (!_mesmaChave(linha)) continue;
        _versao++;
        _prazo?.cancel();
        if (linha['Situacao'] == 'CANCELADA') {
          cancelar();
        } else if (linha['Bloqueado'] == true && _valida(linha)) {
          _aguardar(linha['SegundosRestantes']);
        } else {
          _bloquear(true);
          unawaited(consultar());
        }
        return;
      }
    } catch (e) {
      AppSocketListenLog.error('separacao.cancelamento.listen', e);
    }
  }

  bool _valida(dynamic linha) {
    if (!_mesmaChave(linha)) return false;
    final segundos = linha['SegundosRestantes'];
    final situacao = linha['Situacao'];
    return situacao is String &&
        situacao.trim().isNotEmpty &&
        linha['Bloqueado'] is bool &&
        segundos is int &&
        segundos >= 0 &&
        segundos <= 10 &&
        (linha['Bloqueado'] || segundos == 0);
  }

  void _aguardar(int segundos) {
    _bloquear(true);
    erro = false;
    aviso = 'Cancelamento em andamento no ERP. Aguarde a verificação.';
    _prazo = Timer(Duration(seconds: segundos == 0 ? 1 : segundos), consultar);
    atualizar();
  }

  Future<void> consultar() async {
    if (_encerrado) return;
    final versao = ++_versao;
    _prazo?.cancel();
    if (bloqueado) {
      erro = false;
      aviso = 'Consultando a situação da separação…';
      atualizar();
    }
    try {
      final dados = await ler();
      if (versao != _versao) return;
      if (dados is! List || dados.length != 1 || !_valida(dados.single)) {
        throw const FormatException(
          'Situação da separação ausente ou inválida.',
        );
      }
      final linha = dados.single;
      if (linha['Situacao'] == 'CANCELADA') {
        cancelar();
      } else if (linha['Bloqueado']) {
        _aguardar(linha['SegundosRestantes']);
      } else {
        _bloquear(false);
        erro = false;
        atualizar();
      }
    } catch (e) {
      if (versao != _versao) return;
      _bloquear(true);
      erro = true;
      aviso = 'Edição bloqueada. Clique aqui para consultar novamente.';
      AppSocketListenLog.error('separacao.cancelamento.consulta', e);
      atualizar();
    }
  }
}
