import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/service/pendencia_leitura.dart';
import 'package:app_expedicao/src/repository/expedicao_separacao_falta/separacao_falta_repository.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_registro_model.dart';

import '../app/app_socket_recovery_test.dart' show MemorySocket;

class _Config extends AppSocketConfig {
  _Config(MemorySocket socket) : super(socketFactory: (_, _) => socket);
  @override
  String get servidor => 'http://desktop:3001';
}

void main() {
  late Directory dir;
  late MemorySocket socket;
  late _Config config;
  late PendenciaLeitura pendencia;
  var leituras = 0;
  void abrir(String sessao) {
    socket = MemorySocket();
    config = _Config(socket)..initSocket();
    socket.onconnect(sessao, null);
    config.recovery.register('grades', () async {
      leituras++;
    }, confereSaldo: (linha) => linha['Item'] == '00001');
    pendencia = PendenciaLeitura(config, 1, 31, 3, diretorio: dir);
  }

  setUp(() {
    leituras = 0;
    dir = Directory.systemTemp.createTempSync('exp-se-leitura-');
    abrir('inicial');
  });
  tearDown(() async {
    config.onClose();
    await dir.delete(recursive: true);
  });
  const id = '568a2aab-298d-4abc-8346-554035053ce2';
  const comum = {
    'CodEmpresa': 1,
    'CodSepararEstoque': 31,
    'CodUsuario': 3,
    'CodCarrinho': 61,
    'CodCarrinhoPercurso': 51,
    'ItemCarrinhoPercurso': '00001',
    'Operacao': id,
  };
  const sp = {
    ...comum,
    'CodProduto': 5,
    'Quantidade': '0.0001',
    'CodUnidadeMedida': 'UN',
  };
  final f9 = {
    ...comum,
    'Item': '00001',
    'Total': '3.0000',
    'Motivo': 'Falta',
    'CodSetorEstoqueUsuario': 0,
    'RevisaoEsperada': 'A' * 64,
    'SessionId': 'inicial',
  };
  test(
    'limites da V51 são verificados antes do arquivo e da emissão',
    () async {
      for (final alteracao in [
        {'CodProduto': 2147483648},
        {'CodCarrinho': 2147483648},
        {'CodCarrinhoPercurso': 2147483648},
        {'CodUnidadeMedida': '1234567'},
        {'CodUnidadeMedida': ' UN'},
        {'CodUnidadeMedida': 'UN '},
        {'CodUnidadeMedida': 'U\u0000N'},
      ]) {
        await expectLater(
          pendencia.executar(PendenciaLeitura.bipar, {
            ...sp,
            ...alteracao,
          }, (_) async => true),
          throwsA(isA<AppError>()),
        );
        expect(pendencia.arquivo.leitura.existsSync(), isFalse);
      }
      expect(socket.sent, isEmpty);
      expect(config.recovery.blocksMutation, isFalse);
    },
  );

  for (final alteracao in [
    {'CodProduto': 2147483648},
    {'CodUnidadeMedida': 'UN '},
  ]) {
    test(
      'arquiva SP antiga fora do contrato somente após releitura $alteracao',
      () async {
        final file = pendencia.arquivo.leitura;
        await file.parent.create(recursive: true);
        final original = jsonEncode({
          'Servidor': config.servidor,
          'Canal': PendenciaLeitura.bipar,
          'Dados': {...sp, ...alteracao},
        });
        await file.writeAsString(original);
        pendencia.agendar();
        config.recovery.register(
          'falha',
          () async => throw AppError('offline'),
        );
        await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
        expect(await file.readAsString(), original);
        config.recovery.unregister('falha');
        await config.recovery.refresh();
        expect(file.existsSync(), isFalse);
        final copia = file.parent.listSync().whereType<File>().singleWhere(
          (f) => f.path.endsWith('.invalida'),
        );
        expect(await copia.readAsString(), original);
        await expectLater(
          config.recovery.beforeMutation(),
          throwsA(
            isA<AppError>().having(
              (e) => e.message,
              'aviso',
              contains('arquivado'),
            ),
          ),
        );
        expect(config.recovery.blocksMutation, isFalse);
        expect(socket.sent, isEmpty);
      },
    );
  }

  test(
    'arquivo anterior não é sobrescrito quando o UUID já foi arquivado',
    () async {
      final file = pendencia.arquivo.leitura;
      await file.parent.create(recursive: true);
      final original = jsonEncode({
        'Servidor': config.servidor,
        'Canal': PendenciaLeitura.bipar,
        'Dados': {...sp, 'CodUnidadeMedida': 'UN '},
      });
      await file.writeAsString(original);
      final anterior = File('${file.path}.$id.invalida');
      await anterior.writeAsString('evidência existente');
      pendencia.agendar();
      await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
      expect(await anterior.readAsString(), 'evidência existente');
      expect(await file.readAsString(), original);
      expect(config.recovery.blocksMutation, isTrue);
      expect(socket.sent, isEmpty);
    },
  );

  test('arquivo duvidoso não é arquivado nem libera edição', () async {
    final file = pendencia.arquivo.leitura;
    await file.parent.create(recursive: true);
    final original = jsonEncode({
      'Servidor': config.servidor,
      'Canal': PendenciaLeitura.bipar,
      'Dados': {...sp, 'CodProduto': 2147483648},
      'Desconhecido': true,
    });
    await file.writeAsString(original);
    pendencia.agendar();
    await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
    expect(config.recovery.blocksMutation, isTrue);
    expect(await file.readAsString(), original);
    expect(socket.sent, isEmpty);
  });

  Map<String, dynamic> resposta(Map body, Map linha) => {
    'Session': body['Session'],
    'ResponseIn': body['ResponseIn'],
    'Mutation': [linha],
  };
  var falta = '3.0000';
  var falharCobertura = false;
  void responderConsulta(Map<String, dynamic> body) {
    final evento = socket.sent.last['event'] as String;
    final cobertura = evento.endsWith(' separacao.falta.cobertura');
    if (cobertura) {
      expect((body['Where'] as List).map((e) => [e['key'], e['value']]), [
        ['CodEmpresa', 1],
        ['CodSepararEstoque', 31],
        ['Item', '00001'],
        ['CodUsuario', 3],
        ['CodSetorEstoqueUsuario', 0],
      ]);
    } else {
      expect(evento, endsWith(' separar.item.consulta'));
    }
    socket.reply(body, {
      'Data': [
        {
          'CodEmpresa': 1,
          'CodSepararEstoque': 31,
          'Item': '00001',
          'CodProduto': 5,
          'CodUnidadeMedida': 'UN',
          if (cobertura)
            'Falta': falharCobertura ? '3.0001' : falta
          else ...{
            'Quantidade': '10.0000',
            'QuantidadeSeparacao': '1.0000',
            'QuantidadeFaltaEstoque': falta,
          },
        },
      ],
    });
  }

  setUp(() {
    falta = '3.0000';
    falharCobertura = false;
  });

  for (final canal in [
    PendenciaLeitura.bipar,
    PendenciaLeitura.registrar,
    PendenciaLeitura.corrigir,
  ]) {
    for (final aplicada in [true, false]) {
      test(
        '$canal reinício após perda do retorno resolve Aplicada=$aplicada antes de liberar',
        () async {
          final bipar = canal == PendenciaLeitura.bipar;
          final dados = <String, dynamic>{
            if (bipar) ...sp else ...f9,
            if (canal == PendenciaLeitura.corrigir) ...{
              'Ocorrencia': id,
              'ItemMarca': '00003',
            },
          };
          final arquivo = pendencia.arquivo.leitura;
          socket.respond = (body) {
            expect(jsonDecode(arquivo.readAsStringSync())['Dados'], dados);
            expect(body['Mutation'], [dados]);
            socket.onclose('transport close');
          };
          await expectLater(
            pendencia.executar(canal, dados, (_) async => true),
            throwsA(isA<AppError>()),
          );
          expect(arquivo.existsSync(), isTrue);
          expect(socket.sent, hasLength(1));
          config.onClose();
          abrir('segunda');
          expect(
            PendenciaLeitura(
              config,
              1,
              31,
              4,
              diretorio: dir,
            ).arquivo.leitura.existsSync(),
            isFalse,
          );
          pendencia.agendar();
          socket.respond = (body) {
            if (!body.containsKey('Mutation')) return responderConsulta(body);
            expect(socket.sent.last['event'], 'segunda $canal.resolver');
            expect(body['Mutation'], [dados]);
            socket.reply(
              body,
              resposta(body, {
                if (bipar)
                  ...sp
                else ...{
                  'CodEmpresa': 1,
                  'CodSepararEstoque': 31,
                  'Item': '00001',
                },
                'Operacao': id.toUpperCase(),
                'Aplicada': aplicada,
                if (bipar) 'Item': aplicada ? '00004' : null,
              }),
            );
          };
          await config.recovery.refresh();
          expect(leituras, 2);
          expect(arquivo.existsSync(), isFalse);
          expect(socket.sent, hasLength(4));
          expect(config.recovery.blocksMutation, isTrue);
          await expectLater(
            config.recovery.beforeMutation(),
            throwsA(
              isA<AppError>().having(
                (e) => e.message,
                'aviso',
                contains(aplicada ? 'confirmado' : 'não aplicado'),
              ),
            ),
          );
          expect(config.recovery.blocksMutation, isFalse);
        },
      );
    }
  }
  test('recibo divergente, resolver inválido ou falha da segunda leitura preservam o UUID', () async {
    socket.respond = (body) => socket.reply(
      body,
      resposta(body, {...sp, 'Quantidade': '0.0002', 'Item': '00002'}),
    );
    await expectLater(
      pendencia.executar(PendenciaLeitura.bipar, sp, (_) async => true),
      throwsA(isA<AppError>()),
    );
    expect(pendencia.arquivo.leitura.existsSync(), isTrue);
    await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
    expect(pendencia.arquivo.leitura.existsSync(), isTrue);
    var falhar = false;
    config.recovery.register('carrinho', () async {
      if (falhar) throw AppError('falha');
    });
    socket.respond = (body) {
      if (!body.containsKey('Mutation')) return responderConsulta(body);
      falhar = true;
      socket.reply(
        body,
        resposta(body, {...sp, 'Aplicada': true, 'Item': '00002'}),
      );
    };
    await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
    expect(pendencia.arquivo.leitura.existsSync(), isTrue);
    falhar = false;
    await config.recovery.refresh();
    expect(pendencia.arquivo.leitura.existsSync(), isFalse);
    expect(
      socket.sent.where((e) => e['event'] == 'inicial separacao.item.bipar'),
      hasLength(1),
    );
  });

  final comando = ExpedicaoSeparacaoFaltaRegistroModel(
    codEmpresa: 1,
    codSepararEstoque: 31,
    item: '00001',
    codCarrinho: 61,
    codCarrinhoPercurso: 51,
    itemCarrinhoPercurso: '00001',
    operacao: id,
    total: '3.0000',
    revisaoEsperada: 'A' * 64,
    motivo: 'Falta',
    codUsuario: 3,
    codSetorEstoqueUsuario: 0,
    sessionId: 'inicial',
  );

  test(
    'queda na grade depois do recibo F9 não perde a decisão nem reenvia',
    () async {
      final repo = SeparacaoFaltaRepository(socket: config, diretorio: dir);
      final file = pendencia.arquivo.leitura;
      config.recovery.register('carrinho', () async {
        expect(
          jsonDecode(file.readAsStringSync())['Decisao']['Aplicada'],
          isTrue,
        );
        socket.onclose('transport close');
      });
      socket.respond = (body) {
        if (!body.containsKey('Mutation')) return responderConsulta(body);
        socket.reply(
          body,
          resposta(body, {
            'CodEmpresa': 1,
            'CodSepararEstoque': 31,
            'Item': '00001',
            'Operacao': id,
            'Ocorrencia': id,
            'Falta': '3.0000',
          }),
        );
      };
      await expectLater(repo.registrar(comando), throwsA(isA<AppError>()));
      expect(file.existsSync(), isTrue);
      config.onClose();
      abrir('nova');
      pendencia.agendar();
      socket.respond = responderConsulta;
      var atualizada = false;
      config.recovery.register(
        'documento',
        () async {},
        confereSaldo: (linha) => atualizada,
      );
      await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
      expect(file.existsSync(), isTrue);
      atualizada = true;
      await config.recovery.refresh();
      expect(file.existsSync(), isFalse);
      expect(
        socket.sent.every(
          (e) =>
              e['event'].endsWith('.consulta') ||
              e['event'].endsWith('.cobertura'),
        ),
        isTrue,
      );
    },
  );
  test(
    'F9 real só remove a pendência após conferir a quantidade e o UUID',
    () async {
      final repo = SeparacaoFaltaRepository(socket: config, diretorio: dir);
      var total = '3.0000';
      socket.respond = (body) {
        expect(pendencia.arquivo.leitura.existsSync(), isTrue);
        if (!body.containsKey('Mutation')) return responderConsulta(body);
        socket.reply(
          body,
          resposta(body, {
            'CodEmpresa': 1,
            'CodSepararEstoque': 31,
            'Item': '00001',
            'Operacao': id,
            'Ocorrencia': id,
            'Falta': total,
          }),
        );
      };
      expect((await repo.registrar(comando)).falta, total);
      expect(pendencia.arquivo.leitura.existsSync(), isFalse);
      total = '3.0001';
      await expectLater(repo.registrar(comando), throwsA(isA<AppError>()));
      expect(pendencia.arquivo.leitura.existsSync(), isTrue);
    },
  );

  test(
    'mudança durante a releitura do saldo mantém o UUID para recuperação',
    () async {
      socket.respond = (body) =>
          socket.reply(body, resposta(body, {...sp, 'Item': '00001'}));
      await expectLater(
        pendencia.executar(PendenciaLeitura.bipar, sp, (_) async {
          config.recovery.invalidate();
          return true;
        }),
        throwsA(isA<AppError>()),
      );
      expect(pendencia.arquivo.leitura.existsSync(), isTrue);
      expect(config.recovery.blocksMutation, isTrue);
      expect(socket.sent.single['event'], 'inicial separacao.item.bipar');
    },
  );

  for (final aplicada in [true, false]) {
    test(
      'F9 mantém decisão $aplicada após divergência e reinício, sem nova resolução',
      () async {
        final file = pendencia.arquivo.leitura;
        await file.parent.create(recursive: true);
        await file.writeAsString(
          jsonEncode({
            'Servidor': config.servidor,
            'Canal': PendenciaLeitura.registrar,
            'Dados': f9,
          }),
        );
        pendencia.agendar();
        falharCobertura = true;
        socket.respond = (body) {
          if (!body.containsKey('Mutation')) return responderConsulta(body);
          expect(socket.sent.last['event'], endsWith('.resolver'));
          socket.reply(
            body,
            resposta(body, {
              'CodEmpresa': 1,
              'CodSepararEstoque': 31,
              'Item': '00001',
              'Operacao': id,
              'Aplicada': aplicada,
            }),
          );
        };
        await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
        final texto = file.readAsStringSync();
        expect(jsonDecode(texto)['Decisao']['Aplicada'], aplicada);
        config.onClose();
        abrir('outra');
        pendencia.agendar();
        socket.respond = responderConsulta;
        await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
        expect(file.readAsStringSync(), texto);
        falharCobertura = false;
        falta = '0.0000'; // Outra estação cancelou a marca.
        await config.recovery.refresh();
        expect(file.existsSync(), isFalse);
        expect(
          socket.sent.every((e) => !e['event'].endsWith('.resolver')),
          isTrue,
        );
      },
    );
  }

  test('SP com recibo válido sobrevive à queda antes do saldo e rejeita decisão alterada', () async {
    socket.respond = (body) =>
        socket.reply(body, resposta(body, {...sp, 'Item': '00004'}));
    await expectLater(
      pendencia.executar(PendenciaLeitura.bipar, sp, (_) async {
        throw AppError('queda');
      }),
      throwsA(isA<AppError>()),
    );
    final file = pendencia.arquivo.leitura;
    final registro = jsonDecode(file.readAsStringSync());
    expect(registro['Decisao']['Item'], '00004');
    config.onClose();
    abrir('nova');
    registro['Decisao']['Item'] = '00008';
    file.writeAsStringSync(jsonEncode(registro));
    pendencia.agendar();
    await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
    expect(socket.sent, isEmpty);
    expect(file.existsSync(), isTrue);
  });

  test(
    'nova falta entre a cobertura e a última consulta exige outra leitura',
    () async {
      final repo = SeparacaoFaltaRepository(socket: config, diretorio: dir);
      config.recovery.register('mudança remota', () async {
        falta = '1.0000';
      });
      socket.respond = (body) {
        if (!body.containsKey('Mutation')) return responderConsulta(body);
        socket.reply(
          body,
          resposta(body, {
            'CodEmpresa': 1,
            'CodSepararEstoque': 31,
            'Item': '00001',
            'Operacao': id,
            'Ocorrencia': id,
            'Falta': '3.0000',
          }),
        );
      };
      await expectLater(repo.registrar(comando), throwsA(isA<AppError>()));
      expect(pendencia.arquivo.leitura.existsSync(), isTrue);
      socket.respond = responderConsulta;
      await config.recovery.refresh();
      expect(pendencia.arquivo.leitura.existsSync(), isFalse);
      expect(
        socket.sent.where((e) => e['event'].endsWith('.resolver')),
        isEmpty,
      );
    },
  );

  test(
    'SP decidida antes da queda só consulta saldos e cobertura na nova sessão',
    () async {
      socket.respond = (body) =>
          socket.reply(body, resposta(body, {...sp, 'Item': '00004'}));
      await expectLater(
        pendencia.executar(PendenciaLeitura.bipar, sp, (_) async {
          socket.onclose('transport close');
          throw AppError('queda');
        }),
        throwsA(isA<AppError>()),
      );
      config.onClose();
      abrir('nova');
      pendencia.agendar();
      socket.respond = responderConsulta;
      await config.recovery.refresh();
      expect(socket.sent.map((e) => e['event']), [
        'nova separar.item.consulta',
        'nova separacao.falta.cobertura',
        'nova separar.item.consulta',
      ]);
      expect(pendencia.arquivo.leitura.existsSync(), isFalse);
    },
  );

  test('recusa definitiva libera sem resolver nem usar CRUD', () async {
    socket.respond = (body) => socket.reply(body, {
      'Error': ['[50091] Saldo insuficiente.'],
    });
    await expectLater(
      pendencia.executar(PendenciaLeitura.bipar, sp, (_) async => true),
      throwsA(isA<AppError>()),
    );
    expect(pendencia.arquivo.leitura.existsSync(), isFalse);
    expect(socket.sent.single['event'], 'inicial separacao.item.bipar');
  });
}
