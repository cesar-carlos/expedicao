import 'dart:convert';
import 'dart:io';

import '../app/app_error.dart';
import '../app/app_socket_config.dart';
import '../model/pagination/query_builder.dart';
import '../repository/expedicao_carrinho_percurso/carrinho_percurso_estagio_repository.dart';
import '../repository/expedicao_carrinho_percurso/recuperacao_carrinho_repository.dart';
import 'pendencia_carrinho.dart';

class PendenciaRecuperacao {
  final AppSocketConfig socket;
  final int empresa, documento, usuario;
  final String servidor;
  final ArquivoPendencia arquivo;

  PendenciaRecuperacao(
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

  bool _corresponde(TentativaRecuperacao tentativa) =>
      socket.servidor == servidor &&
      tentativa.chave['CodEmpresa'] == empresa &&
      tentativa.chave['CodSepararEstoque'] == documento &&
      tentativa.chave['CodUsuario'] == usuario;

  Future<void> _gravar(
    TentativaRecuperacao tentativa, {
    DestinoRecuperado? destino,
  }) async {
    final temporario = File('${arquivo.recuperacao.path}.tmp');
    await temporario.writeAsString(
      jsonEncode({
        'Servidor': servidor,
        'Chave': tentativa.chave,
        'Total': tentativa.total,
        if (destino != null)
          'Destino': {'Percurso': destino.percurso, 'Item': destino.item},
      }),
      flush: true,
    );
    await temporario.rename(arquivo.recuperacao.path);
    if (destino != null) {
      await arquivo.recuperacao.rename(arquivo.recuperacaoConfirmada.path);
    }
  }

  Future<void> executar(
    PreviaRecuperacao previa,
    void Function() validar,
    Future<void> Function(DestinoRecuperado) atualizar,
  ) => arquivo.exclusivo(() async {
    if (arquivo.temRecuperacao || arquivo.temCarrinho || arquivo.temLote) {
      agendar();
      throw AppError(
        'Confira a operação pendente antes de recuperar o carrinho.',
      );
    }
    final tentativa = previa.confirmar();
    if (!_corresponde(tentativa)) {
      throw AppError('A separação ou o operador mudou.');
    }
    await _gravar(tentativa);
    try {
      await socket.recovery.monitorMutation(
        () async {
          validar();
          final destino = await previa.enviar(socket, tentativa);
          try {
            await _gravar(tentativa, destino: destino);
            await atualizar(destino);
            await arquivo.recuperacaoConfirmada.delete();
          } catch (_) {
            socket.recovery.mutationUncertain();
            rethrow;
          }
        },
        onRejected: () async {
          await arquivo.recuperacao.delete();
        },
        reconcile: _verificacao(tentativa.chave['Operacao']),
      );
    } catch (_) {
      if (arquivo.temRecuperacao && !socket.recovery.needsRefresh) agendar();
      rethrow;
    }
  });

  void agendar() {
    if (arquivo.temRecuperacao) {
      socket.recovery.requireCheck(_verificacao(null));
    }
  }

  // Primeiro decidir o UUID sob trava no servidor. Só liberar após uma nova
  // leitura das telas e dos validadores, inclusive após reiniciar o desktop.
  Future<void> Function() _verificacao(Object? id) {
    String? sessao;
    DestinoRecuperado? resultado;
    bool decidido = false;
    return () => arquivo.exclusivo(() async {
      if (!arquivo.temRecuperacao) return;
      final confirmado = arquivo.recuperacaoConfirmada.existsSync();
      if (confirmado && arquivo.recuperacao.existsSync()) {
        throw AppError(
          'Há duas pendências de recuperação. Confira a separação.',
        );
      }
      final arquivoAtual = confirmado
          ? arquivo.recuperacaoConfirmada
          : arquivo.recuperacao;
      final dados = jsonDecode(await arquivoAtual.readAsString()) as Map;
      final tentativa = TentativaRecuperacao(
        Map<String, Object>.from(dados['Chave']),
        dados['Total'],
      );
      final chave = tentativa.chave;
      id ??= chave['Operacao'];
      if (id != chave['Operacao'] ||
          dados['Servidor'] != servidor ||
          !_corresponde(tentativa)) {
        throw AppError(
          '[50092] A pendência não corresponde à recuperação original.',
        );
      }
      final revisao = socket.recovery.revision;
      final atual = socket.sessionId;
      if (!decidido || sessao != atual) {
        final destino = await tentativa.resolver(socket);
        final gravado = dados['Destino'];
        if ((confirmado && gravado == null) ||
            (gravado != null &&
                (destino == null ||
                    gravado['Percurso'] != destino.percurso ||
                    gravado['Item'] != destino.item)) ||
            (decidido && destino != resultado)) {
          throw AppError(
            '[50092] O resultado do F11 diverge da confirmação anterior.',
          );
        }
        if (destino != null && !confirmado) {
          await _gravar(tentativa, destino: destino);
        }
        resultado = destino;
        decidido = true;
        sessao = atual;
        socket.recovery.invalidate();
        return;
      }
      final destino = resultado;
      final carrinho = chave['CodCarrinho'];
      if (destino != null) {
        final etapas = await CarrinhoPercursoEstagioRepository().select(
          QueryBuilder()
              .equals('CodEmpresa', empresa)
              .equals('CodCarrinhoPercurso', destino.percurso)
              .equals('Item', destino.item),
        );
        if (etapas.length != 1 ||
            etapas.single.codEmpresa != empresa ||
            etapas.single.codCarrinho != carrinho ||
            etapas.single.origem != 'SE' ||
            etapas.single.codOrigem != documento ||
            etapas.single.codCarrinhoPercurso != destino.percurso ||
            etapas.single.item.padLeft(5, '0') != destino.item) {
          throw AppError(
            '[50092] Estágio da recuperação não encontrado. Confira o histórico.',
          );
        }
      }
      if (socket.sessionId != atual || socket.servidor != servidor) {
        throw AppError('A conexão mudou durante a conferência do F11.');
      }
      if (socket.recovery.revision != revisao) return;
      await arquivoAtual.delete();
      socket.recovery.registrarResultadoLote(
        destino == null
            ? 'O servidor impediu a aplicação do F11 no carrinho $carrinho. Não houve reenvio.'
            : 'Recuperação confirmada do carrinho $carrinho da separação ${chave['CodSepararEstoqueOrigem']} para $documento, estágio ${destino.item}.',
      );
    });
  }
}
