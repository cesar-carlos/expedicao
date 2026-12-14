import 'package:app_expedicao/src/repository/expedicao_separacao_item/salvar_carrinho_repository.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_consulta_model.dart';
import 'package:app_expedicao/src/service/carrinho_recovery_validation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_model.dart';
import 'package:app_expedicao/src/service/separar_services.dart';
import 'package:app_expedicao/src/service/carrinho_percurso_estagio_reabrir_service.dart';
import 'package:app_expedicao/src/service/carrinho_percurso_estagio_adicionar_service.dart';

import '../app/app_socket_recovery_test.dart' show MemorySocket;

void main() {
  late MemorySocket socket;
  late AppSocketConfig config;
  const documento = {
    'CodEmpresa': 1,
    'CodSepararEstoque': 71,
    'Origem': 'SE',
    'CodOrigem': 7,
    'CodTipoOperacaoExpedicao': 1,
    'TipoEntidade': 'C',
    'CodEntidade': 2,
    'NomeEntidade': 'Cliente',
    'CodPrioridade': 1,
    'Situacao': 'SEPARANDO',
  };
  const percurso = {
    'CodEmpresa': 1,
    'CodCarrinhoPercurso': 31,
    'Origem': 'SE',
    'CodOrigem': 71,
    'Situacao': 'EM SEPARACAO',
  };
  final etapa = {
    ...percurso,
    'CodPercursoEstagio': 8,
    'Item': '00001',
    'CodCarrinho': 4,
    'Situacao': 'SEPARADO',
    'DataInicio': '2026-12-14',
    'HoraInicio': '10:00:00',
    'CodUsuarioInicio': 7,
    'NomeUsuarioInicio': 'Teste',
  };
  const carro = {
    'CodEmpresa': 1,
    'CodCarrinho': 4,
    'Ativo': 'S',
    'Descricao': 'Teste',
    'CodigoBarras': '4',
    'Situacao': 'SEPARADO',
  };
  late List<Map<String, Object>> abertos;
  late String situacao;
  late String cadastro;
  late String estagio;
  late bool conflito;
  late bool recusarEstagio;
  late bool encerrarNoF6;
  List<String> escritas() => socket.sent
      .where((b) => b.containsKey('Mutation'))
      .map((b) => (b['event'] as String).split(' ').last)
      .toList();

  setUp(() {
    abertos = [percurso];
    situacao = 'SEPARANDO';
    cadastro = 'SEPARADO';
    estagio = 'SEPARADO';
    conflito = recusarEstagio = encerrarNoF6 = false;
    Get.testMode = true;
    socket = MemorySocket();
    config = AppSocketConfig(socketFactory: (_, _) => socket);
    config.initSocket();
    Get.put(config);
    Get.put(
      ProcessoExecutavelModel.empty().copyWith(
        codEmpresa: 1,
        origem: 'SE',
        codOrigem: 71,
        codUsuario: 7,
        nomeUsuario: 'Teste',
      ),
    );
    socket.onconnect('percurso', null);
    socket.respond = (body) {
      final event = (socket.sent.last['event'] as String).split(' ').last;
      if (body.containsKey('Mutation')) {
        if (event == 'carrinho.percurso.insert') {
          abertos = [percurso];
          if (conflito) {
            socket.reply(body, {
              'Error': ['[50092] Já existe percurso aberto.'],
            });
            return;
          }
          socket.reply(body, {
            'Mutation': [percurso],
          });
          return;
        }
        if (event == 'separar.update') situacao = 'SEPARANDO';
        if (event == 'carrinho.update') cadastro = 'EM SEPARACAO';
        if (event.contains('percurso.estagio.')) {
          if (recusarEstagio) {
            socket.reply(body, {
              'Error': ['[50092] Estágio alterado.'],
            });
            return;
          }
          estagio = 'SEPARANDO';
          if (encerrarNoF6) abertos = [];
          socket.reply(body, {
            'Mutation': [
              {...etapa, 'Situacao': estagio},
            ],
          });
          return;
        }
        socket.reply(body, {'Mutation': body['Mutation']});
        return;
      }
      final rows = switch (event) {
        'carrinho.percurso.select' => abertos,
        'separar.select' => [
          {...documento, 'Situacao': situacao},
        ],
        'carrinho.select' => [
          {...carro, 'Situacao': cadastro},
        ],
        'carrinho.percurso.estagio.select' => [
          {...etapa, 'Situacao': estagio},
        ],
        'expedicao.percurso.estagio.select' => [
          {
            'CodPercursoEstagio': 8,
            'Descricao': 'Separar',
            'Ativo': 'S',
            'Origem': 'SE',
            'Sequencia': 1,
          },
        ],
        _ => throw StateError(event),
      };
      socket.reply(body, {'Data': rows});
    };
  });
  tearDown(() {
    Get.reset();
  });
  Future<void> reabrir() => CarrinhoPercursoEstagioReabrirService(
    carrinho: ExpedicaoCarrinhoModel.fromJson(carro),
    carrinhoPercursoEstagio: ExpedicaoCarrinhoPercursoEstagioModel.fromJson(
      etapa,
    ),
  ).execute();
  Future<ExpedicaoCarrinhoPercursoModel> iniciar() =>
      SepararServices(ExpedicaoSepararModel.fromJson(documento)).iniciar();
  Future<ExpedicaoCarrinhoPercursoEstagioModel?> abrir() =>
      CarrinhoPercursoEstagioAdicionarService(
        carrinho: ExpedicaoCarrinhoModel.fromJson(carro),
        carrinhoPercurso: ExpedicaoCarrinhoPercursoModel.fromJson(percurso),
      ).execute();

  test('início usa filtro de aberto e não grava quando já existe', () async {
    expect((await iniciar()).codCarrinhoPercurso, 31);
    expect(
      {
        for (final p in socket.sent.first['Where'] as List)
          p['key']: p['value'],
      },
      {
        'CodEmpresa': 1,
        'Origem': 'SE',
        'CodOrigem': 71,
        'Situacao': 'EM SEPARACAO',
      },
    );
    expect(escritas(), isEmpty);
  });
  test('dois percursos abertos impedem a escolha arbitrária', () async {
    abertos = [
      percurso,
      {...percurso, 'CodCarrinhoPercurso': 32},
    ];
    await expectLater(iniciar(), throwsA(isA<AppError>()));
    expect(escritas(), isEmpty);
  });
  test(
    'histórico encerrado não autoriza iniciar documento finalizado',
    () async {
      abertos = [];
      situacao = 'SEPARADO';
      await expectLater(iniciar(), throwsA(isA<AppError>()));
      expect(escritas(), isEmpty);
    },
  );
  test('novo início cria uma vez e confirma o cabeçalho', () async {
    abertos = [];
    situacao = 'AGUARDANDO';
    await iniciar();
    expect(escritas(), ['carrinho.percurso.insert', 'separar.update']);
  });
  test(
    '50092 reconsulta o percurso do outro operador sem repetir insert',
    () async {
      abertos = [];
      conflito = true;
      expect((await iniciar()).codCarrinhoPercurso, 31);
      expect(escritas(), ['carrinho.percurso.insert']);
    },
  );
  for (final alteracao in [
    {'CodOrigem': 72},
    {'Origem': 'CO'},
    {'Situacao': 'SEPARADO'},
    {'CodCarrinhoPercurso': 32},
  ]) {
    test('F6 bloqueia percurso divergente $alteracao', () async {
      abertos = [
        {...percurso, ...alteracao},
      ];
      await expectLater(reabrir(), throwsA(isA<AppError>()));
      expect(escritas(), isEmpty);
    });
  }
  test('percurso maior usado antes nao bloqueia o atual', () async {
    final alvo = ExpedicaoCarrinhoPercursoEstagioModel.fromJson(etapa);
    socket.respond = (body) {
      socket.reply(body, {
        'Data': [
          {...etapa, 'CodCarrinhoPercurso': 91, 'HoraInicio': '09:59:59'},
          etapa,
        ],
      });
    };
    await CarrinhoRecoveryValidation.assertLatestStage(
      alvo,
      situacao: 'SEPARADO',
    );
    expect(escritas(), isEmpty);
  });
  test('releitura corrige historico transitorio sem escrita', () async {
    final alvo = ExpedicaoCarrinhoPercursoEstagioModel.fromJson(etapa);
    var chamadas = 0;
    socket.respond = (body) {
      socket.reply(body, {
        'Data': [
          if (++chamadas == 1) {...etapa, 'CodCarrinhoPercurso': 12} else etapa,
        ],
      });
    };
    await CarrinhoRecoveryValidation.assertLatestStage(
      alvo,
      situacao: 'SEPARADO',
    );
    expect(chamadas, 2);
    expect(escritas(), isEmpty);
  });
  test(
    'horarios iguais em percursos diferentes bloqueiam sem escrita',
    () async {
      final alvo = ExpedicaoCarrinhoPercursoEstagioModel.fromJson(etapa);
      socket.respond = (body) {
        socket.reply(body, {
          'Data': [
            etapa,
            {...etapa, 'CodCarrinhoPercurso': 12},
          ],
        });
      };
      await expectLater(
        CarrinhoRecoveryValidation.assertLatestStage(alvo),
        throwsA(isA<AppError>()),
      );
      expect(escritas(), isEmpty);
    },
  );
  test('F6 com percurso encerrado não cria outro', () async {
    abertos = [];
    await expectLater(reabrir(), throwsA(isA<AppError>()));
    expect(escritas(), isEmpty);
  });
  test('F6 válido confirma o estágio persistido', () async {
    await reabrir();
    expect(escritas(), ['carrinho.update', 'carrinho.percurso.estagio.update']);
    expect(estagio, 'SEPARANDO');
  });
  test('F12 concorrente após F6 bloqueia edição', () async {
    encerrarNoF6 = true;
    await expectLater(reabrir(), throwsA(isA<AppError>()));
    expect(config.recovery.needsRefresh, isTrue);
  });
  test('abertura não altera cadastro com percurso fechado', () async {
    abertos = [];
    cadastro = 'LIBERADO';
    await expectLater(abrir(), throwsA(isA<AppError>()));
    expect(escritas(), isEmpty);
  });
  test('abertura confirma o estágio inserido', () async {
    cadastro = 'LIBERADO';
    expect((await abrir())?.item, '00001');
    expect(escritas(), ['carrinho.update', 'carrinho.percurso.estagio.insert']);
  });
  test(
    'recusa após gravar cadastro exige reconciliação sem liberar carrinho',
    () async {
      recusarEstagio = true;
      await expectLater(reabrir(), throwsA(isA<AppError>()));
      expect(config.recovery.needsRefresh, isTrue);
      expect(escritas(), [
        'carrinho.update',
        'carrinho.percurso.estagio.update',
      ]);
    },
  );
  test(
    'reserva sem estágio não escapa da validação quando a grade está vazia',
    () async {
      socket.respond = (body) {
        final consulta = (socket.sent.last['event'] as String).endsWith(
          ' carrinho.select',
        );
        socket.reply(body, {
          'Data': consulta
              ? [
                  {...carro, 'Situacao': 'EM SEPARACAO'},
                ]
              : [],
        });
      };
      await expectLater(
        CarrinhoRecoveryValidation.reloadAndValidate(
          codEmpresa: 1,
          codDocumento: 71,
          conferencia: false,
          carrinhoEmAbertura: 4,
        ),
        throwsA(isA<AppError>()),
      );
      expect(escritas(), isEmpty);
    },
  );

  final aberta = ExpedicaoCarrinhoPercursoEstagioConsultaModel.fromJson({
    ...etapa,
    'Situacao': 'SEPARANDO',
    'NomeCarrinho': 'Teste',
    'CodigoBarrasCarrinho': '4',
    'CarrinhoAgrupador': 'N',
    'Ativo': 'S',
  });
  const chave = {
    'CodEmpresa': 1,
    'CodSepararEstoque': 71,
    'CodCarrinho': 4,
    'CodCarrinhoPercurso': 31,
    'ItemCarrinhoPercurso': '00001',
  };
  ExpedicaSeparacaoItemConsultaModel linha(
    String numero,
    String estado,
    String quantidade,
  ) => ExpedicaSeparacaoItemConsultaModel.fromJson({
    ...chave,
    'CodProduto': 5,
    'Item': numero,
    'Situacao': estado,
    'Quantidade': quantidade,
  });
  Future<void> salvar(List<ExpedicaSeparacaoItemConsultaModel> itens) =>
      SalvarCarrinhoRepository(config)
          .salvar(etapa: aberta, usuario: 7, confirmados: itens);
  final fisico = linha('3', 'SP', '7.0000');
  test('F12 envia um único conjunto completo e preserva FN e QE', () async {
    socket.respond = (body) => socket.reply(body, {
      'Mutation': [
        {...chave, 'Situacao': 'SEPARADO'},
      ],
    });
    await salvar([
      fisico,
      linha('4', 'QE', '3'),
      linha('5', 'FN', '0.125'),
      linha('6', 'CA', '1'),
    ]);
    expect(escritas(), ['separacao.carrinho.salvar']);
    expect(socket.sent.single['Mutation'], [
      {
        ...chave,
        'CodUsuario': 7,
        'Itens': [
          {
            'Item': '00003',
            'CodProduto': 5,
            'Situacao': 'SP',
            'Quantidade': '7.0000',
          },
          {
            'Item': '00004',
            'CodProduto': 5,
            'Situacao': 'QE',
            'Quantidade': '3.0000',
          },
          {
            'Item': '00005',
            'CodProduto': 5,
            'Situacao': 'FN',
            'Quantidade': '0.1250',
          },
        ],
      },
    ]);
  });
  test('F12 bloqueia conjunto inválido antes de enviar', () async {
    for (final itens in <List<ExpedicaSeparacaoItemConsultaModel>>[
      [],
      [linha('1', 'CA', '1')],
      [fisico, linha('00003', 'QE', '2')],
      [linha('0', 'SP', '1')],
      [linha('1', 'SP', '0')],
      [linha('2', 'SP', '1.00001')],
      [linha('2', 'PE', '1')],
      [fisico.copyWith(codCarrinhoPercurso: 32)],
      [fisico.copyWith(itemCarrinhoPercurso: '2')],
    ]) {
      await expectLater(salvar(itens), throwsA(isA<AppError>()));
    }
    expect(socket.sent, isEmpty);
  });
  for (final codigo in ['50090', '50091', '50092', 'NOT_FOUND']) {
    test('F12 não reenvia nem executa CRUD após $codigo', () async {
      socket.respond = (body) => socket.reply(body, {
        'Error': ['[$codigo] Recusa.'],
      });
      await expectLater(salvar([fisico]), throwsA(isA<AppError>()));
      expect(escritas(), ['separacao.carrinho.salvar']);
    });
  }
  test('F12 recibo de outro percurso exige releitura sem reenvio', () async {
    socket.respond = (body) => socket.reply(body, {
      'Mutation': [
        {...chave, 'CodCarrinhoPercurso': 32, 'Situacao': 'SEPARADO'},
      ],
    });
    await expectLater(salvar([fisico]), throwsA(isA<AppError>()));
    expect(config.recovery.needsRefresh, isTrue);
    expect(escritas(), ['separacao.carrinho.salvar']);
  });
  test(
    'F12 bloqueia uso anterior aberto mesmo com horário diferente',
    () async {
      socket.respond = (body) => socket.reply(body, {
        'Data': [
          {
            ...etapa,
            'CodCarrinhoPercurso': 91,
            'HoraInicio': '09:00:00',
            'Situacao': 'SEPARANDO',
          },
          etapa,
        ],
      });
      await expectLater(reabrir(), throwsA(isA<AppError>()));
      expect(escritas(), isEmpty);
    },
  );
  test('F12 desconectado após envio não repete a mutação', () async {
    socket.respond = (_) => socket.onclose('transport close');
    await expectLater(salvar([fisico]), throwsA(isA<AppError>()));
    expect(config.recovery.needsRefresh, isTrue);
    expect(escritas(), ['separacao.carrinho.salvar']);
  });
  test('F12 não aceita recibo sem estágio finalizado', () async {
    socket.respond = (body) => socket.reply(body, {
      'Mutation': [
        {...chave, 'Situacao': 'SEPARANDO'},
      ],
    });
    await expectLater(salvar([fisico]), throwsA(isA<AppError>()));
    expect(config.recovery.needsRefresh, isTrue);
    expect(escritas(), ['separacao.carrinho.salvar']);
  });
  test('empate no mesmo percurso compara o item numérico', () async {
    final anterior = ExpedicaoCarrinhoPercursoEstagioModel.fromJson({
      ...etapa,
      'Item': '9',
    });
    final ultimo = ExpedicaoCarrinhoPercursoEstagioModel.fromJson({
      ...etapa,
      'Item': '00010',
    });
    final rows = [ultimo, anterior];
    CarrinhoRecoveryValidation.ordenarHistorico(rows);
    expect(rows.last.item, '00010');
  });
  test('histórico com horário inválido bloqueia a gravação', () async {
    socket.respond = (body) => socket.reply(body, {
      'Data': [
        {...etapa, 'HoraInicio': '25:00:00'},
      ],
    });
    await expectLater(reabrir(), throwsA(isA<AppError>()));
    expect(escritas(), isEmpty);
  });
}
