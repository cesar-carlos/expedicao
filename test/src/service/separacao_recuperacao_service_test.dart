import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/service/carrinho_percurso_estagio_services.dart';
import 'package:app_expedicao/src/service/carrinho_recovery_validation.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/service/separacao_adicionar_item_service.dart';

import '../app/app_socket_recovery_test.dart' show MemorySocket;
import '../app/two_collectors_recovery_test.dart' show ServerFixture;
import 'carrinho_cadastro_recovery_test.dart' show stage;

void main() {
  late MemorySocket socket;
  late SeparacaoAdicionarItemService service;
  late List<Map<String, dynamic>> history;
  late List<Map<String, dynamic>> rows;
  late List<ExpedicaoSeparacaoItemModel> source;
  var inserts = 0;
  var failView = false;
  var failAfterInsert = false;
  var orderOverrides = <Map<String, dynamic>>[];
  setUp(() {
    Get.testMode = true;
    inserts = 0;
    failView = false;
    failAfterInsert = false;
    orderOverrides = [{}];
    socket = MemorySocket();
    final config = AppSocketConfig(socketFactory: (_, _) => socket);
    config.initSocket();
    config.recovery.register('documento', () async {
      expect(rows.where((row) => row['Situacao'] != 'CA'), hasLength(1));
    });
    Get.put(config);
    Get.put(ProcessoExecutavelModel.empty());
    socket.onconnect('recovery-test', null);
    history = [
      stage(item: '9', situation: 'CANCELADA').toJson(),
      stage(item: '10', situation: 'SEPARANDO').toJson(),
    ];
    final target = ExpedicaoCarrinhoPercursoEstagioConsultaModel.fromJson({
      ...history.last,
      'NomeCarrinho': 'Teste',
      'CodigoBarrasCarrinho': '4',
      'Ativo': 'S',
      'CarrinhoAgrupador': 'N',
    });
    service = SeparacaoAdicionarItemService(percursoEstagioConsulta: target);
    rows = [
      {
        ...ServerFixture('separacao.item').makeRow(1, 5, 'old'),
        'CodSepararEstoque': 71,
        'CodCarrinhoPercurso': 10,
        'ItemCarrinhoPercurso': '00009',
        'Situacao': 'CA',
      },
    ];
    source = rows.map(ExpedicaoSeparacaoItemModel.fromJson).toList();
    socket.respond = (body) {
      final event = (socket.sent.last['event'] as String).split(' ').last;
      if (event == 'separacao.item.insert') {
        inserts++;
        final row = {
          ...rows.first,
          ...Map<String, dynamic>.from(body['Mutation']),
          'Item': '${inserts + 1}',
        };
        rows.add(row);
        if (failAfterInsert) {
          socket.reply(body, {
            'Error': ['[50014] Falha ao atualizar total após INSERT.'],
          });
          return;
        }
        socket.reply(body, {'Mutation': row});
        return;
      }
      if (event == 'separacao.item.consulta' && failView) {
        socket.reply(body, {
          'Error': ['[50014] Falha simulada após gravação.'],
        });
        return;
      }
      final List<Map<String, dynamic>> result;
      switch (event) {
        case 'carrinho.percurso.estagio.select':
          result = history;
        case 'carrinho.select':
          result = [
            {
              'CodEmpresa': 1,
              'CodCarrinho': 4,
              'Descricao': 'Teste',
              'Ativo': 'S',
              'CodigoBarras': '4',
              'Situacao': 'EM SEPARACAO',
            },
          ];
        case 'separar.select':
          result = [
            {
              'CodEmpresa': 1,
              'CodSepararEstoque': 71,
              'Origem': 'PV',
              'CodOrigem': 1,
              'CodTipoOperacaoExpedicao': 1,
              'TipoEntidade': 'C',
              'CodEntidade': 1,
              'NomeEntidade': 'Teste',
              'Situacao': 'SEPARANDO',
              'Data': '2026-11-13',
              'CodPrioridade': 1,
            },
          ];
        case 'separar.item.select':
          result = [
            for (final overrides in orderOverrides)
              {
                'CodEmpresa': 1,
                'CodSepararEstoque': 71,
                'Item': '1',
                'Origem': 'PV',
                'CodOrigem': 1,
                'CodLocalArmazenagem': 1,
                'CodProduto': 123,
                'CodUnidadeMedida': 'UN',
                'Quantidade': '20',
                'QuantidadeInterna': '20',
                'QuantidadeExterna': '0',
                'QuantidadeSeparacao': '0',
                ...overrides,
              },
          ];
        case 'separacao.item.select':
          result = rows;
        case 'separacao.item.consulta':
          result = [rows.last];
        default:
          throw StateError('Consulta inesperada: $event');
      }
      socket.reply(body, {'Data': result});
    };
  });
  tearDown(() {
    Get.reset();
  });
  test('F11 repetido relê destino e não copia novamente', () async {
    expect(await service.addRecuperados(source), hasLength(1));
    expect(await service.addRecuperados(source), isEmpty);
    expect(inserts, 1);
  });
  const orders = [
    [0, 1, 2],
    [0, 2, 1],
    [1, 0, 2],
    [1, 2, 0],
    [2, 0, 1],
    [2, 1, 0],
  ];
  for (final order in orders) {
    test(
      'histórico $order identifica origem e destino numericamente',
      () async {
        final stages = [
          stage(percurso: 9, item: '999', document: 70).toJson(),
          stage(item: '00009', situation: 'CANCELADA').toJson(),
          stage(item: '10', situation: 'SEPARANDO').toJson(),
        ];
        history = [for (final index in order) stages[index]];

        // Caminho usado pelo F11 inicial e pela seleção do penúltimo estágio.
        final sorted = await CarrinhoPercursoEstagioServices().select(
          QueryBuilder().equals('CodEmpresa', 1).equals('CodCarrinho', 4),
        );
        expect(sorted.map((row) => '${row.codCarrinhoPercurso}/${row.item}'), [
          '9/999',
          '10/00009',
          '10/10',
        ]);
        await CarrinhoRecoveryValidation.assertLatestStage(sorted.last);

        // A cópia consulta novamente a mesma resposta fora de ordem.
        final copied = await service.addRecuperados(source);
        expect(copied.single.quantidade, 5);
        expect(copied.single.codCarrinhoPercurso, 10);
        expect(int.parse(copied.single.itemCarrinhoPercurso), 10);
        expect(inserts, 1);
      },
    );
    for (final newRoute in [false, true]) {
      test(
        'reutilização fora de ordem $order, novo percurso: $newRoute',
        () async {
          final stages = [
            ...history,
            stage(
              percurso: newRoute ? 11 : 10,
              item: newRoute ? '1' : '11',
              document: 72,
              situation: 'SEPARANDO',
            ).toJson(),
          ];
          history = [for (final index in order) stages[index]];
          final before = rows
              .map((row) => Map<String, dynamic>.from(row))
              .toList();
          await expectLater(
            service.addRecuperados(source),
            throwsA(isA<AppError>()),
          );
          await expectLater(
            CarrinhoRecoveryValidation.assertLatestStage(
              stage(item: '10', situation: 'SEPARANDO'),
            ),
            throwsA(isA<AppError>()),
          );
          expect(inserts, 0);
          expect(rows, before);
          expect(
            socket.sent.where(
              (request) =>
                  (request['event'] as String).endsWith('.insert') ||
                  (request['event'] as String).endsWith('.update') ||
                  (request['event'] as String).endsWith('.delete'),
            ),
            isEmpty,
          );
        },
      );
    }
  }
  test(
    'nova tentativa relê histórico e detecta reutilização posterior',
    () async {
      expect(await service.addRecuperados(source), hasLength(1));
      history.insert(
        0,
        stage(percurso: 11, document: 72, situation: 'SEPARANDO').toJson(),
      );
      await expectLater(
        service.addRecuperados(source),
        throwsA(isA<AppError>()),
      );
      expect(inserts, 1);
      expect(rows.where((row) => row['Situacao'] != 'CA'), hasLength(1));
    },
  );
  test('soma linhas repetidas e desconta outros carrinhos uma vez', () async {
    orderOverrides = [
      {'Item': '1', 'Quantidade': '5'},
      {'Item': '2', 'Quantidade': '5'},
    ];
    rows.first['Quantidade'] = '10';
    rows.add({
      ...rows.first,
      'Item': '99',
      'ItemCarrinhoPercurso': '00008',
      'Situacao': 'SP',
      'Quantidade': '3',
    });
    final result = await service.addRecuperados(source);
    expect(result.single.quantidade, 7);
    expect(await service.addRecuperados(source), isEmpty);
    expect(inserts, 1);
  });
  test('unidades diferentes não aumentam o saldo recuperável', () async {
    orderOverrides = [
      {'Quantidade': '2'},
      {'Item': '2', 'Quantidade': '100', 'CodUnidadeMedida': 'CX'},
    ];
    expect((await service.addRecuperados(source)).single.quantidade, 2);
  });
  for (final reverse in [false, true]) {
    test('setores mistos recusam sem depender da ordem: $reverse', () async {
      Get.find<ProcessoExecutavelModel>().codSetorEstoque = 1;
      orderOverrides = [
        {'Item': '1', 'CodSetorEstoque': 1},
        {'Item': '2', 'CodSetorEstoque': 2},
      ];
      if (reverse) orderOverrides = orderOverrides.reversed.toList();
      await expectLater(service.addRecuperados(source), throwsException);
      expect(inserts, 0);
      expect(Get.find<AppSocketConfig>().recovery.blocksMutation, isFalse);
    });
  }
  test('usuário sem restrição recupera soma de setores diferentes', () async {
    rows.first['Quantidade'] = '10';
    orderOverrides = [
      {'Item': '1', 'Quantidade': '5', 'CodSetorEstoque': 1},
      {'Item': '2', 'Quantidade': '5', 'CodSetorEstoque': 2},
    ];
    expect((await service.addRecuperados(source)).single.quantidade, 10);
  });
  test('erro de negócio no primeiro INSERT exige recarga e não duplica na retomada', () async {
    failAfterInsert = true;
    await expectLater(service.addRecuperados(source), throwsException);
    expect(Get.find<AppSocketConfig>().recovery.needsRefresh, isTrue);
    expect(inserts, 1);
    failAfterInsert = false;
    await expectLater(service.addRecuperados(source), throwsException);
    expect(Get.find<AppSocketConfig>().recovery.needsRefresh, isFalse);
    expect(inserts, 1);
    expect(await service.addRecuperados(source), isEmpty);
    expect(inserts, 1);
  });
  test('cancelamento parcial recusa antes de inserir', () async {
    rows.first['Situacao'] = 'SP';
    await expectLater(service.addRecuperados(source), throwsException);
    expect(inserts, 0);
  });
  test('reutilização em outro documento recusa antes de inserir', () async {
    history.add(
      stage(percurso: 11, document: 72, situation: 'SEPARANDO').toJson(),
    );
    await expectLater(service.addRecuperados(source), throwsException);
    expect(inserts, 0);
  });
  test(
    'falha de leitura após commit exige revisão e retomada não duplica',
    () async {
      failView = true;
      await expectLater(service.addRecuperados(source), throwsException);
      expect(inserts, 1);
      failView = false;
      await expectLater(service.addRecuperados(source), throwsException);
      expect(await service.addRecuperados(source), isEmpty);
      expect(inserts, 1);
    },
  );
}
