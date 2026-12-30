import 'dart:convert';

import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/app/bloqueios_f11.dart';
import 'package:app_expedicao/src/service/pendencia_exclusao_qe.dart';
import 'package:app_expedicao/src/service/usuario_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../app/app_socket_recovery_test.dart' show MemorySocket;
import '../app/socket_retomada.dart';
import '../model/cancelamento_quebra_test.dart' show criar;

void main() {
  late MemorySocket io;
  late SocketRetomada api;
  const doc = {'CodEmpresa': 1, 'CodSepararEstoque': 55};
  final erro = throwsA(isA<AppError>());
  setUp(() {
    io = MemorySocket();
    api = SocketRetomada(io)..initSocket();
    io.onconnect('atual', null);
    Get.put<AppSocketConfig>(api);
  });
  tearDown(() => Get.reset());

  test(
    'SE e CO revalidam perfil único e setor da etapa na reconexão',
    () async {
      final perfil = <String, dynamic>{
        'CodEmpresa': 1,
        'CodUsuario': 8,
        'Ativo': 'S',
        'NomeUsuario': 'A',
        for (final k in [
          'PermiteSepararForaSequencia',
          'VisualizaTodasSeparacoes',
          'PermiteConferirForaSequencia',
          'VisualizaTodasConferencias',
          'SalvaCarrinhoOutroUsuario',
          'EditaCarrinhoOutroUsuario',
          'ExcluiCarrinhoOutroUsuario',
        ])
          k: 'N',
      };
      Future<bool> consultar(List<Map> rows) async {
        io.respond = (p) {
          expect(
            p['Where'],
            contains(
              equals({'key': 'CodEmpresa', 'operator': '=', 'value': 1}),
            ),
          );
          io.reply(p, {'Data': rows});
        };
        return await UsuarioService.selectConsulta(8, codEmpresa: 1) != null;
      }

      expect(await consultar([perfil]), isTrue);
      final inicial = await UsuarioService.selectConsulta(8, codEmpresa: 1);
      api.recovery.register(io, () async {});
      api.recovery.revalidarPerfil = () =>
          UsuarioService.revalidar(inicial!, separacao: true);
      api.recovery.invalidate();
      perfil['EditaCarrinhoOutroUsuario'] = 'S';
      await expectLater(api.recovery.refresh(), erro);
      expect(api.recovery.blocksMutation, isTrue);
      perfil['EditaCarrinhoOutroUsuario'] = 'N';
      perfil['CodSetorEstoque'] = 3;
      await expectLater(api.recovery.refresh(), erro);
      perfil['CodSetorEstoque'] = 0;
      await api.recovery.refresh();
      expect(api.recovery.needsRefresh, isFalse);
      api.recovery.revalidarPerfil = () =>
          UsuarioService.revalidar(inicial!, separacao: false);
      api.recovery.invalidate();
      perfil['CodSetorConferencia'] = 2;
      await expectLater(api.recovery.refresh(), erro);
      expect(api.recovery.blocksMutation, isTrue);
      perfil['CodSetorConferencia'] = 0;
      perfil['CodSetorEstoque'] = 7;
      await api.recovery.refresh();
      expect(api.recovery.needsRefresh, isFalse);
      expect(await consultar([perfil, perfil]), isFalse);
      for (final k in ['CodEmpresa', 'CodUsuario', 'Ativo']) {
        expect(
          await consultar([
            {...perfil, k: k == 'Ativo' ? 'N' : 2},
          ]),
          isFalse,
        );
      }
    },
  );

  test(
    'F11 protege somente o carrinho e o fechamento, reconsulta sem aviso',
    () async {
      final regras = BloqueiosF11(
        api,
        1,
        55,
        (p, i) => p == 20 && i == '00002' ? 9 : null,
      );
      final dados = <String, dynamic>{
        ...doc,
        'FechamentoBloqueado': true,
        'CarrinhosBloqueados': [9],
      };
      io.respond = (p) => io.reply(p, {
        'Data': [dados],
      });
      await regras.autorizar('separar.update', [doc]);
      expect(io.sent, isEmpty);
      await regras.autorizar('separacao.item.bipar', [
        {...doc, 'CodCarrinho': 8},
      ]);
      await expectLater(regras.autorizar('separacao.finalizar', [doc]), erro);
      await expectLater(
        regras.autorizar('separacao.item.delete', [
          {...doc, 'CodCarrinhoPercurso': 20, 'ItemCarrinhoPercurso': '00002'},
        ]),
        erro,
      );
      dados['FechamentoBloqueado'] = false;
      dados['CarrinhosBloqueados'] = [];
      await regras.autorizar('separacao.finalizar', [doc]);
      dados['CodEmpresa'] = 2;
      await expectLater(regras.consultar(), erro);
      expect(regras.restrito(9), isTrue);
      expect(io.sent.every((e) => !e.containsKey('Mutation')), isTrue);
    },
  );

  test('F11 recusa códigos fora do intervalo do servidor', () async {
    const maximo = 2147483647;
    io.respond = (b) => io.reply(b, {
      'Data': [
        {
          ...doc,
          'FechamentoBloqueado': false,
          'CarrinhosBloqueados': [9],
        },
      ],
    });
    for (final id in [-1, 0, maximo + 1]) {
      await expectLater(
        BloqueiosF11(api, id, 55, (_, _) => null).consultar(),
        erro,
      );
      await expectLater(
        BloqueiosF11(api, 1, id, (_, _) => null).consultar(),
        erro,
      );
    }
    expect(io.sent, isEmpty);
    final regras = BloqueiosF11(api, 1, 55, (_, _) => maximo + 1);
    for (final id in [-1, 0, maximo + 1]) {
      await expectLater(
        regras.autorizar('separacao.item.bipar', [
          {...doc, 'CodCarrinho': id},
        ]),
        erro,
      );
    }
    await expectLater(
      regras.autorizar('separacao.item.delete', [
        {...doc, 'CodCarrinhoPercurso': 20, 'ItemCarrinhoPercurso': '00002'},
      ]),
      erro,
    );
    await regras.autorizar('separacao.item.bipar', [
      {...doc, 'CodCarrinho': maximo},
    ]);
    expect(io.sent.every((e) => !e.containsKey('Mutation')), isTrue);
  });

  test('F11 só libera com envelope e lista de bloqueios coerentes', () async {
    final regras = BloqueiosF11(api, 1, 55, (_, _) => null);
    final livre = {
      ...doc,
      'FechamentoBloqueado': false,
      'CarrinhosBloqueados': <int>[],
    };
    void responder(Map linha) {
      io.respond = (b) => io.reply(b, {
        'Data': [linha],
      });
    }

    for (final chave in ['Session', 'ResponseIn']) {
      for (final valor in [null, 'divergente']) {
        responder(livre);
        await regras.consultar();
        expect(regras.restrito(9), isFalse);
        io.respond = (b) => io.replyRaw(
          b,
          jsonEncode({
            for (final k in ['Session', 'ResponseIn'])
              if (k != chave) k: b[k],
            chave: ?valor,
            'Data': [livre],
          }),
        );
        await expectLater(regras.consultar(), erro);
        expect(regras.restrito(9), isTrue);
      }
    }
    for (final lista in [
      <int>[],
      [7, 7],
      [9, 7],
      [0],
      [2147483648],
    ]) {
      responder({
        ...livre,
        'FechamentoBloqueado': true,
        'CarrinhosBloqueados': lista,
      });
      await expectLater(regras.consultar(), erro);
      expect(regras.restrito(9), isTrue);
    }
    responder({
      ...livre,
      'CarrinhosBloqueados': [9, 2147483647],
    });
    await regras.autorizar('separacao.finalizar', [doc]);
    expect(regras.restrito(9), isTrue);
    expect(regras.restrito(8), isFalse);
    expect(io.sent.every((e) => !e.containsKey('Mutation')), isTrue);
  });

  for (final queda in [false, true]) {
    test(
      'exclusão QE só baixa com ocorrência, cobertura e grade, queda=$queda',
      () async {
        const uuid = '12345678-1234-4567-8890-abcdef012345';
        final falta = criar(1, campos: {'Ocorrencia': uuid});
        PendenciaExclusaoQE registro() => PendenciaExclusaoQE(
          api,
          1,
          55,
          8,
          7,
          diretorio: api.diretorioPendencias,
        );
        final file = registro().arquivo.exclusaoQE;
        var provada = !queda;
        var grade = true;
        var chamadas = 0;
        api.recovery.register(io, () async {}, confereSaldo: (linha) => grade);
        io.respond = (b) {
          final evento = io.sent.last['event'].toString();
          final linha = {
            ...doc,
            'Item': '00011',
            'CodProduto': 123,
            'CodUnidadeMedida': 'UN',
            'Falta': '0.0000',
            'Quantidade': '2.1234',
            'QuantidadeSeparacao': '0.0000',
            'QuantidadeFaltaEstoque': '0.0000',
          };
          if (evento.endsWith('exclusao.consulta')) {
            final chave = {for (final e in b['Where']) e['key']: e['value']};
            expect(chave.length, 10);
            expect(chave['CodSetorEstoqueUsuario'], 7);
            expect(chave['ItemMarca'], '00001');
            io.reply(b, {
              'Data': [
                if (provada)
                  {
                    ...chave,
                    'Ocorrencia': uuid.toUpperCase(),
                    'Cancelada': true,
                    'Falta': '0.0000',
                  },
              ],
            });
          } else {
            io.reply(b, {
              'Data': [linha],
            });
          }
        };
        final envio = registro().executar(falta, () async {
          chamadas++;
          expect(file.existsSync(), isTrue);
          if (queda) {
            api.recovery.mutationUncertain();
            throw AppError('queda');
          }
        });
        if (queda) {
          await expectLater(envio, erro);
          expect(file.existsSync(), isTrue);
          final dir = api.diretorioPendencias;
          api = SocketRetomada(io, diretorio: dir)..initSocket();
          io.onconnect('nova', null);
          api.recovery.register(
            io,
            () async {},
            confereSaldo: (linha) => grade,
          );
          registro().agendar();
          await expectLater(api.recovery.refresh(), erro);
          provada = true;
          grade = false;
          await expectLater(api.recovery.refresh(), erro);
          expect(file.existsSync(), isTrue);
          grade = true;
          await api.recovery.refresh();
        } else {
          await envio;
        }
        expect(file.existsSync(), isFalse);
        expect(chamadas, 1);
        expect(io.sent.every((e) => !e.containsKey('Mutation')), isTrue);
      },
    );
  }

  test('pacote 42 considera UTF-8 e o escape do envelope para salvar e cancelar SE', () {
    for (final canal in [
      'separacao.carrinho.salvar',
      'separacao.carrinho.cancelar',
    ]) {
      const sessao = 'atual';
      Map<String, dynamic> payload(int n) => {
        'Mutation': [
          {'nome': 'ç"', 'campo': 'a' * n},
        ],
      };
      final base =
          2 +
          utf8
              .encode(
                jsonEncode([
                  '$sessao $canal',
                  jsonEncode({
                    ...payload(0),
                    'Session': sessao,
                    'ResponseIn': '0' * 36,
                  }),
                ]),
              )
              .length;
      final n = 8 * 1024 * 1024 - base;
      AppSocketConfig.validarPacoteSocket(canal, sessao, payload(n));
      expect(
        () =>
            AppSocketConfig.validarPacoteSocket(canal, sessao, payload(n + 1)),
        erro,
      );
    }
  });
}
