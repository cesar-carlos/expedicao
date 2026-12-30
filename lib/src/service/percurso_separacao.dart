import 'dart:io';

import '../repository/expedicao_carrinho_percurso/recuperacao_carrinho_repository.dart';
import 'pendencia_recuperacao.dart';
import '../model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import '../app/app_socket_config.dart';
import '../repository/expedicao_carrinho_percurso/abertura_carrinho_repository.dart';
import '../repository/expedicao_carrinho_percurso/carrinho_percurso_estagio_repository.dart';
import '../model/expedicao_carrinho_model.dart';
import '../app/app_error.dart';
import '../model/expedicao_carrinho_percurso_model.dart';
import '../model/expedicao_carrinho_percurso_estagio_model.dart';
import '../model/expedicao_separar_model.dart';
import '../model/expedicao_situacao_model.dart';
import '../model/pagination/query_builder.dart';
import '../repository/expedicao_carrinho_percurso/carrinho_percurso_repository.dart';
import '../repository/expedicao_separar/separar_repository.dart';
import '../repository/expedicao_carrinhos/carrinho_repository.dart';
import 'carrinho_recovery_validation.dart';

class PercursoSeparacao {
  final int empresa;
  final int documento;
  const PercursoSeparacao(this.empresa, this.documento);

  Future<ExpedicaoSepararModel> cabecalho({bool iniciar = false}) async {
    final rows = await SepararRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', empresa)
          .equals('CodSepararEstoque', documento),
    );
    if (rows.length != 1 ||
        rows.single.codEmpresa != empresa ||
        rows.single.codSepararEstoque != documento ||
        (rows.single.situacao != ExpedicaoSituacaoModel.separando &&
            !(iniciar &&
                rows.single.situacao == ExpedicaoSituacaoModel.aguardando))) {
      throw AppError(
        'A separação não permite esta operação. Atualize o documento.',
      );
    }
    return rows.single;
  }

  Future<ExpedicaoCarrinhoPercursoModel?> aberto() async {
    final rows = await CarrinhoPercursoRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', empresa)
          .equals('Origem', 'SE')
          .equals('CodOrigem', documento)
          .equals('Situacao', ExpedicaoSituacaoModel.emSeparacao)
          .paginate(limit: 2),
    );
    if (rows.isEmpty) return null;
    if (rows.length != 1) {
      throw AppError(
        'Há mais de um percurso aberto para a separação. Confira os percursos antes de continuar.',
      );
    }
    final p = rows.single;
    if (p.codEmpresa != empresa ||
        p.origem != 'SE' ||
        p.codOrigem != documento ||
        p.codCarrinhoPercurso <= 0 ||
        p.situacao != ExpedicaoSituacaoModel.emSeparacao) {
      throw AppError('Percurso incompatível com a separação.');
    }
    return p;
  }

  Future<ExpedicaoCarrinhoPercursoModel> exigirAberto([int? codigo]) async {
    final p = await aberto();
    if (p == null || (codigo != null && p.codCarrinhoPercurso != codigo)) {
      throw AppError(
        '[50090] O percurso original não está aberto nesta separação. Atualize o documento.',
      );
    }
    return p;
  }

  Future<ExpedicaoCarrinhoModel> validarCarrinho(
    int codigo,
    Set<String> situacoes,
  ) async {
    final rows = await CarrinhoRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', empresa)
          .equals('CodCarrinho', codigo),
    );
    if (rows.length != 1 ||
        rows.single.codEmpresa != empresa ||
        rows.single.codCarrinho != codigo ||
        rows.single.ativo != 'S' ||
        !situacoes.contains(rows.single.situacao)) {
      throw AppError(
        '[50092] O cadastro do carrinho mudou. Confira a situação antes de continuar.',
      );
    }
    return rows.single;
  }

  Future<ExpedicaoCarrinhoPercursoEstagioModel> abrirCarrinho({
    required AppSocketConfig socket,
    required int carrinho,
    required int percurso,
    required int usuario,
    ExpedicaoCarrinhoPercursoEstagioModel? original,
    void Function()? antesDeEnviar,
    void Function()? aoConfirmar,
  }) async {
    await cabecalho();
    await exigirAberto(percurso);
    await validarCarrinho(
      carrinho,
      original == null ? const {'LIBERADO'} : const {'SEPARADO', 'LIBERADO'},
    );
    final recibo = await AberturaCarrinhoRepository(socket).executar(
      empresa: empresa,
      documento: documento,
      carrinho: carrinho,
      percurso: percurso,
      usuario: usuario,
      item: original?.item.padLeft(5, '0'),
      antesDeEnviar: antesDeEnviar,
    );
    aoConfirmar?.call();
    return _relerDestino(
      carrinho,
      recibo.percurso,
      recibo.item,
      usuario,
      original,
    );
  }

  Future<RecuperacaoPreparada> prepararRecuperacao({
    required RevisarRecuperacao revisar,
    Future<void> Function(TentativaRecuperacao)? solicitarSupervisao,
    required ConfirmarLeituraSupervisao confirmarLeitura,
    required AppSocketConfig socket,
    required int carrinho,
    required int usuario,
    ExpedicaoCarrinhoPercursoEstagioConsultaModel? destino,
    String? situacaoEsperada,
    Directory? diretorio,
  }) async {
    await socket.recovery.beforeMutation();
    final sessao = socket.sessionId;
    final servidor = socket.servidor;
    final doc = await cabecalho(iniciar: destino == null);
    if (situacaoEsperada != null && doc.situacao != situacaoEsperada) {
      throw AppError(
        '[50092] A situação da separação mudou. Confira o documento.',
      );
    }
    final percurso = doc.situacao == ExpedicaoSituacaoModel.aguardando
        ? null
        : (await exigirAberto(destino?.codCarrinhoPercurso))
              .codCarrinhoPercurso;
    await validarCarrinho(
      carrinho,
      destino == null ? const {'LIBERADO'} : const {'EM SEPARACAO'},
    );
    final usos = await CarrinhoPercursoEstagioRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', empresa)
          .equals('CodCarrinho', carrinho)
          .withAllRows(orderField: 'CodCarrinhoPercurso', thenBy: ['Item']),
    );
    final posicao = destino == null ? 1 : 2;
    CarrinhoRecoveryValidation.ordenarHistorico(usos, usosRelevantes: posicao);
    if (usos.length < posicao ||
        usos.any((e) => e.codEmpresa != empresa || e.codCarrinho != carrinho)) {
      throw AppError(
        'Histórico insuficiente ou inválido para recuperar o carrinho.',
      );
    }
    final origem = usos[usos.length - posicao];
    if (origem.origem != 'SE' ||
        origem.codOrigem <= 0 ||
        origem.situacao != 'CANCELADA') {
      throw AppError(
        'O uso ${destino == null ? "mais recente" : "anterior"} do carrinho $carrinho precisa ser um estágio de separação cancelado. Encontrado ${origem.origem} ${origem.codOrigem} em ${origem.situacao}.',
      );
    }
    final atual = destino == null ? null : usos.last;
    if (destino != null &&
        (destino.codEmpresa != empresa ||
            destino.codOrigem != documento ||
            destino.codCarrinho != carrinho ||
            destino.origem != 'SE' ||
            destino.situacao != 'SEPARANDO' ||
            atual!.codCarrinhoPercurso != percurso ||
            atual.item.padLeft(5, '0') != destino.item.padLeft(5, '0') ||
            atual.codPercursoEstagio != destino.codPercursoEstagio ||
            atual.codUsuarioInicio != destino.codUsuarioInicio ||
            atual.origem != 'SE' ||
            atual.codOrigem != documento ||
            atual.situacao != 'SEPARANDO')) {
      throw AppError(
        '[50092] O destino da recuperação mudou. Confira o carrinho.',
      );
    }
    final previa = await PreviaRecuperacao.consultar(
      socket,
      empresa: empresa,
      documento: documento,
      carrinho: carrinho,
      usuario: usuario,
      percurso: percurso,
      item: atual?.item.padLeft(5, '0'),
      documentoOrigem: origem.codOrigem,
      percursoOrigem: origem.codCarrinhoPercurso,
      itemOrigem: origem.item.padLeft(5, '0'),
    );
    if (socket.sessionId != sessao ||
        servidor != socket.servidor ||
        socket.recovery.blocksMutation) {
      throw AppError(
        'A conexão ou a separação mudou. Consulte novamente o carrinho.',
      );
    }
    return RecuperacaoPreparada._(previa, (antesDeEnviar, atualizar) async {
      final registro = PendenciaRecuperacao(
        socket,
        empresa,
        documento,
        usuario,
        revisar: revisar,
        solicitarSupervisao: solicitarSupervisao,
        confirmarLeitura: confirmarLeitura,
        diretorio: diretorio,
      );
      return registro.executar(previa, antesDeEnviar, (recibo) async {
        final etapa = await _relerDestino(
          carrinho,
          recibo.percurso,
          recibo.item,
          usuario,
          atual,
        );
        await atualizar(etapa);
      });
    });
  }

  Future<ExpedicaoCarrinhoPercursoEstagioModel> _relerDestino(
    int carrinho,
    int percurso,
    String item,
    int usuario,
    ExpedicaoCarrinhoPercursoEstagioModel? original,
  ) async {
    final etapas = await CarrinhoPercursoEstagioRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', empresa)
          .equals('CodCarrinhoPercurso', percurso)
          .equals('Item', item),
    );
    if (etapas.length != 1 ||
        etapas.single.codCarrinho != carrinho ||
        etapas.single.codCarrinhoPercurso != percurso ||
        etapas.single.item.padLeft(5, '0') != item ||
        etapas.single.codPercursoEstagio <= 0 ||
        etapas.single.codUsuarioInicio !=
            (original?.codUsuarioInicio ?? usuario) ||
        (original != null &&
            etapas.single.codPercursoEstagio != original.codPercursoEstagio)) {
      throw AppError(
        '[50092] O estágio relido diverge da abertura confirmada.',
      );
    }
    await validarEstagio(etapas.single);
    return etapas.single;
  }

  Future<void> validarEstagio(
    ExpedicaoCarrinhoPercursoEstagioModel etapa,
  ) async {
    if (etapa.codEmpresa != empresa ||
        (int.tryParse(etapa.item) ?? 0) <= 0 ||
        etapa.codOrigem != documento ||
        etapa.origem != 'SE' ||
        etapa.situacao != 'SEPARANDO') {
      throw AppError('Estágio incompatível com a separação em andamento.');
    }
    await CarrinhoRecoveryValidation.assertLatestStage(
      etapa,
      situacao: 'SEPARANDO',
    );
    await validarCarrinho(etapa.codCarrinho, const {'EM SEPARACAO', 'EM USO'});
    await cabecalho();
    await exigirAberto(etapa.codCarrinhoPercurso);
  }
}

typedef AtualizarRecuperacao = Future<void> Function(
  ExpedicaoCarrinhoPercursoEstagioModel etapa,
);

class RecuperacaoPreparada {
  final PreviaRecuperacao previa;
  final Future<bool> Function(void Function(), AtualizarRecuperacao) _executar;
  RecuperacaoPreparada._(this.previa, this._executar);

  Future<bool> confirmar({
    required void Function() antesDeEnviar,
    required AtualizarRecuperacao atualizar,
  }) => _executar(antesDeEnviar, atualizar);
}
