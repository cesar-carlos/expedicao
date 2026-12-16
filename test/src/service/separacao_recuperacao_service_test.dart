import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/service/percurso_separacao.dart';

import '../app/app_socket_recovery_test.dart' show MemorySocket;

void main() {
  const processo = PercursoSeparacao(1, 71);
  const percurso = {
    'CodEmpresa': 1,
    'CodCarrinhoPercurso': 31,
    'Origem': 'SE',
    'CodOrigem': 71,
    'Situacao': 'EM SEPARACAO',
  };
  final destino = {
    ...percurso,
    'CodCarrinho': 4,
    'CodPercursoEstagio': 8,
    'Item': '10',
    'Situacao': 'SEPARANDO',
    'DataInicio': '2026-12-15',
    'HoraInicio': '10:00:00',
    'CodUsuarioInicio': 7,
    'NomeUsuarioInicio': 'Teste',
    'CarrinhoAgrupador': 'N',
    'NomeCarrinho': 'Teste',
    'CodigoBarrasCarrinho': '4',
    'Ativo': 'S',
  };
  final origem = {...destino, 'Item': '9', 'Situacao': 'CANCELADA'};
  final velho = {
    ...origem,
    'CodCarrinhoPercurso': 33,
    'HoraInicio': '09:00:00',
  };
  final versao = 'AB12' * 16;
  late MemorySocket socket;
  late AppSocketConfig config;
  late List<Map<String, Object>> usos;
  late String situacao;
  late Map<String, dynamic> ajuste;
  late String erro;
  late bool perder, falharLeitura, manterAguardando;
  List<Map<String, dynamic>> escritas() =>
      socket.sent.where((b) => b.containsKey('Mutation')).toList();

  setUp(() {
    Get.testMode = true;
    socket = MemorySocket();
    config = AppSocketConfig(socketFactory: (_, _) => socket);
    config.initSocket();
    Get.put(config);
    socket.onconnect('operador', null);
    usos = [origem];
    ajuste = {};
    situacao = 'SEPARANDO';
    erro = '';
    perder = falharLeitura = manterAguardando = false;
    socket.respond = (body) {
      final event = (socket.sent.last['event'] as String).split(' ').last;
      if (body.containsKey('Mutation')) {
        final m = body['Mutation'].single;
        if (erro.isNotEmpty) {
          socket.reply(body, {
            'Error': [erro],
          });
          return;
        }
        usos = [destino];
        if (!manterAguardando) situacao = 'SEPARANDO';
        if (perder) {
          socket.onclose('transport close');
          return;
        }
        socket.reply(body, {
          'Mutation': [
            {
              'CodEmpresa': 1,
              'CodSepararEstoque': 71,
              'CodCarrinho': 4,
              'CodCarrinhoPercurso': 31,
              'ItemCarrinhoPercurso': '00010',
              'Situacao': 'SEPARANDO',
              'Operacao': m['Operacao'],
              'CodCarrinhoPercursoOrigem': m['CodCarrinhoPercursoOrigem'],
              'ItemCarrinhoPercursoOrigem': '00009',
              'ItensRecuperados': 2,
              ...ajuste,
            },
          ],
        });
        return;
      }
      final rows = switch (event) {
        'separar.select' => [
          {
            'CodEmpresa': 1,
            'CodSepararEstoque': 71,
            'Origem': 'SE',
            'CodOrigem': 7,
            'CodTipoOperacaoExpedicao': 1,
            'TipoEntidade': 'C',
            'CodEntidade': 2,
            'NomeEntidade': 'Cliente',
            'CodPrioridade': 1,
            'Situacao': situacao,
          },
        ],
        'carrinho.percurso.select' => [percurso],
        'carrinho.select' => [
          {
            'CodEmpresa': 1,
            'CodCarrinho': 4,
            'Ativo': 'S',
            'Descricao': 'Teste',
            'CodigoBarras': '4',
            'Situacao': usos.contains(destino) ? 'EM SEPARACAO' : 'LIBERADO',
          },
        ],
        'carrinho.percurso.estagio.select' =>
          falharLeitura && escritas().isNotEmpty ? [] : usos,
        'separacao.carrinho.contexto' => [
          {'CodEmpresa': 1, 'CodCarrinho': 4, 'VersaoCarrinho': versao},
        ],
        _ => throw StateError(event),
      };
      socket.reply(body, {'Data': rows});
    };
  });
  tearDown(() => Get.reset());
  Future<void> executar([bool interno = false]) =>
      config.mutationOperation.run(() async {
        await processo.recuperar(
          socket: config,
          carrinho: 4,
          usuario: 7,
          destino: interno
              ? ExpedicaoCarrinhoPercursoEstagioConsultaModel.fromJson(destino)
              : null,
        );
      });

  for (final interno in [false, true]) {
    test(
      'F11 interno=$interno envia somente o comando e relê o destino',
      () async {
        usos = [
          if (interno) destino,
          velho,
          {...velho, 'CodCarrinhoPercurso': 32},
          origem,
        ];
        await executar(interno);
        final gravacao = escritas().single;
        expect(
          gravacao['event'],
          endsWith(
            interno
                ? ' separacao.carrinho.recuperar.itens'
                : ' separacao.carrinho.recuperar',
          ),
        );
        final m = gravacao['Mutation'].single;
        expect(
          m['Operacao'],
          matches(
            RegExp(
              r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
            ),
          ),
        );
        expect(m, {
          'CodEmpresa': 1,
          'CodSepararEstoque': 71,
          'CodCarrinho': 4,
          'CodCarrinhoPercurso': 31,
          'CodUsuario': 7,
          'VersaoCarrinho': versao,
          'SessionId': 'operador',
          'Operacao': m['Operacao'],
          'CodCarrinhoPercursoOrigem': 31,
          'ItemCarrinhoPercursoOrigem': '00009',
          if (interno) 'ItemCarrinhoPercurso': '00010',
        });
        expect(socket.sent.last['event'], endsWith('carrinho.percurso.select'));
      },
    );
    test('empate relevante bloqueia F11 interno=$interno', () async {
      usos = [
        if (interno) destino,
        {...origem, 'HoraInicio': '09:00:00'},
        velho,
      ];
      await expectLater(executar(interno), throwsA(isA<AppError>()));
      expect(escritas(), isEmpty);
    });
    test('queda após F11 interno=$interno não repete', () async {
      if (interno) usos.add(destino);
      perder = true;
      await expectLater(executar(interno), throwsA(isA<AppError>()));
      expect(config.recovery.needsRefresh, isTrue);
      expect(escritas(), hasLength(1));
    });
  }
  for (final ordem in [
    [0, 1, 2],
    [0, 2, 1],
    [1, 0, 2],
    [1, 2, 0],
    [2, 0, 1],
    [2, 1, 0],
  ]) {
    test('ordem $ordem usa item numérico no mesmo percurso', () async {
      usos = [
        for (final i in ordem) [velho, origem, destino][i],
      ];
      await executar(true);
      expect(
        escritas().single['Mutation'].single['ItemCarrinhoPercursoOrigem'],
        '00009',
      );
    });
    test('reutilização $ordem bloqueia destino antigo', () async {
      usos = [
        for (final i in ordem)
          [
            origem,
            destino,
            {...destino, 'Item': '11', 'CodOrigem': 72},
          ][i],
      ];
      await expectLater(executar(true), throwsA(isA<AppError>()));
      expect(escritas(), isEmpty);
    });
  }
  for (final campo in <Map<String, dynamic>>[
    {'Operacao': 'outra'},
    {'ItensRecuperados': 0},
    {'ItensRecuperados': 100000},
    {'ItensRecuperados': 1.5},
    {'CodCarrinhoPercursoOrigem': 32},
    {'ItemCarrinhoPercursoOrigem': '9'},
    {'ItemCarrinhoPercurso': '00011'},
    {'extra': 1},
  ]) {
    test('recibo inválido $campo exige revisão', () async {
      usos.add(destino);
      ajuste = campo;
      await expectLater(executar(true), throwsA(isA<AppError>()));
      expect(config.recovery.needsRefresh, isTrue);
      expect(escritas(), hasLength(1));
    });
  }
  for (final codigo in ['50090', '50092']) {
    test('recusa $codigo sem fallback', () async {
      erro = '[$codigo] Recuperação recusada.';
      await expectLater(executar(), throwsA(isA<AppError>()));
      expect(escritas(), hasLength(1));
    });
  }
  group('F11 em AGUARDANDO', () {
    setUp(() {
      situacao = 'AGUARDANDO';
      usos = [velho];
    });
    test('omite destino, mantém origem e relê o percurso do recibo', () async {
      await executar();
      final pedido = escritas().single;
      expect(pedido['event'], endsWith(' separacao.carrinho.recuperar'));
      final m = pedido['Mutation'].single;
      expect(m, {
        'CodEmpresa': 1,
        'CodSepararEstoque': 71,
        'CodCarrinho': 4,
        'CodUsuario': 7,
        'VersaoCarrinho': versao,
        'SessionId': 'operador',
        'Operacao': isA<String>().having((v) => v.length, 'tamanho', 36),
        'CodCarrinhoPercursoOrigem': 33,
        'ItemCarrinhoPercursoOrigem': '00009',
      });
      final leituras = socket.sent
          .skipWhile((e) => !e.containsKey('Mutation'))
          .skip(1);
      expect(
        leituras.first['Where'],
        containsAll([
          {'key': 'CodCarrinhoPercurso', 'operator': '=', 'value': 31},
          {'key': 'Item', 'operator': '=', 'value': '00010'},
        ]),
      );
      expect(leituras.last['event'], endsWith('carrinho.percurso.select'));
      expect(config.recovery.needsRefresh, isFalse);
    });
    test(
      'aceita reutilizar o percurso da origem com um novo estágio',
      () async {
        usos = [origem];
        await executar();
        final m = escritas().single['Mutation'].single;
        expect(m.containsKey('CodCarrinhoPercurso'), isFalse);
        expect(m['CodCarrinhoPercursoOrigem'], 31);
        expect(config.recovery.needsRefresh, isFalse);
      },
    );
    test('F11 interno exige separação já iniciada', () async {
      usos.add(destino);
      await expectLater(executar(true), throwsA(isA<AppError>()));
      expect(escritas(), isEmpty);
    });
    test('sem histórico cancelado não envia comando', () async {
      usos.clear();
      await expectLater(executar(), throwsA(isA<AppError>()));
      expect(escritas(), isEmpty);
    });
    test('recusa sem saldo mantém o documento e não tenta F4', () async {
      erro = '[50090] Nenhum item com saldo.';
      await expectLater(executar(), throwsA(isA<AppError>()));
      expect(situacao, 'AGUARDANDO');
      expect(
        escritas().single['event'],
        endsWith(' separacao.carrinho.recuperar'),
      );
    });
    test('conflito de percurso preserva a origem sem nova abertura', () async {
      erro = '[50092] Percurso já registrado. Revise o histórico da separação.';
      await expectLater(
        executar(),
        throwsA(isA<AppError>().having((e) => e.identifier, 'código', '50092')),
      );
      expect(situacao, 'AGUARDANDO');
      expect(usos.single, velho);
      expect(
        escritas().single['event'],
        endsWith(' separacao.carrinho.recuperar'),
      );
    });
    test(
      'perda de resposta bloqueia repetição mesmo após reconectar',
      () async {
        perder = true;
        var releituras = 0;
        config.recovery.register(processo, () async {
          await processo.cabecalho();
          await processo.exigirAberto(31);
          releituras++;
        });
        await expectLater(executar(), throwsA(isA<AppError>()));
        expect(config.recovery.needsRefresh, isTrue);
        socket.onconnect('nova', null);
        await expectLater(executar(), throwsA(isA<AppError>()));
        expect(releituras, greaterThan(0));
        expect(escritas(), hasLength(1));
      },
    );
    for (final codigo in [null, 0, -1, '31', 31.0, 32]) {
      test(
        'percurso inválido ou divergente no recibo ($codigo) exige revisão',
        () async {
          ajuste = {'CodCarrinhoPercurso': codigo};
          await expectLater(executar(), throwsA(isA<AppError>()));
          expect(config.recovery.needsRefresh, isTrue);
          expect(escritas(), hasLength(1));
        },
      );
    }
    test('recibo não pode indicar a própria origem cancelada', () async {
      ajuste = {'CodCarrinhoPercurso': 33, 'ItemCarrinhoPercurso': '00009'};
      await expectLater(executar(), throwsA(isA<AppError>()));
      expect(
        socket.sent.last['event'],
        endsWith(' separacao.carrinho.recuperar'),
      );
      expect(config.recovery.needsRefresh, isTrue);
    });
    test('cabeçalho ainda AGUARDANDO após o recibo exige revisão', () async {
      manterAguardando = true;
      await expectLater(executar(), throwsA(isA<AppError>()));
      expect(config.recovery.needsRefresh, isTrue);
      expect(escritas(), hasLength(1));
    });
  });
  test('mudança de situação durante a seleção exige nova ação', () async {
    await expectLater(
      processo.recuperar(
        socket: config,
        carrinho: 4,
        usuario: 7,
        situacaoEsperada: 'AGUARDANDO',
      ),
      throwsA(isA<AppError>()),
    );
    expect(escritas(), isEmpty);
  });
  test('falha após recibo exige revisão', () async {
    falharLeitura = true;
    await expectLater(executar(), throwsA(isA<AppError>()));
    expect(config.recovery.needsRefresh, isTrue);
    expect(escritas(), hasLength(1));
  });

  test('cada confirmação usa UUID novo, mesmo com recusa anterior', () async {
    erro = '[50090] Nenhum grupo elegível.';
    await expectLater(executar(), throwsA(isA<AppError>()));
    erro = '';
    await executar();
    expect(
      escritas().map((e) => e['Mutation'].single['Operacao']).toSet(),
      hasLength(2),
    );
  });
  test('origem em outro percurso usa sua própria chave', () async {
    usos = [destino, velho];
    await executar(true);
    expect(
      escritas().single['Mutation'].single['CodCarrinhoPercursoOrigem'],
      33,
    );
  });
  test('origem de outro documento não envia mutação', () async {
    usos = [
      {...origem, 'CodOrigem': 72},
    ];
    await expectLater(executar(), throwsA(isA<AppError>()));
    expect(escritas(), isEmpty);
  });
}
