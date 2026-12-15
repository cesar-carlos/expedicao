import 'package:app_expedicao/src/pages/carrinho_agrupar/carrinhos_agrupar_controller.dart';
import 'package:app_expedicao/src/pages/carrinho_agrupar/grid/carrinhos_agrupar_grid_controller.dart';
import 'package:app_expedicao/src/repository/expedicao_carrinho_percurso_agrupamento/agrupamento_conferencia_event_repository.dart';
import 'package:app_expedicao/src/model/repository_event_listener_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_agrupamento_consulta_model.dart';
import 'package:app_expedicao/src/service/carrinho_percurso_estagio_agrupar_service.dart';
import 'package:app_expedicao/src/service/carrinho_recovery_validation.dart';

import '../app/app_socket_recovery_test.dart' show MemorySocket;

class GroupFixture {
  final socket = MemorySocket();
  late final AppSocketConfig config;
  final stages = <Map<String, dynamic>>[];
  final groups = <Map<String, dynamic>>[];
  final carts = <Map<String, dynamic>>[];
  int writes = 0;
  int failAt = 0;
  String documento = 'EM CONFERENCIA';
  String percurso = 'EM CONFERENCIA';
  bool perder = false;
  bool sessaoErrada = false;
  void Function(Map<String, dynamic>)? adulterar;
  int atualizacoes = 0;
  GroupFixture({bool grouped = false}) {
    config = AppSocketConfig(socketFactory: (_, _) => socket);
    config.initSocket();
    Get.put(config);
    Get.put(
      ProcessoExecutavelModel.empty().copyWith(
        codEmpresa: 1,
        origem: 'CO',
        codOrigem: 71,
        codUsuario: 7,
        nomeUsuario: 'Teste',
      ),
    );
    socket.onconnect('group-test', null);
    for (var cart = 1; cart <= 2; cart++) {
      stages.add({
        'CodEmpresa': 1,
        'CodCarrinhoPercurso': 10,
        'Item': '$cart',
        'Origem': 'CO',
        'CodOrigem': 71,
        'CodPercursoEstagio': 8,
        'CodCarrinho': cart,
        'Situacao': grouped && cart == 2 ? 'AGRUPADO' : 'CONFERIDO',
        'DataInicio': '2026-11-13',
        'HoraInicio': '10:00:00',
        'CodUsuarioInicio': 7,
        'NomeUsuarioInicio': 'Teste',
        'DataFinalizacao': '2026-11-13',
      });
      carts.add({
        'CodEmpresa': 1,
        'CodCarrinho': cart,
        'Descricao': 'Carrinho $cart',
        'Ativo': 'S',
        'CodigoBarras': '$cart',
        'Situacao': grouped && cart == 2 ? 'LIBERADO' : 'CONFERIDO',
      });
    }
    if (grouped) {
      groups.add({
        'CodEmpresa': 1,
        'CodCarrinhoPercurso': 10,
        'Item': '9',
        'Origem': 'CO',
        'ItemCarrinhoPercurso': '2',
        'Situacao': 'AGRUPADO',
        'CodCarrinhoAgrupador': 1,
        'DataLancamento': '2026-11-13',
        'HoraLancamento': '10:00:00',
        'CodUsuarioLancamento': 7,
        'NomeUsuarioLancamento': 'Teste',
      });
    }
    socket.respond = receive;
    config.recovery.register('grade', () async {});
    config.recovery.registerValidator(
      'grade',
      () => CarrinhoRecoveryValidation.reloadAndValidate(
        codEmpresa: 1,
        codDocumento: 71,
        conferencia: true,
      ),
    );
  }
  ExpedicaoCarrinhoPercursoAgrupamentoConsultaModel view(int cart) {
    final s = stages.firstWhere(
      (s) => s['CodCarrinho'] == cart && s['CodCarrinhoPercurso'] == 10,
    );
    final links = groups
        .where(
          (g) =>
              g['Situacao'] != 'CANCELADA' &&
              g['ItemCarrinhoPercurso'].toString() == '$cart',
        )
        .toList();
    final link = links.isEmpty ? null : links.single;
    return ExpedicaoCarrinhoPercursoAgrupamentoConsultaModel(
      codEmpresa: 1,
      codCarrinhoPercurso: 10,
      itemAgrupamento: link?['Item'],
      itemCarrinhoPercurso: '$cart',
      origem: 'CO',
      codOrigem: 71,
      situacao: link?['Situacao'] ?? s['Situacao'],
      situacaoPercurso: s['Situacao'],
      codPercursoEstagio: 8,
      codCarrinhoAgrupador: link?['CodCarrinhoAgrupador'],
      codCarrinho: cart,
      nomeCarrinho: 'Carrinho $cart',
      codigoBarrasCarrinho: '$cart',
      carrinhoAgrupador:
          groups.any(
            (g) =>
                g['Situacao'] != 'CANCELADA' &&
                g['CodCarrinhoAgrupador'] == cart,
          )
          ? 'S'
          : 'N',
      dataInicio: DateTime(2026, 11, 13),
      horaInicio: '10:00:00',
      codUsuarioInicio: 7,
      nomeUsuarioInicio: 'Teste',
    );
  }

