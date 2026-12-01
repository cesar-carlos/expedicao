import 'package:flutter_test/flutter_test.dart';

import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_registro_model.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/repository/expedicao_separacao_falta/separacao_falta_repository.dart';
import 'package:app_expedicao/src/service/separacao_falta_estoque_service.dart';

class _FakeRepo extends SeparacaoFaltaRepository {
  _FakeRepo() : super(socket: null);

  Object? erro;
  ExpedicaoSeparacaoFaltaRegistroModel? ultimo;

  @override
  Future<ExpedicaoSeparacaoFaltaContextoModel> consultar(
    QueryBuilder queryBuilder,
  ) {
    throw UnimplementedError();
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
      operacao: comando.operacao,
      falta: comando.total,
    );
  }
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
    );
  });

  test('timeout reenvia o mesmo UUID', () async {
    repo.erro = AppError('[SQL-CONN] Falha de conexao com o banco.');
    await expectLater(
      service.registrar(
        contexto: _contexto(),
        totalDisplay: '3,000',
        motivo: 'Sem produto',
        codUsuario: 4,
      ),
      throwsA(isA<AppError>()),
    );

    repo.erro = null;
    final resultado = await service.registrar(
      contexto: _contexto(),
      totalDisplay: '3,000',
      motivo: 'Sem produto',
      codUsuario: 4,
    );

    expect(resultado.operacao, '11111111-1111-1111-1111-111111111111');
    expect(repo.ultimo!.total, '3.0000');
    expect(repo.ultimo!.codUsuario, 4);
  });

  test('[50092] descarta o UUID para a próxima decisão', () async {
    repo.erro = AppError('[50092] Estado alterado; recarregue a linha.');
    await expectLater(
      service.registrar(
        contexto: _contexto(),
        totalDisplay: '3,000',
        motivo: 'Sem produto',
        codUsuario: 4,
      ),
      throwsA(isA<AppError>()),
    );

    repo.erro = null;
    final resultado = await service.registrar(
      contexto: _contexto(),
      totalDisplay: '3,000',
      motivo: 'Sem produto',
      codUsuario: 4,
    );

    expect(resultado.operacao, '22222222-2222-2222-2222-222222222222');
  });

  test('recusa linha que já tem ocorrência', () async {
    await expectLater(
      service.registrar(
        contexto: _contexto(falta: '3.0000'),
        totalDisplay: '3,000',
        motivo: 'Sem produto',
        codUsuario: 4,
      ),
      throwsA(
        isA<AppError>().having((e) => e.identifier, 'identifier', '50090'),
      ),
    );
    expect(repo.ultimo, isNull);
  });
}
