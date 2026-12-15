import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/service/separacao_adicionar_item_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../app/app_socket_recovery_test.dart' show MemorySocket;
import '../app/two_collectors_recovery_test.dart' show ServerFixture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MemorySocket socket;
  late AppSocketConfig config;
  late SeparacaoAdicionarItemService service;
  final server = ServerFixture('separacao.item');
  final etapa = {
    ...server.makeRow(1, 1, 's'),
    'Origem': 'SE',
    'CodOrigem': 10,
    'Situacao': 'SEPARANDO',
    'CodUsuarioInicio': 1,
    'NomeUsuarioInicio': 'Teste',
    'DataInicio': '2026-12-15',
    'HoraInicio': '10:00:00',
    'CodPercursoEstagio': 8,
    'CarrinhoAgrupador': 'N',
    'Ativo': 'S',
  };
  late List<Map<String, dynamic>> scans;
  late List<Map<String, dynamic>> comandos;
  late int total;
  late String falha;
  setUp(() {
    total = 183;
    falha = '';
    comandos = [];
    scans = [];
    socket = MemorySocket();
    config = AppSocketConfig(socketFactory: (_, _) => socket);
    config.initSocket();
    Get.put(config);
    socket.onconnect('s', null);
    Get.put(
      ProcessoExecutavelModel.empty().copyWith(
        codEmpresa: 1,
        codOrigem: 10,
        origem: 'SE',
        codUsuario: 1,
      ),
    );
    service = SeparacaoAdicionarItemService(
      percursoEstagioConsulta:
          ExpedicaoCarrinhoPercursoEstagioConsultaModel.fromJson(etapa),
    );
    socket.respond = (body) {
      final canal = (socket.sent.last['event'] as String).split(' ').last;
      if (canal == 'separacao.carrinho.separarTudo') {
        final comando = body['Mutation'].single as Map<String, dynamic>;
        comandos.add(comando);
        if (falha == 'conflito') {
          socket.reply(body, {
            'Error': ['[50092] Saldo alterado.'],
          });
          return;
        }
        if (falha != 'ausente') {
          for (final i in comando['Itens'] as List) {
            scans.add({
              ...server.makeRow(
                scans.length + 1,
                num.parse(i['Quantidade']),
                's',
              ),
              'CodProduto': i['CodProduto'],
            });
          }
        }
        if (falha == 'queda') {
          socket.onclose('transport close');
          return;
        }
        final recibo = Map.of(comando)..remove('Itens');
        socket.reply(body, {
          'Session': 's',
          'Mutation': [
            {
              ...recibo,
              'ItensAdicionados': falha == 'contagem'
                  ? 2
                  : comando['Itens'].length,
              if (falha == 'uuid') 'Operacao': 'outra',
              if (falha == 'extra') 'Situacao': 'SEPARANDO',
            },
          ],
        });
        return;
      }
      final pag = Uri.splitQueryString(body['Pagination']);
      final rows = switch (canal) {
        'separar.item.select' => List.generate(
          total,
          (index) => {
            ...server.makeRow(index + 1, index == 0 ? 3.25 : 1, 's'),
            'CodOrigem': 10,
            'Origem': 'OB',
            'CodProduto': falha == 'duplicado' ? 123 : 123 + index,
            if (falha == 'zero' && index == 1) 'Quantidade': '0',
            'CodLocalArmazenagem': 1,
            'QuantidadeInterna': '1',
            'QuantidadeExterna': '0',
            'QuantidadeSeparacao': '0',
          },
        ),
        'separacao.item.select' => scans,
        'carrinho.percurso.estagio.select' => [
          etapa,
          {
            ...etapa,
            'Item': '00002',
            'HoraInicio': falha == 'posterior' ? '11:00:00' : '09:00:00',
            'Situacao': 'CANCELADA',
          },
        ],
        _ => throw StateError(canal),
      };
      socket.reply(body, {
        'Data': rows
            .skip(int.parse(pag['OFFSET']!))
            .take(int.parse(pag['LIMIT']!))
            .toList(),
      });
    };
  });
  tearDown(() => Get.reset());
  void preparar(int n) {
    total = n;
    scans = List.generate(
      n,
      (i) => {
        ...server.makeRow(i + 1, 1, 'anterior'),
        'CodProduto': 123 + i,
        if (i == 0) 'Situacao': 'QE',
        if (i == 1) 'Situacao': 'FN',
      },
    );
    scans.add({...server.makeRow(n + 1, 4, 's'), 'Situacao': 'CA'});
    scans.add({
      ...server.makeRow(n + 2, 10, 's'),
      'ItemCarrinhoPercurso': '00002',
    });
  }

  for (final n in [183, 519, 1501]) {
    test(
      'F7 lê $n linhas e todas as leituras, ignora CA e estágio cancelado, desconta QE e FN uma vez',
      () async {
        preparar(n);
        await service.addAll();
        final comando = comandos.single;
        expect(
          comando['Operacao'],
          matches(
            RegExp(
              r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
            ),
          ),
        );
        expect(comando, {
          'CodEmpresa': 1,
          'CodSepararEstoque': 10,
          'CodCarrinhoPercurso': 100,
          'CodCarrinho': 94,
          'ItemCarrinhoPercurso': '00001',
          'CodUsuario': 1,
          'Operacao': comando['Operacao'],
          'Itens': [
            {
              'CodProduto': 123,
              'CodUnidadeMedida': 'UN',
              'Quantidade': '2.2500',
            },
          ],
        });
        await expectLater(service.addAll(), throwsA(isA<AppError>()));
        expect(comandos, hasLength(1));
      },
    );
  }
  for (final modo in [
    'contagem',
    'uuid',
    'extra',
    'ausente',
    'queda',
    'conflito',
    'posterior',
    'duplicado',
  ]) {
    test('F7 bloqueia $modo sem repetir nem usar CRUD', () async {
      preparar(183);
      falha = modo;
      await expectLater(service.addAll(), throwsA(isA<AppError>()));
      expect(
        comandos,
        hasLength({'posterior', 'duplicado'}.contains(modo) ? 0 : 1),
      );
      if (!{'duplicado', 'posterior', 'conflito'}.contains(modo)) {
        expect(config.recovery.blocksMutation, isTrue);
      }
      expect(
        socket.sent.where((e) => e.containsKey('Mutation')).length,
        comandos.length,
      );
    });
  }
  test(
    'F7 envia 1501 saldos em uma única mutação e relê quatro páginas',
    () async {
      total = 1501;
      await service.addAll();
      expect(comandos.single['Itens'], hasLength(1501));
      expect(scans, hasLength(1501));
      await expectLater(service.addAll(), throwsA(isA<AppError>()));
      expect(comandos, hasLength(1));
    },
  );
  test('F7 ignora demanda zero e envia somente saldo positivo', () async {
    total = 2;
    falha = 'zero';
    await service.addAll();
    expect(comandos.single['Itens'], hasLength(1));
    expect(scans.single['CodProduto'], 123);
  });
  test('F7 recusa clique simultâneo', () async {
    preparar(183);
    final primeiro = service.addAll();
    await expectLater(service.addAll(), throwsA(isA<AppError>()));
    await primeiro;
    expect(comandos, hasLength(1));
  });
}
