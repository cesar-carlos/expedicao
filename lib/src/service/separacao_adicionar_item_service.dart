import 'dart:io';

import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import '../app/app_error.dart';
import '../app/app_helper.dart';
import '../app/app_socket_config.dart';
import '../model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import '../model/expedicao_separacao_item_consulta_model.dart';
import '../model/falta_estoque_quantidade.dart';
import '../model/pagination/query_builder.dart';
import '../model/processo_executavel_model.dart';
import '../repository/expedicao_separacao_item/separacao_item_consulta_repository.dart';
import 'pendencia_leitura.dart';

class SeparacaoAdicionarItemService {
  final ExpedicaoCarrinhoPercursoEstagioConsultaModel percursoEstagioConsulta;
  final Directory? diretorio;

  SeparacaoAdicionarItemService({
    required this.percursoEstagioConsulta,
    this.diretorio,
  });

  Future<ExpedicaSeparacaoItemConsultaModel> add({
    required int codProduto,
    required String codUnidadeMedida,
    required String quantidade,
  }) async {
    final etapa = percursoEstagioConsulta;
    final processo = Get.find<ProcessoExecutavelModel>();
    if (etapa.origem != 'SE' ||
        etapa.situacao != 'SEPARANDO' ||
        etapa.codEmpresa != processo.codEmpresa ||
        etapa.codOrigem != processo.codOrigem) {
      throw AppError('Reabra o carrinho desta separação antes de bipar.');
    }
    final pendencia = PendenciaLeitura(
      Get.find<AppSocketConfig>(),
      etapa.codEmpresa,
      etapa.codOrigem,
      processo.codUsuario,
      diretorio: diretorio,
    );
    return pendencia.executar(
      PendenciaLeitura.bipar,
      {
        'CodEmpresa': etapa.codEmpresa,
        'CodSepararEstoque': etapa.codOrigem,
        'CodCarrinhoPercurso': etapa.codCarrinhoPercurso,
        'CodCarrinho': etapa.codCarrinho,
        'ItemCarrinhoPercurso': AppHelper.itemSequenceKey(etapa.item),
        'CodUsuario': processo.codUsuario,
        'Operacao': const Uuid().v4(),
        'CodProduto': codProduto,
        'CodUnidadeMedida': codUnidadeMedida,
        'Quantidade': quantidade,
      },
      (recibo) async {
        final consulta = QueryBuilder()
            .equals('CodEmpresa', etapa.codEmpresa)
            .equals('CodSepararEstoque', etapa.codOrigem)
            .equals('Item', recibo['Item']);
        final linhas = await SeparacaoItemConsultaRepository().select(consulta);
        final linha = linhas.singleOrNull;
        if (linha == null ||
            linha.codEmpresa != etapa.codEmpresa ||
            linha.codSepararEstoque != etapa.codOrigem ||
            linha.codCarrinhoPercurso != etapa.codCarrinhoPercurso ||
            !AppHelper.sameGridItem(linha.itemCarrinhoPercurso, etapa.item) ||
            !AppHelper.sameGridItem(linha.item, recibo['Item']) ||
            linha.codProduto != codProduto ||
            linha.codSeparador != processo.codUsuario ||
            linha.codUnidadeMedida != codUnidadeMedida ||
            linha.situacao != 'SP' ||
            linha.quantidadeEscala4 !=
                FaltaEstoqueQuantidade.paraEscala4Int(quantidade)) {
          throw AppError(
            'Bipagem registrada. Confira o estado atual do carrinho antes de continuar.',
          );
        }
        return linha;
      },
    );
  }
}
