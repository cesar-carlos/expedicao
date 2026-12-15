import 'package:get/get.dart';

import '../app/app_socket_config.dart';
import '../app/app_helper.dart';
import '../app/app_error.dart';
import '../model/processo_executavel_model.dart';
import '../model/expedicao_conferir_model.dart';
import '../model/pagination/query_builder.dart';
import '../repository/expedicao_carrinho_percurso_agrupamento/agrupamento_conferencia_repository.dart';
import '../repository/expedicao_carrinho_percurso_agrupamento/carrinho_percurso_agrupamento_consulta_repository.dart';
import '../repository/expedicao_carrinho_percurso_agrupamento/carrinho_percurso_agrupamento_repository.dart';
import '../repository/expedicao_carrinho_percurso/carrinho_percurso_estagio_repository.dart';
import '../repository/expedicao_carrinhos/carrinho_repository.dart';
import 'conferir_consultas_services.dart';
import 'conferir_services.dart';
import 'carrinho_recovery_validation.dart';

class CarrinhoPercursoEstagioAgruparService {
  final int codEmpresa;
  final int codCarrinhoPercurso;
  final _processo = Get.find<ProcessoExecutavelModel>();
  final _socket = Get.find<AppSocketConfig>();
  CarrinhoPercursoEstagioAgruparService({
    required this.codEmpresa,
    required this.codCarrinhoPercurso,
  });

  static Future<List<LinhaAgrupamento>> consulta([
    QueryBuilder? queryBuilder,
  ]) => CarrinhoPercursoAgrupamentoConsultaRepository().select(
    (queryBuilder ?? QueryBuilder()).withAllRows(
      orderField: 'ItemCarrinhoPercurso',
    ),
  );

  static final _item = AgrupamentoConferenciaRepository.item;
  static const abertos = {'EM CONFERENCIA', 'EM ANDAMENTO'};
  Never _divergencia() => throw AppError(
    '[50092] Carrinho, estágio ou vínculo mudou. Confira o agrupamento.',
  );

  void _identidade(LinhaAgrupamento row) {
    if (_processo.origem != 'CO' ||
        _processo.codEmpresa != codEmpresa ||
        _processo.codOrigem != row.codOrigem ||
        _processo.codUsuario <= 0 ||
        row.codEmpresa != codEmpresa ||
        row.codCarrinhoPercurso != codCarrinhoPercurso ||
        row.origem != 'CO' ||
        row.codCarrinho <= 0 ||
        row.codOrigem <= 0 ||
        codEmpresa <= 0 ||
        codCarrinhoPercurso <= 0) {
      _divergencia();
    }
    _item(row.itemCarrinhoPercurso);
  }

  QueryBuilder _filtro() => QueryBuilder()
      .equals('CodEmpresa', codEmpresa)
      .equals('CodCarrinhoPercurso', codCarrinhoPercurso)
      .equals('Origem', 'CO')
      .equals('CodOrigem', _processo.codOrigem);

  Future<LinhaAgrupamento?> carrinhoPercurso(String item) async {
    final rows = await consulta(
      _filtro().equals('ItemCarrinhoPercurso', _item(item)),
    );
    final row = rows.singleOrNull;
    if (row == null || _item(row.itemCarrinhoPercurso) != _item(item)) {
      return null;
    }
    _identidade(row);
    return row;
  }

  Future<bool> aberto() async {
    final doc = await ConferirConsultaServices(
      codEmpresa: codEmpresa,
      codConferir: _processo.codOrigem,
    ).conferir();
    if (doc == null ||
        doc.codEmpresa != codEmpresa ||
        doc.codConferir != _processo.codOrigem ||
        doc.origem != 'SE' ||
        doc.codCarrinhoPercurso != codCarrinhoPercurso) {
      _divergencia();
    }
    if (!abertos.contains(doc.situacao)) return false;
    final percurso = await ConferirServices(
      ExpedicaoConferirModel.fromConsulta(doc),
    ).percursoUnico(esperado: codCarrinhoPercurso);
    return percurso != null && abertos.contains(percurso.situacao);
  }

