import 'package:get/get.dart';

import '../app/app_socket_config.dart';
import '../app/app_helper.dart';
import '../model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import '../repository/expedicao_carrinho_percurso/abertura_carrinho_repository.dart';
import 'conferir_consultas_services.dart';
import 'socket_mutation_action.dart';

import 'package:app_expedicao/src/repository/expedicao_conferir_item/conferir_item_repository.dart';

import 'package:app_expedicao/src/model/expedicao_situacao_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_model.dart';
import 'package:app_expedicao/src/repository/expedicao_carrinho_percurso/carrinho_percurso_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_conferir/conferir_repository.dart';
import 'package:app_expedicao/src/model/expedicao_conferir_model.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/model/expedicao_origem_model.dart';
import 'package:app_expedicao/src/app/app_error.dart';

class ConferirServices {
  final origem = ExpedicaoOrigemModel.conferencia;
  final ExpedicaoConferirModel conferir;

  ConferirServices(this.conferir);

  Future<ExpedicaoCarrinhoPercursoEstagioConsultaModel> abrirCarrinho({
    required int percursoEsperado,
    required int carrinho,
    required int usuario,
    required Future<void> Function() atualizarTelas,
    required bool Function() telaAtiva,
  }) async {
    final socket = Get.find<AppSocketConfig>();
    final consultas = ConferirConsultaServices(
      codEmpresa: conferir.codEmpresa,
      codConferir: conferir.codConferir,
    );
    void verificarTela() {
      if (!telaAtiva()) throw AppError('A conferência foi fechada.');
    }

    Future<void> validar({required bool aberto}) async {
      final doc = await consultas.conferir();
      if (doc == null ||
          doc.codEmpresa != conferir.codEmpresa ||
          doc.codConferir != conferir.codConferir ||
          doc.origem != ExpedicaoOrigemModel.separacao ||
          doc.origem != conferir.origem ||
          doc.codOrigem != conferir.codOrigem ||
          doc.codCarrinhoPercurso != percursoEsperado ||
          !(doc.situacao == ExpedicaoSituacaoModel.emConverencia ||
              (!aberto &&
                  (doc.situacao == ExpedicaoSituacaoModel.aguardando ||
                      doc.situacao == ExpedicaoSituacaoModel.emPausa)))) {
        throw AppError('Documento incompatível com a abertura da conferência.');
      }
      final atual = await percursoUnico(esperado: percursoEsperado);
      if (atual == null ||
          (doc.situacao == ExpedicaoSituacaoModel.emConverencia
              ? atual.situacao != ExpedicaoSituacaoModel.emConverencia
              : !const {
                  ExpedicaoSituacaoModel.separado,
                  ExpedicaoSituacaoModel.separadoParcial,
                  ExpedicaoSituacaoModel.emPausa,
                  ExpedicaoSituacaoModel.emConverencia,
                }.contains(atual.situacao))) {
        throw AppError('O percurso não permite abrir a conferência.');
      }
      verificarTela();
    }

    return runSocketMutation(() async {
      await validar(aberto: false);
      final recibo = await AberturaCarrinhoRepository(socket).executar(
        empresa: conferir.codEmpresa,
        documento: conferir.codConferir,
        carrinho: carrinho,
        percurso: percursoEsperado,
        usuario: usuario,
        conferencia: true,
        antesDeEnviar: verificarTela,
      );
      await validar(aberto: true);
      final etapas = await consultas.carrinhosPercurso(
        codCarrinhoPercurso: percursoEsperado,
        item: recibo.item,
      );
      final etapa = etapas.singleOrNull;
      if (etapa == null ||
          etapa.codEmpresa != conferir.codEmpresa ||
          etapa.origem != ExpedicaoOrigemModel.conferencia ||
          etapa.codOrigem != conferir.codConferir ||
          etapa.codCarrinho != carrinho ||
          etapa.codCarrinhoPercurso != percursoEsperado ||
          etapa.codPercursoEstagio <= 0 ||
          !AppHelper.sameGridItem(etapa.item, recibo.item) ||
          etapa.codUsuarioInicio != usuario ||
          etapa.situacao != ExpedicaoSituacaoModel.conferindo) {
        throw AppError(
          'Não foi possível confirmar o estágio aberto na conferência.',
        );
      }
      verificarTela();
      await atualizarTelas();
      verificarTela();
      return etapa;
    });
  }

