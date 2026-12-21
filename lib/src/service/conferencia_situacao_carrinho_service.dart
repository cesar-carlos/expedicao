import 'package:app_expedicao/src/model/expedicao_carrinho_conferir_consulta_model.dart';
import 'package:app_expedicao/src/repository/expedicao_conferir/conferir_carrinho_consulta_repository.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/app/app_error.dart';

class ConferenciaSituacaoCarrinhoService {
  final int codEmpresa;
  final int codConferir;

  final conferirCarrinhoConsultaRepository =
      ConferirCarrinhoConsultaRepository();

  ConferenciaSituacaoCarrinhoService({
    required this.codEmpresa,
    required this.codConferir,
  });

  Future<ExpedicaoCarrinhoConferirConsultaModel?> consulta(
    int codCarrinho,
  ) async {
    try {
      final queryBuilder = QueryBuilder()
          .equals('CodEmpresa', codEmpresa)
          .equals('CodConferir', codConferir)
          .equals('CodCarrinho', codCarrinho)
          .allRows(
            orderField: 'CodCarrinhoPercurso',
            thenBy: ['ItemCarrinhoPercurso'],
          );

      final carrinhos = await conferirCarrinhoConsultaRepository.select(
        queryBuilder,
      );

      if (carrinhos.isEmpty) {
        return null;
      }

      final carrinho = carrinhos.singleOrNull;
      if (carrinho == null ||
          carrinho.codEmpresa != codEmpresa ||
          carrinho.codConferir != codConferir ||
          carrinho.codCarrinho != codCarrinho) {
        throw AppError(
          'Não foi possível confirmar um único carrinho nesta conferência.',
        );
      }
      return carrinho;
    } catch (e) {
      throw AppError.fromUnknown(e);
    }
  }
}
