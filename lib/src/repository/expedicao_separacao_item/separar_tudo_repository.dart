import 'package:uuid/uuid.dart';

import '../../app/app_error.dart';
import '../../app/app_socket_config.dart';
import '../../model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import '../../model/falta_estoque_quantidade.dart';
import '../../service/separacao_carrinho_validacao.dart';

class SepararTudoRepository {
  final AppSocketConfig socket;
  SepararTudoRepository(this.socket);

  Future<void> executar({
    required ExpedicaoCarrinhoPercursoEstagioConsultaModel etapa,
    required int usuario,
    required String sessao,
    required List<SeparacaoQuantidadeItem> saldos,
  }) async {
    final ids = {
      'CodEmpresa': etapa.codEmpresa,
      'CodSepararEstoque': etapa.codOrigem,
      'CodCarrinhoPercurso': etapa.codCarrinhoPercurso,
      'CodCarrinho': etapa.codCarrinho,
      'CodUsuario': usuario,
    };
    final vistos = <int>{};
    if (sessao.trim().isEmpty ||
        sessao.length > 1000 ||
        saldos.length > 99999 ||
        sessao != socket.sessionId ||
        socket.recovery.blocksMutation ||
        ids.values.any((id) => id <= 0) ||
        etapa.origem != 'SE' ||
        etapa.situacao != 'SEPARANDO' ||
        !RegExp(r'^\d{5}$').hasMatch(etapa.item) ||
        etapa.item == '00000' ||
        saldos.isEmpty) {
      throw AppError(
        '[50092] Confira o estágio, a sessão e o saldo antes de separar tudo.',
      );
    }
    final itens = saldos.map((i) {
      final valor = FaltaEstoqueQuantidade.quantidadeItem(null, i.quantidade);
      if (i.codProduto <= 0 ||
          !vistos.add(i.codProduto) ||
          i.codUnidadeMedida.trim() != i.codUnidadeMedida ||
          i.codUnidadeMedida.length > 6 ||
          i.codUnidadeMedida.isEmpty ||
          valor.isEmpty) {
        throw AppError('Saldo inválido ou produto com unidades ambíguas.');
      }
      return {
        'CodProduto': i.codProduto,
        'CodUnidadeMedida': i.codUnidadeMedida,
        'Quantidade': valor,
      };
    }).toList();
    final chave = {
      ...ids,
      'ItemCarrinhoPercurso': etapa.item,
      'Operacao': const Uuid().v4(),
    };
    final resposta = await socket.request(
      eventSuffix: 'separacao.carrinho.separarTudo',
      payload: {
        'Mutation': [
          {...chave, 'Itens': itens},
        ],
      },
    );
    final lista = resposta['Mutation'];
    final recibo = lista is List ? lista.singleOrNull : null;
    if (socket.sessionId != sessao ||
        resposta['Session'] != sessao ||
        recibo is! Map ||
        recibo.length != chave.length + 1 ||
        chave.entries.any(
          (e) =>
              recibo[e.key] != e.value ||
              (e.value is int && recibo[e.key] is! int),
        ) ||
        recibo['ItensAdicionados'] is! int ||
        recibo['ItensAdicionados'] != itens.length) {
      socket.recovery.mutationUncertain();
      throw AppError(
        '[50092] Recibo de Separar tudo divergente. Confira o carrinho.',
      );
    }
    socket.mutationOperation.recorded();
  }
}
