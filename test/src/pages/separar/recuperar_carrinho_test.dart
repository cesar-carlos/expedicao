import 'package:app_expedicao/src/pages/separar/supervisao_recuperacao_dialog.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/service/sessao_revisao_recuperacao.dart';

import '../../service/reserva_f11_fake.dart';

import 'package:app_expedicao/src/pages/separar/revisao_recuperacao_dialog.dart';
import 'package:app_expedicao/src/repository/expedicao_carrinho_percurso/revisao_recuperacao_repository.dart';
import 'package:app_expedicao/src/pages/separacao/grid_separacao/separacao_carrinho_grid_controller.dart';
import 'package:app_expedicao/src/pages/separacao/separacao_controller.dart';

import '../../app/two_collectors_recovery_test.dart' show ServerFixture;

import 'package:app_expedicao/src/pages/separar/previa_recuperacao_dialog.dart';
import 'package:app_expedicao/src/repository/expedicao_carrinho_percurso/recuperacao_carrinho_repository.dart';

import 'dart:io';

import 'package:app_expedicao/src/model/expedicao_separar_item_consulta_model.dart';
import 'package:app_expedicao/src/app/app_event_state.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_consulta_model.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/pages/separar/grid/separar_grid_controller.dart';
import 'package:app_expedicao/src/pages/separar/separar_controller.dart';
import 'package:app_expedicao/src/pages/separarado_carrinhos/separarado_carrinhos_controller.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_datagrid/datagrid.dart' show SfDataGrid;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_socket_recovery_test.dart' show MemorySocket;

class _Local extends AppSocketConfig {
  _Local(MemorySocket socket) : super(socketFactory: (_, _) => socket);
  @override
  String get servidor => 'http://teste:1200';
}

class _Itens extends GetxController implements SepararGridController {
  int recargas = 0;
  @override
  List<ExpedicaoSepararItemConsultaModel> get itens => [];
  @override
  void removeAllGrid() {}
  @override
  void addAllGrid(List<dynamic> itens) {
    recargas++;
  }

  @override
  void addAllUnidade(List<dynamic> itens) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Carrinhos extends GetxController implements SeparadoCarrinhosController {
  int recargas = 0;
  final edicoes = <ExpedicaoCarrinhoPercursoEstagioConsultaModel>[];
  @override
  bool get processando => false;
  @override
  Future<void> reloadFromServer() async {
    recargas++;
  }

  @override
  void addCart(ExpedicaoCarrinhoPercursoEstagioConsultaModel model) {}
  @override
  Future<void> editCart(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item,
  ) async {
    edicoes.add(item);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TelaSeparacao extends GetxController implements SepararController {
  @override
  final Directory diretorioPendencias;
  _TelaSeparacao(this.diretorioPendencias);
  int recargas = 0;
  @override
  Future<void> recarregarDocumento() async {
    recargas++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Revisao {
  final reserva = ReservaF11Fake();
  Map? recibo;
  List<Map<String, dynamic>> itens = [];
  bool revisada = false;
  bool responder(
    MemorySocket socket,
    Map<String, dynamic> body,
    String evento,
  ) {
    if (evento.endsWith('.revisao')) {
      socket.reply(body, {
        'Data': [
          if (recibo != null)
            {
              'Recibo': recibo,
              'Itens': itens,
              'Revisada': revisada,
              'Alterada': false,
              ...reserva.campos(itens, socket.id, revisada),
            },
        ],
      });
      return true;
    }
    if (reserva.responder(socket, body, evento)) return true;
    if (evento.endsWith('.revisar')) {
      revisada = true;
      socket.reply(body, {
        'Mutation': [
          {
            ...(Map.of(body['Mutation'].single as Map)
              ..remove('VersaoRevisao')),
            'Revisada': true,
          },
        ],
      });
      return true;
    }
    return false;
  }

  Future<void> conferir(
    WidgetTester tester,
    MemorySocket socket, {
    required bool interno,
  }) async {
    final botao = find.text('Conferi e retirei as sobras');
    final registrar = find.text('Registrar');
    for (var i = 0; i < 180 && registrar.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.textContaining('Recuperação confirmada'), findsOneWidget);
    expect(find.text('Recuperado'), findsOneWidget);
    expect(find.text('Pendente'), findsOneWidget);
    expect(find.text('Retirado'), findsOneWidget);
    expect(
      find
          .text(interno ? 'Recuperado parcialmente' : 'Sobra integral')
          .hitTestable(),
      findsOneWidget,
    );
    expect(find.text(interno ? '2' : '1,25'), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 300));
    expect(botao, findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    expect(socket.sent.where((e) => e.containsKey('Mutation')), hasLength(2));
    await tester.pump(const Duration(seconds: 41));
    expect(
      socket.sent.where((e) => e['event'].endsWith('.reservar')),
      hasLength(2),
    );
    await tester.tap(registrar);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 360));
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, '100');
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 360));
    await tester.pump();
    expect(find.textContaining('Informe mais de'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '1');
    await tester.tap(find.text('Registrar total'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 360));
    await tester.pump();
    expect(botao, findsNothing);
    expect(find.text(interno ? '1' : '0,25'), findsWidgets);
    await tester.tap(registrar);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 360));
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, interno ? '2' : '1,25');
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 360));
    await tester.pump();
    expect(find.text('Concluída'), findsOneWidget);
    expect(botao.hitTestable(), findsOneWidget);
    if (interno) {
      await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    } else {
      final centro = tester.getCenter(botao);
      await tester.tapAt(centro);
      await tester.tapAt(centro);
    }
  }
}

