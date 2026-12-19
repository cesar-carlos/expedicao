import 'package:material_ui/material_ui.dart';
import 'package:app_expedicao/src/pages/separar/grid/separar_grid.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/pages/separar/grid/separar_grid_controller.dart';

import 'package:app_expedicao/src/model/expedicao_separar_item_consulta_model.dart';

ExpedicaoSepararItemConsultaModel _linha({
  double qtd = 10,
  double sep = 0,
  double falta = 0,
}) {
  return ExpedicaoSepararItemConsultaModel(
    codEmpresa: 1,
    codSepararEstoque: 1,
    item: '00001',
    origem: 'PED',
    codOrigem: 1,
    codProduto: 41946,
    nomeProduto: 'CABO',
    ativo: 'S',
    codTipoProduto: 'PA',
    codUnidadeMedida: 'UN',
    nomeUnidadeMedida: 'Unidade',
    codGrupoProduto: 1,
    nomeGrupoProduto: 'Grupo',
    codLocalArmazenagem: 1,
    nomeLocaArmazenagem: 'Local',
    quantidade: qtd,
    quantidadeInterna: qtd,
    quantidadeExterna: 0,
    quantidadeSeparacao: sep,
    quantidadeFaltaEstoque: falta,
  );
}

void main() {
  for (final carrinho in [false, true]) {
    testWidgets(
      'grade exibe somente a falta registrada por item (carrinho $carrinho)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1230, 500));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        addTearDown(() => Get.reset());
        Get.put(ProcessoExecutavelModel.empty());
        final grid = Get.put(SepararGridController());
        final linha = _linha(sep: 7, falta: 3);
        grid.addAllGrid([linha, _linha(sep: 2).copyWith(item: '00002')]);
        await tester.pumpWidget(
          GetMaterialApp(
            home: Scaffold(body: SepararGrid(forSeparacao: carrinho)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Qtd. Interna').hitTestable(), findsNothing);
        expect(find.text('Qtd. Externa').hitTestable(), findsNothing);
        expect(find.text('Qtd. Expedição').hitTestable(), findsOneWidget);
        final titulo = find.text('Qtd. Falta Estoque').hitTestable();
        expect(titulo, findsOneWidget);
        expect(tester.getSize(titulo).height, lessThanOrEqualTo(40));
        expect(find.text('Qtd. Separada').hitTestable(), findsOneWidget);
        expect(find.text('7.0'), findsOneWidget);
        final falta = tester.widget<Text>(find.text('3.0'));
        expect(falta.style?.fontWeight, FontWeight.bold);
        expect(falta.style?.color, Colors.red.shade900);
        expect(
          tester.widget<Text>(find.text('0.0').hitTestable()).style?.color,
          Colors.black,
        );
        grid.updateGrid(linha.copyWith(quantidadeFaltaEstoque: 1.5));
        await tester.pumpAndSettle();
        expect(find.text('3.0'), findsNothing);
        expect(find.text('1.5'), findsOneWidget);
        grid.updateGrid(linha.copyWith(quantidadeFaltaEstoque: 0.0001));
        await tester.pumpAndSettle();
        expect(find.text('0.0001'), findsOneWidget);
      },
    );
  }
}
