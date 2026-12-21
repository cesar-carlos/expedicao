import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/app/app_event_state.dart';
import 'package:app_expedicao/src/model/expedicao_conferir_consulta_model.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/pages/conferir/conferir_controller.dart';
import 'package:app_expedicao/src/pages/conferir_carrinhos/conferir_carrinhos_controller.dart';
import 'package:app_expedicao/src/pages/conferido_carrinhos/conferido_carrinhos_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../app/app_socket_recovery_test.dart' show MemorySocket;

class _Pendentes extends GetxController implements ConferirCarrinhosController {
  String? ultimaSituacao;
  @override
  void aplicarSituacao(String situacao) => ultimaSituacao = situacao;
  @override
  void replaceCarrinhos(List<dynamic> models) {}
  @override
  Future<void> onInit() async {
    super.onInit();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Conferidos extends GetxController
    implements ConferidoCarrinhosController {
  @override
  bool get processando => false;
  int leituras = 0;
  @override
  Future<void> reloadFromServer() async {
    leituras++;
  }

  @override
  Future<void> onInit() async {
    super.onInit();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  tearDown(() => Get.reset());
  testWidgets(
    'F12 duplo abre uma confirmação, Esc desiste e fechamento remoto atualiza as grades',
    (tester) async {
      Get.testMode = true;
      final socket = MemorySocket();
      final config = AppSocketConfig(socketFactory: (_, _) => socket)
        ..initSocket();
      Get.put(config);
      socket.onconnect('sessao', null);
      Get.put(AppEventState());
      Get.put(
        ProcessoExecutavelModel.empty()
          ..codUsuario = 7
          ..codEmpresa = 1
          ..codOrigem = 71
          ..origem = 'CO',
      );
      final documento = {
        'CodEmpresa': 1,
        'CodConferir': 71,
        'CodOrigem': 2,
        'Origem': 'SE',
        'CodCarrinhoPercurso': 10,
        'Situacao': 'EM CONFERENCIA',
        'DataLancamento': '2026-11-13',
        'HoraLancamento': '09:00:00',
        'TipoEntidade': 'C',
        'CodEntidade': 1,
        'NomeEntidade': 'Cliente',
        'CodPrioridade': 1,
        'NomePrioridade': 'Normal',
      };
      Get.put(ExpedicaoConferirConsultaModel.fromJson(documento));
      final pendentes = _Pendentes();
      final conferidos = _Conferidos();
      Get.put<ConferirCarrinhosController>(pendentes);
      Get.put<ConferidoCarrinhosController>(conferidos);
      var totalItens = 1;
      socket.respond = (body) {
        final event = (socket.sent.last['event'] as String).split(' ').last;
        if (event == 'conferencia.pausa.consulta') {
          socket.reply(body, {
            'Session': body['Session'],
            'Data': [
              {
                'CodEmpresa': 1,
                'CodConferir': 71,
                'Situacao': documento['Situacao'],
                'VersaoPausa': 'F' * 64,
              },
            ],
          });
          return;
        }
        final data = switch (event) {
          'conferir.consulta' => [documento],
          'carrinho.percurso.select' => [
            if ((body['Where'] as List).any((e) => e['value'] == 'SE'))
              {
                'CodEmpresa': 1,
                'CodCarrinhoPercurso': 10,
                'Origem': 'SE',
                'CodOrigem': 2,
                'Situacao': documento['Situacao'],
                'DataInicio': '2026-11-13',
                'HoraInicio': '09:00:00',
              },
          ],
          'conferir.item.select' => [
            for (var i = 1; i <= totalItens; i++)
              {
                'CodEmpresa': 1,
                'CodConferir': 71,
                'Item': i.toString().padLeft(5, '0'),
                'CodCarrinhoPercurso': 10,
                'ItemCarrinhoPercurso': '00002',
                'CodProduto': 41 + i,
                'CodUnidadeMedida': 'UN',
                'Quantidade': '3',
                'QuantidadeConferida': '3',
              },
          ],
          'carrinho.conferir.consulta' ||
          'carrinho.percurso.estagio.consulta' ||
          'carrinho.percurso.estagio.select' ||
          'conferencia.item.select' ||
          'carrinho.percurso.agrupamento.select' => [],
          _ => throw StateError(event),
        };
        socket.reply(body, {'Data': data});
      };
      await tester.pumpWidget(
        GetMaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Scaffold(body: Text('Conferência')),
        ),
      );
      final controller = Get.put(ConferirController());
      await tester.pumpAndSettle();
      expect(conferidos.leituras, 1);
      for (final (sessao, empresa, doc) in [
        ('sessao', 1, 71),
        ('remota', 2, 71),
        ('remota', 1, 72),
        ('remota', 1, 71),
      ]) {
        socket.emitEvent([
          'conferencia.item.registrar.listen',
          {
            'Session': sessao,
            'Mutation': [
              {
                'CodEmpresa': empresa,
                'CodConferir': doc,
                'CodCarrinhoPercurso': 10,
                'CodCarrinho': 8,
                'CodUsuario': 3,
                'ItemCarrinhoPercurso': '00001',
                'Acao': 'BIPAR',
                'Operacao': '02e0fb08-69b7-4886-a08a-4ff5f52edac3',
                'Aplicada': true,
              },
            ],
          },
        ]);
        await tester.pumpAndSettle();
      }
      expect(conferidos.leituras, 2);
      final primeira = controller.btnFinalizarConferencia();
      await controller.btnFinalizarConferencia();
      await tester.pumpAndSettle();
      expect(find.text('Finalizar a conferência 71?'), findsOneWidget);
      expect(
        find.text(
          '1 item conferido\nOs carrinhos não poderão ser alterados.\n'
          'Percurso 10 · Separação 2',
        ),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await primeira;
      totalItens = 2;
      final segunda = controller.btnFinalizarConferencia();
      await tester.pumpAndSettle();
      expect(
        find.text(
          '2 itens conferidos\nOs carrinhos não poderão ser alterados.\n'
          'Percurso 10 · Separação 2',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('0 - Não'));
      await tester.pumpAndSettle();
      await segunda;
      totalItens = 1;
      expect(find.byType(Dialog), findsNothing);
      expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
      for (final pausa in ['PAUSADA', 'EM PAUSA']) {
        documento['Situacao'] = pausa;
        final tentativa = controller.btnFinalizarConferencia();
        await tester.pumpAndSettle();
        expect(
          find.text('Retomar e finalizar a conferência 71?'),
          findsOneWidget,
        );
        await tester.tap(find.text('0 - Não'));
        await tester.pumpAndSettle();
        await tentativa;
        expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
      }
      final antesDoF4 = conferidos.leituras;
      socket.emitEvent([
        'conferencia.carrinho.abrir.listen',
        {
          'Session': 'sessao',
          'Mutation': [
            {
              'CodEmpresa': 1,
              'CodConferir': 71,
              'CodUsuario': 7,
              'CodCarrinho': 8,
              'CodCarrinhoPercurso': 10,
              'Operacao': '02e0fb08-69b7-4886-a08a-4ff5f52edac3',
              'Situacao': 'CONFERINDO',
              'ItemCarrinhoPercurso': '00001',
            },
          ],
        },
      ]);
      await tester.pumpAndSettle();
      expect(conferidos.leituras, antesDoF4 + 1);
      final antesDoAviso = conferidos.leituras;
      documento['Situacao'] = 'CONFERIDO';
      void avisar(String sessao) => socket.emitEvent([
        'conferencia.finalizar.listen',
        {
          'Session': sessao,
          'Mutation': [
            {
              'CodEmpresa': 1,
              'CodConferir': 71,
              'CodCarrinhoPercurso': 10,
              'CodSepararEstoque': 2,
              'CodUsuario': 3,
              'Operacao': '02e0fb08-69b7-4886-a08a-4ff5f52edac3',
              'Situacao': 'CONFERIDO',
            },
          ],
        },
      ]);
      await tester.pumpAndSettle();
      config.recovery.mutationUncertain();
      avisar('sessao');
      await tester.pumpAndSettle();
      expect(pendentes.ultimaSituacao, 'CONFERIDO');
      expect(conferidos.leituras, antesDoAviso + 1);
      avisar('sessao');
      await tester.pumpAndSettle();
      expect(conferidos.leituras, antesDoAviso + 1);
      avisar('remota');
      await tester.pumpAndSettle();
      expect(conferidos.leituras, antesDoAviso + 2);
      socket.emitEvent([
        'conferir.update.listen',
        {
          'Session': 'remota',
          'Mutation': [
            {'CodEmpresa': 1, 'CodConferir': 71, 'Situacao': 'EM ANDAMENTO'},
          ],
        },
      ]);
      await tester.pumpAndSettle();
      expect(controller.expedicaoSituacaoModel, 'CONFERIDO');
      expect(tester.takeException(), isNull);
    },
  );
}
