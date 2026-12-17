import 'package:app_expedicao/src/app/app_client_http.dart';
import 'package:app_expedicao/src/model/versao_app.dart';

class ControleVersao {
  static const nome = 'app_expedicao';
  static const nomeMinima = '$nome.minima';
  static const _limite = 1500;
  final AppClientHttp http;

  ControleVersao(this.http);

  Future<PoliticaVersao> consultar() async {
    VersaoApp? minima;
    VersaoApp? disponivel;
    final codigos = <int>{};
    int? total;
    for (var pagina = 1; ; pagina++) {
      final resposta = await http.get<dynamic>(
        '/expedicao/versaoapp?NomeApp=$nome&Page=$pagina&Limit=$_limite',
      );
      if (resposta.data case {
        'page': int atual,
        'limit': _limite,
        'total': int quantidade,
        'data': List linhas,
      }) {
        total ??= quantidade;
        final esperado = (total - codigos.length).clamp(0, _limite);
        if (atual != pagina ||
            total != quantidade ||
            total < 0 ||
            linhas.length != esperado) {
          throw const FormatException('Página de versões incompleta');
        }
        for (final linha in linhas) {
          if (linha is! Map ||
              linha['CodVersaoApp'] is! int ||
              !codigos.add(linha['CodVersaoApp'] as int) ||
              linha['NomeApp'] is! String) {
            throw const FormatException('Cadastro de versão inválido');
          }
          // NomeApp usa LIKE no servidor. Só as duas chaves globais são nossas.
          final chave = (linha['NomeApp'] as String).trim().toLowerCase();
          if (chave != nome && chave != nomeMinima) continue;
          final empresa = (linha['IdEmpresa'] ?? '').toString().trim();
          final executavel = (linha['IdExecutavel'] ?? '')
              .toString()
              .trim()
              .toLowerCase();
          if (empresa.isNotEmpty && empresa != '*') continue;
          if (executavel.isNotEmpty && executavel != nome) continue;
          final ativo = linha['Ativo']?.toString().trim().toUpperCase();
          if (ativo == 'N') continue;
          if (ativo != 'S' || linha['Versao'] is! String) {
            throw const FormatException('Política de versão inválida');
          }
          final versao = VersaoApp.parse(linha['Versao'] as String);
          if (chave == nomeMinima) {
            if (minima == null || versao.compareTo(minima) > 0) minima = versao;
          } else if (disponivel == null || versao.compareTo(disponivel) > 0) {
            disponivel = versao;
          }
        }
        if (codigos.length == total) {
          return PoliticaVersao(minima: minima, disponivel: disponivel);
        }
      } else {
        throw const FormatException('Resposta de versões inválida');
      }
    }
  }
}