  Future<void> pausa() async {
    throw UnimplementedError('Funcionalidade de pausa ainda não implementada');
  }

  Future<void> retomar() async {
    throw UnimplementedError(
      'Funcionalidade de retomada ainda não implementada',
    );
  }

  Future<void> finalizar() async {
    throw UnimplementedError(
      'Funcionalidade de finalização ainda não implementada',
    );
  }

  static Future<void> atualizar(ExpedicaoConferirModel conferir) async {
    try {
      await ConferirRepository().update(conferir);
    } catch (e) {
      throw AppError.fromUnknown(e);
    }
  }

  Future<ExpedicaoCarrinhoPercursoModel?> percursoUnico({int? esperado}) async {
    final repo = CarrinhoPercursoRepository();
    final candidatos = <ExpedicaoCarrinhoPercursoModel>[];
    final herdado = conferir.origem == ExpedicaoOrigemModel.separacao;
    if (herdado &&
        (conferir.codEmpresa <= 0 ||
            conferir.codOrigem <= 0 ||
            conferir.codConferir <= 0 ||
            (esperado != null && esperado <= 0))) {
      throw AppError('Vínculo inválido entre conferência e separação.');
    }
    // Um cabeçalho CO concorrente também torna o vínculo ambíguo.
    for (final (tipo, codigo) in {
      (conferir.origem, conferir.codOrigem),
      (origem, conferir.codConferir),
    }) {
      final encontrados = await repo.select(
        QueryBuilder()
            .equals('CodEmpresa', conferir.codEmpresa)
            .equals('Origem', tipo)
            .equals('CodOrigem', codigo)
            .notEquals('Situacao', ExpedicaoSituacaoModel.cancelada)
            .paginate(limit: 2),
      );
      for (final p in encontrados) {
        if (p.codEmpresa != conferir.codEmpresa ||
            p.origem != tipo ||
            p.codOrigem != codigo ||
            p.codCarrinhoPercurso <= 0 ||
            p.situacao == ExpedicaoSituacaoModel.cancelada) {
          throw AppError('Percurso incompatível com a conferência.');
        }
        candidatos.add(p);
      }
      if (candidatos.length > 1) {
        throw AppError(
          'Mais de um percurso não cancelado para a conferência. Confira os percursos antes de continuar.',
        );
      }
    }
    final atual = candidatos.singleOrNull;
    if (esperado != null &&
        esperado > 0 &&
        atual?.codCarrinhoPercurso != esperado) {
      throw AppError('O percurso original da conferência não foi confirmado.');
    }
    if (herdado) {
      if (atual == null || atual.origem != ExpedicaoOrigemModel.separacao) {
        throw AppError('Não foi encontrado o percurso original da separação.');
      }
      // A consulta do documento traz o percurso de apenas um item (TOP 1).
      final itens = await ConferirItemRepository().select(
        QueryBuilder()
            .equals('CodEmpresa', conferir.codEmpresa)
            .equals('CodConferir', conferir.codConferir)
            .allRows(),
      );
      if (itens.isEmpty ||
          itens.any(
            (i) =>
                i.codEmpresa != conferir.codEmpresa ||
                i.codConferir != conferir.codConferir ||
                i.codCarrinhoPercurso != atual.codCarrinhoPercurso,
          )) {
        throw AppError(
          'Os itens da conferência não confirmam um único percurso da separação.',
        );
      }
    }
    return atual;
  }
}
