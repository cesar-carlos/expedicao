import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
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
