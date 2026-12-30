import 'package:get/get.dart';

import '../app/app_error.dart';
import '../app/app_socket_config.dart';
import '../model/expedicao_cancelamento_model.dart';
import '../model/expedicao_separar_consulta_model.dart';
import '../model/expedicao_separar_model.dart';
import '../model/expedicao_situacao_model.dart';
import '../model/pagination/query_builder.dart';
import '../repository/expedicao_carrinho_percurso/carrinho_percurso_repository.dart';
import '../repository/expedicao_separar/finalizacao_separacao_repository.dart';
import '../repository/expedicao_separar/separar_repository.dart';
import 'cancelamento_service.dart';
import 'carrinho_recovery_validation.dart';
import 'socket_mutation_action.dart';
import 'pendencia_carrinho.dart';
import 'recuperacao_operacao_carrinho.dart';

typedef ConferirCarrinhoSeparacao = Future<void> Function({
  required bool exigirConfirmacao,
  required Future<({bool fechado, bool armazenagem})> Function() relerDocumento,
});

class SepararFinalizarService {
  final ExpedicaoSepararConsultaModel documento;
  final int percurso;
  final int usuario;
  final String sessao;

  SepararFinalizarService({
    required this.documento,
    required this.percurso,
    required this.usuario,
    required this.sessao,
  });

  static const fechados = ExpedicaoSituacaoModel.resultadosSeparacao;

  static bool compativel(String estado, String etapa, String origem) {
    if (estado == 'SEPARANDO') return etapa == 'EM SEPARACAO';
    if (!fechados.contains(estado)) return false;
    if (etapa == estado) return true;
    // A armazenagem CP conserva a situação do fechamento no percurso.
    if (estado == 'PENDENCIA ESTOQUE') return false;
    return origem == 'OB' &&
        const {
          'EM CONFERENCIA',
          'EM ANDAMENTO',
          ...ExpedicaoSituacaoModel.pausasConferencia,
          'CONFERIDO',
          'EM EMBALAGEM',
          'EMBALANDO',
          'EMBALADO',
          'EM ENTREGA',
          'ENTREGUE',
          'FINALIZADA',
        }.contains(etapa);
  }

