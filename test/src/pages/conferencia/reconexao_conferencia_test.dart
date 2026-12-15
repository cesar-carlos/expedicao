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
    config = AppSocketConfig(socketFactory: (_, _) => socket);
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

  void rotas(List<Map<String, Object>> se, List<Map<String, Object>> co) {
    socket.respond = (body) {
      if (body.containsKey('Mutation')) {
        socket.reply(body, {'Mutation': body['Mutation']});
        return;
      }
      final origem = (body['Where'] as List).singleWhere(
        (e) => e['key'] == 'Origem',
      )['value'];
      socket.reply(body, {'Data': origem == 'SE' ? se : co});
    };
  }

  test('recusa percursos concorrentes antes de qualquer gravação', () async {
    final outro = {...percurso, 'CodCarrinhoPercurso': 101};
    rotas([percurso, outro], []);
    await expectLater(
      servico.iniciar(percursoEsperado: 100),
      throwsA(isA<AppError>()),
    );
    rotas(
      [percurso],
      [
        {...outro, 'Origem': 'CO', 'CodOrigem': 10},
      ],
    );
    await expectLater(
      servico.iniciar(percursoEsperado: 100),
      throwsA(isA<AppError>()),
    );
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
      await expectLater(
        servico.iniciar(percursoEsperado: 100),
        throwsA(isA<AppError>()),
      );
    }
    expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
  });

  test(
    'aceita percurso único herdado e percurso próprio da conferência',
    () async {
      rotas([percurso], []);
      expect((await servico.percursoUnico(esperado: 100))?.origem, 'SE');
      rotas([], [
        {...percurso, 'Origem': 'CO', 'CodOrigem': 10},
      ]);
      expect((await servico.percursoUnico(esperado: 100))?.origem, 'CO');
      rotas([], []);
      expect(await servico.percursoUnico(), isNull);
    },
  );

  test(
    'atualiza apenas o percurso validado e relê antes do documento',
    () async {
      rotas([percurso], []);
      await servico.iniciar(percursoEsperado: 100);
      final escritas = socket.sent
          .where((e) => e.containsKey('Mutation'))
          .toList();
      expect(escritas.map((e) => e['event']), [
        'inicial carrinho.percurso.update',
        'inicial conferir.update',
      ]);
      expect(escritas.first['Mutation']['CodCarrinhoPercurso'], 100);
      expect(
        socket.sent.where(
          (e) => e['event'] == 'inicial carrinho.percurso.select',
        ),
        hasLength(4),
      );
    },
  );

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
      final item = servidor.makeRow(1, quantidade, 'inicial');
      final rows = switch (canal) {
        'carrinho.percurso.estagio.select' => etapas,
        'conferir.item.consulta' => [
          {
            ...item,
            'Origem': 'SE',
            'CodOrigem': 71,
            'SituacaoCarrinhoPercurso': 'SEPARADO',
            'QuantidadeConferida': '0',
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
