import 'package:uuid/uuid.dart';

import '../../app/app_error.dart';
import '../../app/app_socket_config.dart';
import '../../app/app_helper.dart';
import '../../model/expedicao_carrinho_percurso_agrupamento_consulta_model.dart';

typedef LinhaAgrupamento = ExpedicaoCarrinhoPercursoAgrupamentoConsultaModel;

class AgrupamentoConferenciaRepository {
  final AppSocketConfig socket;
  AgrupamentoConferenciaRepository(this.socket);

  static bool valido(dynamic item) =>
      item is String && RegExp(r'^[0-9]{5}$').hasMatch(item) && item != '00000';

  static String item(String? valor) {
    if (valor == null ||
        !RegExp(r'^[0-9]{1,5}$').hasMatch(valor.trim()) ||
        !valido(AppHelper.itemSequenceKey(valor))) {
      throw AppError('Item de agrupamento inválido.');
    }
    return AppHelper.itemSequenceKey(valor);
  }

  Future<Map<int, String>> executar({
    required LinhaAgrupamento destino,
    required List<LinhaAgrupamento> origens,
    required int usuario,
    required bool desfazer,
    required bool todos,
    required String sessao,
  }) async {
    final chave = {
      'CodEmpresa': destino.codEmpresa,
      'CodConferir': destino.codOrigem,
      'CodCarrinhoPercurso': destino.codCarrinhoPercurso,
      'CodUsuario': usuario,
      'CodCarrinhoAgrupador': destino.codCarrinho,
    };
    if (chave.values.any((v) => v <= 0) ||
        sessao.isEmpty ||
        socket.sessionId != sessao ||
        origens.isEmpty ||
        origens.length > 1500 ||
        (!todos && origens.length != 1)) {
      throw AppError(
        'Confira sessão, destino e quantidade de origens do agrupamento.',
      );
    }
    final cabecalho = {
      ...chave,
      'Operacao': const Uuid().v4(),
      'ItemDestino': item(destino.itemCarrinhoPercurso),
      'Todos': todos,
    };
    final etapas = {cabecalho['ItemDestino']};
    final vinculos = <String>{};
    final linhas = <int, Map<String, Object>>{};
    for (final o in origens) {
      final etapa = item(o.itemCarrinhoPercurso);
      if (o.codCarrinho <= 0 ||
          o.codCarrinho == destino.codCarrinho ||
          linhas.containsKey(o.codCarrinho) ||
          !etapas.add(etapa) ||
          (desfazer && !vinculos.add(item(o.itemAgrupamento)))) {
        throw AppError('Carrinho, estágio ou vínculo inválido ou repetido.');
      }
      linhas[o.codCarrinho] = {
        'CodCarrinho': o.codCarrinho,
        'ItemCarrinhoPercurso': etapa,
        if (desfazer) 'ItemAgrupamento': item(o.itemAgrupamento),
      };
    }
    final resposta = await socket.request(
      eventSuffix: desfazer
          ? 'conferencia.carrinho.desagrupar'
          : 'conferencia.carrinho.agrupar',
      payload: {
        'Mutation': [
          {...cabecalho, 'Origens': linhas.values.toList()},
        ],
      },
    );
    final mutation = resposta['Mutation'];
    final recibo = mutation is List ? mutation.singleOrNull : null;
    final resultado = <int, String>{};
    Never falhar() {
      socket.recovery.mutationUncertain();
      throw AppError(
        '[50092] Recibo de agrupamento incompatível. Confira os carrinhos.',
      );
    }

    if (socket.sessionId != sessao ||
        resposta['Session'] != sessao ||
        recibo is! Map ||
        recibo.length != 10 ||
        cabecalho.entries.any(
          (e) =>
              recibo[e.key] != e.value ||
              (e.value is int && recibo[e.key] is! int),
        ) ||
        recibo['Situacao'] != (desfazer ? 'CONFERIDO' : 'AGRUPADO')) {
      falhar();
    }
    final rows = recibo['Origens'];
    if (rows is! List || rows.length != linhas.length) falhar();
    final retornados = <String>{};
    for (final row in rows) {
      if (row is! Map || row.length != 3) falhar();
      final codigo = row['CodCarrinho'];
      final esperado = linhas[codigo];
      final vinculo = row['ItemAgrupamento'];
      if (codigo is! int ||
          esperado == null ||
          resultado.containsKey(codigo) ||
          esperado.entries.any((e) => row[e.key] != e.value) ||
          !valido(vinculo) ||
          !retornados.add(vinculo)) {
        falhar();
      }
      resultado[codigo] = vinculo;
    }
    socket.mutationOperation.recorded();
    return resultado;
  }
}
