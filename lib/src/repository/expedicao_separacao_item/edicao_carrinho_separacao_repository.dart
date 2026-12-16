import 'package:uuid/uuid.dart';

import '../../app/app_error.dart';
import '../../model/expedicao_carrinho_percurso_estagio_model.dart';
import '../../app/app_socket_config.dart';
import '../../model/expedicao_carrinho_percurso_estagio_consulta_model.dart';

/// Versão do estágio antes da confirmação de F7, F8, salvamento ou cancelamento.
class EdicaoCarrinhoSeparacaoRepository {
  final AppSocketConfig socket;
  final String sessao;
  final Map<String, Object> _chave;

  EdicaoCarrinhoSeparacaoRepository(
    this.socket,
    ExpedicaoCarrinhoPercursoEstagioConsultaModel etapa,
  ) : sessao = socket.sessionId ?? '',
      _chave = {
        'CodEmpresa': etapa.codEmpresa,
        'CodSepararEstoque': etapa.codOrigem,
        'CodCarrinhoPercurso': etapa.codCarrinhoPercurso,
        'CodCarrinho': etapa.codCarrinho,
        'ItemCarrinhoPercurso': etapa.item,
      } {
    if (sessao.trim().isEmpty ||
        sessao.length > 1000 ||
        _chave.values.whereType<int>().any((id) => id <= 0) ||
        etapa.origem != 'SE' ||
        etapa.situacao != 'SEPARANDO' ||
        !RegExp(r'^\d{5}$').hasMatch(etapa.item) ||
        etapa.item == '00000') {
      throw AppError('[50092] Confira o estágio e a sessão do carrinho.');
    }
  }

  EdicaoCarrinhoSeparacaoRepository.pendencia(
    this.socket,
    ExpedicaoCarrinhoPercursoEstagioModel etapa,
  ) : sessao = socket.sessionId ?? '',
      _chave = {
        'CodEmpresa': etapa.codEmpresa,
        'CodSepararEstoque': etapa.codOrigem,
        'CodCarrinhoPercurso': etapa.codCarrinhoPercurso,
        'CodCarrinho': etapa.codCarrinho,
        'ItemCarrinhoPercurso': etapa.item,
      };

  bool _corresponde(Object? linha, Map<String, Object> chave) =>
      linha is Map &&
      linha.length == chave.length + 1 &&
      chave.entries.every(
        (e) =>
            linha[e.key] == e.value && (e.value is! int || linha[e.key] is int),
      );

  Future<String> consultarVersao() async {
    if (sessao.isEmpty || socket.sessionId != sessao) {
      throw AppError('Sessão de edição alterada.');
    }
    final resposta = await socket.request(
      eventSuffix: 'separacao.carrinho.edicao',
      payload: {
        'Where': [
          for (final e in _chave.entries) {'key': e.key, 'value': e.value},
        ],
      },
    );
    final lista = resposta['Data'];
    final linha = lista is List ? lista.singleOrNull : null;
    final versao = linha is Map ? linha['VersaoEdicao'] : null;
    if (socket.sessionId != sessao ||
        resposta['Session'] != sessao ||
        !_corresponde(linha, _chave) ||
        versao is! String ||
        !RegExp(r'^[0-9A-F]{64}$').hasMatch(versao)) {
      throw AppError('[50092] Versão de edição inválida. Atualize o carrinho.');
    }
    return versao;
  }

  Future<void> executarLote({
    required bool reconferir,
    required int usuario,
    required String versao,
    required List<Map<String, Object>> itens,
  }) async {
    if (sessao != socket.sessionId ||
        socket.recovery.blocksMutation ||
        usuario <= 0 ||
        itens.isEmpty ||
        itens.length > 99999 ||
        !RegExp(r'^[0-9A-F]{64}$').hasMatch(versao)) {
      throw AppError('[50092] Confira a sessão e o lote antes de continuar.');
    }
    final chave = {
      ..._chave,
      'CodUsuario': usuario,
      'Operacao': const Uuid().v4(),
    };
    final acao = reconferir ? 'reconferirTudo' : 'separarTudo';
    final contador = reconferir ? 'ItensRemovidos' : 'ItensAdicionados';
    final resposta = await socket.request(
      eventSuffix: 'separacao.carrinho.$acao',
      payload: {
        'Mutation': [
          {...chave, 'VersaoEdicao': versao, 'Itens': itens},
        ],
      },
    );
    final lista = resposta['Mutation'];
    final recibo = lista is List ? lista.singleOrNull : null;
    if (socket.sessionId != sessao ||
        resposta['Session'] != sessao ||
        !_corresponde(recibo, chave) ||
        recibo[contador] is! int ||
        recibo[contador] != itens.length) {
      socket.recovery.mutationUncertain();
      throw AppError('[50092] Recibo do lote divergente. Confira o carrinho.');
    }
    socket.mutationOperation.recorded();
  }
}
