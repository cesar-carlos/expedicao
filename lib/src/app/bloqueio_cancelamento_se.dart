import 'dart:async';
import 'dart:convert';

import '../model/expedicao_situacao_model.dart';
import 'app_socket_listen_log.dart';

/// Um monitor por servidor, empresa e separação. O prazo serve apenas para
/// agendar uma leitura. Somente uma resposta atual pode liberar a edição.
class BloqueioCancelamentoSE {
  BloqueioCancelamentoSE(
    this.empresa,
    this.documento,
    this.ler,
    this.atualizar,
    this.cancelar, {
    this.aplicarSituacao,
  });
  final void Function(String)? aplicarSituacao;
  final int empresa, documento;
  Future<void> Function(String, dynamic)? protegerF11;
  final Future<dynamic> Function() ler;
  final void Function() atualizar, cancelar;
  Timer? _prazo;
  int _versao = 0;
  int _conexao = 0;
  int? _liberacaoEmConsulta;
  bool _encerrado = false;
  // Invalida também confirmações abertas que sobreviveram à liberação.
  int _revisao = 0;
  int get revisao => _revisao;
  bool _bloqueado = true;
  String? _situacao;
  bool get temporario => _bloqueado;
  bool get bloqueado =>
      temporario || !ExpedicaoSituacaoModel.permiteEdicaoSE(_situacao ?? '');

  // Uma atualização do cabeçalho pode restringir a edição durante uma
  // consulta. Só uma nova leitura do monitor pode voltar a autorizá-la.
  void restringir(String estado) {
    if (_encerrado ||
        ExpedicaoSituacaoModel.permiteEdicaoSE(estado) ||
        estado == _situacao) {
      return;
    }
    final reler =
        temporario && !erro && _versao > 0 && _prazo?.isActive != true;
    _versao++;
    if (!temporario) _revisao++;
    _situacao = estado;
    if (reler) unawaited(consultar());
  }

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
    _conexao++;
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
        if (linha['Situacao'] == 'CANCELADA') {
          cancelar();
        } else if (linha['Bloqueado'] == true && _valida(linha)) {
          // A repetição do aviso não deve reiniciar os dez segundos.
          if (_prazo?.isActive == true) return;
          _versao++;
          _aguardar(linha['SegundosRestantes']);
        } else {
          if (_liberacaoEmConsulta == _versao) return;
          _bloquear(true);
          unawaited(_consultar(liberacao: true));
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
        situacao.isNotEmpty &&
        situacao != ExpedicaoSituacaoModel.naoLocalizada &&
        (ExpedicaoSituacaoModel.situacao.containsKey(situacao) ||
            situacao == 'EM EMBALAGEM') &&
        linha.length == 5 &&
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
    await _consultar();
  }

  Future<bool> autorizarGravacao(
    String canal, {
    required bool revisaoFisica,
  }) async {
    if (_encerrado || temporario || (bloqueado && !revisaoFisica)) return false;
    if (!await _consultar()) return false;
    if (revisaoFisica) return true;
    return !bloqueado &&
        (_situacao == 'SEPARANDO' ||
            const {
              'separacao.iniciar',
              'separacao.carrinho.recuperar',
              'separar.update',
            }.contains(canal));
  }

  Future<bool> _consultar({bool liberacao = false}) async {
    if (_encerrado) return false;
    final conexao = _conexao;
    final versao = ++_versao;
    if (liberacao) _liberacaoEmConsulta = versao;
    _prazo?.cancel();
    if (temporario) {
      erro = false;
      aviso = 'Consultando a situação da separação…';
      atualizar();
    }
    try {
      final dados = await ler();
      if (_encerrado || conexao != _conexao) return false;
      if (dados is! List || dados.length != 1 || !_valida(dados.single)) {
        throw const FormatException(
          'Situação da separação ausente ou inválida.',
        );
      }
      final linha = dados.single;
      if (linha['Situacao'] == 'CANCELADA') {
        cancelar();
        return false;
      }
      // Na mesma conexão, CANCELADA prevalece até sobre uma leitura mais nova.
      if (versao != _versao) return false;
      if (linha['Bloqueado']) {
        _aguardar(linha['SegundosRestantes']);
        return false;
      }
      final estado = linha['Situacao'] as String;
      if (ExpedicaoSituacaoModel.retrocedeSeparacao(_situacao ?? '', estado)) {
        throw const FormatException('Situação anterior ao fechamento.');
      }
      final mudou = temporario || _situacao != estado;
      if (!bloqueado && !ExpedicaoSituacaoModel.permiteEdicaoSE(estado)) {
        _revisao++;
      }
      _situacao = estado;
      _bloquear(false);
      erro = false;
      aplicarSituacao?.call(estado);
      if (mudou) atualizar();
      return true;
    } catch (e) {
      if (versao != _versao) return false;
      _bloquear(true);
      erro = true;
      aviso = 'Edição bloqueada. Clique aqui para consultar novamente.';
      AppSocketListenLog.error('separacao.cancelamento.consulta', e);
      atualizar();
      return false;
    } finally {
      if (_liberacaoEmConsulta == versao) _liberacaoEmConsulta = null;
    }
  }
}
