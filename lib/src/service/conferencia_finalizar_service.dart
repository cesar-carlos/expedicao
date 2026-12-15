import 'package:get/get.dart';

import '../app/app_error.dart';
import '../app/app_socket_config.dart';
import '../model/expedicao_conferir_model.dart';
import '../model/pagination/query_builder.dart';
import '../repository/expedicao_conferir/conferir_repository.dart';
import 'carrinho_recovery_validation.dart';
import 'conferir_services.dart';
import 'socket_mutation_action.dart';

class ConferirFinalizarService {
  final int codEmpresa;
  final int codConferir;
  final int codSepararEstoque;
  final int codCarrinhoPercurso;
  final conferirRepository = ConferirRepository();

  ConferirFinalizarService({
    required this.codEmpresa,
    required this.codConferir,
    required this.codSepararEstoque,
    required this.codCarrinhoPercurso,
  });

  Future<ExpedicaoConferirModel> _consultar({required bool? fechado}) async {
    final doc = (await conferirRepository.select(
      QueryBuilder()
          .equals('CodEmpresa', codEmpresa)
          .equals('CodConferir', codConferir),
    )).singleOrNull;
    if (doc == null ||
        doc.codEmpresa != codEmpresa ||
        doc.codConferir != codConferir ||
        doc.origem != 'SE' ||
        doc.codOrigem != codSepararEstoque) {
      throw AppError('[50092] Documento ou separação de origem divergente.');
    }
    final percurso = await ConferirServices(doc)
        .percursoUnico(esperado: codCarrinhoPercurso);
    const abertos = {'EM CONFERENCIA', 'EM ANDAMENTO'};
    final completos =
        doc.situacao == 'CONFERIDO' && percurso?.situacao == 'CONFERIDO';
    final pendentes =
        abertos.contains(doc.situacao) && abertos.contains(percurso?.situacao);
    if (!((fechado != false && completos) || (fechado != true && pendentes))) {
      throw AppError(
        '[50092] Confira a situação da conferência e do percurso original.',
      );
    }
    return doc;
  }

  Future<void> execute() => runSocketMutation(() async {
    final recovery = Get.find<AppSocketConfig>().recovery;
    final doc = await _consultar(fechado: false);
    await CarrinhoRecoveryValidation.reloadAndValidate(
      codEmpresa: codEmpresa,
      codDocumento: codConferir,
      conferencia: true,
      percursoConferencia: codCarrinhoPercurso,
      fecharConferencia: true,
    );
    var confirmado = false;
    await recovery.monitorMutation(
      () async {
        try {
          // O servidor fecha o documento e o percurso SE na mesma transação.
          await conferirRepository.update(doc.copyWith(situacao: 'CONFERIDO'));
          confirmado = true;
          await _consultar(fechado: true);
        } catch (_) {
          if (confirmado) recovery.mutationUncertain();
          recovery.invalidate();
          rethrow;
        }
      },
      reconcile: () async {
        await _consultar(fechado: confirmado ? true : null);
      },
    );
  });
}
