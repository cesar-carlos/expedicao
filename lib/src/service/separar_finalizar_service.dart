import 'package:get/get.dart';

import '../app/app_error.dart';
import '../app/app_socket_config.dart';
import '../model/expedicao_separar_consulta_model.dart';
import '../model/expedicao_situacao_model.dart';
import '../model/pagination/query_builder.dart';
import '../repository/expedicao_carrinho_percurso/carrinho_percurso_repository.dart';
import '../repository/expedicao_separar/finalizacao_separacao_repository.dart';
import '../repository/expedicao_separar/separar_repository.dart';
import 'carrinho_recovery_validation.dart';
import 'socket_mutation_action.dart';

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
          'EM PAUSA',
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

  Future<String> _consultar({
    String? esperado,
    bool validarAberto = true,
  }) async {
    final socket = Get.find<AppSocketConfig>();
    final inicio = socket.sessionId;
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
    await validarPercurso(documento, doc.situacao, esperado: percurso);
    if (validarAberto || fechados.contains(doc.situacao)) {
      await CarrinhoRecoveryValidation.reloadAndValidate(
        codEmpresa: doc.codEmpresa,
        codDocumento: doc.codSepararEstoque,
        conferencia: false,
        percursoSeparacao: doc.situacao == 'SEPARANDO' && esperado == null
            ? null
            : percurso,
      );
    }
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

  Future<void> acompanharCarrinho({
    required Future<void> Function() enviar,
    required Future<void> Function({
      required bool exigirConfirmacao,
      required bool armazenagem,
    })
    conferirCarrinho,
  }) async {
    final socket = Get.find<AppSocketConfig>();
    final recovery = socket.recovery;
    var confirmado = false;
    Future<String> conferirDocumento({required bool recuperar}) async {
      final inicio = socket.sessionId;
      final estado = await _consultar(validarAberto: recuperar);
      await verificarFechamento(estado);
      if (inicio == null || inicio != socket.sessionId) {
        throw AppError('A conexão mudou durante a confirmação do carrinho.');
      }
      return estado;
    }

    await recovery.monitorMutation(
      () async {
        if (sessao.isEmpty || socket.sessionId != sessao) {
          throw AppError('A conexão mudou. Confira o carrinho novamente.');
        }
        await enviar();
        confirmado = true;
        try {
          await conferirDocumento(recuperar: false);
        } catch (_) {
          recovery.mutationUncertain();
          rethrow;
        }
      },
      reconcile: () async {
        final estado = await conferirDocumento(recuperar: true);
        await conferirCarrinho(
          exigirConfirmacao: confirmado || fechados.contains(estado),
          armazenagem:
              documento.origem == 'CP' &&
              const {'SEPARADO', 'SEPARADO PARCIAL'}.contains(estado),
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