void main() {
  tearDown(() => Get.reset());

  Future<(MemorySocket, _Revisao, RevisaoRecuperacaoRepository)> abrirRevisao(
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Get.testMode = true;
    final socket = MemorySocket();
    final config = _Local(socket)..initSocket();
    Get.put<AppSocketConfig>(config);
    Get.put(AppEventState());
    Get.put(
      ProcessoExecutavelModel.empty().copyWith(
        codUsuario: 7,
        codEmpresa: 1,
        codOrigem: 71,
        origem: 'SE',
      ),
    );
    Get.put<SepararGridController>(_Itens());
    socket.onconnect('supervisor', null);
    await tester.pumpWidget(
      GetMaterialApp(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const Scaffold(body: Text('Separação')),
      ),
    );
    final apoio = _Revisao()
      ..recibo = {
        'CodEmpresa': 1,
        'CodSepararEstoque': 71,
        'CodCarrinho': 4,
        'CodCarrinhoPercurso': 31,
        'ItemCarrinhoPercurso': '00001',
        'CodSepararEstoqueOrigem': 70,
        'CodCarrinhoPercursoOrigem': 30,
        'ItemCarrinhoPercursoOrigem': '00009',
        'Operacao': '02e0fb08-69b7-4886-a08a-4ff5f52edac3',
        'Situacao': 'SEPARANDO',
        'ItensRecuperados': 1,
      }
      ..itens = [
        for (int i = 1; i <= 500; i++)
          {
            'CodProduto': i,
            'CodUnidadeMedida': 'UN',
            'Item': i == 1 ? '00001' : null,
            'QuantidadeRecuperar': i == 1 ? '2.0000' : '0.0000',
            'QuantidadeRetirar': '4.0000',
          },
      ];
    socket.respond = (body) =>
        apoio.responder(socket, body, socket.sent.last['event']);
    final repo = RevisaoRecuperacaoRepository(
      config,
      1,
      71,
      7,
      supervisao: true,
    );
    return (socket, apoio, repo);
  }

  testWidgets('aviso da supervisão exige clique ou F12 e ignora o leitor', (
    tester,
  ) async {
    final (socket, _, repo) = await abrirRevisao(tester);
    final registro = (await repo.pendentes()).single;
    Future<bool> mostrar() => RevisaoRecuperacaoDialog.confirmarLeitura(
      registro.tentativa,
      registro.destino!,
    );
    for (final acao in ['Esc', 'Ler depois', 'Li o aviso', 'F12']) {
      final resposta = mostrar();
      await tester.pumpAndSettle();
      expect(find.text('Revisão confirmada'), findsOneWidget);
      expect(find.textContaining('carrinho 4 na separação 71'), findsOneWidget);
      expect(
        find.textContaining('Percurso 31 · Estágio 00001'),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
      await tester.pumpAndSettle();
      expect(find.text('Li o aviso'), findsOneWidget);
      if (acao == 'Esc' || acao == 'F12') {
        await tester.sendKeyEvent(
          acao == 'Esc' ? LogicalKeyboardKey.escape : LogicalKeyboardKey.f12,
        );
      } else {
        await tester.tap(find.text(acao));
      }
      await tester.pumpAndSettle();
      expect(await resposta, acao == 'F12' || acao == 'Li o aviso');
      expect(find.text('Separação'), findsOneWidget);
    }
    expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
  });

  testWidgets('troca de operador não dá leitura ao aviso em aberto', (
    tester,
  ) async {
    final (_, _, repo) = await abrirRevisao(tester);
    final registro = (await repo.pendentes()).single;
    final resposta = RevisaoRecuperacaoDialog.confirmarLeitura(
      registro.tentativa,
      registro.destino!,
    );
    await tester.pumpAndSettle();
    Get.delete<ProcessoExecutavelModel>();
    Get.put(
      ProcessoExecutavelModel.empty().copyWith(
        codUsuario: 8,
        codEmpresa: 1,
        codOrigem: 71,
        origem: 'SE',
      ),
    );
    await tester.tap(find.text('Li o aviso'));
    await tester.pumpAndSettle();
    expect(await resposta, isFalse);
    expect(
      await RevisaoRecuperacaoDialog.confirmarLeitura(
        registro.tentativa,
        registro.destino!,
      ),
      isFalse,
    );
  });

  testWidgets(
    'prazo não autoriza retirada e a consulta manual detecta renovação e liberação',
    (tester) async {
      final (socket, apoio, repo) = await abrirRevisao(tester);
      apoio.itens = apoio.itens.take(1).toList();
      apoio.reserva
        ..dona = 'anterior'
        ..segundos = 2;
      final sessao = SessaoRevisaoRecuperacao(
        repo,
        (await repo.pendentes()).single,
      );
      addTearDown(sessao.dispose);
      final fim = sessao.executar(RevisaoRecuperacaoDialog.mostrar);
      await tester.pumpAndSettle();
      expect(find.textContaining('mais 2 s'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.textContaining('prazo estimado terminou'), findsOneWidget);
      expect(find.text('Contar'), findsNothing);
      apoio.reserva.segundos = 115;
      await tester.tap(find.text('Atualizar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('mais 115 s'), findsOneWidget);
      expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
      apoio.reserva.dona = null;
      apoio.reserva.retiradas[(1, 'UN')] = '1.0000';
      await tester.sendKeyEvent(LogicalKeyboardKey.f12);
      await tester.pumpAndSettle();
      expect(find.text('Registrar'), findsNothing);
      await tester.tap(find.text('Contar'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '3.01');
      await tester.sendKeyEvent(LogicalKeyboardKey.f12);
      await tester.pumpAndSettle();
      expect(find.textContaining('Informe de 0 a 3'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '2,5');
      await tester.pump();
      expect(
        find.textContaining('total retirado será de 1,5 UN'),
        findsOneWidget,
      );
      await tester.tap(find.text('Confirmar contagem'));
      await tester.pumpAndSettle();
      expect(apoio.reserva.retiradas[(1, 'UN')], '1.5000');
      expect(find.text('Registrar'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(await fim, isFalse);
      expect(apoio.reserva.dona, isNull);
      expect(apoio.revisada, isFalse);
    },
  );

  testWidgets(
    'reserva anterior sem progresso exige contar antes de registrar',
    (tester) async {
      final (socket, apoio, repo) = await abrirRevisao(tester);
      apoio.itens = apoio.itens.take(1).toList();
      apoio.reserva
        ..dona = 'outra'
        ..dona = null;
      final sessao = SessaoRevisaoRecuperacao(
        repo,
        (await repo.pendentes()).single,
        retomada: false,
      );
      addTearDown(sessao.dispose);
      final fim = sessao.executar(RevisaoRecuperacaoDialog.mostrar);
      await tester.pumpAndSettle();
      expect(find.text('Registrar'), findsNothing);
      await tester.tap(find.text('Contar'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '4');
      await tester.tap(find.text('Confirmar contagem'));
      await tester.pumpAndSettle();
      expect(find.text('Registrar'), findsOneWidget);
      expect(
        socket.sent.where((e) => e['event'].endsWith('.progresso')),
        isEmpty,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(await fim, isFalse);
    },
  );

  testWidgets('contagem de zero é obrigatória mesmo após a última retirada', (
    tester,
  ) async {
    final (socket, apoio, repo) = await abrirRevisao(tester);
    apoio.itens = apoio.itens.take(1).toList();
    apoio.reserva.retiradas[(1, 'UN')] = '4.0000';
    final sessao = SessaoRevisaoRecuperacao(
      repo,
      (await repo.pendentes()).single,
    );
    addTearDown(sessao.dispose);
    final fim = sessao.executar(RevisaoRecuperacaoDialog.mostrar);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    expect(apoio.revisada, isFalse);
    await tester.tap(find.text('Contar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '0');
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Conferi e retirei as sobras'));
    await tester.pumpAndSettle();
    expect(await fim, isTrue);
    expect(
      socket.sent.where((e) => e['event'].endsWith('.progresso')),
      isEmpty,
    );
  });

  testWidgets(
    'supervisor escolhe somente a revisão disponível e a queda interrompe a retirada',
    (tester) async {
      final (socket, apoio, repo) = await abrirRevisao(tester);
      apoio.reserva.dona = 'outra';
      final ocupada = (await repo.pendentes()).single;
      apoio.reserva.dona = null;
      final livre = (await repo.pendentes()).single;
      final escolha = SupervisaoRecuperacaoDialog.escolher([ocupada, livre]);
      await tester.pumpAndSettle();
      expect(find.text('Consultar reserva'), findsOneWidget);
      await tester.tap(find.text('Revisar'));
      await tester.pumpAndSettle();
      expect(await escolha, same(livre));
      final sessao = SessaoRevisaoRecuperacao(repo, livre);
      addTearDown(sessao.dispose);
      final terminou = expectLater(
        sessao.executar(RevisaoRecuperacaoDialog.mostrar),
        throwsA(isA<AppError>()),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Supervisão · Carrinho'), findsOneWidget);
      await tester.tap(find.text('Contar').hitTestable().first);
      await tester.pumpAndSettle();
      expect(find.text('Confirmar contagem'), findsOneWidget);
      socket.onclose('transport close');
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Confirmar contagem'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Fechar'), findsOneWidget);
      expect(find.text('Registrar'), findsNothing);
      await tester.tap(find.text('Fechar'));
      await tester.pumpAndSettle();
      await terminou;
      expect(socket.sent.where((e) => e.containsKey('Mutation')), hasLength(1));
    },
  );

  testWidgets(
    'revisão do F11 distingue histórico, ausência de sobras e adiamento',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Get.testMode = true;
      final socket = MemorySocket();
      final config = _Local(socket)..initSocket();
      Get.put<AppSocketConfig>(config);
      Get.put(AppEventState());
      socket.onconnect('outra', null);
      Get.put(
        ProcessoExecutavelModel.empty().copyWith(
          codUsuario: 7,
          codEmpresa: 1,
          codOrigem: 71,
          origem: 'SE',
        ),
      );
      Get.put<SepararGridController>(_Itens());
      await tester.pumpWidget(
        GetMaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Scaffold(body: Text('Separação')),
        ),
      );
      var alterada = true;
      socket.respond = (body) => socket.reply(body, {
        'Data': [
          {
            'Revisada': false,
            'Alterada': alterada,
            'VersaoRevisao': 'F' * 64,
            'EmUso': true,
            'MinhaSessao': true,
            'PodeRevisar': true,
            'SegundosReserva': 97,
            'TeveReserva': true,
            'Retiradas': [
              if (alterada)
                {
                  'CodProduto': 5,
                  'CodUnidadeMedida': 'UN',
                  'QuantidadeRetirada': '0.0000',
                },
            ],
            'Recibo': {
              'CodEmpresa': 1,
              'CodSepararEstoque': 71,
              'CodCarrinho': 4,
              'CodCarrinhoPercurso': 31,
              'ItemCarrinhoPercurso': '00001',
              'CodSepararEstoqueOrigem': 70,
              'CodCarrinhoPercursoOrigem': 30,
              'ItemCarrinhoPercursoOrigem': '00009',
              'Operacao': '02e0fb08-69b7-4886-a08a-4ff5f52edac3',
              'Situacao': 'SEPARANDO',
              'ItensRecuperados': 1,
            },
            'Itens': [
              {
                'CodProduto': 5,
                'CodUnidadeMedida': 'UN',
                'Item': '00001',
                'QuantidadeRecuperar': '1.0000',
                'QuantidadeRetirar': alterada ? '2.0000' : '0.0000',
              },
            ],
          },
        ],
      });
      final repositorio = RevisaoRecuperacaoRepository(config, 1, 71, 7);
      Future<bool> mostrar() async {
        final sessao = SessaoRevisaoRecuperacao(
          repositorio,
          (await repositorio.pendentes()).single,
        );
        addTearDown(sessao.dispose);
        return RevisaoRecuperacaoDialog.mostrar(sessao);
      }

      final adiar = mostrar();
      await tester.pumpAndSettle();
      expect(find.textContaining('Supervisão · Carrinho 4'), findsOneWidget);
      expect(find.text('Sobra'), findsOneWidget);
      expect(find.text('Retirar'), findsNothing);
      expect(find.text('Conferi o carrinho e o histórico'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(await adiar, isFalse);
      alterada = false;
      final conferir = mostrar();
      await tester.pumpAndSettle();
      expect(find.textContaining('Supervisão · Carrinho'), findsNothing);
      expect(find.textContaining('Não há sobras'), findsOneWidget);
      await tester.tap(find.text('Conferi os produtos'));
      await tester.pumpAndSettle();
      expect(await conferir, isTrue);
      expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
    },
  );

  testWidgets(
    'F11 em AGUARDANDO permite desistir, inicia uma vez e abre o destino confirmado',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Get.testMode = true;
      final socket = MemorySocket();
      final config = _Local(socket)..initSocket();
      final pasta = Directory.systemTemp.createTempSync('f11-modal-');
      addTearDown(() => pasta.deleteSync(recursive: true));
      Get.put<AppSocketConfig>(config);
      socket.onconnect('operador', null);
      Get.put(AppEventState());
      Get.put(
        ProcessoExecutavelModel.empty()
          ..codUsuario = 7
          ..codEmpresa = 1
          ..codOrigem = 71
          ..origem = 'SE',
      );
      final doc = {
        'CodEmpresa': 1,
        'CodSepararEstoque': 71,
        'CodOrigem': 2,
        'Origem': 'OB',
        'NomeTipoOperacaoExpedicao': 'Teste',
        'CodTipoOperacaoExpedicao': 1,
        'Situacao': 'AGUARDANDO',
        'DataEmissao': '2026-12-16',
        'HoraEmissao': '09:00:00',
        'TipoEntidade': 'C',
        'CodEntidade': 1,
        'NomeEntidade': 'Cliente',
        'CodPrioridade': 1,
        'NomePrioridade': 'Normal',
      };
      final documento = Get.put(ExpedicaoSepararConsultaModel.fromJson(doc));
      final carrinhos = _Carrinhos();
      final itens = _Itens();
      Get.put<SepararGridController>(itens);
      Get.put<SeparadoCarrinhosController>(carrinhos);
      const percurso = {
        'CodEmpresa': 1,
        'CodCarrinhoPercurso': 31,
        'Origem': 'SE',
        'CodOrigem': 71,
        'Situacao': 'EM SEPARACAO',
      };
      final revisao = _Revisao()
        ..itens = [
          {
            'CodProduto': 30932,
            'CodUnidadeMedida': 'UN',
            'QuantidadeRecuperar': '6.0000',
            'QuantidadeRetirar': '0.0000',
            'Item': '00003',
          },
          {
            'CodProduto': 87654,
            'CodUnidadeMedida': 'UN',
            'QuantidadeRecuperar': '0.0000',
            'QuantidadeRetirar': '1.2500',
            'Item': null,
          },
        ];
      socket.respond = (body) {
        final event = (socket.sent.last['event'] as String).split(' ').last;
        if (revisao.responder(socket, body, event)) return;
        final aberto = doc['Situacao'] == 'SEPARANDO';
        if (event == 'separacao.carrinho.recuperar') {
          final m = body['Mutation'].single;
          doc['Situacao'] = 'SEPARANDO';
          final resposta = {
            'Session': 'operador',
            'Mutation': [
              {
                'CodEmpresa': 1,
                'CodSepararEstoque': 71,
                'CodCarrinho': 4,
                'CodCarrinhoPercurso': 31,
                'ItemCarrinhoPercurso': '00001',
                'CodSepararEstoqueOrigem': 70,
                'CodCarrinhoPercursoOrigem': 30,
                'ItemCarrinhoPercursoOrigem': '00009',
                'Operacao': m['Operacao'],
                'Situacao': 'SEPARANDO',
                'ItensRecuperados': 1,
              },
            ],
          };
          revisao.recibo = (resposta['Mutation'] as List).single;
          socket.emitEvent(['separacao.carrinho.recuperar.listen', resposta]);
          socket.reply(body, resposta);
          return;
        }
        final data = switch (event) {
          'separacao.carrinho.recuperar.bloqueios' => [
            {
              'CodEmpresa': doc['CodEmpresa'],
              'CodSepararEstoque': doc['CodSepararEstoque'],
              'FechamentoBloqueado': false,
              'CarrinhosBloqueados': <int>[],
            },
          ],
          'separacao.cancelamento.consulta' => [
            {
              'CodEmpresa': doc['CodEmpresa'],
              'CodSepararEstoque': doc['CodSepararEstoque'],
              'Situacao': doc['Situacao'],
              'Bloqueado': false,
              'SegundosRestantes': 0,
            },
          ],
          'separar.consulta' || 'separar.select' => [doc],
          'separacao.item.select' ||
          'separar.item.consulta' ||
          'separar.item.unidade.medida.consulta' => [],
          'carrinho.percurso.select' => [if (aberto) percurso],
          'carrinho.consulta' || 'carrinho.select' => [
            {
              'CodEmpresa': 1,
              'CodCarrinho': 4,
              'Ativo': 'S',
              'Descricao': 'Teste',
              'CodigoBarras': '4',
              'Situacao': aberto ? 'EM SEPARACAO' : 'LIBERADO',
            },
          ],
          'carrinho.percurso.estagio.select' ||
          'carrinho.percurso.estagio.consulta' => [
            {
              ...percurso,
              'CodCarrinhoPercurso': aberto ? 31 : 30,
              'CodOrigem': aberto ? 71 : 70,
              'Item': aberto ? '00001' : '00009',
              'CodCarrinho': 4,
              'CodPercursoEstagio': 8,
              'Situacao': aberto ? 'SEPARANDO' : 'CANCELADA',
              'DataInicio': '2026-12-16',
              'HoraInicio': '09:00:00',
              'CodUsuarioInicio': 7,
              'NomeUsuarioInicio': 'Teste',
              'CarrinhoAgrupador': 'N',
              'NomeCarrinho': 'Teste',
              'CodigoBarrasCarrinho': '4',
              'Ativo': 'S',
            },
          ],
          'separacao.carrinho.recuperar.previa' => [
            {
              'VersaoPrevia': 'CD' * 32,
              'Itens': [
                {
                  'CodProduto': 30932,
                  'CodUnidadeMedida': 'UN',
                  'QuantidadeRecuperar': '6.0000',
                  'QuantidadeRetirar': '0.0000',
                },
                {
                  'CodProduto': 87654,
                  'CodUnidadeMedida': 'UN',
                  'QuantidadeRecuperar': '0.0000',
                  'QuantidadeRetirar': '1.2500',
                },
              ],
            },
          ],
          'separacao.carrinho.contexto' => [
            {'CodEmpresa': 1, 'CodCarrinho': 4, 'VersaoCarrinho': 'AB12' * 16},
          ],
          _ => throw StateError(event),
        };
        socket.reply(body, {'Data': data});
      };
      await tester.pumpWidget(
        GetMaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Scaffold(body: Text('Separação')),
        ),
      );
      final controller = Get.put(SepararController(diretorioPendencias: pasta));
      await tester.pumpAndSettle();
      expect(controller.iniciada, isFalse);
      expect(itens.recargas, 1);
      final desistir = controller.recuperarCarrinho();
      await controller.recuperarCarrinho();
      await tester.pumpAndSettle();
      expect(find.text('Continuar'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await desistir;
      expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
      final cancelar = controller.recuperarCarrinho();
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '4');
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(find.text('Recuperar o carrinho 4?'), findsOneWidget);
      expect(find.text('Da separação 70 para a separação 71'), findsOneWidget);
      expect(find.text('1,25'), findsOneWidget);
      expect(find.text('30932'), findsOneWidget);
      expect(find.text('Retirar'), findsOneWidget);
      expect(find.text('Situação').hitTestable(), findsOneWidget);
      expect(
        find.text('Recuperar integralmente').hitTestable(),
        findsOneWidget,
      );
      expect(find.text('Retirar integralmente').hitTestable(), findsOneWidget);
      expect(find.text('Recuperar parcialmente'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await cancelar;
      expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
      final recuperar = controller.recuperarCarrinho();
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '4');
      await tester.tap(find.text('Continuar'));
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(find.text('1 - Sim'), findsOneWidget);
      expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
      final posicao = tester.getCenter(find.text('1 - Sim'));
      await tester.tapAt(posicao);
      await tester.tapAt(posicao);
      await tester.pump();
      await revisao.conferir(tester, socket, interno: false);
      // A gravação do UUID usa o sistema de arquivos real, fora do relógio do widget.
      for (var i = 0; i < 150 && carrinhos.edicoes.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(carrinhos.edicoes, hasLength(1));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      await recuperar;
      expect(revisao.revisada, isTrue);
      expect(socket.sent.where((e) => e.containsKey('Mutation')), hasLength(6));
      final pedido = socket.sent.where((e) => e.containsKey('Mutation')).first;
      expect(
        pedido['Mutation'].single.containsKey('CodCarrinhoPercurso'),
        isFalse,
      );
      expect(controller.iniciada, isTrue);
      expect(controller.expedicaoSituacaoModel, 'SEPARANDO');
      expect(documento.situacao, 'SEPARANDO');
      expect(itens.recargas, 2);
      expect(carrinhos.recargas, 2);
      expect(carrinhos.edicoes.single.codCarrinhoPercurso, 31);
      expect(carrinhos.edicoes.single.item, '00001');
    },
  );

  testWidgets(
    'F11 interno rola 500 produtos com cabeçalho e botões fixos, F12 confirma e sem saldo apenas fecha',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Get.testMode = true;
      final socket = MemorySocket();
      final config = _Local(socket)..initSocket();
      Get.put<AppSocketConfig>(config);
      Get.put(AppEventState());
      socket.onconnect('interna', null);
      await tester.pumpWidget(
        GetMaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Scaffold(body: Text('Edição')),
        ),
      );
      var elegivel = true;
      socket.respond = (body) {
        final evento = socket.sent.last['event'] as String;
        socket.reply(body, {
          'Data': [
            if (evento.endsWith('.contexto'))
              {'CodEmpresa': 1, 'CodCarrinho': 1, 'VersaoCarrinho': 'FE' * 32}
            else
              {
                'VersaoPrevia': 'AB' * 32,
                'Itens': [
                  for (var i = 1; i <= 500; i++)
                    {
                      'CodProduto': i,
                      'CodUnidadeMedida': 'UN',
                      'QuantidadeRecuperar': elegivel && (i == 1 || i == 3)
                          ? '0.0001'
                          : '0.0000',
                      'QuantidadeRetirar': switch (i) {
                        2 || 3 => '0.0000',
                        500 => '99999999999999.9999',
                        _ => '1.0000',
                      },
                    },
                ],
              },
          ],
        });
      };
      Future<bool> mostrar() async {
        final previa = await PreviaRecuperacao.consultar(
          config,
          empresa: 1,
          documento: 188541,
          usuario: 3,
          carrinho: 1,
          documentoOrigem: 188537,
          percursoOrigem: 187072,
          itemOrigem: '00001',
          percurso: 187073,
          item: '00001',
        );
        return PreviaRecuperacaoDialog.mostrar(Get.context!, previa, {
          1: 'Filtro',
        });
      }

      final confirmar = mostrar();
      await tester.pumpAndSettle();
      expect(find.text('Recuperar itens no carrinho 1?'), findsOneWidget);
      expect(find.text('1  Filtro'), findsOneWidget);
      expect(find.text('0,0001'), findsNWidgets(2));
      final situacao = tester.getCenter(find.text('Situação'));
      expect(find.text('Recuperar parcialmente').hitTestable(), findsOneWidget);
      expect(find.text('Sem ajuste').hitTestable(), findsOneWidget);
      expect(
        find.text('Recuperar integralmente').hitTestable(),
        findsOneWidget,
      );
      expect(find.text('Retirar integralmente').hitTestable(), findsWidgets);
      final grade = find.byType(SfDataGrid);
      expect(tester.widget<SfDataGrid>(grade).isScrollbarAlwaysShown, isTrue);
      final cabecalho = tester.getCenter(find.text('Produto'));
      final sim = tester.getCenter(find.text('1 - Sim'));
      final nao = tester.getCenter(find.text('0 - Não'));
      final ultimo = find.text('99999999999999,9999');
      expect(ultimo, findsNothing);
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: tester.getCenter(grade),
          scrollDelta: const Offset(0, 40000),
        ),
      );
      await tester.pumpAndSettle();
      expect(ultimo.hitTestable(), findsOneWidget);
      expect(tester.getCenter(find.text('Situação')), situacao);
      expect(find.text('Retirar integralmente').hitTestable(), findsWidgets);
      expect(find.text('Recuperar parcialmente'), findsNothing);
      expect(tester.getCenter(find.text('Produto')), cabecalho);
      expect(tester.getCenter(find.text('1 - Sim')), sim);
      expect(tester.getCenter(find.text('0 - Não')), nao);
      await tester.tap(ultimo);
      await tester.pumpAndSettle();
      expect(find.text('1 - Sim'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.f12);
      await tester.pumpAndSettle();
      expect(await confirmar, isTrue);
      elegivel = false;
      final vazio = mostrar();
      await tester.pumpAndSettle();
      expect(find.text('1 - Sim'), findsNothing);
      expect(find.text('Fechar'), findsOneWidget);
      expect(find.text('Recuperar integralmente'), findsNothing);
      expect(find.text('Recuperar parcialmente'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.f12);
      await tester.pumpAndSettle();
      expect(await vazio, isFalse);
      expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'F11 na edição recupera de SE anterior no estágio aberto e atualiza ambas as grades',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Get.testMode = true;
      final pasta = Directory.systemTemp.createTempSync('f11-edicao-');
      addTearDown(() => pasta.deleteSync(recursive: true));
      final socket = MemorySocket();
      final config = _Local(socket)..initSocket();
      Get.put<AppSocketConfig>(config);
      Get.put(AppEventState());
      socket.onconnect('operador', null);
      Get.put(
        ProcessoExecutavelModel.empty().copyWith(
          codUsuario: 1,
          codEmpresa: 1,
          codOrigem: 10,
          origem: 'SE',
        ),
      );
      final tela = _TelaSeparacao(pasta);
      Get.put<SepararController>(tela);
      Get.put(SepararGridController());
      Get.put<SeparadoCarrinhosController>(_Carrinhos());
      final fixture = ServerFixture('separacao.item');
      final etapa = {
        ...fixture.makeRow(1, 1, 'operador'),
        'CodOrigem': 10,
        'Origem': 'SE',
        'Situacao': 'SEPARANDO',
        'DataInicio': '2026-12-15',
        'HoraInicio': '10:00:00',
        'CodUsuarioInicio': 1,
        'NomeUsuarioInicio': 'Teste',
        'CodPercursoEstagio': 8,
        'CarrinhoAgrupador': 'N',
        'Ativo': 'S',
      };
      var gravado = false;
      final revisao = _Revisao()
        ..itens = [
          {
            'CodProduto': 123,
            'CodUnidadeMedida': 'UN',
            'QuantidadeRecuperar': '3.0000',
            'QuantidadeRetirar': '2.0000',
            'Item': '00002',
          },
        ];
      socket.respond = (body) {
        final evento = (socket.sent.last['event'] as String).split(' ').last;
        if (revisao.responder(socket, body, evento)) return;
        if (evento == 'separacao.carrinho.recuperar.itens') {
          final m = body['Mutation'].single;
          gravado = true;
          revisao.recibo = {
            'CodEmpresa': 1,
            'CodSepararEstoque': 10,
            'CodCarrinho': 94,
            'CodCarrinhoPercurso': 100,
            'ItemCarrinhoPercurso': '00001',
            'Situacao': 'SEPARANDO',
            'Operacao': m['Operacao'],
            'CodSepararEstoqueOrigem': 9,
            'CodCarrinhoPercursoOrigem': 99,
            'ItemCarrinhoPercursoOrigem': '00002',
            'ItensRecuperados': 1,
          };
          socket.reply(body, {
            'Mutation': [revisao.recibo],
          });
          return;
        }
        final rows = switch (evento) {
          'separar.consulta' || 'separar.select' => [
            {
              ...etapa,
              'Origem': 'OB',
              'CodOrigem': 15,
              'CodTipoOperacaoExpedicao': 1,
              'NomeTipoOperacaoExpedicao': 'Teste',
              'TipoEntidade': 'C',
              'DataEmissao': '2026-12-15',
              'HoraEmissao': '10:00:00',
              'CodEntidade': 1,
              'NomeEntidade': 'Cliente',
              'CodPrioridade': 1,
              'NomePrioridade': 'Normal',
            },
          ],
          'separacao.item.consulta' => [
            fixture.makeRow(1, 1, 'operador'),
            if (gravado) fixture.makeRow(2, 3, 'operador'),
          ],
          'carrinho.percurso.select' => [
            {...etapa, 'Situacao': 'EM SEPARACAO'},
          ],
          'carrinho.select' => [
            {
              ...etapa,
              'Descricao': 'Carrinho',
              'CodigoBarras': '94',
              'Situacao': 'EM SEPARACAO',
            },
          ],
          'carrinho.percurso.estagio.select' => [
            etapa,
            if ((body['Where'] as List).any((w) => w['key'] == 'CodCarrinho'))
              {
                ...etapa,
                'CodCarrinhoPercurso': 99,
                'CodOrigem': 9,
                'Item': '00002',
                'Situacao': 'CANCELADA',
                'HoraInicio': '09:00:00',
              },
          ],
          'separacao.carrinho.contexto' => [
            {'CodEmpresa': 1, 'CodCarrinho': 94, 'VersaoCarrinho': 'A' * 64},
          ],
          'separacao.carrinho.recuperar.previa' => [
            {
              'VersaoPrevia': 'F' * 64,
              'Itens': [
                {
                  'CodProduto': 123,
                  'CodUnidadeMedida': 'UN',
                  'QuantidadeRecuperar': '3.0000',
                  'QuantidadeRetirar': '2.0000',
                },
              ],
            },
          ],
          _ => throw StateError(evento),
        };
        socket.reply(body, {'Data': rows});
      };
      await tester.pumpWidget(
        GetMaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Scaffold(body: Text('Edição')),
        ),
      );
      final controller = Get.put(
        SeparacaoController(
          ExpedicaoCarrinhoPercursoEstagioConsultaModel.fromJson(etapa),
        ),
      );
      await tester.pumpAndSettle();
      final grade = Get.find<SeparacaoCarrinhoGridController>();
      expect(grade.itens, hasLength(1));
      final tarefa = controller.onRecuperarItens();
      await controller.onRecuperarItens();
      await tester.pumpAndSettle();
      expect(find.text('Da separação 9 para a separação 10'), findsOneWidget);
      expect(find.text('Recuperar parcialmente').hitTestable(), findsOneWidget);
      expect(gravado, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.f12);
      await tester.pump();
      await revisao.conferir(tester, socket, interno: true);
      var terminou = false;
      tarefa.then((_) {
        terminou = true;
      });
      for (var i = 0; i < 180 && !terminou; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(terminou, isTrue);
      await tester.pumpAndSettle();
      expect(grade.itens, hasLength(2));
      expect(tela.recargas, 1);
      expect(revisao.revisada, isTrue);
      expect(socket.sent.where((e) => e.containsKey('Mutation')), hasLength(6));
      final m = socket.sent
          .where((e) => e.containsKey('Mutation'))
          .first['Mutation']
          .single;
      expect(m['CodSepararEstoqueOrigem'], 9);
      expect(m['CodCarrinhoPercurso'], 100);
      expect(m['ItemCarrinhoPercurso'], '00001');
      expect(m['ItemCarrinhoPercursoOrigem'], '00002');
      Get.delete<SeparacaoController>();
    },
  );
}
