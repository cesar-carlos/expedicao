import 'package:get/get.dart';

import '../app/app_error.dart';
import '../app/app_socket_config.dart';
import '../model/expedicao_carrinho_model.dart';
import '../model/expedicao_carrinho_percurso_estagio_model.dart';
import '../model/processo_executavel_model.dart';
import 'carrinho_recovery_validation.dart';
import 'percurso_separacao.dart';
import 'recuperacao_operacao_carrinho.dart';
import 'separacao_reabrir_item_service.dart';
import 'socket_mutation_action.dart';

class CarrinhoPercursoEstagioReabrirService {
  final ExpedicaoCarrinhoPercursoEstagioModel carrinhoPercursoEstagio;
  final ExpedicaoCarrinhoModel carrinho;

  CarrinhoPercursoEstagioReabrirService({
    required this.carrinhoPercursoEstagio,
    required this.carrinho,
  });

  Future<void> execute() async {
    return runSocketMutation(() async {
      await CarrinhoRecoveryValidation.assertLatestStage(
        carrinhoPercursoEstagio,
        situacao: 'SEPARADO',
      );
      final etapa = carrinhoPercursoEstagio;
      final processo = Get.find<ProcessoExecutavelModel>();
      final contexto = PercursoSeparacao(
        processo.codEmpresa,
        processo.codOrigem,
      );
      if (processo.origem != 'SE' ||
          etapa.origem != 'SE' ||
          etapa.codEmpresa != contexto.empresa ||
          etapa.codOrigem != contexto.documento ||
          etapa.situacao != 'SEPARADO' ||
          carrinho.codEmpresa != etapa.codEmpresa ||
          carrinho.codCarrinho != etapa.codCarrinho) {
        throw AppError('O estágio selecionado não pertence à separação atual.');
      }
      final socket = Get.find<AppSocketConfig>();
      final sessao = socket.sessionId;
      final foto = SeparacaoReabrirItemService(
        etapa,
        await RecuperacaoOperacaoCarrinho.consultarItens(etapa),
      );
      var confirmado = false;
      await socket.recovery.monitorMutation(
        () async {
          final aberta = await contexto.abrirCarrinho(
            socket: socket,
            aoConfirmar: () => confirmado = true,
            antesDeEnviar: () {
              if (sessao == null || sessao != socket.sessionId) {
                throw AppError(
                  'Sessão alterada. Confira o carrinho antes de reabrir.',
                );
              }
            },
            carrinho: etapa.codCarrinho,
            percurso: etapa.codCarrinhoPercurso,
            usuario: processo.codUsuario,
            original: etapa,
          );
          foto.conferirEstagio(aberta);
          foto.conferir(
            await RecuperacaoOperacaoCarrinho.consultarItens(etapa),
          );
        },
        reconcile: () => foto.reconciliar(confirmado: confirmado),
        onRejected: () async {
          // O recibo chegou, mas uma das releituras posteriores falhou.
          if (confirmado) {
            socket.recovery.requireCheck(
              () => foto.reconciliar(confirmado: true),
            );
          }
        },
      );
    });
  }
}
