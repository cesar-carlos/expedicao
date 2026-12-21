import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../app/app_error.dart';
import '../app/app_socket_config.dart';
import '../app/socket_recovery.dart';
import '../model/expedicao_situacao_model.dart';
import '../repository/expedicao_conferir/finalizacao_conferencia_repository.dart';
import 'conferir_consultas_services.dart';
import 'conferencia_finalizar_service.dart';
import 'pendencia_carrinho.dart';

typedef _Dados = Map<String, dynamic>;

/// Uma tentativa local de F4 ou F12. Só o comando recém-confirmado pode ser
/// enviado. Um arquivo encontrado no disco serve exclusivamente para resolver.
class RetomadaConferencia {
  final AppSocketConfig socket;
  final int empresa, documento, usuario;
  final String servidor;
  final ArquivoPendencia arquivo;
  RetomadaConferencia(this.socket, this.empresa, this.documento, this.usuario)
    : servidor = socket.servidor.toLowerCase(),
      arquivo = ArquivoPendencia.base(
        socket.servidor.toLowerCase(),
        empresa,
        documento,
        usuario,
        socket.diretorioPendencias,
      );

  static const abrir = 'conferencia.carrinho.abrir',
      finalizar = 'conferencia.finalizar';
  static final _versao = RegExp(r'^[A-F0-9]{64}$');
  static final _uuid = RegExp(
    r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
    caseSensitive: false,
  );
  static bool _id(dynamic v) => v is int && v > 0 && v <= 2147483647;
  static bool _valida(dynamic v) => v is String && _versao.hasMatch(v);
  static Never _erro() => throw AppError(
    '[50092] A tentativa de conferência diverge dos dados originais. Confira o documento e o percurso.',
  );

  static Future<String?> consultarPausa(
    AppSocketConfig socket,
    int empresa,
    int documento,
    String estado,
  ) async {
    if (!ExpedicaoSituacaoModel.pausasConferencia.contains(estado)) return null;
    final sessao = socket.sessionId;
    final servidor = socket.servidor;
    final resposta = await socket.request(
      eventSuffix: 'conferencia.pausa.consulta',
      payload: {
        'Where': [
          {'key': 'CodEmpresa', 'value': empresa},
          {'key': 'CodConferir', 'value': documento},
        ],
      },
    );
    final linhas = resposta['Data'];
    final r = linhas is List ? linhas.singleOrNull : null;
    if (sessao == null ||
        socket.sessionId != sessao ||
        servidor != socket.servidor ||
        resposta['Session'] != sessao ||
        r is! Map ||
        r.length != 4 ||
        !_id(r['CodEmpresa']) ||
        r['CodEmpresa'] != empresa ||
        !_id(r['CodConferir']) ||
        r['CodConferir'] != documento ||
        r['Situacao'] != estado ||
        !_valida(r['VersaoPausa'])) {
      throw AppError(
        '[50092] A pausa da conferência mudou. Releia o documento antes de confirmar.',
      );
    }
    return r['VersaoPausa'] as String;
  }

  void _validar(_Dados d) {
    final f4 = d.containsKey('CodCarrinho');
    final pausa = d.containsKey('RetomarPausa');
    if (socket.servidor.toLowerCase() != servidor ||
        d.length != (f4 ? 7 : 6) + (pausa ? 2 : 0) ||
        d['CodEmpresa'] != empresa ||
        d['CodConferir'] != documento ||
        d['CodUsuario'] != usuario ||
        ![
          'CodEmpresa',
          'CodConferir',
          'CodUsuario',
          'CodCarrinhoPercurso',
          if (f4) 'CodCarrinho' else 'CodSepararEstoque',
        ].every((k) => _id(d[k])) ||
        (f4 && !_valida(d['VersaoCarrinho'])) ||
        (pausa && (d['RetomarPausa'] != true || !_valida(d['VersaoPausa']))) ||
        d['Operacao'] is! String ||
        !_uuid.hasMatch(d['Operacao'])) {
      _erro();
    }
  }

