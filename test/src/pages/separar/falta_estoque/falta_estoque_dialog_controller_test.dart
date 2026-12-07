import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_correcao_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_correcao_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_registro_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_item_consulta_model.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/pages/common/widget/quantity_widget.dart';
import 'package:app_expedicao/src/pages/separar/falta_estoque/falta_estoque_dialog_controller.dart';
import 'package:app_expedicao/src/repository/expedicao_separacao_falta/separacao_falta_repository.dart';
import 'package:app_expedicao/src/service/separacao_falta_estoque_service.dart';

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

void main() {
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

  testWidgets('Enter com ocorrência existente confirma em vez de mudar o foco', (
    tester,
  ) async {
    await pumpCampos(tester);
    controller.linha = _linha(falta: 2);

    controller.codigoFocusNode.requestFocus();
    await tester.pump();

    expect(controller.handleKeyEvent(_enter()), KeyEventResult.handled);
    await tester.pump();
    expect(controller.totalFocusNode.hasPrimaryFocus, isFalse);
    expect(controller.jaTemOcorrencia, isTrue);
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

  testWidgets('Enter na observação dispara confirmar (handled)', (tester) async {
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
      ..erroConsultar = AppError('[50090] Setor não autorizado para registrar falta.')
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
