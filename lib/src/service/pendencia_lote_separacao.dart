import 'dart:convert';
import 'dart:io';

import '../app/app_error.dart';
import '../app/app_socket_config.dart';
import '../repository/expedicao_separacao_item/edicao_carrinho_separacao_repository.dart';
import 'pendencia_carrinho.dart';

typedef RevisaoLote = Future<bool> Function(
  OperacaoLote lote,
  bool recebido,
  bool impedido,
);

class PendenciaLoteSeparacao {
  final RevisaoLote? revisar;
  final AppSocketConfig socket;
  final String servidor;
  final int empresa, documento, usuario;
  final ArquivoPendencia arquivo;

  PendenciaLoteSeparacao(
    this.socket,
    this.empresa,
    this.documento,
    this.usuario, {
    Directory? diretorio,
    this.revisar,
  }) : servidor = socket.servidor,
       arquivo = ArquivoPendencia.base(
         socket.servidor,
         empresa,
         documento,
         usuario,
         diretorio,
       );

  bool _corresponde(OperacaoLote lote) =>
      servidor == socket.servidor &&
      lote.chave['CodEmpresa'] == empresa &&
      lote.chave['CodSepararEstoque'] == documento &&
      lote.chave['CodUsuario'] == usuario;

  Future<void> executar(
    OperacaoLote lote,
    Future<void> Function() enviar,
    Future<void> Function() conferir,
  ) => arquivo.exclusivo(() async {
    if (arquivo.leitura.existsSync() || arquivo.exclusaoQE.existsSync() || arquivo.temLote ||
        arquivo.temCarrinho ||
        arquivo.temRecuperacao ||
        !_corresponde(lote)) {
      agendar();
      throw AppError('Confira a operação pendente antes de enviar outro lote.');
    }
    final temporario = File('${arquivo.lote.path}.tmp');
    await temporario.writeAsString(
      jsonEncode({
        'Servidor': servidor,
        'Chave': lote.chave,
        'Reconferir': lote.reconferir,
        'Total': lote.total,
      }),
      flush: true,
    );
    await temporario.rename(arquivo.lote.path);
    try {
      await socket.recovery.monitorMutation(
        () async {
          await enviar();
          try {
            await arquivo.lote.rename(arquivo.loteConfirmado.path);
            await conferir();
            await arquivo.loteConfirmado.delete();
          } catch (_) {
            socket.recovery.mutationUncertain();
            rethrow;
          }
        },
        onRejected: () async {
          await arquivo.lote.delete();
        },
        reconcile: _verificacao(lote.chave['Operacao']),
      );
    } catch (_) {
      if (arquivo.temLote && !socket.recovery.needsRefresh) agendar();
      rethrow;
    }
  });

  void agendar() {
    if (arquivo.temLote) socket.recovery.requireCheck(_verificacao(null));
  }

  // A primeira consulta força nova leitura das grades após a consulta do UUID.
  // A segunda ocorre após os validadores, na mesma conexão, sem repetir o lote.
  Future<void> Function() _verificacao(Object? id) {
    String? sessaoAnterior;
    bool? resultado;
    bool impedido = false;
    return () => arquivo.exclusivo(() async {
      if (!arquivo.temLote) return;
      final confirmado = arquivo.loteConfirmado.existsSync();
      if (confirmado && arquivo.lote.existsSync()) {
        throw AppError('Há duas pendências de lote. Confira o documento.');
      }
      final file = confirmado ? arquivo.loteConfirmado : arquivo.lote;
      final dados = jsonDecode(await file.readAsString()) as Map;
      final lote = OperacaoLote(
        dados['Reconferir'],
        Map<String, Object>.from(dados['Chave']),
        dados['Total'],
      );
      if (dados['Servidor'] != servidor ||
          !_corresponde(lote) ||
          (id != null && lote.chave['Operacao'] != id)) {
        throw AppError('[50092] A pendência não corresponde ao lote original.');
      }
      id = lote.chave['Operacao'];
      final revisao = socket.recovery.revision;
      final sessao = socket.sessionId;
      final encontrado = await lote.consultar(socket);
      if (impedido && encontrado) {
        throw AppError('[50092] Lote impedido com recibo. Confira o servidor.');
      }
      if (!encontrado && (confirmado || resultado == true)) {
        throw AppError(
          '[50092] Recibo de lote confirmado ausente no servidor.',
        );
      }
      if (encontrado && !confirmado) {
        await file.rename(arquivo.loteConfirmado.path);
      }
      if (resultado != encontrado || sessaoAnterior != sessao) {
        resultado = encontrado;
        sessaoAnterior = sessao;
        socket.recovery.invalidate();
        return;
      }
      if (await revisar?.call(lote, encontrado, impedido) != true) {
        throw AppError(
          'O lote continua pendente. Confira o carrinho antes de continuar.',
        );
      }
      // O operador pode ter recebido o aviso enquanto conferia as grades.
      if (servidor != socket.servidor || sessao != socket.sessionId) {
        throw AppError('A conexão mudou durante a revisão do lote.');
      }
      if (revisao != socket.recovery.revision) return;
      if (!encontrado && !impedido) {
        final aplicada = await lote.tentativa.resolver(socket);
        if (aplicada) {
          // A gravação venceu a corrida. Exigir agora o recibo com a contagem.
          await file.rename(arquivo.loteConfirmado.path);
          resultado = true;
        } else {
          impedido = true;
        }
        // Recarregar as grades depois da decisão, inclusive se o UUID foi bloqueado.
        socket.recovery.invalidate();
        return;
      }
      await file.delete();
      socket.recovery.registrarResultadoLote(
        encontrado
            ? '${lote.acao} confirmado pelo servidor para o carrinho ${lote.chave["CodCarrinho"]} (${lote.total} leituras).'
            : '${lote.acao} sem recibo. O servidor impediu a aplicação desta tentativa. Não houve reenvio.',
      );
    });
  }
}
