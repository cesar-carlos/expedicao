import '../app/app_socket_config.dart';
import 'percurso_separacao.dart';
import 'socket_mutation_action.dart';

import 'package:get/get.dart';

import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_model.dart';
import 'package:app_expedicao/src/model/expedicao_origem_model.dart';
import 'package:app_expedicao/src/app/app_error.dart';

class CarrinhoPercursoEstagioAdicionarService {
  final _processo = Get.find<ProcessoExecutavelModel>();

  final ExpedicaoCarrinhoModel carrinho;
  final void Function()? antesDeReservar;
  final ExpedicaoCarrinhoPercursoModel carrinhoPercurso;

  CarrinhoPercursoEstagioAdicionarService({
    required this.carrinho,
    required this.carrinhoPercurso,
    this.antesDeReservar,
  });

  Future<ExpedicaoCarrinhoPercursoEstagioModel?> execute() async {
    return runSocketMutation(() async {
      try {
        if (_processo.origem != ExpedicaoOrigemModel.separacao) {
          throw AppError('Este serviço abre apenas carrinhos da separação.');
        }
        final contexto = PercursoSeparacao(
          _processo.codEmpresa,
          _processo.codOrigem,
        );

        if (carrinho.codEmpresa != contexto.empresa ||
            carrinhoPercurso.codEmpresa != contexto.empresa ||
            carrinhoPercurso.origem != 'SE' ||
            carrinhoPercurso.codOrigem != contexto.documento) {
          throw AppError('Carrinho ou percurso de outra separação.');
        }
        return await contexto.abrirCarrinho(
          socket: Get.find<AppSocketConfig>(),
          carrinho: carrinho.codCarrinho,
          percurso: carrinhoPercurso.codCarrinhoPercurso,
          usuario: _processo.codUsuario,
          antesDeEnviar: antesDeReservar,
        );
      } catch (e) {
        throw AppError.fromUnknown(e);
      }
    });
  }
}
