import 'package:flutter_test/flutter_test.dart';

import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_correcao_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_correcao_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_registro_model.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/repository/expedicao_separacao_falta/separacao_falta_repository.dart';
import 'package:app_expedicao/src/service/separacao_falta_estoque_service.dart';

class _FakeRepo extends SeparacaoFaltaRepository {
  _FakeRepo() : super(socket: null);

  Object? erro;
  String? operacaoResposta;
  ExpedicaoSeparacaoFaltaRegistroModel? ultimo;
  ExpedicaoSeparacaoFaltaCorrecaoModel? ultimaCorrecao;
  QueryBuilder? ultimaConsulta;
  QueryBuilder? ultimaConsultaCorrecao;

  @override
  Future<ExpedicaoSeparacaoFaltaContextoModel> consultar(
    QueryBuilder queryBuilder,
  ) async {
    ultimaConsulta = queryBuilder;
    return ExpedicaoSeparacaoFaltaContextoModel(
      codEmpresa: 1,
      codSepararEstoque: 2,
      item: '00001',
      revisao: 'a' * 64,
      codProduto: 10,
      codUnidadeMedida: 'UN',
      local: 1,
      demanda: '10.0000',
      fisico: '7.0000',
      falta: '0.0000',
    );
  }

  @override
  Future<ExpedicaoSeparacaoFaltaRegistroResultadoModel> registrar(
    ExpedicaoSeparacaoFaltaRegistroModel comando,
  ) async {
    ultimo = comando;
    if (erro != null) throw erro!;
    return ExpedicaoSeparacaoFaltaRegistroResultadoModel(
      ocorrencia: 'aaaaaaa1-1111-1111-1111-111111111111',
      codEmpresa: comando.codEmpresa,
      codSepararEstoque: comando.codSepararEstoque,
      item: comando.item,
      operacao: operacaoResposta ?? comando.operacao,
      falta: comando.total,
    );
  }

  @override
  Future<ExpedicaoSeparacaoFaltaCorrecaoContextoModel> consultarCorrecao(
    QueryBuilder queryBuilder,
  ) async {
    ultimaConsultaCorrecao = queryBuilder;
    return _contextoCorrecao();
  }

