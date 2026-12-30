import 'package:app_expedicao/src/service/sessao_revisao_recuperacao.dart';

import 'reserva_f11_fake.dart';

import 'dart:convert';

import 'package:app_expedicao/src/repository/expedicao_carrinho_percurso/recuperacao_carrinho_repository.dart';
import 'package:app_expedicao/src/repository/expedicao_carrinho_percurso/revisao_recuperacao_repository.dart';

import 'dart:io';

import 'package:app_expedicao/src/service/pendencia_carrinho.dart'
    show ArquivoPendencia;
import 'package:app_expedicao/src/service/pendencia_recuperacao.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/service/percurso_separacao.dart';

import '../app/app_socket_recovery_test.dart' show MemorySocket;

class _Local extends AppSocketConfig {
  _Local(MemorySocket socket) : super(socketFactory: (_, _) => socket);
  @override
  String get servidor => 'http://teste:1200';
}

void main() {
  late MemorySocket socket;
  late Directory pasta;
  late Map<String, dynamic> previa;
  late Map<String, dynamic> recibo;
  late bool aplicada;
  late bool revisada, alterada, aceitar, perderCiencia, semPlano;
  late List<RevisaoRecuperacao> vistas;
  void Function()? aoRevisar;
  late Map<String, dynamic> ajusteRevisao, ajusteCiencia;
  late List<Map<String, dynamic>> historico;
  late ReservaF11Fake reserva;
  Future<void> Function(SessaoRevisaoRecuperacao)? registrar;
  late List<String> avisos;
  late bool lerAviso;
  Future<bool> confirmarLeitura(
    TentativaRecuperacao tentativa,
    DestinoRecuperado etapa,
  ) async {
    final usuario = tentativa.chave['CodUsuario'] as int;
    expect(usuario, anyOf(7, 8));
    final local = ArquivoPendencia.base(
      'http://teste:1200',
      1,
      71,
      usuario,
      pasta,
    );
    expect(local.avisoSupervisao.existsSync(), isTrue);
    expect(local.supervisao.existsSync(), isFalse);
    expect(local.recuperacaoConfirmada.existsSync(), isFalse);
    expect(tentativa.chave['CodCarrinho'], 4);
    expect(etapa, (percurso: 31, item: '00010'));
    avisos.add(tentativa.chave['Operacao'] as String);
    return lerAviso;
  }

  Future<bool> revisar(SessaoRevisaoRecuperacao sessao) async {
    final revisao = sessao.atual;
    if (revisao.reservadaPorOutra) {
      if (!await sessao.atualizarReserva()) {
        throw AppError('Outra estação está revisando.');
      }
      return true;
    }
    vistas.add(revisao);
    if (registrar != null) {
      await registrar!(sessao);
    } else if (aceitar && !revisao.alterada) {
      if (sessao.contando) {
        for (final item in revisao.retiradas.keys) {
          await sessao.contar(item, revisao.progresso(item)!.pendente);
        }
      }
      for (final item in revisao.retiradas.keys) {
        if (!revisao.progresso(item)!.concluida) {
          await sessao.registrar(item, item.retirar);
        }
      }
    }
    aoRevisar?.call();
    return aceitar;
  }

  List<Map<String, dynamic>> ciencias() =>
      socket.sent.where((b) => b['event'].endsWith('.revisar')).toList();
  const produto = {
    'CodProduto': 5,
    'CodUnidadeMedida': 'UN',
    'QuantidadeRecuperar': '3.0000',
    'QuantidadeRetirar': '1.2500',
  };
  const processo = PercursoSeparacao(1, 71);
  const percurso = {
    'CodEmpresa': 1,
    'CodCarrinhoPercurso': 31,
    'Origem': 'SE',
    'CodOrigem': 71,
    'Situacao': 'EM SEPARACAO',
  };
  final destino = {
    ...percurso,
    'CodCarrinho': 4,
    'CodPercursoEstagio': 8,
    'Item': '10',
    'Situacao': 'SEPARANDO',
    'DataInicio': '2026-12-15',
    'HoraInicio': '10:00:00',
    'CodUsuarioInicio': 7,
    'NomeUsuarioInicio': 'Teste',
    'CarrinhoAgrupador': 'N',
    'NomeCarrinho': 'Teste',
    'CodigoBarrasCarrinho': '4',
    'Ativo': 'S',
  };
  final origem = {...destino, 'Item': '9', 'Situacao': 'CANCELADA'};
  final velho = {
    ...origem,
    'CodCarrinhoPercurso': 33,
    'HoraInicio': '09:00:00',
  };
  final versao = 'AB12' * 16;

  late AppSocketConfig config;
  late List<Map<String, Object>> usos;
  late String situacao;
  late Map<String, dynamic> ajuste;
  late String erro;
  late bool perder, falharLeitura, manterAguardando;
  List<Map<String, dynamic>> escritas() => socket.sent
      .where(
        (b) =>
            b.containsKey('Mutation') &&
            !b['event'].endsWith('.resolver') &&
            !b['event'].endsWith('.revisar') &&
            !b['event'].endsWith('.reservar') &&
            !b['event'].endsWith('.liberar') &&
            !b['event'].endsWith('.progresso'),
      )
      .toList();

  setUp(() {
    avisos = [];
    lerAviso = true;
    reserva = ReservaF11Fake();
    registrar = null;
    Get.testMode = true;
    socket = MemorySocket();
    config = _Local(socket);
    pasta = Directory.systemTemp.createTempSync('expedicao-f11-');
    addTearDown(() => pasta.delete(recursive: true));
    previa = {
      'VersaoPrevia': 'FE' * 32,
      'Itens': [
        produto,
        {...produto, 'CodProduto': 6},
      ],
    };
    aplicada = aceitar = true;
    revisada = alterada = perderCiencia = semPlano = false;
    ajusteRevisao = {};
    ajusteCiencia = {};
    historico = [
      {...produto, 'Item': '00003'},
      {...produto, 'CodProduto': 6, 'Item': '00004'},
    ];
    vistas = [];
    aoRevisar = null;
    config.initSocket();
    Get.put(config);
    socket.onconnect('operador', null);
    usos = [origem];
    ajuste = {};
    situacao = 'SEPARANDO';
    erro = '';
    perder = falharLeitura = manterAguardando = false;
    socket.respond = (body) {
      final event = (socket.sent.last['event'] as String).split(' ').last;
      if (event == 'separacao.carrinho.recuperar.resolver') {
        socket.reply(body, {
          'Mutation': [
            {'Aplicada': aplicada, 'Recibo': aplicada ? recibo : null},
          ],
        });
        return;
      }
      if (event == 'separacao.carrinho.recuperar.revisao') {
        final where = (body['Where'] as List);
        final filtros = {
          for (final filtro in where) filtro['key']: filtro['value'],
        };
        final autorizado =
            filtros['CodUsuario'] == 7 ||
            (filtros['Supervisao'] == 'S' && filtros['CodUsuario'] == 8);
        socket.reply(body, {
          'Data': [
            if (!semPlano &&
                autorizado &&
                (!revisada || filtros['Operacao'] == recibo['Operacao']))
              {
                'Recibo': recibo,
                'Itens': historico,
                'Revisada': revisada,
                'Alterada': alterada,
                ...reserva.campos(historico, socket.id, revisada),
                ...ajusteRevisao,
              },
          ],
        });
        return;
      }
      if (reserva.responder(socket, body, event)) return;
      if (event == 'separacao.carrinho.recuperar.revisar') {
        revisada = true;
        if (perderCiencia) {
          socket.onclose('transport close');
          return;
        }
        socket.reply(body, {
          'Mutation': [
            {
              ...(Map.of(body['Mutation'].single as Map)
                ..remove('VersaoRevisao')),
              'Revisada': true,
              ...ajusteCiencia,
            },
          ],
        });
        return;
      }
      if (body.containsKey('Mutation')) {
        final m = body['Mutation'].single;
        if (erro.isNotEmpty) {
          socket.reply(body, {
            'Error': [erro],
          });
          return;
        }
        usos = [destino];
        if (!manterAguardando) situacao = 'SEPARANDO';
        recibo = {
          'CodSepararEstoqueOrigem': m['CodSepararEstoqueOrigem'],
          'CodEmpresa': 1,
          'CodSepararEstoque': 71,
          'CodCarrinho': 4,
          'CodCarrinhoPercurso': 31,
          'ItemCarrinhoPercurso': '00010',
          'Situacao': 'SEPARANDO',
          'Operacao': m['Operacao'],
          'CodCarrinhoPercursoOrigem': m['CodCarrinhoPercursoOrigem'],
          'ItemCarrinhoPercursoOrigem': '00009',
          'ItensRecuperados': 2,
          ...ajuste,
        };
        if (perder) {
          socket.onclose('transport close');
          return;
        }
        socket.reply(body, {
          'Mutation': [recibo],
        });
        return;
      }
      final rows = switch (event) {
        'separacao.carrinho.recuperar.previa' => [previa],
        'separar.select' => [
          {
            'CodEmpresa': 1,
            'CodSepararEstoque': 71,
            'Origem': 'SE',
            'CodOrigem': 7,
            'CodTipoOperacaoExpedicao': 1,
            'TipoEntidade': 'C',
            'CodEntidade': 2,
            'NomeEntidade': 'Cliente',
            'CodPrioridade': 1,
            'Situacao': situacao,
          },
        ],
        'carrinho.percurso.select' => [percurso],
        'carrinho.select' => [
          {
            'CodEmpresa': 1,
            'CodCarrinho': 4,
            'Ativo': 'S',
            'Descricao': 'Teste',
            'CodigoBarras': '4',
            'Situacao': usos.contains(destino) ? 'EM SEPARACAO' : 'LIBERADO',
          },
        ],
        'carrinho.percurso.estagio.select' =>
          falharLeitura && escritas().isNotEmpty ? [] : usos,
        'separacao.carrinho.contexto' => [
          {'CodEmpresa': 1, 'CodCarrinho': 4, 'VersaoCarrinho': versao},
        ],
        _ => throw StateError(event),
      };
      socket.reply(body, {'Data': rows});
    };
  });
  tearDown(() => Get.reset());
  final solicitacoes = <Object?>[];
  setUp(solicitacoes.clear);
  Future<RecuperacaoPreparada> preparar([bool interno = false]) =>
      processo.prepararRecuperacao(
        revisar: revisar,
        solicitarSupervisao: (t) async => solicitacoes.add(t.chave['Operacao']),
        confirmarLeitura: confirmarLeitura,
        socket: config,
        carrinho: 4,
        usuario: 7,
        diretorio: pasta,
        destino: interno
            ? ExpedicaoCarrinhoPercursoEstagioConsultaModel.fromJson(destino)
            : null,
      );
  Future<void> executar([bool interno = false]) =>
      config.mutationOperation.run(() async {
        final p = await preparar(interno);
        await p.confirmar(antesDeEnviar: () {}, atualizar: (_) async {});
      });

  PendenciaRecuperacao registro() => PendenciaRecuperacao(
    config,
    1,
    71,
    7,
    revisar: revisar,
    confirmarLeitura: confirmarLeitura,
    diretorio: pasta,
  );

  for (final interno in [false, true]) {
    test(
      'F11 interno=$interno envia somente o comando e relê o destino',
      () async {
        usos = [
          if (interno) destino,
          velho,
          {...velho, 'CodCarrinhoPercurso': 32},
          origem,
        ];
        await executar(interno);
        final gravacao = escritas().single;
        expect(
          gravacao['event'],
          endsWith(
            interno
                ? ' separacao.carrinho.recuperar.itens'
                : ' separacao.carrinho.recuperar',
          ),
        );
        final m = gravacao['Mutation'].single;
        expect(
          m['Operacao'],
          matches(
            RegExp(
              r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
            ),
          ),
        );
        expect(m, {
          'CodEmpresa': 1,
          'CodSepararEstoque': 71,
          'CodCarrinho': 4,
          'CodCarrinhoPercurso': 31,
          'CodUsuario': 7,
          'VersaoCarrinho': versao,
          'CodSepararEstoqueOrigem': 71,
          'VersaoPrevia': 'FE' * 32,
          'SessionId': 'operador',
          'Operacao': m['Operacao'],
          'CodCarrinhoPercursoOrigem': 31,
          'ItemCarrinhoPercursoOrigem': '00009',
          if (interno) 'ItemCarrinhoPercurso': '00010',
        });
        expect(socket.sent.last['event'], endsWith('recuperar.revisar'));
        expect(ciencias().single['Mutation'].single, {
          'CodEmpresa': 1,
          'CodSepararEstoque': 71,
          'CodUsuario': 7,
          'Operacao': m['Operacao'],
          'VersaoRevisao': reserva.versao,
        });
        expect(vistas.single.itens.values, ['00003', '00004']);
      },
    );
    test('empate relevante bloqueia F11 interno=$interno', () async {
      usos = [
        if (interno) destino,
        {...origem, 'HoraInicio': '09:00:00'},
        velho,
      ];
      await expectLater(executar(interno), throwsA(isA<AppError>()));
      expect(escritas(), isEmpty);
    });
    test('queda após F11 interno=$interno não repete', () async {
      if (interno) usos.add(destino);
      perder = true;
      await expectLater(executar(interno), throwsA(isA<AppError>()));
      expect(config.recovery.needsRefresh, isTrue);
      expect(escritas(), hasLength(1));
    });
  }
  for (final interno in [false, true]) {
    test(
      'revisar depois mantém plano sem trava global, interno=$interno',
      () async {
        if (interno) usos.add(destino);
        aceitar = false;
        previa['Itens'].add({
          ...produto,
          'CodProduto': 9,
          'QuantidadeRecuperar': '0.0000',
        });
        historico.insert(0, {
          ...produto,
          'CodProduto': 9,
          'QuantidadeRecuperar': '0.0000',
          'Item': null,
        });
        await executar(interno);
        final pendente = registro().arquivo.revisaoAdiada;
        final dados = jsonDecode(await pendente.readAsString());
        expect(dados['Itens'], historico);
        expect(config.recovery.blocksMutation, isFalse);
        config.recovery.register(processo, () async {});
        await config.recovery.beforeMutation();
        expect(ciencias(), isEmpty);
        expect(pendente.existsSync(), isTrue);
        aceitar = true;
        alterada = true;
        registro().agendar();
        await config.recovery.refresh();
        expect(vistas.last.alterada, isTrue);
        expect(vistas.last.itens.keys.first.retirar, '1.2500');
        expect(pendente.existsSync(), isFalse);
        expect(ciencias(), hasLength(1));
        expect(escritas(), hasLength(1));
      },
    );
    test(
      'ciência sem resposta não repete baixa nem revisão, interno=$interno',
      () async {
        if (interno) usos.add(destino);
        perderCiencia = true;
        await expectLater(executar(interno), throwsA(isA<AppError>()));
        expect(registro().arquivo.temRecuperacao, isTrue);
        config.recovery.register(processo, () async {});
        socket.onconnect('nova', null);
        await config.recovery.refresh();
        expect(registro().arquivo.temRecuperacao, isFalse);
        expect(vistas, hasLength(1));
        expect(ciencias(), hasLength(1));
        expect(escritas(), hasLength(1));
      },
    );
  }

  for (final interno in [false, true]) {
    test(
      'progresso perdido é consultado e não repetido interno=$interno',
      () async {
        if (interno) usos.add(destino);
        reserva.perderProgresso = true;
        registrar = (sessao) async {
          final item = sessao.atual.itens.keys.first;
          await sessao.registrar(item, '0.9375');
          expect(sessao.falha, isNotNull);
          expect(sessao.atual.progresso(item)!.retirada, '0.0000');
        };
        await expectLater(executar(interno), throwsA(isA<AppError>()));
        expect(ciencias(), isEmpty);
        expect(registro().arquivo.temRecuperacao, isTrue);
        config.recovery.register(processo, () async {});
        reserva.perderProgresso = false;
        registrar = null;
        socket.onconnect('outra', null);
        await config.recovery.refresh();
        expect(
          vistas.last.progresso(vistas.last.itens.keys.first)!.pendente,
          '0.3125',
        );
        final envios = socket.sent.where(
          (e) => e['event'].endsWith('.progresso'),
        );
        expect(envios.map((e) => e['Mutation'].single['QuantidadeRetirada']), [
          '0.9375',
          '1.2500',
          '1.2500',
        ]);
        expect(ciencias(), hasLength(1));
        expect(escritas(), hasLength(1));
        expect(registro().arquivo.temRecuperacao, isFalse);
      },
    );

    test(
      'não registra ciência parcial nem permite duplo avanço interno=$interno',
      () async {
        if (interno) usos.add(destino);
        registrar = (sessao) async {
          final item = sessao.atual.itens.keys.first;
          await Future.wait([
            sessao.registrar(item, '1.0000'),
            sessao.registrar(item, '1.0000'),
          ]);
        };
        await expectLater(executar(interno), throwsA(isA<AppError>()));
        expect(ciencias(), isEmpty);
        expect(
          socket.sent.where((e) => e['event'].endsWith('.progresso')),
          hasLength(1),
        );
        expect(registro().arquivo.temRecuperacao, isTrue);
      },
    );

    test(
      'mudança de versão sem mudar Alterada exige nova revisão interno=$interno',
      () async {
        if (interno) usos.add(destino);
        aoRevisar = () {
          reserva.sequencia++;
        };
        await expectLater(executar(interno), throwsA(isA<AppError>()));
        expect(ciencias(), isEmpty);
        expect(registro().arquivo.temRecuperacao, isTrue);
      },
    );
  }

  for (final interno in [false, true]) {
    test(
      'retomada exige recontagem de todas as sobras e corrige só o avanço físico, interno=$interno',
      () async {
        if (interno) usos.add(destino);
        aceitar = false;
        registrar = (sessao) async {
          expect(sessao.contando, isFalse);
          await sessao.registrar(sessao.atual.itens.keys.first, '0.2500');
        };
        await executar(interno);
        registro().agendar();
        config.recovery.register(processo, () async {});
        aceitar = true;
        registrar = (sessao) async {
          expect(sessao.faltamContar, 2);
          final itens = sessao.atual.itens.keys.toList();
          await sessao.registrar(itens.first, '1.2500');
          await sessao.contar(itens.first, '1.0001');
          expect(sessao.faltamContar, 2);
          await sessao.contar(itens.first, '0,75');
          expect(sessao.atual.progresso(itens.first)!.retirada, '0.5000');
          await sessao.contar(itens.first, '0');
          await sessao.registrar(itens.first, '1.2500');
          expect(sessao.faltamContar, 1);
          expect(sessao.atual.progresso(itens.first)!.retirada, '0.5000');
          await sessao.contar(itens.last, '1,25');
          expect(sessao.contando, isFalse);
          for (final item in itens) {
            await sessao.registrar(item, '1.2500');
          }
        };
        await config.recovery.refresh();
        expect(
          socket.sent
              .where((e) => e['event'].endsWith('.progresso'))
              .map((e) => e['Mutation'].single['QuantidadeRetirada']),
          ['0.2500', '0.5000', '1.2500', '1.2500'],
        );
        expect(escritas(), hasLength(1));
        expect(ciencias(), hasLength(1));
      },
    );
    test(
      'histórico alterado sem autorização não abre retirada nem reserva, interno=$interno',
      () async {
        if (interno) usos.add(destino);
        alterada = true;
        reserva.podeRevisar = false;
        await executar(interno);
        expect(vistas, isEmpty);
        expect(solicitacoes, [recibo['Operacao']]);
        expect(registro().arquivo.temRecuperacao, isFalse);
        expect(registro().arquivo.revisaoAdiada.existsSync(), isTrue);
        expect(config.recovery.blocksMutation, isFalse);
        await config.recovery.beforeMutation();
        expect(
          socket.sent.where((e) => e['event'].endsWith('.reservar')),
          isEmpty,
        );
        config.recovery.register(processo, () async {});
        revisada = true;
        registro().agendar();
        await config.recovery.refresh();
        expect(registro().arquivo.temRecuperacao, isFalse);
        expect(registro().arquivo.revisaoAdiada.existsSync(), isFalse);
        expect(escritas(), hasLength(1));
        expect(ciencias(), isEmpty);
      },
    );
  }

  test(
    'perda de autorização na releitura libera a própria reserva sem concluir',
    () async {
      alterada = true;
      aoRevisar = () => reserva.podeRevisar = false;
      await executar();
      expect(socket.sent.last['event'], endsWith('.liberar'));
      expect(ciencias(), isEmpty);
      expect(registro().arquivo.temRecuperacao, isFalse);
      expect(registro().arquivo.revisaoAdiada.existsSync(), isTrue);
      expect(config.recovery.blocksMutation, isFalse);
    },
  );

  test('reserva anterior ou concorrente impede mostrar retiradas', () async {
    reserva.dona = 'outra';
    await expectLater(executar(), throwsA(isA<AppError>()));
    expect(vistas, isEmpty);
    expect(socket.sent.where((e) => e['event'].endsWith('.reservar')), isEmpty);
    config.recovery.register(processo, () async {});
    reserva.dona = null;
    reserva.rejeitarReserva = true;
    await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
    expect(vistas, isEmpty);
    expect(ciencias(), isEmpty);
    expect(escritas(), hasLength(1));
  });

  test('adiamento libera a sessão sem apagar o progresso', () async {
    aceitar = false;
    registrar = (sessao) async {
      await sessao.registrar(sessao.atual.itens.keys.first, '0.0001');
    };
    await executar();
    expect(reserva.dona, isNull);
    expect(socket.sent.last['event'], endsWith('.liberar'));
    expect(ciencias(), isEmpty);
    expect(registro().arquivo.revisaoAdiada.existsSync(), isTrue);
    registrar = null;
    aceitar = true;
    config.recovery.register(processo, () async {});
    registro().agendar();
    await config.recovery.refresh();
    expect(vistas.last.retiradas.values.first, '0.0001');
    expect(ciencias(), hasLength(1));
  });

  test(
    'supervisão assume com usuário próprio e consulta por operação',
    () async {
      aceitar = false;
      await executar();
      final controle = registro();
      config.recovery.register(processo, () async {});
      aceitar = true;
      registro().agendar();
      await config.recovery.refresh();
      await expectLater(
        config.recovery.beforeMutation(),
        throwsA(isA<AppError>()),
      );
      revisada = false;
      alterada = true;
      final supervisor = PendenciaRecuperacao(
        config,
        1,
        71,
        8,
        revisar: revisar,
        confirmarLeitura: confirmarLeitura,
        diretorio: pasta,
      );
      final inicio = socket.sent.length;
      await supervisor.supervisionar((lista) async => lista.single);
      final comandos = socket.sent.skip(inicio);
      for (final consulta in comandos.where((e) => e.containsKey('Where'))) {
        expect(
          consulta['Where'],
          contains(equals({'key': 'Supervisao', 'value': 'S'})),
        );
      }
      expect(comandos.where((e) => e['event'].endsWith('.progresso')), isEmpty);
      expect(ciencias().last['Mutation'].single['CodUsuario'], 8);
      expect(controle.arquivo.temRecuperacao, isFalse);
      expect(avisos, [recibo['Operacao']]);
      expect(supervisor.arquivo.temRecuperacao, isFalse);
    },
  );

  for (final interno in [false, true]) {
    test(
      'reserva encerrada sem progresso antes da primeira leitura, interno=$interno',
      () async {
        if (interno) usos.add(destino);
        aceitar = false;
        registrar = (sessao) async {
          expect(sessao.contando, isTrue);
          expect(sessao.faltamContar, 2);
          final item = sessao.atual.itens.keys.first;
          await sessao.registrar(item, item.retirar);
          expect(sessao.atual.progresso(item)!.retirada, '0.0000');
          await sessao.contar(item, '0.7500');
          expect(sessao.atual.progresso(item)!.retirada, '0.5000');
          expect(sessao.contando, isTrue);
        };
        await config.mutationOperation.run(() async {
          final p = await preparar(interno);
          await p.confirmar(
            antesDeEnviar: () {},
            atualizar: (_) async {
              reserva
                ..dona = 'outra'
                ..dona = null;
            },
          );
        });
        expect(escritas(), hasLength(1));
        expect(ciencias(), isEmpty);
        expect(
          socket.sent.where((e) => e['event'].endsWith('.progresso')),
          hasLength(1),
        );
      },
    );
  }

  PendenciaRecuperacao supervisao() => PendenciaRecuperacao(
    config,
    1,
    71,
    8,
    revisar: revisar,
    confirmarLeitura: confirmarLeitura,
    diretorio: pasta,
  );

  Future<void> perderRespostaSupervisor({bool interno = false}) async {
    if (interno) usos.add(destino);
    aceitar = false;
    await executar(interno);
    // Simula outra estação do supervisor. A pendência do autor permanece separada.
    final responder = socket.respond;
    Get.delete<AppSocketConfig>();
    socket = MemorySocket()..respond = responder;
    config = _Local(socket)..initSocket();
    Get.put(config);
    socket.onconnect('supervisor', null);
    aceitar = true;
    alterada = true;
    perderCiencia = true;
    await expectLater(
      config.mutationOperation.run(
        () => supervisao().supervisionar((lista) async => lista.single),
      ),
      throwsA(isA<AppError>()),
    );
    expect(revisada, isTrue);
    expect(ciencias(), hasLength(1));
    expect(registro().arquivo.revisaoAdiada.existsSync(), isTrue);
    final arquivo = supervisao().arquivo.supervisao;
    final texto = await arquivo.readAsString();
    expect(texto, isNot(contains('SessionId')));
    expect(texto, isNot(contains('VersaoRevisao')));
    expect(jsonDecode(texto)['Chave']['Operacao'], recibo['Operacao']);
    perderCiencia = false;
  }

  for (final interno in [false, true]) {
    for (final perda in [false, true]) {
      test(
        'autor supervisor retoma histórico com sobras, interno=$interno perda=$perda',
        () async {
          if (interno) usos.add(destino);
          aceitar = false;
          await executar(interno);
          final arquivo = registro().arquivo;
          expect(arquivo.revisaoAdiada.existsSync(), isTrue);
          registro().agendar();
          config.recovery.register(processo, () async {});
          aceitar = true;
          alterada = true;
          perderCiencia = perda;
          lerAviso = false;
          if (perda) {
            await expectLater(
              config.recovery.refresh(),
              throwsA(isA<AppError>()),
            );
            expect(revisada, isTrue);
            expect(arquivo.recuperacaoConfirmada.existsSync(), isFalse);
            final dados = jsonDecode(await arquivo.supervisao.readAsString());
            expect(dados['Supervisao'], true);
            expect(dados['Chave']['CodUsuario'], 7);
            expect(dados['Chave']['Operacao'], recibo['Operacao']);
            expect(avisos, isEmpty);
            perderCiencia = false;
            socket.onconnect('outra-sessao', null);
          }
          await expectLater(
            config.recovery.refresh(),
            throwsA(isA<AvisoSupervisaoAdiado>()),
          );
          if (perda) {
            expect(
              socket.sent.last['Where'],
              containsAll([
                {'key': 'Supervisao', 'value': 'S'},
                {'key': 'CodUsuario', 'value': 7},
                {'key': 'Operacao', 'value': recibo['Operacao']},
              ]),
            );
          }
          expect(avisos, [recibo['Operacao']]);
          expect(arquivo.avisoSupervisao.existsSync(), isTrue);
          expect(ciencias().single['Mutation'].single['CodUsuario'], 7);
          expect(escritas(), hasLength(1));
          expect(
            socket.sent.where((e) => e['event'].endsWith('.progresso')),
            isEmpty,
          );

          final responder = socket.respond;
          Get.delete<AppSocketConfig>();
          socket = MemorySocket()..respond = responder;
          config = _Local(socket)..initSocket();
          Get.put(config);
          socket.onconnect('reinicio', null);
          registro().agendar();
          config.recovery.register(processo, () async {});
          lerAviso = true;
          await config.recovery.refresh();
          expect(socket.sent, isEmpty);
          expect(avisos, List.filled(2, recibo['Operacao']));
          expect(arquivo.temRecuperacao, isFalse);
        },
      );
    }
    test(
      'autor supervisor adia o aviso logo após o F11, interno=$interno',
      () async {
        if (interno) usos.add(destino);
        alterada = true;
        lerAviso = false;
        await executar(interno);
        expect(avisos, [recibo['Operacao']]);
        expect(registro().arquivo.avisoSupervisao.existsSync(), isTrue);
        expect(config.recovery.blocksMutation, isTrue);
        config.recovery.register(processo, () async {});
        lerAviso = true;
        final inicio = socket.sent.length;
        await config.recovery.refresh();
        expect(socket.sent, hasLength(inicio));
        expect(ciencias(), hasLength(1));
        expect(escritas(), hasLength(1));
        expect(registro().arquivo.temRecuperacao, isFalse);
      },
    );
  }

  test(
    'retoma a troca do arquivo do autor interrompida antes da ciência',
    () async {
      aceitar = false;
      await executar();
      final arquivo = registro().arquivo;
      final confirmado = arquivo.recuperacaoConfirmada;
      await arquivo.revisaoAdiada.rename(confirmado.path);
      registro().agendar();
      final dados = jsonDecode(await confirmado.readAsString()) as Map;
      // Interrupção após gravar o marcador, antes de renomear para .supervisao.
      dados['Supervisao'] = true;
      await confirmado.writeAsString(jsonEncode(dados), flush: true);
      alterada = true;
      config.recovery.register(processo, () async {});
      await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
      expect(arquivo.supervisao.existsSync(), isTrue);
      expect(confirmado.existsSync(), isFalse);
      expect(ciencias(), isEmpty);
      expect(avisos, isEmpty);
      aceitar = true;
      await config.recovery.refresh();
      expect(
        socket.sent.where((e) => e['event'].endsWith('.resolver')),
        isEmpty,
      );
      expect(avisos, [recibo['Operacao']]);
      expect(ciencias(), hasLength(1));
      expect(escritas(), hasLength(1));
      expect(arquivo.temRecuperacao, isFalse);
    },
  );

  test(
    'F11 remoto sem autorização adia o plano sem impedir outras ações',
    () async {
      aceitar = false;
      await executar();
      final remota = PendenciaRecuperacao(
        config,
        1,
        71,
        7,
        revisar: revisar,
        solicitarSupervisao: (t) async => solicitacoes.add(t.chave['Operacao']),
        confirmarLeitura: confirmarLeitura,
        diretorio: Directory('${pasta.path}/remota'),
      );
      alterada = true;
      reserva.podeRevisar = false;
      reserva.dona = 'outra';
      final inicio = socket.sent.length;
      config.recovery.register(processo, () async {});
      config.recovery.registerReview(processo, remota.revisarRemotas);
      await config.recovery.refresh();
      await config.recovery.beforeMutation();
      expect(solicitacoes, [recibo['Operacao']]);
      expect(remota.arquivo.revisaoAdiada.existsSync(), isTrue);
      expect(reserva.dona, 'outra');
      expect(
        socket.sent.skip(inicio).where((m) => m.containsKey('Mutation')),
        isEmpty,
      );
      expect(config.recovery.blocksMutation, isFalse);
    },
  );

  test(
    'resposta perdida na liberação não transforma incerteza em adiamento',
    () async {
      alterada = true;
      aoRevisar = () => reserva.podeRevisar = false;
      final responder = socket.respond!;
      socket.respond = (body) {
        if (socket.sent.last['event'].endsWith('.liberar')) {
          socket.onclose('transport close');
          return;
        }
        responder(body);
      };
      await expectLater(executar(), throwsA(isA<AppError>()));
      final local = registro().arquivo;
      expect(local.temRecuperacao, isTrue);
      expect(local.revisaoAdiada.existsSync(), isFalse);
      expect(config.recovery.blocksMutation, isTrue);
      socket.onconnect('outra-sessao', null);
      config.recovery.register(processo, () async {});
      await config.recovery.refresh();
      expect(local.temRecuperacao, isFalse);
      expect(local.revisaoAdiada.existsSync(), isTrue);
      expect(ciencias(), isEmpty);
      expect(escritas(), hasLength(1));
      expect(
        socket.sent.where((m) => m['event'].endsWith('.liberar')),
        hasLength(1),
      );
    },
  );

  test(
    'autor supervisor na outra estação retoma ciência sem resposta pelo UUID',
    () async {
      aceitar = false;
      await executar();
      // Simula a abertura do documento em outro processo sem registro do autor.
      final responder = socket.respond;
      Get.delete<AppSocketConfig>();
      socket = MemorySocket()..respond = responder;
      config = _Local(socket)..initSocket();
      Get.put(config);
      socket.onconnect('remota', null);
      final remota = PendenciaRecuperacao(
        config,
        1,
        71,
        7,
        revisar: revisar,
        confirmarLeitura: (tentativa, destino) async {
          expect(tentativa.chave['CodUsuario'], 7);
          avisos.add(tentativa.chave['Operacao'] as String);
          return true;
        },
        diretorio: Directory('${pasta.path}/remota'),
      );
      config.recovery.register(processo, () async {});
      config.recovery.registerReview(processo, remota.revisarRemotas);
      aceitar = true;
      alterada = true;
      perderCiencia = true;
      await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
      expect(remota.arquivo.supervisao.existsSync(), isTrue);
      perderCiencia = false;
      socket.onconnect('nova-remota', null);
      await config.recovery.refresh();
      expect(avisos, [recibo['Operacao']]);
      expect(ciencias(), hasLength(1));
      expect(remota.arquivo.temRecuperacao, isFalse);
      expect(registro().arquivo.revisaoAdiada.existsSync(), isTrue);
    },
  );

  test(
    'autor não recebe aviso de ciência já registrada em outra estação',
    () async {
      aceitar = false;
      await executar();
      config.recovery.register(processo, () async {});
      alterada = true;
      revisada = true;
      registro().agendar();
      await config.recovery.refresh();
      expect(avisos, isEmpty);
      expect(ciencias(), isEmpty);
      expect(registro().arquivo.temRecuperacao, isFalse);
    },
  );

  test(
    'histórico alterado sem sobras continua como revisão comum do autor',
    () async {
      alterada = true;
      previa['Itens'] = [
        for (final grupo in previa['Itens'])
          {...grupo as Map<String, dynamic>, 'QuantidadeRetirar': '0.0000'},
      ];
      for (final grupo in historico) {
        grupo['QuantidadeRetirar'] = '0.0000';
      }
      await executar();
      expect(avisos, isEmpty);
      expect(ciencias(), hasLength(1));
      expect(registro().arquivo.temRecuperacao, isFalse);
    },
  );

  for (final reiniciar in [false, true]) {
    for (final interno in [false, true]) {
      test(
        'ciência do supervisor sem resposta, reinício=$reiniciar interno=$interno',
        () async {
          await perderRespostaSupervisor(interno: interno);
          if (reiniciar) {
            final responder = socket.respond;
            Get.delete<AppSocketConfig>();
            socket = MemorySocket()..respond = responder;
            config = _Local(socket)..initSocket();
            Get.put(config);
            supervisao().agendar();
          }
          final inicio = socket.sent.length;
          final telas = vistas.length;
          config.recovery.register(processo, () async {});
          config.recovery.registerReview(processo, supervisao().revisarRemotas);
          socket.onconnect('sessao-nova', null);
          await config.recovery.refresh();
          final consultas = socket.sent.skip(inicio);
          expect(consultas.where((e) => e.containsKey('Mutation')), isEmpty);
          expect(
            consultas.first['Where'],
            containsAll([
              {'key': 'Supervisao', 'value': 'S'},
              {'key': 'CodUsuario', 'value': 8},
              {'key': 'Operacao', 'value': recibo['Operacao']},
            ]),
          );
          expect(vistas, hasLength(telas));
          expect(supervisao().arquivo.temRecuperacao, isFalse);
          expect(registro().arquivo.revisaoAdiada.existsSync(), isTrue);
          expect(avisos, [recibo['Operacao']]);
        },
      );
    }
  }

  for (final interno in [false, true]) {
    test(
      'aviso persiste após reconexão e novo reinício, interno=$interno',
      () async {
        await perderRespostaSupervisor(interno: interno);
        final arquivo = supervisao().arquivo;
        expect(avisos, isEmpty);
        lerAviso = false;
        config.recovery.register(processo, () async {});
        config.recovery.registerReview(processo, supervisao().revisarRemotas);
        socket.onconnect('apos-queda', null);
        await expectLater(
          config.recovery.refresh(),
          throwsA(isA<AvisoSupervisaoAdiado>()),
        );
        expect(avisos, [recibo['Operacao']]);
        expect(arquivo.supervisao.existsSync(), isFalse);
        expect(arquivo.avisoSupervisao.existsSync(), isTrue);
        expect(arquivo.temRecuperacao, isTrue);
        expect(config.recovery.blocksMutation, isTrue);
        expect(ciencias(), hasLength(1));

        final responder = socket.respond;
        Get.delete<AppSocketConfig>();
        socket = MemorySocket()..respond = responder;
        config = _Local(socket)..initSocket();
        Get.put(config);
        socket.onconnect('reinicio', null);
        final pendente = supervisao()..agendar();
        config.recovery.register(processo, () async {});
        config.recovery.registerReview(processo, pendente.revisarRemotas);
        await expectLater(
          config.recovery.refresh(),
          throwsA(isA<AvisoSupervisaoAdiado>()),
        );
        expect(arquivo.avisoSupervisao.existsSync(), isTrue);
        expect(socket.sent, isEmpty);
        lerAviso = true;
        await config.recovery.refresh();
        expect(avisos, List.filled(3, recibo['Operacao']));
        expect(arquivo.temRecuperacao, isFalse);
        expect(registro().arquivo.revisaoAdiada.existsSync(), isTrue);
        expect(socket.sent.where((e) => e.containsKey('Mutation')), isEmpty);
        expect(socket.sent.single['Where'], hasLength(3));
        config.recovery.invalidate();
        await config.recovery.refresh();
        expect(avisos, hasLength(3));
      },
    );
  }

  test('encerra durante o aviso após ciência imediata e retoma sem repetir a operação', () async {
    aceitar = false;
    await executar();
    config.recovery.register(processo, () async {});
    aceitar = true;
    registro().agendar();
    await config.recovery.refresh();
    await expectLater(
      config.recovery.beforeMutation(),
      throwsA(isA<AppError>()),
    );
    revisada = false;
    alterada = true;
    final supervisor = PendenciaRecuperacao(
      config,
      1,
      71,
      8,
      revisar: revisar,
      diretorio: pasta,
      confirmarLeitura: (_, _) async {
        expect(supervisao().arquivo.avisoSupervisao.existsSync(), isTrue);
        throw StateError('tela interrompida');
      },
    );
    await expectLater(
      supervisor.supervisionar((lista) async => lista.single),
      throwsStateError,
    );
    final total = ciencias().length;
    final responder = socket.respond;
    Get.delete<AppSocketConfig>();
    socket = MemorySocket()..respond = responder;
    config = _Local(socket)..initSocket();
    Get.put(config);
    socket.onconnect('volta', null);
    supervisao().agendar();
    config.recovery.register(processo, () async {});
    await config.recovery.refresh();
    expect(avisos, [recibo['Operacao']]);
    expect(total, 2);
    expect(socket.sent, isEmpty);
    expect(supervisao().arquivo.temRecuperacao, isFalse);
  });

  test(
    'supervisão sem histórico ou com plano divergente mantém a pendência',
    () async {
      await perderRespostaSupervisor();
      semPlano = true;
      config.recovery.register(processo, () async {});
      socket.onconnect('supervisor-novo', null);
      await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
      expect(supervisao().arquivo.temRecuperacao, isTrue);
      semPlano = false;
      historico.first['Item'] = '00050';
      await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
      expect(supervisao().arquivo.temRecuperacao, isTrue);
      expect(ciencias(), hasLength(1));
      historico.first['Item'] = '00003';
      await config.recovery.refresh();
      expect(supervisao().arquivo.temRecuperacao, isFalse);
    },
  );

  test('supervisão não perde a pendência ao receber recusa ou histórico sem reserva', () async {
    await perderRespostaSupervisor();
    final responder = socket.respond;
    socket.respond = (body) => socket.reply(body, {
      'Error': ['[50090] Sem permissão para supervisionar.'],
    });
    config.recovery.register(processo, () async {});
    socket.onconnect('nova', null);
    await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
    expect(supervisao().arquivo.temRecuperacao, isTrue);
    expect(config.recovery.blocksMutation, isTrue);
    socket.respond = responder;
    ajusteRevisao['TeveReserva'] = false;
    await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
    expect(supervisao().arquivo.temRecuperacao, isTrue);
    ajusteRevisao.clear();
    await config.recovery.refresh();
    expect(supervisao().arquivo.temRecuperacao, isFalse);
    expect(ciencias(), hasLength(1));
    expect(escritas(), isEmpty);
  });

  test(
    'ciência supervisionada não aplicada exige nova confirmação explícita',
    () async {
      await perderRespostaSupervisor();
      revisada = false;
      aceitar = false;
      config.recovery.register(processo, () async {});
      socket.onconnect('supervisor-novo', null);
      await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
      expect(supervisao().arquivo.temRecuperacao, isTrue);
      expect(ciencias(), hasLength(1));
      aceitar = true;
      await config.recovery.refresh();
      expect(ciencias(), hasLength(2));
      expect(supervisao().arquivo.temRecuperacao, isFalse);
      expect(escritas(), isEmpty);
    },
  );

  for (final alteracao in [
    {
      'TeveReserva': false,
      'Retiradas': [
        for (final codigo in [5, 6])
          {
            'CodProduto': codigo,
            'CodUnidadeMedida': 'UN',
            'QuantidadeRetirada': '0.2500',
          },
      ],
    },
    {'TeveReserva': null},
    {'TeveReserva': 1},
    {'TeveReserva': false, 'EmUso': true, 'SegundosReserva': 1},
    {'VersaoRevisao': 'a' * 64},
    {'SegundosReserva': 1},
    {'SegundosReserva': -1},
    {'SegundosReserva': '0'},
    {'SegundosReserva': 121, 'EmUso': true},
    {'SegundosReserva': 0, 'EmUso': true},
    {'PodeRevisar': 1},
    {'PodeRevisar': null},
    {'EmUso': false, 'MinhaSessao': true},
    {'Retiradas': []},
    for (final qtd in ['1.2501', '0', '-1.0000', '0.00001'])
      {
        'Retiradas': [
          for (final codigo in [5, 6])
            {
              'CodProduto': codigo,
              'CodUnidadeMedida': 'UN',
              'QuantidadeRetirada': qtd,
            },
        ],
      },
    {
      'Retiradas': [
        for (final codigo in [5, 5])
          {
            'CodProduto': codigo,
            'CodUnidadeMedida': 'UN',
            'QuantidadeRetirada': '0.0000',
          },
      ],
    },
  ]) {
    test('recusa revisão incompleta ou inválida $alteracao', () async {
      ajusteRevisao.addAll(alteracao);
      await expectLater(executar(), throwsA(isA<AppError>()));
      expect(vistas, isEmpty);
      expect(ciencias(), isEmpty);
      expect(registro().arquivo.temRecuperacao, isTrue);
    });
  }

  test(
    'outra estação identifica o plano pelo operador e exige ciência',
    () async {
      aceitar = false;
      await executar();
      final responder = socket.respond;
      final origem = registro().arquivo;
      Get.delete<AppSocketConfig>();
      socket = MemorySocket()..respond = responder;
      config = _Local(socket)..initSocket();
      Get.put(config);
      socket.onconnect('outra-estacao', null);
      final outra = PendenciaRecuperacao(
        config,
        1,
        71,
        7,
        revisar: revisar,
        confirmarLeitura: confirmarLeitura,
        diretorio: Directory('${pasta.path}/outra'),
      );
      config.recovery.register(processo, () async {});
      config.recovery.registerReview(processo, outra.revisarRemotas);
      expect(config.recovery.blocksMutation, isTrue);
      await config.recovery.refresh();
      expect(outra.arquivo.revisaoAdiada.existsSync(), isTrue);
      expect(origem.revisaoAdiada.existsSync(), isTrue);
      expect(config.recovery.blocksMutation, isFalse);
      aceitar = true;
      outra.agendar();
      await config.recovery.refresh();
      expect(origem.revisaoAdiada.existsSync(), isTrue);
      expect(outra.arquivo.revisaoAdiada.existsSync(), isFalse);
      expect(escritas(), isEmpty);
      expect(ciencias().single['Session'], 'outra-estacao');
      registro().agendar();
      await config.recovery.refresh();
      expect(vistas, hasLength(3));
      expect(registro().arquivo.temRecuperacao, isFalse);
      expect(ciencias(), hasLength(1));
      expect(
        socket.sent
            .where((e) => e['event'].endsWith('.revisao'))
            .firstWhere((e) => e['Where'].length == 3)['Where'],
        [
          {'key': 'CodEmpresa', 'value': 1},
          {'key': 'CodSepararEstoque', 'value': 71},
          {'key': 'CodUsuario', 'value': 7},
        ],
      );
    },
  );

  test(
    'V30 sem plano exige revisão manual local, sem inventar retiradas',
    () async {
      perder = true;
      await expectLater(executar(), throwsA(isA<AppError>()));
      final arquivo = registro().arquivo.recuperacao;
      final dados = jsonDecode(await arquivo.readAsString()) as Map;
      for (final k in ['Versao', 'Itens', 'ComIdentidade']) {
        dados.remove(k);
      }
      await arquivo.writeAsString(jsonEncode(dados));
      semPlano = true;
      config.recovery.register(processo, () async {});
      socket.onconnect('nova', null);
      await config.recovery.refresh();
      expect(vistas.single.itens, isEmpty);
      expect(vistas.single.destino, isNotNull);
      expect(ciencias(), isEmpty);
      expect(registro().arquivo.temRecuperacao, isFalse);
    },
  );

  for (final diferenca in <Map<String, dynamic>>[
    {'Item': '00004'},
    {'Item': null},
    {'Item': '1'},
    {'Item': '00000'},
    {'CodProduto': 9},
    {'CodUnidadeMedida': 'CX'},
    {'QuantidadeRecuperar': '3.0001'},
    {'QuantidadeRetirar': '1.2499'},
    {'QuantidadeRecuperar': 3.0},
    {'QuantidadeRetirar': '0.0000'},
    {'Extra': 0},
  ]) {
    test(
      'bloqueia histórico incompatível mesmo com total correto $diferenca',
      () async {
        historico.first.addAll(diferenca);
        await expectLater(executar(), throwsA(isA<AppError>()));
        expect(ciencias(), isEmpty);
        expect(vistas, isEmpty);
        expect(registro().arquivo.temRecuperacao, isTrue);
        expect(config.recovery.blocksMutation, isTrue);
      },
    );
  }
  test(
    'mudança enquanto a grade está aberta exige revisão do histórico',
    () async {
      aoRevisar = () {
        alterada = true;
      };
      await expectLater(executar(), throwsA(isA<AppError>()));
      expect(ciencias(), isEmpty);
      expect(registro().arquivo.temRecuperacao, isTrue);
      config.recovery.register(processo, () async {});
      await config.recovery.refresh();
      expect(vistas.map((v) => v.alterada), [false, true]);
      expect(ciencias(), hasLength(1));
      expect(escritas(), hasLength(1));
    },
  );

  test('ciência em outra janela dispensa nova mutação', () async {
    aoRevisar = () {
      revisada = true;
    };
    await executar();
    expect(ciencias(), isEmpty);
    expect(registro().arquivo.temRecuperacao, isFalse);
  });

  test('quebra de sessão durante revisão impede ciência antiga', () async {
    aoRevisar = () {
      socket.onclose('transport close');
    };
    await expectLater(executar(), throwsA(isA<AppError>()));
    expect(ciencias(), isEmpty);
    expect(registro().arquivo.temRecuperacao, isTrue);
    aoRevisar = null;
    config.recovery.register(processo, () async {});
    reserva.dona = null;
    socket.onconnect('reconectado', null);
    await config.recovery.refresh();
    expect(ciencias().single['Session'], 'reconectado');
    expect(escritas(), hasLength(1));
  });

  test(
    '500 produtos em ordem diferente preservam precisão e itens sem ajuste',
    () async {
      for (var i = 7; i <= 504; i++) {
        final grupo = {
          ...produto,
          'CodProduto': i,
          'QuantidadeRecuperar': '0.0000',
          'QuantidadeRetirar': i == 504 ? '99999999999999.9999' : '0.0000',
        };
        previa['Itens'].add(grupo);
        historico.add({...grupo, 'Item': null});
      }
      historico = historico.reversed.toList();
      await executar();
      expect(vistas.single.itens, hasLength(500));
      expect(vistas.single.itens.keys.first.retirar, '99999999999999.9999');
      expect(ciencias(), hasLength(1));
    },
  );

  test('troca de identidade após adiar mantém pendência', () async {
    aceitar = false;
    await executar();
    historico.first['Item'] = '00005';
    config.recovery.register(processo, () async {});
    aceitar = true;
    registro().agendar();
    await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
    expect(registro().arquivo.temRecuperacao, isTrue);
    expect(ciencias(), isEmpty);
  });
  test('recibo de ciência divergente exige reconsulta', () async {
    ajusteCiencia = {'CodUsuario': 8};
    await expectLater(executar(), throwsA(isA<AppError>()));
    expect(registro().arquivo.temRecuperacao, isTrue);
    expect(config.recovery.blocksMutation, isTrue);
  });
  test('não aceita plano ausente na versão atual', () async {
    semPlano = true;
    await expectLater(executar(), throwsA(isA<AppError>()));
    expect(registro().arquivo.temRecuperacao, isTrue);
    expect(ciencias(), isEmpty);
  });

  for (final ordem in [
    [0, 1, 2],
    [0, 2, 1],
    [1, 0, 2],
    [1, 2, 0],
    [2, 0, 1],
    [2, 1, 0],
  ]) {
    test('ordem $ordem usa item numérico no mesmo percurso', () async {
      usos = [
        for (final i in ordem) [velho, origem, destino][i],
      ];
      await executar(true);
      expect(
        escritas().single['Mutation'].single['ItemCarrinhoPercursoOrigem'],
        '00009',
      );
    });
    test('reutilização $ordem bloqueia destino antigo', () async {
      usos = [
        for (final i in ordem)
          [
            origem,
            destino,
            {...destino, 'Item': '11', 'CodOrigem': 72},
          ][i],
      ];
      await expectLater(executar(true), throwsA(isA<AppError>()));
      expect(escritas(), isEmpty);
    });
  }
  for (final campo in <Map<String, dynamic>>[
    {'Operacao': 'outra'},
    {'ItensRecuperados': 0},
    {'ItensRecuperados': 1},
    {'CodSepararEstoqueOrigem': 99},
    {'ItensRecuperados': 100000},
    {'ItensRecuperados': 1.5},
    {'CodCarrinhoPercursoOrigem': 32},
    {'ItemCarrinhoPercursoOrigem': '9'},
    {'ItemCarrinhoPercurso': '00011'},
    {'extra': 1},
  ]) {
    test('recibo inválido $campo exige revisão', () async {
      usos.add(destino);
      ajuste = campo;
      await expectLater(executar(true), throwsA(isA<AppError>()));
      expect(config.recovery.needsRefresh, isTrue);
      expect(escritas(), hasLength(1));
    });
  }
  for (final codigo in ['50090', '50092']) {
    test('recusa $codigo sem fallback', () async {
      erro = '[$codigo] Recuperação recusada.';
      await expectLater(executar(), throwsA(isA<AppError>()));
      expect(escritas(), hasLength(1));
    });
  }
  group('F11 em AGUARDANDO', () {
    setUp(() {
      situacao = 'AGUARDANDO';
      usos = [velho];
    });
    test('omite destino, mantém origem e relê o percurso do recibo', () async {
      await executar();
      final pedido = escritas().single;
      expect(pedido['event'], endsWith(' separacao.carrinho.recuperar'));
      final m = pedido['Mutation'].single;
      expect(m, {
        'CodEmpresa': 1,
        'CodSepararEstoque': 71,
        'CodCarrinho': 4,
        'CodUsuario': 7,
        'VersaoCarrinho': versao,
        'CodSepararEstoqueOrigem': 71,
        'VersaoPrevia': 'FE' * 32,
        'SessionId': 'operador',
        'Operacao': isA<String>().having((v) => v.length, 'tamanho', 36),
        'CodCarrinhoPercursoOrigem': 33,
        'ItemCarrinhoPercursoOrigem': '00009',
      });
      final leituras = socket.sent
          .skipWhile((e) => !e.containsKey('Mutation'))
          .skip(1);
      expect(
        leituras.first['Where'],
        containsAll([
          {'key': 'CodCarrinhoPercurso', 'operator': '=', 'value': 31},
          {'key': 'Item', 'operator': '=', 'value': '00010'},
        ]),
      );
      expect(
        leituras.map((e) => e['event']),
        containsAllInOrder([
          endsWith('carrinho.percurso.select'),
          endsWith('.revisao'),
          endsWith('.revisao'),
          endsWith('.revisar'),
        ]),
      );
      expect(config.recovery.needsRefresh, isFalse);
    });
    test(
      'aceita reutilizar o percurso da origem com um novo estágio',
      () async {
        usos = [origem];
        await executar();
        final m = escritas().single['Mutation'].single;
        expect(m.containsKey('CodCarrinhoPercurso'), isFalse);
        expect(m['CodCarrinhoPercursoOrigem'], 31);
        expect(config.recovery.needsRefresh, isFalse);
      },
    );
    test('F11 interno exige separação já iniciada', () async {
      usos.add(destino);
      await expectLater(executar(true), throwsA(isA<AppError>()));
      expect(escritas(), isEmpty);
    });
    test('sem histórico cancelado não envia comando', () async {
      usos.clear();
      await expectLater(executar(), throwsA(isA<AppError>()));
      expect(escritas(), isEmpty);
    });
    test('recusa sem saldo mantém o documento e não tenta F4', () async {
      erro = '[50090] Nenhum item com saldo.';
      await expectLater(executar(), throwsA(isA<AppError>()));
      expect(situacao, 'AGUARDANDO');
      expect(
        escritas().single['event'],
        endsWith(' separacao.carrinho.recuperar'),
      );
    });
    test('conflito de percurso preserva a origem sem nova abertura', () async {
      erro = '[50092] Percurso já registrado. Revise o histórico da separação.';
      await expectLater(
        executar(),
        throwsA(isA<AppError>().having((e) => e.identifier, 'código', '50092')),
      );
      expect(situacao, 'AGUARDANDO');
      expect(usos.single, velho);
      expect(
        escritas().single['event'],
        endsWith(' separacao.carrinho.recuperar'),
      );
    });
    test(
      'perda de resposta bloqueia repetição mesmo após reconectar',
      () async {
        perder = true;
        var releituras = 0;
        config.recovery.register(processo, () async {
          await processo.cabecalho();
          await processo.exigirAberto(31);
          releituras++;
        });
        await expectLater(executar(), throwsA(isA<AppError>()));
        expect(config.recovery.needsRefresh, isTrue);
        socket.onconnect('nova', null);
        await expectLater(executar(), throwsA(isA<AppError>()));
        expect(releituras, greaterThan(0));
        expect(escritas(), hasLength(1));
      },
    );
    for (final codigo in [null, 0, -1, '31', 31.0, 32]) {
      test(
        'percurso inválido ou divergente no recibo ($codigo) exige revisão',
        () async {
          ajuste = {'CodCarrinhoPercurso': codigo};
          await expectLater(executar(), throwsA(isA<AppError>()));
          expect(config.recovery.needsRefresh, isTrue);
          expect(escritas(), hasLength(1));
        },
      );
    }
    test('recibo não pode indicar a própria origem cancelada', () async {
      ajuste = {'CodCarrinhoPercurso': 33, 'ItemCarrinhoPercurso': '00009'};
      await expectLater(executar(), throwsA(isA<AppError>()));
      expect(
        socket.sent.last['event'],
        endsWith(' separacao.carrinho.recuperar'),
      );
      expect(config.recovery.needsRefresh, isTrue);
    });
    test('cabeçalho ainda AGUARDANDO após o recibo exige revisão', () async {
      manterAguardando = true;
      await expectLater(executar(), throwsA(isA<AppError>()));
      expect(config.recovery.needsRefresh, isTrue);
      expect(escritas(), hasLength(1));
    });
  });
  test('mudança de situação durante a seleção exige nova ação', () async {
    await expectLater(
      processo.prepararRecuperacao(
        revisar: revisar,
        confirmarLeitura: confirmarLeitura,
        socket: config,
        carrinho: 4,
        usuario: 7,
        situacaoEsperada: 'AGUARDANDO',
      ),
      throwsA(isA<AppError>()),
    );
    expect(escritas(), isEmpty);
  });
  test('falha após recibo exige revisão', () async {
    falharLeitura = true;
    await expectLater(executar(), throwsA(isA<AppError>()));
    expect(config.recovery.needsRefresh, isTrue);
    expect(escritas(), hasLength(1));
  });

  test('cada confirmação usa UUID novo, mesmo com recusa anterior', () async {
    erro = '[50090] Nenhum grupo elegível.';
    await expectLater(executar(), throwsA(isA<AppError>()));
    erro = '';
    await executar();
    expect(
      escritas().map((e) => e['Mutation'].single['Operacao']).toSet(),
      hasLength(2),
    );
  });
  test('origem em outro percurso usa sua própria chave', () async {
    usos = [destino, velho];
    await executar(true);
    expect(
      escritas().single['Mutation'].single['CodCarrinhoPercursoOrigem'],
      33,
    );
  });
  test(
    'origem e destino de documentos diferentes no mesmo percurso são inválidos',
    () async {
      usos = [
        {...origem, 'CodOrigem': 72},
      ];
      await expectLater(executar(), throwsA(isA<AppError>()));
      expect(escritas(), isEmpty);
    },
  );

  for (final interno in [false, true]) {
    test(
      'outra SE cancelada usa as duas chaves e a versão da prévia interno=$interno',
      () async {
        usos = [
          {...velho, 'CodOrigem': 70},
          if (interno) destino,
        ];
        if (!interno) situacao = 'AGUARDANDO';
        await executar(interno);
        final where =
            socket.sent.singleWhere(
                  (e) => e['event'].endsWith('.previa'),
                )['Where']
                as List;
        final chaves = {for (final e in where) e['key']: e['value']};
        expect(chaves, {
          'CodEmpresa': 1,
          'CodSepararEstoque': 71,
          'CodUsuario': 7,
          'CodCarrinho': 4,
          'CodSepararEstoqueOrigem': 70,
          'CodCarrinhoPercursoOrigem': 33,
          'ItemCarrinhoPercursoOrigem': '00009',
          'VersaoCarrinho': versao,
          if (interno) ...{
            'CodCarrinhoPercurso': 31,
            'ItemCarrinhoPercurso': '00010',
          },
        });
        final m = escritas().single['Mutation'].single;
        expect(m, {
          ...chaves,
          'Operacao': isA<String>(),
          'SessionId': 'operador',
          'VersaoPrevia': 'FE' * 32,
        });
        expect(registro().arquivo.temRecuperacao, isFalse);
      },
    );
    test('confirmação única da prévia interno=$interno', () async {
      usos = [
        {...velho, 'CodOrigem': 70},
        if (interno) destino,
      ];
      final p = await preparar(interno);
      expect(escritas(), isEmpty);
      expect(p.previa.retiradas, 2);
      expect(p.previa.total, 2);
      Future<void> enviar() =>
          p.confirmar(antesDeEnviar: () {}, atualizar: (_) async {});
      await enviar();
      await expectLater(enviar(), throwsA(isA<AppError>()));
      expect(escritas(), hasLength(1));
    });
    for (final sucesso in [true, false]) {
      test(
        'resolver em nova sessão sem reenvio interno=$interno aplicado=$sucesso',
        () async {
          usos = [
            {...velho, 'CodOrigem': 70},
            if (interno) destino,
          ];
          perder = true;
          aplicada = sucesso;
          await expectLater(executar(interno), throwsA(isA<AppError>()));
          final arquivo = registro().arquivo;
          expect(arquivo.temRecuperacao, isTrue);
          final texto = await arquivo.recuperacao.readAsString();
          expect(texto, isNot(contains('SessionId')));
          expect(texto, isNot(contains('VersaoPrevia')));
          var leituras = 0;
          config.recovery.register(processo, () async {
            leituras++;
          });
          socket.onconnect('nova', null);
          await config.recovery.refresh();
          expect(leituras, greaterThanOrEqualTo(2));
          expect(arquivo.temRecuperacao, isFalse);
          expect(escritas(), hasLength(1));
          final resolver = socket.sent.singleWhere(
            (e) => e['event'].endsWith('.resolver'),
          );
          expect(resolver['Session'], 'nova');
          expect(resolver['Mutation'].single, {
            'CodEmpresa': 1,
            'CodSepararEstoque': 71,
            'CodUsuario': 7,
            'CodCarrinho': 4,
            'Operacao': recibo['Operacao'],
          });
          await expectLater(
            config.recovery.beforeMutation(),
            throwsA(isA<AppError>()),
          );
          expect(config.recovery.blocksMutation, isFalse);
        },
      );
    }
  }
  test('resolução após reinício confere a origem antes de liberar', () async {
    perder = true;
    await expectLater(executar(), throwsA(isA<AppError>()));
    final responder = socket.respond;
    Get.delete<AppSocketConfig>();
    socket = MemorySocket()..respond = responder;
    config = _Local(socket)..initSocket();
    Get.put(config);
    socket.onconnect('apos-reinicio', null);
    config.recovery.register(processo, () async {});
    registro().agendar();
    recibo['CodSepararEstoqueOrigem'] = 76;
    await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
    expect(registro().arquivo.temRecuperacao, isTrue);
    recibo['CodSepararEstoqueOrigem'] = 71;
    await config.recovery.refresh();
    expect(registro().arquivo.temRecuperacao, isFalse);
    expect(escritas(), isEmpty);
  });
  test('confirmação recebida impede aceitar resolução negativa', () async {
    falharLeitura = true;
    await expectLater(executar(), throwsA(isA<AppError>()));
    expect(registro().arquivo.recuperacaoConfirmada.existsSync(), isTrue);
    aplicada = false;
    config.recovery.register(processo, () async {});
    await expectLater(config.recovery.refresh(), throwsA(isA<AppError>()));
    expect(config.recovery.blocksMutation, isTrue);
    expect(registro().arquivo.temRecuperacao, isTrue);
  });
  test('mudança de sessão com prévia aberta descarta confirmação', () async {
    final p = await preparar();
    socket.onclose('transport close');
    socket.onconnect('outra', null);
    await expectLater(
      p.confirmar(antesDeEnviar: () {}, atualizar: (_) async {}),
      throwsA(isA<AppError>()),
    );
    expect(escritas(), isEmpty);
  });
  test('somente excedentes não permite confirmar', () async {
    previa['Itens'] = [
      {...produto, 'QuantidadeRecuperar': '0.0000'},
    ];
    final p = await preparar();
    expect(p.previa.total, 0);
    await expectLater(
      p.confirmar(antesDeEnviar: () {}, atualizar: (_) async {}),
      throwsA(isA<AppError>()),
    );
    expect(escritas(), isEmpty);
  });
  for (final troca in <Map<String, dynamic>>[
    {'VersaoPrevia': 'ab' * 32},
    {'Itens': []},
    {
      'Itens': [produto, produto],
    },
    {
      'Itens': [
        {...produto, 'QuantidadeRecuperar': 3},
      ],
    },
    {
      'Itens': [
        {...produto, 'QuantidadeRetirar': '-1.0000'},
      ],
    },
    {
      'Itens': [
        {...produto, 'CodProduto': 0},
      ],
    },
    {
      'Itens': [
        {...produto, 'CodUnidadeMedida': ''},
      ],
    },
    {
      'Itens': [
        {...produto, 'QuantidadeRecuperar': '0.00001'},
      ],
    },
    {'Extra': true},
  ]) {
    test('recusa prévia inválida $troca', () async {
      previa.addAll(troca);
      await expectLater(executar(), throwsA(isA<AppError>()));
      expect(escritas(), isEmpty);
    });
  }

  test(
    'recibo da abertura em AGUARDANDO não pode mudar após confirmação',
    () async {
      situacao = 'AGUARDANDO';
      usos = [
        {...velho, 'CodOrigem': 70},
      ];
      falharLeitura = true;
      await expectLater(executar(), throwsA(isA<AppError>()));
      final arquivo = registro().arquivo;
      expect(arquivo.recuperacaoConfirmada.existsSync(), isTrue);
      recibo['CodCarrinhoPercurso'] = 99;
      config.recovery.register(processo, () async {});
      await expectLater(
        config.recovery.refresh(),
        throwsA(isA<AppError>().having((e) => e.identifier, 'código', '50092')),
      );
      expect(arquivo.temRecuperacao, isTrue);
      recibo['CodCarrinhoPercurso'] = 31;
      falharLeitura = false;
      await config.recovery.refresh();
      expect(arquivo.temRecuperacao, isFalse);
    },
  );

  test(
    'prévia de outra separação que mudou não inicia o destino nem repete',
    () async {
      situacao = 'AGUARDANDO';
      usos = [
        {...velho, 'CodOrigem': 70},
      ];
      final p = await preparar();
      erro = '[50092] Previa de recuperacao alterada.';
      await expectLater(
        p.confirmar(
          antesDeEnviar: () {},
          atualizar: (_) async {
            fail('não deve abrir');
          },
        ),
        throwsA(isA<AppError>()),
      );
      expect(situacao, 'AGUARDANDO');
      expect(registro().arquivo.temRecuperacao, isFalse);
      expect(escritas(), hasLength(1));
    },
  );
  test(
    'o operador pode desistir antes do envio sem deixar pendência',
    () async {
      final p = await preparar();
      await expectLater(
        p.confirmar(
          antesDeEnviar: () {
            throw AppError('A tela mudou.');
          },
          atualizar: (_) async {},
        ),
        throwsA(isA<AppError>()),
      );
      expect(registro().arquivo.temRecuperacao, isFalse);
      expect(escritas(), isEmpty);
    },
  );
  for (final uso in [
    {'Origem': 'CO'},
    {'Situacao': 'SEPARADO'},
    {'CodOrigem': 0},
  ]) {
    test(
      'não busca outro uso mais antigo quando o último é inválido $uso',
      () async {
        usos = [
          velho,
          {...origem, ...uso},
        ];
        await expectLater(preparar(), throwsA(isA<AppError>()));
        expect(
          socket.sent.where((e) => e['event'].endsWith('.previa')),
          isEmpty,
        );
        expect(escritas(), isEmpty);
      },
    );
  }
}
