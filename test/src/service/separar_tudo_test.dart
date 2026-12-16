import 'package:app_expedicao/src/repository/expedicao_separacao_item/edicao_carrinho_separacao_repository.dart';
import 'package:app_expedicao/src/service/pendencia_lote_separacao.dart';

import 'dart:io';

import 'package:app_expedicao/src/service/separacao_remover_item_service.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/service/lote_separacao.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_consulta_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../app/app_socket_recovery_test.dart' show MemorySocket;
import '../app/two_collectors_recovery_test.dart' show ServerFixture;

class _SocketLocal extends AppSocketConfig {
  _SocketLocal(MemorySocket socket) : super(socketFactory: (_, _) => socket);
  @override
  String get servidor => 'http://teste:1200';
}

void main() {
  late Directory diretorio;
  TestWidgetsFlutterBinding.ensureInitialized();
  late MemorySocket socket;
  late AppSocketConfig config;
  late ExpedicaoCarrinhoPercursoEstagioConsultaModel alvo;
  late Map<int, int?> setores;
  final server = ServerFixture('separacao.item');
  final etapa = {
    ...server.makeRow(1, 1, 's'),
    'Origem': 'SE',
    'CodOrigem': 10,
    'Situacao': 'SEPARANDO',
    'CodUsuarioInicio': 1,
    'NomeUsuarioInicio': 'Teste',
    'DataInicio': '2026-12-15',
    'HoraInicio': '10:00:00',
    'CodPercursoEstagio': 8,
    'CarrinhoAgrupador': 'N',
    'Ativo': 'S',
  };
  late List<Map<String, dynamic>> scans;
  late List<Map<String, dynamic>> comandos;
  late int total;
  late String falha;
  setUp(() {
    total = 183;
    falha = '';
    comandos = [];
    scans = [];
    socket = MemorySocket();
    diretorio = Directory.systemTemp.createTempSync('expedicao-lote-');
    addTearDown(() => diretorio.delete(recursive: true));
    config = _SocketLocal(socket);
    config.initSocket();
    Get.put(config);
    socket.onconnect('s', null);
    Get.put(
      ProcessoExecutavelModel.empty().copyWith(
        codEmpresa: 1,
        codOrigem: 10,
        origem: 'SE',
        codUsuario: 1,
      ),
    );
    setores = {};
    alvo = ExpedicaoCarrinhoPercursoEstagioConsultaModel.fromJson(etapa);
    socket.respond = (body) {
      final canal = (socket.sent.last['event'] as String).split(' ').last;
      if (canal == 'separacao.carrinho.edicao') {
        final where = {for (final e in body['Where']) e['key']: e['value']};
        expect(where, {
          'CodEmpresa': 1,
          'CodSepararEstoque': 10,
          'CodCarrinho': 94,
          'CodCarrinhoPercurso': 100,
          'ItemCarrinhoPercurso': '00001',
        });
        socket.reply(body, {
          'Session': 's',
          'Data': [
            {
              ...where,
              'VersaoEdicao': falha == 'versao' ? 'a' * 64 : 'A' * 64,
              if (falha == 'etapa') 'CodCarrinho': 23,
            },
          ],
        });
        return;
      }
      final f8 = canal == 'separacao.carrinho.reconferirTudo';
      if (f8 || canal == 'separacao.carrinho.separarTudo') {
        final comando = body['Mutation'].single as Map<String, dynamic>;
        comandos.add(comando);
        if (falha == 'conflito') {
          socket.reply(body, {
            'Error': ['[50092] Saldo alterado.'],
          });
          return;
        }
        if (f8) {
          final ids = {for (final i in comando['Itens']) i['Item']};
          if (falha != 'ausente') {
            scans.removeWhere((i) => ids.contains(i['Item']));
          }
          if (falha == 'perdeuQE') {
            scans.removeWhere((i) => i['Situacao'] == 'QE');
          }
        } else if (falha != 'ausente') {
          var ultimo = scans.fold<int>(0, (maior, s) {
            final id = int.parse(s['Item']);
            return id > maior ? id : maior;
          });
          for (final i in comando['Itens'] as List) {
            scans.add({
              ...server.makeRow(++ultimo, num.parse(i['Quantidade']), 's'),
              'CodProduto': i['CodProduto'],
            });
          }
        }
        if (falha == 'queda') {
          socket.onclose('transport close');
          return;
        }
        final recibo = Map.of(comando)
          ..remove('Itens')
          ..remove('VersaoEdicao');
        socket.reply(body, {
          'Session': 's',
          'Mutation': [
            {
              ...recibo,
              (f8 ? 'ItensRemovidos' : 'ItensAdicionados'): falha == 'contagem'
                  ? 2
                  : comando['Itens'].length,
              if (falha == 'uuid') 'Operacao': 'outra',
              if (falha == 'extra') 'Situacao': 'SEPARANDO',
            },
          ],
        });
        return;
      }
      if (canal == 'separacao.item.delete') {
        socket.reply(body, {'Mutation': body['Mutation']});
        return;
      }
      if (canal == 'separacao.item.consulta') {
        expect(body['Where'].last['value'], '00001');
        socket.reply(body, {'Data': scans});
        return;
      }
      final pag = Uri.splitQueryString(body['Pagination']);
      final rows = switch (canal) {
        'separar.item.select' => List.generate(
          total,
          (index) => {
            ...server.makeRow(index + 1, index == 0 ? 3.25 : 1, 's'),
            'CodOrigem': 10,
            'CodSetorEstoque': setores[index + 123],
            'Origem': 'OB',
            'CodProduto': falha == 'duplicado' ? 123 : 123 + index,
            if (falha == 'precisao') 'Quantidade': '99999999999999.9999',
            if (falha == 'zero' && index == 1) 'Quantidade': '0',
            'CodLocalArmazenagem': 1,
            'QuantidadeInterna': '1',
            'QuantidadeExterna': '0',
            'QuantidadeSeparacao': '0',
          },
        ),
        'separacao.item.select' => scans,
        'carrinho.percurso.estagio.select' => [
          etapa,
          {
            ...etapa,
            'Item': '00003',
            'CodCarrinho': 95,
            'Situacao': 'SEPARADO',
          },
          {
            ...etapa,
            'Item': '00002',
            'HoraInicio': falha == 'posterior' ? '11:00:00' : '09:00:00',
            'Situacao': 'CANCELADA',
          },
        ],
        _ => throw StateError(canal),
      };
      socket.reply(body, {
        'Data': rows
            .skip(int.parse(pag['OFFSET']!))
            .take(int.parse(pag['LIMIT']!))
            .toList(),
      });
    };
  });
  tearDown(() => Get.reset());
  Future<LoteSeparacao> prepararLote({bool f8 = false}) =>
      LoteSeparacao.preparar(
        alvo,
        diretorio: diretorio,
        reconferir: f8,
        visiveis: scans
            .where((i) => i['ItemCarrinhoPercurso'] == '00001')
            .map(
              (i) => ExpedicaSeparacaoItemConsultaModel.fromJson({
                ...i,
                'CodSetorEstoque': setores[i['CodProduto']],
              }),
            )
            .toList(),
      );
  Future<void> executar({bool f8 = false}) async {
    final lote = await prepararLote(f8: f8);
    await lote.executar();
  }

  void preparar(int n) {
    total = n;
    scans = List.generate(
      n,
      (i) => {
        ...server.makeRow(i + 1, 1, 'anterior'),
        'CodProduto': 123 + i,
        if (i == 0) 'Situacao': 'QE',
        if (i == 1) ...{'Situacao': 'FN', 'ItemCarrinhoPercurso': '00003'},
      },
    );
    scans.add({...server.makeRow(n + 1, 4, 's'), 'Situacao': 'CA'});
    scans.add({
      ...server.makeRow(n + 2, 10, 's'),
      'ItemCarrinhoPercurso': '00002',
    });
  }

  for (final n in [183, 519, 1501]) {
    test(
      'F7 lê $n linhas e todas as leituras, ignora CA e estágio cancelado, desconta QE e FN uma vez',
      () async {
        preparar(n);
        await executar();
        final comando = comandos.single;
        expect(
          comando['Operacao'],
          matches(
            RegExp(
              r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
            ),
          ),
        );
        expect(comando, {
          'CodEmpresa': 1,
          'CodSepararEstoque': 10,
          'CodCarrinhoPercurso': 100,
          'CodCarrinho': 94,
          'ItemCarrinhoPercurso': '00001',
          'CodUsuario': 1,
          'Operacao': comando['Operacao'],
          'VersaoEdicao': 'A' * 64,
          'Itens': [
            {
              'CodProduto': 123,
              'CodUnidadeMedida': 'UN',
              'Quantidade': '2.2500',
            },
          ],
        });
        await expectLater(executar(), throwsA(isA<AppError>()));
        expect(comandos, hasLength(1));
      },
    );
  }
  for (final modo in [
    'contagem',
    'uuid',
    'extra',
    'ausente',
    'queda',
    'conflito',
    'posterior',
    'duplicado',
  ]) {
    test('F7 bloqueia $modo sem repetir nem usar CRUD', () async {
      preparar(183);
      falha = modo;
      await expectLater(executar(), throwsA(isA<AppError>()));
      expect(
        comandos,
        hasLength({'posterior', 'duplicado'}.contains(modo) ? 0 : 1),
      );
      if (!{'duplicado', 'posterior', 'conflito'}.contains(modo)) {
        expect(config.recovery.blocksMutation, isTrue);
      }
      expect(
        socket.sent.where((e) => e.containsKey('Mutation')).length,
        comandos.length,
      );
    });
  }
  test(
    'F7 envia 1501 saldos em uma única mutação e relê quatro páginas',
    () async {
      total = 1501;
      await executar();
      expect(comandos.single['Itens'], hasLength(1501));
      expect(scans, hasLength(1501));
      await expectLater(executar(), throwsA(isA<AppError>()));
      expect(comandos, hasLength(1));
    },
  );
  test('F7 ignora demanda zero e envia somente saldo positivo', () async {
    total = 2;
    falha = 'zero';
    await executar();
    expect(comandos.single['Itens'], hasLength(1));
    expect(scans.single['CodProduto'], 123);
  });
  test('F7 recusa clique simultâneo', () async {
    preparar(183);
    final primeiro = executar();
    await expectLater(executar(), throwsA(isA<AppError>()));
    await primeiro;
    expect(comandos, hasLength(1));
  });

  test('F7 preserva saldo 0.0001 no limite decimal(18,4)', () async {
    total = 1;
    falha = 'precisao';
    scans = [
      {
        ...server.makeRow(1, 1, 'anterior'),
        'Quantidade': '99999999999999.9998',
      },
    ];
    await executar();
    expect(comandos.single['Itens'].single['Quantidade'], '0.0001');
  });
  test(
    'Lixeira após F8 rejeita leitura nova, ausente ou de outro setor',
    () async {
      Get.find<ProcessoExecutavelModel>().codSetorEstoque = 1;
      final original = server.makeRow(1, 1, 'operador');
      final selecionada = ExpedicaSeparacaoItemConsultaModel.fromJson(original);
      final remocao = SeparacaoRemoverItemService(
        percursoEstagioConsulta: alvo,
      );
      for (final alteracao in [
        null,
        {'CodSetorEstoque': 2},
        {'CodProduto': 777},
        {'SessionId': 'outra'},
        {'Quantidade': '1.0001'},
        {'ItemCarrinhoPercurso': '00002'},
        {'Situacao': 'QE'},
      ]) {
        scans = [
          if (alteracao != null) {...original, ...alteracao},
        ];
        await expectLater(
          remocao.remove(selecionada),
          throwsA(isA<AppError>()),
        );
      }
      expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
      scans = [original];
      await remocao.remove(selecionada);
      expect(socket.sent.where((e) => e.containsKey('Mutation')), hasLength(1));
    },
  );
  void misto() {
    total = 5;
    setores = {123: 1, 124: 2, 125: null, 126: 0, 127: 2};
    Get.find<ProcessoExecutavelModel>().codSetorEstoque = 1;
    scans = [
      {...server.makeRow(1, 0.25, 'anterior'), 'CodSeparador': 9},
      {...server.makeRow(2, 1, 'antiga'), 'CodProduto': 124},
      {...server.makeRow(3, 1, 's'), 'CodProduto': 125},
      {...server.makeRow(4, 1, 's'), 'CodProduto': 126},
      {...server.makeRow(5, 1, 's'), 'Situacao': 'QE'},
      {...server.makeRow(6, 1, 's'), 'Situacao': 'CA'},
      {...server.makeRow(7, 1, 's'), 'ItemCarrinhoPercurso': '00002'},
      {...server.makeRow(8, 1, 's'), 'CodProduto': 123},
    ];
  }

  for (final setor in [1, 0, null]) {
    test(
      'F7 setor $setor desconta o físico e QE e conserva produto sem setor',
      () async {
        misto();
        Get.find<ProcessoExecutavelModel>().codSetorEstoque = setor;
        scans.removeWhere((i) => [125, 126].contains(i['CodProduto']));
        await executar();
        final itens = comandos.single['Itens'] as List;
        expect(itens.map((i) => i['CodProduto']), [
          123,
          125,
          126,
          if (setor != 1) 127,
        ]);
        expect(itens.first['Quantidade'], '1.0000');
      },
    );
    test(
      'F8 setor $setor preserva QE, CA, outro estágio e SP não autorizadas',
      () async {
        misto();
        Get.find<ProcessoExecutavelModel>().codSetorEstoque = setor;
        await executar(f8: true);
        final comando = comandos.single;
        final itens = comando['Itens'] as List;
        expect(comando['CodUsuario'], 1);
        expect(comando['VersaoEdicao'], 'A' * 64);
        expect(comando['ItemCarrinhoPercurso'], '00001');
        expect(itens.first, {
          'Item': '00001',
          'CodProduto': 123,
          'CodUnidadeMedida': 'UN',
          'Quantidade': '0.2500',
          'CodSeparador': 9,
          'SessionId': 'anterior',
        });
        expect(itens.map((i) => i['Item']), [
          '00001',
          if (setor != 1) '00002',
          '00003',
          '00004',
          '00008',
        ]);
        expect(scans.map((i) => i['Item']), [
          if (setor == 1) '00002',
          '00005',
          '00006',
          '00007',
        ]);
      },
    );
  }
  for (final f8 in [true, false]) {
    test('Sem itens no setor não envia lote (F8=$f8)', () async {
      misto();
      setores = {for (var i = 123; i <= 127; i++) i: 2};
      await expectLater(
        executar(f8: f8),
        throwsA(
          isA<AppError>().having(
            (e) => e.message,
            'aviso',
            contains('seu setor'),
          ),
        ),
      );
      expect(comandos, isEmpty);
    });
    test('Troca do setor após confirmação invalida a foto (F8=$f8)', () async {
      misto();
      final lote = await prepararLote(f8: f8);
      Get.find<ProcessoExecutavelModel>().codSetorEstoque = 2;
      await expectLater(lote.executar(), throwsA(isA<AppError>()));
      expect(comandos, isEmpty);
    });
    for (final modo in ['etapa', 'versao']) {
      test('Recusa $modo da edição antes da escrita (F8=$f8)', () async {
        misto();
        falha = modo;
        await expectLater(executar(f8: f8), throwsA(isA<AppError>()));
        expect(comandos, isEmpty);
      });
    }
  }
  test('F8 não apaga leitura não vista pelo operador', () async {
    misto();
    await expectLater(
      LoteSeparacao.preparar(alvo, reconferir: true, visiveis: const []),
      throwsA(isA<AppError>()),
    );
    expect(comandos, isEmpty);
  });
  test(
    'F8 lê todas as páginas, preserva quatro casas e não repete confirmação',
    () async {
      total = 1;
      scans = List.generate(
        1501,
        (i) => server.makeRow(i + 1, 0.0001, 'original'),
      );
      final lote = await prepararLote(f8: true);
      final primeira = lote.executar();
      await expectLater(lote.executar(), throwsA(isA<AppError>()));
      await primeira;
      expect(comandos.single['Itens'], hasLength(1501));
      expect(scans, isEmpty);
    },
  );
  for (final modo in [
    'queda',
    'contagem',
    'uuid',
    'extra',
    'ausente',
    'perdeuQE',
    'conflito',
  ]) {
    test('F8 trata $modo sem reenvio nem DELETE', () async {
      misto();
      falha = modo;
      await expectLater(executar(f8: true), throwsA(isA<AppError>()));
      expect(comandos, hasLength(1));
      expect(socket.sent.where((e) => e.containsKey('Mutation')), hasLength(1));
      if (modo != 'conflito') expect(config.recovery.blocksMutation, isTrue);
    });
  }

  test('Falha na grade após recibo do F7 conserva a confirmação até a revisão completa', () async {
    total = 1;
    var revisoes = 0;
    final lote = await LoteSeparacao.preparar(
      alvo,
      diretorio: diretorio,
      reconferir: false,
      visiveis: const [],
      atualizarTelas: () async {
        throw AppError('Falha ao carregar a grade');
      },
      revisar: (lote, recebido, impedido) async {
        expect(recebido, isTrue);
        revisoes++;
        return true;
      },
    );
    await expectLater(lote.executar(), throwsA(isA<AppError>()));
    final arquivo = PendenciaLoteSeparacao(
      config,
      1,
      10,
      1,
      diretorio: diretorio,
    ).arquivo;
    expect(arquivo.loteConfirmado.existsSync(), isTrue);
    config.recovery.register('grade', () async {});
    var consultas = 0;
    socket.respond = (body) {
      expect(
        socket.sent.last['event'],
        's separacao.carrinho.separarTudo.recibo',
      );
      consultas++;
      socket.reply(body, {
        'Session': 's',
        'Data': [
          if (consultas > 1)
            {
              for (final e in body['Where']) e['key']: e['value'],
              'ItensAdicionados': 1,
            },
        ],
      });
    };
    await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
    expect(arquivo.temLote, isTrue);
    await config.recovery.refresh();
    expect(revisoes, 1);
    expect(arquivo.temLote, isFalse);
    expect(socket.sent.where((e) => e.containsKey('Mutation')), hasLength(1));
  });

  for (final f8 in [false, true]) {
    for (final resposta in [
      'confirmado',
      'vazio',
      'tardio',
      'corrida',
      'decisaoInvalida',
      'divergente',
      'confirmadoSemRecibo',
    ]) {
      test('Reinício F8=$f8, recibo $resposta, sem repetir comando', () async {
        misto();
        falha = resposta == 'confirmadoSemRecibo' ? 'ausente' : 'queda';
        await expectLater(executar(f8: f8), throwsA(isA<AppError>()));
        final comando = Map.of(comandos.single);
        final total = (comando.remove('Itens') as List).length;
        comando.remove('VersaoEdicao');
        final nova = MemorySocket();
        final retomada = _SocketLocal(nova)..initSocket();
        addTearDown(retomada.onClose);
        nova.onconnect('nova', null);
        var arquivoResolvido = false;
        var autorizar = resposta != 'vazio';
        final registro = PendenciaLoteSeparacao(
          retomada,
          1,
          10,
          1,
          diretorio: diretorio,
          revisar: (lote, recebido, impedido) async {
            expect(lote.reconferir, f8);
            expect(
              recebido,
              !['vazio', 'corrida', 'decisaoInvalida'].contains(resposta) ||
                  (resposta == 'corrida' && arquivoResolvido),
            );
            return autorizar;
          },
        );
        final arquivo = registro.arquivo;
        final disco = arquivo.loteConfirmado.existsSync()
            ? arquivo.loteConfirmado
            : arquivo.lote;
        expect(disco.readAsStringSync(), isNot(contains('SessionId')));
        expect(disco.readAsStringSync(), isNot(contains('Itens')));
        expect(
          PendenciaLoteSeparacao(
            retomada,
            1,
            10,
            2,
            diretorio: diretorio,
          ).arquivo.temLote,
          isFalse,
        );
        var consultas = 0;
        var leituras = 0;
        var modo = resposta;
        nova.respond = (body) {
          if (body.containsKey('Mutation')) {
            expect(
              nova.sent.last['event'],
              'nova separacao.carrinho.${f8 ? "reconferirTudo" : "separarTudo"}.resolver',
            );
            expect(body['Mutation'], [comando]);
            expect(autorizar, isTrue);
            arquivoResolvido = true;
            nova.reply(body, {
              'Session': 'nova',
              'Mutation': [
                {
                  ...comando,
                  'Aplicada': modo == 'decisaoInvalida'
                      ? 'false'
                      : modo == 'corrida',
                },
              ],
            });
            return;
          }
          consultas++;
          expect(
            nova.sent.last['event'],
            'nova separacao.carrinho.${f8 ? "reconferirTudo" : "separarTudo"}.recibo',
          );
          expect({
            for (final e in body['Where']) e['key']: e['value'],
          }, comando);
          expect(body['Session'], 'nova');
          nova.reply(body, {
            'Session': 'nova',
            'Data': [
              if (modo != 'vazio' &&
                  modo != 'decisaoInvalida' &&
                  (modo != 'corrida' || arquivoResolvido) &&
                  modo != 'confirmadoSemRecibo' &&
                  !(modo == 'tardio' && consultas == 1))
                {
                  ...comando,
                  'Operacao': comando['Operacao'].toUpperCase(),
                  (f8 ? 'ItensRemovidos' : 'ItensAdicionados'): total,
                  if (modo == 'divergente') 'CodUsuario': 2,
                },
            ],
          });
        };
        retomada.recovery.register('grade', () async {
          leituras++;
        });
        registro.agendar();
        expect(retomada.recovery.blocksMutation, isTrue);
        if (modo == 'divergente' || modo == 'confirmadoSemRecibo') {
          await expectLater(
            retomada.recovery.refresh(),
            throwsA(isA<AppError>()),
          );
          expect(arquivo.temLote, isTrue);
          modo = 'confirmado';
        }
        if (modo == 'decisaoInvalida') {
          await expectLater(
            retomada.recovery.refresh(),
            throwsA(isA<AppError>()),
          );
          expect(arquivo.temLote, isTrue);
          modo = 'vazio';
        }
        if (!autorizar) {
          await expectLater(
            retomada.recovery.refresh(),
            throwsA(isA<AppError>()),
          );
          expect(arquivo.temLote, isTrue);
          autorizar = true;
        }
        await retomada.recovery.refresh();
        expect(arquivo.temLote, isFalse);
        expect(leituras, greaterThanOrEqualTo(2));
        expect(consultas, modo == 'tardio' ? 3 : greaterThanOrEqualTo(2));
        await expectLater(
          retomada.recovery.beforeMutation(),
          throwsA(
            isA<AppError>().having(
              (e) => e.message,
              'aviso',
              contains(
                modo == 'vazio' ? 'sem recibo' : 'confirmado pelo servidor',
              ),
            ),
          ),
        );
        expect(retomada.recovery.blocksMutation, isFalse);
        expect(
          nova.sent.where((e) => e.containsKey('Mutation')),
          hasLength(
            resposta == 'decisaoInvalida'
                ? 2
                : ['vazio', 'corrida'].contains(resposta)
                ? 1
                : 0,
          ),
        );
      });
    }

    test(
      'Limite real do pacote F8=$f8 aceita 15 mil e bloqueia excesso antes do envio',
      () {
        final repo = EdicaoCarrinhoSeparacaoRepository(config, alvo);
        final linha = <String, Object>{
          'CodProduto': 23456,
          'CodUnidadeMedida': 'UN',
          'Quantidade': '1.0000',
          if (f8) ...{
            'Item': '00001',
            'CodSeparador': 3,
            'SessionId': 's' * 20,
          },
        };
        OperacaoLote preparar(int n) => repo.prepararLote(
          reconferir: f8,
          usuario: 1,
          versao: 'A' * 64,
          itens: List.filled(n, linha),
        );
        expect(preparar(15000).total, 15000);
        if (f8) {
          linha['SessionId'] = 'ç' * 500;
        } else {
          linha['Quantidade'] = '99999999999999.9999';
        }
        expect(
          () => preparar(f8 ? 8500 : 99999),
          throwsA(
            isA<AppError>().having(
              (e) => e.message,
              'limite',
              contains('8 MiB'),
            ),
          ),
        );
        expect(socket.sent, isEmpty);
      },
    );
  }
}
