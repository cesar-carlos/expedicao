import 'dart:io';

import '../../app/socket_retomada.dart';

import 'package:app_expedicao/src/service/retomada_conferencia.dart';
import 'package:app_expedicao/src/model/repository_event_listener_model.dart';
import 'package:app_expedicao/src/repository/expedicao_conferir/abertura_conferencia_event_repository.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_event_state.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/model/expedicao_conferir_consulta_model.dart';
import 'package:app_expedicao/src/model/expedicao_conferir_model.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/pages/conferencia/conferencia_controller.dart';
import 'package:app_expedicao/src/pages/conferencia/grid/conferencia_carrinho_grid_controller.dart';
import 'package:app_expedicao/src/pages/conferir/grid/conferir_grid_controller.dart';
import 'package:app_expedicao/src/pages/conferido_carrinhos/conferido_carrinhos_controller.dart';
import 'package:app_expedicao/src/service/conferir_services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import '../../app/app_socket_recovery_test.dart' show MemorySocket;
import '../../app/two_collectors_recovery_test.dart' show ServerFixture;

class _Lista extends GetxController implements ConferidoCarrinhosController {
  @override
  Future<void> onInit() async {
    super.onInit();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late MemorySocket socket;
  late AppSocketConfig config;
  late ConferirServices servico;
  const percurso = {
    'CodEmpresa': 1,
    'CodCarrinhoPercurso': 100,
    'Origem': 'SE',
    'CodOrigem': 71,
    'Situacao': 'EM CONFERENCIA',
    'DataInicio': '2026-12-15',
    'HoraInicio': '10:00:00',
  };
  setUp(() {
    Get.testMode = true;
    socket = MemorySocket();
    config = SocketRetomada(socket);
    config.initSocket();
    Get.put(config);
    socket.onconnect('inicial', null);
    final documento = Get.put(
      ExpedicaoConferirConsultaModel.fromJson({
        ...percurso,
        'CodConferir': 10,
        'CodPrioridade': 1,
        'NomePrioridade': 'Normal',
        'TipoEntidade': 'C',
        'CodEntidade': 1,
        'NomeEntidade': 'Cliente',
        'DataLancamento': '2026-12-15',
        'HoraLancamento': '10:00:00',
      }),
    );
    servico = ConferirServices(ExpedicaoConferirModel.fromConsulta(documento));
  });
  tearDown(() => Get.reset());

  const demanda = {
    'CodEmpresa': 1,
    'CodConferir': 10,
    'Item': '00001',
    'CodCarrinhoPercurso': 100,
    'ItemCarrinhoPercurso': '00005',
    'CodProduto': 1,
    'CodUnidadeMedida': 'UN',
    'Quantidade': '1.0000',
    'QuantidadeConferida': '0.0000',
  };
  final versao = 'AB' * 32;
  const chave = {
    'CodEmpresa': 1,
    'CodConferir': 10,
    'CodCarrinho': 94,
    'CodCarrinhoPercurso': 100,
    'CodUsuario': 1,
  };
  const recibo = {
    ...chave,
    'ItemCarrinhoPercurso': '00010',
    'Situacao': 'CONFERINDO',
  };
  var telas = 0;
  Future<void> abrir({int percursoEsperado = 100, bool retomar = false}) async {
    final etapa = await servico.abrirCarrinho(
      operacao: const Uuid().v4(),
      percursoEsperado: percursoEsperado,
      versaoPausa: retomar ? 'F' * 64 : null,
      carrinho: 94,
      usuario: 1,
      telaAtiva: () => true,
      atualizarTelas: () async {
        telas++;
      },
    );
    expect(etapa.item, '00010');
  }

  void rotas(
    List<Map<String, Object>> se,
    List<Map<String, Object>> co, {
    List<Map<String, Object>> itens = const [demanda],
    List<Map<String, Object>>? aposUpdate,
    Map<String, Object> resposta = recibo,
    Map<String, Object> alteracoes = const {},
    bool desconectar = false,
    bool aplicada = false,
    bool semResposta = false,
    bool aguardando = false,
    String? estado,
    String? estadoPercurso,
    String? erro,
    String? token,
  }) {
    var atualizado = false;
    socket.respond = (body) {
      final canal = socket.sent.last['event'];
      if (canal == 'inicial conferir.consulta') {
        socket.reply(body, {
          'Data': [
            {
              ...Get.find<ExpedicaoConferirConsultaModel>().toJson(),
              if ((aguardando || estadoPercurso != null) && !atualizado)
                'Situacao': 'AGUARDANDO',
              if (estado != null && !atualizado) 'Situacao': estado,
            },
          ],
        });
        return;
      }
      if (canal == 'inicial separacao.carrinho.contexto') {
        socket.reply(body, {
          'Data': [
            {
              'CodEmpresa': 1,
              'CodCarrinho': 94,
              'VersaoCarrinho': token ?? versao,
            },
          ],
        });
        return;
      }
      if (canal == '${body['Session']} carrinho.percurso.estagio.consulta') {
        socket.reply(body, {
          'Data': [
            {
              ...percurso,
              'CodCarrinho': 94,
              'Item': '00010',
              'Origem': 'CO',
              'CodOrigem': 10,
              'Situacao': 'CONFERINDO',
              'CodUsuarioInicio': 1,
              'NomeUsuarioInicio': 'Teste',
              'CodPercursoEstagio': 8,
              'CarrinhoAgrupador': 'N',
              'Ativo': 'S',
              'NomeCarrinho': 'Teste',
              'CodigoBarrasCarrinho': '94',
              ...alteracoes,
            },
          ],
        });
        return;
      }
      if (canal.toString().endsWith('.resolver')) {
        socket.reply(body, {
          'Session': body['Session'],
          'Mutation': [
            {
              'Operacao': body['Mutation'].single['Operacao'],
              if (aplicada) ...recibo,
              'Aplicada': aplicada,
            },
          ],
        });
        return;
      }
      if (body.containsKey('Mutation')) {
        if (erro != null) {
          socket.reply(body, {
            'Error': [erro],
          });
          return;
        }
        if (semResposta) return;
        if (desconectar) {
          socket.onclose('transport close');
          return;
        }
        atualizado = true;
        socket.reply(body, {
          'Session': body['Session'],
          'Mutation': [
            {'Operacao': body['Mutation'].single['Operacao'], ...resposta},
          ],
        });
        return;
      }
      if (socket.sent.last['event'] == 'inicial conferir.item.select') {
        socket.reply(body, {'Data': atualizado ? aposUpdate ?? itens : itens});
        return;
      }
      final origem = (body['Where'] as List).singleWhere(
        (e) => e['key'] == 'Origem',
      )['value'];
      socket.reply(body, {
        'Data': origem == 'SE'
            ? (aguardando && !atualizado
                  ? [
                      {
                        ...percurso,
                        'Situacao': estadoPercurso ?? 'SEPARADO PARCIAL',
                      },
                    ]
                  : se)
            : co,
      });
    };
  }

  test('recusa percursos concorrentes antes de qualquer gravação', () async {
    final outro = {...percurso, 'CodCarrinhoPercurso': 101};
    rotas([percurso, outro], []);
    await expectLater(abrir(percursoEsperado: 100), throwsA(isA<AppError>()));
    rotas(
      [percurso],
      [
        {...outro, 'Origem': 'CO', 'CodOrigem': 10},
      ],
    );
    await expectLater(abrir(percursoEsperado: 100), throwsA(isA<AppError>()));
    expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
  });

  test('recusa percurso trocado, ausente ou de outro documento', () async {
    for (final rows in <List<Map<String, Object>>>[
      [],
      [
        {...percurso, 'CodCarrinhoPercurso': 99},
      ],
      [
        {...percurso, 'CodOrigem': 11},
      ],
      [
        {...percurso, 'Situacao': 'CANCELADA'},
      ],
    ]) {
      rotas(rows, []);
      await expectLater(abrir(percursoEsperado: 100), throwsA(isA<AppError>()));
    }
    expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
  });

  test('não cria percurso nem aceita cabeçalho CO para origem SE', () async {
    rotas([], [
      {...percurso, 'Origem': 'CO', 'CodOrigem': 10},
    ]);
    await expectLater(abrir(percursoEsperado: 100), throwsA(isA<AppError>()));
    rotas([], []);
    await expectLater(abrir(), throwsA(isA<AppError>()));
    rotas([percurso], []);
    await expectLater(abrir(percursoEsperado: 0), throwsA(isA<AppError>()));
    expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
  });

  test(
    'recusa demanda vazia, de outro documento ou de vários percursos',
    () async {
      for (final itens in <List<Map<String, Object>>>[
        [],
        [
          {...demanda, 'CodEmpresa': 2},
        ],
        [
          {...demanda, 'CodConferir': 11},
        ],
        [
          demanda,
          {...demanda, 'Item': '00002', 'CodCarrinhoPercurso': 101},
        ],
      ]) {
        rotas([percurso], [], itens: itens);
        await expectLater(
          abrir(percursoEsperado: 100),
          throwsA(isA<AppError>()),
        );
      }
      rotas([
        {...percurso, 'Situacao': 'EM SEPARACAO'},
      ], []);
      await expectLater(abrir(percursoEsperado: 100), throwsA(isA<AppError>()));
      expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
    },
  );

  test('mudança após abertura bloqueia o uso do estágio', () async {
    rotas(
      [percurso],
      [],
      aposUpdate: [
        {...demanda, 'CodCarrinhoPercurso': 101},
      ],
    );
    await expectLater(abrir(percursoEsperado: 100), throwsA(isA<AppError>()));
    expect(
      socket.sent.where((e) => e.containsKey('Mutation')).single['event'],
      'inicial conferencia.carrinho.abrir',
    );
  });

  test(
    'abertura única com versão e releitura de percurso, estágio e telas',
    () async {
      rotas([percurso], []);
      await abrir(percursoEsperado: 100);
      final escritas = socket.sent
          .where((e) => e.containsKey('Mutation'))
          .toList();
      expect(escritas.map((e) => e['event']), [
        'inicial conferencia.carrinho.abrir',
      ]);
      expect(escritas.single['Mutation'], [
        {
          ...chave,
          'VersaoCarrinho': versao,
          'Operacao': matches(r'^[0-9a-f-]{36}$'),
        },
      ]);
      expect(
        socket.sent.singleWhere(
          (e) => e['event'] == 'inicial separacao.carrinho.contexto',
        )['Where'],
        [
          {'key': 'CodEmpresa', 'value': 1},
          {'key': 'CodCarrinho', 'value': 94},
        ],
      );
      expect(telas, 1);
      expect(
        socket.sent.where(
          (e) => e['event'] == 'inicial carrinho.percurso.select',
        ),
        hasLength(4),
      );
    },
  );

  test(
    'primeira abertura sobre separado parcial impede duplo clique',
    () async {
      rotas([percurso], [], aguardando: true);
      final primeira = abrir();
      await expectLater(abrir(), throwsA(isA<AppError>()));
      await primeira;
      expect(socket.sent.where((e) => e.containsKey('Mutation')), hasLength(1));
    },
  );
  for (final estado in ['EM PAUSA', 'PAUSADA', 'EM ANDAMENTO']) {
    final retomar = estado != 'EM ANDAMENTO';
    for (final rota in [
      'EM CONFERENCIA',
      'EM ANDAMENTO',
      if (retomar) ...['PAUSADA', 'EM PAUSA'],
    ]) {
      test(
        'F4 $estado e percurso $rota normaliza ambos antes de editar',
        () async {
          rotas([percurso], [], estado: estado, estadoPercurso: rota);
          await abrir(retomar: retomar);
          expect(
            socket.sent.singleWhere(
              (e) => e.containsKey('Mutation'),
            )['Mutation'],
            [
              {
                ...chave,
                'VersaoCarrinho': versao,
                'Operacao': matches(r'^[0-9a-f-]{36}$'),
                if (retomar) 'VersaoPausa': 'F' * 64,
                if (retomar) 'RetomarPausa': true,
              },
            ],
          );
        },
      );
    }
    test('F4 recusa mudança de pausa em $estado antes de enviar', () async {
      rotas([percurso], [], estado: estado);
      await expectLater(abrir(retomar: !retomar), throwsA(isA<AppError>()));
      expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
    });
  }
  test('F4 recusa autorização e não tenta outra abertura', () async {
    rotas([percurso], [], estado: 'PAUSADA', erro: '[50090] Sem autorização.');
    await expectLater(abrir(retomar: true), throwsA(isA<AppError>()));
    expect(socket.sent.where((e) => e.containsKey('Mutation')), hasLength(1));
  });
  test('F4 não edita após recibo se percurso permaneceu pausado', () async {
    rotas(
      [
        {...percurso, 'Situacao': 'PAUSADA'},
      ],
      [],
      estado: 'PAUSADA',
    );
    await expectLater(abrir(retomar: true), throwsA(isA<AppError>()));
    expect(socket.sent.where((e) => e.containsKey('Mutation')), hasLength(1));
  });
  for (final codigo in ['50090', '50092']) {
    test('recusa [$codigo] sem reenvio ou CRUD', () async {
      rotas([percurso], [], erro: '[$codigo] Carrinho indisponível.');
      await expectLater(abrir(), throwsA(isA<AppError>()));
      expect(
        socket.sent.where((e) => e.containsKey('Mutation')).single['event'],
        'inicial conferencia.carrinho.abrir',
      );
    });
  }
  test('não envia versão inválida', () async {
    rotas([percurso], [], token: versao.toLowerCase());
    await expectLater(abrir(), throwsA(isA<AppError>()));
    expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
  });

  for (final erro in [
    {'CodUsuario': 2},
    {'Operacao': '02e0fb08-69b7-4886-a08a-4ff5f52edac3'},
    {'Situacao': 'SEPARANDO'},
    {'ItemCarrinhoPercurso': '00000'},
    {'Extra': 1},
  ]) {
    test('recibo inválido exige revisão $erro', () async {
      rotas([percurso], [], resposta: {...recibo, ...erro});
      await expectLater(abrir(), throwsA(isA<AppError>()));
      expect(config.recovery.blocksMutation, isTrue);
      expect(socket.sent.where((e) => e.containsKey('Mutation')), hasLength(1));
    });
  }
  test('estágio de outro autor bloqueia edição', () async {
    rotas([percurso], [], alteracoes: {'CodUsuarioInicio': 2});
    await expectLater(abrir(), throwsA(isA<AppError>()));
    expect(config.recovery.blocksMutation, isTrue);
  });
  test('queda após envio exige releitura sem repetir o comando', () async {
    rotas([percurso], [], desconectar: true);
    var leituras = 0;
    config.recovery.register(servico, () async {
      leituras++;
    });
    await expectLater(abrir(), throwsA(isA<AppError>()));
    socket.onconnect('nova', null);
    await expectLater(abrir(), throwsA(isA<AppError>()));
    expect(leituras, greaterThan(0));
    expect(
      socket.sent.where(
        (e) => e['event'].toString().endsWith('carrinho.abrir'),
      ),
      hasLength(1),
    );
  });

  testWidgets('timeout do F4 exige revisão sem reenvio', (tester) async {
    rotas([percurso], [], semResposta: true);
    var leituras = 0;
    config.recovery.register(servico, () async {
      leituras++;
    });
    final expirou = expectLater(abrir(), throwsA(isA<AppError>()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 31));
    await expirou;
    expect(config.recovery.needsRefresh, isTrue);
    await config.recovery.refresh();
    await expectLater(abrir(), throwsA(isA<AppError>()));
    expect(leituras, 1);
    expect(
      socket.sent.where(
        (e) => e['event'].toString().endsWith('carrinho.abrir'),
      ),
      hasLength(1),
    );
  });

  for (final aplicada in [true, false]) {
    test(
      'F4 decide antes da grade e conserva o aviso após outro reinício: $aplicada',
      () async {
        rotas([percurso], [], estado: 'PAUSADA', desconectar: true);
        await expectLater(abrir(retomar: true), throwsA(isA<AppError>()));
        final dir = config.diretorioPendencias!;
        final arquivo = RetomadaConferencia(
          config,
          1,
          10,
          1,
        ).arquivo.retomadaCO;
        for (final primeira in [true, false]) {
          Get.reset();
          socket = MemorySocket();
          config = SocketRetomada(socket, diretorio: dir)..initSocket();
          Get.put(config);
          socket.onconnect('inicial', null);
          rotas([percurso], [], aplicada: aplicada);
          var falhar = primeira;
          config.recovery.register('grade', () async {
            expect(
              socket.sent.first['event'],
              'inicial conferencia.carrinho.abrir.resolver',
            );
            if (falhar) throw AppError('Sem grade');
          });
          RetomadaConferencia(config, 1, 10, 1).agendar();
          if (primeira) {
            await expectLater(
              config.recovery.refresh(),
              throwsA(isA<AppError>()),
            );
            expect(config.recovery.blocksMutation, true);
            expect(config.recovery.aviso.value, isNull);
            expect(
              arquivo.readAsStringSync(),
              contains(aplicada ? '00010' : 'NAO_APLICADA'),
            );
            falhar = false;
          }
          await config.recovery.refresh();
          final aviso = config.recovery.aviso.value!;
          expect(
            aviso.mensagem,
            contains(aplicada ? 'confirmada' : 'não aplicada'),
          );
          await expectLater(
            config.recovery.beforeMutation(),
            throwsA(isA<AppError>()),
          );
          expect(arquivo.existsSync(), true);
          expect(
            socket.sent.where((e) => e.containsKey('Mutation')),
            hasLength(1),
          );
          if (!primeira) {
            await Future.wait([
              config.recovery.confirmarLeitura(aviso),
              config.recovery.confirmarLeitura(aviso),
            ]);
            expect(arquivo.existsSync(), false);
            expect(config.recovery.blocksMutation, false);
          }
        }
      },
    );
  }
  for (final caso in [
    'confirmada',
    'ausente',
    'outro autor',
    'arquivo inválido',
    'perda antes de resolver',
    'reserva inválida',
    'sem cópias após agendar',
  ]) {
    test(
      'F4 reiniciado resolve apenas o UUID original com pausa: $caso',
      () async {
        rotas([percurso], [], estado: 'PAUSADA', desconectar: true);
        await expectLater(abrir(retomar: true), throwsA(isA<AppError>()));
        final origem = socket.sent.singleWhere(
          (e) => e.containsKey('Mutation'),
        )['Mutation'];
        final dir = config.diretorioPendencias!;
        Get.reset();
        socket = MemorySocket();
        config = SocketRetomada(socket, diretorio: dir)..initSocket();
        Get.put(config);
        socket.onconnect('inicial', null);
        var grades = 0;
        config.recovery.register('grade', () async {
          grades++;
        });
        rotas(
          [percurso],
          [],
          aplicada: caso != 'ausente',
          alteracoes: {if (caso == 'outro autor') 'CodUsuarioInicio': 7},
        );
        final tentativa = RetomadaConferencia(config, 1, 10, 1);
        final arquivo = tentativa.arquivo.retomadaCO;
        expect(arquivo.existsSync(), true);
        expect(
          RetomadaConferencia(config, 1, 10, 2).arquivo.retomadaCO.existsSync(),
          false,
        );
        if (caso == 'arquivo inválido') {
          arquivo.writeAsStringSync(
            arquivo.readAsStringSync().replaceFirst('F' * 64, 'C' * 64),
          );
        }
        final reserva = File('${arquivo.path}.reserva');
        if (caso == 'reserva inválida') reserva.writeAsStringSync('incompleto');
        tentativa.agendar();
        if (caso == 'sem cópias após agendar') {
          arquivo.deleteSync();
          reserva.deleteSync();
        }
        if (caso == 'perda antes de resolver') arquivo.deleteSync();
        final invalido =
            caso == 'arquivo inválido' || caso == 'reserva inválida';
        if (caso == 'outro autor' || invalido) {
          await expectLater(
            config.recovery.refresh(),
            throwsA(isA<AppError>()),
          );
          expect(arquivo.existsSync(), true);
          expect(config.recovery.blocksMutation, true);
        } else {
          await config.recovery.refresh();
          expect(arquivo.existsSync(), true);
          expect(grades, 1);
          final aviso = config.recovery.aviso.value!;
          expect(
            aviso.mensagem,
            contains(caso == 'ausente' ? 'não aplicada' : 'confirmada'),
          );
          await expectLater(
            config.recovery.beforeMutation(),
            throwsA(isA<AppError>()),
          );
          await config.recovery.confirmarLeitura(aviso);
          expect(arquivo.existsSync(), false);
          expect(config.recovery.aviso.value, isNull);
          await config.recovery.beforeMutation();
        }
        if (invalido) {
          expect(socket.sent, isEmpty);
        } else {
          final envio = socket.sent.singleWhere(
            (e) => e.containsKey('Mutation'),
          );
          expect(envio['event'], 'inicial conferencia.carrinho.abrir.resolver');
          expect(envio['Mutation'], origem);
        }
      },
    );
  }
  test('F4 perde o arquivo durante a grade e exige nova resolução', () async {
    rotas([percurso], [], estado: 'PAUSADA', desconectar: true);
    await expectLater(abrir(retomar: true), throwsA(isA<AppError>()));
    final dir = config.diretorioPendencias!;
    Get.reset();
    socket = MemorySocket();
    config = SocketRetomada(socket, diretorio: dir)..initSocket();
    Get.put(config);
    socket.onconnect('inicial', null);
    rotas([percurso], [], aplicada: true);
    final tentativa = RetomadaConferencia(config, 1, 10, 1);
    final arquivo = tentativa.arquivo.retomadaCO;
    var grades = 0;
    config.recovery.register('grade', () async {
      if (++grades == 1) arquivo.deleteSync();
    });
    tentativa.agendar();
    await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
    expect(config.recovery.blocksMutation, true);
    expect(config.recovery.aviso.value, isNull);
    await config.recovery.refresh();
    expect(grades, 2);
    expect(
      socket.sent
          .where((e) => e.containsKey('Mutation'))
          .map((e) => e['event']),
      List.filled(2, 'inicial conferencia.carrinho.abrir.resolver'),
    );
    await config.recovery.confirmarLeitura(config.recovery.aviso.value!);
    expect(arquivo.existsSync(), false);
  });
  for (final aplicada in [true, false]) {
    test(
      'F4 revalida a decisão antes da ciência mesmo com o mesmo socket.id: $aplicada',
      () async {
        rotas([percurso], [], estado: 'PAUSADA', desconectar: true);
        await expectLater(abrir(retomar: true), throwsA(isA<AppError>()));
        final pedido = socket.sent.singleWhere(
          (e) => e.containsKey('Mutation'),
        )['Mutation'];
        rotas([percurso], [], aplicada: aplicada);
        config.recovery.register('grade', () async {});
        socket.onconnect('nova', null);
        await config.recovery.refresh();
        final antigo = config.recovery.aviso.value!;
        socket.onclose('transport close');
        socket.onconnect('nova', null);
        await config.recovery.refresh();
        final atual = config.recovery.aviso.value!;
        expect(atual, isNot(same(antigo)));
        expect(atual.mensagem, antigo.mensagem);
        await expectLater(
          config.recovery.confirmarLeitura(antigo),
          throwsA(isA<AppError>()),
        );
        expect(config.recovery.blocksMutation, true);
        final envios = socket.sent
            .where((e) => e.containsKey('Mutation'))
            .toList();
        expect(envios, hasLength(3));
        for (final e in envios.skip(1)) {
          expect(e['event'], 'nova conferencia.carrinho.abrir.resolver');
          expect(e['Mutation'], pedido);
        }
        socket.onclose('transport close');
        rotas([percurso], [], aplicada: !aplicada);
        socket.onconnect('divergente', null);
        await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
        await expectLater(
          config.recovery.confirmarLeitura(atual),
          throwsA(isA<AppError>()),
        );
        expect(config.recovery.blocksMutation, true);
        rotas([percurso], [], aplicada: aplicada);
        await config.recovery.refresh();
        final revalidado = config.recovery.aviso.value!;
        expect(revalidado.mensagem, antigo.mensagem);
        await config.recovery.confirmarLeitura(revalidado);
        expect(config.recovery.blocksMutation, false);
        final quantidade = socket.sent.length;
        socket.onclose('transport close');
        socket.onconnect('aposCiencia', null);
        await config.recovery.refresh();
        expect(socket.sent, hasLength(quantidade));
        expect(config.recovery.aviso.value, isNull);
      },
    );
    test(
      'F4 reserva impede inversão da decisão após reinício: $aplicada',
      () async {
        rotas([percurso], [], estado: 'PAUSADA', desconectar: true);
        await expectLater(abrir(retomar: true), throwsA(isA<AppError>()));
        final dir = config.diretorioPendencias!;
        final arquivo = RetomadaConferencia(
          config,
          1,
          10,
          1,
        ).arquivo.retomadaCO;
        final reserva = File('${arquivo.path}.reserva');
        final inicial = arquivo.readAsStringSync();
        rotas([percurso], [], aplicada: aplicada);
        config.recovery.register('grade', () async {});
        socket.onconnect('nova', null);
        await config.recovery.refresh();
        final decisao = arquivo.readAsStringSync();
        expect(decisao, isNot(inicial));
        expect(reserva.readAsStringSync(), decisao);
        arquivo.deleteSync();
        Get.reset();
        socket = MemorySocket();
        config = SocketRetomada(socket, diretorio: dir)..initSocket();
        Get.put(config);
        socket.onconnect('reinicio', null);
        rotas([percurso], [], aplicada: !aplicada);
        var grades = 0;
        config.recovery.register('grade', () async {
          grades++;
        });
        RetomadaConferencia(config, 1, 10, 1).agendar();
        await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
        expect(grades, 0);
        expect(config.recovery.blocksMutation, true);
        expect(config.recovery.aviso.value, isNull);
        expect(arquivo.readAsStringSync(), decisao);
        expect(reserva.readAsStringSync(), decisao);
        // Uma instalação anterior podia manter somente o comando na reserva.
        reserva.writeAsStringSync(inicial);
        rotas([percurso], [], aplicada: aplicada);
        await config.recovery.refresh();
        expect(reserva.readAsStringSync(), decisao);
        expect(grades, 1);
        await config.recovery.confirmarLeitura(config.recovery.aviso.value!);
        expect(reserva.existsSync(), false);
      },
    );
  }
  for (final outraJanela in [true, false]) {
    test(
      'F4 sem arquivo ao confirmar, baixa em outra janela: $outraJanela',
      () async {
        rotas([percurso], [], estado: 'PAUSADA', desconectar: true);
        await expectLater(abrir(retomar: true), throwsA(isA<AppError>()));
        final dir = config.diretorioPendencias!;
        Get.reset();
        socket = MemorySocket();
        config = SocketRetomada(socket, diretorio: dir)..initSocket();
        Get.put(config);
        socket.onconnect('inicial', null);
        rotas([percurso], [], aplicada: true);
        final tentativa = RetomadaConferencia(config, 1, 10, 1);
        final arquivo = tentativa.arquivo.retomadaCO;
        config.recovery.register('grade', () async {});
        tentativa.agendar();
        await config.recovery.refresh();
        final aviso = config.recovery.aviso.value!;
        if (outraJanela) {
          await aviso.confirmar();
          await config.recovery.confirmarLeitura(aviso);
          expect(config.recovery.blocksMutation, true);
          await config.recovery.refresh();
          expect(config.recovery.aviso.value, isNull);
        } else {
          arquivo.deleteSync();
          await expectLater(
            config.recovery.confirmarLeitura(aviso),
            throwsA(isA<AppError>()),
          );
          expect(config.recovery.blocksMutation, true);
          await config.recovery.refresh();
          expect(arquivo.existsSync(), true);
          expect(
            socket.sent
                .where((e) => e.containsKey('Mutation'))
                .map((e) => e['event']),
            List.filled(2, 'inicial conferencia.carrinho.abrir.resolver'),
          );
          await config.recovery.confirmarLeitura(config.recovery.aviso.value!);
        }
        expect(arquivo.existsSync(), false);
      },
    );
  }
  test(
    'consulta de pausa exige a situação, a chave e a versão exatas',
    () async {
      for (final alteracao in [
        {'CodEmpresa': 2},
        {'CodConferir': 11},
        {'Situacao': 'EM CONFERENCIA'},
        {'VersaoPausa': 'a' * 64},
        {'Extra': 0},
        <String, dynamic>{},
      ]) {
        socket.respond = (body) {
          expect(body['Where'], [
            {'key': 'CodEmpresa', 'value': 1},
            {'key': 'CodConferir', 'value': 10},
          ]);
          socket.reply(body, {
            'Session': body['Session'],
            'Data': [
              {
                'CodEmpresa': 1,
                'CodConferir': 10,
                'Situacao': 'PAUSADA',
                'VersaoPausa': 'F' * 64,
                ...alteracao,
              },
            ],
          });
        };
        final consulta = RetomadaConferencia.consultarPausa(
          config,
          1,
          10,
          'PAUSADA',
        );
        if (alteracao.isEmpty) {
          expect(await consulta, 'F' * 64);
        } else {
          await expectLater(consulta, throwsA(isA<AppError>()));
        }
      }
    },
  );
  test('listen CO entrega apenas a abertura remota', () {
    final eventos = AberturaConferenciaEventRepository.instancia;
    final recebidos = <Map<String, dynamic>>[];
    final listener = RepositoryEventListenerModel(
      id: 'teste',
      event: Event.insert,
      callback: (data) => recebidos.addAll(data.mutation),
    );
    eventos.addListener(listener);
    for (final sessao in ['inicial', 'outro']) {
      socket.emitEvent([
        'conferencia.carrinho.abrir.listen',
        {
          'Session': sessao,
          'Mutation': [recibo],
        },
      ]);
    }
    eventos.removeListeners([listener]);
    expect(recebidos, [recibo]);
  });

  testWidgets('falhas na reconexão preservam as duas grades até a revisão', (
    tester,
  ) async {
    Get.put(AppEventState());
    Get.put(
      ProcessoExecutavelModel.empty().copyWith(
        codEmpresa: 1,
        codOrigem: 10,
        origem: 'CO',
        codUsuario: 1,
      ),
    );
    Get.put<ConferidoCarrinhosController>(_Lista());
    final servidor = ServerFixture('conferencia.item');
    final etapa = {
      ...servidor.makeRow(1, 1, 'inicial'),
      ...percurso,
      'Origem': 'CO',
      'CodOrigem': 10,
      'Situacao': 'CONFERINDO',
      'CodUsuarioInicio': 1,
      'NomeUsuarioInicio': 'Teste',
      'CodPercursoEstagio': 8,
      'CarrinhoAgrupador': 'N',
      'Ativo': 'S',
    };
    var quantidade = 1;
    var falha = '';
    var etapas = [etapa];
    socket.respond = (body) {
      final canal = (socket.sent.last['event'] as String).split(' ').last;
      if (canal == falha) {
        socket.reply(body, {
          'Error': ['Leitura indisponível.'],
        });
        return;
      }
      final item = {
        ...servidor.makeRow(1, quantidade, 'inicial'),
        'Situacao': 'CO',
      };
      final rows = switch (canal) {
        'carrinho.percurso.estagio.select' => etapas,
        'carrinho.percurso.select' =>
          (body['Where'] as List).any(
                (e) => e['key'] == 'Origem' && e['value'] == 'SE',
              )
              ? [percurso]
              : [],
        'conferir.item.select' => [demanda],
        'conferir.item.consulta' => [
          {
            ...item,
            'Origem': 'SE',
            'CodOrigem': 71,
            'SituacaoCarrinhoPercurso': 'SEPARADO',
            'QuantidadeConferida': quantidade.toString(),
          },
        ],
        'conferir.item.unidade.medida.consulta' => [],
        'conferencia.item.consulta' => [item],
        _ => throw StateError(canal),
      };
      socket.reply(body, {'Data': rows});
    };
    final tela = Get.put(
      ConferenciaController(
        ExpedicaoCarrinhoPercursoEstagioConsultaModel.fromJson(etapa),
      ),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    final pedido = Get.find<ConferirGridController>();
    final feitos = Get.find<ConferenciaCarrinhoGridController>();
    void conferirGrades(int valor) {
      expect(pedido.itens.single.quantidade, valor);
      expect(feitos.itens.single.quantidade, valor);
    }

    conferirGrades(1);
    quantidade = 3;
    socket.onclose('transport close');
    falha = 'conferencia.item.consulta';
    socket.onconnect('nova', null);
    final recovery = config.recovery;
    for (final canal in [
      'conferencia.item.consulta',
      'conferir.item.select',
      'carrinho.percurso.select',
      'conferir.item.unidade.medida.consulta',
      'conferir.item.consulta',
    ]) {
      falha = canal;
      await expectLater(recovery.refresh(), throwsA(isA<AppError>()));
      expect(recovery.blocksMutation, isTrue);
      conferirGrades(1);
    }
    falha = '';
    for (final divergencia in [
      {'CodEmpresa': 2},
      {'CodOrigem': 11},
      {'Origem': 'SE'},
      {'CodCarrinho': 95},
      {'CodCarrinhoPercurso': 101},
      {'Item': '00002'},
      {'CodPercursoEstagio': 9},
    ]) {
      etapas = [
        {...etapa, ...divergencia},
      ];
      await expectLater(recovery.refresh(), throwsA(isA<AppError>()));
      expect(tela.viewMode, isTrue);
      conferirGrades(1);
    }
    etapas = [etapa, etapa];
    await expectLater(recovery.refresh(), throwsA(isA<AppError>()));
    etapas = [
      {...etapa, 'Item': '1'},
    ];
    await expectLater(recovery.beforeMutation(), throwsA(isA<AppError>()));
    conferirGrades(3);
    expect(tela.viewMode, isFalse);
    expect(recovery.blocksMutation, isFalse);
    await recovery.beforeMutation();
    Get.delete<ConferenciaController>();
  });
}
