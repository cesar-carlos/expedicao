import 'dart:convert';
import 'dart:io';

import '../app/app_error.dart';
import '../app/app_socket_config.dart';
import '../model/falta_estoque_quantidade.dart';
import 'pendencia_carrinho.dart';

/// O arquivo contém a confirmação original. Na recuperação só é permitido
/// consultar/selar o UUID, mesmo quando o aplicativo foi reiniciado.
class PendenciaLeitura {
  static const bipar = 'separacao.item.bipar';
  static const registrar = 'separacao.falta.registro';
  static const corrigir = 'separacao.falta.correcao';
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );
  static bool _item(dynamic v) =>
      v is String && RegExp(r'^\d{5}$').hasMatch(v) && v != '00000';
  final AppSocketConfig socket;
  final String servidor;
  final int empresa, documento, usuario;
  final ArquivoPendencia arquivo;
  PendenciaLeitura(
    this.socket,
    this.empresa,
    this.documento,
    this.usuario, {
    Directory? diretorio,
  }) : servidor = socket.servidor,
       arquivo = ArquivoPendencia.base(
         socket.servidor,
         empresa,
         documento,
         usuario,
         diretorio,
       );

  // Só estes limites eram omitidos pelo desktop anterior. Tanto a bipagem
  // quanto o resolver V51 os recusam antes de consultar ou gravar o UUID.
  static bool _foraDosLimitesSP(Map<String, dynamic> dados) {
    final unidade = dados['CodUnidadeMedida'] as String;
    return unidade.length > 6 ||
        RegExp(r'^\s|\s$').hasMatch(unidade) ||
        RegExp(r'[\x00-\x1f]').hasMatch(unidade) ||
        dados.values.whereType<int>().any((v) => v > 2147483647);
  }

  void _validarEstrutura(String canal, Map<String, dynamic> dados) {
    final id = dados['Operacao'];
    final total = dados[canal == bipar ? 'Quantidade' : 'Total'];
    if (servidor != socket.servidor ||
        !const {bipar, registrar, corrigir}.contains(canal) ||
        dados['CodEmpresa'] != empresa ||
        dados['CodSepararEstoque'] != documento ||
        dados['CodUsuario'] != usuario ||
        id is! String ||
        !_uuid.hasMatch(id) ||
        !_item(dados['ItemCarrinhoPercurso']) ||
        total is! String ||
        !FaltaEstoqueQuantidade.positiva(total) ||
        total != FaltaEstoqueQuantidade.paraContrato(total) ||
        (canal != bipar &&
            (!_item(dados['Item']) ||
                dados.length != (canal == corrigir ? 15 : 13) ||
                dados['SessionId'] is! String ||
                (dados['SessionId'] as String).trim().isEmpty ||
                dados['Motivo'] is! String ||
                dados['RevisaoEsperada'] is! String ||
                dados['CodSetorEstoqueUsuario'] is! int ||
                (canal == corrigir &&
                    (!_item(dados['ItemMarca']) ||
                        dados['Ocorrencia'] is! String)))) ||
        (canal == bipar &&
            (dados.length != 10 ||
                dados['CodUnidadeMedida'] is! String ||
                (dados['CodUnidadeMedida'] as String).trim().isEmpty)) ||
        [
          'CodEmpresa',
          'CodSepararEstoque',
          'CodUsuario',
          'CodCarrinho',
          'CodCarrinhoPercurso',
          if (canal == bipar) 'CodProduto',
        ].any((k) => dados[k] is! int || dados[k] <= 0)) {
      throw AppError('Confira a identidade e os dados da leitura pendente.');
    }
  }

  Future<Map<String, dynamic>> _pedir(
    String canal,
    Map<String, dynamic> dados,
  ) async {
    final sessao = socket.sessionId;
    final resposta = await socket.request(
      eventSuffix: canal,
      payload: {
        'Mutation': [dados],
      },
    );
    if (!canal.endsWith('.resolver')) socket.mutationOperation.recorded();
    final lista = resposta['Mutation'];
    if (sessao == null ||
        sessao != socket.sessionId ||
        servidor != socket.servidor ||
        resposta['Session'] != sessao ||
        lista is! List ||
        lista.length != 1 ||
        lista.single is! Map) {
      if (!canal.endsWith('.resolver')) socket.recovery.mutationUncertain();
      throw AppError('Resposta inválida. Confira a operação original.');
    }
    return Map<String, dynamic>.from(lista.single as Map);
  }

  static void _conferir(
    Map<String, dynamic> dados,
    Map<String, dynamic> resposta, {
    required bool resolver,
  }) {
    final sp = dados.containsKey('Quantidade');
    final aplicada = resolver ? resposta['Aplicada'] : true;
    final chaves = sp
        ? dados.keys
        : const ['CodEmpresa', 'CodSepararEstoque', 'Item', 'Operacao'];
    if (aplicada is! bool ||
        resposta.length != chaves.length + (resolver ? 1 : 0) + (sp ? 1 : 0) ||
        chaves.any(
          (k) => k == 'Operacao'
              ? resposta[k]?.toString().toLowerCase() !=
                    dados[k].toString().toLowerCase()
              : resposta[k] != dados[k] ||
                    (dados[k] is int && resposta[k] is! int),
        ) ||
        (sp &&
            (!resposta.containsKey('Item') ||
                (aplicada
                    ? !_item(resposta['Item'])
                    : resposta['Item'] != null)))) {
      throw AppError(
        'O recibo diverge da confirmação original. Confira o carrinho.',
      );
    }
  }

  Future<T> executar<T>(
    String canal,
    Map<String, dynamic> dados,
    Future<T> Function(Map<String, dynamic>) conferir,
  ) => socket.mutationOperation.run(() async {
    _validarEstrutura(canal, dados);
    if (canal == bipar && _foraDosLimitesSP(dados)) {
      throw AppError(
        'Código ou unidade de medida fora dos limites da bipagem.',
      );
    }
    final sessao = socket.sessionId;
    late T resultado;
    await arquivo.exclusivo(() async {
      final file = arquivo.leitura;
      if (file.existsSync() ||
          arquivo.temLote ||
          arquivo.temCarrinho ||
          arquivo.temRecuperacao) {
        agendar();
        throw AppError('Confira a operação pendente antes de continuar.');
      }
      final revisao = socket.recovery.revision;
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(
        jsonEncode({'Servidor': servidor, 'Canal': canal, 'Dados': dados}),
        flush: true,
      );
      await tmp.rename(file.path);
      try {
        await socket.recovery.monitorMutation(
          () async {
            if (revisao != socket.recovery.revision ||
                sessao == null ||
                sessao != socket.sessionId ||
                servidor != socket.servidor) {
              throw AppError('Sessão alterada. Confira a separação.');
            }
            final resposta = await _pedir(canal, dados);
            try {
              if (canal == bipar) _conferir(dados, resposta, resolver: false);
              resultado = await conferir(resposta);
              if (canal == bipar &&
                  (sessao != socket.sessionId ||
                      servidor != socket.servidor ||
                      revisao != socket.recovery.revision)) {
                throw AppError(
                  'A separação mudou durante a consulta do saldo.',
                );
              }
              await file.delete();
            } catch (_) {
              socket.recovery.mutationUncertain();
              rethrow;
            }
          },
          reconcile: _verificacao(dados['Operacao']),
          onRejected: () async {
            await file.delete();
          },
        );
      } catch (_) {
        if (file.existsSync() && !socket.recovery.needsRefresh) agendar();
        rethrow;
      }
    });
    return resultado;
  });

  void agendar() {
    if (arquivo.leitura.existsSync()) {
      socket.recovery.requireCheck(_verificacao(null));
    }
  }

  Future<void> Function() _verificacao(String? operacao) {
    String? sessao, original, aviso;
    return () => arquivo.exclusivo(() async {
      final file = arquivo.leitura;
      if (!file.existsSync()) return;
      final texto = await file.readAsString();
      final registro = jsonDecode(texto) as Map;
      final dados = Map<String, dynamic>.from(registro['Dados'] as Map);
      final canal = registro['Canal'] as String;
      _validarEstrutura(canal, dados);
      if (registro['Servidor'] != servidor ||
          (operacao != null && operacao != dados['Operacao']) ||
          (original != null && original != texto)) {
        throw AppError('A pendência mudou. Reabra a separação.');
      }
      if (canal == bipar && _foraDosLimitesSP(dados)) {
        final copia = File('${file.path}.${dados["Operacao"]}.invalida');
        if (operacao != null ||
            texto !=
                jsonEncode({
                  'Servidor': servidor,
                  'Canal': canal,
                  'Dados': dados,
                }) ||
            await copia.exists()) {
          throw AppError(
            'Não foi possível identificar a bipagem antiga com segurança.',
          );
        }
        // Os leitores e validadores já terminaram nesta rodada de recuperação.
        await file.rename(copia.path);
        socket.recovery.registrarResultadoLote(
          'Bipagem antiga do produto ${dados["CodProduto"]} no carrinho ${dados["CodCarrinho"]} '
          'fora dos limites do servidor. O registro foi arquivado sem reenvio. '
          'Confira a quantidade física e o saldo antes de bipar.',
        );
        return;
      }
      original = texto;
      operacao = dados['Operacao'];
      if (aviso == null || sessao != socket.sessionId) {
        sessao = socket.sessionId;
        final resposta = await _pedir('$canal.resolver', dados);
        _conferir(dados, resposta, resolver: true);
        final acao = canal == bipar
            ? 'Bipagem do produto ${dados["CodProduto"]}'
            : 'F9 do item ${dados["Item"]}';
        final estado = resposta['Aplicada'] == true
            ? 'confirmado pelo servidor'
            : 'não aplicado e impedido de gravar mais tarde';
        aviso =
            '$acao no carrinho ${dados["CodCarrinho"]}. Resultado $estado. Não houve reenvio.';
        // Exigir nova rodada dos leitores e validadores após a decisão.
        socket.recovery.invalidate();
        return;
      }
      await file.delete();
      socket.recovery.registrarResultadoLote(aviso!);
    });
  }
}