  Future<({LinhaAgrupamento destino, List<LinhaAgrupamento> linhas})> ler(
    LinhaAgrupamento destino,
  ) async {
    _identidade(destino);
    final rows = await consulta(_filtro().notEquals('Situacao', 'CANCELADA'));
    final itens = <String>{};
    final carros = <int>{};
    for (final row in rows) {
      _identidade(row);
      if (!itens.add(_item(row.itemCarrinhoPercurso)) ||
          !carros.add(row.codCarrinho) ||
          row.situacao == 'CANCELADA' ||
          !const {'S', 'N'}.contains(row.carrinhoAgrupador) ||
          row.codigoBarrasCarrinho.trim().isEmpty) {
        _divergencia();
      }
    }
    final atual = rows
        .where(
          (r) =>
              r.codCarrinho == destino.codCarrinho &&
              _item(r.itemCarrinhoPercurso) ==
                  _item(destino.itemCarrinhoPercurso),
        )
        .singleOrNull;
    if (atual == null ||
        (atual.situacao == 'CONFERIDO' &&
            (atual.codCarrinhoAgrupador != null ||
                atual.itemAgrupamento != null)) ||
        !AppHelper.sameBarCode(
          atual.codigoBarrasCarrinho,
          destino.codigoBarrasCarrinho,
        )) {
      _divergencia();
    }
    return (
      destino: atual,
      linhas: rows
          .where(
            (r) =>
                r.codCarrinho != destino.codCarrinho &&
                r.carrinhoAgrupador == 'N' &&
                (r.codCarrinhoAgrupador == null ||
                    r.codCarrinhoAgrupador == atual.codCarrinho) &&
                const {
                  'AGRUPADO',
                  'CONFERIDO',
                  'EMBALANDO',
                  'EM ENTREGA',
                }.contains(r.situacao),
          )
          .toList(),
    );
  }

