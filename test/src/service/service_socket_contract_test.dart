import 'package:app_expedicao/src/repository/expedicao_separar/separar_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_carrinho_percurso/carrinho_percurso_repository.dart';
import 'package:app_expedicao/src/model/expedicao_separar_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_model.dart';
import 'package:app_expedicao/src/service/carrinho_percurso_estagio_adicionar_service.dart';
import 'package:app_expedicao/src/service/conferir_consultas_services.dart';
import 'package:app_expedicao/src/service/separar_consultas_services.dart';
import 'package:app_expedicao/src/service/expedicao_percurso_atualizar_service.dart';

import 'package:app_expedicao/src/model/expedicao_separar_consulta_model.dart';
import 'package:app_expedicao/src/service/separar_finalizar_service.dart';

import '../app/app_socket_recovery_test.dart' show MemorySocket;

void main() {
  late MemorySocket socket;
  late AppSocketConfig config;
  final percurso = ExpedicaoCarrinhoPercursoModel(
    codEmpresa: 1,
    codCarrinhoPercurso: 31,
    origem: 'SE',
    codOrigem: 71,
    situacao: 'EM SEPARACAO',
    dataInicio: DateTime(2026, 11, 13),
    horaInicio: '10:00:00',
  );

  setUp(() {
    Get.testMode = true;
    socket = MemorySocket();
    config = AppSocketConfig(socketFactory: (_, _) => socket);
    config.initSocket();
    Get.put(config);
    Get.put(
      ProcessoExecutavelModel.empty().copyWith(
        codEmpresa: 1,
        origem: 'CO',
        codOrigem: 81,
        codUsuario: 7,
        nomeUsuario: 'Teste',
      ),
    );
    socket.onconnect('service-test', null);
    socket.respond = (body) => socket.reply(body, {'Data': []});
  });
  tearDown(() {
    Get.reset();
  });

  Map<String, dynamic> filters(Map<String, dynamic> body) => {
    for (final param in body['Where'] as List)
      param['key'] as String: param['value'],
  };

  group('F12 do documento de separação', () {
    late Map<String, dynamic> doc;
    late String etapa;
    late String resultado;
    late String falha;
    late List<Map<String, dynamic>> recibos;
    late List<String> telas;
    Iterable<Map<String, dynamic>> escritas() =>
        socket.sent.where((e) => e.containsKey('Mutation'));
    Future<void> finalizar({String sessao = 'service-test'}) =>
        SepararFinalizarService(
          documento: ExpedicaoSepararConsultaModel.fromJson(doc),
          percurso: 31,
          usuario: 7,
          sessao: sessao,
        ).execute(
          atualizarTelas: (estado) async {
            if (falha == 'grade') throw AppError('Falha na grade');
            telas.add(estado);
          },
        );

    setUp(() {
      config.recovery.register('grades', () async {});
      doc = {
        'CodEmpresa': 1,
        'CodSepararEstoque': 71,
        'Origem': 'OB',
        'CodOrigem': 7,
        'CodTipoOperacaoExpedicao': 1,
        'NomeTipoOperacaoExpedicao': 'Teste',
        'TipoEntidade': 'C',
        'CodEntidade': 2,
        'NomeEntidade': 'Cliente',
        'CodPrioridade': 1,
        'NomePrioridade': 'Normal',
        'HoraEmissao': '10:00:00',
        'Situacao': 'SEPARANDO',
      };
      etapa = 'EM SEPARACAO';
      resultado = 'SEPARADO';
      falha = '';
      recibos = [];
      telas = [];
      socket.respond = (body) {
        final event = (socket.sent.last['event'] as String).split(' ').last;
        if (event == 'separacao.finalizar') {
          if (falha == 'conflito') {
            socket.reply(body, {
              'Error': ['[50092] Dados alterados.'],
            });
            return;
          }
          final r = <String, dynamic>{
            ...body['Mutation'].single,
            'Situacao': resultado,
          };
          if (falha != 'antes') {
            doc['Situacao'] = resultado;
            etapa = falha == 'divergente' ? 'EM SEPARACAO' : resultado;
            recibos.add({...r});
          }
          if (falha == 'timeout') return;
          if (falha == 'antes' || falha == 'depois') {
            socket.onclose('transport close');
            return;
          }
          if (falha == 'recibo') r['CodUsuario'] = 8;
          socket.reply(body, {
            'Session': body['Session'],
            'Mutation': [r],
          });
          return;
        }
        final rows = switch (event) {
          'separar.item.consulta' => [
            {
              ...doc,
              'Item': '00001',
              'CodProduto': 40,
              'NomeProduto': 'Teste',
              'Ativo': 'S',
              'CodTipoProduto': 'P',
              'CodUnidadeMedida': 'UN',
              'NomeUnidadeMedida': 'Unidade',
              'CodGrupoProduto': 1,
              'NomeGrupoProduto': 'Grupo',
              'CodLocalArmazenagem': 1,
              'NomeLocaArmazenagem': 'Loja',
              'Quantidade': falha.startsWith('exato')
                  ? '99999999999999.2001'
                  : falha == 'lote'
                  ? '0.4'
                  : '0.3',
              'QuantidadeInterna': '0.3',
              'QuantidadeExterna': '0',
              'QuantidadeSeparacao': falha.startsWith('exato')
                  ? '99999999999999.0001'
                  : '0.1',
              'QuantidadeFaltaEstoque': '0.2',
            },
          ],
          'separacao.item.consulta' => [
            for (final tipo in ['FN', 'QE'])
              {
                'CodEmpresa': 1,
                'CodSepararEstoque': 71,
                'CodCarrinhoPercurso': 31,
                'CodCarrinho': 8,
                'ItemCarrinhoPercurso': '00001',
                'Item': tipo == 'FN' ? '00001' : '00002',
                'CodProduto': 40,
                'CodUnidadeMedida': falha == 'unidade' ? 'CX' : 'UN',
                'Quantidade': falha.startsWith('exato') && tipo == 'FN'
                    ? (falha == 'exato'
                          ? '99999999999999.0001'
                          : '99999999999999.0002')
                    : (tipo == 'FN') == (falha != 'invertidos')
                    ? '0.1'
                    : '0.2',
                'Situacao': falha == 'lote' && tipo == 'FN' ? 'SP' : tipo,
              },
          ],
          'separar.select' => [doc],
          'carrinho.select' => [
            {
              'CodEmpresa': 1,
              'CodCarrinho': 8,
              'Ativo': 'S',
              'Descricao': 'Teste',
              'CodigoBarras': '8',
              'Situacao': 'SEPARADO',
            },
          ],
          'carrinho.percurso.select' => [
            {...percurso.toJson(), 'Situacao': etapa},
          ],
          'carrinho.percurso.estagio.select' => [
            {
              ...percurso.toJson(),
              'Item': '00001',
              'CodCarrinho': 8,
              'CodPercursoEstagio': 1,
              'CodUsuarioInicio': 7,
              'NomeUsuarioInicio': 'Teste',
              if (falha != 'sem data') 'DataFinalizacao': '2026-11-13',
              'HoraFinalizacao': '10:01:00',
              'Situacao': falha == 'aberto' || falha == 'lote'
                  ? 'SEPARANDO'
                  : 'SEPARADO',
            },
          ],
          'separacao.item.select' => [
            {
              'CodEmpresa': 1,
              'CodSepararEstoque': 71,
              'CodCarrinhoPercurso': 31,
              'ItemCarrinhoPercurso': '00001',
              'Item': '00001',
              'CodProduto': 40,
              'CodUnidadeMedida': 'UN',
              'SessionId': 'original',
              'CodSeparador': 7,
              'NomeSeparador': 'Teste',
              'Quantidade': '1',
              'Situacao': falha == 'pendente'
                  ? 'SP'
                  : resultado == 'PENDENCIA ESTOQUE'
                  ? 'QE'
                  : 'FN',
            },
          ],
          'separacao.finalizar.recibo' => recibos,
          _ => throw StateError(event),
        };
        socket.reply(body, {'Session': body['Session'], 'Data': rows});
      };
    });
    for (final acao in ['salvar', 'cancelar']) {
      for (final caso in [
        'aberto',
        'total',
        'parcial',
        'QE',
        'queda',
        'queda CP',
        'antes do commit',
        'ausente',
        'duplicado',
        'percurso',
        'estado',
        'autor',
        'uuid',
        'avanço OB',
        'avanço CP',
      ]) {
        test('carrinho $acao e fechamento automático: $caso', () async {
          if (caso.endsWith('CP')) doc['Origem'] = 'CP';
          final servico = SepararFinalizarService(
            documento: ExpedicaoSepararConsultaModel.fromJson(doc),
            percurso: 31,
            usuario: 7,
            sessao: 'service-test',
          );
          resultado = switch (caso) {
            'parcial' => 'SEPARADO PARCIAL',
            'QE' => 'PENDENCIA ESTOQUE',
            _ => 'SEPARADO',
          };
          final valido = <String, dynamic>{
            'CodEmpresa': 1,
            'CodSepararEstoque': 71,
            'CodCarrinhoPercurso': 31,
            'CodUsuario': 3,
            'Situacao': resultado,
            'Operacao': '02e0fb08-69b7-4886-a08a-4ff5f52edac3',
          };
          var fotos = 0;
          final responder = socket.respond!;
          socket.respond = (body) {
            if (!body.containsKey('Mutation')) return responder(body);
            if (caso != 'aberto' && caso != 'antes do commit') {
              doc['Situacao'] = resultado;
              etapa = caso.startsWith('avanço') ? 'EM CONFERENCIA' : resultado;
              if (caso != 'ausente') {
                recibos.add({
                  ...valido,
                  if (caso == 'percurso') 'CodCarrinhoPercurso': 32,
                  if (caso == 'estado') 'Situacao': 'SEPARADO PARCIAL',
                  if (caso == 'autor') 'CodUsuario': 0,
                  if (caso == 'uuid') 'Operacao': 'inválido',
                });
              }
              if (caso == 'duplicado') recibos.add(valido);
            }
            if (caso.startsWith('queda') || caso == 'antes do commit') {
              socket.onclose('transport close');
              return;
            }
            socket.reply(body, {
              'Mutation': [
                {'CodEmpresa': 1},
              ],
            });
          };
          final operacao = servico.acompanharCarrinho(
            enviar: () async {
              await config.mutateMapped(
                eventSuffix: 'separacao.carrinho.$acao',
                mutation: [
                  {'CodEmpresa': 1},
                ],
                fromJson: (_) => true,
              );
            },
            conferirCarrinho:
                ({
                  required bool exigirConfirmacao,
                  required relerDocumento,
                }) async {
                  final estado = await relerDocumento();
                  expect(
                    exigirConfirmacao || estado.fechado,
                    caso != 'antes do commit',
                  );
                  expect(estado.armazenagem, caso.endsWith('CP'));
                  fotos++;
                },
          );
          if ([
            'aberto',
            'total',
            'parcial',
            'QE',
            'avanço OB',
          ].contains(caso)) {
            await operacao;
            expect(fotos, 1);
          } else {
            await expectLater(operacao, throwsA(isA<AppError>()));
            if (caso.startsWith('queda') || caso == 'antes do commit') {
              socket.onconnect('nova', null);
            } else {
              await expectLater(
                config.recovery.refresh(),
                throwsA(isA<AppError>()),
              );
              expect(config.recovery.needsRefresh, isTrue);
              recibos = [valido];
              etapa = resultado;
            }
            await config.recovery.refresh();
            expect(fotos, greaterThan(0));
            expect(config.recovery.needsRefresh, isFalse);
          }
          expect(escritas(), hasLength(1));
          expect(
            socket.sent.last['event'],
            endsWith(' separacao.finalizar.recibo'),
          );
          expect(filters(socket.sent.last), {
            'CodEmpresa': 1,
            'CodSepararEstoque': 71,
          });
        });
      }
    }
    test(
      'Recuperação conserva a quarta casa acima da precisão de double',
      () async {
        final consulta = SepararConsultaServices(
          codEmpresa: 1,
          codSepararEstoque: 71,
        );
        falha = 'exato';
        await consulta.validarTotaisDocumento(emEdicao: true);
        falha = 'exatoDivergente';
        await expectLater(
          consulta.validarTotaisDocumento(emEdicao: true),
          throwsA(isA<AppError>()),
        );
      },
    );
    test('Após lote, aceita SP parcial somente na edição e recusa totais divergentes', () async {
      final consulta = SepararConsultaServices(
        codEmpresa: 1,
        codSepararEstoque: 71,
      );
      falha = 'lote';
      await consulta.validarTotaisDocumento(emEdicao: true);
      await expectLater(
        consulta.validarTotaisDocumento(),
        throwsA(isA<AppError>()),
      );
      falha = 'invertidos';
      await expectLater(
        consulta.validarTotaisDocumento(emEdicao: true),
        throwsA(isA<AppError>()),
      );
      expect(escritas(), isEmpty);
    });
    test(
      'compara físico e QE por unidade, mesmo quando o total coincide',
      () async {
        final consulta = SepararConsultaServices(
          codEmpresa: 1,
          codSepararEstoque: 71,
        );
        await consulta.validarTotaisDocumento();
        for (final caso in ['invertidos', 'unidade']) {
          falha = caso;
          await expectLater(
            consulta.validarTotaisDocumento(),
            throwsA(isA<AppError>()),
          );
        }
        expect(escritas(), isEmpty);
      },
    );
    for (final estado in [
      'SEPARADO',
      'SEPARADO PARCIAL',
      'PENDENCIA ESTOQUE',
    ]) {
      test('CRUD não envia $estado no documento nem no percurso SE', () async {
        final cabecalho = ExpedicaoSepararModel.fromJson({
          ...doc,
          'Situacao': estado,
        });
        final rota = percurso.copyWith(situacao: ' ${estado.toLowerCase()} ');
        final erro = throwsA(
          isA<AppError>().having((e) => e.identifier, 'código', '50092'),
        );
        await expectLater(SepararRepository().update(cabecalho), erro);
        await expectLater(SepararRepository().insert(cabecalho), erro);
        await expectLater(CarrinhoPercursoRepository().update(rota), erro);
        await expectLater(CarrinhoPercursoRepository().insert(rota), erro);
        expect(socket.sent, isEmpty);
      });
      test('confirma $estado sem CRUD nem envio duplo', () async {
        resultado = estado;
        final envio = finalizar();
        await expectLater(finalizar(), throwsA(isA<AppError>()));
        await envio;
        expect(telas, [estado]);
        final pedido = escritas().single;
        expect(pedido['event'], 'service-test separacao.finalizar');
        expect(pedido['Mutation'], [
          {
            'CodEmpresa': 1,
            'CodSepararEstoque': 71,
            'CodCarrinhoPercurso': 31,
            'CodUsuario': 7,
            'Operacao': matches(r'^[a-f0-9-]{14}4[a-f0-9-]{21}$'),
          },
        ]);
      });
    }
    for (final caso in [
      'aberto',
      'sem data',
      'pendente',
      'sessão',
      'outro percurso',
      'conflito',
      'divergente',
      'grade',
      'recibo',
    ]) {
      test('bloqueia $caso sem repetir', () async {
        falha = caso;
        if (caso == 'outro percurso') etapa = 'SEPARADO';
        await expectLater(
          finalizar(sessao: caso == 'sessão' ? 'antiga' : 'service-test'),
          throwsA(isA<AppError>()),
        );
        expect(
          escritas(),
          hasLength(
            [
                  'aberto',
                  'sem data',
                  'pendente',
                  'sessão',
                  'outro percurso',
                ].contains(caso)
                ? 0
                : 1,
          ),
        );
        expect(telas, isEmpty);
        if (caso == 'divergente') expect(config.recovery.needsRefresh, isTrue);
      });
    }
    for (final caso in [
      'antes',
      'depois',
      'autor',
      'sem recibo',
      'outro operador',
      'conferência',
      'armazenagem',
      'avanço inválido CP',
      'estado errado',
    ]) {
      test('reconcilia queda $caso pelo recibo sem repetir', () async {
        if (caso == 'armazenagem' || caso == 'avanço inválido CP') {
          doc['Origem'] = 'CP';
        }
        falha = caso == 'antes' ? 'antes' : 'depois';
        await expectLater(finalizar(), throwsA(isA<AppError>()));
        if (caso == 'autor' || caso == 'outro operador') {
          recibos.single['CodUsuario'] = 3;
        }
        if (caso == 'outro operador') {
          recibos.single['Operacao'] = '02e0fb08-69b7-4886-a08a-4ff5f52edac3';
        }
        if (caso == 'sem recibo') recibos.clear();
        if (caso == 'estado errado') {
          recibos.single['Situacao'] = 'SEPARADO PARCIAL';
        }
        if (caso == 'conferência') etapa = 'EM CONFERENCIA';
        if (caso == 'avanço inválido CP') etapa = 'EM CONFERENCIA';
        socket.onconnect('nova', null);
        if ([
          'autor',
          'sem recibo',
          'estado errado',
          'avanço inválido CP',
        ].contains(caso)) {
          await expectLater(
            config.recovery.refresh(),
            throwsA(isA<AppError>()),
          );
          expect(config.recovery.needsRefresh, isTrue);
        } else {
          await config.recovery.refresh();
          expect(config.recovery.needsRefresh, isFalse);
        }
        expect(config.recovery.blocksMutation, isTrue);
        if (caso == 'avanço inválido CP') {
          expect(escritas(), hasLength(1));
          return;
        }
        expect(socket.sent.last['event'], 'nova separacao.finalizar.recibo');
        expect(filters(socket.sent.last), {
          'CodEmpresa': 1,
          'CodSepararEstoque': 71,
        });
        expect(escritas(), hasLength(1));
        expect(telas, isEmpty);
      });
    }
    testWidgets('timeout após commit confere recibo sem reenvio', (
      tester,
    ) async {
      falha = 'timeout';
      final envio = finalizar();
      await tester.pump();
      await tester.pump(const Duration(seconds: 31));
      await envio;
      expect(
        socket.sent.last['event'],
        'service-test separacao.finalizar.recibo',
      );
      expect(config.recovery.needsRefresh, isFalse);
      expect(escritas(), hasLength(1));
    });
  });

  CarrinhoPercursoEstagioAdicionarService abrir() =>
      CarrinhoPercursoEstagioAdicionarService(
        carrinho: ExpedicaoCarrinhoModel(
          codEmpresa: 1,
          codCarrinho: 4,
          descricao: 'Teste',
          ativo: 'S',
          codigoBarras: '0004',
          situacao: 'CONFERINDO',
        ),
        carrinhoPercurso: percurso,
      );

  test('serviço genérico recusa CO antes de consultar ou reservar', () async {
    await expectLater(abrir().execute(), throwsA(isA<AppError>()));
    expect(socket.sent, isEmpty);
    expect(config.recovery.needsRefresh, isFalse);
  });

  test(
    'consulta de estágio ordena por percurso e item nas duas origens',
    () async {
      await SepararConsultaServices(
        codEmpresa: 1,
        codSepararEstoque: 71,
      ).carrinhosPercurso();
      await ConferirConsultaServices(
        codEmpresa: 1,
        codConferir: 81,
      ).carrinhosPercurso();
      expect(filters(socket.sent[0]), {
        'CodEmpresa': 1,
        'Origem': 'SE',
        'CodOrigem': 71,
      });
      expect(filters(socket.sent[1]), {
        'CodEmpresa': 1,
        'Origem': 'CO',
        'CodOrigem': 81,
      });
      for (final body in socket.sent) {
        expect(
          body['OrderBy'],
          'order_by=CodCarrinhoPercurso,Item&order_direction=ASC,ASC',
        );
      }
    },
  );

  test(
    'janela exige carrinho mas unidades consultam documento inteiro',
    () async {
      final service = ConferirConsultaServices(codEmpresa: 1, codConferir: 81);
      await service.itensConferir(codCarrinho: 4);
      await service.itensConferencia(codCarrinho: 4);
      await service.itensConferirUnidades();
      for (final body in socket.sent.take(2)) {
        expect(filters(body), {
          'CodEmpresa': 1,
          'CodConferir': 81,
          'CodCarrinho': 4,
        });
      }
      expect(filters(socket.sent.last), {'CodEmpresa': 1, 'CodConferir': 81});
      expect(
        socket.sent.last['OrderBy'],
        'order_by=Item,ItemUnidadeMedida&order_direction=ASC,ASC',
      );
    },
  );

  test(
    'itens do carrinho consultam ItemCarrinhoPercurso com 5 dígitos',
    () async {
      await SepararConsultaServices(
        codEmpresa: 1,
        codSepararEstoque: 71,
      ).itensCarrinho(7, itemCarrinhoPercurso: '7');
      expect(filters(socket.sent.single), {
        'CodEmpresa': 1,
        'CodSepararEstoque': 71,
        'CodCarrinho': 7,
        'ItemCarrinhoPercurso': '00007',
      });
    },
  );

  test('carrinhos a conferir usam chave composta na paginação', () async {
    await ConferirConsultaServices(
      codEmpresa: 1,
      codConferir: 81,
    ).carrinhosConferir();
    expect(
      socket.sent.single['OrderBy'],
      'order_by=CodCarrinhoPercurso,ItemCarrinhoPercurso&order_direction=ASC,ASC',
    );
  });

  test(
    'atualização seleciona percurso ativo mais recente antes de gravar',
    () async {
      socket.respond = (body) => socket.reply(
        body,
        body.containsKey('Mutation')
            ? {'Mutation': body['Mutation']}
            : {
                'Data': [percurso.toJson()],
              },
      );
      await ExpedicaoPercursoAtualizarService(
        codEmpresa: 1,
        origem: 'SE',
        codOrigem: 71,
        situacao: 'EM SEPARACAO',
      ).execute();
      expect(
        socket.sent.first['OrderBy'],
        'order_by=CodCarrinhoPercurso&order_direction=DESC',
      );
      expect(socket.sent.first['Pagination'], 'LIMIT=1&OFFSET=0&PAGE=1');
      expect(socket.sent.last['Mutation']['CodCarrinhoPercurso'], 31);
      expect(socket.sent.last['Mutation']['Situacao'], 'EM SEPARACAO');
      expect((socket.sent.first['Where'] as List).last, {
        'key': 'Situacao',
        'operator': '!=',
        'value': 'CANCELADA',
      });
    },
  );
}
