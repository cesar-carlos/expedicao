import 'dart:io';

import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import '../app/app_error.dart';
import '../app/app_helper.dart';
import '../app/app_socket_config.dart';
import '../model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import '../model/expedicao_separacao_item_consulta_model.dart';
import '../model/expedicao_separar_item_consulta_model.dart';
import '../model/falta_estoque_quantidade.dart';
import '../model/pagination/query_builder.dart';
import '../model/processo_executavel_model.dart';
import '../repository/expedicao_separacao_item/separacao_item_consulta_repository.dart';
import '../repository/expedicao_separar_item/separar_item_consulta_repository.dart';
import 'pendencia_leitura.dart';

class SeparacaoAdicionarItemService {
  final ExpedicaoCarrinhoPercursoEstagioConsultaModel percursoEstagioConsulta;
  final Directory? diretorio;

  SeparacaoAdicionarItemService({
    required this.percursoEstagioConsulta,
    this.diretorio,
  });

  bool aceitaLeitura(ExpedicaSeparacaoItemConsultaModel linha) {
    final etapa = percursoEstagioConsulta;
    return etapa.origem == 'SE' &&
        linha.situacao == 'SP' &&
        linha.codEmpresa == etapa.codEmpresa &&
        linha.codSepararEstoque == etapa.codOrigem &&
        linha.codCarrinho == etapa.codCarrinho &&
        linha.codCarrinhoPercurso == etapa.codCarrinhoPercurso &&
        (int.tryParse(linha.itemCarrinhoPercurso) ?? 0) > 0 &&
        AppHelper.sameGridItem(linha.itemCarrinhoPercurso, etapa.item);
  }

  Future<
    ({
      ExpedicaSeparacaoItemConsultaModel leitura,
      ExpedicaoSepararItemConsultaModel saldo,
    })
  >
  add({
    required String itemDemanda,
    bool Function()? linhaAtual,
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
            !aceitaLeitura(linha) ||
            !AppHelper.sameGridItem(linha.item, recibo['Item']) ||
            linha.codProduto != codProduto ||
            linha.codSeparador != processo.codUsuario ||
            linha.codUnidadeMedida != codUnidadeMedida ||
            linha.quantidadeEscala4 !=
                FaltaEstoqueQuantidade.paraEscala4Int(quantidade)) {
          throw AppError(
            'Bipagem registrada. Confira o estado atual do carrinho antes de continuar.',
          );
        }
        // A quantidade da leitura não representa o saldo das demais estações.
        final saldos = await SepararItemConsultaRepository().select(
          QueryBuilder()
              .equals('CodEmpresa', etapa.codEmpresa)
              .equals('CodSepararEstoque', etapa.codOrigem)
              .equals('CodProduto', codProduto),
        );
        final saldo = saldos.singleOrNull;
        if (saldo == null ||
            saldo.codEmpresa != etapa.codEmpresa ||
            saldo.codSepararEstoque != etapa.codOrigem ||
            saldo.item != itemDemanda ||
            saldo.codProduto != codProduto ||
            saldo.codUnidadeMedida != codUnidadeMedida ||
            saldo.fisicoEscala4 < linha.quantidadeEscala4 ||
            saldo.faltaEscala4 < 0 ||
            saldo.excedido ||
            linhaAtual?.call() == false) {
          throw AppError(
            'Bipagem registrada. Confira o saldo atualizado antes de continuar.',
          );
        }
        return (leitura: linha, saldo: saldo);
      },
    );
  }
}
