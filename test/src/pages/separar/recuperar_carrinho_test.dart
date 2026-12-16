import 'package:app_expedicao/src/app/app_event_state.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_consulta_model.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/pages/separar/grid/separar_grid_controller.dart';
import 'package:app_expedicao/src/pages/separar/separar_controller.dart';
import 'package:app_expedicao/src/pages/separarado_carrinhos/separarado_carrinhos_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_socket_recovery_test.dart' show MemorySocket;

class _Itens extends GetxController implements SepararGridController {
  int recargas = 0;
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

void main() {
  tearDown(() => Get.reset());

  testWidgets(
    'F11 em AGUARDANDO permite desistir, inicia uma vez e abre o destino confirmado',
    (tester) async {
      Get.testMode = true;
      final socket = MemorySocket();
      final config = AppSocketConfig(socketFactory: (_, _) => socket)
        ..initSocket();
      Get.put(config);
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
      socket.respond = (body) {
        final event = (socket.sent.last['event'] as String).split(' ').last;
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
                'CodCarrinhoPercursoOrigem': 30,
                'ItemCarrinhoPercursoOrigem': '00009',
                'Operacao': m['Operacao'],
                'Situacao': 'SEPARANDO',
                'ItensRecuperados': 1,
              },
            ],
          };
          socket.emitEvent(['separacao.carrinho.recuperar.listen', resposta]);
          socket.reply(body, resposta);
          return;
        }
        final data = switch (event) {
          'separar.consulta' || 'separar.select' => [doc],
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
      final controller = Get.put(SepararController());
      await tester.pumpAndSettle();
      expect(controller.iniciada, isFalse);
      expect(itens.recargas, 1);
      final desistir = controller.recuperarCarrinho();
      await controller.recuperarCarrinho();
      await tester.pumpAndSettle();
      expect(find.text('Recuperar'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await desistir;
      expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
      final recuperar = controller.recuperarCarrinho();
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '4');
      await tester.tap(find.text('Recuperar'));
      await tester.tap(find.text('Recuperar'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      await recuperar;
      final pedido = socket.sent.where((e) => e.containsKey('Mutation')).single;
      expect(
        pedido['Mutation'].single.containsKey('CodCarrinhoPercurso'),
        isFalse,
      );
      expect(controller.iniciada, isTrue);
      expect(controller.expedicaoSituacaoModel, 'SEPARANDO');
      expect(documento.situacao, 'SEPARANDO');
      expect(itens.recargas, 2);
      expect(carrinhos.recargas, 1);
      expect(carrinhos.edicoes.single.codCarrinhoPercurso, 31);
      expect(carrinhos.edicoes.single.item, '00001');
    },
  );
}
