import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_helper.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_registro_model.dart';
import 'package:app_expedicao/src/model/falta_estoque_quantidade.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/repository/expedicao_separacao_falta/separacao_falta_repository.dart';

class SeparacaoFaltaEstoqueService {
  SeparacaoFaltaEstoqueService({
    SeparacaoFaltaRepository? repository,
    String Function()? novaOperacao,
    String Function()? sessaoOperador,
  }) : _repository = repository ?? SeparacaoFaltaRepository(),
       _novaOperacao = novaOperacao ?? (() => const Uuid().v4()),
       _sessaoOperador =
           sessaoOperador ??
           (() => Get.find<AppSocketConfig>().sessionId ?? '');

  final SeparacaoFaltaRepository _repository;
  final String Function() _novaOperacao;
  final String Function() _sessaoOperador;

  String? _operacaoEmTransito;
  _RegistroFaltaConteudo? _conteudoEmTransito;

  Future<ExpedicaoSeparacaoFaltaContextoModel> consultar({
    required int codEmpresa,
    required int codSepararEstoque,
    required String item,
    required int codUsuario,
    int? codSetorEstoque,
  }) {
    final queryBuilder = QueryBuilder()
        .equals('CodEmpresa', codEmpresa)
        .equals('CodSepararEstoque', codSepararEstoque)
        .equals('Item', AppHelper.itemSequenceKey(item))
        .equals('CodUsuario', codUsuario)
        .equals(
          'CodSetorEstoqueUsuario',
          AppHelper.setorEstoqueUsuario(codSetorEstoque),
        );

    return _repository.consultar(queryBuilder);
  }

  /// Retry de timeout reusa o mesmo UUID. `[50092]` (revisão mudou) exige
  /// nova decisão — UUID novo na próxima confirmação.
  Future<ExpedicaoSeparacaoFaltaRegistroResultadoModel> registrar({
    required ExpedicaoSeparacaoFaltaContextoModel contexto,
    required String totalDisplay,
    required String motivo,
    required int codUsuario,
    int? codSetorEstoque,
  }) async {
    final motivoLimpo = motivo.trim();
    if (motivoLimpo.isEmpty || motivoLimpo.length > 1000) {
      throw AppError(
        '[INVALID_PAYLOAD] Informe o motivo (1 a 1000 caracteres).',
      );
    }

    final total = FaltaEstoqueQuantidade.paraContrato(totalDisplay);
    if (!FaltaEstoqueQuantidade.positiva(total)) {
      throw AppError(
        '[INVALID_PAYLOAD] Informe o total não encontrado da linha.',
      );
    }

    if (!FaltaEstoqueQuantidade.cabeNaLinha(
      demanda: contexto.demanda,
      fisico: contexto.fisico,
      falta: total,
    )) {
      throw AppError(
        '[50091] ${FaltaEstoqueQuantidade.motivoExcesso(demanda: contexto.demanda, fisico: contexto.fisico)}',
      );
    }

    final faltaAtual = FaltaEstoqueQuantidade.paraContrato(contexto.falta);
    if (FaltaEstoqueQuantidade.positiva(faltaAtual)) {
      throw AppError('[50090] Esta linha já tem falta registrada.');
    }

    final conteudo = _RegistroFaltaConteudo(
      item: AppHelper.itemSequenceKey(contexto.item),
      total: total,
      motivo: motivoLimpo,
      revisaoEsperada: contexto.revisao,
      codUsuario: codUsuario,
      codSetorEstoqueUsuario: AppHelper.setorEstoqueUsuario(codSetorEstoque),
    );
    final operacao = _operacaoEmTransito != null &&
            _conteudoEmTransito == conteudo
        ? _operacaoEmTransito!
        : _novaOperacao();
    _operacaoEmTransito = operacao;
    _conteudoEmTransito = conteudo;

    try {
      final resultado = await _repository.registrar(
        ExpedicaoSeparacaoFaltaRegistroModel(
          codEmpresa: contexto.codEmpresa,
          codSepararEstoque: contexto.codSepararEstoque,
          item: conteudo.item,
          operacao: operacao,
          total: conteudo.total,
          revisaoEsperada: conteudo.revisaoEsperada,
          motivo: conteudo.motivo,
          codUsuario: conteudo.codUsuario,
          codSetorEstoqueUsuario: conteudo.codSetorEstoqueUsuario,
          sessionId: _sessaoOperador(),
        ),
      );
      _operacaoEmTransito = null;
      _conteudoEmTransito = null;
      return resultado;
    } catch (e) {
      final error = AppError.fromUnknown(e);
      if (error.identifier == '50092') {
        _operacaoEmTransito = null;
        _conteudoEmTransito = null;
      }
      throw error;
    }
  }
}

class _RegistroFaltaConteudo {
  const _RegistroFaltaConteudo({
    required this.item,
    required this.total,
    required this.motivo,
    required this.revisaoEsperada,
    required this.codUsuario,
    required this.codSetorEstoqueUsuario,
  });

  final String item;
  final String total;
  final String motivo;
  final String revisaoEsperada;
  final int codUsuario;
  final int codSetorEstoqueUsuario;

  @override
  bool operator ==(Object other) {
    return other is _RegistroFaltaConteudo &&
        other.item == item &&
        other.total == total &&
        other.motivo == motivo &&
        other.revisaoEsperada == revisaoEsperada &&
        other.codUsuario == codUsuario &&
        other.codSetorEstoqueUsuario == codSetorEstoqueUsuario;
  }

  @override
  int get hashCode => Object.hash(
    item,
    total,
    motivo,
    revisaoEsperada,
    codUsuario,
    codSetorEstoqueUsuario,
  );
}
