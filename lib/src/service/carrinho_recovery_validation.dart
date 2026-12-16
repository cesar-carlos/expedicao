import '../app/app_error.dart';

import 'package:get/get.dart';

import '../app/app_socket_config.dart';
import '../app/app_helper.dart';
import '../model/pagination/query_builder.dart';
import '../model/expedicao_carrinho_percurso_estagio_model.dart';
import '../repository/expedicao_cancelamento/cancelamento_repository.dart';
import '../repository/expedicao_carrinhos/carrinho_repository.dart';
import '../repository/expedicao_carrinho_percurso_agrupamento/carrinho_percurso_agrupamento_repository.dart';
import '../model/expedicao_carrinho_percurso_agrupamento_model.dart';
import '../repository/expedicao_carrinho_percurso/carrinho_percurso_estagio_repository.dart';
import '../repository/expedicao_separacao_item/separacao_item_repository.dart';
import '../repository/expedicao_conferencia_item/conferencia_item_repository.dart';

typedef CarrinhoRecoveryStage = ({int percurso, String item, String situacao});
typedef CarrinhoRecoveryItem = ({
  int percurso,
  String estagio,
  String situacao,
});

class CarrinhoRecoveryValidation {
  static Future<void> assertLatestStage(
    ExpedicaoCarrinhoPercursoEstagioModel stage, {
    String? situacao,
  }) async {
    Future<ExpedicaoCarrinhoPercursoEstagioModel?> consultar() async {
      final history = await CarrinhoPercursoEstagioRepository().select(
        QueryBuilder()
            .equals('CodEmpresa', stage.codEmpresa)
            .equals('CodCarrinho', stage.codCarrinho)
            .allRows(orderField: 'CodCarrinhoPercurso', thenBy: ['Item']),
      );
      return latestStages(history)[stage.codCarrinho];
    }

    bool confere(ExpedicaoCarrinhoPercursoEstagioModel? atual) =>
        atual != null &&
        atual.codEmpresa == stage.codEmpresa &&
        atual.codCarrinhoPercurso == stage.codCarrinhoPercurso &&
        AppHelper.sameGridItem(atual.item, stage.item) &&
        atual.origem == stage.origem &&
        atual.codOrigem == stage.codOrigem &&
        (situacao == null ||
            (atual.situacao == situacao &&
                atual.codPercursoEstagio == stage.codPercursoEstagio &&
                atual.codUsuarioInicio == stage.codUsuarioInicio));

    try {
      final primeiro = await consultar();
      if (confere(primeiro)) return;
      // Repete somente a leitura. Nunca refaz uma gravacao.
      final atual = await consultar();
      if (confere(atual)) return;
      final encontrado = atual == null
          ? 'sem histórico'
          : '${atual.origem} ${atual.codOrigem}, percurso ${atual.codCarrinhoPercurso}/${atual.item}, ${atual.situacao}, operador ${atual.codUsuarioInicio}';
      throw AppError(
        '[50092] Carrinho ${stage.codCarrinho}. Esperado ${stage.origem} ${stage.codOrigem}, percurso ${stage.codCarrinhoPercurso}/${stage.item}, ${situacao ?? stage.situacao}, operador ${stage.codUsuarioInicio}. Encontrado $encontrado. Recarregue os dados.',
      );
    } on AppError {
      Get.find<AppSocketConfig>().recovery.invalidate();
      rethrow;
    }
  }

