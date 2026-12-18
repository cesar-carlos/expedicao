import 'package:flutter/widgets.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_consulta_model.dart';
import 'package:app_expedicao/src/pages/separacao/grid_separacao/separacao_carrinho_grid_controller.dart';
import 'package:app_expedicao/src/pages/separacao/separacao_controller.dart';
import 'package:app_expedicao/src/pages/separar/grid/separar_grid_controller.dart';
import 'package:app_expedicao/src/pages/separarado_carrinhos/separarado_carrinhos_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../app/app_socket_recovery_test.dart' show MemorySocket;
import '../../app/two_collectors_recovery_test.dart' show ServerFixture;

// A lista de carrinhos da tela anterior não participa da leitura dos itens.
class _ListaCarrinhos extends GetxController
    implements SeparadoCarrinhosController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'reconexão mantém gravações bloqueadas até atualizar a grade e revisar',
    (tester) async {
      Get.testMode = true;
      addTearDown(() => Get.reset());
      final socket = MemorySocket();
      final config = AppSocketConfig(socketFactory: (_, _) => socket);
      config.initSocket();
      Get.put(config);
      socket.onconnect('inicial', null);
      Get.put(
        ProcessoExecutavelModel.empty().copyWith(
          codEmpresa: 1,
          codOrigem: 10,
          origem: 'SE',
          codUsuario: 1,
        ),
      );
      Get.put(SepararGridController());
      Get.put<SeparadoCarrinhosController>(_ListaCarrinhos());
      final servidor = ServerFixture('separacao.item');
      final etapa = {
        ...servidor.makeRow(1, 1, 'inicial'),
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
      var estado = 'SEPARANDO';
      var quantidade = 1;
      var falha = false;
      int? documento = 10;
      socket.respond = (body) {
        final canal = (socket.sent.last['event'] as String).split(' ').last;
        if (canal == 'separacao.item.consulta' && falha) {
          socket.reply(body, {
            'Error': ['Consulta de itens indisponível.'],
          });
          return;
        }
        final rows = switch (canal) {
          'carrinho.percurso.estagio.select' => [etapa],
          'separar.consulta' => [
            if (documento != null)
              {
                ...etapa,
                'CodSepararEstoque': documento,
                'Situacao': estado,
                'Origem': 'CP',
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
            servidor.makeRow(1, quantidade, 'inicial'),
          ],
          _ => throw StateError(canal),
        };
        if (canal == 'separar.consulta' &&
            !Get.isRegistered<ExpedicaoSepararConsultaModel>()) {
          Get.put(ExpedicaoSepararConsultaModel.fromJson(rows.single));
        }
        socket.reply(body, {'Data': rows});
      };
      Get.put(
        SeparacaoController(
          ExpedicaoCarrinhoPercursoEstagioConsultaModel.fromJson(etapa),
        ),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      final grade = Get.find<SeparacaoCarrinhoGridController>();
      expect(grade.itens.single.quantidade, 1);
      socket.onclose('transport close');
      falha = true;
      quantidade = 3;
      socket.onconnect('nova', null);
      final recovery = config.recovery;
      await expectLater(recovery.refresh(), throwsA(isA<AppError>()));
      expect(recovery.needsRefresh, isTrue);
      expect(grade.itens.single.quantidade, 1);
      var gravacoes = 0;
      Future<void> gravar() => config.mutationOperation.run(() async {
        gravacoes++;
      });
      await expectLater(gravar(), throwsA(isA<AppError>()));
      falha = false;
      for (final codigo in [null, 11]) {
        documento = codigo;
        await expectLater(gravar(), throwsA(isA<AppError>()));
        expect(recovery.needsRefresh, isTrue);
        expect(grade.itens.single.quantidade, 1);
      }
      documento = 10;
      await expectLater(gravar(), throwsA(isA<AppError>()));
      expect(grade.itens.single.quantidade, 3);
      expect(gravacoes, 0);
      expect(recovery.blocksMutation, isFalse);
      await gravar();
      expect(gravacoes, 1);
      final controller = Get.find<SeparacaoController>();
      expect(controller.viewMode, isFalse);
      final doc = Get.find<ExpedicaoSepararConsultaModel>();
      final antes = socket.sent.length;
      for (final situacao in [
        'EM PAUSA',
        'SEPARADO',
        'SEPARADO PARCIAL',
        'PENDENCIA ESTOQUE',
        'CONFERIDO',
        'AGUARDANDO',
      ]) {
        doc.situacao = situacao;
        expect(controller.viewMode, isTrue);
        expect(controller.podeRegistrarFalta, isFalse);
        expect(controller.canReopenCarrinho, isFalse);
        await controller.onSubmittedScan('12');
        await controller.onSubmittedQuantity('1');
      }
      expect(socket.sent.length, antes);
      doc.situacao = 'SEPARANDO';
      controller.scanController.text = '12';
      final scan = controller.onSubmittedScan('12');
      estado = 'CANCELADA';
      quantidade = 4;
      socket.emitEvent([
        'separar.update.listen',
        '{"Data":[{"CodEmpresa":1,"CodSepararEstoque":10,"Situacao":"CANCELADA"}]}',
      ]);
      expect(controller.viewMode, isTrue);
      await scan;
      await tester.pumpAndSettle();
      expect(controller.scanController.text, isEmpty);
      expect(controller.displaySituacao, contains('Separação cancelada'));
      expect(grade.itens.single.quantidade, 4);
      expect(controller.podeRegistrarFalta, isFalse);
      expect(controller.canReopenCarrinho, isFalse);
      socket.emitEvent([
        'carrinho.percurso.estagio.update.listen',
        {
          'Mutation': [etapa],
        },
      ]);
      await controller.onSubmittedQuantity('1');
      expect(controller.viewMode, isTrue);
      expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
      expect(tester.takeException(), isNull);
      Get.delete<SeparacaoController>();
    },
  );
}
