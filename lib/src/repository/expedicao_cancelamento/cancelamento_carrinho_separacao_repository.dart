import 'package:get/get.dart';

import '../../app/app_error.dart';
import '../../app/app_helper.dart';
import '../../app/app_socket_config.dart';
import '../../model/cancelamento_quebra.dart';
import '../../model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import '../../model/expedicao_situacao_model.dart';

class CancelamentoCarrinhoSeparacaoRepository {
  final AppSocketConfig _socket;

  CancelamentoCarrinhoSeparacaoRepository({AppSocketConfig? socket})
    : _socket = socket ?? Get.find<AppSocketConfig>();

  /// Uma única gravação, inclusive se a lista confirmada estiver vazia.
  Future<void> cancelar({
    required ExpedicaoCarrinhoPercursoEstagioConsultaModel etapa,
    required int usuario,
    required String versaoEdicao,
    required List<CancelamentoQuebra> faltas,
  }) async {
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
      'ItemCarrinhoPercurso': AppHelper.itemSequenceKey(etapa.item),
    };
    final marcas = <String>{};
    final quebras = <Map<String, dynamic>>[];
    for (final falta in faltas) {
      final c = falta.contexto;
      if (c.codEmpresa != etapa.codEmpresa ||
          c.codSepararEstoque != etapa.codOrigem ||
          c.codCarrinho != etapa.codCarrinho ||
          c.codCarrinhoPercurso != etapa.codCarrinhoPercurso ||
          !AppHelper.sameGridItem(c.itemCarrinhoPercurso, etapa.item) ||
          falta.marca.codSeparador != usuario ||
          !marcas.add(c.itemMarca)) {
        throw AppError(
          'Falta duplicada ou incompatível com o carrinho. Confira os dados.',
        );
      }
      quebras.add({
        'ItemMarca': c.itemMarca,
        'CodProduto': c.codProduto,
        'VersaoQuebra': c.versaoQuebra,
      });
    }

    try {
      await _socket.mutateMapped(
        eventSuffix: 'separacao.carrinho.cancelar',
        mutation: {
          ...chave,
          'CodUsuario': usuario,
          'VersaoEdicao': versaoEdicao,
          'Quebras': quebras,
        },
        fromJson: (json) {
          if (json['Situacao'] != ExpedicaoSituacaoModel.cancelada ||
              chave.entries.any((e) => json[e.key] != e.value)) {
            throw AppError(
              'Resposta de cancelamento divergente. Releia o carrinho.',
            );
          }
          return true;
        },
      );
    } on AppError catch (e) {
      if (e.identifier == 'NOT_FOUND' || e.contractCode == 'NOT_FOUND') {
        throw AppError(
          'Cancelamento indisponível. Confira o carrinho e a versão do servidor.',
          details: AppError.display(e),
        );
      }
      rethrow;
    }
  }
}
