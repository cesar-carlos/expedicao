import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../app/app_error.dart';
import '../app/app_helper.dart';
import '../app/app_socket_config.dart';
import '../model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import '../model/expedicao_conferencia_item_consulta_model.dart';
import '../model/expedicao_conferir_item_consulta_model.dart';
import '../model/falta_estoque_quantidade.dart';
import 'pendencia_carrinho.dart';

typedef LinhaCO = Map<String, dynamic>;

class LeituraConferencia {
  static const canal = 'conferencia.item.registrar';
  final AppSocketConfig socket;
  final int empresa, documento, usuario;
  final String servidor;
  final ArquivoPendencia arquivo;

  LeituraConferencia(
    this.socket,
    this.empresa,
    this.documento,
    this.usuario, {
    Directory? diretorio,
  }) : servidor = socket.servidor,
       arquivo = ArquivoPendencia.base(
         socket.servidor,
         empresa,
         documento,
         usuario,
         diretorio,
       );

  static LinhaCO bipar(int produto, String unidade, int escala) => {
    'CodProduto': produto,
    'CodUnidadeMedida': unidade,
    'Quantidade': FaltaEstoqueQuantidade.deEscala4Int(escala),
  };

  static void validarGrade(
    Iterable<ExpedicaoConferirItemConsultaModel> demanda,
    Iterable<ExpedicaConferenciaItemConsultaModel> leituras,
  ) {
    final totais = <(int, String), int>{};
    final numeros = <String>{};
    Never conflito() => throw AppError(
      'O saldo da conferência diverge das leituras. Atualize o carrinho.',
    );
    for (final i in demanda) {
      final chave = (i.codProduto, i.codUnidadeMedida);
      if (totais.containsKey(chave) ||
          i.quantidadeEscala <= 0 ||
          i.quantidadeConferidaEscala > i.quantidadeEscala) {
        conflito();
      }
      totais[chave] = i.quantidadeConferidaEscala;
    }
    if (totais.isEmpty) conflito();
    for (final i in leituras) {
      if (i.situacao == 'CA') continue;
      final chave = (i.codProduto, i.codUnidadeMedida);
      final saldo = totais[chave];
      if (i.situacao != 'CO' ||
          !numeros.add(AppHelper.itemSequenceKey(i.item)) ||
          !_item(AppHelper.itemSequenceKey(i.item)) ||
          i.codConferente <= 0 ||
          i.sessionId.trim().isEmpty ||
          saldo == null ||
          i.quantidadeEscala <= 0 ||
          saldo < i.quantidadeEscala) {
        conflito();
      }
      totais[chave] = saldo - i.quantidadeEscala;
    }
    if (totais.values.any((v) => v != 0)) conflito();
  }

  static List<LinhaCO> saldos(
    Iterable<ExpedicaoConferirItemConsultaModel> linhas,
  ) {
    final vistos = <(int, String)>{};
    final itens = <LinhaCO>[];
    for (final i in linhas) {
      final saldo = i.quantidadeEscala - i.quantidadeConferidaEscala;
      if (!vistos.add((i.codProduto, i.codUnidadeMedida)) || saldo < 0) {
        throw AppError('Confira a demanda por produto e unidade do carrinho.');
      }
      if (saldo > 0) itens.add(bipar(i.codProduto, i.codUnidadeMedida, saldo));
    }
    return itens;
  }

  static List<LinhaCO> excluir(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel etapa,
    Iterable<ExpedicaConferenciaItemConsultaModel> linhas,
  ) {
    final itens = <LinhaCO>[];
    for (final i in linhas) {
      if (i.situacao == 'CA') continue;
      if (i.situacao != 'CO' ||
          i.codEmpresa != etapa.codEmpresa ||
          i.codConferir != etapa.codOrigem ||
          i.codCarrinho != etapa.codCarrinho ||
          i.codCarrinhoPercurso != etapa.codCarrinhoPercurso ||
          i.itemCarrinhoPercurso != etapa.item) {
        throw AppError('A leitura não pertence ao estágio aberto.');
      }
      itens.add({
        ...bipar(i.codProduto, i.codUnidadeMedida, i.quantidadeEscala),
        'Item': AppHelper.itemSequenceKey(i.item),
        'CodConferente': i.codConferente,
        'SessionId': i.sessionId,
      });
    }
    return itens;
  }

