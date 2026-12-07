import 'package:flutter_test/flutter_test.dart';

import 'package:app_expedicao/src/model/expedicao_separacao_falta_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_correcao_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_correcao_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_registro_model.dart';

void main() {
  test('contexto lê PascalCase e Item com 5 dígitos', () {
    final contexto = ExpedicaoSeparacaoFaltaContextoModel.fromJson({
      'CodEmpresa': 1,
      'CodSepararEstoque': 2,
      'Item': '1',
      'Revisao': 'a' * 64,
      'CodProduto': 10,
      'CodUnidadeMedida': 'UN',
      'Local': 3,
      'Demanda': '10.0000',
      'Fisico': '7.0000',
      'Falta': '0.0000',
      'DescricaoProduto': 'Parafuso',
    });

    expect(contexto.item, '00001');
    expect(contexto.revisao.length, 64);
    expect(contexto.demanda, '10.0000');
  });

  test('registro só envia as chaves do contrato', () {
    final json = ExpedicaoSeparacaoFaltaRegistroModel(
      codEmpresa: 1,
      codSepararEstoque: 2,
      item: '00001',
      codCarrinho: 123,
      codCarrinhoPercurso: 456,
      itemCarrinhoPercurso: '00002',
      operacao: '11111111-1111-1111-1111-111111111111',
      total: '3.0000',
      revisaoEsperada: 'a' * 64,
      motivo: 'Não encontrado',
      codUsuario: 4,
      codSetorEstoqueUsuario: 0,
      sessionId: 'socket-abc',
    ).toJson();

    expect(json.keys.toList()..sort(), [
      'CodCarrinho',
      'CodCarrinhoPercurso',
      'CodEmpresa',
      'CodSepararEstoque',
      'CodSetorEstoqueUsuario',
      'CodUsuario',
      'Item',
      'ItemCarrinhoPercurso',
      'Motivo',
      'Operacao',
      'RevisaoEsperada',
      'SessionId',
      'Total',
    ]);
    expect(json.containsKey('Situacao'), isFalse);
    expect(json.containsKey('QE'), isFalse);
    expect(json.containsKey('CodSetorEstoque'), isFalse);
    expect(json['Total'], '3.0000');
    expect(json['CodSetorEstoqueUsuario'], 0);
    expect(json['SessionId'], 'socket-abc');
    expect(json['CodCarrinho'], 123);
    expect(json['CodCarrinhoPercurso'], 456);
    expect(json['ItemCarrinhoPercurso'], '00002');
  });

  test('contexto de correção lê QE, ocorrência e destino da marca', () {
    final contexto = ExpedicaoSeparacaoFaltaCorrecaoContextoModel.fromJson({
      'CodEmpresa': 1,
      'CodSepararEstoque': 2,
      'Item': '15',
      'Revisao': 'a' * 64,
      'CodProduto': 10,
      'CodUnidadeMedida': 'UN',
      'Local': 3,
      'Demanda': '10.0000',
      'Fisico': '7.0000',
      'Falta': '2.0000',
      'Ocorrencia': '10000000-0000-4000-8000-000000000001',
      'ItemMarca': '34',
      'CodCarrinho': 4,
      'CodCarrinhoPercurso': 294551,
      'ItemCarrinhoPercurso': '3',
      'DescricaoProduto': 'Parafuso',
    });

    expect(contexto.item, '00015');
    expect(contexto.itemMarca, '00034');
    expect(contexto.itemCarrinhoPercurso, '00003');
    expect(contexto.pronta, isTrue);
    expect(
      contexto.correspondeA(
        codEmpresa: 1,
        codSepararEstoque: 2,
        item: '15',
      ),
      isTrue,
    );
  });

  test('correção só envia as chaves do contrato V15', () {
    final json = ExpedicaoSeparacaoFaltaCorrecaoModel(
      codEmpresa: 1,
      codSepararEstoque: 2,
      item: '00015',
      ocorrencia: '10000000-0000-4000-8000-000000000001',
      itemMarca: '00034',
      codCarrinho: 4,
      codCarrinhoPercurso: 294551,
      itemCarrinhoPercurso: '00003',
      codUsuario: 1,
      codSetorEstoqueUsuario: 0,
      operacao: '20000000-0000-4000-8000-000000000002',
      total: '5.0000',
      revisaoEsperada: 'a' * 64,
      motivo: 'Contagem revisada',
      sessionId: 'socket-abc',
    ).toJson();

    expect(json.keys.toList()..sort(), [
      'CodCarrinho',
      'CodCarrinhoPercurso',
      'CodEmpresa',
      'CodSepararEstoque',
      'CodSetorEstoqueUsuario',
      'CodUsuario',
      'Item',
      'ItemCarrinhoPercurso',
      'ItemMarca',
      'Motivo',
      'Ocorrencia',
      'Operacao',
      'RevisaoEsperada',
      'SessionId',
      'Total',
    ]);
    expect(json.containsKey('Situacao'), isFalse);
    expect(json['ItemMarca'], '00034');
    expect(json['Item'], '00015');
    expect(json['Total'], '5.0000');
  });
}