  Future<void> _validarFisicos(
    List<LinhaAgrupamento> linhas, {
    Map<int, String>? cancelados,
  }) async {
    final etapas = await CarrinhoPercursoEstagioRepository().select(
      _filtro().allRows(),
    );
    final grupos = await CarrinhoPercursoAgrupamentoRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', codEmpresa)
          .equals('Origem', 'CO')
          .equals('CodCarrinhoPercurso', codCarrinhoPercurso)
          .allRows(),
    );
    CarrinhoRecoveryValidation.validateGroups(stages: etapas, groups: grupos);
    if (cancelados != null) {
      final porVinculo = {for (final g in grupos) _item(g.item): g};
      if (porVinculo.length != grupos.length) _divergencia();
      for (final row in linhas.skip(1)) {
        final grupo = porVinculo[cancelados[row.codCarrinho]];
        if (grupo == null ||
            grupo.situacao != 'CANCELADA' ||
            grupo.origem != 'CO' ||
            grupo.codEmpresa != codEmpresa ||
            grupo.codCarrinhoPercurso != codCarrinhoPercurso ||
            grupo.codCarrinhoAgrupador != linhas.first.codCarrinho ||
            _item(grupo.itemCarrinhoPercurso) !=
                _item(row.itemCarrinhoPercurso)) {
          _divergencia();
        }
      }
    }
    final porItem = {for (final e in etapas) _item(e.item): e};
    final ativos = grupos.where((g) => g.situacao != 'CANCELADA');
    final vinculos = {for (final g in ativos) _item(g.itemCarrinhoPercurso): g};
    final destinos = ativos.map((g) => g.codCarrinhoAgrupador).toSet();
    for (var inicio = 0; inicio < linhas.length; inicio += 200) {
      final lote = linhas.skip(inicio).take(200).toList();
      final ids = lote.map((r) => r.codCarrinho).toList();
      QueryBuilder filtro() => QueryBuilder()
          .equals('CodEmpresa', codEmpresa)
          .inList('CodCarrinho', ids);
      final historico = await CarrinhoPercursoEstagioRepository().select(
        filtro().allRows(orderField: 'CodCarrinhoPercurso', thenBy: ['Item']),
      );
      final ultimos = CarrinhoRecoveryValidation.latestStages(historico);
      final cadastros = await CarrinhoRepository().select(
        filtro().allRows(orderField: 'CodCarrinho'),
      );
      for (final row in lote) {
        final ultimo = ultimos[row.codCarrinho];
        final cadastro = cadastros
            .where((c) => c.codCarrinho == row.codCarrinho)
            .singleOrNull;
        final etapa = porItem[_item(row.itemCarrinhoPercurso)];
        final vinculo = vinculos[_item(row.itemCarrinhoPercurso)];
        if (ultimo == null ||
            etapa == null ||
            cadastro == null ||
            ultimo.codEmpresa != codEmpresa ||
            ultimo.codCarrinhoPercurso != codCarrinhoPercurso ||
            ultimo.origem != 'CO' ||
            ultimo.codOrigem != row.codOrigem ||
            !AppHelper.sameGridItem(ultimo.item, row.itemCarrinhoPercurso) ||
            ultimo.situacao != row.situacao ||
            etapa.situacao != row.situacao ||
            etapa.codEmpresa != codEmpresa ||
            etapa.codCarrinhoPercurso != codCarrinhoPercurso ||
            etapa.origem != 'CO' ||
            etapa.codPercursoEstagio <= 0 ||
            etapa.codUsuarioInicio <= 0 ||
            ultimo.codPercursoEstagio != etapa.codPercursoEstagio ||
            ultimo.codUsuarioInicio != etapa.codUsuarioInicio ||
            etapa.codCarrinho != row.codCarrinho ||
            etapa.codOrigem != row.codOrigem ||
            etapa.codUsuarioInicio != row.codUsuarioInicio ||
            etapa.codPercursoEstagio != row.codPercursoEstagio ||
            cadastro.codEmpresa != codEmpresa ||
            cadastro.ativo != 'S' ||
            !AppHelper.sameBarCode(
              cadastro.codigoBarras,
              row.codigoBarrasCarrinho,
            ) ||
            cadastro.situacao !=
                (row.situacao == 'AGRUPADO' ? 'LIBERADO' : 'CONFERIDO') ||
            destinos.contains(row.codCarrinho) !=
                (row.carrinhoAgrupador == 'S') ||
            vinculo?.codCarrinhoAgrupador != row.codCarrinhoAgrupador ||
            (vinculo == null
                ? row.itemAgrupamento != null
                : _item(vinculo.item) != _item(row.itemAgrupamento))) {
          _divergencia();
        }
      }
    }
  }

  Future<void> executar({
    required LinhaAgrupamento destino,
    required List<LinhaAgrupamento> origens,
    required bool desfazer,
    required bool todos,
    required Future<void> Function() atualizar,
    required bool Function() ativo,
  }) => _socket.mutationOperation.run(() async {
    final sessao = _socket.sessionId;
    final usuario = _processo.codUsuario;
    _identidade(destino);
    if (sessao == null ||
        !ativo() ||
        origens.isEmpty ||
        origens.length > 1500 ||
        (!todos && origens.length != 1) ||
        !await aberto()) {
      _divergencia();
    }
    final antes = await ler(destino);
    if (destino.situacao != 'CONFERIDO' ||
        antes.destino.situacao != 'CONFERIDO' ||
        antes.destino.carrinhoAgrupador != destino.carrinhoAgrupador ||
        antes.destino.codPercursoEstagio != destino.codPercursoEstagio ||
        antes.destino.codUsuarioInicio != destino.codUsuarioInicio) {
      _divergencia();
    }
    final elegiveis = antes.linhas.where(
      (o) => desfazer
          ? o.situacao == 'AGRUPADO' &&
                o.codCarrinhoAgrupador == destino.codCarrinho
          : o.situacao == 'CONFERIDO' &&
                o.codCarrinhoAgrupador == null &&
                o.itemAgrupamento == null,
    );
    final atuais = {for (final o in elegiveis) o.codCarrinho: o};
    if (todos && atuais.length != origens.length) _divergencia();
    for (final o in origens) {
      _identidade(o);
      final atual = atuais.remove(o.codCarrinho);
      if (atual == null ||
          o.situacao != atual.situacao ||
          o.carrinhoAgrupador != 'N' ||
          o.codCarrinhoAgrupador != atual.codCarrinhoAgrupador ||
          o.codPercursoEstagio != atual.codPercursoEstagio ||
          o.codUsuarioInicio != atual.codUsuarioInicio ||
          !AppHelper.sameBarCode(
            o.codigoBarrasCarrinho,
            atual.codigoBarrasCarrinho,
          ) ||
          _item(o.itemCarrinhoPercurso) != _item(atual.itemCarrinhoPercurso) ||
          (desfazer
              ? _item(o.itemAgrupamento) != _item(atual.itemAgrupamento)
              : o.itemAgrupamento != null)) {
        _divergencia();
      }
    }
    await _validarFisicos([destino, ...origens]);
    if (!ativo() || usuario != _processo.codUsuario) _divergencia();
    final recibo = await AgrupamentoConferenciaRepository(_socket).executar(
      destino: destino,
      origens: origens,
      usuario: usuario,
      desfazer: desfazer,
      todos: todos,
      sessao: sessao,
    );
    final depois = await ler(destino);
    final novos = {for (final row in depois.linhas) row.codCarrinho: row};
    if (depois.destino.situacao != 'CONFERIDO') _divergencia();
    for (final o in origens) {
      final row = novos[o.codCarrinho];
      if (row == null ||
          _item(row.itemCarrinhoPercurso) != _item(o.itemCarrinhoPercurso) ||
          (desfazer
              ? (row.situacao != 'CONFERIDO' ||
                    row.itemAgrupamento != null ||
                    row.codCarrinhoAgrupador != null)
              : (row.situacao != 'AGRUPADO' ||
                    row.codCarrinhoAgrupador != destino.codCarrinho ||
                    _item(row.itemAgrupamento) != recibo[o.codCarrinho]))) {
        _divergencia();
      }
    }
    await _validarFisicos([
      depois.destino,
      for (final o in origens) novos[o.codCarrinho]!,
    ], cancelados: desfazer ? recibo : null);
    await atualizar();
  });
}
