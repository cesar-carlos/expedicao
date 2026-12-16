import 'estagios_separacao.dart';

import 'package:app_expedicao/src/model/expedicao_origem_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_consulta_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_consulta_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_item_unidade_medida_consulta_model.dart';
import 'package:app_expedicao/src/repository/expedicao_carrinho_percurso/carrinho_percurso_estagio_consulta_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_separar_item/separar_item_unidade_consulta_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_separacao_item/separacao_item_consulta_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_separar_item/separar_item_consulta_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_separar/separar_consulta_repository.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_item_consulta_model.dart';
import 'package:app_expedicao/src/model/expedicao_item_situacao_model.dart';
import 'package:app_expedicao/src/model/expedicao_situacao_model.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/service/separacao_carrinho_validacao.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_helper.dart';

class SepararConsultaServices {
  final int codEmpresa;
  final int codSepararEstoque;

  final separarConsultaRepository = SepararConsultaRepository();
  final separarItemConsultaRepository = SepararItemConsultaRepository();
  final separarItemUnidadeMedidaConsultaRepository =
      SepararItemUnidadeMedidaConsultaRepository();
  final separacaoItemConsultaRepository = SeparacaoItemConsultaRepository();
  final carrinhoPercursoEstagioConsultaRepository =
      CarrinhoPercursoEstagioConsultaRepository();

  SepararConsultaServices({
    required this.codEmpresa,
    required this.codSepararEstoque,
  });

  Future<ExpedicaoSepararConsultaModel?> separar() async {
    try {
      final queryBuilder = QueryBuilder()
          .equals('CodEmpresa', codEmpresa)
          .equals('CodSepararEstoque', codSepararEstoque);

      final response = await separarConsultaRepository.select(queryBuilder);
      if (response.isEmpty) {
        return null;
      }

      return response.last;
    } catch (e) {
      throw AppError.fromUnknown(e);
    }
  }

  Future<List<ExpedicaoSepararItemConsultaModel>> itensSaparar() async {
    try {
      final queryBuilder = QueryBuilder()
          .equals('CodEmpresa', codEmpresa)
          .equals('CodSepararEstoque', codSepararEstoque)
          .allRows();

      return await separarItemConsultaRepository.select(queryBuilder);
    } catch (e) {
      throw AppError.fromUnknown(e);
    }
  }

  Future<List<ExpedicaoSepararItemUnidadeMedidaConsultaModel>>
  itensSapararUnidades() async {
    try {
      final queryBuilder = QueryBuilder()
          .equals('CodEmpresa', codEmpresa)
          .equals('CodSepararEstoque', codSepararEstoque)
          .allRows(thenBy: ['ItemUnidadeMedida']);

      return await separarItemUnidadeMedidaConsultaRepository.select(
        queryBuilder,
      );
    } catch (e) {
      throw AppError.fromUnknown(e);
    }
  }

  Future<List<ExpedicaSeparacaoItemConsultaModel>> itensSeparacao() async {
    try {
      final queryBuilder = QueryBuilder()
          .equals('CodEmpresa', codEmpresa)
          .equals('CodSepararEstoque', codSepararEstoque)
          .allRows();

      return await separacaoItemConsultaRepository.select(queryBuilder);
    } catch (e) {
      throw AppError.fromUnknown(e);
    }
  }

  Future<List<ExpedicaSeparacaoItemConsultaModel>> itensCarrinho(
    int codCarrinho, {
    String? itemCarrinhoPercurso,
  }) async {
    try {
      final queryBuilder = QueryBuilder()
          .equals('CodEmpresa', codEmpresa)
          .equals('CodSepararEstoque', codSepararEstoque)
          .equals('CodCarrinho', codCarrinho);

      if (itemCarrinhoPercurso != null && itemCarrinhoPercurso.isNotEmpty) {
        queryBuilder.equals(
          'ItemCarrinhoPercurso',
          AppHelper.itemSequenceKey(itemCarrinhoPercurso),
        );
      }

      return await separacaoItemConsultaRepository.select(
        queryBuilder.allRows(),
      );
    } catch (e) {
      throw AppError.fromUnknown(e);
    }
  }

  Future<List<ExpedicaoCarrinhoPercursoEstagioConsultaModel>>
  carrinhosPercurso({int? codCarrinhoPercurso, String? item}) async {
    try {
      final queryBuilder = QueryBuilder()
          .equals('CodEmpresa', codEmpresa)
          .equals('Origem', ExpedicaoOrigemModel.separacao)
          .equals('CodOrigem', codSepararEstoque);

      if (codCarrinhoPercurso != null) {
        queryBuilder.equals('CodCarrinhoPercurso', codCarrinhoPercurso);
      }

      if (item != null && item.isNotEmpty) {
        queryBuilder.equals('Item', item);
      }

      return await carrinhoPercursoEstagioConsultaRepository.select(
        queryBuilder.allRows(
          orderField: 'CodCarrinhoPercurso',
          thenBy: ['Item'],
        ),
      );
    } catch (e) {
      throw AppError.fromUnknown(e);
    }
  }