  @override
  Future<ExpedicaoSeparacaoFaltaRegistroResultadoModel> corrigir(
    ExpedicaoSeparacaoFaltaCorrecaoModel comando,
  ) async {
    ultimaCorrecao = comando;
    if (erro != null) throw erro!;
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
  int codCarrinho = 4,
}) {
  return ExpedicaoSeparacaoFaltaCorrecaoContextoModel(
    codEmpresa: 1,
    codSepararEstoque: 2,
    item: '00001',
    revisao: 'a' * 64,
    codProduto: 10,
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

ExpedicaoSeparacaoFaltaContextoModel _contexto({String falta = '0.0000'}) {
  return ExpedicaoSeparacaoFaltaContextoModel(
    codEmpresa: 1,
    codSepararEstoque: 2,
    item: '00001',
    revisao: 'a' * 64,
    codProduto: 10,
    codUnidadeMedida: 'UN',
    local: 1,
    demanda: '10.0000',
    fisico: '7.0000',
    falta: falta,
  );
}

void main() {
  late _FakeRepo repo;
  late List<String> uuids;
  late SeparacaoFaltaEstoqueService service;

  setUp(() {
    repo = _FakeRepo();
    uuids = [
      '11111111-1111-1111-1111-111111111111',
      '22222222-2222-2222-2222-222222222222',
    ];
    var indice = 0;
    service = SeparacaoFaltaEstoqueService(
      repository: repo,
      novaOperacao: () {
        final valor = uuids[indice];
        if (indice < uuids.length - 1) indice++;
        return valor;
      },
      sessaoOperador: () => 'socket-abc',
    );
  });

  Future<ExpedicaoSeparacaoFaltaRegistroResultadoModel> registrar({
    ExpedicaoSeparacaoFaltaContextoModel? contexto,
    String totalDisplay = '3,000',
    String motivo = 'Sem produto',
    int codUsuario = 4,
    int? codSetorEstoque,
    int codCarrinho = 123,
    int codCarrinhoPercurso = 456,
    String itemCarrinhoPercurso = '2',
  }) {
    return service.registrar(
      contexto: contexto ?? _contexto(),
      totalDisplay: totalDisplay,
      motivo: motivo,
      codUsuario: codUsuario,
      codSetorEstoque: codSetorEstoque,
      codCarrinho: codCarrinho,
      codCarrinhoPercurso: codCarrinhoPercurso,
      itemCarrinhoPercurso: itemCarrinhoPercurso,
    );
  }

  test('rejeita contexto de outro item', () async {
    await expectLater(
      service.consultar(
        codEmpresa: 1,
        codSepararEstoque: 2,
        item: '2',
        codUsuario: 4,
      ),
      throwsA(isA<AppError>()),
    );
  });

  test(
    'resposta de outra operação não confirma a gravação nem descarta UUID',
    () async {
      repo.operacaoResposta = uuids.last;
      await expectLater(registrar(), throwsA(isA<AppError>()));
      repo.operacaoResposta = null;
      expect((await registrar()).operacao, uuids.first);
    },
  );

  test('timeout reenvia o mesmo UUID', () async {
    repo.erro = AppError('[SQL-CONN] Falha de conexao com o banco.');
    await expectLater(registrar(), throwsA(isA<AppError>()));

    repo.erro = null;
    final resultado = await registrar();

    expect(resultado.operacao, '11111111-1111-1111-1111-111111111111');
    expect(repo.ultimo!.total, '3.0000');
    expect(repo.ultimo!.codUsuario, 4);
    expect(repo.ultimo!.codSetorEstoqueUsuario, 0);
    expect(repo.ultimo!.sessionId, 'socket-abc');
    expect(repo.ultimo!.codCarrinho, 123);
    expect(repo.ultimo!.codCarrinhoPercurso, 456);
    expect(repo.ultimo!.itemCarrinhoPercurso, '00002');
  });

  test('contexto e registro mandam CodSetorEstoqueUsuario', () async {
    await service.consultar(
      codEmpresa: 1,
      codSepararEstoque: 2,
      item: '1',
      codUsuario: 4,
      codSetorEstoque: 3,
    );
    expect(repo.ultimaConsulta!.buildWhereList(), [
      {'key': 'CodEmpresa', 'operator': '=', 'value': 1},
      {'key': 'CodSepararEstoque', 'operator': '=', 'value': 2},
      {'key': 'Item', 'operator': '=', 'value': '00001'},
      {'key': 'CodUsuario', 'operator': '=', 'value': 4},
      {'key': 'CodSetorEstoqueUsuario', 'operator': '=', 'value': 3},
    ]);

    await registrar(codSetorEstoque: 3);
    expect(repo.ultimo!.codSetorEstoqueUsuario, 3);
    expect(repo.ultimo!.sessionId, 'socket-abc');
  });

  test('[50092] descarta o UUID para a próxima decisão', () async {
    repo.erro = AppError('[50092] Estado alterado; recarregue a linha.');
    await expectLater(registrar(), throwsA(isA<AppError>()));

    repo.erro = null;
    final resultado = await registrar();

    expect(resultado.operacao, '22222222-2222-2222-2222-222222222222');
  });

  test('recusa falta maior que o restante da linha', () async {
    await expectLater(
      registrar(totalDisplay: '4,000'),
      throwsA(
        isA<AppError>().having((e) => e.identifier, 'identifier', '50091'),
      ),
    );
    expect(repo.ultimo, isNull);
  });

  test('conteúdo diferente gera UUID novo', () async {
    repo.erro = AppError('[50091] Fisico e falta excedem demanda.');
    await expectLater(registrar(), throwsA(isA<AppError>()));

    repo.erro = null;
    final resultado = await registrar(totalDisplay: '2,000');

    expect(resultado.operacao, '22222222-2222-2222-2222-222222222222');
    expect(repo.ultimo!.total, '2.0000');
  });

  test('carrinho diferente não reusa o UUID', () async {
    repo.erro = AppError('[SQL-CONN] Falha de conexao com o banco.');
    await expectLater(registrar(codCarrinho: 123), throwsA(isA<AppError>()));

    repo.erro = null;
    final resultado = await registrar(codCarrinho: 124);

    expect(resultado.operacao, '22222222-2222-2222-2222-222222222222');
    expect(repo.ultimo!.codCarrinho, 124);
  });

  test('recusa seleção de carrinho incompleta', () async {
    await expectLater(
      registrar(codCarrinho: 0),
      throwsA(
        isA<AppError>().having(
          (e) => e.identifier,
          'identifier',
          'INVALID_PAYLOAD',
        ),
      ),
    );
    expect(repo.ultimo, isNull);
  });

  test('recusa linha que já tem ocorrência', () async {
    await expectLater(
      registrar(contexto: _contexto(falta: '3.0000')),
      throwsA(
        isA<AppError>()
            .having((e) => e.identifier, 'identifier', '50090')
            .having(
              (e) => e.userMessage,
              'userMessage',
              contains('Linha já possui ocorrência.'),
            ),
      ),
    );
    expect(repo.ultimo, isNull);
  });

  Future<ExpedicaoSeparacaoFaltaRegistroResultadoModel> corrigir({
    ExpedicaoSeparacaoFaltaCorrecaoContextoModel? contexto,
    String totalDisplay = '5,000',
    String motivo = 'Contagem revisada',
    int? codSetorEstoque,
  }) {
    return service.corrigir(
      contexto: contexto ?? _contextoCorrecao(),
      totalDisplay: totalDisplay,
      motivo: motivo,
      codUsuario: 4,
      codSetorEstoque: codSetorEstoque,
    );
  }

  test(
    'correção usa destino da QE e reenvia o mesmo UUID no timeout',
    () async {
      repo.erro = AppError('[SQL-CONN] Falha de conexao com o banco.');
      await expectLater(corrigir(), throwsA(isA<AppError>()));

      repo.erro = null;
      final resultado = await corrigir();

      expect(resultado.operacao, '11111111-1111-1111-1111-111111111111');
      expect(repo.ultimaCorrecao!.total, '5.0000');
      expect(repo.ultimaCorrecao!.itemMarca, '00034');
      expect(repo.ultimaCorrecao!.codCarrinho, 4);
      expect(repo.ultimaCorrecao!.itemCarrinhoPercurso, '00003');
      expect(
        repo.ultimaCorrecao!.ocorrencia,
        '10000000-0000-4000-8000-000000000001',
      );
    },
  );

  test('[50092] da correção descarta o UUID', () async {
    repo.erro = AppError('[50092] Estado alterado; recarregue a linha.');
    await expectLater(corrigir(), throwsA(isA<AppError>()));

    repo.erro = null;
    final resultado = await corrigir();

    expect(resultado.operacao, '22222222-2222-2222-2222-222222222222');
  });

  test('correção recusa total zero', () async {
    await expectLater(
      corrigir(totalDisplay: '0,000'),
      throwsA(
        isA<AppError>().having(
          (e) => e.identifier,
          'identifier',
          'INVALID_PAYLOAD',
        ),
      ),
    );
    expect(repo.ultimaCorrecao, isNull);
  });

  test('correção recusa excesso de demanda', () async {
    await expectLater(
      corrigir(totalDisplay: '6,000'),
      throwsA(
        isA<AppError>().having((e) => e.identifier, 'identifier', '50091'),
      ),
    );
    expect(repo.ultimaCorrecao, isNull);
  });
}