  static bool _id(dynamic v) => v is int && v > 0 && v <= 2147483647;
  static bool _item(dynamic v) =>
      v is String && RegExp(r'^\d{5}$').hasMatch(v) && v != '00000';
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );
  void _validar(LinhaCO comando) {
    final itens = comando['Itens'];
    final excluir = comando['Acao'] == 'EXCLUIR';
    final vistos = <Object>{};
    if (servidor != socket.servidor ||
        comando.length != 9 ||
        comando['CodEmpresa'] != empresa ||
        comando['CodConferir'] != documento ||
        comando['CodUsuario'] != usuario ||
        ![
          'CodEmpresa',
          'CodConferir',
          'CodCarrinho',
          'CodCarrinhoPercurso',
          'CodUsuario',
        ].every((k) => _id(comando[k])) ||
        !_item(comando['ItemCarrinhoPercurso']) ||
        comando['Operacao'] is! String ||
        !_uuid.hasMatch(comando['Operacao']) ||
        (!excluir && comando['Acao'] != 'BIPAR') ||
        itens is! List ||
        itens.isEmpty ||
        itens.length > 99999) {
      throw AppError(
        'Confira o operador, o estágio e as leituras da conferência.',
      );
    }
    for (final i in itens) {
      final un = i['CodUnidadeMedida'],
          q = i['Quantidade'],
          sessao = i['SessionId'];
      if (i is! Map ||
          i.length != (excluir ? 6 : 3) ||
          !_id(i['CodProduto']) ||
          un is! String ||
          un.isEmpty ||
          un.length > 6 ||
          un.trim() != un ||
          RegExp(r'[\x00-\x1f]').hasMatch(un) ||
          q is! String ||
          !FaltaEstoqueQuantidade.positiva(q) ||
          FaltaEstoqueQuantidade.paraContrato(q) != q ||
          (excluir &&
              (!_item(i['Item']) ||
                  !_id(i['CodConferente']) ||
                  sessao is! String ||
                  sessao.trim().isEmpty ||
                  sessao.length > 1000)) ||
          !vistos.add(excluir ? i['Item'] : (i['CodProduto'], un))) {
        throw AppError(
          'Leitura inválida ou repetida. Confira unidade, quantidade e autoria.',
        );
      }
    }
  }

  Future<bool> _pedir(LinhaCO dados, {required bool resolver}) async {
    final sessao = socket.sessionId;
    final resposta = await socket.request(
      eventSuffix: resolver ? '$canal.resolver' : canal,
      payload: {
        'Mutation': [dados],
      },
    );
    if (!resolver) socket.mutationOperation.recorded();
    final lista = resposta['Mutation'];
    final recibo = lista is List ? lista.singleOrNull : null;
    final chave = {...dados}..remove('Itens');
    if (sessao == null ||
        sessao != socket.sessionId ||
        servidor != socket.servidor ||
        resposta['Session'] != sessao ||
        recibo is! Map ||
        recibo.length != 9 ||
        recibo['Aplicada'] is! bool ||
        (!resolver && recibo['Aplicada'] != true) ||
        chave.keys.any(
          (k) => k == 'Operacao'
              ? recibo[k]?.toString().toLowerCase() !=
                    dados[k].toString().toLowerCase()
              : recibo[k] != dados[k] || (dados[k] is int && recibo[k] is! int),
        )) {
      throw AppError(
        'Recibo divergente. Confira a conferência antes de continuar.',
      );
    }
    return recibo['Aplicada'];
  }

  Future<void> executar(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel etapa,
    List<LinhaCO> itens, {
    required bool remover,
    required Future<void> Function() reler,
    required bool Function() editavel,
  }) {
    final sessao = socket.sessionId;
    final revisao = socket.recovery.revision;
    final comando = <String, dynamic>{
      'CodEmpresa': etapa.codEmpresa,
      'CodConferir': etapa.codOrigem,
      'CodUsuario': usuario,
      'CodCarrinho': etapa.codCarrinho,
      'CodCarrinhoPercurso': etapa.codCarrinhoPercurso,
      'ItemCarrinhoPercurso': etapa.item,
      'Operacao': const Uuid().v4(),
      'Acao': remover ? 'EXCLUIR' : 'BIPAR',
      'Itens': [
        for (final i in itens) {...i},
      ],
    };
    bool vigente() =>
        sessao != null &&
        sessao == socket.sessionId &&
        servidor == socket.servidor &&
        revisao == socket.recovery.revision;
    return socket.mutationOperation.run(
      () => arquivo.exclusivo(() async {
        _validar(comando);
        if (etapa.codUsuarioInicio != usuario) {
          throw AppError(
            'Somente quem abriu o carrinho pode alterar as leituras.',
          );
        }
        if (etapa.origem != 'CO' ||
            etapa.situacao != 'CONFERINDO' ||
            !vigente() ||
            !editavel()) {
          throw AppError('Confira a situação da conferência.');
        }
        final file = arquivo.leituraCO;
        if (file.existsSync()) {
          agendar();
          throw AppError('Confira a leitura pendente.');
        }
        final texto = jsonEncode({'Servidor': servidor, 'Dados': comando});
        AppSocketConfig.validarPacoteSocket('$canal.resolver', sessao!, {
          'Mutation': [comando],
        });
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(texto, flush: true);
        await tmp.rename(file.path);
        try {
          if (!vigente() || !editavel()) throw AppError('A conferência mudou.');
          await _pedir(comando, resolver: false);
          await reler();
          if (!vigente()) throw AppError('Confira o saldo após a reconexão.');
          await file.delete();
        } catch (_) {
          agendar();
          rethrow;
        }
      }),
    );
  }

  void agendar() {
    final file = arquivo.leituraCO;
    if (!file.existsSync()) return;
    String? original, sessao;
    bool? aplicada;
    socket.recovery.requireCheck(
      () => arquivo.exclusivo(() async {
        if (!file.existsSync()) return;
        final texto = await file.readAsString();
        final registro = jsonDecode(texto) as Map;
        final dados = Map<String, dynamic>.from(registro['Dados']);
        _validar(dados);
        if (registro['Servidor'] != servidor ||
            (original != null && original != texto) ||
            texto != jsonEncode({'Servidor': servidor, 'Dados': dados})) {
          throw AppError(
            'A pendência de conferência mudou. Confira o arquivo original.',
          );
        }
        original = texto;
        if (aplicada == null || sessao != socket.sessionId) {
          sessao = socket.sessionId;
          aplicada = await _pedir(dados, resolver: true);
          // Repetir os leitores e validadores após a decisão sobre o UUID.
          socket.recovery.invalidate();
          return;
        }
        await file.delete();
        socket.recovery.registrarResultadoLote(
          '${dados["Acao"] == "BIPAR" ? "Bipagem" : "Exclusão"} no carrinho ${dados["CodCarrinho"]} ${aplicada! ? "confirmada" : "não aplicada"}. Não houve reenvio.',
        );
      }),
    );
  }
}
