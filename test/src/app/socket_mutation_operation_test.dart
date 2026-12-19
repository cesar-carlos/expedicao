import 'dart:io';
import 'dart:async';

import 'package:app_expedicao/src/service/lote_separacao.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/service/separacao_adicionar_item_service.dart';
import 'package:app_expedicao/src/service/leitura_conferencia.dart';

import 'app_socket_recovery_test.dart' show MemorySocket;
import 'two_collectors_recovery_test.dart' show ServerFixture;

class _SocketLocal extends AppSocketConfig {
  _SocketLocal(MemorySocket socket) : super(socketFactory: (_, _) => socket);
  @override
  String get servidor => 'http://teste:1200';
}

void main() {
  late Directory diretorio;
  late MemorySocket socket;
  late AppSocketConfig config;
  var reloads = 0;
  setUp(() {
    Get.testMode = true;
    socket = MemorySocket();
    diretorio = Directory.systemTemp.createTempSync('expedicao-lote-');
    addTearDown(() => diretorio.delete(recursive: true));
    config = _SocketLocal(socket);
    config.initSocket();
    Get.put(config);
    Get.put(
      ProcessoExecutavelModel.empty().copyWith(
        codEmpresa: 1,
        codOrigem: 10,
        codUsuario: 7,
        nomeUsuario: 'Teste',
      ),
    );
    socket.onconnect('operation-test', null);
    reloads = 0;
    config.recovery.register('documento', () async {
      reloads++;
    });
    socket.respond = (body) =>
        socket.reply(body, {'Mutation': body['Mutation']});
  });
  tearDown(() {
    Get.reset();
  });

  Future<List<Map<String, dynamic>>> write([
    Object input = const {'Item': '1'},
  ]) => config.mutateMapped(
    eventSuffix: 'separacao.item.update',
    mutation: input,
    fromJson: (json) => json,
  );

  test('falha de negócio após primeiro commit bloqueia repetição e consulta estado', () async {
    var calls = 0;
    socket.respond = (body) {
      calls++;
      socket.reply(
        body,
        calls == 1
            ? {'Mutation': body['Mutation']}
            : {
                'Error': ['[50014] Estágio recusado.'],
              },
      );
    };
    await expectLater(
      config.mutationOperation.run(() async {
        await write();
        await write();
        await write();
      }),
      throwsA(isA<AppError>()),
    );
    expect(calls, 2);
    expect(config.recovery.blocksMutation, isTrue);
    await expectLater(
      config.mutationOperation.run(write),
      throwsA(isA<AppError>()),
    );
    expect(reloads, 1);
    expect(calls, 2);
  });

  test(
    'recusa antes do primeiro commit não cria pendência de gravação',
    () async {
      socket.respond = (body) => socket.reply(body, {
        'Error': ['[50014] Recusado.'],
      });
      await expectLater(
        config.mutationOperation.run(write),
        throwsA(isA<AppError>()),
      );
      expect(config.recovery.blocksMutation, isFalse);
    },
  );

  test(
    'falha em operação aninhada mantém commits anteriores da ação externa',
    () async {
      await expectLater(
        config.mutationOperation.run(() async {
          await config.mutationOperation.run(write);
          await config.mutationOperation.run<void>(() async {
            throw AppError('Consulta falhou');
          });
        }),
        throwsA(isA<AppError>()),
      );
      expect(config.recovery.needsRefresh, isTrue);
      expect(socket.sent, hasLength(1));
    },
  );

  test('sucesso e lote vazio não deixam pendência', () async {
    await config.mutationOperation.run(() async {
      await write();
      await write([]);
    });
    expect(config.recovery.blocksMutation, isFalse);
  });

  for (final returned in [0, 1, 3]) {
    test(
      'lote de dois com $returned confirmações é rejeitado sem repetir',
      () async {
        socket.respond = (body) => socket.reply(body, {
          'Mutation': List.generate(returned, (i) => {'Item': '$i'}),
        });
        await expectLater(
          write([
            {'Item': '1'},
            {'Item': '2'},
          ]),
          throwsA(isA<AppError>()),
        );
        expect(config.recovery.needsRefresh, isTrue);
        expect(socket.sent, hasLength(1));
      },
    );
  }

  test(
    'outra ação e mutação avulsa não se intercalam com ação pendente',
    () async {
      final started = Completer<void>();
      final release = Completer<void>();
      final pending = config.mutationOperation.run(() async {
        await write();
        started.complete();
        await release.future;
        await write();
      });
      await started.future;
      await expectLater(
        config.mutationOperation.run(write),
        throwsA(isA<AppError>()),
      );
      await expectLater(write(), throwsA(isA<AppError>()));
      expect(socket.sent, hasLength(1));
      release.complete();
      await pending;
      expect(socket.sent, hasLength(2));
      expect(config.recovery.blocksMutation, isFalse);
    },
  );

  for (final conferencia in [false, true]) {
    test(
      '${conferencia ? 'conferência' : 'separação'}: consulta de lote com uma linha faltante exige recarga',
      () async {
        final stage = ExpedicaoCarrinhoPercursoEstagioConsultaModel(
          codEmpresa: 1,
          codCarrinhoPercurso: 100,
          item: '00001',
          codPercursoEstagio: 8,
          origem: conferencia ? 'CO' : 'SE',
          codOrigem: 10,
          situacao: conferencia ? 'CONFERINDO' : 'SEPARANDO',
          carrinhoAgrupador: 'N',
          codCarrinho: 94,
          nomeCarrinho: 'Teste',
          codigoBarrasCarrinho: '94',
          ativo: 'S',
          codUsuarioInicio: 7,
          nomeUsuarioInicio: 'Teste',
          dataInicio: DateTime(2026, 11, 13),
          horaInicio: '10:00:00',
        );
        final fixture = ServerFixture(
          conferencia ? 'conferencia.item' : 'separacao.item',
        );
        final pedidos = [
          for (var i = 1; i <= 2; i++)
            {
              ...fixture.makeRow(i, 1, 'operation-test'),
              'CodProduto': i,
              'Origem': 'SE',
              'CodOrigem': 10,
              'ItemOrigem': '$i',
              'CodSetorEstoque': 1,
              'CodLocalArmazenagem': 1,
              'QuantidadeSeparacao': '0',
              'QuantidadeConferida': '0',
              'QuantidadeInterna': '0',
              'QuantidadeExterna': '0',
              'SituacaoCarrinhoPercurso': 'CONFERINDO',
              'NomeSetorEstoque': '',
              'CodMarca': 1,
              'NomeMarca': '',
              'CodigoBarras': '$i',
              'CodigoBarras2': '',
              'CodigoReferencia': '',
              'CodigoFornecedor': '',
              'CodigoFabricante': '',
              'CodigoOriginal': '',
              'Endereco': '',
              'EnderecoDescricao': '',
            },
        ];
        var gravou = false;
        socket.respond = (body) {
          final event = socket.sent.last['event'] as String;
          if (event.endsWith('separacao.carrinho.edicao')) {
            socket.reply(body, {
              'Session': 'operation-test',
              'Data': [
                {
                  for (final e in body['Where']) e['key']: e['value'],
                  'VersaoEdicao': 'F' * 64,
                },
              ],
            });
          } else if (event.endsWith('carrinho.percurso.estagio.select')) {
            socket.reply(body, {
              'Data': [stage.toJson()],
            });
          } else if (event.endsWith('separacao.carrinho.separarTudo')) {
            final recibo = Map<String, dynamic>.from(
              body['Mutation'].single as Map,
            );
            expect(recibo.remove('Itens'), hasLength(2));
            expect(recibo.remove('VersaoEdicao'), 'F' * 64);
            gravou = true;
            socket.reply(body, {
              'Session': 'operation-test',
              'Mutation': [
                {...recibo, 'ItensAdicionados': 2},
              ],
            });
          } else if (gravou && event.endsWith('separacao.item.select')) {
            socket.reply(body, {
              'Data': [
                {...pedidos.first, 'CodSeparador': 7},
              ],
            });
          } else if (body.containsKey('Mutation')) {
            final dados = Map.of(body['Mutation'].single as Map);
            expect(dados.remove('Itens'), hasLength(2));
            socket.reply(body, {
              'Session': body['Session'],
              'Mutation': [
                {...dados, 'Aplicada': true},
              ],
            });
          } else if (event.endsWith('separar.item.select') ||
              event.endsWith('conferir.item.consulta')) {
            socket.reply(body, {'Data': pedidos});
          } else if (event.endsWith('.select')) {
            socket.reply(body, {'Data': []});
          } else {
            socket.reply(body, {
              'Data': [fixture.makeRow(1, 1, 'operation-test')],
            });
          }
        };
        final action = conferencia
            ? LeituraConferencia(
                config,
                1,
                10,
                7,
                diretorio: diretorio,
              ).executar(
                stage,
                [
                  for (var i = 1; i <= 2; i++)
                    LeituraConferencia.bipar(i, 'UN', 10000),
                ],
                remover: false,
                editavel: () => true,
                reler: () async {
                  final result = await config.request(
                    eventSuffix: 'conferencia.item.consulta',
                  );
                  if ((result['Data'] as List).length != 2) {
                    throw AppError('Consulta incompleta.');
                  }
                },
              )
            : LoteSeparacao.preparar(
                stage,
                diretorio: diretorio,
                reconferir: false,
                visiveis: const [],
              ).then((lote) => lote.executar());
        await expectLater(action, throwsA(isA<AppError>()));
        expect(
          socket.sent.where((e) => e.containsKey('Mutation')),
          hasLength(1),
        );
        expect(config.recovery.needsRefresh, isTrue);
      },
    );

    for (final readError in [false, true]) {
      test(
        '${conferencia ? 'conferência' : 'separação'}: commit seguido de ${readError ? 'erro' : 'consulta vazia'} exige recarga',
        () async {
          final stage = ExpedicaoCarrinhoPercursoEstagioConsultaModel(
            codEmpresa: 1,
            codCarrinhoPercurso: 31,
            item: '00003',
            codPercursoEstagio: 8,
            origem: conferencia ? 'CO' : 'SE',
            codOrigem: 10,
            situacao: conferencia ? 'CONFERINDO' : 'SEPARANDO',
            carrinhoAgrupador: 'N',
            codCarrinho: 4,
            nomeCarrinho: 'Teste',
            codigoBarrasCarrinho: '4',
            ativo: 'S',
            codUsuarioInicio: 7,
            nomeUsuarioInicio: 'Teste',
            dataInicio: DateTime(2026, 11, 13),
            horaInicio: '10:00:00',
          );
          socket.respond = (body) {
            if (body.containsKey('Mutation')) {
              socket.reply(body, {
                'Session': body['Session'],
                'ResponseIn': body['ResponseIn'],
                'Mutation': conferencia
                    ? [
                        {
                          ...Map.of(body['Mutation'].single as Map)
                            ..remove('Itens'),
                          'Aplicada': true,
                        },
                      ]
                    : [
                        {
                          ...(body['Mutation'] as List).single as Map,
                          'Item': '00001',
                        },
                      ],
              });
            } else {
              socket.reply(
                body,
                readError
                    ? {
                        'Error': ['[SQL-CONN] Consulta falhou.'],
                      }
                    : {'Data': []},
              );
            }
          };
          final action = conferencia
              ? LeituraConferencia(
                  config,
                  1,
                  10,
                  7,
                  diretorio: diretorio,
                ).executar(
                  stage,
                  [LeituraConferencia.bipar(5, 'UN', 10000)],
                  remover: false,
                  editavel: () => true,
                  reler: () async {
                    final result = await config.request(
                      eventSuffix: 'conferencia.item.consulta',
                    );
                    if ((result['Data'] as List).isEmpty) {
                      throw AppError('Consulta vazia.');
                    }
                  },
                )
              : SeparacaoAdicionarItemService(
                  percursoEstagioConsulta: stage,
                  diretorio: diretorio,
                ).add(
                  itemDemanda: '00001',
                  codProduto: 5,
                  codUnidadeMedida: 'UN',
                  quantidade: '1.0000',
                );
          await expectLater(action, throwsA(isA<AppError>()));
          expect(config.recovery.needsRefresh, isTrue);
          expect(
            socket.sent.where((e) => e.containsKey('Mutation')),
            hasLength(1),
          );
        },
      );
    }
  }
}
