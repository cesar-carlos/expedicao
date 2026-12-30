import 'dart:convert';
import 'dart:io';

import '../app/app_error.dart';
import '../app/app_socket_config.dart';
import '../model/pagination/query_builder.dart';
import '../repository/expedicao_carrinho_percurso/carrinho_percurso_estagio_repository.dart';
import '../repository/expedicao_carrinho_percurso/recuperacao_carrinho_repository.dart';
import '../repository/expedicao_carrinho_percurso/revisao_recuperacao_repository.dart';
import 'pendencia_carrinho.dart';
import 'sessao_revisao_recuperacao.dart';

typedef RevisarRecuperacao = Future<bool> Function(
  SessaoRevisaoRecuperacao sessao,
);

typedef ConfirmarLeituraSupervisao = Future<bool> Function(
  TentativaRecuperacao tentativa,
  DestinoRecuperado destino,
);

class AvisoSupervisaoAdiado extends AppError {
  AvisoSupervisaoAdiado()
    : super(
        'Aviso da supervisão salvo. Use F11 para confirmar a leitura antes de continuar.',
      );
}

enum _ResultadoRevisao { adiada, comum, supervisionada }

class PendenciaRecuperacao {
  final AppSocketConfig socket;
  final RevisarRecuperacao revisar;
  final Future<void> Function(TentativaRecuperacao)? solicitarSupervisao;
  final ConfirmarLeituraSupervisao confirmarLeitura;
  late final _historico = RevisaoRecuperacaoRepository(
    socket,
    empresa,
    documento,
    usuario,
  );
  late final _supervisao = RevisaoRecuperacaoRepository(
    socket,
    empresa,
    documento,
    usuario,
    supervisao: true,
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
    this.solicitarSupervisao,
    required this.confirmarLeitura,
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
    bool supervisao = false,
  }) async {
    final temporario = File('${arquivo.recuperacao.path}.tmp');
    await temporario.writeAsString(
      jsonEncode({
        'Servidor': servidor,
        if (supervisao) 'Supervisao': true,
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
    if (supervisao) {
      // A ciência do autor substitui o registro local do mesmo F11 sob trava.
      // Se houver interrupção entre as renomeações, o marcador já identifica
      // a supervisão e permite retomar sem criar duas pendências.
      if (arquivo.recuperacaoConfirmada.existsSync()) {
        await temporario.rename(arquivo.recuperacaoConfirmada.path);
        await arquivo.recuperacaoConfirmada.rename(arquivo.supervisao.path);
      } else {
        await temporario.rename(arquivo.supervisao.path);
      }
      return;
    }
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
    if (arquivo.revisaoAdiada.existsSync()) return;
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
        if (await _revisar(atual) == _ResultadoRevisao.adiada) {
          await _gravar(atual.tentativa, destino: atual.destino,
              plano: atual.itens, comIdentidade: true);
          await _adiarPlano();
          return;
        }
      }
    });
  }

  // Só depois da prova do recibo e do plano. O arquivo continua
  // disponível pelo F11, sem ocupar a trava das demais operações.
  Future<void> _adiarPlano() async {
    if (arquivo.revisaoAdiada.existsSync()) _adiada();
    await arquivo.recuperacaoConfirmada.rename(arquivo.revisaoAdiada.path);
  }

  Never _adiada() => throw AppError(
    'Revisão do F11 pendente. Confira o carrinho antes de continuar.',
  );

  Future<void> supervisionar(
    Future<RevisaoRecuperacao?> Function(List<RevisaoRecuperacao>) escolher,
  ) async {
    final repo = _supervisao;
    final sessao = socket.sessionId;
    final revisao = socket.recovery.revision;
    final lista = await repo.pendentes();
    if (lista.isEmpty) {
      throw AppError('Não há revisões pendentes nesta separação.');
    }
    final escolha = await escolher(lista);
    if (escolha == null) return;
    await arquivo.exclusivo(() async {
      if (arquivo.revisaoAdiada.existsSync() || arquivo.temRecuperacao ||
          arquivo.leitura.existsSync() || arquivo.temCarrinho ||
          arquivo.exclusaoQE.existsSync() || arquivo.temLote ||
          sessao == null ||
          socket.sessionId != sessao ||
          socket.recovery.revision != revisao ||
          socket.servidor != servidor) {
        throw AppError('Atualize a separação antes de assumir a revisão.');
      }
      final atual = await repo.consultar(escolha.tentativa, escolha.destino!);
      atual.conferir(escolha.itens, comIdentidade: true);
      if (atual.revisada) throw AppError('Esta revisão já foi concluída.');
      try {
        await _revisar(atual, repositorio: repo);
      } catch (_) {
        // A ciência pode ter sido concluída mesmo sem resposta.
        if (arquivo.temRecuperacao) agendar();
        rethrow;
      }
    });
  }

  Future<_ResultadoRevisao> _revisar(
    RevisaoRecuperacao resultado, {
    RevisaoRecuperacaoRepository? repositorio,
    bool cienciaPendente = false,
    bool retomada = true,
  }) async {
    if (!_corresponde(resultado.tentativa)) {
      throw AppError('Confira o operador e a separação do F11.');
    }
    if (resultado.revisada && !cienciaPendente) return _ResultadoRevisao.comum;
    final sessao = SessaoRevisaoRecuperacao(
      repositorio ?? _historico,
      resultado,
      retomada: retomada,
    );
    var supervisionada = cienciaPendente;
    try {
      if (!resultado.revisada) {
        final confirmou = await sessao.executar(
          revisar,
          antesDaCiencia: (ultima) async {
            // A última consulta já validou permissão, versão, reserva e plano.
            // Só o operador que está enviando a ciência inicia um novo aviso.
            if (supervisionada || !sessao.supervisao) return;
            await _gravar(
              ultima.tentativa,
              destino: ultima.destino,
              plano: ultima.itens,
              comIdentidade: true,
              supervisao: true,
            );
            supervisionada = true;
          },
        );
        if (!confirmou) return _ResultadoRevisao.adiada;
      }
      if (!supervisionada) return _ResultadoRevisao.comum;
      await _registrarAviso(resultado.tentativa, resultado.destino!);
      return _ResultadoRevisao.supervisionada;
    } on RevisaoExigeSupervisor {
      // Nunca converter ciência incerta, supervisão ou plano legado em adiamento.
      if (supervisionada ||
          repositorio != null ||
          resultado.itens.isEmpty ||
          resultado.destino == null) {
        rethrow;
      }
      await solicitarSupervisao?.call(resultado.tentativa);
      return _ResultadoRevisao.adiada;
    } finally {
      sessao.dispose();
    }
  }

  Future<bool> executar(
    PreviaRecuperacao previa,
    void Function() validar,
    Future<void> Function(DestinoRecuperado) atualizar,
  ) async {
    bool editar = false;
    await arquivo.exclusivo(() async {
      if (arquivo.revisaoAdiada.existsSync() || arquivo.exclusaoQE.existsSync() || arquivo.temRecuperacao || arquivo.leitura.existsSync() || arquivo.temCarrinho || arquivo.temLote) {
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
              final revisao = await _revisar(resultado, retomada: false);
              if (revisao == _ResultadoRevisao.supervisionada) return;
              if (revisao == _ResultadoRevisao.adiada) {
                await _adiarPlano();
                return;
              }
              await arquivo.recuperacaoConfirmada.delete();
              // Outra estação pode ter concluído e editado o estágio durante a espera.
              editar =
                  !resultado.alterada &&
                  !resultado.revisada &&
                  !resultado.reservadaPorOutra;
            } on AvisoSupervisaoAdiado {
              agendar();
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
    if (arquivo.temRecuperacao || arquivo.revisaoAdiada.existsSync()) {
      socket.recovery.requireCheck(_verificacao(null));
    }
  }

  // O mesmo arquivo passa de ciência incerta a aviso de leitura local.
  // Se o processo terminar antes da troca, a retomada ainda consulta o UUID.
  Future<void> _registrarAviso(
    TentativaRecuperacao tentativa,
    DestinoRecuperado destino,
  ) async {
    await arquivo.supervisao.rename(arquivo.avisoSupervisao.path);
    await _lerAviso(tentativa, destino);
  }

  Future<void> _lerAviso(
    TentativaRecuperacao tentativa,
    DestinoRecuperado destino,
  ) async {
    if (!_corresponde(tentativa) ||
        !await confirmarLeitura(tentativa, destino) ||
        !_corresponde(tentativa)) {
      throw AvisoSupervisaoAdiado();
    }
    await arquivo.avisoSupervisao.delete();
  }

  // O UUID é do autor. O supervisor consulta a revisão com o próprio
  // usuário, sem resolver ou reenviar a recuperação de outra pessoa.
  Future<void> _conferirSupervisao(
    TentativaRecuperacao tentativa,
    PlanoRecuperacao? plano,
    Object? destino, {
    required bool aviso,
  }) async {
    if (plano == null ||
        plano.values.whereType<String>().length != tentativa.total ||
        destino is! Map ||
        destino['Percurso'] is! int ||
        (destino['Percurso'] as int) <= 0 ||
        destino['Item'] is! String ||
        !RegExp(r'^(?!00000)\d{5}$').hasMatch(destino['Item'] as String)) {
      throw AppError('[50092] Registro de supervisão do F11 inválido.');
    }
    final etapa = (
      percurso: destino['Percurso'] as int,
      item: destino['Item'] as String,
    );
    if (aviso) return _lerAviso(tentativa, etapa);
    final revisao = socket.recovery.revision;
    final historico = await _supervisao.consultar(tentativa, etapa);
    historico.conferir(plano, comIdentidade: true);
    if (!historico.teveReserva) {
      throw AppError(
        '[50092] A reserva da supervisão não consta no histórico do F11.',
      );
    }
    if (socket.recovery.revision != revisao) return;
    final resultado = await _revisar(
      historico,
      repositorio: _supervisao,
      cienciaPendente: true,
    );
    if (resultado == _ResultadoRevisao.adiada) _adiada();
  }

  // Primeiro decidir o UUID sob trava no servidor. Só liberar após uma nova
  // leitura das telas e dos validadores, inclusive após reiniciar o desktop.
  Future<void> Function() _verificacao(Object? id) {
    String? sessao;
    DestinoRecuperado? resultado;
    bool decidido = false;
    return () => arquivo.exclusivo(() async {
      if (arquivo.revisaoAdiada.existsSync()) {
        if (arquivo.temRecuperacao) _adiada();
        await arquivo.revisaoAdiada.rename(arquivo.recuperacaoConfirmada.path);
      }
      if (!arquivo.temRecuperacao) return;
      final confirmado = arquivo.recuperacaoConfirmada.existsSync();
      final aviso = arquivo.avisoSupervisao.existsSync();
      final emSupervisao = arquivo.supervisao.existsSync();
      final arquivos = [
        if (aviso) arquivo.avisoSupervisao,
        if (emSupervisao) arquivo.supervisao,
        if (confirmado) arquivo.recuperacaoConfirmada,
        if (arquivo.recuperacao.existsSync()) arquivo.recuperacao,
      ];
      if (arquivos.length != 1) {
        throw AppError(
          'Há duas pendências de recuperação. Confira a separação.',
        );
      }
      final arquivoAtual = arquivos.single;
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
      final supervisao =
          aviso || emSupervisao || (confirmado && dados['Supervisao'] == true);
      id ??= chave['Operacao'];
      if (id != chave['Operacao'] ||
          dados['Servidor'] != servidor ||
          (supervisao
              ? dados['Supervisao'] != true
              : dados.containsKey('Supervisao')) ||
          !_corresponde(tentativa)) {
        throw AppError(
          '[50092] A pendência não corresponde à recuperação original.',
        );
      }
      if (supervisao) {
        if (confirmado) await arquivoAtual.rename(arquivo.supervisao.path);
        await _conferirSupervisao(
          tentativa,
          comIdentidade ? plano : null,
          dados['Destino'],
          aviso: aviso,
        );
        return;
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
      final desfecho = await _revisar(resultadoRevisao);
      if (desfecho == _ResultadoRevisao.adiada) {
        if (destino == null || resultadoRevisao.itens.isEmpty) _adiada();
        await _adiarPlano();
        return;
      }
      if (desfecho == _ResultadoRevisao.supervisionada) return;
      await arquivoAtual.delete();
      socket.recovery.registrarResultadoLote(
        destino == null
            ? 'O servidor impediu a aplicação do F11 no carrinho $carrinho. Não houve reenvio.'
            : 'Recuperação confirmada do carrinho $carrinho da separação ${chave['CodSepararEstoqueOrigem']} para $documento, estágio ${destino.item}.',
      );
    });
  }
}