  Future<String?> _pedir(_Dados d, {required bool resolver}) async {
    _validar(d);
    final f4 = d.containsKey('CodCarrinho');
    final canal = f4 ? abrir : finalizar;
    final sessao = socket.sessionId;
    final resposta = await socket.request(
      eventSuffix: resolver ? '$canal.resolver' : canal,
      payload: {
        'Mutation': [d],
      },
    );
    if (!resolver) socket.mutationOperation.recorded();
    final linhas = resposta['Mutation'];
    final r = linhas is List ? linhas.singleOrNull : null;
    if (sessao == null ||
        socket.sessionId != sessao ||
        resposta['Session'] != sessao ||
        socket.servidor.toLowerCase() != servidor ||
        r is! Map ||
        r['Operacao'] is! String ||
        r['Operacao'].toLowerCase() != d['Operacao'].toLowerCase()) {
      _erro();
    }
    if (resolver && r['Aplicada'] == false && r.length == 2) return null;
    if ((resolver && r['Aplicada'] != true) ||
        r.length != (f4 ? 8 : 7) + (resolver ? 1 : 0) ||
        r['Situacao'] != (f4 ? 'CONFERINDO' : 'CONFERIDO') ||
        !d.entries
            .where((e) => e.key.startsWith('Cod'))
            .every((e) => _id(r[e.key]) && r[e.key] == e.value)) {
      _erro();
    }
    if (!f4) return 'CONFERIDO';
    final item = r['ItemCarrinhoPercurso'];
    if (item is! String ||
        !RegExp(r'^[0-9]{5}$').hasMatch(item) ||
        item == '00000') {
      _erro();
    }
    return item;
  }

  File get _file => arquivo.retomadaCO;
  String _texto(_Dados d, String? confirmado) {
    final dados = {
      'Servidor': servidor,
      'Comando': d,
      'Confirmado': confirmado,
    };
    return jsonEncode({
      ...dados,
      'Integridade': sha256.convert(utf8.encode(jsonEncode(dados))).toString(),
    });
  }

  // Arquivo pequeno e trava entre processos durante toda a tentativa.
  Future<void> _exclusivo(Future<void> Function() acao) async {
    _file.parent.createSync(recursive: true);
    final trava = File('${_file.path}.lock').openSync(mode: FileMode.append);
    try {
      try {
        trava.lockSync();
      } on FileSystemException {
        throw AppError(
          'Outra janela está verificando a conferência. Atualize antes de continuar.',
        );
      }
      await acao();
    } finally {
      trava.closeSync();
    }
  }

  File get _reserva => File('${_file.path}.reserva');
  File get _baixa => File('${_file.path}.baixa');
  bool get _pendente => _file.existsSync() || _reserva.existsSync();

  void _gravar(File destino, String texto) {
    final tmp = File('${destino.path}.tmp');
    tmp.writeAsStringSync(texto, flush: true);
    tmp.renameSync(destino.path);
  }

  // O marcador identifica o comando mesmo para pendências de versões anteriores.
  String _chave(_Dados d) =>
      sha256.convert(utf8.encode(_texto(d, null))).toString();

  bool _baixada(_Dados d) =>
      _baixa.existsSync() && _baixa.readAsStringSync() == _chave(d);

  void _verificarCopias(String texto) {
    if (!_file.existsSync() ||
        _file.readAsStringSync() != texto ||
        !_reserva.existsSync() ||
        _reserva.readAsStringSync() != texto) {
      _erro();
    }
  }

  void _espelhar(String texto) {
    _gravar(_reserva, texto);
    _gravar(_file, texto);
  }

  void _concluir(_Dados d, String texto) {
    _verificarCopias(texto);
    _gravar(_baixa, _chave(d));
    _reserva.deleteSync();
    _file.deleteSync();
  }

