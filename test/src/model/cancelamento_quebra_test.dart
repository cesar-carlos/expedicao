import 'package:app_expedicao/src/model/repository_event_listener_model.dart';
import 'package:app_expedicao/src/repository/expedicao_cancelamento/cancelamento_carrinho_event_repository.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/repository/expedicao_cancelamento/cancelamento_carrinho_separacao_repository.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/repository/expedicao_separacao_item/separacao_item_repository.dart';
import 'package:get/get.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/model/cancelamento_quebra.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_correcao_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_model.dart';
import 'package:flutter_test/flutter_test.dart';

CancelamentoQuebra criar(
  int id, {
  Map<String, dynamic> campos = const {},
  int usuario = 8,
  String? original,
}) {
  final marca = ExpedicaoSeparacaoItemModel(
    codEmpresa: 1,
    codSepararEstoque: 55,
    item: '$id',
    sessionId: 's',
    situacao: 'QE',
    codCarrinhoPercurso: 20,
    itemCarrinhoPercurso: '00002',
    codSeparador: 8,
    nomeSeparador: 'Operador',
    dataSeparacao: DateTime(2026),
    horaSeparacao: '09:00:00',
    codProduto: 123,
    codUnidadeMedida: 'UN',
    quantidade: double.parse(original ?? "2.1234"),
    quantidadeOriginal: original,
  );
  final contexto = ExpedicaoSeparacaoFaltaCorrecaoContextoModel.fromJson({
    'CodEmpresa': 1,
    'CodSepararEstoque': 55,
    'Item': id + 10,
    'CodCarrinho': 9,
    'CodCarrinhoPercurso': 20,
    'ItemCarrinhoPercurso': '2',
    'CodProduto': 123,
    'CodUnidadeMedida': 'UN',
    'Falta': '2.1234',
    'ItemMarca': id,
    'Revisao': 'rev',
    'Ocorrencia': 'o$id',
    'VersaoQuebra': '0x0000000000000A4$id',
    ...campos,
  });
  return CancelamentoQuebra(
    marca: marca,
    contexto: contexto,
    carrinho: 9,
    usuario: usuario,
  );
}

class _Socket extends AppSocketConfig {
  late void Function(dynamic) emitir;
  late void Function(dynamic) emitirSalvo;
  final aberturas = <String, void Function(dynamic)>{};
  @override
  String get sessionId => 'local';
  @override
  void listen(String event, void Function(dynamic data) handler) {
    if (event == 'separacao.iniciar.listen' ||
        event == 'separacao.carrinho.reconferirTudo.listen' ||
        event == 'separacao.carrinho.separarTudo.listen' ||
        event == 'separacao.carrinho.recuperar.listen' ||
        event == 'separacao.carrinho.recuperar.itens.listen' ||
        event == 'separacao.carrinho.abrir.listen' ||
        event == 'separacao.carrinho.reabrir.listen') {
      aberturas[event] = handler;
      return;
    }
    if (event == 'separacao.carrinho.salvar.listen') {
      emitirSalvo = handler;
      return;
    }
    expect(event, 'separacao.carrinho.cancelar.listen');
    emitir = handler;
  }

  final recebidos = <Map<String, dynamic>>[];
  @override
  bool get startSocketOnInit => false;
  @override
  Future<Map<String, dynamic>> request({
    required String eventSuffix,
    Map<String, dynamic>? payload,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    expect(eventSuffix, 'separacao.item.delete');
    final itens = payload!['Mutation'] as List;
    recebidos.add(itens.single as Map<String, dynamic>);
    return {'Mutation': itens};
  }
}

const _uuid = 'aa13f804-c2d3-48dd-9b39-732d059ef270';

class _SocketCarrinho extends AppSocketConfig {
  @override
  String get sessionId => 'teste';
  final comandos = <Map<String, dynamic>>[];
  Object? erro;
  final resposta = <String, dynamic>{
    'CodEmpresa': 1,
    'CodSepararEstoque': 55,
    'CodCarrinho': 9,
    'CodCarrinhoPercurso': 20,
    'ItemCarrinhoPercurso': '00002',
    'Operacao': _uuid,
    'CodUsuario': 8,
    'Situacao': 'CANCELADA',
  };

