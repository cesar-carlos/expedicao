import 'package:flutter_test/flutter_test.dart';

import 'package:app_expedicao/src/model/expedicao_separacao_falta_contexto_model.dart';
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
      operacao: '11111111-1111-1111-1111-111111111111',
      total: '3.0000',
      revisaoEsperada: 'a' * 64,
      motivo: 'Não encontrado',
      codUsuario: 4,
      codSetorEstoqueUsuario: 0,
      sessionId: 'socket-abc',
    ).toJson();

    expect(json.keys.toList()..sort(), [
      'CodEmpresa',
      'CodSepararEstoque',
      'CodSetorEstoqueUsuario',
      'CodUsuario',
      'Item',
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
  });
}