  bool matches(Map<String, dynamic> row, List filters) => filters.every((p) {
    final value = row[p['key']];
    final expected = p['value'];
    if (p['operator'] == 'IN') return (expected as List).contains(value);
    bool same = value == expected;
    if ((p['key'] as String).startsWith('Item')) {
      same = int.tryParse('$value') == int.tryParse('$expected');
    }
    return p['operator'] == '!=' ? !same : same;
  });
  void receive(Map<String, dynamic> body) {
    final event = (socket.sent.last['event'] as String).split(' ').last;
    if (body.containsKey('Mutation')) {
      writes++;
      if (writes == failAt) {
        socket.reply(body, {
          'Error': ['[50014] Falha simulada.'],
        });
        return;
      }
      final row = Map<String, dynamic>.from((body['Mutation'] as List).single);
      final desfazer = event == 'conferencia.carrinho.desagrupar';
      if (!desfazer && event != 'conferencia.carrinho.agrupar') {
        throw StateError(event);
      }
      final origens = <Map<String, dynamic>>[];
      for (final o in row['Origens']) {
        final cart = o['CodCarrinho'] as int;
        final item = desfazer ? int.parse(o['ItemAgrupamento']) : cart + 7;
        origens.add({
          ...Map<String, dynamic>.from(o),
          'ItemAgrupamento': item.toString().padLeft(5, '0'),
        });
        if (desfazer) {
          groups.singleWhere((g) => g['Item'] == '$item')['Situacao'] =
              'CANCELADA';
        } else {
          groups.add({
            'CodEmpresa': 1,
            'CodCarrinhoPercurso': 10,
            'Item': '$item',
            'Origem': 'CO',
            'ItemCarrinhoPercurso': '$cart',
            'Situacao': 'AGRUPADO',
            'CodCarrinhoAgrupador': 1,
            'DataLancamento': '2026-11-13',
            'HoraLancamento': '10:00:00',
            'CodUsuarioLancamento': 7,
            'NomeUsuarioLancamento': 'Teste',
          });
        }
        carts[cart - 1]['Situacao'] = desfazer ? 'CONFERIDO' : 'LIBERADO';
        stages[cart - 1]['Situacao'] = desfazer ? 'CONFERIDO' : 'AGRUPADO';
      }
      if (perder) {
        socket.onclose('transport close');
        return;
      }
      row['Origens'] = origens.reversed.toList();
      row['Situacao'] = desfazer ? 'CONFERIDO' : 'AGRUPADO';
      adulterar?.call(row);
      socket.reply(body, {
        'Session': sessaoErrada ? 'sessao-errada' : body['Session'],
        'ResponseIn': body['ResponseIn'],
        'Mutation': [row],
      });
      return;
    }
    final rows = switch (event) {
      'conferir.consulta' => [
        {
          'CodEmpresa': 1,
          'CodConferir': 71,
          'Origem': 'SE',
          'CodOrigem': 2,
          'CodCarrinhoPercurso': 10,
          'Situacao': documento,
          'DataLancamento': '2026-11-13',
          'HoraLancamento': '10:00:00',
          'CodPrioridade': 1,
          'NomePrioridade': 'Teste',
          'TipoEntidade': 'C',
          'CodEntidade': 1,
          'NomeEntidade': 'Teste',
        },
      ],
      'carrinho.percurso.select' => [
        {
          'CodEmpresa': 1,
          'CodCarrinhoPercurso': 10,
          'Origem': 'SE',
          'CodOrigem': 2,
          'Situacao': percurso,
          'DataInicio': '2026-11-13',
          'HoraInicio': '09:00:00',
        },
      ],
      'conferir.item.select' => [
        {
          'CodEmpresa': 1,
          'CodConferir': 71,
          'Item': '00001',
          'CodCarrinhoPercurso': 10,
          'ItemCarrinhoPercurso': '00001',
          'CodProduto': 1,
          'CodUnidadeMedida': 'UN',
          'Quantidade': '1',
          'QuantidadeConferida': '1',
        },
      ],
      'carrinho.percurso.agrupamento.consulta' =>
        carts.map((cart) => view(cart['CodCarrinho']).toJson()).toList(),
      'carrinho.percurso.estagio.select' => stages,
      'carrinho.percurso.agrupamento.select' => groups,
      'carrinho.select' => carts,
      'conferencia.item.select' => [
        for (final e in stages.where(
          (e) => e['Situacao'] == 'CONFERIDO' || e['Situacao'] == 'AGRUPADO',
        ))
          {
            'CodEmpresa': 1,
            'CodConferir': e['CodOrigem'],
            'Item': e['Item'],
            'CodCarrinhoPercurso': e['CodCarrinhoPercurso'],
            'ItemCarrinhoPercurso': e['Item'],
            'Situacao': 'FN',
            'SessionId': 'leituras',
            'CodConferente': 7,
            'NomeConferente': 'Teste',
            'DataConferencia': '2026-11-13',
            'HoraConferencia': '10:00:00',
            'CodProduto': 1,
            'CodUnidadeMedida': 'UN',
            'Quantidade': '1',
          },
      ],
      _ => <Map<String, dynamic>>[],
    };
    socket.reply(body, {
      'Data': rows.where((row) => matches(row, body['Where'] ?? [])).toList(),
    });
  }

