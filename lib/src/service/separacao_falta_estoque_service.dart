import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_helper.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_correcao_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_correcao_model.dart';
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
  String? _correcaoEmTransito;
  _CorrecaoFaltaConteudo? _conteudoCorrecaoEmTransito;

  QueryBuilder _whereContexto({
    required int codEmpresa,
    required int codSepararEstoque,
    required String item,
    required int codUsuario,
    int? codSetorEstoque,
  }) {
    return QueryBuilder()
        .equals('CodEmpresa', codEmpresa)
        .equals('CodSepararEstoque', codSepararEstoque)
        .equals('Item', AppHelper.itemSequenceKey(item))
        .equals('CodUsuario', codUsuario)
        .equals(
          'CodSetorEstoqueUsuario',
          AppHelper.setorEstoqueUsuario(codSetorEstoque),
        );
  }

  Future<ExpedicaoSeparacaoFaltaContextoModel> consultar({
    required int codEmpresa,
    required int codSepararEstoque,
    required String item,
    required int codUsuario,
    int? codSetorEstoque,
  }) async {
    final contexto = await _repository.consultar(
      _whereContexto(
        codEmpresa: codEmpresa,
        codSepararEstoque: codSepararEstoque,
        item: item,
        codUsuario: codUsuario,
        codSetorEstoque: codSetorEstoque,
      ),
    );
    if (contexto.codEmpresa != codEmpresa ||
        contexto.codSepararEstoque != codSepararEstoque ||
        !AppHelper.sameGridItem(contexto.item, item) ||
        contexto.revisao.trim().isEmpty) {
      throw AppError(
        '[INVALID_PAYLOAD] Contexto da falta não corresponde à linha pedida.',
      );
    }
    return contexto;
  }

  void _validarResposta(
    ExpedicaoSeparacaoFaltaRegistroResultadoModel resposta, {
    required int empresa,
    required int documento,
    required String item,
    required String operacao,
    required String total,
    String? ocorrencia,
  }) {
    if (resposta.codEmpresa != empresa ||
        resposta.codSepararEstoque != documento ||
        !AppHelper.sameGridItem(resposta.item, item) ||
        resposta.operacao.toLowerCase() != operacao.toLowerCase() ||
        resposta.ocorrencia.trim().isEmpty ||
        (ocorrencia != null &&
            resposta.ocorrencia.toLowerCase() != ocorrencia.toLowerCase()) ||
        FaltaEstoqueQuantidade.paraContrato(resposta.falta) != total) {
      throw AppError(
        '[INVALID_PAYLOAD] Resposta divergente. Releia o documento antes de repetir a operação.',
      );
    }
  }

  Future<ExpedicaoSeparacaoFaltaCorrecaoContextoModel> consultarCorrecao({
    required int codEmpresa,
    required int codSepararEstoque,
    required String item,
    required int codUsuario,
    int? codSetorEstoque,
  }) async {
    final contexto = await _repository.consultarCorrecao(
      _whereContexto(
        codEmpresa: codEmpresa,
        codSepararEstoque: codSepararEstoque,
        item: item,
        codUsuario: codUsuario,
        codSetorEstoque: codSetorEstoque,
      ),
    );
    if (!contexto.pronta) {
      throw AppError(
        '[INVALID_PAYLOAD] Contexto da correção incompleto ou sem vínculo da QE.',
      );
    }
    if (!contexto.correspondeA(
      codEmpresa: codEmpresa,
      codSepararEstoque: codSepararEstoque,
      item: item,
    )) {
      throw AppError(
        '[INVALID_PAYLOAD] Contexto da correção não corresponde à linha pedida.',
      );
    }
    return contexto;
  }

  /// Retry de timeout reusa o mesmo UUID. `[50092]` (revisão mudou) exige
  /// nova decisão — UUID novo na próxima confirmação.
  Future<ExpedicaoSeparacaoFaltaRegistroResultadoModel> registrar({
    required ExpedicaoSeparacaoFaltaContextoModel contexto,
    required String totalDisplay,
    required String motivo,
    required int codUsuario,
    required int codCarrinho,
    required int codCarrinhoPercurso,
    required String itemCarrinhoPercurso,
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
      throw AppError('[50090] Linha já possui ocorrência.');
    }

    final itemEstagio = AppHelper.itemSequenceKey(itemCarrinhoPercurso);
    if (codCarrinho <= 0 ||
        codCarrinhoPercurso <= 0 ||
        itemEstagio == AppHelper.itemSequenceKey(0)) {
      throw AppError(
        '[INVALID_PAYLOAD] Informe o carrinho e o estágio da quebra.',
      );
    }

    final conteudo = _RegistroFaltaConteudo(
      item: AppHelper.itemSequenceKey(contexto.item),
      total: total,
      motivo: motivoLimpo,
      revisaoEsperada: contexto.revisao,
      codUsuario: codUsuario,
      codSetorEstoqueUsuario: AppHelper.setorEstoqueUsuario(codSetorEstoque),
      codCarrinho: codCarrinho,
      codCarrinhoPercurso: codCarrinhoPercurso,
      itemCarrinhoPercurso: itemEstagio,
    );
    final operacao =
        _operacaoEmTransito != null && _conteudoEmTransito == conteudo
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
          codCarrinho: conteudo.codCarrinho,
          codCarrinhoPercurso: conteudo.codCarrinhoPercurso,
          itemCarrinhoPercurso: conteudo.itemCarrinhoPercurso,
          operacao: operacao,
          total: conteudo.total,
          revisaoEsperada: conteudo.revisaoEsperada,
          motivo: conteudo.motivo,
          codUsuario: conteudo.codUsuario,
          codSetorEstoqueUsuario: conteudo.codSetorEstoqueUsuario,
          sessionId: _sessaoOperador(),
        ),
      );
      _validarResposta(
        resultado,
        empresa: contexto.codEmpresa,
        documento: contexto.codSepararEstoque,
        item: conteudo.item,
        operacao: operacao,
        total: conteudo.total,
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

  /// Retry de timeout reusa o mesmo UUID. `[50092]` (revisão/vínculo) exige
  /// nova decisão — UUID novo na próxima confirmação. Destino da QE vem do
  /// contexto, não do carrinho aberto na tela.
  Future<ExpedicaoSeparacaoFaltaRegistroResultadoModel> corrigir({
    required ExpedicaoSeparacaoFaltaCorrecaoContextoModel contexto,
    required String totalDisplay,
    required String motivo,
    required int codUsuario,
    int? codSetorEstoque,
  }) async {
    if (!contexto.pronta) {
      throw AppError(
        '[INVALID_PAYLOAD] Contexto da correção incompleto ou sem vínculo da QE.',
      );
    }

    final motivoLimpo = motivo.trim();
    if (motivoLimpo.isEmpty || motivoLimpo.length > 1000) {
      throw AppError(
        '[INVALID_PAYLOAD] Informe o motivo (1 a 1000 caracteres).',
      );
    }

    final total = FaltaEstoqueQuantidade.paraContrato(totalDisplay);
    if (FaltaEstoqueQuantidade.zero(total)) {
      throw AppError(
        '[INVALID_PAYLOAD] Quantidade zero cancela pela lixeira, não pela correção.',
      );
    }
    if (!FaltaEstoqueQuantidade.positiva(total)) {
      throw AppError('[INVALID_PAYLOAD] Informe o novo total da falta.');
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

    final conteudo = _CorrecaoFaltaConteudo(
      item: AppHelper.itemSequenceKey(contexto.item),
      ocorrencia: contexto.ocorrencia,
      itemMarca: contexto.itemMarca,
      total: total,
      motivo: motivoLimpo,
      revisaoEsperada: contexto.revisao,
      codUsuario: codUsuario,
      codSetorEstoqueUsuario: AppHelper.setorEstoqueUsuario(codSetorEstoque),
      codCarrinho: contexto.codCarrinho,
      codCarrinhoPercurso: contexto.codCarrinhoPercurso,
      itemCarrinhoPercurso: contexto.itemCarrinhoPercurso,
    );
    final operacao =
        _correcaoEmTransito != null && _conteudoCorrecaoEmTransito == conteudo
        ? _correcaoEmTransito!
        : _novaOperacao();
    _correcaoEmTransito = operacao;
    _conteudoCorrecaoEmTransito = conteudo;

    try {
      final resultado = await _repository.corrigir(
        ExpedicaoSeparacaoFaltaCorrecaoModel(
          codEmpresa: contexto.codEmpresa,
          codSepararEstoque: contexto.codSepararEstoque,
          item: conteudo.item,
          ocorrencia: conteudo.ocorrencia,
          itemMarca: conteudo.itemMarca,
          codCarrinho: conteudo.codCarrinho,
          codCarrinhoPercurso: conteudo.codCarrinhoPercurso,
          itemCarrinhoPercurso: conteudo.itemCarrinhoPercurso,
          operacao: operacao,
          total: conteudo.total,
          revisaoEsperada: conteudo.revisaoEsperada,
          motivo: conteudo.motivo,
          codUsuario: conteudo.codUsuario,
          codSetorEstoqueUsuario: conteudo.codSetorEstoqueUsuario,
          sessionId: _sessaoOperador(),
        ),
      );
      _validarResposta(
        resultado,
        empresa: contexto.codEmpresa,
        documento: contexto.codSepararEstoque,
        item: conteudo.item,
        operacao: operacao,
        total: conteudo.total,
        ocorrencia: conteudo.ocorrencia,
      );
      _correcaoEmTransito = null;
      _conteudoCorrecaoEmTransito = null;
      return resultado;
    } catch (e) {
      final error = AppError.fromUnknown(e);
      if (error.identifier == '50092') {
        _correcaoEmTransito = null;
        _conteudoCorrecaoEmTransito = null;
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
    required this.codCarrinho,
    required this.codCarrinhoPercurso,
    required this.itemCarrinhoPercurso,
  });

  final String item;
  final String total;
  final String motivo;
  final String revisaoEsperada;
  final int codUsuario;
  final int codSetorEstoqueUsuario;
  final int codCarrinho;
  final int codCarrinhoPercurso;
  final String itemCarrinhoPercurso;

  @override
  bool operator ==(Object other) {
    return other is _RegistroFaltaConteudo &&
        other.item == item &&
        other.total == total &&
        other.motivo == motivo &&
        other.revisaoEsperada == revisaoEsperada &&
        other.codUsuario == codUsuario &&
        other.codSetorEstoqueUsuario == codSetorEstoqueUsuario &&
        other.codCarrinho == codCarrinho &&
        other.codCarrinhoPercurso == codCarrinhoPercurso &&
        other.itemCarrinhoPercurso == itemCarrinhoPercurso;
  }

  @override
  int get hashCode => Object.hash(
    item,
    total,
    motivo,
    revisaoEsperada,
    codUsuario,
    codSetorEstoqueUsuario,
    codCarrinho,
    codCarrinhoPercurso,
    itemCarrinhoPercurso,
  );
}

class _CorrecaoFaltaConteudo {
  const _CorrecaoFaltaConteudo({
    required this.item,
    required this.ocorrencia,
    required this.itemMarca,
    required this.total,
    required this.motivo,
    required this.revisaoEsperada,
    required this.codUsuario,
    required this.codSetorEstoqueUsuario,
    required this.codCarrinho,
    required this.codCarrinhoPercurso,
    required this.itemCarrinhoPercurso,
  });

  final String item;
  final String ocorrencia;
  final String itemMarca;
  final String total;
  final String motivo;
  final String revisaoEsperada;
  final int codUsuario;
  final int codSetorEstoqueUsuario;
  final int codCarrinho;
  final int codCarrinhoPercurso;
  final String itemCarrinhoPercurso;

  @override
  bool operator ==(Object other) {
    return other is _CorrecaoFaltaConteudo &&
        other.item == item &&
        other.ocorrencia == ocorrencia &&
        other.itemMarca == itemMarca &&
        other.total == total &&
        other.motivo == motivo &&
        other.revisaoEsperada == revisaoEsperada &&
        other.codUsuario == codUsuario &&
        other.codSetorEstoqueUsuario == codSetorEstoqueUsuario &&
        other.codCarrinho == codCarrinho &&
        other.codCarrinhoPercurso == codCarrinhoPercurso &&
        other.itemCarrinhoPercurso == itemCarrinhoPercurso;
  }

  @override
  int get hashCode => Object.hash(
    item,
    ocorrencia,
    itemMarca,
    total,
    motivo,
    revisaoEsperada,
    codUsuario,
    codSetorEstoqueUsuario,
    codCarrinho,
    codCarrinhoPercurso,
    itemCarrinhoPercurso,
  );
}