  Future<void> executar(
    Map<String, dynamic> d,
    Future<void> Function(String) reler, {
    FinalizacaoConferenciaRepository? fechamento,
  }) async {
    _validar(d);
    if ((fechamento == null) != d.containsKey('CodCarrinho') ||
        (fechamento != null && jsonEncode(fechamento.dados) != jsonEncode(d))) {
      _erro();
    }
    await _exclusivo(() async {
      if (_pendente) {
        agendar();
        throw AppError('Confira a tentativa anterior antes de continuar.');
      }
      var memoria = _texto(d, null);
      try {
        _espelhar(memoria);
        final conexao = socket.conexaoAtual.value;
        final sessao = socket.sessionId;
        late String confirmado;
        if (fechamento != null) {
          await fechamento.executar();
          confirmado = 'CONFERIDO';
        } else {
          confirmado = (await _pedir(d, resolver: false))!;
        }
        memoria = _texto(d, confirmado);
        _verificarCopias(_texto(d, null));
        _espelhar(memoria);
        await reler(confirmado);
        if (sessao != socket.sessionId ||
            conexao != socket.conexaoAtual.value ||
            socket.servidor.toLowerCase() != servidor) {
          _erro();
        }
        _concluir(d, _texto(d, confirmado));
      } catch (_) {
        _agendar(memoria);
        rethrow;
      }
    });
  }

  void agendar() {
    if (!_pendente) return;
    String? copia;
    try {
      copia = _ler();
    } on FileSystemException {
      // Registrar a trava mesmo se a leitura inicial falhou.
    }
    _agendar(copia);
  }

  Map _registro(String texto) {
    try {
      final r = jsonDecode(texto);
      if (r is Map &&
          r['Comando'] is Map &&
          (r['Confirmado'] == null || r['Confirmado'] is String)) {
        return r;
      }
    } on FormatException {
      _erro();
    }
    _erro();
  }

  String _ler() => (_file.existsSync() ? _file : _reserva).readAsStringSync();

