import 'package:uuid/uuid.dart';

import '../../app/app_error.dart';
import '../../app/app_socket_config.dart';
import '../../model/expedicao_carrinho_percurso_estagio_model.dart';
import '../../model/expedicao_conferencia_item_model.dart';
import '../../model/repository_event_listener_model.dart';
import '../socket_event_repository.dart';

class SalvamentoConferenciaEventRepository extends SocketEventRepository {
  static final instancia = SalvamentoConferenciaEventRepository._();
  SalvamentoConferenciaEventRepository._() {
    bind('conferencia.carrinho.salvar.listen', Event.update);
    bind('conferencia.carrinho.cancelar.listen', Event.update);
  }
}

class SalvamentoConferenciaRepository {
  final AppSocketConfig socket;
  SalvamentoConferenciaRepository(this.socket);

  bool _positiva(ExpedicaoConferenciaItemModel i) {
    try {
      return i.quantidadeEscala > 0;
    } on FormatException {
      return false;
    }
  }

  Future<void> executar({
    required ExpedicaoCarrinhoPercursoEstagioModel co,
    required int usuario,
    bool cancelar = false,
    required String sessao,
    required List<ExpedicaoConferenciaItemModel> itens,
  }) async {
    final ids = {
      'CodEmpresa': co.codEmpresa,
      'CodConferir': co.codOrigem,
      'CodCarrinhoPercurso': co.codCarrinhoPercurso,
      'CodCarrinho': co.codCarrinho,
      'CodUsuario': usuario,
    };
    bool valido(String item) =>
        RegExp(r'^[0-9]{5}$').hasMatch(item) && item != '00000';
    final vistos = <String>{};
    if (co.origem != 'CO' ||
        co.situacao != 'CONFERINDO' ||
        co.dataFinalizacao != null ||
        co.horaFinalizacao != null ||
        co.codUsuarioFinalizacao != null ||
        !valido(co.item) ||
        ids.values.any((v) => v <= 0 || v > 2147483647) ||
        sessao.isEmpty ||
        sessao != socket.sessionId ||
        (!cancelar && itens.isEmpty) ||
        itens.length > 99999 ||
        itens.any(
          (i) =>
              i.codEmpresa != co.codEmpresa ||
              i.codConferir != co.codOrigem ||
              i.codCarrinhoPercurso != co.codCarrinhoPercurso ||
              i.itemCarrinhoPercurso != co.item ||
              i.situacao != 'CO' ||
              !valido(i.item) ||
              !vistos.add(i.item) ||
              i.codProduto <= 0 ||
              i.codProduto > 2147483647 ||
              i.codConferente <= 0 ||
              i.codConferente > 2147483647 ||
              i.codUnidadeMedida.length > 6 ||
              i.sessionId.length > 1000 ||
              i.codUnidadeMedida.trim().isEmpty ||
              i.sessionId.trim().isEmpty ||
              !_positiva(i),
        )) {
      throw AppError(
        'Confira a sessão, o estágio e as leituras do carrinho antes de confirmar.',
      );
    }
    final chave = {
      ...ids,
      'ItemCarrinhoPercurso': co.item,
      'Operacao': const Uuid().v4(),
    };
    final canal = cancelar
        ? 'conferencia.carrinho.cancelar'
        : 'conferencia.carrinho.salvar';
    final payload = <String, dynamic>{
      'Mutation': [
        {
          ...chave,
          'Itens': [
            for (final i in itens)
              {
                'Item': i.item,
                'CodProduto': i.codProduto,
                'CodUnidadeMedida': i.codUnidadeMedida,
                'Quantidade': i.quantidadeExata,
                'CodConferente': i.codConferente,
                'SessionId': i.sessionId,
              },
          ],
        },
      ],
    };
    AppSocketConfig.validarPacoteSocket(canal, sessao, payload);
    final resposta = await socket.request(eventSuffix: canal, payload: payload);
    final contador = cancelar ? 'ItensCancelados' : 'ItensFinalizados';
    final mutation = resposta['Mutation'];
    final recibo = mutation is List ? mutation.singleOrNull : null;
    if (socket.sessionId != sessao ||
        resposta['Session'] != sessao ||
        recibo is! Map ||
        recibo.length != chave.length + 2 ||
        chave.entries.any(
          (e) =>
              (e.key == 'Operacao'
                  ? recibo[e.key]?.toString().toLowerCase() != e.value
                  : recibo[e.key] != e.value) ||
              (e.value is int && recibo[e.key] is! int),
        ) ||
        recibo['Situacao'] != (cancelar ? 'CANCELADA' : 'CONFERIDO') ||
        recibo[contador] is! int ||
        recibo[contador] != itens.length) {
      socket.recovery.mutationUncertain();
      throw AppError(
        '[50092] Recibo da conferência incompatível. Confira o carrinho.',
      );
    }
    socket.mutationOperation.recorded();
  }
}
