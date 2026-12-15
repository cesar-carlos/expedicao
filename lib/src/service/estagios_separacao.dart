import '../app/app_error.dart';
import '../app/app_helper.dart';
import '../model/expedicao_carrinho_percurso_estagio_model.dart';
import '../model/pagination/query_builder.dart';
import '../repository/expedicao_carrinho_percurso/carrinho_percurso_estagio_repository.dart';

class EstagiosSeparacao {
  final _etapas = <(int, String), ExpedicaoCarrinhoPercursoEstagioModel>{};
  EstagiosSeparacao._();

  static Future<EstagiosSeparacao> consultar(int empresa, int documento) async {
    final etapas = await CarrinhoPercursoEstagioRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', empresa)
          .equals('Origem', 'SE')
          .equals('CodOrigem', documento)
          .allRows(orderField: 'CodCarrinhoPercurso', thenBy: ['Item']),
    );
    final indice = EstagiosSeparacao._();
    for (final e in etapas) {
      final chave = (e.codCarrinhoPercurso, AppHelper.itemSequenceKey(e.item));
      if (e.codEmpresa != empresa ||
          e.origem != 'SE' ||
          e.codOrigem != documento ||
          indice._etapas.containsKey(chave)) {
        throw AppError('[50092] Estágio duplicado ou de outro documento.');
      }
      indice._etapas[chave] = e;
    }
    return indice;
  }

  ExpedicaoCarrinhoPercursoEstagioModel exigir(
    int percurso,
    String item, {
    int? carrinho,
  }) {
    final etapa = _etapas[(percurso, AppHelper.itemSequenceKey(item))];
    if (etapa == null || (carrinho != null && etapa.codCarrinho != carrinho)) {
      throw AppError('[50092] Estágio da separação ausente ou divergente.');
    }
    return etapa;
  }
}