  void _agendar(String? copia) {
    String? original, sessao, resultado;
    Object? conexao;
    const ausente = 'NAO_APLICADA';
    socket.recovery.resolverAntesDasGrades(
      _file.path,
      () => _exclusivo(() async {
        final memoria = copia ??= _ler();
        final anterior = _registro(memoria);
        final d = _Dados.from(anterior['Comando']);
        _validar(d);
        final inicial = _texto(d, null);
        if (memoria != _texto(d, anterior['Confirmado'] as String?)) _erro();
        if (!_pendente && _baixada(d)) return;
        // Uma interrupção entre renomeações ou uma reserva antiga pode deixar
        // apenas uma decisão. Nunca substituir uma decisão por outra.
        final principal = _file.existsSync() ? _file.readAsStringSync() : null;
        final reserva = _reserva.existsSync()
            ? _reserva.readAsStringSync()
            : null;
        String? confirmado;
        for (final registro in [memoria, original, principal, reserva]) {
          if (registro == null || registro == inicial) continue;
          final valor = _registro(registro)['Confirmado'] as String?;
          if (valor == null ||
              registro != _texto(d, valor) ||
              (confirmado != null && confirmado != valor)) {
            _erro();
          }
          confirmado = valor;
        }
        final texto = _texto(d, confirmado);
        if (principal != texto || reserva != texto) {
          conexao = null;
          _espelhar(texto);
        }
        final atual = socket.conexaoAtual.value;
        if (atual == null || conexao != atual || sessao != socket.sessionId) {
          final inicio = socket.sessionId;
          final resposta = await _pedir(d, resolver: true);
          final decisao = resposta ?? ausente;
          if (confirmado != null && decisao != confirmado) _erro();
          original = _texto(d, decisao);
          _verificarCopias(texto);
          if (confirmado == null) _espelhar(original!);
          if (atual == null || atual != socket.conexaoAtual.value) _erro();
          resultado = resposta;
          sessao = inicio;
          conexao = atual;
        }
      }),
      () async {
        AvisoRecuperacao? aviso;
        await _exclusivo(() async {
          if (!_pendente &&
              _baixada(_Dados.from(_registro(copia!)['Comando']))) {
            return;
          }
          if (!_file.existsSync() || !_reserva.existsSync()) {
            sessao = null;
            _erro();
          }
          final texto = _file.readAsStringSync();
          final conexaoValidada = conexao;
          if (texto != original ||
              sessao != socket.sessionId ||
              conexaoValidada == null ||
              conexaoValidada != socket.conexaoAtual.value) {
            _erro();
          }
          final d = _Dados.from(jsonDecode(texto)['Comando']);
          _validar(d);
          _verificarCopias(texto);
          final f4 = d.containsKey('CodCarrinho');
          if (f4) {
            if (resultado != null) await _conferirEstagio(d, resultado!);
          } else {
            await _conferirFechamento(d, resultado != null);
          }
          if (sessao != socket.sessionId ||
              servidor != socket.servidor.toLowerCase() ||
              conexaoValidada != socket.conexaoAtual.value) {
            _erro();
          }
          _verificarCopias(texto);
          final acao = f4
              ? 'F4 · Sua tentativa de abrir o carrinho ${d["CodCarrinho"]}'
              : 'F12 · Sua tentativa de finalizar a conferência $documento';
          final etapa = f4 && resultado != null ? ' Estágio $resultado.' : '';
          aviso = AvisoRecuperacao(
            '$acao ${resultado == null ? "não aplicada" : "confirmada"}.$etapa Não houve reenvio. Confira a situação atual.',
            () => _exclusivo(() async {
              _validar(d);
              if (conexaoValidada != socket.conexaoAtual.value) _erro();
              if (!_pendente && _baixada(d)) {
                socket.recovery.invalidate();
                return;
              }
              try {
                _concluir(d, texto);
              } catch (_) {
                _agendar(texto);
                rethrow;
              }
            }),
          );
        });
        return aviso;
      },
    );
  }

  Future<void> _conferirEstagio(_Dados d, String item) async {
    final consultas = ConferirConsultaServices(
      codEmpresa: empresa,
      codConferir: documento,
    );
    final etapa = (await consultas.carrinhosPercurso(
      codCarrinhoPercurso: d['CodCarrinhoPercurso'],
      item: item,
    )).singleOrNull;
    if (etapa == null ||
        etapa.codEmpresa != empresa ||
        etapa.origem != 'CO' ||
        etapa.codOrigem != documento ||
        etapa.codCarrinhoPercurso != d['CodCarrinhoPercurso'] ||
        etapa.codCarrinho != d['CodCarrinho'] ||
        etapa.item != item ||
        etapa.codUsuarioInicio != usuario ||
        etapa.codPercursoEstagio <= 0 ||
        !const {
          'CONFERINDO',
          'CONFERIDO',
          'AGRUPADO',
          'CANCELADA',
        }.contains(etapa.situacao)) {
      _erro();
    }
  }

  Future<void> _conferirFechamento(_Dados d, bool aplicada) async {
    final fechado = await ConferirFinalizarService(
      codEmpresa: empresa,
      codConferir: documento,
      codSepararEstoque: d['CodSepararEstoque'],
      codCarrinhoPercurso: d['CodCarrinhoPercurso'],
      codUsuario: usuario,
      sessao: socket.sessionId ?? '',
    ).consultarEstado(fechado: aplicada ? true : null);
    final propria = await FinalizacaoConferenciaRepository(
      socket: socket,
      sessao: socket.sessionId ?? '',
      empresa: empresa,
      conferencia: documento,
      separacao: d['CodSepararEstoque'],
      percurso: d['CodCarrinhoPercurso'],
      usuario: usuario,
      operacao: d['Operacao'],
    ).verificarRecibo(fechado: fechado, confirmado: aplicada);
    if (propria != aplicada) _erro();
  }
}
