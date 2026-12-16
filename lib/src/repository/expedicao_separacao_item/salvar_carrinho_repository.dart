import '../../app/app_error.dart';
import '../../app/app_helper.dart';
import '../../app/app_socket_config.dart';
import '../../model/falta_estoque_quantidade.dart';
import '../../model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import '../../model/expedicao_separacao_item_consulta_model.dart';

class SalvarCarrinhoRepository {
  final AppSocketConfig socket;
  SalvarCarrinhoRepository(this.socket);

  static String _item(String valor) {
    final chave = AppHelper.itemSequenceKey(valor);
    if (!RegExp(r'^\d{5}$').hasMatch(chave) || chave == '00000') {
      throw AppError(
        'Item inválido no salvamento do carrinho. Atualize os dados.',
      );
    }
    return chave;
  }

  Future<void> salvar({
    required ExpedicaoCarrinhoPercursoEstagioConsultaModel etapa,
    required int usuario,
    required String versaoEdicao,
    required List<ExpedicaSeparacaoItemConsultaModel> confirmados,
  }) async {
    if (etapa.origem != 'SE' ||
        etapa.situacao != 'SEPARANDO' ||
        [
          etapa.codEmpresa,
          etapa.codOrigem,
          etapa.codCarrinho,
          etapa.codCarrinhoPercurso,
          usuario,
        ].any((id) => id <= 0)) {
      throw AppError(
        'Confira o operador e o estágio da separação antes de salvar.',
      );
    }
    if (!RegExp(r'^[0-9A-F]{64}$').hasMatch(versaoEdicao)) {
      throw AppError(
        '[50092] Versão da confirmação inválida. Confira o carrinho.',
      );
    }
    final chave = {
      'CodEmpresa': etapa.codEmpresa,
      'CodSepararEstoque': etapa.codOrigem,
      'CodCarrinho': etapa.codCarrinho,
      'CodCarrinhoPercurso': etapa.codCarrinhoPercurso,
      'ItemCarrinhoPercurso': _item(etapa.item),
    };
    final vistos = <String>{};
    final itens = <Map<String, dynamic>>[];
    for (final i in confirmados) {
      if (i.situacao == 'CA') continue;
      final item = _item(i.item);
      if (i.codEmpresa != etapa.codEmpresa ||
          i.codSepararEstoque != etapa.codOrigem ||
          i.codCarrinhoPercurso != etapa.codCarrinhoPercurso ||
          _item(i.itemCarrinhoPercurso) != chave['ItemCarrinhoPercurso'] ||
          (i.codCarrinho != 0 && i.codCarrinho != etapa.codCarrinho) ||
          i.codProduto <= 0 ||
          !const {'SP', 'QE', 'FN'}.contains(i.situacao) ||
          !vistos.add(item)) {
        throw AppError(
          '[50092] O item $item está duplicado ou diverge do estágio confirmado. Atualize o carrinho.',
        );
      }
      final q = FaltaEstoqueQuantidade.quantidadeItem(
        i.quantidadeOriginal,
        i.quantidade,
      );
      if (q.isEmpty) {
        throw AppError(
          'Quantidade inválida no item $item. Confira as quatro casas decimais.',
        );
      }
      itens.add({
        'Item': item,
        'CodProduto': i.codProduto,
        'Situacao': i.situacao,
        'Quantidade': q,
      });
    }
    if (itens.isEmpty) throw AppError('Não há itens ativos para salvar.');
    // Enviar a fotografia confirmada em uma única transação, sem reenvio.
    try {
      await socket.mutateMapped<bool>(
        eventSuffix: 'separacao.carrinho.salvar',
        mutation: [
          {
            ...chave,
            'CodUsuario': usuario,
            'VersaoEdicao': versaoEdicao,
            'Itens': itens,
          },
        ],
        fromJson: (json) {
          if (json['Situacao'] != 'SEPARADO' ||
              chave.entries.any((e) => json[e.key] != e.value)) {
            throw AppError(
              '[50092] Resposta de salvamento divergente. Confira o estágio original antes de prosseguir.',
            );
          }
          return true;
        },
      );
    } on AppError catch (e) {
      if (e.identifier == 'NOT_FOUND' || e.contractCode == 'NOT_FOUND') {
        throw AppError(
          'Salvamento indisponível. Verifique se o servidor oferece separacao.carrinho.salvar.',
        );
      }
      rethrow;
    }
  }
}