  @override
  Future<Map<String, dynamic>> request({
    required String eventSuffix,
    Map<String, dynamic>? payload,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    expect(eventSuffix, 'separacao.carrinho.cancelar');
    comandos.add((payload!['Mutation'] as List).single as Map<String, dynamic>);
    if (erro != null) throw erro!;
    return {
      'Session': sessionId,
      'Mutation': [resposta],
    };
  }
}

void main() {
  test('QE preserva as quatro casas no limite do decimal', () {
    const max = '99999999999999.9999';
    final falta = criar(1, original: max, campos: {'Falta': max});
    expect(falta.toJson()['Quantidade'], max);
    expect(
      () => criar(1, original: max, campos: {'Falta': '99999999999999.9998'}),
      throwsA(isA<AppError>()),
    );
  });
  test('aviso de cancelamento ou salvamento só chega à outra sessão enquanto a tela está aberta', () {
    final socket = _Socket();
    Get.put<AppSocketConfig>(socket);
    addTearDown(() => Get.reset());
    final repo = CancelamentoCarrinhoEventRepository.instancia;
    final avisos = <String>[];
    final listener = RepositoryEventListenerModel(
      id: 'teste',
      event: Event.update,
      callback: (dados) => avisos.add(dados.session),
    );
    repo.addListener(listener);
    void emitir(String session) => socket.emitir({
      'Session': session,
      'Mutation': [_SocketCarrinho().resposta],
    });
    emitir('local');
    emitir('remota');
    for (final session in ['local', 'outra']) {
      socket.emitirSalvo({
        'Session': session,
        'Mutation': [
          {..._SocketCarrinho().resposta, 'Situacao': 'SEPARADO'},
        ],
      });
    }
    for (final acao in ['abrir', 'reabrir', 'recuperar', 'recuperar.itens']) {
      for (final session in ['local', acao]) {
        socket.aberturas['separacao.carrinho.$acao.listen']!({
          'Session': session,
          'Mutation': [
            {..._SocketCarrinho().resposta, 'Situacao': 'SEPARANDO'},
          ],
        });
      }
    }
    for (final session in ['local', 'iniciar']) {
      socket.aberturas['separacao.iniciar.listen']!({
        'Session': session,
        'Mutation': [
          {
            'CodEmpresa': 1,
            'CodSepararEstoque': 10,
            'CodUsuario': 3,
            'CodSetorEstoque': 0,
            'CodCarrinhoPercurso': 8,
            'Situacao': 'SEPARANDO',
          },
        ],
      });
    }
    for (final session in ['local', 'lote']) {
      socket.aberturas['separacao.carrinho.separarTudo.listen']!({
        'Session': session,
        'Mutation': [
          {'CodEmpresa': 1, 'CodSepararEstoque': 10, 'ItensAdicionados': 2},
        ],
      });
    }
    for (final session in ['local', 'limpeza']) {
      socket.aberturas['separacao.carrinho.reconferirTudo.listen']!({
        'Session': session,
        'Mutation': [
          {'CodEmpresa': 1, 'CodSepararEstoque': 10, 'ItensRemovidos': 2},
        ],
      });
    }
    repo.removeListener(listener);
    emitir('encerrada');
    expect(avisos, [
      'remota',
      'outra',
      'abrir',
      'reabrir',
      'recuperar',
      'recuperar.itens',
      'iniciar',
      'lote',
      'limpeza',
    ]);
  });
  test('repositório envia uma QE por chamada com sua versão e rejeita a exclusão sem versão', () async {
    final socket = _Socket();
    Get.put<AppSocketConfig>(socket);
    addTearDown(() => Get.reset());
    final repo = SeparacaoItemRepository();
    final faltas = [criar(1), criar(2)];
    final marcas = faltas.map((q) => q.marca).toList();
    expect(socket.recebidos, isEmpty);
    expect(() => repo.delete(marcas.first), throwsA(isA<AppError>()));
    for (final falta in faltas) {
      await repo.cancelarQuebra(falta);
    }
    expect(socket.recebidos.map((e) => e['VersaoQuebra']), [
      '0x0000000000000A41',
      '0x0000000000000A42',
    ]);
  });
  group('Cancelamento de falta', () {
    test(
      'envia item da marca e versão original, mostra item solicitado e total',
      () {
        final q = criar(1);
        expect(q.toJson()['VersaoQuebra'], '0x0000000000000A41');
        expect(q.toJson()['Item'], '00001');
        expect(q.resumo, contains('00011'));
        expect(q.resumo, contains('2,1234'));
        expect(q.corresponde(q.marca.copyWith(situacao: 'SP')), isFalse);
      },
    );
    for (final campo in <String, dynamic>{
      'VersaoQuebra': '0x123',
      'CodEmpresa': 2,
      'CodSepararEstoque': 20,
      'CodProduto': 45,
      'CodUnidadeMedida': 'KG',
      'CodCarrinho': 8,
      'CodCarrinhoPercurso': 25,
      'ItemCarrinhoPercurso': 3,
      'ItemMarca': 9,
      'Falta': '2.1235',
    }.entries) {
      test('recusa divergência em ${campo.key}', () {
        expect(
          () => criar(1, campos: {campo.key: campo.value}),
          throwsA(isA<AppError>()),
        );
      });
    }
    test('recusa versão ausente ou numérica e usuário diferente', () {
      for (final v in [null, 123]) {
        expect(
          () => criar(1, campos: {'VersaoQuebra': v}),
          throwsA(isA<AppError>()),
        );
      }
      expect(() => criar(1, usuario: 7), throwsA(isA<AppError>()));
    });
  });

  group('Cancelamento integral do carrinho', () {
    late _SocketCarrinho socket;
    late CancelamentoCarrinhoSeparacaoRepository repo;
    final etapa = ExpedicaoCarrinhoPercursoEstagioConsultaModel(
      codEmpresa: 1,
      codOrigem: 55,
      codCarrinho: 9,
      codCarrinhoPercurso: 20,
      item: '2',
      codPercursoEstagio: 1,
      origem: 'SE',
      situacao: 'SEPARANDO',
      carrinhoAgrupador: 'N',
      nomeCarrinho: 'C9',
      codigoBarrasCarrinho: '9',
      ativo: 'S',
      codUsuarioInicio: 8,
      nomeUsuarioInicio: 'Operador',
      dataInicio: DateTime(2026),
      horaInicio: '09:00:00',
    );
    setUp(() {
      socket = _SocketCarrinho();
      repo = CancelamentoCarrinhoSeparacaoRepository(socket: socket);
    });
    Future<void> cancelar(List<CancelamentoQuebra> faltas) => repo.cancelar(
      etapa: etapa,
      usuario: 8,
      operacao: _uuid,
      versaoEdicao: 'A' * 64,
      faltas: faltas,
    );

    test('envia uma só operação com as versões das duas marcas', () async {
      await cancelar([criar(1), criar(2)]);
      expect(socket.comandos.single, {
        'CodEmpresa': 1,
        'CodSepararEstoque': 55,
        'CodCarrinho': 9,
        'CodCarrinhoPercurso': 20,
        'ItemCarrinhoPercurso': '00002',
        'CodUsuario': 8,
        'Operacao': _uuid,
        'VersaoEdicao': 'A' * 64,
        'Quebras': [
          {
            'ItemMarca': '00001',
            'CodProduto': 123,
            'VersaoQuebra': '0x0000000000000A41',
          },
          {
            'ItemMarca': '00002',
            'CodProduto': 123,
            'VersaoQuebra': '0x0000000000000A42',
          },
        ],
      });
    });
    test('lista vazia exige ausência de faltas no servidor', () async {
      await cancelar([]);
      expect(socket.comandos.single['Quebras'], isEmpty);
    });
    test('marca duplicada não gera gravação', () async {
      await expectLater(
        cancelar([criar(1), criar(1)]),
        throwsA(isA<AppError>()),
      );
      expect(socket.comandos, isEmpty);
    });
    for (final motivo in [
      '[50092] Versão alterada',
      '[NOT_FOUND] Evento indisponível',
      'Resposta perdida',
    ]) {
      test('interrompe sem repetir e sem chamar o legado em $motivo', () async {
        socket.erro = AppError(motivo);
        await expectLater(cancelar([criar(1)]), throwsA(isA<AppError>()));
        expect(socket.comandos, hasLength(1));
      });
    }
    for (final campo in {
      'Operacao': 'bad',
      'CodUsuario': 9,
      'ItemCarrinhoPercurso': '00003',
      'CodCarrinho': 7,
      'CodEmpresa': 9,
      'CodSepararEstoque': 1,
      'CodCarrinhoPercurso': 2,
      'Situacao': 'SEPARANDO',
    }.entries) {
      test('recibo divergente em ${campo.key} exige releitura', () async {
        socket.resposta[campo.key] = campo.value;
        await expectLater(cancelar([]), throwsA(isA<AppError>()));
        expect(socket.recovery.needsRefresh, isTrue);
      });
    }
  });
}
