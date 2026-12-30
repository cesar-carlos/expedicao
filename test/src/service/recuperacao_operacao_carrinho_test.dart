import 'dart:io';

import 'package:app_expedicao/src/model/expedicao_separar_consulta_model.dart';
import 'package:app_expedicao/src/service/pendencia_carrinho.dart';
import 'package:app_expedicao/src/service/separar_finalizar_service.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_cancelamento_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_model.dart';
import 'package:app_expedicao/src/service/recuperacao_operacao_carrinho.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../app/app_socket_recovery_test.dart' show MemorySocket;

class _SocketLocal extends AppSocketConfig {
  _SocketLocal(MemorySocket socket) : super(socketFactory: (_, _) => socket);
  @override
  String get servidor => 'http://teste:1200';
}

void main() {
  final inicio = DateTime(2026, 12, 15);
  final etapa = ExpedicaoCarrinhoPercursoEstagioModel(
    codEmpresa: 1,
    codOrigem: 71,
    origem: 'SE',
    codCarrinho: 4,
    codCarrinhoPercurso: 31,
    item: '00001',
    codPercursoEstagio: 8,
    situacao: 'SEPARANDO',
    codUsuarioInicio: 7,
    nomeUsuarioInicio: 'Teste',
    dataInicio: inicio,
    horaInicio: '10:00:00',
  );
  final salvo = etapa.copyWith(
    situacao: 'SEPARADO',
    codUsuarioFinalizacao: 9,
    dataFinalizacao: inicio,
    horaFinalizacao: '10:30:00',
  );
  final cancelado = salvo.copyWith(situacao: 'CANCELADA');
  final cp = ExpedicaoCancelamentoModel(
    codEmpresa: 1,
    origem: 'CP',
    codOrigem: 31,
    itemOrigem: '00001',
    codCancelamento: 23,
    codMotivoCancelamento: 1,
    codUsuarioCancelamento: 9,
    nomeUsuarioCancelamento: 'Operador',
    dataCancelamento: inicio,
    horaCancelamento: '10:30:00',
  );
  final scan = ExpedicaoSeparacaoItemModel(
    codEmpresa: 1,
    codSepararEstoque: 71,
    item: '00003',
    sessionId: 's',
    situacao: 'SP',
    codCarrinhoPercurso: 31,
    itemCarrinhoPercurso: '00001',
    codSeparador: 7,
    nomeSeparador: 'Teste',
    dataSeparacao: inicio,
    horaSeparacao: '10:10:00',
    codProduto: 5,
    codUnidadeMedida: 'UN',
    quantidade: 7.1234,
  );
  final qe = scan.copyWith(
    item: '00004',
    situacao: 'QE',
    quantidade: 2.8766,
    codSeparador: 9,
  );
  final fn = scan.copyWith(situacao: 'FN');
  final ca = scan.copyWith(situacao: 'CA');
  final erro = throwsA(isA<AppError>());
  RecuperacaoOperacaoCarrinho foto(bool cancelar) =>
      RecuperacaoOperacaoCarrinho(
        etapa: etapa,
        usuario: 9,
        cancelamento: cancelar,
        confirmados: [scan, qe],
      );

  test('F12 aceita apenas o conjunto confirmado, com FN e QE originais', () {
    final f = foto(false);
    expect(f.validar([salvo], [qe, fn], []), salvo);
    for (final itens in [
      [scan, qe],
      [fn],
      [fn, qe, qe],
      [fn, qe.copyWith(situacao: 'FN')],
      [fn.copyWith(quantidade: 7.1235), qe],
      [fn, qe.copyWith(quantidade: 2.8765)],
      [fn.copyWith(codProduto: 6), qe],
      [fn, qe.copyWith(codSeparador: 8)],
      [fn, qe, fn.copyWith(item: '00009')],
    ]) {
      expect(() => f.validar([salvo], itens, []), erro);
    }
    expect(
      () => f.validar([salvo.copyWith(codUsuarioFinalizacao: 7)], [fn, qe], []),
      erro,
    );
  });

  test(
    'cancelamento exige autor, uma CP original, físicos CA e remoção de QE',
    () {
      final f = foto(true);
      expect(f.validar([cancelado], [ca], [cp]), cancelado);
      for (final auditoria in <List<ExpedicaoCancelamentoModel>>[
        [],
        [cp, cp],
        [cp.copyWith(codOrigem: 71)],
        [cp.copyWith(origem: 'OB')],
        [cp.copyWith(itemOrigem: '00002')],
        [cp.copyWith(codUsuarioCancelamento: 7)],
        [cp.copyWith(codEmpresa: 2)],
        [cp.copyWith(codMotivoCancelamento: 2)],
      ]) {
        expect(() => f.validar([cancelado], [ca], auditoria), erro);
      }
      expect(() => f.validar([cancelado], [ca, qe], [cp]), erro);
      expect(() => f.validar([cancelado], [scan], [cp]), erro);
      expect(() => f.validar([cancelado], [], [cp]), erro);
    },
  );

  test('aberto só admite foto intacta sem auditoria e sem uso posterior', () {
    final f = foto(true);
    expect(f.validar([etapa], [scan, qe], []), etapa);
    expect(() => f.validar([etapa], [scan, qe], [cp]), erro);
    expect(() => f.validar([etapa], [scan], []), erro);
    for (final hora in ['10:00:00', '10:29:59', '10:30:00']) {
      final outro = etapa.copyWith(codCarrinhoPercurso: 2, horaInicio: hora);
      expect(() => f.validar([cancelado, outro], [ca], [cp]), erro);
    }
  });

  test('mesmo segundo desempata por item só no mesmo percurso', () {
    final posterior = etapa.copyWith(item: '00002', horaInicio: '10:30:00');
    expect(foto(false).validar([posterior, salvo], [fn, qe], []), salvo);
    final anterior = salvo.copyWith(item: '00000', horaFinalizacao: '10:00:00');
    expect(() => foto(false).validar([anterior, salvo], [fn, qe], []), erro);
    expect(
      () => foto(false).validar(
        [posterior.copyWith(horaInicio: '10:29:59'), salvo],
        [fn, qe],
        [],
      ),
      erro,
    );
  });

  test('reuso exige encerramento comprovado, sem empate nem sobreposição', () {
    final outro = etapa.copyWith(
      codCarrinhoPercurso: 2,
      horaInicio: '10:30:01',
    );
    expect(foto(true).validar([outro, cancelado], [ca], [cp]), cancelado);
    expect(foto(false).validar([outro, salvo], [fn, qe], []), salvo);
    expect(() => foto(true).validar([outro, etapa], [scan, qe], []), erro);
    expect(() => foto(true).validar([outro, cancelado], [ca], []), erro);
    for (final invalido in [
      outro,
      outro.copyWith(codEmpresa: 2),
      outro.copyWith(codCarrinho: 5),
    ]) {
      expect(
        () => foto(false).validar([salvo, outro, invalido], [fn, qe], []),
        erro,
      );
    }
    for (final hora in ['', '25:00:00', '09:59:59', '10:30:01']) {
      expect(
        () => foto(
          false,
        ).validar([salvo.copyWith(horaFinalizacao: hora), outro], [fn, qe], []),
        erro,
      );
    }
  });

  test('F12 distingue totais 14+4 mesmo quando o double coincide', () {
    ExpedicaoSeparacaoItemModel grande(String valor, String estado) =>
        ExpedicaoSeparacaoItemModel.fromJson({
          ...scan.toJson(),
          'Quantidade': valor,
          'Situacao': estado,
        });
    final original = grande('99999999999999.0001', 'SP');
    final alterado = grande('99999999999999.0002', 'FN');
    expect(original.quantidade, alterado.quantidade);
    final f = RecuperacaoOperacaoCarrinho(
      etapa: etapa,
      usuario: 9,
      cancelamento: false,
      confirmados: [original],
    );
    expect(() => f.validar([salvo], [alterado], []), erro);
    expect(f.validar([salvo], [original.copyWith(situacao: 'FN')], []), salvo);
  });

  test(
    'cancelamento vazio também exige auditoria e nenhuma marca restante',
    () {
      final f = RecuperacaoOperacaoCarrinho(
        etapa: etapa,
        usuario: 9,
        cancelamento: true,
        confirmados: [],
      );
      expect(f.validar([cancelado], [], [cp]), cancelado);
      expect(() => f.validar([cancelado], [], []), erro);
      expect(() => f.validar([cancelado], [qe], [cp]), erro);
    },
  );

  group('retomada por documento', () {
    late Directory pasta;
    final doc = ExpedicaoSepararConsultaModel.fromJson({
      'CodEmpresa': 1,
      'CodSepararEstoque': 71,
      'Origem': 'OB',
      'CodOrigem': 2,
      'CodTipoOperacaoExpedicao': 1,
      'NomeTipoOperacaoExpedicao': 'Teste',
      'TipoEntidade': 'C',
      'CodEntidade': 2,
      'NomeEntidade': 'Cliente',
      'CodPrioridade': 1,
      'NomePrioridade': 'Normal',
      'HoraEmissao': '10:00:00',
      'Situacao': 'SEPARANDO',
    });
    PendenciaCarrinho abrir({
      int usuario = 9,
      String servidor = 'http://teste:1200',
      int se = 71,
    }) => PendenciaCarrinho(
      servidor: servidor,
      documento: doc.copyWith(codSepararEstoque: se),
      usuario: usuario,
      diretorio: pasta,
    );

    setUp(() async {
      pasta = await Directory.systemTemp.createTemp('expedicao-se-');
      Get.testMode = true;
    });
    tearDown(() async {
      Get.reset();
      await pasta.delete(recursive: true);
    });

    test(
      'isola a foto, mantém precisão e bloqueia troca ou sobrescrita',
      () async {
        final registro = abrir();
        final grande = ExpedicaoSeparacaoItemModel.fromJson({
          ...scan.toJson(),
          'Quantidade': '99999999999999.0001',
        });
        await registro.exclusivo(() async {
          await registro.guardar(
            RecuperacaoOperacaoCarrinho(
              etapa: etapa,
              usuario: 9,
              cancelamento: false,
              confirmados: [grande],
            ),
          );
          await expectLater(registro.guardar(foto(false)), erro);
        });
        expect(abrir(usuario: 5).existe, isFalse);
        expect(abrir(servidor: 'http://outro:1200').existe, isFalse);
        expect(abrir(se: 72).existe, isFalse);
        final disco = pasta
            .listSync(recursive: true)
            .whereType<File>()
            .singleWhere((e) => e.path.endsWith('.json'));
        expect(disco.readAsStringSync(), isNot(contains('SessionId')));
        await expectLater(abrir().resolver((_) async {}, id: 'outro'), erro);
        await abrir().resolver((f) async {
          expect(f.itens.single.quantidadeOriginal, '99999999999999.0001');
          expect(
            f.validar([salvo], [grande.copyWith(situacao: 'FN')], []),
            salvo,
          );
        });
        expect(registro.existe, isFalse);
      },
    );

    for (final cancelar in [false, true]) {
      for (final f8 in [false, true]) {
        test(
          'Pendência sem resposta, cancelar=$cancelar, F8=$f8 só aceita SP em nova edição estável',
          () async {
            final socket = MemorySocket();
            Get.put<AppSocketConfig>(_SocketLocal(socket)..initSocket());
            socket.onconnect('retomada', null);
            final registro = abrir();
            await registro.exclusivo(() async {
              await registro.guardar(
                RecuperacaoOperacaoCarrinho(
                  etapa: etapa,
                  usuario: 9,
                  cancelamento: cancelar,
                  versaoEdicao: 'A' * 64,
                  confirmados: [scan, qe],
                ),
              );
            });
            var versao = 'A' * 64;
            var instavel = false;
            var alterouQE = false;
            socket.respond = (body) {
              final evento = (socket.sent.last['event'] as String)
                  .split(' ')
                  .last;
              final dados = switch (evento) {
                'separacao.carrinho.edicao' => [
                  {
                    for (final f in body['Where']) f['key']: f['value'],
                    if ((body['Where'] as List).any(
                      (f) => f['key'] == 'VersaoAnterior',
                    ))
                      'Reaberto': false
                    else
                      'VersaoEdicao': versao,
                  },
                ],
                'separar.select' => [doc.toJson()],
                'carrinho.percurso.select' => [
                  {
                    'CodEmpresa': 1,
                    'CodCarrinhoPercurso': 31,
                    'Origem': 'SE',
                    'CodOrigem': 71,
                    'Situacao': 'EM SEPARACAO',
                    'DataInicio': '2026-11-13',
                    'HoraInicio': '10:00:00',
                  },
                ],
                'separacao.finalizar.recibo' => [],
                'expedicao.cancelamento.select' => [],
                'separacao.item.select' => [
                  if (!f8) scan.toJson(),
                  if (!f8) scan.copyWith(item: '00005').toJson(),
                  if (!alterouQE) qe.toJson(),
                ],
                'carrinho.percurso.estagio.select' => [etapa.toJson()],
                'carrinho.select' => [
                  {
                    'CodEmpresa': 1,
                    'CodCarrinho': 4,
                    'Ativo': 'S',
                    'Descricao': 'Teste',
                    'CodigoBarras': '4',
                    'Situacao': 'EM SEPARACAO',
                  },
                ],
                _ => throw StateError(evento),
              };
              if (instavel &&
                  evento == 'separacao.carrinho.edicao' &&
                  dados.single.containsKey('VersaoEdicao')) {
                versao = 'C' * 64;
              }
              socket.reply(body, {'Session': body['Session'], 'Data': dados});
            };
            Future<void> reler() => SepararFinalizarService.restaurar(abrir());
            await expectLater(reler(), erro);
            versao = 'B' * 64;
            instavel = true;
            await expectLater(reler(), erro);
            instavel = false;
            alterouQE = true;
            await expectLater(reler(), erro);
            expect(registro.existe, isTrue);
            alterouQE = false;
            await reler();
            expect(registro.existe, isFalse);
            expect(
              socket.sent.where((e) => e.containsKey('Mutation')),
              isEmpty,
            );
          },
        );
      }
    }

    for (final (fim, mesmoUsuario) in [
      for (final estado in ['SEPARADO', 'CANCELADA', 'SEPARANDO'])
        for (final mesmo in [false, true]) (estado, mesmo),
    ]) {
      test(
        'F8 e F7 seguidos de $fim em outro coletor exigem prova estável, mesmo usuário=$mesmoUsuario',
        () async {
          final socket = MemorySocket();
          Get.put<AppSocketConfig>(_SocketLocal(socket)..initSocket());
          socket.onconnect('retomada', null);
          final cancelou = fim == 'CANCELADA';
          final reabriu = fim == 'SEPARANDO';
          final autor = mesmoUsuario ? 9 : 10;
          final pendente = RecuperacaoOperacaoCarrinho(
            operacao: mesmoUsuario
                ? 'aa13f804-c2d3-48dd-9b39-732d059ef270'
                : null,
            etapa: etapa,
            usuario: 9,
            versaoEdicao: 'A' * 64,
            cancelamento: fim == 'SEPARADO',
            confirmados: [scan, qe],
          );
          final registro = abrir();
          await registro.exclusivo(() async {
            await registro.guardar(pendente);
            if (reabriu && !mesmoUsuario) await registro.marcarConfirmado();
          });
          final atual = reabriu
              ? etapa
              : salvo.copyWith(situacao: fim, codUsuarioFinalizacao: autor);
          final novo = scan.copyWith(
            item: '00005',
            situacao: reabriu
                ? 'SP'
                : cancelou
                ? 'CA'
                : 'FN',
            codSeparador: 10,
          );
          var modo = mesmoUsuario ? 'uuidErrado' : 'invalido';
          var decisoes = 0;
          var leituras = 0;
          socket.respond = (body) {
            final evento = (socket.sent.last['event'] as String)
                .split(' ')
                .last;
            if (evento.endsWith('.resolver')) {
              decisoes++;
              expect(evento, '${pendente.tentativa!.canal}.resolver');
              expect(body['Mutation'], [pendente.tentativa!.chave]);
              socket.reply(body, {
                'Session': 'retomada',
                'Mutation': [
                  {
                    ...pendente.tentativa!.chave,
                    'Aplicada': reabriu,
                    if (modo == 'uuidErrado')
                      'Operacao': '02e0fb08-69b7-4886-a08a-4ff5f52edac3',
                  },
                ],
              });
              return;
            }
            final where = {
              for (final e in body['Where'] ?? []) e['key']: e['value'],
            };
            if (evento == 'separacao.carrinho.edicao' &&
                where.containsKey('VersaoAnterior')) {
              expect(where['CodUsuario'], 9);
              expect(where['VersaoAnterior'], 'A' * 64);
            }
            if (evento == 'separacao.item.select') leituras++;
            final dados = switch (evento) {
              'separacao.carrinho.edicao' => [
                {
                  ...where,
                  if (where.containsKey('VersaoAnterior'))
                    'Reaberto': reabriu && modo != 'invalido'
                  else
                    'VersaoEdicao': 'B' * 64,
                },
              ],
              'separar.select' => [doc.toJson()],
              'carrinho.percurso.select' => [
                {
                  'CodEmpresa': 1,
                  'CodCarrinhoPercurso': 31,
                  'Origem': 'SE',
                  'CodOrigem': 71,
                  'Situacao': 'EM SEPARACAO',
                  'DataInicio': '2026-11-13',
                  'HoraInicio': '10:00:00',
                },
              ],
              'separacao.finalizar.recibo' => [],
              'expedicao.cancelamento.select' => [
                if (cancelou)
                  cp
                      .copyWith(
                        codUsuarioCancelamento: modo == 'invalido' ? 12 : autor,
                      )
                      .toJson(),
              ],
              'separacao.item.select' => [
                if (!cancelou && modo != 'invalido') qe.toJson(),
                {
                  ...novo.toJson(),
                  if (modo == 'instavel' && leituras.isEven)
                    'SessionId': 'outra',
                  if (modo == 'estado') 'Situacao': reabriu ? 'FN' : 'SP',
                },
              ],
              'carrinho.percurso.estagio.select' => [atual.toJson()],
              'carrinho.select' => [
                {
                  'CodEmpresa': 1,
                  'CodCarrinho': 4,
                  'Ativo': 'S',
                  'Descricao': 'Teste',
                  'CodigoBarras': '4',
                  'Situacao': cancelou
                      ? 'LIBERADO'
                      : reabriu
                      ? 'EM SEPARACAO'
                      : 'SEPARADO',
                },
              ],
              _ => throw StateError(evento),
            };
            socket.reply(body, {'Session': body['Session'], 'Data': dados});
          };
          final recovery = Get.find<AppSocketConfig>().recovery;
          recovery.register('grade', () async {});
          recovery.requireCheck(
            () => SepararFinalizarService.restaurar(abrir()),
          );
          final reler = recovery.refresh;
          if (mesmoUsuario) {
            await expectLater(reler(), erro);
            expect(registro.confirmado, isFalse);
            expect(registro.existe, isTrue);
            expect(socket.sent, hasLength(1));
            modo = 'invalido';
          }
          await expectLater(reler(), erro);
          modo = 'estado';
          await expectLater(reler(), erro);
          if (!reabriu) {
            modo = 'instavel';
            await expectLater(pendente.conferir(impedida: mesmoUsuario), erro);
            modo = 'ok';
            await expectLater(pendente.conferir(exigirConfirmacao: true), erro);
          }
          expect(registro.existe, isTrue);
          modo = 'ok';
          await reler();
          expect(registro.existe, isFalse);
          expect(
            socket.sent.where((m) => m.containsKey('Mutation')),
            hasLength(decisoes),
          );
          if (mesmoUsuario) {
            expect(decisoes, reabriu ? 2 : greaterThan(1));
          } else {
            expect(decisoes, 0);
          }
        },
      );
    }

    for (final queda in [false, true]) {
      test(
        'resposta positiva mantém pendência se a foto divergir ou a conexão cair, queda=$queda',
        () async {
          final socket = MemorySocket();
          final config = Get.put<AppSocketConfig>(
            _SocketLocal(socket)..initSocket(),
          );
          socket.onconnect('primeira', null);
          final servico = SepararFinalizarService(
            documento: doc,
            percurso: 31,
            usuario: 9,
            sessao: 'primeira',
          );
          Future<void> executar(Future<void> Function() enviar) =>
              servico.acompanharFoto(
                foto: foto(false),
                pendencia: abrir(),
                enviar: enviar,
              );
          await expectLater(
            executar(() async => throw AppError('[50092] Recusado')),
            erro,
          );
          expect(abrir().existe, isFalse);
          socket.respond = (body) {
            final evento = (socket.sent.last['event'] as String)
                .split(' ')
                .last;
            final linhas = switch (evento) {
              'separar.select' => [doc.toJson()],
              'carrinho.percurso.select' => [
                {
                  'CodEmpresa': 1,
                  'CodCarrinhoPercurso': 31,
                  'Origem': 'SE',
                  'CodOrigem': 71,
                  'DataInicio': '2026-12-15',
                  'HoraInicio': '09:00:00',
                  'Situacao': 'EM SEPARACAO',
                },
              ],
              'separacao.finalizar.recibo' => [],
              'separacao.item.select' => [fn.toJson(), qe.toJson()],
              'carrinho.percurso.estagio.select' => [salvo.toJson()],
              'carrinho.select' => [
                {
                  'CodEmpresa': 1,
                  'CodCarrinho': 4,
                  'Ativo': 'S',
                  'Descricao': 'Teste',
                  'CodigoBarras': '4',
                  'Situacao': 'SEPARADO',
                },
              ],
              _ => throw StateError(evento),
            };
            socket.reply(body, {'Session': body['Session'], 'Data': linhas});
          };
          await executar(() async {
            expect(abrir().existe, isTrue);
          });
          expect(abrir().existe, isFalse);
          final responder = socket.respond!;
          socket.respond = (body) {
            if (queda) {
              socket.onclose('transport close');
              return;
            }
            if (socket.sent.last['event'].toString().endsWith(
              'separacao.item.select',
            )) {
              socket.reply(body, {
                'Data': [fn.toJson(), qe.copyWith(quantidade: 1).toJson()],
              });
              return;
            }
            responder(body);
          };
          await expectLater(executar(() async {}), erro);
          expect(config.recovery.blocksMutation, isTrue);
          expect(abrir().confirmado, isTrue);
          expect(abrir().existe, isTrue);
          await expectLater(
            executar(() async {
              fail('Não reenviar');
            }),
            erro,
          );
        },
      );
    }
    test(
      'novo uso salvo exige cadastro compatível com o documento posterior',
      () async {
        final socket = MemorySocket();
        Get.put<AppSocketConfig>(_SocketLocal(socket)..initSocket());
        socket.onconnect('segunda', null);
        var origem = 'CP';
        var estado = 'SEPARADO PARCIAL';
        var cadastro = 'LIBERADO';
        socket.respond = (body) {
          final evento = (socket.sent.last['event'] as String).split(' ').last;
          final dados = switch (evento) {
            'separacao.item.select' => [ca.toJson()],
            'expedicao.cancelamento.select' => [cp.toJson()],
            'carrinho.percurso.estagio.select' => [
              salvo
                  .copyWith(
                    codOrigem: 72,
                    codCarrinhoPercurso: 2,
                    horaInicio: '10:30:01',
                    horaFinalizacao: '10:55:00',
                  )
                  .toJson(),
              cancelado.toJson(),
            ],
            'separar.select' => [
              {
                ...doc.toJson(),
                'CodSepararEstoque': 72,
                'Origem': origem,
                'Situacao': estado,
              },
            ],
            'carrinho.select' => [
              {
                'CodEmpresa': 1,
                'CodCarrinho': 4,
                'Ativo': 'S',
                'Descricao': 'Teste',
                'CodigoBarras': '4',
                'Situacao': cadastro,
              },
            ],
            _ => throw StateError(evento),
          };
          socket.reply(body, {'Data': dados});
        };
        final f = foto(true);
        await f.conferir(exigirConfirmacao: true);
        cadastro = 'SEPARADO';
        await expectLater(f.conferir(), erro);
        origem = 'OB';
        await f.conferir();
        origem = 'CP';
        estado = 'PENDENCIA ESTOQUE';
        await f.conferir();
        cadastro = 'LIBERADO';
        await expectLater(f.conferir(), erro);
      },
    );

    for (final (cancelar, reusar, versionada) in [
      for (final cancelar in [true, false])
        for (final reusar in [true, false])
          for (final comUuid in [true, false]) (cancelar, reusar, comUuid),
    ]) {
      test(
        'queda e reinício, com UUID=$versionada, reuso=$reusar, recibo ausente, cadastro divergente e recuperação sem reenvio, cancelar=$cancelar',
        () async {
          final socket = MemorySocket();
          final primeiro = Get.put<AppSocketConfig>(
            _SocketLocal(socket)..initSocket(),
          );
          socket.onconnect('primeira', null);
          final servico = SepararFinalizarService(
            documento: doc,
            percurso: 31,
            usuario: 9,
            sessao: 'primeira',
          );
          socket.respond = (body) {
            expect(abrir().existe, isTrue);
            socket.onclose('transport close');
          };
          await expectLater(
            servico.acompanharFoto(
              foto: !versionada
                  ? foto(cancelar)
                  : RecuperacaoOperacaoCarrinho(
                      usuario: 9,
                      etapa: etapa,
                      operacao: 'aa13f804-c2d3-48dd-9b39-732d059ef270',
                      versaoEdicao: 'A' * 64,
                      cancelamento: cancelar,
                      confirmados: [scan, qe],
                    ),
              pendencia: abrir(),
              enviar: () async {
                await primeiro.mutateMapped(
                  eventSuffix: cancelar
                      ? 'separacao.carrinho.cancelar'
                      : 'separacao.carrinho.salvar',
                  mutation: [
                    {'CodEmpresa': 1},
                  ],
                  fromJson: (_) => true,
                );
              },
            ),
            erro,
          );
          expect(abrir().existe, isTrue);
          expect(socket.sent.length, 1);
          Get.reset();
          final novo = MemorySocket();
          final config = Get.put<AppSocketConfig>(
            _SocketLocal(novo)..initSocket(),
          );
          novo.onconnect('segunda', null);
          var recibo = false;
          var correto = false;
          var reutilizado = false;
          final fechado = salvo.copyWith(
            dataFinalizacao: inicio,
            horaFinalizacao: '10:30:00',
          );
          novo.respond = (body) {
            final evento = (novo.sent.last['event'] as String).split(' ').last;
            if (evento.endsWith('.resolver')) {
              expect(
                evento,
                'separacao.carrinho.${cancelar ? "cancelar" : "salvar"}.resolver',
              );
              expect(body['Mutation'], [
                {
                  'CodEmpresa': 1,
                  'CodSepararEstoque': 71,
                  'CodCarrinho': 4,
                  'CodCarrinhoPercurso': 31,
                  'ItemCarrinhoPercurso': '00001',
                  'Operacao': 'aa13f804-c2d3-48dd-9b39-732d059ef270',
                  'CodUsuario': 9,
                },
              ]);
              novo.reply(body, {
                'Session': 'segunda',
                'Mutation': [
                  {...body['Mutation'].single as Map, 'Aplicada': true},
                ],
              });
              return;
            }
            final filtros = {
              for (final f in body['Where'] as List) f['key']: f['value'],
            };
            final dados = switch (evento) {
              'separacao.carrinho.edicao' => [
                {...filtros, 'Reaberto': false},
              ],
              'separar.select' => [
                {...doc.toJson(), 'Situacao': 'SEPARADO PARCIAL'},
              ],
              'carrinho.percurso.select' => [
                {
                  'CodEmpresa': 1,
                  'CodCarrinhoPercurso': 31,
                  'Origem': 'SE',
                  'CodOrigem': 71,
                  'DataInicio': '2026-12-15',
                  'HoraInicio': '09:00:00',
                  'Situacao': 'SEPARADO PARCIAL',
                },
              ],
              'separacao.finalizar.recibo' => [
                if (recibo)
                  {
                    'CodEmpresa': 1,
                    'CodSepararEstoque': 71,
                    'CodCarrinhoPercurso': 31,
                    'CodUsuario': 9,
                    'Situacao': 'SEPARADO PARCIAL',
                    'Operacao': '02e0fb08-69b7-4886-a08a-4ff5f52edac3',
                  },
              ],
              'carrinho.percurso.estagio.select' => [
                if (cancelar) cancelado.toJson() else fechado.toJson(),
                if (reutilizado && filtros.containsKey('CodCarrinho'))
                  etapa
                      .copyWith(
                        codCarrinhoPercurso: 2,
                        horaInicio: '10:30:01',
                        origem: cancelar ? 'SE' : 'CO',
                        situacao: cancelar ? 'SEPARANDO' : 'CONFERINDO',
                      )
                      .toJson(),
                if (cancelar && filtros['CodCarrinho'] != 4)
                  fechado.copyWith(item: '00002', codCarrinho: 5).toJson(),
              ],
              'separacao.item.select' => [
                if (cancelar) ca.toJson() else ...[fn.toJson(), qe.toJson()],
                if (cancelar &&
                    !filtros.containsKey('ItemCarrinhoPercurso')) ...[
                  fn
                      .copyWith(item: '00005', itemCarrinhoPercurso: '00002')
                      .toJson(),
                  qe
                      .copyWith(item: '00006', itemCarrinhoPercurso: '00002')
                      .toJson(),
                ],
              ],
              'expedicao.cancelamento.select' => [cp.toJson()],
              'carrinho.select' => [
                if (cancelar && filtros['CodCarrinho'] != 4)
                  {
                    'CodEmpresa': 1,
                    'CodCarrinho': 5,
                    'Ativo': 'S',
                    'Descricao': 'Outro',
                    'CodigoBarras': '5',
                    'Situacao': 'SEPARADO',
                  },
                {
                  'CodEmpresa': 1,
                  'CodCarrinho': 4,
                  'Ativo': 'S',
                  'Descricao': 'Teste',
                  'CodigoBarras': '4',
                  'Situacao': reutilizado && correto
                      ? (cancelar ? 'EM SEPARACAO' : 'EM CONFERENCIA')
                      : (cancelar && filtros['CodCarrinho'] != 4) ||
                            correto == cancelar
                      ? 'LIBERADO'
                      : 'SEPARADO',
                },
              ],
              _ => throw StateError(evento),
            };
            novo.reply(body, {'Session': body['Session'], 'Data': dados});
          };
          final recovery = config.recovery;
          recovery.register('tela', () async {});
          recovery.requireCheck(
            () => SepararFinalizarService.restaurar(abrir()),
          );
          await expectLater(recovery.refresh(), erro);
          expect(abrir().existe, isTrue);
          recibo = true;
          await expectLater(recovery.beforeMutation(), erro);
          expect(abrir().existe, isTrue);
          reutilizado = reusar;
          await expectLater(recovery.refresh(), erro);
          expect(abrir().existe, isTrue);
          correto = true;
          await recovery.refresh();
          expect(abrir().existe, isFalse);
          await expectLater(recovery.beforeMutation(), erro);
          await recovery.beforeMutation();
          expect(
            novo.sent.where((e) => e.containsKey('Mutation')),
            hasLength(versionada ? 1 : 0),
          );
        },
      );
    }
  });

  group('recuperação pelo Socket', () {
    late MemorySocket socket;
    late AppSocketConfig config;
    setUp(() {
      Get.testMode = true;
      socket = MemorySocket();
      config = AppSocketConfig(socketFactory: (_, _) => socket);
      config.initSocket();
      Get.put(config);
      socket.onconnect('recuperacao', null);
      config.recovery.register('documento', () async {});
    });
    tearDown(() => Get.reset());

    test(
      '50092 explícito exige nova decisão e não registra resultado incerto',
      () async {
        var verificacoes = 0;
        final recovery = config.recovery;
        await expectLater(
          recovery.monitorMutation(
            () async => throw AppError('[50092] Histórico divergente.'),
            reconcile: () async {
              verificacoes++;
            },
          ),
          erro,
        );
        recovery.invalidate();
        await recovery.refresh();
        expect(verificacoes, 0);
      },
    );

    test('CP com físico exige cadastro liberado após a armazenagem', () async {
      final f = foto(false);
      var cadastro = 'LIBERADO';
      socket.respond = (body) {
        final evento = (socket.sent.last['event'] as String).split(' ').last;
        final dados = switch (evento) {
          'separacao.item.select' => [fn.toJson(), qe.toJson()],
          'carrinho.percurso.estagio.select' => [salvo.toJson()],
          'carrinho.select' => [
            {
              'CodEmpresa': 1,
              'CodCarrinho': 4,
              'Ativo': 'S',
              'Descricao': 'Teste',
              'CodigoBarras': '4',
              'Situacao': cadastro,
            },
          ],
          _ => throw StateError(evento),
        };
        socket.reply(body, {'Data': dados});
      };
      await f.conferir(armazenagem: true, exigirConfirmacao: true);
      await expectLater(f.conferir(), erro);
      cadastro = 'SEPARADO';
      await expectLater(f.conferir(armazenagem: true), erro);
    });

    for (final (cancelar, queda) in [
      (false, false),
      (false, true),
      (true, false),
      (true, true),
    ]) {
      test(
        'retém a foto até leitura coerente, cancelar=$cancelar, queda=$queda',
        () async {
          final f = foto(cancelar);
          var consistente = false;
          socket.respond = (body) {
            final evento = (socket.sent.last['event'] as String)
                .split(' ')
                .last;
            if (body.containsKey('Mutation')) {
              if (queda) {
                socket.onclose('transport close');
              } else {
                socket.reply(body, {'Mutation': []});
              }
              return;
            }
            final dados = switch (evento) {
              'separacao.item.select' =>
                cancelar
                    ? [ca.toJson()]
                    : [fn.toJson(), if (consistente) qe.toJson()],
              'expedicao.cancelamento.select' => [if (consistente) cp.toJson()],
              'carrinho.percurso.estagio.select' => [
                (cancelar ? cancelado : salvo).toJson(),
              ],
              'carrinho.select' => [
                {
                  'CodEmpresa': 1,
                  'CodCarrinho': 4,
                  'Ativo': 'S',
                  'Descricao': 'Teste',
                  'CodigoBarras': '4',
                  'Situacao': cancelar ? 'LIBERADO' : 'SEPARADO',
                },
              ],
              _ => throw StateError(evento),
            };
            socket.reply(body, {'Data': dados});
          };
          final recovery = config.recovery;
          await expectLater(
            recovery.monitorMutation(() async {
              await config.mutateMapped(
                eventSuffix: cancelar
                    ? 'separacao.carrinho.cancelar'
                    : 'separacao.carrinho.salvar',
                mutation: [
                  {'CodEmpresa': 1},
                ],
                fromJson: (_) => true,
              );
            }, reconcile: f.conferir),
            erro,
          );
          if (queda) {
            recovery.unregister('documento');
            recovery.register('nova tela', () async {});
            socket.onconnect('reconectado', null);
          }
          await expectLater(recovery.refresh(), erro);
          expect(recovery.blocksMutation, isTrue);
          consistente = true;
          var mudouDuranteLeitura = true;
          final responder = socket.respond!;
          socket.respond = (body) {
            if (mudouDuranteLeitura &&
                socket.sent.last['event'].toString().endsWith(
                  'carrinho.select',
                )) {
              mudouDuranteLeitura = false;
              recovery.receivedChange();
            }
            responder(body);
          };
          await recovery.refresh();
          expect(
            socket.sent.where(
              (e) => e['event'].toString().endsWith('carrinho.select'),
            ),
            hasLength(2),
          );
          await expectLater(recovery.beforeMutation(), erro);
          expect(recovery.blocksMutation, isFalse);
          expect(
            socket.sent.where((e) => e.containsKey('Mutation')),
            hasLength(1),
          );
          if (cancelar) {
            final consulta = socket.sent.firstWhere(
              (e) => e['event'].toString().endsWith('cancelamento.select'),
            );
            expect(consulta['Where'].toString(), contains('00001'));
            expect(consulta['Where'].toString(), contains('CP'));
          }
        },
      );
    }
  });
}
