import 'dart:convert';
import 'dart:io';

import '../app/app_error.dart';
import '../app/app_socket_config.dart';
import '../model/pagination/query_builder.dart';
import '../repository/expedicao_carrinho_percurso/carrinho_percurso_estagio_repository.dart';
import '../repository/expedicao_carrinho_percurso/recuperacao_carrinho_repository.dart';
import '../repository/expedicao_carrinho_percurso/revisao_recuperacao_repository.dart';
import 'pendencia_carrinho.dart';

typedef RevisarRecuperacao = Future<bool> Function(RevisaoRecuperacao revisao);

class PendenciaRecuperacao {
  final AppSocketConfig socket;
  final RevisarRecuperacao revisar;
  late final _historico = RevisaoRecuperacaoRepository(
    socket,
    empresa,
    documento,
    usuario,
  );
  final int empresa, documento, usuario;
  final String servidor;
  final ArquivoPendencia arquivo;

  PendenciaRecuperacao(
    this.socket,
    this.empresa,
    this.documento,
    this.usuario, {
    required this.revisar,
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
    required PlanoRecuperacao? plano,
    bool comIdentidade = false,
  }) async {
    final temporario = File('${arquivo.recuperacao.path}.tmp');
    await temporario.writeAsString(
      jsonEncode({
        'Servidor': servidor,
        'Chave': tentativa.chave,
        'Total': tentativa.total,
        if (plano != null) ...{
          'Versao': 2,
          'ComIdentidade': comIdentidade,
          'Itens': serializarPlano(plano, comIdentidade: comIdentidade),
        },
        if (destino != null)
          'Destino': {'Percurso': destino.percurso, 'Item': destino.item},
      }),
      flush: true,
    );
    if (destino != null && arquivo.recuperacaoConfirmada.existsSync()) {
      await temporario.rename(arquivo.recuperacaoConfirmada.path);
      return;
    }
    await temporario.rename(arquivo.recuperacao.path);
    if (destino != null) {
      await arquivo.recuperacao.rename(arquivo.recuperacaoConfirmada.path);
    }
  }

  // Também contempla o mesmo operador em outra estação, sem arquivo local.
  Future<void> revisarRemotas() async {
    if (arquivo.temRecuperacao) {
      agendar();
      return;
    }
    if (socket.servidor != servidor) {
      throw AppError('O servidor da separação mudou.');
    }
    final pendentes = await _historico.pendentes();
    if (pendentes.isEmpty) return;
    await arquivo.exclusivo(() async {
      if (arquivo.temRecuperacao) {
        throw AppError('Confira a recuperação local primeiro.');
      }
      for (final resumo in pendentes) {
        final atual = await _historico.consultar(
          resumo.tentativa,
          resumo.destino!,
        );
        atual.conferir(resumo.itens, comIdentidade: true);
        if (!await _revisar(atual)) _adiada();
      }
    });
  }

  Never _adiada() => throw AppError(
    'Revisão do F11 pendente. Confira o carrinho antes de continuar.',
  );

  Future<bool> _revisar(RevisaoRecuperacao resultado) async {
    if (!_corresponde(resultado.tentativa)) {
      throw AppError('Confira o operador e a separação do F11.');
    }
    if (resultado.revisada) return true;
    final sessao = socket.sessionId;
    final revisao = socket.recovery.revision;
    void validar() {
      if (sessao == null ||
          sessao != socket.sessionId ||
          socket.servidor != servidor ||
          revisao != socket.recovery.revision) {
        throw AppError(
          'Os dados mudaram durante a revisão do F11. Confira o carrinho novamente.',
        );
      }
    }

    if (!await revisar(resultado)) return false;
    validar();
    if (resultado.itens.isEmpty) return true;
    final atual = await _historico.consultar(
      resultado.tentativa,
      resultado.destino!,
    );
    atual.conferir(resultado.itens, comIdentidade: true);
    validar();
    if (atual.alterada != resultado.alterada) {
      throw AppError(
        'O carrinho mudou durante a revisão. Confira o histórico antes de continuar.',
      );
    }
    if (!atual.revisada) await _historico.registrarCiencia(atual);
    validar();
    return true;
  }

  Future<bool> executar(
    PreviaRecuperacao previa,
    void Function() validar,
    Future<void> Function(DestinoRecuperado) atualizar,
  ) async {
    bool editar = false;
    await arquivo.exclusivo(() async {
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
      final plano = <ItemRecuperacao, String?>{
        for (final item in previa.itens) item: null,
      };
      await _gravar(tentativa, plano: plano);
      try {
        await socket.recovery.monitorMutation(
          () async {
            validar();
            final destino = await previa.enviar(socket, tentativa);
            try {
              await _gravar(tentativa, destino: destino, plano: plano);
              await atualizar(destino);
              final resultado = await _historico.consultar(tentativa, destino);
              resultado.conferir(plano, comIdentidade: false);
              await _gravar(
                tentativa,
                destino: destino,
                plano: resultado.itens,
                comIdentidade: true,
              );
              if (!await _revisar(resultado)) {
                agendar();
                return;
              }
              await arquivo.recuperacaoConfirmada.delete();
              editar = !resultado.alterada && !resultado.revisada;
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
    return editar;
  }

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
      final legado =
          !dados.containsKey('Versao') &&
          !dados.containsKey('Itens') &&
          !dados.containsKey('ComIdentidade');
      if (!legado &&
          (dados['Versao'] != 2 || dados['ComIdentidade'] is! bool)) {
        throw AppError('[50092] Plano local de recuperação inválido.');
      }
      final comIdentidade = dados['ComIdentidade'] == true;
      final plano = legado
          ? null
          : lerPlanoRecuperacao(dados['Itens'], comIdentidade: comIdentidade);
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
          await _gravar(
            tentativa,
            destino: destino,
            plano: plano,
            comIdentidade: comIdentidade,
          );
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
      final resultadoRevisao = destino == null
          ? RevisaoRecuperacao.semPlano(tentativa, null)
          : await _historico.consultar(tentativa, destino, legado: legado);
      if (plano != null) {
        if (destino != null) {
          resultadoRevisao.conferir(plano, comIdentidade: comIdentidade);
        }
        if (destino != null && !comIdentidade) {
          await _gravar(
            tentativa,
            destino: destino,
            plano: resultadoRevisao.itens,
            comIdentidade: true,
          );
        }
      }
      if (socket.recovery.revision != revisao) return;
      if (!await _revisar(resultadoRevisao)) _adiada();
      await arquivoAtual.delete();
      socket.recovery.registrarResultadoLote(
        destino == null
            ? 'O servidor impediu a aplicação do F11 no carrinho $carrinho. Não houve reenvio.'
            : 'Recuperação confirmada do carrinho $carrinho da separação ${chave['CodSepararEstoqueOrigem']} para $documento, estágio ${destino.item}.',
      );
    });
  }
}
