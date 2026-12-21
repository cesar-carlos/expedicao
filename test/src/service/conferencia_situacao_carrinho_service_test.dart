import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/service/conferencia_situacao_carrinho_service.dart';
import 'package:app_expedicao/src/service/conferir_consultas_services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../app/app_socket_recovery_test.dart' show MemorySocket;

void main() {
  late MemorySocket socket;
  late ConferenciaSituacaoCarrinhoService f4;
  late ConferirConsultaServices grade;
  const linha = {
    'CodEmpresa': 1,
    'CodConferir': 10,
    'Origem': 'SE',
    'CodOrigem': 2,
    'Situacao': 'AGUARDANDO',
    'CodCarrinhoPercurso': 9,
    'ItemCarrinhoPercurso': '00003',
    'CodPrioridade': 1,
    'NomePrioridade': 'Normal',
    'CodCarrinho': 8,
    'NomeCarrinho': 'Carrinho 8',
    'CodigoBarrasCarrinho': '8',
    'SituacaoCarrinhoConferencia': 'AGUARDANDO',
    'DataInicioPercurso': '2026-12-21',
    'HoraInicioPercurso': '08:00:00',
    'CodPercursoEstagio': 3,
    'NomePercursoEstagio': 'Separação',
    'CodUsuarioInicioEstagio': 3,
    'NomeUsuarioInicioEstagio': 'Operador',
    'DataInicioEstagio': '2026-12-21',
    'HoraInicioEstagio': '08:00:00',
    'CodUsuarioFinalizacaoEstagio': 3,
    'NomeUsuarioFinalizacaoEstagio': 'Operador',
    'DataFinalizacaoEstagio': '2026-12-21',
    'HoraFinalizacaoEstagio': '09:00:00',
    'TotalItemConferir': '1',
    'TotalItemConferido': '0',
  };
  setUp(() {
    socket = MemorySocket();
    Get.put(AppSocketConfig(socketFactory: (_, _) => socket)..initSocket());
    socket.onconnect('sessao', null);
    f4 = ConferenciaSituacaoCarrinhoService(codEmpresa: 1, codConferir: 10);
    grade = ConferirConsultaServices(codEmpresa: 1, codConferir: 10);
  });
  tearDown(() => Get.reset());

  void validarPedido(Map<String, dynamic> pedido, {bool individual = true}) {
    expect(pedido['event'], 'sessao carrinho.conferir.consulta');
    expect(pedido['Where'], [
      {'key': 'CodEmpresa', 'operator': '=', 'value': 1},
      {'key': 'CodConferir', 'operator': '=', 'value': 10},
      if (individual) {'key': 'CodCarrinho', 'operator': '=', 'value': 8},
    ]);
    expect(
      pedido['OrderBy'],
      'order_by=CodCarrinhoPercurso,ItemCarrinhoPercurso&order_direction=ASC,ASC',
    );
  }

  test(
    'F4 e grade ordenam apenas pelas colunas projetadas na consulta CO',
    () async {
      socket.respond = (body) => socket.reply(body, {
        'Data': [linha],
      });
      expect((await f4.consulta(8))?.itemCarrinhoPercurso, '00003');
      expect((await grade.carrinhoConferir(8)).codCarrinho, 8);
      expect((await grade.carrinhosConferir()).single.codCarrinho, 8);
      expect(socket.sent, hasLength(3));
      validarPedido(socket.sent[0]);
      validarPedido(socket.sent[1]);
      validarPedido(socket.sent[2], individual: false);
      for (final pedido in socket.sent) {
        expect(pedido['Pagination'], 'LIMIT=500&OFFSET=0&PAGE=1');
      }
    },
  );

  test('F4 lê a página seguinte antes de recusar resultado ambíguo', () async {
    socket.respond = (body) => socket.reply(body, {
      'Data': socket.sent.length == 1 ? List.filled(500, linha) : [linha],
    });
    await expectLater(f4.consulta(8), throwsA(isA<AppError>()));
    expect(socket.sent, hasLength(2));
    for (final pedido in socket.sent) {
      validarPedido(pedido);
    }
    expect(socket.sent.last['Pagination'], 'LIMIT=500&OFFSET=500&PAGE=2');
  });

  test(
    'consulta individual rejeita duplicidade e carrinho de outra conferência',
    () async {
      for (final dados in [
        [
          linha,
          {...linha, 'ItemCarrinhoPercurso': '00004'},
        ],
        [
          {...linha, 'CodConferir': 11},
        ],
      ]) {
        socket.respond = (body) => socket.reply(body, {'Data': dados});
        await expectLater(f4.consulta(8), throwsA(isA<AppError>()));
        await expectLater(grade.carrinhoConferir(8), throwsA(isA<AppError>()));
      }
    },
  );

  test(
    'ausência mantém o retorno do F4 e o erro da grade individual',
    () async {
      socket.respond = (body) => socket.reply(body, {'Data': []});
      expect(await f4.consulta(8), isNull);
      await expectLater(grade.carrinhoConferir(8), throwsA(isA<AppError>()));
    },
  );
}
