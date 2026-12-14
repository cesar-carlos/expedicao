import 'socket_mutation_action.dart';

import 'package:app_expedicao/src/model/expedicao_separar_model.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/model/expedicao_tipo_operacao_model.dart';
import 'package:app_expedicao/src/repository/expedicao_separar/separar_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_carrinho_percurso/carrinho_percurso_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_tipo_operacao/tipo_operacao_repository.dart';
import 'package:app_expedicao/src/service/armazenar_separacao_adicionar_service.dart';
import 'package:app_expedicao/src/service/conferir_separacao_adicionar_service.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_consulta_model.dart';
import 'package:app_expedicao/src/model/expedicao_situacao_model.dart';
import 'package:app_expedicao/src/app/app_error.dart';

class SepararFinalizarService {
  final ExpedicaoSepararConsultaModel separarConsulta;
  final ExpedicaoCarrinhoPercursoModel carrinhoPercurso;
  final carrinhoPercursoRepository = CarrinhoPercursoRepository();
  final tipoOperacaoRepository = TipoOperacaoRepository();
  final separarRepository = SepararRepository();

  SepararFinalizarService({
    required this.separarConsulta,
    required this.carrinhoPercurso,
  });

  Future<String> execute() async {
    return runSocketMutation(() async {
      try {
        final separar = await _getSeparar(
          separarConsulta.codEmpresa,
          separarConsulta.codSepararEstoque,
        );

        if (separar.situacao != ExpedicaoSituacaoModel.separando ||
            carrinhoPercurso.codEmpresa != separar.codEmpresa ||
            carrinhoPercurso.codOrigem != separar.codSepararEstoque ||
            carrinhoPercurso.origem != 'SE' ||
            carrinhoPercurso.situacao != ExpedicaoSituacaoModel.emSeparacao) {
          throw AppError(
            'A separação ou o percurso mudou. Atualize o documento.',
          );
        }
        final newSeparar = separar.copyWith(
          situacao: ExpedicaoSituacaoModel.separado,
        );

        await separarRepository.update(newSeparar);
        // A trigger pode manter SEPARANDO ou fechar com falta.
        // Não sobrescrever a decisão do servidor com SEPARADO.
        final confirmado = await _getSeparar(
          separar.codEmpresa,
          separar.codSepararEstoque,
        );
        if (confirmado.situacao == ExpedicaoSituacaoModel.separado) {
          await carrinhoPercursoRepository.update(
            carrinhoPercurso.copyWith(
              situacao: ExpedicaoSituacaoModel.separado,
            ),
          );
        }
        return confirmado.situacao;
      } catch (e) {
        throw AppError.fromUnknown(e);
      }
    });
  }

  Future<ExpedicaoSepararModel> _getSeparar(
    int codEmpresa,
    int codSepararEstoque,
  ) async {
    try {
      final queryBuilder = QueryBuilder()
          .equals('CodEmpresa', codEmpresa)
          .equals('CodSepararEstoque', codSepararEstoque);

      final models = await separarRepository.select(queryBuilder);

      if (models.isEmpty) {
        throw AppError('Separar não encontrado');
      }

      return models.first;
    } catch (e) {
      if (e is AppError) rethrow;
      throw AppError.fromUnknown(e);
    }
  }

  Future<ExpedicaoTipoOperacaoModel> getTipoOperacao(
    int codEmpresa,
    int codTipoOperacaoExpedicao,
  ) async {
    try {
      final queryBuilder = QueryBuilder()
          .equals('CodEmpresa', codEmpresa)
          .equals('CodTipoOperacaoExpedicao', codTipoOperacaoExpedicao);

      final models = await tipoOperacaoRepository.select(queryBuilder);

      if (models.isEmpty) {
        throw AppError('Tipo de operação não encontrado');
      }

      return models.first;
    } catch (e) {
      if (e is AppError) rethrow;
      throw AppError.fromUnknown(e);
    }
  }

  Future<void> addConferir(ExpedicaoCarrinhoPercursoModel model) async {
    try {
      await ConferirSeparacaoAdicionarService(model).execute();
    } catch (e) {
      throw AppError.fromUnknown(e);
    }
  }

  Future<void> addArmazenar(ExpedicaoCarrinhoPercursoModel model) async {
    try {
      await ArmazenarSeparacaoAdicionarService(model).execute();
    } catch (e) {
      throw AppError.fromUnknown(e);
    }
  }
}
