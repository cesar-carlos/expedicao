import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_event_state.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_correcao_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_correcao_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_registro_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_item_consulta_model.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/pages/common/widget/scan_widget.dart';
import 'package:app_expedicao/src/pages/common/widget/quantity_widget.dart';
import 'package:app_expedicao/src/pages/separar/falta_estoque/falta_estoque_dialog_controller.dart';
import 'package:app_expedicao/src/pages/separar/falta_estoque/falta_estoque_dialog_view.dart';
import 'package:app_expedicao/src/pages/separar/grid/separar_grid_controller.dart';
import 'package:app_expedicao/src/repository/expedicao_separacao_falta/separacao_falta_repository.dart';
import 'package:app_expedicao/src/service/separacao_falta_estoque_service.dart';

class _SocketSemMigracao extends AppSocketConfig {
  final resposta = Completer<void>();
  final eventos = <String>[];

  @override
  bool get startSocketOnInit => false;

  @override
  Future<List<T>> queryMapped<T>({
    required String eventSuffix,
    required QueryBuilder queryBuilder,
    required T Function(Map<String, dynamic>) fromJson,
  }) async {
    eventos.add(eventSuffix);
    await resposta.future;
    return [];
  }
}

class _FakeRepo extends SeparacaoFaltaRepository {
  _FakeRepo() : super(socket: null);

  Completer<ExpedicaoSeparacaoFaltaContextoModel>? atraso;
  Object? erroConsultar;
  Object? erroCorrecao = AppError('[NOT_FOUND] Falta de estoque indisponivel.');
  ExpedicaoSeparacaoFaltaCorrecaoContextoModel? contextoCorrecao;
  int consultas = 0;
  int consultasCorrecao = 0;
  int registros = 0;
  int correcoes = 0;
  ExpedicaoSeparacaoFaltaCorrecaoModel? ultimaCorrecao;

  @override
  Future<ExpedicaoSeparacaoFaltaContextoModel> consultar(
    QueryBuilder queryBuilder,
  ) async {
    consultas++;
    if (erroConsultar != null) throw erroConsultar!;
    final contexto = ExpedicaoSeparacaoFaltaContextoModel(
      codEmpresa: 1,
      codSepararEstoque: 1,
      item: '00001',
      revisao: 'a' * 64,
      codProduto: 3188,
      codUnidadeMedida: 'UN',
      local: 1,
      demanda: '10.0000',
      fisico: '7.0000',
      falta: '0.0000',
    );
    if (atraso != null) return atraso!.future;
    return contexto;
  }

  @override
  Future<ExpedicaoSeparacaoFaltaRegistroResultadoModel> registrar(
    ExpedicaoSeparacaoFaltaRegistroModel _,
  ) async {
    registros++;
    throw StateError('não deveria registrar');
  }

  @override
  Future<ExpedicaoSeparacaoFaltaCorrecaoContextoModel> consultarCorrecao(
    QueryBuilder queryBuilder,
  ) async {
    consultasCorrecao++;
    if (erroCorrecao != null) throw erroCorrecao!;
    return contextoCorrecao ?? _contextoCorrecao();
  }

  @override
  Future<ExpedicaoSeparacaoFaltaRegistroResultadoModel> corrigir(
    ExpedicaoSeparacaoFaltaCorrecaoModel comando,
  ) async {
    correcoes++;
    ultimaCorrecao = comando;
    return ExpedicaoSeparacaoFaltaRegistroResultadoModel(
      ocorrencia: comando.ocorrencia,
      codEmpresa: comando.codEmpresa,
      codSepararEstoque: comando.codSepararEstoque,
      item: comando.item,
      operacao: comando.operacao,
      falta: comando.total,
    );
  }
}

