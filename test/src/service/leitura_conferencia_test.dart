import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/service/leitura_conferencia.dart';
import 'package:app_expedicao/src/service/conferir_services.dart';
import 'package:app_expedicao/src/model/expedicao_conferir_model.dart';
import 'package:app_expedicao/src/model/expedicao_conferencia_item_consulta_model.dart';
import 'package:app_expedicao/src/model/expedicao_conferencia_item_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';

import '../app/app_socket_recovery_test.dart' show MemorySocket;
import '../app/two_collectors_recovery_test.dart' show ServerFixture;

class _Config extends AppSocketConfig {
  _Config(MemorySocket socket) : super(socketFactory: (_, _) => socket);
  @override
  String get servidor => 'http://teste:1345';
}

void main() {
  late MemorySocket socket;
  late _Config config;
  late Directory dir;
  late LeituraConferencia servico;
  late ExpedicaoCarrinhoPercursoEstagioConsultaModel co;
  late ExpedicaConferenciaItemConsultaModel linha;
  final dados = LeituraConferencia.bipar(123, 'UN', 999999999999999999);
  int leituras = 0;
  void iniciar() {
    config = _Config(socket = MemorySocket());
    config.initSocket();
    socket.onconnect('sessao', null);
    config.recovery.register('grade', () async {
      leituras++;
    });
    servico = LeituraConferencia(config, 1, 10, 7, diretorio: dir);
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('co-teste-');
    leituras = 0;
    iniciar();
    final item = {
      ...ServerFixture('conferencia.item').makeRow(1, 1, 'original'),
      'Situacao': 'CO',
      'Quantidade': '99999999999999.9999',
    };
    linha = ExpedicaConferenciaItemConsultaModel.fromJson(item);
    co = ExpedicaoCarrinhoPercursoEstagioConsultaModel.fromJson({
      ...item,
      'Origem': 'CO',
      'CodOrigem': 10,
      'Situacao': 'CONFERINDO',
      'CodUsuarioInicio': 7,
      'NomeUsuarioInicio': 'Teste',
      'DataInicio': '2026-11-13',
      'HoraInicio': '10:00:00',
      'CodPercursoEstagio': 8,
      'CarrinhoAgrupador': 'N',
      'Ativo': 'S',
    });
  });
  tearDown(() {
    config.onClose();
    Get.reset();
    dir.deleteSync(recursive: true);
  });
  Future<void> enviar({
    List<LinhaCO>? itens,
    bool remover = false,
    Future<void> Function()? reler,
  }) => servico.executar(
    co,
    itens ?? [dados],
    remover: remover,
    editavel: () => true,
    reler:
        reler ??
        () async {
          leituras++;
        },
  );
  void responder(Map body, {bool aplicada = true}) {
    final cmd = Map.of(body['Mutation'].single as Map)..remove('Itens');
    socket.reply(Map<String, dynamic>.from(body), {
      'Session': body['Session'],
      'Mutation': [
        {
          ...cmd,
          'Operacao': cmd['Operacao'].toString().toUpperCase(),
          'Aplicada': aplicada,
        },
      ],
    });
  }

  test(
    'lixeira preserva quatro casas, chave, autor e sessão e ignora CA',
    () async {
      final itens = LeituraConferencia.excluir(co, [
        linha,
        linha.copyWith(situacao: 'CA'),
      ]);
      expect(itens.single, {
        ...dados,
        'Item': '00001',
        'CodConferente': 1,
        'SessionId': 'original',
      });
      expect(
        ExpedicaoConferenciaItemModel.fromConsulta(linha).quantidadeExata,
        '99999999999999.9999',
      );
      expect(
        () => LeituraConferencia.excluir(co, [
          linha.copyWith(itemCarrinhoPercurso: '00002'),
        ]),
        throwsA(isA<AppError>()),
      );
      socket.respond = (body) {
        final registro = jsonDecode(
          servico.arquivo.leituraCO.readAsStringSync(),
        );
        expect(registro['Dados'], body['Mutation'].single);
        expect(registro['Dados']['Acao'], 'EXCLUIR');
        responder(body);
      };
      await enviar(itens: itens, remover: true);
      expect(leituras, 1);
      expect(servico.arquivo.leituraCO.existsSync(), false);
    },
  );
  for (final aplicada in [true, false]) {
    test(
      'reinício e resposta perdida, aplicada=$aplicada, somente resolver',
      () async {
        socket.respond = (_) => socket.onclose('transport close');
        await expectLater(enviar(), throwsA(isA<AppError>()));
        final cmd = socket.sent.single['Mutation'].single;
        expect(
          socket.sent.single['event'],
          'sessao conferencia.item.registrar',
        );
        config.onClose();
        iniciar();
        servico.agendar();
        socket.respond = (body) {
          expect(body['Mutation'].single, cmd);
          responder(body, aplicada: aplicada);
        };
        await config.recovery.refresh();
        expect(leituras, 2);
        expect(
          socket.sent.single['event'],
          'sessao conferencia.item.registrar.resolver',
        );
        expect(servico.arquivo.leituraCO.existsSync(), false);
        await expectLater(enviar(), throwsA(isA<AppError>()));
        expect(socket.sent, hasLength(1));
      },
    );
  }
  test('recibo divergente mantém arquivo e bloqueia até a resolução', () async {
    socket.respond = (body) => socket.reply(body, {
      'Session': 'sessao',
      'Mutation': [
        {'Aplicada': true},
      ],
    });
    await expectLater(enviar(), throwsA(isA<AppError>()));
    await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
    expect(config.recovery.blocksMutation, true);
    expect(servico.arquivo.leituraCO.existsSync(), true);
    expect(socket.sent.last['event'], endsWith('.resolver'));
  });
  test('valida antes de criar pendência e impede dupla confirmação', () async {
    for (final linha in [
      {...dados, 'Quantidade': '1.00001'},
      {...dados, 'CodUnidadeMedida': 'UN '},
      {...dados, 'CodProduto': 2147483648},
    ]) {
      await expectLater(enviar(itens: [linha]), throwsA(isA<AppError>()));
    }
    expect(socket.sent, isEmpty);
    final chegou = Completer<void>();
    socket.respond = (_) => chegou.complete();
    final primeira = enviar();
    await chegou.future;
    await expectLater(enviar(), throwsA(isA<AppError>()));
    responder(socket.sent.single);
    await primeira;
  });
  test('F5 só envia a autoria e os textos em situação de trabalho', () async {
    Get.put<AppSocketConfig>(config);
    final doc = ExpedicaoConferirModel(
      codEmpresa: 1,
      codConferir: 10,
      origem: 'SE',
      codOrigem: 9,
      codPrioridade: 1,
      situacao: 'EM ANDAMENTO',
      data: DateTime(2026),
      hora: '10:00:00',
      observacao: 'Teste',
    );
    socket.respond = (body) => socket.reply(body, body);
    await expectLater(
      ConferirServices.atualizar(doc.copyWith(situacao: 'EM PAUSA'), 7),
      throwsA(isA<AppError>()),
    );
    await expectLater(
      ConferirServices.atualizar(doc.copyWith(historico: 'x' * 51), 7),
      throwsA(isA<AppError>()),
    );
    await ConferirServices.atualizar(doc, 7);
    expect(socket.sent.single['event'], 'sessao conferencia.observacao');
    expect(socket.sent.single['Mutation'].single, {
      'CodEmpresa': 1,
      'CodConferir': 10,
      'CodUsuario': 7,
      'Historico': '',
      'Observacao': 'Teste',
    });
  });
}
