import 'package:app_expedicao/src/app/app_client_http.dart';
import 'package:app_expedicao/src/model/versao_app.dart';
import 'package:app_expedicao/src/service/controle_versao.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api extends Fake implements AppClientHttp {
  final List<Object> paginas;
  int chamadas = 0;
  _Api(this.paginas);

  @override
  Future<Response<T>> get<T>(String endPoint) async {
    expect(
      endPoint,
      '/expedicao/versaoapp?NomeApp=app_expedicao&Page=${chamadas + 1}&Limit=1500',
    );
    return Response<T>(
      requestOptions: RequestOptions(path: endPoint),
      data: paginas[chamadas++] as T,
    );
  }
}

Map<String, dynamic> _linha(
  int id,
  String versao, {
  String nome = 'app_expedicao',
}) => {
  'CodVersaoApp': id,
  'NomeApp': nome,
  'Versao': versao,
  'Ativo': 'S',
  'IdEmpresa': '*',
  'IdExecutavel': 'app_expedicao',
};

Map<String, dynamic> _pagina(
  List<Object> linhas, {
  int? total,
  int pagina = 1,
}) => {
  'data': linhas,
  'total': total ?? linhas.length,
  'page': pagina,
  'limit': 1500,
};

void main() {
  final local = VersaoApp.parse('1.3.0+22');
  test('compara os quatro componentes numericamente', () {
    for (final texto in ['1.3.0.22', '1.3.0+22']) {
      expect(VersaoApp.parse(texto).compareTo(local), 0);
    }
    for (final texto in ['1.3.0', '1.3.0+9', '1.2.10+99', '0.99.0+44']) {
      expect(local.compareTo(VersaoApp.parse(texto)), isPositive);
    }
    for (final texto in ['1.3.0+23', '1.3.1', '1.10.0', '2.0.0']) {
      expect(local.compareTo(VersaoApp.parse(texto)), isNegative);
    }
  });
  test('rejeita números negativos, fora da faixa e formatos incompletos', () {
    for (final texto in [
      '1.3',
      '1.3.0+',
      '1.3.0+-1',
      '1.3.0+65536',
      '1.3.0.5+1',
      'v1.4.0',
    ]) {
      expect(() => VersaoApp.parse(texto), throwsFormatException);
    }
  });
  test(
    'sem cadastro ativo ou sem política do desktop permite continuar',
    () async {
      for (final linhas in [
        <Object>[],
        [
          _linha(1, '9.0.0', nome: 'app_expedicao_movel'),
          _linha(2, '9.0.0')..['Ativo'] = 'N',
          _linha(3, '9.0.0')..['IdEmpresa'] = 'outra',
          _linha(4, '9.0.0')..['IdExecutavel'] = 'exp',
        ],
      ]) {
        final regra = await ControleVersao(_Api([_pagina(linhas)])).consultar();
        expect(regra.bloqueia(local), isFalse);
        expect(regra.recomenda(local), isFalse);
      }
    },
  );
  test('maior versão recomendada não se torna obrigatória', () async {
    final regra = await ControleVersao(
      _Api([
        _pagina([
          _linha(1, '1.10.0+36'),
          _linha(2, '1.9.0+33'),
          _linha(3, '1.3.0+22', nome: 'APP_EXPEDICAO.MINIMA '),
        ]),
      ]),
    ).consultar();
    expect(regra.bloqueia(local), isFalse);
    expect(regra.recomenda(local), isTrue);
    expect(regra.disponivel.toString(), '1.10.0+36');
  });
  test('lê a mínima da segunda página e considera o build', () async {
    final api = _Api([
      _pagina(
        List.generate(
          1500,
          (i) => _linha(i + 1, '1.0.0', nome: 'app_expedicao.minima'),
        ),
        total: 1501,
      ),
      _pagina(
        [_linha(1501, '1.3.0.23', nome: 'app_expedicao.minima')],
        total: 1501,
        pagina: 2,
      ),
    ]);
    final regra = await ControleVersao(api).consultar();
    expect(api.chamadas, 2);
    expect(regra.bloqueia(local), isTrue);
  });
  test(
    'cadastro inválido, resposta parcial ou duplicada não libera o coletor',
    () async {
      for (final pagina in [
        {},
        _pagina([], total: 1),
        _pagina([], pagina: 2),
        _pagina([_linha(1, '1.2.0'), _linha(1, '1.3.0')]),
        _pagina([_linha(1, '1.2.0')..['Ativo'] = '?']),
        _pagina([_linha(1, 'invalida', nome: 'app_expedicao.minima')]),
      ]) {
        await expectLater(
          ControleVersao(_Api([pagina])).consultar(),
          throwsFormatException,
        );
      }
    },
  );
}