  static Future<void> validarPercurso(
    ExpedicaoSepararConsultaModel doc,
    String estado, {
    int? esperado,
  }) async {
    final rows = await CarrinhoPercursoRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', doc.codEmpresa)
          .equals('Origem', 'SE')
          .equals('CodOrigem', doc.codSepararEstoque)
          .allRows(orderField: 'CodCarrinhoPercurso'),
    );
    final p = rows.where((e) => e.situacao != 'CANCELADA').singleOrNull;
    if (p == null ||
        p.codEmpresa != doc.codEmpresa ||
        p.origem != 'SE' ||
        p.codOrigem != doc.codSepararEstoque ||
        p.codCarrinhoPercurso <= 0 ||
        (esperado != null && p.codCarrinhoPercurso != esperado) ||
        (estado == 'SEPARANDO' &&
            (p.dataFinalizacao != null ||
                (p.horaFinalizacao?.trim().isNotEmpty ?? false))) ||
        !compativel(estado, p.situacao, doc.origem)) {
      throw AppError(
        '[50092] Confira a situação da separação e do percurso original.',
      );
    }
  }

  Future<ExpedicaoSepararModel> _documento({String? esperado}) async {
    final doc = (await SepararRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', documento.codEmpresa)
          .equals('CodSepararEstoque', documento.codSepararEstoque),
    )).singleOrNull;
    if (doc == null ||
        doc.codEmpresa != documento.codEmpresa ||
        doc.codSepararEstoque != documento.codSepararEstoque ||
        doc.origem != documento.origem ||
        doc.codOrigem != documento.codOrigem ||
        !const {'OB', 'CP'}.contains(doc.origem) ||
        (esperado != null && doc.situacao != esperado)) {
      throw AppError('[50092] A separação mudou. Confira o documento.');
    }
    return doc;
  }

  Future<String> _consultar({String? esperado}) async {
    final socket = Get.find<AppSocketConfig>();
    final inicio = socket.sessionId;
    final doc = await _documento(esperado: esperado);
    await validarPercurso(documento, doc.situacao, esperado: percurso);

    await CarrinhoRecoveryValidation.reloadAndValidate(
      codEmpresa: doc.codEmpresa,
      codDocumento: doc.codSepararEstoque,
      conferencia: false,
      percursoSeparacao: doc.situacao == 'SEPARANDO' && esperado == null
          ? null
          : percurso,
    );
    if (inicio == null || socket.sessionId != inicio) {
      throw AppError('A conexão mudou durante a consulta da separação.');
    }
    return doc.situacao;
  }

  FinalizacaoSeparacaoRepository _repositorio(AppSocketConfig socket) =>
      FinalizacaoSeparacaoRepository(
        socket: socket,
        sessao: sessao,
        empresa: documento.codEmpresa,
        separacao: documento.codSepararEstoque,
        percurso: percurso,
        usuario: usuario,
      );

  /// O servidor escolhe o UUID automático. Um F12 concorrente também pode
  /// concluir o documento. O recibo não comprova a operação do carrinho.
  Future<void> verificarFechamento(String estado) async {
    await _repositorio(Get.find<AppSocketConfig>()).verificarRecibo(
      fechado: fechados.contains(estado),
      confirmado: false,
      esperado: estado,
    );
  }

  static Future<void> restaurar(PendenciaCarrinho registro) async {
    final socket = Get.find<AppSocketConfig>();
    await registro.exclusivo(
      () => registro.resolver((foto) async {
        final sessao = socket.sessionId;
        if (sessao == null || socket.servidor != registro.servidor) {
          throw AppError('Reconecte ao servidor original da separação.');
        }
        final servico = SepararFinalizarService(
          documento: registro.documento,
          percurso: foto.etapa.codCarrinhoPercurso,
          usuario: foto.usuario,
          sessao: sessao,
        );
        await servico._reconciliarPendente(foto, registro, registro.confirmado);
      }),
    );
  }

  // Um documento encerrado exige estágio fechado, mas não prova que a
  // tentativa local foi confirmada. Outro operador pode tê-lo encerrado.
  Future<void> _reconciliarPendente(
    RecuperacaoOperacaoCarrinho foto,
    PendenciaCarrinho registro,
    bool confirmado,
  ) async {
    final socket = Get.find<AppSocketConfig>();
    final inicio = socket.sessionId;
    final revisao = socket.recovery.revision;
    void validarSessao() {
      if (inicio == null ||
          inicio != socket.sessionId ||
          socket.servidor != registro.servidor ||
          revisao != socket.recovery.revision) {
        throw AppError(
          'Conexão ou dados alterados durante a resolução do carrinho.',
        );
      }
    }

    validarSessao();
    var impedida = foto.impedidaPersistida;
    if (impedida && confirmado) {
      throw AppError('O recibo diverge da decisão do servidor.');
    }
    final tentativa = foto.tentativa;
    if (!confirmado && !impedida && tentativa != null) {
      confirmado = await tentativa.resolver(socket);
      if (confirmado) {
        await registro.marcarConfirmado();
      } else {
        await registro.marcarImpedida(foto);
        impedida = true;
      }
    }
    validarSessao();
    final cabecalho = tentativa == null ? null : await _documento();
    if (cabecalho != null && cabecalho.situacao == 'CANCELADA') {
      validarSessao();
      socket.cancelarDocumentoSE(
        documento.codEmpresa,
        documento.codSepararEstoque,
        avisarTela: true,
      );
      final cancelamento = await _auditarCancelamentoERP(cabecalho);
      await foto.conferirCancelamentoERP(
        aplicada: confirmado,
        auditoria: cancelamento,
      );
      validarSessao();
      await registro.arquivarCancelada(
        foto.operacao!,
        confirmado,
        cancelamento.codCancelamento,
      );
      validarSessao();
      socket.recovery.registrarResultadoLote(
        'O ERP cancelou a separação ${documento.codSepararEstoque}. '
        'A tentativa foi arquivada sem reenvio.',
      );
      return;
    }
    validarSessao();
    await foto.conferir(
      exigirConfirmacao: confirmado,
      impedida: impedida,
      relerDocumento: _relerDocumento,
    );
    validarSessao();
    if (impedida) {
      socket.recovery.registrarResultadoLote(
        'O servidor impediu a tentativa no carrinho ${foto.etapa.codCarrinho}. '
        'Não houve reenvio.',
      );
    }
  }

  Future<ExpedicaoCancelamentoModel> _auditarCancelamentoERP(
    ExpedicaoSepararModel doc,
  ) async {
    final empresa = documento.codEmpresa;
    final id = documento.codSepararEstoque;
    final p = (await CarrinhoPercursoRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', empresa)
          .equals('CodCarrinhoPercurso', percurso),
    )).singleOrNull;
    final a = (await CancelamentoService().selectOrigem(
      codEmpresa: empresa,
      origem: 'SE',
      codOrigem: id,
    )).singleOrNull;
    if (p == null ||
        p.codEmpresa != empresa ||
        p.codCarrinhoPercurso != percurso ||
        p.origem != 'SE' ||
        p.codOrigem != id ||
        p.situacao != 'CANCELADA' ||
        a == null ||
        a.codEmpresa != empresa ||
        a.origem != 'SE' ||
        a.codOrigem != id ||
        a.itemOrigem.trim().isNotEmpty ||
        a.codCancelamento <= 0 ||
        a.codUsuarioCancelamento <= 0 ||
        (a.codMotivoCancelamento ?? 0) <= 0 ||
        a.codUsuarioCancelamento != doc.codUsuarioCancelamento ||
        a.codMotivoCancelamento != doc.codMotivoCancelamento ||
        a.dataCancelamento != doc.dataCancelamento ||
        a.horaCancelamento.trim() != doc.horaCancelamento?.trim() ||
        !RegExp(r'^([01]\d|2[0-3]):[0-5]\d:[0-5]\d$')
            .hasMatch(a.horaCancelamento.trim())) {
      throw AppError(
        '[50092] Confira o percurso e a auditoria do cancelamento da separação.',
      );
    }
    return a;
  }

  Future<({bool fechado, bool armazenagem})> _relerDocumento() async {
    final estado = await _consultar();
    await verificarFechamento(estado);
    return (
      fechado: fechados.contains(estado),
      armazenagem:
          documento.origem == 'CP' &&
          const {'SEPARADO', 'SEPARADO PARCIAL'}.contains(estado),
    );
  }

  Future<void> _reconciliar(
    ConferirCarrinhoSeparacao conferir, {
    required bool confirmado,
  }) async {
    final socket = Get.find<AppSocketConfig>();
    final inicio = socket.sessionId;
    // A resposta imediata exige a mesma prova que a retomada por UUID.
    // A leitura do documento e do recibo V26 fica entre as duas versões.
    await conferir(
      exigirConfirmacao: confirmado,
      relerDocumento: _relerDocumento,
    );
    if (inicio == null || inicio != socket.sessionId) {
      throw AppError('A conexão mudou durante a confirmação do carrinho.');
    }
  }

  Future<void> acompanharFoto({
    required RecuperacaoOperacaoCarrinho foto,
    required Future<void> Function() enviar,
    PendenciaCarrinho? pendencia,
  }) async {
    final socket = Get.find<AppSocketConfig>();
    final registro =
        pendencia ??
        PendenciaCarrinho(
          servidor: socket.servidor,
          documento: documento,
          usuario: usuario,
        );
    await registro.exclusivo(() async {
      if (registro.existe) {
        socket.recovery.requireCheck(() => restaurar(registro));
        throw AppError(
          'Confira a operação anterior. Esta tentativa não foi enviada.',
        );
      }
      final id = await registro.guardar(foto);
      await acompanharCarrinho(
        enviar: enviar,
        conferirCarrinho: foto.conferir,
        registro: registro,
        id: id,
      );
    });
  }

  Future<void> acompanharCarrinho({
    required Future<void> Function() enviar,
    required ConferirCarrinhoSeparacao conferirCarrinho,
    PendenciaCarrinho? registro,
    String? id,
  }) async {
    final socket = Get.find<AppSocketConfig>();
    final recovery = socket.recovery;
    var confirmado = false;
    await recovery.monitorMutation(
      () async {
        if (sessao.isEmpty || socket.sessionId != sessao) {
          throw AppError('A conexão mudou. Confira o carrinho novamente.');
        }
        await enviar();
        confirmado = true;
        try {
          await registro?.marcarConfirmado();
          await _reconciliar(conferirCarrinho, confirmado: true);
          if (sessao != socket.sessionId) {
            throw AppError(
              'A conexão mudou durante a confirmação do carrinho.',
            );
          }
          await registro?.concluir();
        } catch (_) {
          recovery.mutationUncertain();
          rethrow;
        }
      },
      onRejected: registro?.concluir,
      reconcile: () async {
        if (registro == null) {
          await _reconciliar(conferirCarrinho, confirmado: confirmado);
          return;
        }
        if (socket.servidor != registro.servidor) {
          throw AppError('Reconecte ao servidor original da separação.');
        }
        await registro.exclusivo(
          () => registro.resolver(
            (foto) => _reconciliarPendente(
              foto,
              registro,
              confirmado || registro.confirmado,
            ),
            id: id,
          ),
        );
      },
    );
  }

  Future<void> execute({
    required Future<void> Function(String) atualizarTelas,
  }) async {
    final socket = Get.find<AppSocketConfig>();
    socket.mutationOperation.checkAccess();
    final recovery = socket.recovery;
    final comando = _repositorio(socket);
    var confirmadoNaRecuperacao = false;
    try {
      await runSocketMutation(() async {
        await _consultar(esperado: 'SEPARANDO');
        await recovery.monitorMutation(
          () async {
            await comando.executar();
            try {
              final estado = await _consultar(esperado: comando.situacao);
              await atualizarTelas(estado);
            } catch (_) {
              recovery.mutationUncertain();
              rethrow;
            }
          },
          reconcile: () async {
            final estado = await _consultar(esperado: comando.situacao);
            confirmadoNaRecuperacao = await comando.verificarRecibo(
              fechado: fechados.contains(estado),
              confirmado: comando.situacao != null,
              esperado: estado,
            );
          },
        );
      });
    } catch (erro) {
      recovery.invalidate();
      try {
        await recovery.refresh();
        // Se o timeout já foi resolvido pelo recibo e pelas grades, não
        // apresentar uma falha nem sugerir uma nova confirmação.
        if (erro is AppError &&
            erro.location == 'separacao.finalizar' &&
            confirmadoNaRecuperacao &&
            !recovery.needsRefresh) {
          return;
        }
      } catch (_) {
        // A reconciliação continua pendente até uma leitura consistente.
      }
      rethrow;
    }
  }
}
