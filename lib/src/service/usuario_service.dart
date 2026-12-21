import 'package:app_expedicao/src/model/usuario_consulta.dart';
import 'package:app_expedicao/src/repository/usuario/usuario_consulta_repository.dart';
import 'package:app_expedicao/src/repository/usuario/usuario_repository.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';
import 'package:app_expedicao/src/model/usuario.model.dart';

class UsuarioService {
  UsuarioService();

  static Future<UsuarioModel?> select(int codUsuario) async {
    final usuarioRep = UsuarioRepository();
    final result = await usuarioRep.select(
      QueryBuilder().equals('CodUsuario', codUsuario),
    );
    if (result.isEmpty) return null;
    return result.first;
  }

  static Future<UsuarioConsultaMoldel?> selectConsulta(
    int codUsuario, {
    int? codEmpresa,
  }) async {
    final usuarioConsultaRep = UsuarioConsultaRepository();
    final filtros = QueryBuilder().equals('CodUsuario', codUsuario);
    if (codEmpresa != null) filtros.equals('CodEmpresa', codEmpresa);
    final result = await usuarioConsultaRep.select(filtros);
    if (result.isEmpty ||
        (codEmpresa != null &&
            result.any(
              (u) => u.codEmpresa != codEmpresa || u.codUsuario != codUsuario,
            ))) {
      return null;
    }
    return result.first;
  }

  static Future<bool> podeFinalizarConferenciaDeOutro({
    required int codEmpresa,
    required int codUsuario,
    required bool cancelar,
  }) async {
    if (codEmpresa <= 0 || codUsuario <= 0) return false;
    final operadores = await UsuarioConsultaRepository().select(
      QueryBuilder()
          .equals('CodEmpresa', codEmpresa)
          .equals('CodUsuario', codUsuario)
          .allRows(orderField: 'CodUsuario'),
    );
    // A consulta pode repetir o operador por login. O servidor valida
    // a unicidade do CaixaOperador e a permissão na mesma transação.
    return operadores.isNotEmpty &&
        operadores.every(
          (o) =>
              o.codEmpresa == codEmpresa &&
              o.codUsuario == codUsuario &&
              o.ativo == 'S' &&
              (cancelar
                      ? o.excluiCarrinhoOutroUsuario
                      : o.salvaCarrinhoOutroUsuario) ==
                  'S',
        );
  }
}
