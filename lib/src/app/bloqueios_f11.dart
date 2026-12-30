import 'app_error.dart';
import 'app_socket_config.dart';

/// Leitura momentânea. A ciência física não emite aviso de liberação.
class BloqueiosF11 {
  final AppSocketConfig socket;
  final int empresa, documento;
  final String servidor;
  final int? Function(int, String) localizar;
  int _geracao = 0;
  Set<int>? _carrinhos;
  bool _fechamento = true;
  BloqueiosF11(this.socket, this.empresa, this.documento, this.localizar)
    : servidor = socket.servidor;

  static bool _codigoValido(Object? valor) =>
      valor is int && valor > 0 && valor <= 2147483647;

  bool restrito(int carrinho) =>
      !_codigoValido(carrinho) || (_carrinhos?.contains(carrinho) ?? true);

  Future<void> consultar() async {
    final rodada = ++_geracao;
    final sessao = socket.sessionId;
    final revisao = socket.recovery.revision;
    try {
      if (!_codigoValido(empresa) || !_codigoValido(documento)) {
        throw AppError('Confira a empresa e a separação antes de prosseguir.');
      }
      final resposta = await socket.request(
        eventSuffix: 'separacao.carrinho.recuperar.bloqueios',
        payload: {
          'Where': [
            {'key': 'CodEmpresa', 'value': empresa},
            {'key': 'CodSepararEstoque', 'value': documento},
          ],
        },
      );
      final dados = resposta['Data'];
      final r = dados is List ? dados.singleOrNull : null;
      final ids = r is Map ? r['CarrinhosBloqueados'] : null;
      if (sessao == null ||
          sessao != socket.sessionId ||
          servidor != socket.servidor ||
          revisao != socket.recovery.revision ||
          rodada != _geracao ||
          r is! Map ||
          r.length != 4 ||
          r['CodEmpresa'] is! int ||
          r['CodEmpresa'] != empresa ||
          r['CodSepararEstoque'] is! int ||
          r['CodSepararEstoque'] != documento ||
          r['FechamentoBloqueado'] is! bool ||
          ids is! List ||
          ids.any((v) => !_codigoValido(v)) ||
          (ids.isEmpty && r['FechamentoBloqueado'] == true) ||
          ids.indexed.any((e) => e.$1 > 0 && e.$2 <= ids[e.$1 - 1])) {
        throw AppError(
          'Não foi possível validar as restrições do F11. Atualize a separação.',
        );
      }
      _carrinhos = ids.cast<int>().toSet();
      _fechamento = r['FechamentoBloqueado'];
    } catch (_) {
      if (rodada == _geracao) _carrinhos = null;
      rethrow;
    }
  }

  Future<void> autorizar(String evento, dynamic mutation) async {
    if (evento == 'separar.update' ||
        evento == 'separacao.iniciar' ||
        AppSocketConfig.resolucoesSE.contains(evento)) {
      return;
    }
    await consultar();
    if (evento == 'separacao.finalizar') {
      if (_fechamento) {
        throw AppError(
          'Conclua a revisão física do F11 antes de finalizar a separação.',
        );
      }
      return;
    }
    for (final d in mutation is List ? mutation : [mutation]) {
      if (d is! Map ||
          d['CodEmpresa'] != empresa ||
          d['CodSepararEstoque'] != documento) {
        throw AppError('Confira o documento antes de prosseguir.');
      }
      final id =
          d['CodCarrinho'] ??
          (evento == 'separacao.item.delete'
              ? localizar(d['CodCarrinhoPercurso'], d['ItemCarrinhoPercurso'])
              : null);
      if (id is! int || restrito(id)) {
        throw AppError(
          'Confira o carrinho e conclua a revisão física do F11 antes de alterar os itens.',
        );
      }
    }
  }
}
