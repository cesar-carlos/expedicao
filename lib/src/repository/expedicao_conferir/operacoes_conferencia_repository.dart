import '../../app/app_error.dart';
import '../../app/app_socket_config.dart';

typedef OperacaoConferencia = ({
  String acao,
  String operacao,
  bool aplicada,
  int autor,
  int? carrinho,
  int? percurso,
  String? estagio,
  DateTime registradaEm,
});

/// Histórico da V55. Consultar não resolve o UUID nem confirma a leitura de um aviso.
class OperacoesConferenciaRepository {
  final AppSocketConfig socket;
  OperacoesConferenciaRepository(this.socket);

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );
  static bool _id(dynamic valor) =>
      valor is int && valor > 0 && valor <= 2147483647;
  static Never _erro() => throw AppError(
    'Não foi possível confirmar o histórico desta conferência. Consulte novamente.',
  );

  Future<List<OperacaoConferencia>> consultar(
    int empresa,
    int documento,
    int supervisor,
  ) async {
    final sessao = socket.sessionId;
    final servidor = socket.servidor;
    if (sessao == null || ![empresa, documento, supervisor].every(_id)) _erro();
    final resposta = await socket.request(
      eventSuffix: 'conferencia.operacoes.detalhes.consulta',
      payload: {
        'Where': [
          {'key': 'CodEmpresa', 'value': empresa},
          {'key': 'CodConferir', 'value': documento},
          {'key': 'CodUsuario', 'value': supervisor},
        ],
      },
    );
    final linhas = resposta['Data'];
    if (sessao != socket.sessionId ||
        servidor != socket.servidor ||
        resposta['Session'] != sessao ||
        linhas is! List ||
        linhas.length > 50) {
      _erro();
    }
    final vistos = <String>{};
    final lista = <OperacaoConferencia>[];
    for (final r in linhas) {
      if (r is! Map ||
          r.length != 10 ||
          !r.containsKey('CodCarrinho') ||
          !r.containsKey('CodCarrinhoPercurso') ||
          !_id(r['CodEmpresa']) ||
          r['CodEmpresa'] != empresa ||
          !_id(r['CodConferir']) ||
          r['CodConferir'] != documento ||
          !r.containsKey('ItemCarrinhoPercurso')) {
        _erro();
      }
      final autor = r['CodUsuario'],
          uuid = r['Operacao'],
          acao = r['Acao'],
          aplicada = r['Aplicada'],
          item = r['ItemCarrinhoPercurso'],
          carrinho = r['CodCarrinho'],
          percurso = r['CodCarrinhoPercurso'],
          data = r['RegistradoEm'];
      final instante = data is String ? DateTime.tryParse(data) : null;
      if (!_id(autor) ||
          uuid is! String ||
          !_uuid.hasMatch(uuid) ||
          !vistos.add(uuid.toLowerCase()) ||
          !const {'F4', 'F12'}.contains(acao) ||
          aplicada is! bool ||
          (carrinho != null && !_id(carrinho)) ||
          (percurso != null && !_id(percurso)) ||
          (acao == 'F12'
              ? carrinho != null
              : (carrinho == null) != (percurso == null)) ||
          (acao == 'F4' && aplicada
              ? item is! String ||
                    !RegExp(r'^[0-9]{5}$').hasMatch(item) ||
                    item == '00000'
              : item != null) ||
          instante == null ||
          !instante.isUtc ||
          instante.toIso8601String() != data) {
        _erro();
      }
      lista.add((
        acao: acao as String,
        operacao: uuid,
        aplicada: aplicada,
        autor: autor as int,
        carrinho: carrinho as int?,
        percurso: percurso as int?,
        estagio: item as String?,
        registradaEm: instante,
      ));
    }
    return lista;
  }
}
