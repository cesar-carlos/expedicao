import '../app/app_error.dart';
import '../app/app_socket_config.dart';
import '../model/falta_estoque_quantidade.dart';
import '../model/pagination/query_builder.dart';

/// O recibo é histórico. A cobertura e a linha precisam concordar agora,
/// inclusive se outra estação já alterou ou retirou a marca.
class CoberturaLeitura {
  final AppSocketConfig socket;
  final int setor;
  CoberturaLeitura(this.socket, this.setor);

  Never _falha() => throw AppError(
    'Não foi possível confirmar a falta e o saldo da linha. '
    'A pendência foi mantida. Confira o carrinho e atualize a separação.',
  );

  Future<Map<String, dynamic>> conferir(
    Map<String, dynamic> dados, {
    Future<void> Function()? atualizar,
    String? itemDemanda,
  }) async {
    final empresa = dados['CodEmpresa'] as int;
    final documento = dados['CodSepararEstoque'] as int;
    final sp = dados.containsKey('CodProduto');
    final sessao = socket.sessionId;
    final servidor = socket.servidor;
    final revisao = socket.recovery.revision;
    void validar() {
      if (sessao == null ||
          sessao != socket.sessionId ||
          servidor != socket.servidor ||
          revisao != socket.recovery.revision ||
          !socket.recovery.canRead()) {
        _falha();
      }
    }

    QueryBuilder base() => QueryBuilder()
        .equals('CodEmpresa', empresa)
        .equals('CodSepararEstoque', documento);

    Future<Map<String, dynamic>> unica(
      String evento,
      QueryBuilder filtro,
    ) async {
      validar();
      final resposta = await socket.request(
        eventSuffix: evento,
        payload: {'Where': filtro.buildWhereList()},
      );
      validar();
      final linhas = resposta['Data'];
      if (linhas is! List || linhas.length != 1 || linhas.single is! Map) {
        _falha();
      }
      final linha = Map<String, dynamic>.from(linhas.single as Map);
      if (linha['CodEmpresa'] is! int ||
          linha['CodEmpresa'] != empresa ||
          linha['CodSepararEstoque'] is! int ||
          linha['CodSepararEstoque'] != documento ||
          linha['CodProduto'] is! int ||
          linha['CodProduto'] <= 0 ||
          linha['CodUnidadeMedida'] is! String ||
          (linha['CodUnidadeMedida'] as String).trim().isEmpty ||
          linha['Item'] is! String ||
          !RegExp(r'^\d{5}$').hasMatch(linha['Item']) ||
          linha['Item'] == '00000') {
        _falha();
      }
      return linha;
    }

    Future<Map<String, dynamic>> saldo() => unica(
      'separar.item.consulta',
      sp
          ? base().equals('CodProduto', dados['CodProduto'])
          : base().equals('Item', dados['Item']),
    );
    final antes = await saldo();
    if (sp
        ? (antes['CodProduto'] != dados['CodProduto'] ||
              antes['CodUnidadeMedida'] != dados['CodUnidadeMedida'] ||
              (itemDemanda != null && antes['Item'] != itemDemanda))
        : antes['Item'] != dados['Item']) {
      _falha();
    }
    int escala(String chave) {
      final valor = antes[chave];
      if (valor is! String) _falha();
      final n = FaltaEstoqueQuantidade.paraEscala4Int(valor);
      if (n == null || FaltaEstoqueQuantidade.deEscala4Int(n) != valor) {
        _falha();
      }
      return n;
    }

    final demanda = escala('Quantidade');
    if (demanda <= 0 ||
        escala('QuantidadeSeparacao') + escala('QuantidadeFaltaEstoque') >
            demanda) {
      _falha();
    }
    final cobertura = await unica(
      'separacao.falta.cobertura',
      base()
          .equals('Item', antes['Item'])
          .equals('CodUsuario', dados['CodUsuario'])
          .equals(
            'CodSetorEstoqueUsuario',
            sp ? setor : dados['CodSetorEstoqueUsuario'],
          ),
    );
    const identidade = ['Item', 'CodProduto', 'CodUnidadeMedida'];
    if (identidade.any((k) => antes[k] != cobertura[k]) ||
        cobertura['Falta'] != antes['QuantidadeFaltaEstoque']) {
      _falha();
    }
    if (atualizar != null) await atualizar();
    final depois = await saldo();
    if ([
      ...identidade,
      'Quantidade',
      'QuantidadeSeparacao',
      'QuantidadeFaltaEstoque',
    ].any((k) => antes[k] != depois[k])) {
      _falha();
    }
    return depois;
  }
}
