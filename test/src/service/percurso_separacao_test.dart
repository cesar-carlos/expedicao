import 'dart:io';
import 'package:app_expedicao/src/repository/expedicao_carrinho_percurso/carrinho_percurso_repository.dart';
import 'package:app_expedicao/src/service/separacao_adicionar_item_service.dart';
import 'package:app_expedicao/src/repository/expedicao_cancelamento/cancelamento_carrinho_separacao_repository.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_model.dart';
import 'package:app_expedicao/src/service/separacao_reabrir_item_service.dart';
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

class _SocketBipagem extends AppSocketConfig {
  _SocketBipagem(MemorySocket socket): super(socketFactory: (_,_)=>socket);
  @override
  String get servidor=>'http://teste';
}

void main() {
  late Directory temporario;
  void prepararDisco(){
    temporario=Directory.systemTemp.createTempSync('bipagem-');
    addTearDown(()=>temporario.delete(recursive:true));
  }
  Map<String,dynamic> recibo(Map<String,dynamic> body) => {
    'Session':body['Session'],'ResponseIn':body['ResponseIn'],
    'Mutation':[{...(body['Mutation'] as List).single as Map,'Item':'00004'}]
  };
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
  final versao = 'AB12' * 16;
  late bool recusarEstagio;
  late bool encerrarNoF6;
  Map<String, Object> leitura(String item, String estado, String qtd) => {
    'CodEmpresa': 1,
    'CodSepararEstoque': 71,
    'CodCarrinhoPercurso': 31,
    'ItemCarrinhoPercurso': '00001',
    'Item': item,
    'CodProduto': 5,
    'CodUnidadeMedida': 'UN',
    'Quantidade': qtd,
    'Situacao': estado,
    'SessionId': 'sessao',
    'CodSeparador': 7,
    'NomeSeparador': 'Teste',
    'DataSeparacao': '2026-12-14',
    'HoraSeparacao': '10:02:00',
  };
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
    config = _SocketBipagem(socket);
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
        if (event == 'separacao.iniciar') {
          if (conflito) {
            socket.reply(body, {
              'Error': ['[50092] Percurso divergente.'],
            });
            return;
          }
          situacao = 'SEPARANDO';
          abertos = [percurso];
          socket.reply(body, {
            'Mutation': [
              {
                ...(body['Mutation'] as List).single as Map,
                'CodCarrinhoPercurso': 31,
                'Situacao': situacao,
              },
            ],
          });
          return;
        }
        if (event == 'separacao.carrinho.abrir' ||
            event == 'separacao.carrinho.reabrir') {
          if (recusarEstagio) {
            socket.reply(body, {
              'Error': ['[50092] Estágio alterado.'],
            });
            return;
          }
          cadastro = 'EM SEPARACAO';
          estagio = 'SEPARANDO';
          if (encerrarNoF6) abertos = [];
          socket.reply(body, {
            'Mutation': [
              {
                'CodEmpresa': 1,
                'CodSepararEstoque': 71,
                'CodCarrinho': 4,
                'CodCarrinhoPercurso': 31,
                'ItemCarrinhoPercurso': '00001',
                'Situacao': estagio,
              },
            ],
          });
          return;
        }
        socket.reply(body, {'Mutation': body['Mutation']});
        return;
      }
      final rows = switch (event) {
        'separacao.carrinho.contexto' => [
          {'CodEmpresa': 1, 'CodCarrinho': 4, 'VersaoCarrinho': versao},
        ],
        'separacao.item.select' => [
          leitura('00001', estagio == 'SEPARADO' ? 'FN' : 'SP', '7.0000'),
          leitura('00002', 'QE', '3.0000'),
          leitura('00003', 'CA', '1.0000'),
        ],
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

  test(
    'início confirma o percurso existente no comando transacional',
    () async {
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
      expect(escritas(), ['separacao.iniciar']);
      expect(
        socket.sent.singleWhere((e) => e.containsKey('Mutation'))['Mutation'],
        [
          {
            'CodEmpresa': 1,
            'CodSepararEstoque': 71,
            'CodUsuario': 7,
            'CodSetorEstoque': 0,
          },
        ],
      );
    },
  );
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
  test('percurso SE não pode ser iniciado pelo CRUD legado', () async {
    await expectLater(
      CarrinhoPercursoRepository().insert(
        ExpedicaoCarrinhoPercursoModel.fromJson(percurso),
      ),
      throwsA(isA<AppError>()),
    );
    expect(socket.sent, isEmpty);
  });

  test(
    'F4 revalida a reserva antes de iniciar e novamente antes de abrir',
    () async {
      final monitor = config.monitorarSE(1, 71, () {}, () {});
      final normal = socket.respond!;
      abertos = [];
      situacao = 'AGUARDANDO';
      var consultas = 0;
      socket.respond = (body) {
        if (socket.sent.last['event'] !=
            'percurso separacao.cancelamento.consulta') {
          return normal(body);
        }
        final reservado = ++consultas == 3;
        socket.reply(body, {
          'Data': [
            {
              'CodEmpresa': 1,
              'CodSepararEstoque': 71,
              'Situacao': situacao,
              'Bloqueado': reservado,
              'SegundosRestantes': reservado ? 10 : 0,
            },
          ],
        });
      };
      await monitor.consultar();
      await iniciar();
      cadastro = 'LIBERADO';
      await expectLater(abrir(), throwsA(isA<AppError>()));
      expect(monitor.bloqueado, isTrue);
      expect(consultas, 3);
      expect(escritas(), ['separacao.iniciar']);
      config.removerMonitorSE(monitor);
    },
  );

  test('novo início cria uma vez e confirma o cabeçalho', () async {
    abertos = [];
    situacao = 'AGUARDANDO';
    Get.find<ProcessoExecutavelModel>().codSetorEstoque = 8;
    expect((await iniciar()).codCarrinhoPercurso, 31);
    expect(escritas(), ['separacao.iniciar']);
    final pedido = socket.sent.singleWhere((e) => e.containsKey('Mutation'));
    expect(pedido['Mutation'], [
      {
        'CodEmpresa': 1,
        'CodSepararEstoque': 71,
        'CodUsuario': 7,
        'CodSetorEstoque': 8,
      },
    ]);
    expect(pedido['Session'], 'percurso');
    expect(pedido['ResponseIn'], isNotEmpty);
    expect(socket.sent.last['event'], 'percurso carrinho.percurso.select');
  });
  test(
    '50092 exige nova ação sem tentar completar o início por CRUD',
    () async {
      abertos = [];
      situacao = 'AGUARDANDO';
      conflito = true;
      await expectLater(iniciar(), throwsA(isA<AppError>()));
      expect(escritas(), ['separacao.iniciar']);
    },
  );
  test('SEPARANDO sem percurso não cria outro', () async {
    abertos = [];
    await expectLater(iniciar(), throwsA(isA<AppError>()));
    expect(escritas(), isEmpty);
  });
  for (final divergencia in [
    <String, dynamic>{'CodCarrinhoPercurso': 0},
    {'CodUsuario': 7.0},
    {'CodSetorEstoque': 9},
    {'Situacao': 'CANCELADA'},
    {'CampoExtra': 1},
    {'CodCarrinhoPercurso': 32},
  ]) {
    test(
      'início não abre o carrinho com recibo divergente $divergencia',
      () async {
        final normal = socket.respond!;
        socket.respond = (body) {
          if (!body.containsKey('Mutation')) return normal(body);
          socket.reply(body, {
            'Mutation': [
              {
                ...(body['Mutation'] as List).single as Map,
                'CodCarrinhoPercurso': 31,
                'Situacao': 'SEPARANDO',
                ...divergencia,
              },
            ],
          });
        };
        await expectLater(iniciar(), throwsA(isA<AppError>()));
        expect(escritas(), ['separacao.iniciar']);
        expect(config.recovery.needsRefresh, isTrue);
      },
    );
  }
  test(
    'perda de resposta do início bloqueia a abertura sem repetir a gravação',
    () async {
      final normal = socket.respond!;
      socket.respond = (body) {
        if (!body.containsKey('Mutation')) return normal(body);
        socket.onclose('transport close');
      };
      await expectLater(iniciar(), throwsA(isA<AppError>()));
      expect(escritas(), ['separacao.iniciar']);
      expect(config.recovery.needsRefresh, isTrue);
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
  for (final invalida in ['a' * 64, 'A' * 63, 'G' * 64, 'A' * 65]) {
    test('versão inválida bloqueia abertura: $invalida', () async {
      cadastro = 'LIBERADO';
      final responder = socket.respond!;
      socket.respond = (body) {
        if (socket.sent.last['event'].endsWith(' carrinho.select')) {
          responder(body);
        } else if (socket.sent.last['event'].endsWith(
          ' separacao.carrinho.contexto',
        )) {
          socket.reply(body, {
            'Data': [
              {'CodEmpresa': 1, 'CodCarrinho': 4, 'VersaoCarrinho': invalida},
            ],
          });
        } else {
          responder(body);
        }
      };
      await expectLater(abrir(), throwsA(isA<AppError>()));
      expect(escritas(), isEmpty);
    });
  }
  test('duas aberturas simultâneas emitem um único comando', () async {
    cadastro = 'LIBERADO';
    final primeira = abrir();
    await expectLater(abrir(), throwsA(isA<AppError>()));
    expect((await primeira)?.item, '00001');
    expect(escritas(), ['separacao.carrinho.abrir']);
  });
  test('cadastro ocupado impede abertura antes do comando', () async {
    await expectLater(abrir(), throwsA(isA<AppError>()));
    expect(escritas(), isEmpty);
  });
  for (final erro in ['desconexão', 'outro estágio', '50090', '50092']) {
    test('F6 sem confirmação não repete nem complementa: $erro', () async {
      final responder = socket.respond!;
      socket.respond = (body) {
        if (!body.containsKey('Mutation')) {
          responder(body);
        } else if (erro == 'desconexão') {
          socket.onclose('transport close');
        } else if (erro == 'outro estágio') {
          socket.reply(body, {
            'Mutation': [
              {
                'CodEmpresa': 1,
                'CodSepararEstoque': 71,
                'CodCarrinho': 4,
                'CodCarrinhoPercurso': 31,
                'ItemCarrinhoPercurso': '00002',
                'Situacao': 'SEPARANDO',
              },
            ],
          });
        } else {
          socket.reply(body, {
            'Error': ['[$erro] Operação recusada.'],
          });
        }
      };
      await expectLater(reabrir(), throwsA(isA<AppError>()));
      if (erro == 'desconexão' || erro == 'outro estágio') {
        expect(config.recovery.needsRefresh, isTrue);
        if (erro == 'desconexão') socket.onconnect('nova', null);
        await expectLater(reabrir(), throwsA(isA<AppError>()));
      }
      expect(escritas(), ['separacao.carrinho.reabrir']);
    });
  }
  test('F6 válido confirma o estágio persistido', () async {
    await reabrir();
    expect(escritas(), ['separacao.carrinho.reabrir']);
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
    expect(escritas(), ['separacao.carrinho.abrir']);
  });
  test('F6 recusado não grava cadastro nem repete o comando', () async {
    recusarEstagio = true;
    await expectLater(reabrir(), throwsA(isA<AppError>()));
    expect(cadastro, 'SEPARADO');
    expect(escritas(), ['separacao.carrinho.reabrir']);
  });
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
  const uuidTentativa = 'aa13f804-c2d3-48dd-9b39-732d059ef270';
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
      SalvarCarrinhoRepository(config).salvar(
        etapa: aberta,
        usuario: 7,
        operacao: uuidTentativa,
        versaoEdicao: 'B' * 64,
        confirmados: itens,
      );
  for (final f6 in [false, true]) {
    test('contexto e comando exatos, F6=$f6', () async {
      if (f6) {
        await reabrir();
      } else {
        cadastro = 'LIBERADO';
        await abrir();
      }
      final contexto = socket.sent.singleWhere(
        (b) => b['event'].endsWith(' separacao.carrinho.contexto'),
      );
      expect(contexto['Where'], [
        {'key': 'CodEmpresa', 'value': 1},
        {'key': 'CodCarrinho', 'value': 4},
      ]);
      expect(
        socket.sent.singleWhere((b) => b.containsKey('Mutation'))['Mutation'],
        [
          {
            'CodEmpresa': 1,
            'CodSepararEstoque': 71,
            'CodCarrinho': 4,
            'CodCarrinhoPercurso': 31,
            'CodUsuario': 7,
            'VersaoCarrinho': versao,
            if (f6) 'ItemCarrinhoPercurso': '00001',
          },
        ],
      );
    });
  }
  final original = ExpedicaoCarrinhoPercursoEstagioModel.fromJson(etapa);
  final fn = ExpedicaoSeparacaoItemModel.fromJson(
    leitura('3', 'FN', '99999999999999.0001'),
  );
  final sp = fn.copyWith(situacao: 'SP');
  final qe = ExpedicaoSeparacaoItemModel.fromJson(leitura('4', 'QE', '3'));
  final ca = ExpedicaoSeparacaoItemModel.fromJson(leitura('5', 'CA', '1'));
  final foto = SeparacaoReabrirItemService(original, [fn, qe, ca]);
  test('F6 aceita conversão exata FN para SP e preserva QE e CA', () {
    foto.conferir([ca, sp, qe]);
    SeparacaoReabrirItemService(original, [qe, ca]).conferir([qe, ca]);
    expect(
      () => SeparacaoReabrirItemService(original, [ca]),
      throwsA(isA<AppError>()),
    );
    expect(
      () => SeparacaoReabrirItemService(original, [sp]),
      throwsA(isA<AppError>()),
    );
    final outraQtd = ExpedicaoSeparacaoItemModel.fromJson(
      leitura('3', 'SP', '99999999999999.0002'),
    );
    for (final itens in [
      [fn, qe, ca],
      [sp, ca],
      [sp, qe],
      [sp, qe, ca, ca],
      [outraQtd, qe, ca],
      [sp, qe.copyWith(quantidade: 3.0001), ca],
      [sp.copyWith(codSeparador: 9), qe, ca],
      [sp.copyWith(codUnidadeMedida: 'CX'), qe, ca],
      [sp, qe, ca.copyWith(sessionId: 'outra')],
      [sp.copyWith(itemCarrinhoPercurso: '00002'), qe, ca],
      [sp.copyWith(codSepararEstoque: 72), qe, ca],
    ]) {
      expect(() => foto.conferir(itens), throwsA(isA<AppError>()));
    }
  });
  test('F6 recusa sobra de fechamento ou início alterado', () {
    final ativo = original.reabrir();
    for (final invalido in [
      ativo.copyWith(codUsuarioFinalizacao: 7),
      ativo.copyWith(horaInicio: '11:00:00'),
      ativo.copyWith(dataFinalizacao: DateTime(2026)),
    ]) {
      expect(() => foto.conferirEstagio(invalido), throwsA(isA<AppError>()));
    }
  });
  test(
    'F6 duplo clique e novo F12 usam apenas os comandos transacionais',
    () async {
      final operacao = reabrir();
      await expectLater(reabrir(), throwsA(isA<AppError>()));
      await operacao;
      socket.respond = (body) => socket.reply(body, {
        'Session': body['Session'],
        'Mutation': [
          {
            ...chave,
            'Operacao': uuidTentativa.toUpperCase(),
            'CodUsuario': 7,
            'Situacao': 'SEPARADO',
          },
        ],
      });
      await salvar([linha('1', 'SP', '7'), linha('2', 'QE', '3')]);
      expect(escritas(), [
        'separacao.carrinho.reabrir',
        'separacao.carrinho.salvar',
      ]);
    },
  );
  test('F6 com cancelamento sem CRUD complementar', () async {
    final responder = socket.respond!;
    socket.respond = (body) {
      if (socket.sent.last['event'].endsWith(' separacao.item.select')) {
        socket.reply(body, {
          'Data': [
            leitura('00001', estagio == 'SEPARADO' ? 'FN' : 'SP', '7.0000'),
          ],
        });
      } else {
        responder(body);
      }
    };
    await reabrir();
    socket.respond = (body) => socket.reply(body, {
      'Session': body['Session'],
      'Mutation': [
        {
          ...chave,
          'Operacao': uuidTentativa.toUpperCase(),
          'CodUsuario': 7,
          'Situacao': 'CANCELADA',
        },
      ],
    });
    await CancelamentoCarrinhoSeparacaoRepository().cancelar(
      etapa: aberta,
      usuario: 7,
      operacao: uuidTentativa,
      versaoEdicao: 'B' * 64,
      faltas: [],
    );
    expect(escritas(), [
      'separacao.carrinho.reabrir',
      'separacao.carrinho.cancelar',
    ]);
  });
  test('F6 com recibo e releitura incompleta exige conferir novamente o estágio aberto', () async {
    config.recovery.register('grade', () async {});
    final responder = socket.respond!;
    socket.respond = (body) {
      if (estagio == 'SEPARANDO' &&
          socket.sent.last['event'].endsWith(' separacao.item.select')) {
        socket.reply(body, {
          'Data': [leitura('00001', 'SP', '7.0000')],
        });
      } else {
        responder(body);
      }
    };
    await expectLater(reabrir(), throwsA(isA<AppError>()));
    await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
    socket.respond = responder;
    await config.recovery.refresh();
    expect(config.recovery.needsRefresh, isFalse);
    expect(escritas(), ['separacao.carrinho.reabrir']);
  });
  const saldo = {
    'CodEmpresa': 1,
    'CodSepararEstoque': 71,
    'Item': '00020',
    'Origem': 'OB',
    'CodOrigem': 2,
    'CodProduto': 5,
    'NomeProduto': 'Teste',
    'Ativo': 'S',
    'CodTipoProduto': 'PA',
    'CodUnidadeMedida': 'UN',
    'NomeUnidadeMedida': 'Unidade',
    'CodGrupoProduto': 1,
    'NomeGrupoProduto': 'Grupo',
    'CodLocalArmazenagem': 1,
    'NomeLocaArmazenagem': 'Local',
    'Quantidade': '99999999999999.0004',
    'QuantidadeInterna': '99999999999999.0004',
    'QuantidadeExterna': '0.0000',
    'QuantidadeSeparacao': '99999999999999.0002',
    'QuantidadeFaltaEstoque': '0.0001',
  };

  const cobertura = {
    'Data': [
      {
        'CodEmpresa': 1,
        'CodSepararEstoque': 71,
        'Item': '00020',
        'CodProduto': 5,
        'CodUnidadeMedida': 'UN',
        'Falta': '0.0001',
      },
    ],
  };

  test('aviso SP exige a separação, o carrinho e o estágio exatos', () async {
    await reabrir();
    final filtro = SeparacaoAdicionarItemService(
      percursoEstagioConsulta: aberta,
    );
    bool aceita(Map<String, Object?> campos) => filtro.aceitaLeitura(
      ExpedicaSeparacaoItemConsultaModel.fromJson({
        ...leitura('00004', 'SP', '1.0000'),
        'CodCarrinho': 4,
        ...campos,
      }),
    );
    expect(aceita({'ItemCarrinhoPercurso': 1}), isTrue);
    for (final campo in [
      {'CodEmpresa': 2},
      {'CodSepararEstoque': 72},
      {'CodCarrinho': 8},
      {'CodCarrinhoPercurso': 32},
      {'ItemCarrinhoPercurso': '00002'},
      {'ItemCarrinhoPercurso': null},
      {'Situacao': 'CA'},
    ]) {
      expect(aceita(campo), isFalse, reason: campo.toString());
    }
  });

  for (final caso in [
    'ausente',
    'outro item',
    'duplicado',
    'saldo menor',
    'aviso concorrente',
  ]) {
    test(
      'bipagem mantém pendência se saldo inválido ou desatualizado ($caso)',
      () async {
        prepararDisco();
        await reabrir();
        socket.respond = (body) {
          if (body.containsKey('Mutation')) {
            socket.reply(body, recibo(body));
          } else if (socket.sent.last['event'].endsWith(
            ' separacao.item.consulta',
          )) {
            socket.reply(body, {
              'Data': [
                {...leitura('00004', 'SP', '1.0000'), 'CodCarrinho': 4},
              ],
            });
          } else if (socket.sent.last['event'].endsWith(
            ' separacao.falta.cobertura',
          )) {
            socket.reply(body, cobertura);
          } else {
            socket.reply(body, {
              'Data': [
                if (caso != 'ausente')
                  {
                    ...saldo,
                    if (caso == 'outro item') 'Item': '00021',
                    if (caso == 'saldo menor') 'QuantidadeSeparacao': '0.9999',
                  },
                if (caso == 'duplicado') saldo,
              ],
            });
          }
        };
        await expectLater(
          SeparacaoAdicionarItemService(
            percursoEstagioConsulta: aberta,
            diretorio: temporario,
          ).add(
            itemDemanda: '00020',
            codProduto: 5,
            codUnidadeMedida: 'UN',
            quantidade: '1.0000',
            linhaAtual: () => caso != 'aviso concorrente',
          ),
          throwsA(isA<AppError>()),
        );
        expect(config.recovery.needsRefresh, isTrue);
        expect(
          temporario
              .listSync(recursive: true)
              .where((f) => f.path.endsWith('.leitura')),
          hasLength(1),
        );
        expect(escritas(), [
          'separacao.carrinho.reabrir',
          'separacao.item.bipar',
        ]);
      },
    );
  }

  test(
    'bipagem recusa a releitura arredondada e não repete o insert',
    () async {
      prepararDisco();
      await reabrir();
      socket.respond = (body) {
        socket.reply(
          body,
          body.containsKey('Mutation')
              ? recibo(body)
              : {
                  'Data': [
                    {
                      ...leitura('00004', 'SP', '99999999999999.0000'),
                      'CodCarrinho': 4,
                    },
                  ],
                },
        );
      };
      await expectLater(
        SeparacaoAdicionarItemService(
          percursoEstagioConsulta: aberta,
          diretorio: temporario,
        ).add(
          itemDemanda: '00020',
          codProduto: 5,
          codUnidadeMedida: 'UN',
          quantidade: '99999999999999.0001',
        ),
        throwsA(isA<AppError>()),
      );
      expect(config.recovery.needsRefresh, isTrue);
      expect(escritas(), [
        'separacao.carrinho.reabrir',
        'separacao.item.bipar',
      ]);
    },
  );

  test('F6 permite nova bipagem SP no estágio reaberto', () async {
    await reabrir();
    prepararDisco();
    var atualizou = false;
    config.recovery.register('grade', () async {},
      confereSaldo: (linha) => atualizou && linha['Item'] == '00020');
    final nova = leitura('00004', 'SP', '99999999999999.0001');
    socket.respond = (body) {
      final evento = socket.sent.last['event'] as String;
      if (evento.endsWith(' separacao.item.bipar')) {
        final comando = (body['Mutation'] as List).single as Map;
        expect(comando.length, 10);
        expect(comando['Quantidade'], '99999999999999.0001');
        expect(comando['ItemCarrinhoPercurso'], '00001');
        socket.reply(body, recibo(body));
      } else if (evento.endsWith(' separacao.falta.cobertura')) {
        socket.reply(body, cobertura);
      } else if (evento.endsWith(' separar.item.consulta')) {
        expect(body['Where'], [
          {'key': 'CodEmpresa', 'operator': '=', 'value': 1},
          {'key': 'CodSepararEstoque', 'operator': '=', 'value': 71},
          {'key': 'CodProduto', 'operator': '=', 'value': 5},
        ]);
        socket.reply(body, {
          'Data': [saldo],
        });
      } else {
        expect(evento, endsWith(' separacao.item.consulta'));
        socket.reply(body, {
          'Data': [
            {...nova, 'CodCarrinho': 4},
          ],
        });
      }
    };
    final lida =
        await SeparacaoAdicionarItemService(
          diretorio: temporario,
          percursoEstagioConsulta: aberta,
        ).add(
          atualizarGrades: (leitura, saldo) {
            expect(temporario.listSync(recursive: true)
                .where((e) => e.path.endsWith('.leitura')), hasLength(1));
            atualizou = true;
          },
          itemDemanda: '00020',
          codProduto: 5,
          codUnidadeMedida: 'UN',
          quantidade: '99999999999999.0001',
        );
    expect(lida.leitura.situacao, 'SP');
    expect(lida.saldo.saldoEscala4, 1);
    expect(lida.saldo.fisicoEscala4, lida.leitura.quantidadeEscala4 + 1);
    expect(lida.saldo.faltaEscala4, 1);
    expect(escritas(), ['separacao.carrinho.reabrir', 'separacao.item.bipar']);
  });

  test(
    'releitura remota impede estágio aberto com resíduos de fechamento',
    () async {
      socket.respond = (body) => socket.reply(body, {
        'Data': [
          {...etapa, 'Situacao': 'SEPARANDO', 'CodUsuarioFinalizacao': 7},
        ],
      });
      await expectLater(
        CarrinhoRecoveryValidation.reloadAndValidate(
          codEmpresa: 1,
          codDocumento: 71,
          conferencia: false,
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.toString(),
            'causa',
            contains('dados de finalização'),
          ),
        ),
      );
      expect(escritas(), isEmpty);
    },
  );

  for (final gravou in [true, false]) {
    test(
      'F6 sem resposta confere estágio e leituras, sem replay, commit=$gravou',
      () async {
        config.recovery.register('grade', () async {});
        final responder = socket.respond!;
        var divergente = gravou;
        socket.respond = (body) {
          if (body.containsKey('Mutation')) {
            if (gravou) {
              cadastro = 'EM SEPARACAO';
              estagio = 'SEPARANDO';
            }
            socket.onclose('transport close');
          } else if (divergente &&
              estagio == 'SEPARANDO' &&
              socket.sent.last['event'].endsWith(' separacao.item.select')) {
            socket.reply(body, {
              'Data': [leitura('00001', 'SP', '7.0000')],
            });
          } else {
            responder(body);
          }
        };
        await expectLater(reabrir(), throwsA(isA<AppError>()));
        socket.onconnect('nova', null);
        if (gravou) {
          await expectLater(
            config.recovery.refresh(),
            throwsA(isA<AppError>()),
          );
          expect(config.recovery.blocksMutation, isTrue);
          divergente = false;
        }
        await config.recovery.refresh();
        expect(config.recovery.needsRefresh, isFalse);
        await expectLater(reabrir(), throwsA(isA<AppError>()));
        expect(escritas(), ['separacao.carrinho.reabrir']);
      },
    );
  }
  final fisico = linha('3', 'SP', '7.0000');
  test('F12 envia um único conjunto completo e preserva FN e QE', () async {
    socket.respond = (body) => socket.reply(body, {
      'Session': body['Session'],
      'Mutation': [
        {
          ...chave,
          'Operacao': uuidTentativa.toUpperCase(),
          'CodUsuario': 7,
          'Situacao': 'SEPARADO',
        },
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
        'Operacao': uuidTentativa,
        'VersaoEdicao': 'B' * 64,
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
  test(
    'F12 envia as quatro casas originais sem arredondamento binário',
    () async {
      socket.respond = (body) => socket.reply(body, {
        'Session': body['Session'],
        'Mutation': [
          {
            ...chave,
            'Operacao': uuidTentativa.toUpperCase(),
            'CodUsuario': 7,
            'Situacao': 'SEPARADO',
          },
        ],
      });
      await salvar([linha('3', 'SP', '99999999999999.0001')]);
      expect(
        socket.sent.single['Mutation'][0]['Itens'][0]['Quantidade'],
        '99999999999999.0001',
      );
    },
  );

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
      'Session': body['Session'],
      'Mutation': [
        {
          ...chave,
          'Operacao': uuidTentativa.toUpperCase(),
          'CodUsuario': 7,
          'CodCarrinhoPercurso': 32,
          'Situacao': 'SEPARADO',
        },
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
      'Session': body['Session'],
      'Mutation': [
        {
          ...chave,
          'Operacao': uuidTentativa.toUpperCase(),
          'CodUsuario': 7,
          'Situacao': 'SEPARANDO',
        },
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
