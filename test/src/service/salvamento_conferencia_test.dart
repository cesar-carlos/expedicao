import 'dart:io';

import '../app/socket_retomada.dart';

import 'package:app_expedicao/src/service/retomada_conferencia.dart';
import 'package:app_expedicao/src/repository/expedicao_conferir/finalizacao_conferencia_repository.dart';
import 'package:app_expedicao/src/service/conferencia_finalizar_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_expedicao/src/service/usuario_service.dart';
import 'package:get/get.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_conferencia_item_model.dart';
import 'package:app_expedicao/src/model/repository_event_listener_model.dart';
import 'package:app_expedicao/src/repository/expedicao_conferir/salvamento_conferencia_repository.dart';
import 'package:app_expedicao/src/service/carrinho_percurso_estagio_finalizar_service.dart';
import 'package:app_expedicao/src/service/carrinho_recovery_validation.dart';

import '../app/app_socket_recovery_test.dart' show MemorySocket;
import 'carrinho_cadastro_recovery_test.dart' show stage;

void main() {
  final co = stage(origin: 'CO', situation: 'CONFERINDO', item: '00003');
  final leitura = ExpedicaoConferenciaItemModel(
    codEmpresa: 1,
    codConferir: 71,
    item: '00005',
    sessionId: 'leitor-original',
    situacao: 'CO',
    codCarrinhoPercurso: 10,
    itemCarrinhoPercurso: '00003',
    codConferente: 6,
    nomeConferente: 'Leitor',
    dataConferencia: DateTime(2026, 11, 13),
    horaConferencia: '10:15:00',
    codProduto: 42,
    codUnidadeMedida: 'UN',
    quantidade: 1.25,
  );
  final itens = [leitura, leitura.copyWith(item: '00008', quantidade: 0.5)];
  late MemorySocket socket;
  late AppSocketConfig config;
  late bool cancelar;
  late int registrosCP;
  late int operadorCP;
  late bool cpOrfa;
  late bool saldoResidual;
  late List<ExpedicaoConferenciaItemModel> foto;
  late bool fechado;
  late int telas;
  late int reunioes;
  late bool queda;
  late bool gravar;
  late List<ExpedicaoConferenciaItemModel> linhas;
  late int autor;
  late String? cadastro;
  late void Function(Map<String, dynamic>)? alterar;
  late bool recusar;
  late String estadoDocumento;
  late String estadoPercurso;
  late bool documentoFechado;
  late bool parcial;
  late bool semResposta;
  late List<Map<String, dynamic>> recibos;
  late bool percursoFechado;
  setUp(() {
    Get.testMode = true;
    socket = MemorySocket();
    config = SocketRetomada(socket);
    config.initSocket();
    Get.put(config);
    socket.onconnect('operador', null);
    cancelar = false;
    registrosCP = 1;
    operadorCP = 7;
    cpOrfa = false;
    saldoResidual = false;
    foto = itens;
    fechado = false;
    telas = 0;
    reunioes = 0;
    queda = false;
    gravar = true;
    recusar = false;
    estadoDocumento = estadoPercurso = 'EM CONFERENCIA';
    documentoFechado = false;
    parcial = false;
    semResposta = false;
    recibos = [];
    percursoFechado = false;
    autor = 7;
    cadastro = null;
    alterar = null;
    linhas = itens.map((i) => i.copyWith(situacao: 'FN')).toList();
    config.recovery.register('grade', () async {
      reunioes++;
    });
    socket.respond = (body) {
      final event = (socket.sent.last['event'] as String).split(' ').last;
      if (event == 'conferencia.finalizar.resolver') {
        final id = body['Mutation'].single['Operacao'];
        final registro = recibos.where((e) => e['Operacao'] == id).firstOrNull;
        socket.reply(body, {
          'Session': body['Session'],
          'Mutation': [
            if (registro == null)
              {'Operacao': id, 'Aplicada': false}
            else
              {...registro, 'Aplicada': true},
          ],
        });
        return;
      }
      if (event == 'conferencia.finalizar.recibo') {
        socket.reply(body, {'Session': body['Session'], 'Data': recibos});
        return;
      }
      if (event == 'conferencia.finalizar' && !recusar) {
        documentoFechado = gravar;
        percursoFechado = gravar && !parcial;
        final recibo = Map<String, dynamic>.from(body['Mutation'].single)
          ..remove('RetomarPausa')
          ..remove('VersaoPausa')
          ..['Situacao'] = 'CONFERIDO';
        if (gravar) recibos.add({...recibo});
        if (semResposta) return;
        if (queda) {
          socket.onclose('transport close');
          return;
        }
        alterar?.call(recibo);
        socket.reply(body, {
          'Session': body['Session'],
          'Mutation': [recibo],
        });
        return;
      }
      if (body.containsKey('Mutation')) {
        if (recusar) {
          socket.reply(body, {
            'Error': ['[50092] Alterado.'],
          });
          return;
        }
        fechado = gravar;
        if (queda) {
          socket.onclose('transport close');
          return;
        }
        final recibo = Map<String, dynamic>.from(
          (body['Mutation'] as List).single,
        )..remove('Itens');
        recibo.addAll(
          cancelar
              ? {'Situacao': 'CANCELADA', 'ItensCancelados': foto.length}
              : {'Situacao': 'CONFERIDO', 'ItensFinalizados': 2},
        );
        alterar?.call(recibo);
        socket.reply(body, {
          'Session': body['Session'],
          'Mutation': [recibo],
        });
        return;
      }
      final data = switch (event) {
        'conferir.select' => [
          {
            'CodEmpresa': 1,
            'CodConferir': 71,
            'Origem': 'SE',
            'CodOrigem': 2,
            'CodPrioridade': 1,
            'Data': '2026-11-13',
            'Hora': '09:00:00',
            'Situacao': documentoFechado ? 'CONFERIDO' : estadoDocumento,
          },
        ],
        'carrinho.percurso.select' => [
          if ((body['Where'] as List).any(
            (p) => p['key'] == 'Origem' && p['value'] == 'SE',
          ))
            {
              'CodEmpresa': 1,
              'CodCarrinhoPercurso': 10,
              'Origem': 'SE',
              'CodOrigem': 2,
              'Situacao': percursoFechado ? 'CONFERIDO' : estadoPercurso,
              'DataInicio': '2026-11-13',
              'HoraInicio': '09:00:00',
            },
        ],
        'conferir.item.consulta' => [
          {
            'CodEmpresa': 1,
            'CodConferir': 71,
            'Item': '00001',
            'Origem': 'SE',
            'CodOrigem': 2,
            'CodCarrinhoPercurso': 10,
            'ItemCarrinhoPercurso': '00002',
            'SituacaoCarrinhoPercurso': 'SEPARADO',
            'CodCarrinho': 4,
            'CodProduto': 42,
            'NomeProduto': 'Teste',
            'CodUnidadeMedida': 'UN',
            'NomeUnidadeMedida': 'Unidade',
            'CodGrupoProduto': 1,
            'NomeGrupoProduto': 'Grupo',
            'Quantidade': '1.7500',
            'QuantidadeConferida': saldoResidual ? '0.2500' : '0.0000',
          },
        ],
        'conferir.item.select' => [
          {
            'CodEmpresa': 1,
            'CodConferir': 71,
            'Item': '00001',
            'CodCarrinhoPercurso': 10,
            'ItemCarrinhoPercurso': '00002',
            'CodProduto': 42,
            'CodUnidadeMedida': 'UN',
            'Quantidade': '1.7500',
            'QuantidadeConferida': '1.7500',
          },
        ],
        'carrinho.percurso.estagio.select' => [
          fechado
              ? co
                    .copyWith(
                      situacao: cancelar ? 'CANCELADA' : 'CONFERIDO',
                      horaFinalizacao: '11:20:00',
                      dataFinalizacao: DateTime(2026, 11, 13),
                      codUsuarioFinalizacao: autor,
                    )
                    .toJson()
              : co.toJson(),
        ],
        'carrinho.select' => [
          {
            'CodEmpresa': 1,
            'CodCarrinho': 4,
            'Descricao': 'Teste',
            'Ativo': 'S',
            'CodigoBarras': '4',
            'Situacao':
                cadastro ??
                (fechado
                    ? (cancelar ? 'SEPARADO' : 'CONFERIDO')
                    : 'EM CONFERENCIA'),
          },
        ],
        'expedicao.cancelamento.select' => [
          if (fechado || cpOrfa)
            for (var n = 1; n <= registrosCP; n++)
              {
                'CodEmpresa': 1,
                'CodCancelamento': n,
                'Origem': 'CP',
                'CodOrigem': 10,
                'ItemOrigem': '00003',
                'CodMotivoCancelamento': 1,
                'DataCancelamento': '2026-11-13',
                'HoraCancelamento': '11:20:00',
                'CodUsuarioCancelamento': operadorCP,
                'NomeUsuarioCancelamento': 'Teste',
              },
        ],
        'conferencia.item.select' => [
          for (final i in fechado ? linhas : foto) i.toJson(),
          leitura.copyWith(item: '00006', situacao: 'CA').toJson(),
        ],
        'carrinho.percurso.agrupamento.select' => [],
        _ => throw StateError(event),
      };
      socket.reply(body, {'Data': data});
    };
  });
  tearDown(() {
    Get.reset();
  });
  Future<void> salvar() =>
      CarrinhoPercursoEstagioFinalizarService(
        co: co,
        usuario: 7,
        sessao: 'operador',
        itens: foto,
        cancelar: cancelar,
      ).execute(
        atualizarTelas: () async {
          telas++;
        },
      );
  Iterable<Map<String, dynamic>> escritas() => socket.sent.where(
    (m) =>
        m.containsKey('Mutation') &&
        !m['event'].toString().endsWith('.resolver'),
  );
  for (final exclusao in [false, true]) {
    test(
      'snapshot textual com 1501 leituras no limite 14+4, cancelar=$exclusao',
      () async {
        final fotoGrande = List.generate(
          1501,
          (i) => ExpedicaoConferenciaItemModel.fromJson({
            ...leitura.toJson(),
            'Quantidade': '99999999999999.9999',
            'Item': (i + 1).toString().padLeft(5, '0'),
          }),
        );
        socket.respond = (body) {
          final cmd = Map.of(body['Mutation'].single as Map);
          final lista = cmd.remove('Itens') as List;
          expect(lista.length, 1501);
          expect(lista.last['Quantidade'], '99999999999999.9999');
          socket.reply(body, {
            'Session': 'operador',
            'Mutation': [
              {
                ...cmd,
                'Situacao': exclusao ? 'CANCELADA' : 'CONFERIDO',
                if (exclusao)
                  'ItensCancelados': 1501
                else
                  'ItensFinalizados': 1501,
              },
            ],
          });
        };
        await SalvamentoConferenciaRepository(config).executar(
          co: co,
          usuario: 7,
          sessao: 'operador',
          cancelar: exclusao,
          itens: fotoGrande,
        );
        expect(escritas(), hasLength(1));
      },
    );
  }
  test(
    'F10 grava uma vez e relê o CO e todas as leituras FN antes de atualizar',
    () async {
      await salvar();
      expect(telas, 1);
      expect(config.recovery.blocksMutation, isFalse);
      final envio = escritas().single;
      expect(envio['event'], 'operador conferencia.carrinho.salvar');
      final comando = (envio['Mutation'] as List).single as Map;
      expect(
        comando['Operacao'],
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      expect(comando, {
        'CodEmpresa': 1,
        'CodConferir': 71,
        'CodCarrinhoPercurso': 10,
        'CodCarrinho': 4,
        'ItemCarrinhoPercurso': '00003',
        'CodUsuario': 7,
        'Operacao': comando['Operacao'],
        'Itens': [
          for (final i in itens)
            {
              'Item': i.item,
              'CodProduto': 42,
              'CodUnidadeMedida': 'UN',
              'CodConferente': 6,
              'SessionId': 'leitor-original',
              'Quantidade': i.quantidadeExata,
            },
        ],
      });
      expect(socket.sent.last['event'], endsWith('conferencia.item.select'));
    },
  );
  test(
    'permissões de exclusão, edição e salvamento são distintas por empresa',
    () async {
      final operador = {
        'CodEmpresa': 1,
        'CodUsuario': 7,
        'Ativo': 'S',
        'NomeUsuario': 'Teste',
        'PermiteSepararForaSequencia': 'N',
        'VisualizaTodasSeparacoes': 'N',
        'PermiteConferirForaSequencia': 'N',
        'VisualizaTodasConferencias': 'N',
        'EditaCarrinhoOutroUsuario': 'S',
        'SalvaCarrinhoOutroUsuario': 'N',
        'ExcluiCarrinhoOutroUsuario': 'N',
      };
      socket.respond = (body) => socket.reply(body, {
        'Data': [operador],
      });
      Future<bool> pode(bool cancelar) =>
          UsuarioService.podeFinalizarConferenciaDeOutro(
            codEmpresa: 1,
            codUsuario: 7,
            cancelar: cancelar,
          );
      expect(await pode(true), isFalse);
      expect(
        {
          for (final p in socket.sent.last['Where'] as List)
            p['key']: p['value'],
        },
        {'CodEmpresa': 1, 'CodUsuario': 7},
      );
      operador['ExcluiCarrinhoOutroUsuario'] = 'S';
      expect(await pode(true), isTrue);
      expect(await pode(false), isFalse);
      operador['SalvaCarrinhoOutroUsuario'] = 'S';
      expect(await pode(false), isTrue);
      operador['CodEmpresa'] = 2;
      expect(await pode(true), isFalse);
      expect(escritas(), isEmpty);
    },
  );
  group('Cancelamento CO', () {
    setUp(() {
      cancelar = true;
      linhas = foto.map((i) => i.copyWith(situacao: 'CA')).toList();
    });
    test('recuperação após reinício detecta CP órfã ou ausente', () async {
      Future<void> validar() => CarrinhoRecoveryValidation.reloadAndValidate(
        codEmpresa: 1,
        codDocumento: 71,
        conferencia: true,
        percursoConferencia: 10,
      );
      cpOrfa = true;
      await expectLater(
        validar(),
        throwsA(
          isA<AppError>().having(
            (e) => e.toString(),
            'auditoria',
            contains('Auditoria CP'),
          ),
        ),
      );
      fechado = true;
      cadastro = 'SEPARADO';
      registrosCP = 0;
      await expectLater(
        validar(),
        throwsA(
          isA<AppError>().having(
            (e) => e.toString(),
            'auditoria',
            contains('Auditoria CP'),
          ),
        ),
      );
      registrosCP = 1;
      await validar();
    });
    for (final n in [0, 1, 2]) {
      test('confirma $n leituras com CP e cadastro SEPARADO', () async {
        foto = itens.take(n).toList();
        linhas = linhas.take(n).toList();
        final envio = salvar();
        await expectLater(salvar(), throwsA(isA<AppError>()));
        await envio;
        expect(
          escritas().single['event'],
          'operador conferencia.carrinho.cancelar',
        );
        final comando = (escritas().single['Mutation'] as List).single as Map;
        expect(comando['Itens'], hasLength(n));
        expect(comando['ItemCarrinhoPercurso'], co.item);
        expect(telas, 1);
        expect(config.recovery.blocksMutation, isFalse);
      });
    }
    for (final commit in [false, true]) {
      test('reconecta com commit $commit sem reenvio', () async {
        queda = true;
        gravar = commit;
        await expectLater(salvar(), throwsA(isA<AppError>()));
        socket.onconnect('nova', null);
        await config.recovery.refresh();
        expect(config.recovery.needsRefresh, isFalse);
        expect(reunioes, greaterThan(0));
        expect(escritas(), hasLength(1));
      });
    }
    for (final caso in [
      'sem CP',
      'CP duplicada',
      'autor CP',
      'autor estágio',
      'cadastro',
      'parcial',
      'quantidade',
      'faltou CA',
      'saldo residual',
      'recibo',
      'conflito',
    ]) {
      test('recusa $caso sem gravação complementar', () async {
        switch (caso) {
          case 'sem CP':
            registrosCP = 0;
          case 'CP duplicada':
            registrosCP = 2;
          case 'autor CP':
            operadorCP = 11;
          case 'autor estágio':
            autor = 11;
          case 'cadastro':
            cadastro = 'LIBERADO';
          case 'parcial':
            linhas[0] = leitura;
          case 'quantidade':
            linhas[0] = linhas[0].copyWith(quantidade: 3);
          case 'saldo residual':
            saldoResidual = true;
          case 'faltou CA':
            linhas.removeLast();
          case 'recibo':
            alterar = (r) => r['ItensCancelados'] = 0;
          case 'conflito':
            recusar = true;
        }
        await expectLater(salvar(), throwsA(isA<AppError>()));
        if (caso != 'conflito' && caso != 'recibo') {
          await expectLater(
            config.recovery.refresh(),
            throwsA(isA<AppError>()),
          );
          expect(config.recovery.blocksMutation, isTrue);
        }
        expect(telas, 0);
        expect(escritas(), hasLength(1));
      });
    }
  });
  test('duplo acionamento não emite dois comandos', () async {
    final primeiro = salvar();
    await expectLater(salvar(), throwsA(isA<AppError>()));
    await primeiro;
    expect(escritas(), hasLength(1));
  });
  for (final commit in [true, false]) {
    test('queda com commit $commit reconcilia sem reenviar', () async {
      queda = true;
      gravar = commit;
      await expectLater(salvar(), throwsA(isA<AppError>()));
      expect(config.recovery.blocksMutation, isTrue);
      socket.onconnect('reconectado', null);
      await config.recovery.refresh();
      expect(reunioes, greaterThan(0));
      expect(config.recovery.needsRefresh, isFalse);
      await expectLater(
        config.recovery.beforeMutation(),
        throwsA(isA<AppError>()),
      );
      await config.recovery.beforeMutation();
      expect(escritas(), hasLength(1));
      expect(telas, 0);
    });
  }
  for (final chave in [
    'Operacao',
    'CodConferir',
    'ItemCarrinhoPercurso',
    'ItensFinalizados',
    'extra',
  ]) {
    test('recibo divergente em $chave exige revisão', () async {
      alterar = (r) => r[chave] = 'inválido';
      await expectLater(salvar(), throwsA(isA<AppError>()));
      expect(config.recovery.blocksMutation, isTrue);
      expect(escritas(), hasLength(1));
      expect(telas, 0);
    });
  }
  test('conflito recarrega sem enviar CRUD', () async {
    recusar = true;
    await expectLater(salvar(), throwsA(isA<AppError>()));
    expect(reunioes, greaterThan(0));
    expect(escritas(), hasLength(1));
  });
  for (final caso in [
    'autor',
    'cadastro',
    'quantidade',
    'item',
    'sessão',
    'parcial',
    'ausente',
  ]) {
    test('divergência de $caso após sucesso mantém bloqueio', () async {
      switch (caso) {
        case 'autor':
          autor = 9;
        case 'cadastro':
          cadastro = 'EM CONFERENCIA';
        case 'quantidade':
          linhas[0] = linhas[0].copyWith(quantidade: 1.3);
        case 'item':
          linhas[0] = linhas[0].copyWith(item: '00012');
        case 'sessão':
          linhas[0] = linhas[0].copyWith(sessionId: 'outra');
        case 'parcial':
          linhas[0] = leitura;
        case 'ausente':
          linhas.clear();
      }
      await expectLater(salvar(), throwsA(isA<AppError>()));
      await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
      expect(config.recovery.blocksMutation, isTrue);
      expect(escritas(), hasLength(1));
      expect(telas, 0);
    });
  }
  test('rejeita estágio divergente, duplicatas, precisão inválida e outro documento', () async {
    for (final lote in [
      <ExpedicaoConferenciaItemModel>[],
      [leitura, leitura],
      [leitura.copyWith(itemCarrinhoPercurso: '00002')],
      [leitura.copyWith(codConferir: 88)],
      [leitura.copyWith(quantidade: 0.12345)],
      [leitura.copyWith(situacao: 'FN')],
    ]) {
      await expectLater(
        SalvamentoConferenciaRepository(config)
            .executar(co: co, usuario: 7, sessao: 'operador', itens: lote),
        throwsA(isA<AppError>()),
      );
    }
    expect(escritas(), isEmpty);
  });
  test('F12 recusa aberto e parcial, permite fechamento com FN', () async {
    Future<void> validar() => CarrinhoRecoveryValidation.reloadAndValidate(
      codEmpresa: 1,
      codDocumento: 71,
      conferencia: true,
      fecharConferencia: true,
      percursoConferencia: 10,
    );
    await expectLater(validar(), throwsA(isA<AppError>()));
    fechado = true;
    linhas[0] = leitura;
    await expectLater(validar(), throwsA(isA<AppError>()));
    linhas[0] = leitura.copyWith(situacao: 'FN');
    await validar();
    expect(escritas(), isEmpty);
  });
  test('listen recebe F10 e cancelamento externos e ignora sessão local', () {
    final repo = SalvamentoConferenciaEventRepository.instancia;
    final listener = RepositoryEventListenerModel(
      id: 'F10',
      event: Event.update,
      callback: (d) {
        telas++;
      },
    );
    repo.addListener(listener);
    for (final canal in ['salvar', 'cancelar']) {
      for (final sessao in ['operador', 'outro']) {
        socket.emitEvent([
          'conferencia.carrinho.$canal.listen',
          {
            'Session': sessao,
            'Mutation': [
              {'CodConferir': 71},
            ],
          },
        ]);
      }
    }
    repo.removeListeners([listener]);
    expect(telas, 2);
  });
  group('F12 do documento', () {
    setUp(() {
      fechado = true;
    });
    Future<void> finalizar({
      bool retomar = false,
      int usuario = 7,
      String sessao = 'operador',
      bool falhaTela = false,
    }) =>
        ConferirFinalizarService(
          versaoPausa: retomar ? 'F' * 64 : null,
          codEmpresa: 1,
          codConferir: 71,
          codSepararEstoque: 2,
          codCarrinhoPercurso: 10,
          codUsuario: usuario,
          sessao: sessao,
        ).execute(
          atualizarTelas: () async {
            if (falhaTela) throw AppError('Falha na grade');
            telas++;
          },
        );
    for (final pausa in ['EM PAUSA', 'PAUSADA']) {
      for (final rota in [
        'EM PAUSA',
        'PAUSADA',
        'EM ANDAMENTO',
        'EM CONFERENCIA',
      ]) {
        test(
          'F12 retoma $pausa com percurso $rota e fecha em um envio',
          () async {
            estadoDocumento = pausa;
            estadoPercurso = rota;
            await finalizar(retomar: true);
            expect(escritas().single['Mutation'].single['RetomarPausa'], true);
            expect(recibos.single, isNot(contains('RetomarPausa')));
            expect(telas, 1);
          },
        );
      }
      for (final commit in [true, false]) {
        test(
          'queda no F12 de $pausa, commit $commit consulta sem reenviar',
          () async {
            estadoDocumento = estadoPercurso = pausa;
            queda = true;
            gravar = commit;
            await expectLater(
              finalizar(retomar: true),
              throwsA(isA<AppError>()),
            );
            socket.onconnect('nova', null);
            await config.recovery.refresh();
            expect(config.recovery.needsRefresh, isFalse);
            expect(
              socket.sent.last['event'],
              'nova conferencia.finalizar.recibo',
            );
            expect(escritas(), hasLength(1));
          },
        );
      }
    }
    for (final retomar in [true, false]) {
      test('F12 recusa mudança de pausa após confirmação $retomar', () async {
        if (!retomar) estadoDocumento = 'PAUSADA';
        await expectLater(
          finalizar(retomar: retomar),
          throwsA(isA<AppError>()),
        );
        expect(escritas(), isEmpty);
      });
    }
    testWidgets('timeout com socket conectado reconcilia sem reenviar', (
      tester,
    ) async {
      semResposta = true;
      final resultado = expectLater(finalizar(), throwsA(isA<AppError>()));
      await tester.pump();
      await tester.pump(const Duration(seconds: 31));
      await resultado;
      expect(escritas(), hasLength(1));
      expect(
        socket.sent.last['event'],
        'operador conferencia.finalizar.recibo',
      );
      expect(config.recovery.needsRefresh, isFalse);
      expect(config.recovery.blocksMutation, isTrue);
      expect(telas, 0);
    });
    for (final commit in [true, false]) {
      test(
        'F12 reiniciado resolve tentativa com pausa, commit $commit',
        () async {
          gravar = commit;
          queda = true;
          estadoDocumento = 'PAUSADA';
          estadoPercurso = 'EM PAUSA';
          await expectLater(finalizar(retomar: true), throwsA(isA<AppError>()));
          final pedido = escritas().single['Mutation'];
          expect(pedido.single['VersaoPausa'], 'F' * 64);
          final dir = config.diretorioPendencias!;
          final responder = socket.respond;
          Get.reset();
          socket = MemorySocket()..respond = responder;
          config = SocketRetomada(socket, diretorio: dir)..initSocket();
          Get.put(config);
          socket.onconnect('reinicio', null);
          final servico = RetomadaConferencia(config, 1, 71, 7);
          expect(servico.arquivo.retomadaCO.existsSync(), true);
          config.recovery.register('grade', () async {
            expect(
              socket.sent.first['event'],
              'reinicio conferencia.finalizar.resolver',
            );
          });
          var falhar = true;
          config.recovery.registerValidator('grade', () async {
            if (falhar) throw AppError('Divergência na grade');
          });
          servico.arquivo.retomadaCO.deleteSync();
          servico.agendar();
          await expectLater(
            config.recovery.refresh(),
            throwsA(isA<AppError>()),
          );
          expect(config.recovery.blocksMutation, true);
          expect(config.recovery.aviso.value, isNull);
          expect(
            servico.arquivo.retomadaCO.readAsStringSync(),
            contains(commit ? 'CONFERIDO' : 'NAO_APLICADA'),
          );
          falhar = false;
          await config.recovery.refresh();
          expect(servico.arquivo.retomadaCO.existsSync(), true);
          final aviso = config.recovery.aviso.value!;
          expect(
            aviso.mensagem,
            contains(commit ? 'confirmada' : 'não aplicada'),
          );
          expect(escritas(), isEmpty);
          expect(
            socket.sent.singleWhere(
              (e) => e['event'] == 'reinicio conferencia.finalizar.resolver',
            )['Mutation'],
            pedido,
          );
          expect(
            socket.sent.last['event'],
            'reinicio conferencia.finalizar.recibo',
          );
          await expectLater(
            config.recovery.beforeMutation(),
            throwsA(isA<AppError>()),
          );
          final reserva = File('${servico.arquivo.retomadaCO.path}.reserva');
          final decisao = servico.arquivo.retomadaCO.readAsStringSync();
          expect(reserva.readAsStringSync(), decisao);
          socket.onclose('transport close');
          socket.onconnect('segunda', null);
          await config.recovery.refresh();
          final atual = config.recovery.aviso.value!;
          expect(atual, isNot(same(aviso)));
          expect(atual.mensagem, aviso.mensagem);
          await expectLater(
            config.recovery.confirmarLeitura(aviso),
            throwsA(isA<AppError>()),
          );
          expect(config.recovery.blocksMutation, true);
          expect(
            socket.sent.singleWhere(
              (e) => e['event'] == 'segunda conferencia.finalizar.resolver',
            )['Mutation'],
            pedido,
          );
          expect(
            socket.sent.last['event'],
            'segunda conferencia.finalizar.recibo',
          );
          expect(escritas(), isEmpty);
          await config.recovery.confirmarLeitura(atual);
          expect(reserva.existsSync(), false);
          expect(servico.arquivo.retomadaCO.existsSync(), false);
          await config.recovery.beforeMutation();
        },
      );
    }
    test('F12 mantém o fechamento na reserva e bloqueia resposta negativa após reinício', () async {
      queda = true;
      await expectLater(finalizar(), throwsA(isA<AppError>()));
      final dir = config.diretorioPendencias!;
      final responder = socket.respond;
      final arquivo = RetomadaConferencia(config, 1, 71, 7).arquivo.retomadaCO;
      socket.onconnect('nova', null);
      await config.recovery.refresh();
      final decisao = arquivo.readAsStringSync();
      expect(decisao, contains('CONFERIDO'));
      arquivo.deleteSync();
      Get.reset();
      socket = MemorySocket()..respond = responder;
      config = SocketRetomada(socket, diretorio: dir)..initSocket();
      Get.put(config);
      socket.onconnect('reinicio', null);
      recibos.clear();
      config.recovery.register('grade', () async {
        fail('Não liberar grades com decisão divergente');
      });
      RetomadaConferencia(config, 1, 71, 7).agendar();
      await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
      expect(
        socket.sent.single['event'],
        'reinicio conferencia.finalizar.resolver',
      );
      expect(arquivo.readAsStringSync(), decisao);
      expect(config.recovery.blocksMutation, true);
      expect(config.recovery.aviso.value, isNull);
    });
    test('comando único com identidade completa e sem CRUD', () async {
      final envio = finalizar();
      await expectLater(finalizar(), throwsA(isA<AppError>()));
      await envio;
      final pedido = escritas().single;
      expect(pedido['event'], 'operador conferencia.finalizar');
      expect(pedido['Mutation'], [
        {
          'CodEmpresa': 1,
          'CodConferir': 71,
          'CodSepararEstoque': 2,
          'CodCarrinhoPercurso': 10,
          'CodUsuario': 7,
          'Operacao': matches(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        },
      ]);
      expect(telas, 1);
      expect(config.recovery.blocksMutation, isFalse);
    });
    for (final caso in [
      'pendente',
      'outra sessão',
      'usuário inválido',
      'já finalizado',
    ]) {
      test('não envia com $caso', () async {
        if (caso == 'pendente') linhas[0] = leitura;
        if (caso == 'já finalizado') documentoFechado = percursoFechado = true;
        await expectLater(
          finalizar(
            usuario: caso == 'usuário inválido' ? 0 : 7,
            sessao: caso == 'outra sessão' ? 'antiga' : 'operador',
          ),
          throwsA(isA<AppError>()),
        );
        expect(escritas(), isEmpty);
      });
    }
    for (final caso in [
      'sem commit',
      'com commit',
      'outro operador',
      'recibo ausente',
      'duplicado',
      'percurso divergente',
      'autor divergente',
      'recibo sem commit',
    ]) {
      test('queda $caso exige releitura sem repetição', () async {
        queda = true;
        gravar = !['sem commit', 'recibo sem commit'].contains(caso);
        await expectLater(finalizar(), throwsA(isA<AppError>()));
        expect(config.recovery.blocksMutation, isTrue);
        switch (caso) {
          case 'outro operador':
            recibos.single.addAll({
              'Operacao': '02e0fb08-69b7-4886-a08a-4ff5f52edac3',
              'CodUsuario': 9,
            });
          case 'recibo ausente':
            recibos.clear();
          case 'duplicado':
            recibos.add(recibos.single);
          case 'percurso divergente':
            recibos.single['CodCarrinhoPercurso'] = 99;
          case 'autor divergente':
            recibos.single['CodUsuario'] = 9;
          case 'recibo sem commit':
            recibos.add({'Situacao': 'CONFERIDO'});
        }
        socket.onconnect('nova', null);
        if (['sem commit', 'com commit', 'outro operador'].contains(caso)) {
          await config.recovery.refresh();
          expect(config.recovery.needsRefresh, isFalse);
          await expectLater(
            config.recovery.beforeMutation(),
            throwsA(isA<AppError>()),
          );
          await config.recovery.confirmarLeitura(config.recovery.aviso.value!);
          await config.recovery.beforeMutation();
        } else {
          await expectLater(
            config.recovery.refresh(),
            throwsA(isA<AppError>()),
          );
          expect(config.recovery.blocksMutation, isTrue);
        }
        final consulta = socket.sent.last;
        if (caso == 'percurso divergente' || caso == 'autor divergente') {
          expect(consulta['event'], 'nova conferencia.finalizar.resolver');
          expect(consulta['Mutation'], escritas().single['Mutation']);
          expect(escritas(), hasLength(1));
          return;
        }
        expect(consulta['event'], 'nova conferencia.finalizar.recibo');
        expect(consulta['Where'], [
          {'key': 'CodEmpresa', 'value': 1},
          {'key': 'CodConferir', 'value': 71},
        ]);
        expect(escritas(), hasLength(1));
        expect(telas, 0);
      });
    }
    for (final campo in [
      'Operacao',
      'Situacao',
      'CodCarrinhoPercurso',
      'CodSepararEstoque',
      'CodConferir',
      'CodUsuario',
      'extra',
    ]) {
      test('recibo de resposta inválido em $campo', () async {
        alterar = (r) => r[campo] = 'inválido';
        await expectLater(finalizar(), throwsA(isA<AppError>()));
        expect(escritas(), hasLength(1));
        expect(config.recovery.blocksMutation, isTrue);
        expect(telas, 0);
      });
    }
    test('recusa de negócio recarrega grades sem alternativa CRUD', () async {
      recusar = true;
      await expectLater(finalizar(), throwsA(isA<AppError>()));
      expect(reunioes, greaterThan(0));
      expect(escritas(), hasLength(1));
    });
    test('falha posterior ao recibo exige o mesmo UUID persistido', () async {
      parcial = true;
      await expectLater(finalizar(), throwsA(isA<AppError>()));
      await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
      percursoFechado = true;
      recibos.single['Operacao'] = '02e0fb08-69b7-4886-a08a-4ff5f52edac3';
      await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
      expect(config.recovery.blocksMutation, isTrue);
      expect(escritas(), hasLength(1));
    });
    test('falha de tela após commit relê o recibo e não repete', () async {
      await expectLater(finalizar(falhaTela: true), throwsA(isA<AppError>()));
      await config.recovery.refresh();
      expect(escritas(), hasLength(1));
      expect(reunioes, greaterThan(0));
    });
    test('abertura e reconexão recusam estados parciais nos dois sentidos', () {
      final validar = ConferirFinalizarService.validarPar;
      validar('AGUARDANDO', 'SEPARADO');
      validar('EM ANDAMENTO', 'EM CONFERENCIA');
      validar('CONFERIDO', 'CONFERIDO');
      validar('CONFERIDO', 'EMBALANDO');
      validar('CONFERIDO', 'ENTREGUE');
      expect(
        () => validar('EM ANDAMENTO', 'EMBALANDO'),
        throwsA(isA<AppError>()),
      );
      for (final aberto in ['EM CONFERENCIA', 'EM ANDAMENTO']) {
        expect(() => validar(aberto, 'CONFERIDO'), throwsA(isA<AppError>()));
        expect(() => validar('CONFERIDO', aberto), throwsA(isA<AppError>()));
      }
    });
    test('aviso de finalização respeita o filtro padrão de sessão', () {
      final repo = FinalizacaoConferenciaEventRepository.instancia;
      final listener = RepositoryEventListenerModel(
        id: 'doc',
        event: Event.update,
        callback: (_) {
          telas++;
        },
      );
      repo.addListener(listener);
      for (final sessao in ['operador', 'outro']) {
        socket.emitEvent([
          'conferencia.finalizar.listen',
          {
            'Session': sessao,
            'Mutation': [
              {'CodConferir': 71},
            ],
          },
        ]);
      }
      repo.removeListener(listener);
      expect(telas, 1);
    });
  });
}