ExpedicaoSeparacaoFaltaCorrecaoContextoModel _contextoCorrecao({
  String falta = '2.0000',
  String? motivo,
  int codCarrinho = 9,
}) {
  return ExpedicaoSeparacaoFaltaCorrecaoContextoModel(
    codEmpresa: 1,
    codSepararEstoque: 1,
    item: '00001',
    revisao: 'b' * 64,
    codProduto: 3188,
    codUnidadeMedida: 'UN',
    local: 1,
    demanda: '10.0000',
    fisico: '5.0000',
    falta: falta,
    motivo: motivo,
    ocorrencia: '10000000-0000-4000-8000-000000000001',
    itemMarca: '00034',
    codCarrinho: codCarrinho,
    codCarrinhoPercurso: 294551,
    itemCarrinhoPercurso: '00003',
  );
}

ExpedicaoSepararItemConsultaModel _linha({double falta = 0}) {
  return ExpedicaoSepararItemConsultaModel(
    codEmpresa: 1,
    codSepararEstoque: 1,
    item: '00001',
    origem: 'PED',
    codOrigem: 1,
    codProduto: 3188,
    nomeProduto: 'OLEO MOTOR',
    ativo: 'S',
    codTipoProduto: 'PA',
    codUnidadeMedida: 'UN',
    nomeUnidadeMedida: 'Unidade',
    codGrupoProduto: 1,
    nomeGrupoProduto: 'Grupo',
    codLocalArmazenagem: 1,
    nomeLocaArmazenagem: 'Local',
    quantidade: 10,
    quantidadeInterna: 10,
    quantidadeExterna: 0,
    quantidadeSeparacao: 0,
    quantidadeFaltaEstoque: falta,
  );
}

KeyDownEvent _enter() {
  return const KeyDownEvent(
    physicalKey: PhysicalKeyboardKey.enter,
    logicalKey: LogicalKeyboardKey.enter,
    timeStamp: Duration.zero,
  );
}

class _Reordenado extends _FakeRepo {
  late final espera = Completer<void>();
  String? enviado;
  @override
  Future<ExpedicaoSeparacaoFaltaContextoModel> consultar(QueryBuilder q) async {
    final item = ++consultas == 1 ? '00001' : '00002';
    if (item == '00001') await espera.future;
    return ExpedicaoSeparacaoFaltaContextoModel(
      codEmpresa: 1,
      codSepararEstoque: 1,
      item: item,
      revisao: 'a' * 64,
      codProduto: item == '00001' ? 3188 : 4200,
      codUnidadeMedida: 'UN',
      local: 1,
      demanda: '10.0000',
      fisico: '7.0000',
      falta: '0.0000',
    );
  }

