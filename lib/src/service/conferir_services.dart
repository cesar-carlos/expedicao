import 'socket_mutation_action.dart';

import 'package:app_expedicao/src/repository/expedicao_conferir_item/conferir_item_repository.dart';

import 'package:app_expedicao/src/model/expedicao_situacao_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_model.dart';
import 'package:app_expedicao/src/repository/expedicao_carrinho_percurso/carrinho_percurso_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_estagio/expedicao_estagio_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_conferir/conferir_repository.dart';
import 'package:app_expedicao/src/service/expedicao_percurso_adicionar_service.dart';
import 'package:app_expedicao/src/model/expedicao_conferir_model.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/model/expedicao_origem_model.dart';
import 'package:app_expedicao/src/app/app_error.dart';

class ConferirServices {
  final repositoryConferir = ConferirRepository();
  final repositoryEstagio = ExpedicaoEstagioRepository();
  final origem = ExpedicaoOrigemModel.conferencia;
  final ExpedicaoConferirModel conferir;

  ConferirServices(this.conferir);

  Future<void> iniciar({int? percursoEsperado}) async {
    return runSocketMutation(() async {
      try {
        final newConferir = conferir.copyWith(
          situacao: ExpedicaoSituacaoModel.emConverencia,
        );

        final atual = await percursoUnico(esperado: percursoEsperado);
        final destino = atual == null
            ? await _iniciarPercurso()
            : await _atualizarPercurso(atual);
        final confirmado = await percursoUnico(
          esperado: destino.codCarrinhoPercurso,
        );
        if (confirmado?.situacao != ExpedicaoSituacaoModel.emConverencia) {
          throw AppError(
            'O percurso não está em conferência. Confira a situação.',
          );
        }
        await repositoryConferir.update(newConferir);
      } catch (e) {
        throw AppError.fromUnknown(e);
      }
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

  Future<ExpedicaoCarrinhoPercursoModel> _iniciarPercurso() =>
      ExpedicaoPercursoAdicionarService(
        codEmpresa: conferir.codEmpresa,
        origem: origem,
        codOrigem: conferir.codConferir,
        situacao: ExpedicaoSituacaoModel.emConverencia,
      ).execute();

  Future<ExpedicaoCarrinhoPercursoModel> _atualizarPercurso(
    ExpedicaoCarrinhoPercursoModel atual,
  ) async {
    if (conferir.origem == ExpedicaoOrigemModel.separacao &&
        !const {
          ExpedicaoSituacaoModel.separado,
          ExpedicaoSituacaoModel.separadoParcial,
          ExpedicaoSituacaoModel.emPausa,
          ExpedicaoSituacaoModel.emConverencia,
        }.contains(atual.situacao)) {
      throw AppError(
        'O percurso da separação não permite iniciar a conferência.',
      );
    }
    final resposta = await CarrinhoPercursoRepository().update(
      atual.copyWith(situacao: ExpedicaoSituacaoModel.emConverencia),
    );
    if (resposta.length != 1 ||
        resposta.single.codEmpresa != atual.codEmpresa ||
        resposta.single.codCarrinhoPercurso != atual.codCarrinhoPercurso ||
        resposta.single.origem != atual.origem ||
        resposta.single.codOrigem != atual.codOrigem ||
        resposta.single.situacao != ExpedicaoSituacaoModel.emConverencia) {
      throw AppError('Não foi possível confirmar a atualização do percurso.');
    }
    return resposta.single;
  }
}