  static Future<void> reloadAndValidate({
    required int codEmpresa,
    required int codDocumento,
    required bool conferencia,
    int? carrinhoEmAbertura,
    int? percursoConferencia,
    int? percursoSeparacao,
    bool fecharConferencia = false,
  }) async {
    final stages = await CarrinhoPercursoEstagioRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', codEmpresa)
          .equals('Origem', conferencia ? 'CO' : 'SE')
          .equals('CodOrigem', codDocumento)
          .allRows(orderField: 'CodCarrinhoPercurso', thenBy: ['Item']),
    );
    if (!conferencia) {
      for (final stage in stages) {
        if (stage.situacao == 'SEPARANDO' &&
            (stage.dataFinalizacao != null ||
                stage.horaFinalizacao != null ||
                stage.codUsuarioFinalizacao != null ||
                stage.nomeUsuarioFinalizacao != null)) {
          throw AppError(
            '[50092] Carrinho ${stage.codCarrinho} aberto com dados de finalização. Confira a reabertura no servidor.',
          );
        }
      }
    }
    final query = QueryBuilder()
        .equals('CodEmpresa', codEmpresa)
        .equals(conferencia ? 'CodConferir' : 'CodSepararEstoque', codDocumento)
        .allRows();
    final List<CarrinhoRecoveryItem> items;
    if (conferencia) {
      items = (await ConferenciaItemRepository().select(query))
          .map(
            (item) => (
              percurso: item.codCarrinhoPercurso,
              estagio: item.itemCarrinhoPercurso,
              situacao: item.situacao,
            ),
          )
          .toList();
    } else {
      items = (await SeparacaoItemRepository().select(query))
          .map(
            (item) => (
              percurso: item.codCarrinhoPercurso,
              estagio: item.itemCarrinhoPercurso,
              situacao: item.situacao,
            ),
          )
          .toList();
    }
    if (conferencia) {
      final ativos = stages.where((e) => e.situacao != 'CANCELADA');
      if (ativos.any(
            (e) =>
                (percursoConferencia != null &&
                    percursoConferencia > 0 &&
                    e.codCarrinhoPercurso != percursoConferencia) ||
                ((e.situacao == 'CONFERIDO' || e.situacao == 'AGRUPADO') &&
                    e.dataFinalizacao == null),
          ) ||
          (fecharConferencia &&
              (ativos.isEmpty ||
                  ativos.any(
                    (e) => !{'CONFERIDO', 'AGRUPADO'}.contains(e.situacao),
                  )))) {
        throw AppError(
          'Conferência com estágio aberto, sem finalização ou em outro percurso. Confira os carrinhos.',
        );
      }
    }
    if (!conferencia && percursoSeparacao != null) {
      final ativos = stages.where((e) => e.situacao != 'CANCELADA');
      final chaves = ativos
          .map((e) => AppHelper.itemSequenceKey(e.item))
          .toSet();
      final leituras = items.where((e) => e.situacao != 'CA');
      final comLeituras = leituras
          .map((e) => AppHelper.itemSequenceKey(e.estagio))
          .toSet();
      if (ativos.isEmpty ||
          !comLeituras.containsAll(chaves) ||
          ativos.length != chaves.length ||
          ativos.any(
            (e) =>
                e.codEmpresa != codEmpresa ||
                e.origem != 'SE' ||
                e.codOrigem != codDocumento ||
                e.codCarrinho <= 0 ||
                e.dataFinalizacao == null ||
                (e.horaFinalizacao?.trim().isEmpty ?? true) ||
                e.codCarrinhoPercurso != percursoSeparacao ||
                !{'SEPARADO', 'AGRUPADO'}.contains(e.situacao),
          ) ||
          leituras.isEmpty ||
          leituras.any(
            (e) =>
                e.percurso != percursoSeparacao ||
                !chaves.contains(AppHelper.itemSequenceKey(e.estagio)) ||
                !{'FN', 'QE'}.contains(e.situacao),
          )) {
        throw AppError(
          '[50092] Confira os carrinhos e as leituras da separação antes de finalizar.',
        );
      }
    }
    validate(
      conferencia: conferencia,
      stages: stages.map(
        (stage) => (
          percurso: stage.codCarrinhoPercurso,
          item: stage.item,
          situacao: stage.situacao,
        ),
      ),
      items: items,
    );
    if (conferencia) {
      final percursos = {
        ...stages.map((stage) => stage.codCarrinhoPercurso),
        ?percursoConferencia,
      }.toList();
      for (var offset = 0; offset < percursos.length; offset += 200) {
        final chunk = percursos.skip(offset).take(200).toList();
        final alvos = stages
            .where(
              (s) =>
                  chunk.contains(s.codCarrinhoPercurso) &&
                  (s.situacao == 'CONFERINDO' || s.situacao == 'CANCELADA'),
            )
            .toList();
        if (alvos.isNotEmpty) {
          // A leitura por percurso inclui CP da separação e de outros estágios.
          final registros = await CancelamentoRepository().select(
            QueryBuilder()
                .equals('CodEmpresa', codEmpresa)
                .equals('Origem', 'CP')
                .inList('CodOrigem', chunk)
                .allRows(orderField: 'CodCancelamento'),
          );
          final autores = <(int, String), List<int>>{};
          for (final cp in registros) {
            if (cp.codEmpresa != codEmpresa || cp.origem != 'CP') continue;
            final chave = (
              cp.codOrigem,
              AppHelper.itemSequenceKey(cp.itemOrigem),
            );
            (autores[chave] ??= []).add(cp.codUsuarioCancelamento);
          }
          for (final s in alvos) {
            final chave = (
              s.codCarrinhoPercurso,
              AppHelper.itemSequenceKey(s.item),
            );
            final cp = autores[chave] ?? const <int>[];
            if (s.situacao == 'CONFERINDO'
                ? cp.isNotEmpty
                : cp.length != 1 ||
                      cp.single <= 0 ||
                      (s.codUsuarioFinalizacao != null &&
                          cp.single != s.codUsuarioFinalizacao)) {
              throw AppError(
                '[50092] Auditoria CP incompatível com o estágio ${s.codCarrinhoPercurso}/${s.item}. Confira o cancelamento no servidor.',
              );
            }
          }
        }
        final groups = await CarrinhoPercursoAgrupamentoRepository().select(
          QueryBuilder()
              .equals('CodEmpresa', codEmpresa)
              .equals('Origem', 'CO')
              .inList('CodCarrinhoPercurso', chunk)
              .allRows(orderField: 'CodCarrinhoPercurso', thenBy: ['Item']),
        );
        validateGroups(
          stages: stages
              .where((stage) => chunk.contains(stage.codCarrinhoPercurso))
              .toList(),
          groups: groups,
        );
      }
    }
    final carts = {
      ...stages.map((stage) => stage.codCarrinho),
      ?carrinhoEmAbertura,
    }.toList();
    for (var offset = 0; offset < carts.length; offset += 200) {
      final chunk = carts.skip(offset).take(200).toList();
      final history = await CarrinhoPercursoEstagioRepository().select(
        QueryBuilder()
            .equals('CodEmpresa', codEmpresa)
            .inList('CodCarrinho', chunk)
            .allRows(orderField: 'CodCarrinhoPercurso', thenBy: ['Item']),
      );
      final registrations = await CarrinhoRepository().select(
        QueryBuilder()
            .equals('CodEmpresa', codEmpresa)
            .inList('CodCarrinho', chunk)
            .allRows(orderField: 'CodCarrinho'),
      );
      if (carrinhoEmAbertura != null && chunk.contains(carrinhoEmAbertura)) {
        final registro = registrations.where(
          (c) => c.codCarrinho == carrinhoEmAbertura,
        );
        final ultimo = latestStages(history)[carrinhoEmAbertura];
        if (registro.length != 1 ||
            (registro.single.situacao != 'LIBERADO' && ultimo == null)) {
          throw AppError(
            'Carrinho $carrinhoEmAbertura sem cadastro ou estágio compatível. Confira a reserva no servidor.',
          );
        }
        if (ultimo != null) {
          validateCadastro(
            documentStages: [ultimo],
            history: history,
            registrations: {carrinhoEmAbertura: registro.single.situacao},
          );
        }
      }
      validateCadastro(
        documentStages: stages.where(
          (stage) => chunk.contains(stage.codCarrinho),
        ),
        history: history,
        registrations: {
          for (final cart in registrations) cart.codCarrinho: cart.situacao,
        },
      );
    }
  }

  static void validateGroups({
    required List<ExpedicaoCarrinhoPercursoEstagioModel> stages,
    required List<ExpedicaoCarrinhoPercursoAgrupamentoModel> groups,
  }) {
    const posteriores = {'EMBALANDO', 'EMBALADO', 'EM ENTREGA', 'ENTREGUE'};
    final porItem =
        <(int, int, String), ExpedicaoCarrinhoPercursoEstagioModel>{};
    final destinos =
        <(int, int, int, int), List<ExpedicaoCarrinhoPercursoEstagioModel>>{};
    for (final etapa in stages) {
      final item = AppHelper.itemSequenceKey(etapa.item);
      final chave = (etapa.codEmpresa, etapa.codCarrinhoPercurso, item);
      if (etapa.origem != 'CO' ||
          !RegExp(r'^[0-9]{5}$').hasMatch(item) ||
          item == '00000' ||
          porItem.containsKey(chave)) {
        throw AppError('Estágio de conferência inválido ou repetido.');
      }
      porItem[chave] = etapa;
      if (etapa.situacao != 'CANCELADA') {
        final destino = (
          etapa.codEmpresa,
          etapa.codCarrinhoPercurso,
          etapa.codOrigem,
          etapa.codCarrinho,
        );
        (destinos[destino] ??= []).add(etapa);
      }
    }
    final vinculos = <(int, int, String)>{};
    final origens = <(int, int, String)>{};
    final agrupadores = <(int, int, String)>{};
    for (final grupo in groups.where((g) => g.situacao != 'CANCELADA')) {
      final item = AppHelper.itemSequenceKey(grupo.item);
      final empresa = grupo.codEmpresa;
      final percurso = grupo.codCarrinhoPercurso;
      final chave = (
        empresa,
        percurso,
        AppHelper.itemSequenceKey(grupo.itemCarrinhoPercurso),
      );
      final origem = porItem[chave];
      if (grupo.origem != 'CO' ||
          grupo.situacao != 'AGRUPADO' ||
          !RegExp(r'^[0-9]{5}$').hasMatch(item) ||
          item == '00000' ||
          !vinculos.add((empresa, percurso, item)) ||
          !origens.add(chave) ||
          origem == null ||
          (origem.situacao != 'AGRUPADO' &&
              !posteriores.contains(origem.situacao))) {
        throw AppError(
          'Vínculo de agrupamento inválido, duplicado ou sem estágio de origem compatível.',
        );
      }
      final destino =
          destinos[(
                empresa,
                percurso,
                origem.codOrigem,
                grupo.codCarrinhoAgrupador,
              )]
              ?.singleOrNull;
      if (destino == null ||
          destino.codCarrinho == origem.codCarrinho ||
          (destino.situacao != 'CONFERIDO' &&
              !posteriores.contains(destino.situacao))) {
        throw AppError(
          'Destino de agrupamento ausente, ambíguo ou incompatível.',
        );
      }
      agrupadores.add((
        empresa,
        percurso,
        AppHelper.itemSequenceKey(destino.item),
      ));
    }
    if (agrupadores.any(origens.contains) ||
        porItem.entries.any(
          (e) => e.value.situacao == 'AGRUPADO' && !origens.contains(e.key),
        )) {
      throw AppError('Agrupamento encadeado ou estágio sem vínculo ativo.');
    }
  }

  static void validateCadastro({
    required Iterable<ExpedicaoCarrinhoPercursoEstagioModel> documentStages,
    required Iterable<ExpedicaoCarrinhoPercursoEstagioModel> history,
    required Map<int, String> registrations,
  }) {
    final latest = latestStages(history);
    for (final stage in documentStages) {
      final current = latest[stage.codCarrinho];
      final registration = registrations[stage.codCarrinho];
      if (current == null || registration == null) {
        throw AppError(
          'Cadastro ou histórico do carrinho ${stage.codCarrinho} não encontrado. Atualize novamente.',
        );
      }
      final sameStage =
          current.codCarrinhoPercurso == stage.codCarrinhoPercurso &&
          AppHelper.sameGridItem(current.item, stage.item);
      if (!sameStage) {
        if (_isOpen(stage.situacao)) {
          throw AppError(
            'O carrinho ${stage.codCarrinho} possui estágio antigo ainda aberto e já foi usado em outro estágio. Solicite regularização no servidor.',
          );
        }
        continue;
      }
      if (current.situacao != stage.situacao ||
          current.origem != stage.origem ||
          current.codOrigem != stage.codOrigem) {
        throw AppError(
          'O estágio do carrinho ${stage.codCarrinho} mudou durante a leitura. Atualize novamente.',
        );
      }
      final Set<String>? allowed;
      if (stage.origem == 'SE') {
        allowed = switch (stage.situacao) {
          'SEPARANDO' ||
          'EM SEPARACAO' ||
          'EM ANDAMENTO' => {'EM SEPARACAO', 'SEPARANDO', 'EM USO'},
          'SEPARADO' => {'SEPARADO', 'LIBERADO'},
          'CANCELADA' || 'AGRUPADO' => {'LIBERADO'},
          _ => null,
        };
      } else if (stage.origem == 'CO') {
        allowed = switch (stage.situacao) {
          'CONFERINDO' ||
          'EM CONFERENCIA' ||
          'EM ANDAMENTO' => {'EM CONFERENCIA', 'CONFERINDO'},
          'CANCELADA' => {'SEPARADO'},
          'CONFERIDO' => {'CONFERIDO'},
          'AGRUPADO' => {'LIBERADO'},
          _ => null,
        };
      } else {
        allowed = null;
      }
      if (allowed != null && !allowed.contains(registration)) {
        throw AppError(
          'O cadastro do carrinho ${stage.codCarrinho} não corresponde ao seu estágio mais recente. '
          'Novas gravações continuam bloqueadas; solicite regularização no servidor.',
          details:
              'Cadastro: $registration. Estágio ${stage.codCarrinhoPercurso}/${stage.item}: ${stage.situacao}.',
        );
      }
    }
  }

  static DateTime _inicio(ExpedicaoCarrinhoPercursoEstagioModel stage) {
    final partes = stage.horaInicio
        .trim()
        .split(':')
        .map(int.tryParse)
        .toList();
    if (partes.length == 2) partes.add(0);
    if (partes.length != 3 ||
        partes.any((v) => v == null || v < 0 || v > 59) ||
        partes.first! > 23 ||
        (int.tryParse(stage.item) ?? 0) <= 0) {
      throw AppError(
        '[50092] Horário ou item inválido no histórico do carrinho ${stage.codCarrinho}.',
      );
    }
    final d = stage.dataInicio;
    return DateTime.utc(
      d.year,
      d.month,
      d.day,
      partes[0]!,
      partes[1]!,
      partes[2]!,
    );
  }

  static void ordenarHistorico(
    List<ExpedicaoCarrinhoPercursoEstagioModel> rows, {
    bool apenasUltimo = false,
    int? usosRelevantes,
  }) {
    final inicio = {for (final r in rows) r: _inicio(r)};
    rows.sort((a, b) {
      final tempo = inicio[a]!.compareTo(inicio[b]!);
      if (tempo != 0) return tempo;
      final percurso = a.codCarrinhoPercurso.compareTo(b.codCarrinhoPercurso);
      return percurso != 0
          ? percurso
          : int.parse(a.item).compareTo(int.parse(b.item));
    });
    final contagem = <int, int>{};
    // Verifique o grupo de horário inteiro, inclusive se atravessa o limite.
    final limite = apenasUltimo ? 1 : usosRelevantes ?? rows.length;
    final verificados = <int>{};
    final anterior = <int, ExpedicaoCarrinhoPercursoEstagioModel>{};
    for (final r in rows.reversed) {
      final outro = anterior[r.codCarrinho];
      final posteriores = contagem[r.codCarrinho] ?? 0;
      contagem[r.codCarrinho] = posteriores + 1;
      if (posteriores >= limite &&
          outro != null &&
          inicio[outro] != inicio[r]) {
        verificados.add(r.codCarrinho);
      }
      if (outro != null && _isOpen(r.situacao)) {
        throw AppError(
          '[50092] Carrinho ${r.codCarrinho} com estágio aberto anterior ao último uso. Confira o histórico.',
        );
      }
      if (!verificados.contains(r.codCarrinho) &&
          outro != null &&
          inicio[outro] == inicio[r] &&
          outro.codCarrinhoPercurso != r.codCarrinhoPercurso) {
        throw AppError(
          '[50092] Percursos com o mesmo horário no carrinho ${r.codCarrinho}. Confira o histórico.',
        );
      }
      anterior[r.codCarrinho] = r;
    }
  }

  static Map<int, ExpedicaoCarrinhoPercursoEstagioModel> latestStages(
    Iterable<ExpedicaoCarrinhoPercursoEstagioModel> history,
  ) {
    final rows = history.toList();
    ordenarHistorico(rows, apenasUltimo: true);
    final latest = <int, ExpedicaoCarrinhoPercursoEstagioModel>{};
    for (final stage in rows) {
      latest[stage.codCarrinho] = stage;
    }
    return latest;
  }

  static bool _isOpen(String situation) => const {
    'SEPARANDO',
    'EM SEPARACAO',
    'CONFERINDO',
    'EM CONFERENCIA',
    'EM ANDAMENTO',
  }.contains(situation);

  static void validate({
    required Iterable<CarrinhoRecoveryStage> stages,
    required Iterable<CarrinhoRecoveryItem> items,
    bool conferencia = false,
  }) {
    final byStage = <(int, String), List<String>>{};
    for (final item in items) {
      final key = (item.percurso, AppHelper.itemSequenceKey(item.estagio));
      (byStage[key] ??= []).add(item.situacao);
    }
    for (final stage in stages) {
      final states =
          byStage.remove((
            stage.percurso,
            AppHelper.itemSequenceKey(stage.item),
          )) ??
          [];
      final active = states.where((state) => state != 'CA').toList();
      final opened = _isOpen(stage.situacao);
      if (!conferencia &&
          stage.situacao == 'SEPARANDO' &&
          active.contains('FN')) {
        throw AppError(
          'O carrinho está aberto com leituras ainda finalizadas (FN). '
          'Percurso ${stage.percurso}, estágio ${stage.item}. '
          'Gravações bloqueadas. Não repita o F6. Solicite a verificação da reabertura no servidor.',
        );
      }
      final inconsistent =
          (stage.situacao == 'CANCELADA' && active.isNotEmpty) ||
          (opened && active.contains('FN')) ||
          (conferencia && opened && active.any((s) => s != 'CO')) ||
          (conferencia &&
              {'CONFERIDO', 'AGRUPADO'}.contains(stage.situacao) &&
              (active.isEmpty || active.any((s) => s != 'FN')));
      if (inconsistent) {
        throw AppError(
          'O carrinho possui itens incompatíveis com a situação do estágio. '
          'As grades foram recarregadas, mas novas gravações continuam bloqueadas. '
          'Solicite a regularização da operação parcial no servidor.',
          details:
              'Percurso ${stage.percurso}, estágio ${stage.item}: ${stage.situacao}. Leituras ativas: ${active.length}, FN: ${active.where((s) => s == 'FN').length}.',
        );
      }
    }
    if (conferencia && byStage.values.expand((l) => l).any((s) => s != 'CA')) {
      throw AppError(
        'Existem leituras ativas sem estágio da conferência. Solicite regularização.',
      );
    }
  }
}
