import 'package:app_expedicao/src/service/conferencia_finalizar_service.dart';
import 'package:flutter_test/flutter_test.dart';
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
  late bool documentoFechado;
  late bool percursoFechado;
  setUp(() {
    Get.testMode = true;
    socket = MemorySocket();
    config = AppSocketConfig(socketFactory: (_, _) => socket);
    config.initSocket();
    Get.put(config);
    socket.onconnect('operador', null);
    fechado = false;
    telas = 0;
    reunioes = 0;
    queda = false;
    gravar = true;
    recusar = false;
    documentoFechado = false;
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
      if (event == 'conferir.update') {
        documentoFechado = true;
        percursoFechado = gravar;
        if (queda) {
          socket.onclose('transport close');
          return;
        }
        socket.reply(body, {
          'Mutation': [body['Mutation']],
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
        recibo.addAll({'Situacao': 'CONFERIDO', 'ItensFinalizados': 2});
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
            'Situacao': documentoFechado ? 'CONFERIDO' : 'EM CONFERENCIA',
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
              'Situacao': percursoFechado ? 'CONFERIDO' : 'EM CONFERENCIA',
              'DataInicio': '2026-11-13',
              'HoraInicio': '09:00:00',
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
                      situacao: 'CONFERIDO',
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
            'Situacao': cadastro ?? (fechado ? 'CONFERIDO' : 'EM CONFERENCIA'),
          },
        ],
        'conferencia.item.select' => [
          for (final i in fechado ? linhas : itens) i.toJson(),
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
        itens: itens,
      ).execute(
        atualizarTelas: () async {
          telas++;
        },
      );
  Iterable<Map<String, dynamic>> escritas() =>
      socket.sent.where((m) => m.containsKey('Mutation'));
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
              'Quantidade': i.quantidade,
            },
        ],
      });
      expect(socket.sent.last['event'], endsWith('conferencia.item.select'));
    },
  );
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
  test('listen recebe F10 externo e ignora sessão local', () {
    final repo = SalvamentoConferenciaEventRepository.instancia;
    final listener = RepositoryEventListenerModel(
      id: 'F10',
      event: Event.update,
      callback: (d) {
        telas++;
      },
    );
    repo.addListener(listener);
    for (final sessao in ['operador', 'outro']) {
      socket.emitEvent([
        'conferencia.carrinho.salvar.listen',
        {
          'Session': sessao,
          'Mutation': [
            {'CodConferir': 71},
          ],
        },
      ]);
    }
    repo.removeListeners([listener]);
    expect(telas, 1);
  });
  for (final caso in ['normal', 'queda', 'parcial', 'pendente']) {
    test('F12 documento e percurso em uma gravação, $caso', () async {
      fechado = true;
      queda = caso == 'queda';
      gravar = caso != 'parcial';
      if (caso == 'pendente') linhas[0] = leitura;
      final envio = ConferirFinalizarService(
        codEmpresa: 1,
        codConferir: 71,
        codSepararEstoque: 2,
        codCarrinhoPercurso: 10,
      ).execute();
      if (caso == 'normal') {
        await envio;
      } else {
        await expectLater(envio, throwsA(isA<AppError>()));
      }
      if (caso == 'pendente') {
        expect(escritas(), isEmpty);
        return;
      }
      expect(escritas().single['event'], endsWith(' conferir.update'));
      if (queda) socket.onconnect('nova', null);
      if (caso == 'parcial') {
        await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
        expect(config.recovery.blocksMutation, isTrue);
      } else {
        await config.recovery.refresh();
        expect(config.recovery.needsRefresh, isFalse);
      }
      expect(escritas(), hasLength(1));
    });
  }
}
