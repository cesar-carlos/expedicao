import 'percurso_separacao.dart';
import '../app/app_error.dart';
import '../model/processo_executavel_model.dart';

import 'package:get/get.dart';

import 'socket_mutation_action.dart';
import 'carrinho_recovery_validation.dart';

import 'package:app_expedicao/src/model/expedicao_carrinho_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_model.dart';
import 'package:app_expedicao/src/repository/expedicao_carrinhos/carrinho_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_carrinho_percurso/carrinho_percurso_estagio_repository.dart';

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
      await contexto.cabecalho();
      await contexto.exigirAberto(etapa.codCarrinhoPercurso);
      final atual = await contexto.validarCarrinho(etapa.codCarrinho, const {
        'SEPARADO',
        'LIBERADO',
      });
      await CarrinhoRepository().update(
        atual.copyWith(situacao: 'EM SEPARACAO'),
      );
      await CarrinhoPercursoEstagioRepository().update(
        carrinhoPercursoEstagio.reabrir(),
      );
      await contexto.validarEstagio(etapa.reabrir());
    });
  }
}