  Future<List<ExpedicaSeparacaoItemConsultaModel>> leiturasAtivas() async {
    final itens = await itensSeparacao();
    final etapas = await EstagiosSeparacao.consultar(
      codEmpresa,
      codSepararEstoque,
    );
    return itens
        .where(
          (i) =>
              i.situacao != 'CA' &&
              etapas
                      .exigir(
                        i.codCarrinhoPercurso,
                        i.itemCarrinhoPercurso,
                        carrinho: i.codCarrinho,
                      )
                      .situacao !=
                  'CANCELADA',
        )
        .toList();
  }

  Future<List<ExpedicaSeparacaoItemConsultaModel>> validarTotaisDocumento({
    bool emEdicao = false,
  }) async {
    final pedido = await itensSaparar();
    if (pedido.isEmpty ||
        pedido.any((e) => emEdicao ? e.excedido : !e.isCompleto)) {
      throw AppError(
        'Confira as quantidades separadas e as faltas de estoque antes de finalizar.',
      );
    }
    // A leitura física não aponta para uma linha específica do pedido.
    // Compare físico e falta separadamente por produto e unidade.
    final saldos = <(int, String, String), BigInt>{};
    void somar(int produto, String unidade, String tipo, int quantidade) {
      final chave = (produto, unidade, tipo);
      saldos[chave] = (saldos[chave] ?? BigInt.zero) + BigInt.from(quantidade);
    }

    for (final linha in pedido) {
      somar(
        linha.codProduto,
        linha.codUnidadeMedida,
        'FN',
        linha.fisicoEscala4,
      );
      somar(linha.codProduto, linha.codUnidadeMedida, 'QE', linha.faltaEscala4);
    }
    final ativos = await leiturasAtivas();
    for (final item in ativos) {
      final quantidade = item.quantidadeEscala4;
      if ((!const {'FN', 'QE'}.contains(item.situacao) &&
              !(emEdicao && item.situacao == 'SP')) ||
          quantidade <= 0) {
        throw AppError('Há leituras pendentes ou inválidas na separação.');
      }
      somar(
        item.codProduto,
        item.codUnidadeMedida,
        item.situacao == 'SP' ? 'FN' : item.situacao,
        -quantidade,
      );
    }
    if ((!emEdicao && ativos.isEmpty) ||
        saldos.values.any((v) => v != BigInt.zero)) {
      throw AppError(
        '[50092] As leituras físicas ou as faltas divergem do documento. Atualize a separação.',
      );
    }
    return ativos;
  }

  Future<bool> cartIsValid(
    int codCarrinho, {
    int? codCarrinhoPercurso,
    String? itemCarrinhoPercurso,
  }) async {
    try {
      final itensSeparacaoList = await leiturasAtivas();
      final itensSeparados = itensSeparacaoList
          .where((el) => ExpedicaoItemSituacaoModel.isFisicoAtivo(el.situacao))
          .toList();

      final itensSeparadosCarrinho = itensSeparados.where((el) {
        final mesmoCarrinho = el.codCarrinho == codCarrinho;
        final mesmoPercurso =
            itemCarrinhoPercurso == null ||
            AppHelper.sameGridItem(
              el.itemCarrinhoPercurso,
              itemCarrinhoPercurso,
            );
        return mesmoCarrinho &&
            mesmoPercurso &&
            (codCarrinhoPercurso == null ||
                el.codCarrinhoPercurso == codCarrinhoPercurso);
      }).toList();

      if (itensSeparadosCarrinho.isEmpty) {
        return true;
      }

      final itensSapararList = await itensSaparar();

      return SeparacaoCarrinhoValidacao.quantidadeDentroDoPedido(
        separados: itensSeparados.map(_toQuantidadeItem),
        aSeparar: itensSapararList.map(_toQuantidadeItemASeparar),
        somenteItensDoCarrinho: itensSeparadosCarrinho.map(_toQuantidadeItem),
      );
    } catch (e) {
      throw AppError.fromUnknown(e);
    }
  }

  SeparacaoQuantidadeItem _toQuantidadeItem(
    ExpedicaSeparacaoItemConsultaModel item,
  ) {
    return (
      codProduto: item.codProduto,
      codUnidadeMedida: item.codUnidadeMedida,
      quantidadeEscala4: item.quantidadeEscala4,
    );
  }

  SeparacaoQuantidadeItem _toQuantidadeItemASeparar(
    ExpedicaoSepararItemConsultaModel item,
  ) {
    return (
      codProduto: item.codProduto,
      codUnidadeMedida: item.codUnidadeMedida,
      quantidadeEscala4: item.demandaEscala4,
    );
  }

  Future<bool> existsOpenCart() async {
    try {
      final carrinhosPercursoList = await carrinhosPercurso();
      const situacoesAbertas = {
        ExpedicaoSituacaoModel.separando,
        ExpedicaoSituacaoModel.emAndamento,
        ExpedicaoSituacaoModel.emSeparacao,
      };

      return carrinhosPercursoList.any(
        (el) => situacoesAbertas.contains(el.situacao),
      );
    } catch (e) {
      throw AppError.fromUnknown(e);
    }
  }
}