  Future<void> act(
    bool ungroup, {
    bool todos = false,
    List<ExpedicaoCarrinhoPercursoAgrupamentoConsultaModel>? linhas,
  }) {
    final service = CarrinhoPercursoEstagioAgruparService(
      codEmpresa: 1,
      codCarrinhoPercurso: 10,
    );
    return service.executar(
      destino: view(1),
      origens: linhas ?? [view(2)],
      desfazer: ungroup,
      todos: todos,
      ativo: () => true,
      atualizar: () async {
        atualizacoes++;
      },
    );
  }
}

void main() {
  setUp(() {
    Get.testMode = true;
  });
  tearDown(() {
    Get.reset();
  });
  testWidgets('modal substitui destino e limpa vínculo após desagrupar', (
    tester,
  ) async {
    final f = GroupFixture();
    final modal = Get.put(CarrinhosAgruparController(f.view(1)));
    final grade = Get.find<CarrinhosAgruparGridController>();
    await tester.pump();
    await tester.pump();
    await modal.atualizarAgrupamento();
    expect(grade.itens.single.codCarrinhoAgrupador, isNull);
    await f.act(false);
    await modal.atualizarAgrupamento();
    expect(modal.carrinhoPercursoAgrupamento.carrinhoAgrupador, 'S');
    expect(grade.itens.single.codCarrinhoAgrupador, 1);
    await f.act(true);
    await modal.atualizarAgrupamento();
    expect(modal.carrinhoPercursoAgrupamento.carrinhoAgrupador, 'N');
    expect(grade.itens.single.codCarrinhoAgrupador, isNull);
    expect(grade.itens.single.itemAgrupamento, isNull);
    f.percurso = 'FINALIZADA';
    await modal.atualizarAgrupamento();
    expect(modal.viewMode, isTrue);
    Get.delete<CarrinhosAgruparController>();
    await tester.pump();
  });
  test('aceita EM ANDAMENTO para documento e percurso', () async {
    final f = GroupFixture()
      ..documento = 'EM ANDAMENTO'
      ..percurso = 'EM ANDAMENTO';
    await f.act(false);
    expect(f.writes, 1);
  });
  test(
    'não transmite lote que deixou de representar todos os elegíveis',
    () async {
      final f = GroupFixture();
      f.stages.add({...f.stages.last, 'CodCarrinho': 3, 'Item': '3'});
      f.carts.add({...f.carts.last, 'CodCarrinho': 3, 'CodigoBarras': '3'});
      await expectLater(f.act(false, todos: true), throwsA(anything));
      expect(f.writes, 0);
    },
  );
  test('recusa vínculo trocado desde a seleção', () async {
    final f = GroupFixture(grouped: true);
    final antigo = f.view(2);
    f.groups.single['Item'] = '15';
    await expectLater(f.act(true, linhas: [antigo]), throwsA(anything));
    expect(f.writes, 0);
  });
  test('recusa estágio duplicado da origem', () async {
    final f = GroupFixture();
    f.stages.add({...f.stages.last});
    await expectLater(f.act(false), throwsA(anything));
    expect(f.writes, 0);
  });
  test('recibo de outra sessão bloqueia nova gravação', () async {
    final f = GroupFixture()..sessaoErrada = true;
    await expectLater(f.act(false), throwsA(anything));
    expect(f.config.recovery.blocksMutation, isTrue);
    expect(f.writes, 1);
  });
  test(
    'recibo de desagrupamento exige vínculo cancelado na releitura',
    () async {
      final f = GroupFixture(grouped: true);
      f.adulterar = (_) {
        f.groups.clear();
      };
      await expectLater(f.act(true), throwsA(anything));
      expect(f.config.recovery.blocksMutation, isTrue);
      expect(f.writes, 1);
    },
  );
  test('duplo clique não duplica o comando', () async {
    final f = GroupFixture();
    final primeira = f.act(false);
    await expectLater(f.act(false), throwsA(anything));
    await primeira;
    expect(f.writes, 1);
  });
  test('recuperação rejeita vínculo órfão', () async {
    final f = GroupFixture(grouped: true);
    f.stages.removeLast();
    f.config.recovery.invalidate();
    await expectLater(f.config.recovery.refresh(), throwsA(anything));
    expect(f.config.recovery.blocksMutation, isTrue);
  });
  test('escuta ambos os comandos de outra sessão sem aplicar duas vezes localmente', () {
    final f = GroupFixture();
    final repo = AgrupamentoConferenciaEventRepository.instancia;
    final eventos = <String>[];
    final listener = RepositoryEventListenerModel(
      id: 'teste',
      event: Event.update,
      callback: (d) => eventos.add(d.mutation.single['Operacao']),
    );
    repo.addListener(listener);
    for (final canal in ['agrupar', 'desagrupar']) {
      for (final sessao in ['group-test', 'outra']) {
        f.socket.emitEvent([
          'conferencia.carrinho.$canal.listen',
          {
            'Session': sessao,
            'Mutation': [
              {'Operacao': canal},
            ],
          },
        ]);
      }
    }
    repo.removeListeners([listener]);
    expect(eventos, ['agrupar', 'desagrupar']);
  });
  for (final ungroup in [false, true]) {
    final operation = ungroup ? 'desagrupar' : 'agrupar';
    const total = 1;
    for (final doc in [true, false]) {
      test(
        '$operation bloqueia fechamento do documento=$doc ou percurso',
        () async {
          final f = GroupFixture(grouped: ungroup);
          if (doc) {
            f.documento = 'CONFERIDO';
          } else {
            f.percurso = 'FINALIZADA';
          }
          await expectLater(f.act(ungroup), throwsA(anything));
          expect(f.writes, 0);
        },
      );
    }
    test('$operation rejeita item do vínculo divergente ou inválido', () async {
      final f = GroupFixture(grouped: ungroup)
        ..adulterar = (r) {
          r['Origens'].single['ItemAgrupamento'] = ungroup ? '00010' : '00000';
        };
      await expectLater(f.act(ungroup), throwsA(anything));
      expect(f.config.recovery.blocksMutation, isTrue);
    });
    test(
      '$operation tudo envia um comando e aceita recibo em ordem inversa',
      () async {
        final f = GroupFixture(grouped: ungroup);
        for (final cart in [3, 4]) {
          f.stages.add({...f.stages[1], 'Item': '$cart', 'CodCarrinho': cart});
          f.carts.add({
            ...f.carts[1],
            'CodCarrinho': cart,
            'CodigoBarras': '$cart',
          });
          if (ungroup) {
            f.groups.add({
              ...f.groups.first,
              'Item': '${cart + 8}',
              'ItemCarrinhoPercurso': '$cart',
            });
          }
        }
        await f.act(
          ungroup,
          todos: true,
          linhas: [f.view(2), f.view(3), f.view(4)],
        );
        expect(f.writes, 1);
        final pedido = f.socket.sent.singleWhere(
          (e) => e.containsKey('Mutation'),
        );
        expect(pedido['event'], 'group-test conferencia.carrinho.$operation');
        final dados = pedido['Mutation'].single;
        expect(dados, {
          'CodEmpresa': 1,
          'CodConferir': 71,
          'CodCarrinhoPercurso': 10,
          'CodUsuario': 7,
          'CodCarrinhoAgrupador': 1,
          'ItemDestino': '00001',
          'Todos': true,
          'Operacao': matches(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}',
          ),
          'Origens': [
            for (final c in [2, 3, 4])
              {
                'CodCarrinho': c,
                'ItemCarrinhoPercurso': '0000$c',
                if (ungroup)
                  'ItemAgrupamento': (c == 2 ? 9 : c + 8).toString().padLeft(
                    5,
                    '0',
                  ),
              },
          ],
        });
        expect(f.atualizacoes, 1);
      },
    );
    test('$operation conclui sem alterar itens ou cadastro destino', () async {
      final f = GroupFixture(grouped: ungroup);
      await f.act(ungroup);
      expect(f.writes, total);
      expect(f.carts[0]['Situacao'], 'CONFERIDO');
      expect(f.carts[1]['Situacao'], ungroup ? 'CONFERIDO' : 'LIBERADO');
      expect(f.stages[1]['Situacao'], ungroup ? 'CONFERIDO' : 'AGRUPADO');
      expect(f.groups.single['Situacao'], ungroup ? 'CANCELADA' : 'AGRUPADO');
      expect(
        f.socket.sent
            .where((e) => e.containsKey('Mutation'))
            .any((e) => (e['event'] as String).contains('.item.')),
        isFalse,
      );
      await CarrinhoRecoveryValidation.reloadAndValidate(
        codEmpresa: 1,
        codDocumento: 71,
        conferencia: true,
      );
    });
    test('$operation recusa servidor sem operação parcial', () async {
      final f = GroupFixture(grouped: ungroup)..failAt = 1;
      await expectLater(f.act(ungroup), throwsA(anything));
      expect(f.writes, 1);
      expect(f.groups.length, ungroup ? 1 : 0);
    });
    test('$operation sem resposta bloqueia e relê sem reenvio', () async {
      final f = GroupFixture(grouped: ungroup)..perder = true;
      await expectLater(f.act(ungroup), throwsA(anything));
      expect(f.config.recovery.needsRefresh, isTrue);
      f.socket.onconnect('nova', null);
      await expectLater(f.config.recovery.beforeMutation(), throwsA(anything));
      expect(f.writes, 1);
      expect(f.config.recovery.blocksMutation, isFalse);
    });
    for (final campo in [
      'Operacao',
      'Todos',
      'Situacao',
      'ItemDestino',
      'Origens',
    ]) {
      test('$operation bloqueia recibo inválido $campo', () async {
        final f = GroupFixture(grouped: ungroup)
          ..adulterar = (r) {
            r[campo] = null;
          };
        await expectLater(f.act(ungroup), throwsA(anything));
        expect(f.writes, 1);
        expect(f.config.recovery.blocksMutation, isTrue);
      });
    }
    for (final reused in [1, 2]) {
      test(
        '$operation recusa carrinho $reused reutilizado mesmo com cadastro compatível',
        () async {
          final f = GroupFixture(grouped: ungroup);
          f.stages.add({
            ...f.stages[reused - 1],
            'CodCarrinhoPercurso': 11,
            'CodOrigem': 99,
            'Situacao': 'CANCELADA',
          });
          await expectLater(f.act(ungroup), throwsA(anything));
          expect(f.writes, 0);
        },
      );
    }
  }
  test('não agrupa entre documentos diferentes', () async {
    final f = GroupFixture();
    await expectLater(
      f.act(false, linhas: [f.view(2).copyWith(codOrigem: 99)]),
      throwsA(anything),
    );
    expect(f.writes, 0);
  });
  test(
    'não cria outro vínculo quando vínculo ativo informa CONFERIDO',
    () async {
      final f = GroupFixture(grouped: true);
      f.groups.single['Situacao'] = 'CONFERIDO';
      f.carts[1]['Situacao'] = 'CONFERIDO';
      f.stages[1]['Situacao'] = 'CONFERIDO';
      await expectLater(f.act(false), throwsA(anything));
      expect(f.writes, 0);
    },
  );
  test('recuperação bloqueia dois vínculos ativos do mesmo estágio', () async {
    final f = GroupFixture(grouped: true);
    f.groups.add({...f.groups.single, 'Item': '10'});
    await expectLater(
      CarrinhoRecoveryValidation.reloadAndValidate(
        codEmpresa: 1,
        codDocumento: 71,
        conferencia: true,
      ),
      throwsA(anything),
    );
    expect(f.writes, 0);
  });
}