  @override
  Future<ExpedicaoSeparacaoFaltaRegistroResultadoModel> registrar(
    ExpedicaoSeparacaoFaltaRegistroModel cmd,
  ) async {
    enviado = cmd.item;
    return ExpedicaoSeparacaoFaltaRegistroResultadoModel(
      ocorrencia: 'x',
      codEmpresa: 1,
      codSepararEstoque: 1,
      item: cmd.item,
      operacao: cmd.operacao,
      falta: cmd.total,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group("Integridade do F9", () {
    late _Reordenado repo;
    late FaltaEstoqueDialogController c;
    setUp(() {
      Get.testMode = true;
      Get.put(ProcessoExecutavelModel.fromJson({'DataAbertura': '2026-12-07'}));
      Get.put(SepararGridController()).itens.addAll([
        _linha(),
        _linha().copyWith(item: '00002', codProduto: 4200),
      ]);
      repo = _Reordenado()..erroCorrecao = null;
      c = FaltaEstoqueDialogController(
        codUsuario: 1,
        codCarrinho: 7,
        codCarrinhoPercurso: 100,
        itemCarrinhoPercurso: '00002',
        service: SeparacaoFaltaEstoqueService(
          repository: repo,
          sessaoOperador: () => 'teste',
        ),
      );
      c.onInit();
    });
    tearDown(() {
      c.onClose();
    });
    test('resposta antiga nao pode trocar o item enviado', () async {
      c.codigoController.text = '00001';
      final anterior = c.validarCodigo();
      c.codigoController.text = '00002';
      await c.validarCodigo();
      repo.espera.complete();
      await anterior;
      c.motivoController.text = 'teste B';
      await c.confirmar();
      expect(c.linha!.item, '00002');
      expect(repo.enviado, '00002');
    });
    test('confirmar sem editar 2.1234 nao pode gerar correcao', () async {
      repo.contextoCorrecao = _contextoCorrecao(falta: '2.1234');
      c.linha = _linha(falta: 2.1234);
      await c.carregarContexto();
      expect(c.totalController.text, '2,1234');
      c.motivoController.text = 'mesma quantidade';
      await c.confirmar();
      expect(repo.ultimaCorrecao?.total, isNull);
    });
    test('envia a quarta casa quando o operador altera o total', () async {
      repo.contextoCorrecao = _contextoCorrecao(falta: '2.1234');
      c.linha = _linha(falta: 2.1234);
      await c.carregarContexto();
      c.totalController.text = '2,1235';
      c.motivoController.text = 'Nova contagem';
      await c.confirmar();
      expect(repo.ultimaCorrecao!.total, '2.1235');
    });
    test('trocar de produto descarta motivo do anterior', () async {
      c.codigoController.text = '00001';
      repo.espera.complete();
      await c.validarCodigo();
      c.motivoController.text = 'motivo A';
      c.codigoController.text = '00002';
      await c.validarCodigo();
      expect(c.motivoController.text, isEmpty);
    });

    test('motivo da correção preserva acentos e linhas', () async {
      repo.contextoCorrecao = _contextoCorrecao(motivo: 'Última caixa\nÁrea A');
      c.linha = _linha(falta: 2);
      await c.carregarContexto();
      expect(c.motivoController.text, 'Última caixa\nÁrea A');
      c.motivoController.text = 'Edição local';
      await c.carregarContextoCorrecao();
      expect(c.motivoController.text, 'Edição local');
    });
    test('ignora contexto após fechar o formulário', () async {
      final alvo = FaltaEstoqueDialogController(
        codUsuario: 1,
        codCarrinho: 7,
        codCarrinhoPercurso: 100,
        itemCarrinhoPercurso: '00002',
        service: SeparacaoFaltaEstoqueService(repository: repo),
      );
      alvo.onInit();
      alvo.linha = _linha();
      final consulta = alvo.carregarContexto();
      alvo.onClose();
      repo.espera.complete();
      await consulta;
      expect(alvo.contexto, isNull);
    });
  });
  TestWidgetsFlutterBinding.ensureInitialized();

  late FaltaEstoqueDialogController controller;

  setUp(() {
    Get.testMode = true;
    controller = FaltaEstoqueDialogController(
      codUsuario: 1,
      codCarrinho: 7,
      codCarrinhoPercurso: 100,
      itemCarrinhoPercurso: '00002',
      service: SeparacaoFaltaEstoqueService(repository: _FakeRepo()),
    );
    controller.onInit();
  });

  tearDown(() {
    controller.onClose();
    Get.reset();
    Get.testMode = false;
  });

  Future<void> pumpCampos(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Column(
            children: [
              TextField(
                controller: controller.codigoController,
                focusNode: controller.codigoFocusNode,
              ),
              TextField(
                controller: controller.totalController,
                focusNode: controller.totalFocusNode,
              ),
              TextField(
                controller: controller.motivoController,
                focusNode: controller.motivoFocusNode,
              ),
            ],
          ),
        ),
      ),
    );
  }

  test('recusa 50090 só quando a linha já tem ocorrência', () {
    expect(
      FaltaEstoqueDialogController.recusaPorOcorrenciaExistente(
        AppError('[50090] Linha já possui ocorrência.'),
      ),
      isTrue,
    );
    expect(
      FaltaEstoqueDialogController.recusaPorOcorrenciaExistente(
        AppError('[50090] Setor não autorizado para registrar falta.'),
      ),
      isFalse,
    );
  });

  for (final saida in [
    'Escape',
    'Cancelar',
    'F12',
    'Escape durante consulta',
  ]) {
    testWidgets('F9 sem migração permite retomar o leitor após $saida', (
      tester,
    ) async {
      final socket = _SocketSemMigracao();
      Get.put<AppSocketConfig>(socket);
      Get.put(AppEventState());
      Get.put(ProcessoExecutavelModel.fromJson({'DataAbertura': '2026-12-07'}));
      Get.put(SepararGridController()).itens.add(_linha(falta: 2));
      final scan = TextEditingController();
      final foco = FocusNode();
      addTearDown(scan.dispose);
      addTearDown(foco.dispose);
      String? leitura;
      bool? gravou;
      await tester.pumpWidget(
        GetMaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (carrinho) => Dialog(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ScanWidget(
                          viewMode: true,
                          scanController: scan,
                          scanFocusNode: foco,
                          onSubmittedScan: (codigo) => leitura = codigo,
                        ),
                        TextButton(
                          child: const Text('Registrar falta (F9)'),
                          onPressed: () async {
                            gravou = await FaltaEstoqueDialogView.show(
                              context: carrinho,
                              codUsuario: 1,
                              codCarrinho: 7,
                              codCarrinhoPercurso: 100,
                              itemCarrinhoPercurso: '00002',
                            );
                            if (foco.canRequestFocus) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (foco.canRequestFocus) foco.requestFocus();
                              });
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                child: const Text('Abrir carrinho'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir carrinho'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Registrar falta (F9)'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Item, produto ou código de barras'),
        '00001',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      final fecharAntes = saida == 'Escape durante consulta';
      final mensagem = saida == 'Escape'
          ? 'Correcao de quebra exige migracao V000015.'
          : 'Correcao de quebra exige migracao V000015 ou V000016 da linhagem correspondente.';
      void recusar() => socket.resposta.completeError(
        AppError.fromSocket({
          'Code': 'BUSINESS_RULE_VIOLATION',
          'Message': '[50090] $mensagem',
        }),
      );
      if (!fecharAntes) {
        recusar();
        await tester.pumpAndSettle();
        expect(find.text(mensagem), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsNothing);
      }
      if (saida == 'Cancelar') {
        await tester.tap(find.text('Cancelar'));
      } else {
        await tester.sendKeyEvent(
          saida == 'F12' ? LogicalKeyboardKey.f12 : LogicalKeyboardKey.escape,
        );
      }
      await tester.pumpAndSettle();
      if (fecharAntes) {
        recusar();
        await tester.pumpAndSettle();
      }
      expect(gravou, isFalse);
      expect(find.byType(Dialog), findsOneWidget);
      expect(socket.eventos, ['separacao.falta.correcao.contexto']);
      expect(foco.hasPrimaryFocus, isTrue);
      await tester.enterText(
        find.widgetWithText(TextField, 'Leitor código de barras'),
        '41946',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(leitura, '41946');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'modal de falta não transborda com mensagem longa em janela baixa',
    (tester) async {
      tester.view.physicalSize = const Size(800, 520);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final socket = _SocketSemMigracao();
      Get.put<AppSocketConfig>(socket);
      Get.put(AppEventState());
      Get.put(ProcessoExecutavelModel.fromJson({'DataAbertura': '2026-12-07'}));
      Get.put(SepararGridController()).itens.add(_linha(falta: 2));

      await tester.pumpWidget(
        GetMaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => FaltaEstoqueDialogView.show(
                  context: context,
                  codUsuario: 1,
                  codCarrinho: 7,
                  codCarrinhoPercurso: 100,
                  itemCarrinhoPercurso: '00002',
                ),
                child: const Text('Registrar falta (F9)'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Registrar falta (F9)'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Item, produto ou código de barras'),
        '00001',
      );
      socket.resposta.completeError(
        AppError.fromSocket({
          'Code': 'BUSINESS_RULE_VIOLATION',
          'Message':
              '[50090] Correcao de quebra exige migracao V000015. ${'Motivo detalhado. ' * 24} | dump tecnico do servidor',
        }),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Cancelar'), findsOneWidget);
      expect(find.text('  Confirmar  '), findsOneWidget);
      expect(
        find.textContaining('Correcao de quebra exige migracao'),
        findsOneWidget,
      );
      expect(find.textContaining('dump tecnico do servidor'), findsNothing);
    },
  );

  testWidgets('não consulta contexto se a linha já tem falta na grade', (
    tester,
  ) async {
    final repo = _FakeRepo()
      ..erroConsultar = AppError('[50090] Linha já possui ocorrência.');
    final alvo = FaltaEstoqueDialogController(
      codUsuario: 1,
      codCarrinho: 7,
      codCarrinhoPercurso: 100,
      itemCarrinhoPercurso: '00002',
      service: SeparacaoFaltaEstoqueService(repository: repo),
    );
    alvo.onInit();
    addTearDown(alvo.onClose);
    alvo.linha = _linha(falta: 2);

    await alvo.carregarContexto();

    expect(alvo.jaTemOcorrencia, isTrue);
    expect(alvo.modoCorrecao, isFalse);
    expect(repo.consultas, 0);
    expect(repo.consultasCorrecao, 1);
    expect(alvo.erroCarregar, isNull);
  });

  testWidgets('contexto 50090 marca ocorrência existente sem retry', (
    tester,
  ) async {
    final repo = _FakeRepo()
      ..erroConsultar = AppError('[50090] Linha já possui ocorrência.');
    final alvo = FaltaEstoqueDialogController(
      codUsuario: 1,
      codCarrinho: 7,
      codCarrinhoPercurso: 100,
      itemCarrinhoPercurso: '00002',
      service: SeparacaoFaltaEstoqueService(repository: repo),
    );
    alvo.onInit();
    addTearDown(alvo.onClose);
    alvo.linha = _linha();

    await alvo.carregarContexto();
    await alvo.carregarContexto();
    await alvo.confirmar();

    expect(alvo.jaTemOcorrencia, isTrue);
    expect(alvo.erroCarregar, isNull);
    expect(alvo.contexto, isNull);
    expect(alvo.podeEditarDados, isFalse);
    expect(alvo.modoCorrecao, isFalse);
    expect(repo.consultas, 1);
    expect(repo.consultasCorrecao, 1);
    expect(repo.registros, 0);
  });

  testWidgets('Confirmar com falta na grade fecha sem chamar o servidor', (
    tester,
  ) async {
    final repo = _FakeRepo()
      ..erroConsultar = AppError('[50090] Linha já possui ocorrência.');
    final alvo = FaltaEstoqueDialogController(
      codUsuario: 1,
      codCarrinho: 7,
      codCarrinhoPercurso: 100,
      itemCarrinhoPercurso: '00002',
      service: SeparacaoFaltaEstoqueService(repository: repo),
    );
    alvo.onInit();
    addTearDown(alvo.onClose);
    alvo.linha = _linha(falta: 2);

    await alvo.confirmar();

    expect(alvo.jaTemOcorrencia, isTrue);
    expect(alvo.modoCorrecao, isFalse);
    expect(repo.consultas, 0);
    expect(repo.consultasCorrecao, 1);
    expect(repo.registros, 0);
    expect(repo.correcoes, 0);
  });

  testWidgets(
    'Enter com ocorrência existente confirma em vez de mudar o foco',
    (tester) async {
      await pumpCampos(tester);
      controller.linha = _linha(falta: 2);

      controller.codigoFocusNode.requestFocus();
      await tester.pump();

      expect(controller.handleKeyEvent(_enter()), KeyEventResult.handled);
      await tester.pump();
      expect(controller.totalFocusNode.hasPrimaryFocus, isFalse);
      expect(controller.jaTemOcorrencia, isTrue);
    },
  );

  testWidgets('F9 sugere a última fração antes da resposta do servidor', (tester) async {
    Get.put(ProcessoExecutavelModel.fromJson({'DataAbertura': '2026-12-07'}));
    Get.put(SepararGridController()).itens.add(ExpedicaoSepararItemConsultaModel.fromJson({
      ..._linha().toJson(),
      'Quantidade': '99999999999999.9999',
      'QuantidadeSeparacao': '99999999999999.9998',
    }));
    await pumpCampos(tester);
    controller.codigoController.text = '00001';
    controller.codigoFocusNode.requestFocus();
    await tester.pump();
    controller.handleKeyEvent(_enter());
    expect(controller.totalController.text, '0,0001');
    await tester.pumpAndSettle();
    expect(controller.totalController.text, '3,000');
  });

  testWidgets('Enter no código válido foca a quantidade e seleciona o valor', (
    tester,
  ) async {
    Get.put(ProcessoExecutavelModel.fromJson({'DataAbertura': '2026-12-07'}));
    Get.put(SepararGridController()).itens.add(_linha());
    await pumpCampos(tester);
    controller.codigoController.text = '00001';
    controller.codigoFocusNode.requestFocus();
    await tester.pump();

    expect(controller.handleKeyEvent(_enter()), KeyEventResult.handled);
    await tester.pump();
    await tester.pump();

    expect(controller.itemValidado, isTrue);
    expect(controller.totalFocusNode.hasPrimaryFocus, isTrue);
    expect(
      controller.totalController.selection,
      TextSelection(
        baseOffset: 0,
        extentOffset: controller.totalController.text.length,
      ),
    );

    controller.codigoFocusNode.requestFocus();
    await tester.pump();
    expect(controller.handleKeyEvent(_enter()), KeyEventResult.handled);
    await tester.pump();
    expect(controller.totalFocusNode.hasPrimaryFocus, isTrue);
  });

  testWidgets('Enter na quantidade foca a observação', (tester) async {
    await pumpCampos(tester);
    controller.linha = _linha();

    controller.totalFocusNode.requestFocus();
    await tester.pump();
    expect(controller.totalFocusNode.hasPrimaryFocus, isTrue);

    expect(controller.handleKeyEvent(_enter()), KeyEventResult.handled);
    await tester.pump();
    expect(controller.motivoFocusNode.hasPrimaryFocus, isTrue);
  });

  testWidgets('Enter na observação dispara confirmar (handled)', (
    tester,
  ) async {
    await pumpCampos(tester);
    controller.linha = _linha();
    controller.contexto = ExpedicaoSeparacaoFaltaContextoModel(
      codEmpresa: 1,
      codSepararEstoque: 1,
      item: '00001',
      revisao: 'a' * 64,
      codProduto: 3188,
      codUnidadeMedida: 'UN',
      local: 1,
      demanda: '10.0000',
      fisico: '0.0000',
      falta: '0.0000',
    );

    controller.motivoFocusNode.requestFocus();
    await tester.pump();
    expect(controller.motivoFocusNode.hasPrimaryFocus, isTrue);

    expect(controller.handleKeyEvent(_enter()), KeyEventResult.handled);
    await tester.pump();
  });

  testWidgets('Confirmar sem observação não envia e foca o campo', (
    tester,
  ) async {
    await pumpCampos(tester);
    controller.linha = _linha();
    await controller.carregarContexto();
    controller.totalController.text = '3,000';
    controller.motivoController.text = '   ';

    await controller.confirmar();
    await tester.pump();

    expect(
      controller.motivoErro,
      'Informe a observação (1 a 1000 caracteres).',
    );
    expect(controller.motivoFocusNode.hasPrimaryFocus, isTrue);
    expect(controller.enviando, isFalse);

    controller.motivoController.text = 'Sem produto';
    await tester.pump();
    expect(controller.motivoErro, isNull);
  });

  testWidgets('correção sem observação não grava', (tester) async {
    final repo = _FakeRepo()..erroCorrecao = null;
    final alvo = FaltaEstoqueDialogController(
      codUsuario: 1,
      codCarrinho: 7,
      codCarrinhoPercurso: 100,
      itemCarrinhoPercurso: '00002',
      service: SeparacaoFaltaEstoqueService(repository: repo),
    );
    alvo.onInit();
    addTearDown(alvo.onClose);

    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: TextField(
            controller: alvo.motivoController,
            focusNode: alvo.motivoFocusNode,
          ),
        ),
      ),
    );

    alvo.linha = _linha(falta: 2);
    await alvo.carregarContexto();
    alvo.totalController.text = '5,000';
    await alvo.confirmar();
    await tester.pump();

    expect(repo.correcoes, 0);
    expect(repo.registros, 0);
    expect(alvo.motivoErro, isNotNull);
    expect(alvo.motivoFocusNode.hasPrimaryFocus, isTrue);
  });

  testWidgets('F9 mantém a entrada com excesso de casas para correção', (tester) async {
    await pumpCampos(tester);
    controller.linha = _linha();
    controller.totalController.text = '0,00001';
    await controller.carregarContexto();
    await tester.pump();
    expect(controller.totalController.text, '0,00001');
  });

  testWidgets('consulta preenche o restante mesmo com 0,000 no campo', (
    tester,
  ) async {
    await pumpCampos(tester);
    controller.linha = _linha();
    controller.totalController.text = '0,000';

    await controller.carregarContexto();
    await tester.pump();

    expect(controller.totalController.text, '3,000');
  });

  testWidgets('consulta não devolve o foco da observação para quantidade', (
    tester,
  ) async {
    final repo = _FakeRepo();
    repo.atraso = Completer<ExpedicaoSeparacaoFaltaContextoModel>();
    final atrasado = FaltaEstoqueDialogController(
      codUsuario: 1,
      codCarrinho: 7,
      codCarrinhoPercurso: 100,
      itemCarrinhoPercurso: '00002',
      service: SeparacaoFaltaEstoqueService(repository: repo),
    );
    atrasado.onInit();
    addTearDown(atrasado.onClose);

    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Column(
            children: [
              TextField(
                controller: atrasado.codigoController,
                focusNode: atrasado.codigoFocusNode,
              ),
              TextField(
                controller: atrasado.totalController,
                focusNode: atrasado.totalFocusNode,
              ),
              TextField(
                controller: atrasado.motivoController,
                focusNode: atrasado.motivoFocusNode,
              ),
            ],
          ),
        ),
      ),
    );

    atrasado.linha = _linha();
    final consulta = atrasado.carregarContexto();
    atrasado.motivoFocusNode.requestFocus();
    await tester.pump();
    expect(atrasado.motivoFocusNode.hasPrimaryFocus, isTrue);

    repo.atraso!.complete(
      ExpedicaoSeparacaoFaltaContextoModel(
        codEmpresa: 1,
        codSepararEstoque: 1,
        item: '00001',
        revisao: 'a' * 64,
        codProduto: 3188,
        codUnidadeMedida: 'UN',
        local: 1,
        demanda: '10.0000',
        fisico: '7.0000',
        falta: '0.0000',
      ),
    );
    await consulta;
    await tester.pump();

    expect(atrasado.motivoFocusNode.hasPrimaryFocus, isTrue);
    expect(atrasado.totalFocusNode.hasPrimaryFocus, isFalse);
  });

  testWidgets('QuantityWidget ocupa a largura mesmo desabilitado', (
    tester,
  ) async {
    final qtdController = TextEditingController();
    final qtdFocus = FocusNode();
    addTearDown(() {
      qtdController.dispose();
      qtdFocus.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            child: QuantityWidget(
              viewMode: false,
              qtdController: qtdController,
              qtdFocusNode: qtdFocus,
              onSubmittedQtd: (_) {},
            ),
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(TextField)).width, 400);
    expect(find.text('Quantidade'), findsOneWidget);
  });

  test('recusa correção indisponível em NOT_FOUND e timeout', () {
    expect(
      FaltaEstoqueDialogController.recusaCorrecaoIndisponivel(
        AppError('[NOT_FOUND] Falta de estoque indisponivel.'),
      ),
      isTrue,
    );
    expect(
      FaltaEstoqueDialogController.recusaCorrecaoIndisponivel(
        AppError('[SQL-CONN] Falha de conexao com o banco.'),
      ),
      isTrue,
    );
    expect(
      FaltaEstoqueDialogController.recusaCorrecaoIndisponivel(
        AppError('[50090] Autor da quebra diverge.'),
      ),
      isFalse,
    );
  });

  testWidgets('setor 50090 não vira correção automática', (tester) async {
    final repo = _FakeRepo()
      ..erroConsultar = AppError(
        '[50090] Setor não autorizado para registrar falta.',
      )
      ..erroCorrecao = null;
    final alvo = FaltaEstoqueDialogController(
      codUsuario: 1,
      codCarrinho: 7,
      codCarrinhoPercurso: 100,
      itemCarrinhoPercurso: '00002',
      service: SeparacaoFaltaEstoqueService(repository: repo),
    );
    alvo.onInit();
    addTearDown(alvo.onClose);
    alvo.linha = _linha();

    await alvo.carregarContexto();

    expect(alvo.jaTemOcorrencia, isFalse);
    expect(alvo.modoCorrecao, isFalse);
    expect(repo.consultas, 1);
    expect(repo.consultasCorrecao, 0);
    expect(alvo.erroCarregar, isNotNull);
  });

  testWidgets('ocorrência local abre correção V15 e confirma o novo total', (
    tester,
  ) async {
    final repo = _FakeRepo()..erroCorrecao = null;
    final alvo = FaltaEstoqueDialogController(
      codUsuario: 1,
      codCarrinho: 7,
      codCarrinhoPercurso: 100,
      itemCarrinhoPercurso: '00002',
      service: SeparacaoFaltaEstoqueService(
        repository: repo,
        sessaoOperador: () => 'socket-test',
      ),
    );
    alvo.onInit();
    addTearDown(alvo.onClose);

    alvo.linha = _linha(falta: 2);
    await alvo.carregarContexto();
    await tester.pump();

    expect(alvo.modoCorrecao, isTrue);
    expect(alvo.podeEditarDados, isTrue);
    expect(alvo.titulo, 'Alterar falta de estoque');
    expect(alvo.totalController.text, '2,000');
    expect(repo.consultas, 0);
    expect(repo.consultasCorrecao, 1);

    alvo.totalController.text = '5,000';
    alvo.motivoController.text = 'Contagem revisada';
    await alvo.confirmar();

    expect(repo.registros, 0);
    expect(repo.correcoes, 1);
    expect(repo.ultimaCorrecao!.total, '5.0000');
    expect(repo.ultimaCorrecao!.codCarrinho, 9);
    expect(repo.ultimaCorrecao!.itemMarca, '00034');
  });

  testWidgets('total igual na correção fecha sem gravar', (tester) async {
    final repo = _FakeRepo()..erroCorrecao = null;
    final alvo = FaltaEstoqueDialogController(
      codUsuario: 1,
      codCarrinho: 7,
      codCarrinhoPercurso: 100,
      itemCarrinhoPercurso: '00002',
      service: SeparacaoFaltaEstoqueService(repository: repo),
    );
    alvo.onInit();
    addTearDown(alvo.onClose);

    alvo.linha = _linha(falta: 2);
    await alvo.carregarContexto();
    await tester.pump();
    await alvo.confirmar();

    expect(repo.correcoes, 0);
    expect(repo.registros, 0);
  });

  testWidgets('Enter na correção foca quantidade em vez de fechar', (
    tester,
  ) async {
    final repo = _FakeRepo()..erroCorrecao = null;
    final alvo = FaltaEstoqueDialogController(
      codUsuario: 1,
      codCarrinho: 7,
      codCarrinhoPercurso: 100,
      itemCarrinhoPercurso: '00002',
      service: SeparacaoFaltaEstoqueService(repository: repo),
    );
    alvo.onInit();
    addTearDown(alvo.onClose);

    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Column(
            children: [
              TextField(
                controller: alvo.codigoController,
                focusNode: alvo.codigoFocusNode,
              ),
              TextField(
                controller: alvo.totalController,
                focusNode: alvo.totalFocusNode,
              ),
              TextField(
                controller: alvo.motivoController,
                focusNode: alvo.motivoFocusNode,
              ),
            ],
          ),
        ),
      ),
    );

    alvo.linha = _linha(falta: 2);
    await alvo.carregarContexto();
    await tester.pump();

    alvo.totalFocusNode.requestFocus();
    await tester.pump();
    expect(alvo.handleKeyEvent(_enter()), KeyEventResult.handled);
    await tester.pump();

    expect(alvo.modoCorrecao, isTrue);
    expect(alvo.motivoFocusNode.hasPrimaryFocus, isTrue);
    expect(repo.correcoes, 0);
  });
}
