import 'dart:convert';

import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/app/app_event_state.dart';
import 'package:app_expedicao/src/model/expedicao_separar_consulta_model.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/pages/separar/separar_controller.dart';
import 'package:app_expedicao/src/pages/separar/grid/separar_grid_controller.dart';
import 'package:app_expedicao/src/pages/separarado_carrinhos/separarado_carrinhos_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../app/app_socket_recovery_test.dart' show MemorySocket;

class _Pendentes extends GetxController implements SepararGridController {
  @override
  void removeAllGrid() {}
  @override
  void addAllGrid(List<dynamic> itens) {}
  @override
  void addAllUnidade(List<dynamic> itens) {}
  @override
  Future<void> onInit() async {
    super.onInit();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Separados extends GetxController implements SeparadoCarrinhosController {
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

void cenario({required bool semAviso, bool cancelamentoERP = false}) {
  tearDown(() => Get.reset());
  testWidgets(
    cancelamentoERP
        ? "Cancelamento do documento pelo ERP (sem aviso $semAviso)"
        : semAviso
        ? 'nova sessão relê documento ativo e exige recibo mesmo sem aviso de fechamento'
        : 'F12 duplo abre uma confirmação, Esc desiste e fechamento remoto atualiza as grades',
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
          ..origem = 'SE',
      );
      final documento = {
        'CodEmpresa': 1,
        'CodSepararEstoque': 71,
        'CodOrigem': 2,
        'Origem': 'OB',
        'NomeTipoOperacaoExpedicao': 'Teste',
        'CodTipoOperacaoExpedicao': 1,
        'CodCarrinhoPercurso': 10,
        'Situacao': 'SEPARANDO',
        'DataEmissao': '2026-11-13',
        'HoraEmissao': '09:00:00',
        'TipoEntidade': 'C',
        'CodEntidade': 1,
        'NomeEntidade': 'Cliente',
        'CodPrioridade': 1,
        'NomePrioridade': 'Normal',
      };
      Get.put(ExpedicaoSepararConsultaModel.fromJson(documento));
      final pendentes = _Pendentes();
      final separados = _Separados();
      Get.put<SepararGridController>(pendentes);
      Get.put<SeparadoCarrinhosController>(separados);
      final recibo = {
        'CodEmpresa': 1,
        'CodSepararEstoque': 71,
        'CodCarrinhoPercurso': 10,
        'CodUsuario': 3,
        'Operacao': '02e0fb08-69b7-4886-a08a-4ff5f52edac3',
        'Situacao': 'SEPARADO',
      };
      var consultas = 0;
      var comFalta = false;
      socket.respond = (body) {
        final event = (socket.sent.last['event'] as String).split(' ').last;
        if (event == 'separacao.finalizar.recibo') {
          consultas++;
          socket.reply(body, {
            'Session': body['Session'],
            'Data': consultas == 1 ? [] : [recibo],
          });
          return;
        }
        final data = switch (event) {
          'separacao.carrinho.recuperar.bloqueios' => [
            {
              'CodEmpresa': documento['CodEmpresa'],
              'CodSepararEstoque': documento['CodSepararEstoque'],
              'FechamentoBloqueado': false,
              'CarrinhosBloqueados': <int>[],
            },
          ],
          'separacao.cancelamento.consulta' => [
            {
              'CodEmpresa': documento['CodEmpresa'],
              'CodSepararEstoque': documento['CodSepararEstoque'],
              'Situacao': documento['Situacao'],
              'Bloqueado': false,
              'SegundosRestantes': 0,
            },
          ],
          'separar.consulta' => [documento],
          'carrinho.percurso.select' => [
            {
              'CodEmpresa': 1,
              'CodCarrinhoPercurso': 10,
              'Origem': 'SE',
              'CodOrigem': 71,
              'Situacao': documento['Situacao'] == 'SEPARANDO'
                  ? 'EM SEPARACAO'
                  : 'SEPARADO',
              'DataInicio': '2026-12-15',
              'HoraInicio': '10:00:00',
            },
          ],
          'separar.item.consulta' => [
            {
              ...documento,
              'Item': '00001',
              'CodProduto': 42,
              'NomeProduto': 'Teste',
              'Ativo': 'S',
              'CodTipoProduto': 'P',
              'CodUnidadeMedida': 'UN',
              'NomeUnidadeMedida': 'Unidade',
              'CodGrupoProduto': 1,
              'NomeGrupoProduto': 'Grupo',
              'CodLocalArmazenagem': 1,
              'NomeLocaArmazenagem': 'Loja',
              'Quantidade': comFalta ? '3' : '1',
              'QuantidadeInterna': comFalta ? '3' : '1',
              'QuantidadeExterna': '0',
              'QuantidadeSeparacao': '1',
              'QuantidadeFaltaEstoque': comFalta ? '2' : '0',
            },
          ],
          'separar.item.unidade.medida.consulta' ||
          'carrinho.percurso.estagio.consulta' ||
          'separacao.item.select' => [],
          'carrinho.percurso.estagio.select' => [
            {
              'CodEmpresa': 1,
              'CodCarrinhoPercurso': 10,
              'CodOrigem': 71,
              'Origem': 'SE',
              'Item': '00001',
              'CodCarrinho': 8,
              'CodPercursoEstagio': 1,
              'DataInicio': '2026-12-15',
              'HoraInicio': '09:00:00',
              'CodUsuarioInicio': 7,
              'NomeUsuarioInicio': 'Teste',
              'Situacao': 'SEPARADO',
            },
          ],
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
          'separacao.item.consulta' => [
            {
              'CodEmpresa': 1,
              'CodSepararEstoque': 71,
              'CodCarrinhoPercurso': 10,
              'CodCarrinho': 8,
              'ItemCarrinhoPercurso': '00001',
              'Item': '00001',
              'CodProduto': 42,
              'CodUnidadeMedida': 'UN',
              'Quantidade': '1',
              'Situacao': 'FN',
            },
            if (comFalta)
              {
                'CodEmpresa': 1,
                'CodSepararEstoque': 71,
                'CodCarrinhoPercurso': 10,
                'CodCarrinho': 8,
                'ItemCarrinhoPercurso': '00001',
                'Item': '00002',
                'CodProduto': 42,
                'CodUnidadeMedida': 'UN',
                'Quantidade': '2',
                'Situacao': 'QE',
              },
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
      final controller = Get.put(SepararController());
      await tester.pumpAndSettle();
      expect(separados.leituras, 0);
      if (cancelamentoERP) {
        void aviso(int empresa, int codigo, String estado) => socket.emitEvent([
          'separar.update.listen',
          '{"Data":[{"CodEmpresa":$empresa,"CodSepararEstoque":$codigo,"Situacao":"$estado"}]}',
        ]);
        socket.emitEvent([
          'separacao.cancelamento.listen',
          jsonEncode({
            'Data': [
              {
                'CodEmpresa': 1,
                'CodSepararEstoque': 71,
                'Situacao': 'SEPARANDO',
                'Bloqueado': true,
                'SegundosRestantes': 10,
              },
            ],
          }),
        ]);
        expect(controller.temporario, isTrue);
        expect(controller.podeEditarObservacao, isFalse);
        expect(controller.expedicaoSituacaoDisplay, contains('ERP'));
        await controller.onAdicionarCarrinho();
        await controller.btnFinalizarSeparacao();
        await controller.recuperarCarrinho();
        await tester.pump(const Duration(seconds: 10));
        expect(controller.temporario, isFalse);
        aviso(2, 71, 'CANCELADA');
        aviso(1, 72, 'CANCELADA');
        expect(controller.cancelada, isFalse);
        expect(controller.podeEditarObservacao, isTrue);
        documento['Situacao'] = 'EM PAUSA';
        socket.emitEvent([
          'separacao.cancelamento.listen',
          '{"Data":[{"CodEmpresa":1,"CodSepararEstoque":71,"Situacao":"SEPARANDO","Bloqueado":false,"SegundosRestantes":0}]}',
        ]);
        await tester.pumpAndSettle();
        expect(controller.temporario, isFalse);
        expect(controller.bloqueada, isTrue);
        expect(controller.podeEditarObservacao, isFalse);
        expect(
          controller.expedicaoSituacaoDisplay,
          contains('Apenas consulta'),
        );
        aviso(1, 71, 'SEPARANDO');
        expect(Get.find<ExpedicaoSepararConsultaModel>().situacao, 'EM PAUSA');
        await controller.onAdicionarCarrinho();
        await controller.btnReabrirCarrinho();
        await controller.btnSalvarCarrinho();
        await controller.btnExcluirCarrinho();
        await controller.recuperarCarrinho();
        await controller.btnFinalizarSeparacao();
        expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
        documento['Situacao'] = 'SEPARANDO';
        controller.tentarNovamente!();
        await tester.pumpAndSettle();
        expect(controller.bloqueada, isFalse);
        expect(controller.expedicaoSituacaoModel, 'SEPARANDO');
        socket.emitEvent([
          'separacao.carrinho.cancelar.listen',
          {
            'Session': 'outro',
            'Mutation': [
              {
                'CodEmpresa': 1,
                'CodSepararEstoque': 71,
                'Situacao': 'CANCELADA',
                'CodCarrinho': 8,
                'CodCarrinhoPercurso': 10,
                'ItemCarrinhoPercurso': '00001',
              },
            ],
          },
        ]);
        await tester.pumpAndSettle();
        expect(controller.cancelada, isFalse);
        expect(controller.expedicaoSituacaoModel, 'SEPARANDO');
        expect(separados.leituras, 1);
        final antes = socket.sent.length;
        documento['Situacao'] = 'CANCELADA';
        if (semAviso) {
          socket.onconnect('outra-sessao', null);
        } else {
          aviso(1, 71, 'CANCELADA');
          expect(controller.cancelada, isTrue);
        }
        await tester.pumpAndSettle();
        expect(controller.cancelada, isTrue);
        expect(
          controller.expedicaoSituacaoDisplay,
          contains('Apenas consulta'),
        );
        expect(controller.podeEditarObservacao, isFalse);
        expect(controller.iniciada, isFalse);
        expect(Get.find<ExpedicaoSepararConsultaModel>().situacao, 'CANCELADA');
        expect(config.recovery.needsRefresh, isFalse);
        expect(separados.leituras, 2);
        expect(consultas, 0);
        final canais = socket.sent
            .skip(antes)
            .map((m) => (m['event'] as String).split(' ').last);
        expect(canais, contains('separar.item.consulta'));
        expect(canais, isNot(contains('carrinho.percurso.select')));
        aviso(1, 71, 'SEPARANDO');
        aviso(1, 71, 'SEPARADO');
        aviso(1, 71, 'CANCELADA');
        await controller.btnFinalizarSeparacao();
        await controller.recuperarCarrinho();
        await tester.pumpAndSettle();
        expect(controller.expedicaoSituacaoModel, 'CANCELADA');
        expect(separados.leituras, 2);
        expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
        expect(tester.takeException(), isNull);
        return;
      }
      final primeira = controller.btnFinalizarSeparacao();
      await controller.btnFinalizarSeparacao();
      await tester.pumpAndSettle();
      expect(find.text('Finalizar a separação 71?'), findsOneWidget);
      expect(
        find.text(
          '1 registro de separação\nNenhuma falta de estoque\n'
          'Os carrinhos não poderão ser alterados.\nPercurso 10',
        ),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await primeira;
      final vencida = controller.btnFinalizarSeparacao();
      await tester.pumpAndSettle();
      socket.emitEvent([
        'separacao.cancelamento.listen',
        jsonEncode({
          'Data': [
            {
              'CodEmpresa': 1,
              'CodSepararEstoque': 71,
              'Situacao': 'SEPARANDO',
              'Bloqueado': true,
              'SegundosRestantes': 10,
            },
          ],
        }),
      ]);
      await tester.pump(const Duration(seconds: 10));
      expect(controller.bloqueada, isFalse);
      await tester.tap(find.text('1 - Sim'));
      await tester.pumpAndSettle();
      await vencida;
      expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
      comFalta = true;
      final segunda = controller.btnFinalizarSeparacao();
      await tester.pumpAndSettle();
      expect(
        find.text(
          '1 registro de separação\n1 falta de estoque\n'
          'Os carrinhos não poderão ser alterados.\nPercurso 10',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('0 - Não'));
      await tester.pumpAndSettle();
      await segunda;
      comFalta = false;
      expect(find.byType(Dialog), findsNothing);
      expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
      documento['Situacao'] = 'SEPARADO';
      void avisar(String sessao) => socket.emitEvent([
        'separacao.finalizar.listen',
        {
          'Session': sessao,
          'Mutation': [recibo],
        },
      ]);
      await tester.pumpAndSettle();
      if (semAviso) {
        // Nova sessão mesmo sem callback de desconexão ou listen.
        socket.onconnect('outra-sessao', null);
      } else {
        config.recovery.mutationUncertain();
        avisar('sessao');
      }
      await tester.pumpAndSettle();
      expect(controller.expedicaoSituacaoModel, 'SEPARADO');
      expect(separados.leituras, 1);
      expect(config.recovery.needsRefresh, isTrue);
      await config.recovery.refresh();
      expect(consultas, 2);
      expect(config.recovery.needsRefresh, isFalse);
      avisar(config.sessionId!);
      await tester.pumpAndSettle();
      expect(separados.leituras, 2);
      avisar('remota');
      await tester.pumpAndSettle();
      expect(separados.leituras, 3);
      expect(consultas, 2);
      expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
      socket.emitEvent([
        'separar.update.listen',
        {
          'Session': 'remota',
          'Mutation': [
            {'CodEmpresa': 1, 'CodSepararEstoque': 71, 'Situacao': 'SEPARANDO'},
          ],
        },
      ]);
      await tester.pumpAndSettle();
      expect(controller.expedicaoSituacaoModel, 'SEPARADO');
      expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}

void main() => cenario(semAviso: false);
