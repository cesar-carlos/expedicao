import '../app/app_error.dart';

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
    required int codEmpresa,
  }) async {
    final usuarioConsultaRep = UsuarioConsultaRepository();
    if (codUsuario <= 0 || codEmpresa <= 0) return null;
    final filtros = QueryBuilder()
        .equals('CodUsuario', codUsuario)
        .equals('CodEmpresa', codEmpresa)
        .allRows(orderField: 'CodUsuario');
    final perfil = (await usuarioConsultaRep.select(filtros)).singleOrNull;
    if (perfil == null ||
        perfil.codEmpresa != codEmpresa ||
        perfil.codUsuario != codUsuario ||
        perfil.ativo != 'S') {
      return null;
    }
    return perfil;
  }

  static Future<void> revalidar(
    UsuarioConsultaMoldel perfil, {
    required bool separacao,
  }) async {
    final atual = await selectConsulta(
      perfil.codUsuario,
      codEmpresa: perfil.codEmpresa,
    );
    if (atual == null ||
        (separacao
            ? (atual.codSetorEstoque ?? 0) != (perfil.codSetorEstoque ?? 0)
            : (atual.codSetorConferencia ?? 0) !=
                  (perfil.codSetorConferencia ?? 0)) ||
        atual.editaCarrinhoOutroUsuario != perfil.editaCarrinhoOutroUsuario ||
        atual.salvaCarrinhoOutroUsuario != perfil.salvaCarrinhoOutroUsuario ||
        atual.excluiCarrinhoOutroUsuario != perfil.excluiCarrinhoOutroUsuario) {
      throw AppError('Perfil alterado. Reabra o documento pelo ERP.');
    }
  }

  static Future<bool> podeFinalizarConferenciaDeOutro({
    required int codEmpresa,
    required int codUsuario,
    required bool cancelar,
  }) async {
    final perfil = await selectConsulta(codUsuario, codEmpresa: codEmpresa);
    return perfil != null &&
        (cancelar
                ? perfil.excluiCarrinhoOutroUsuario
                : perfil.salvaCarrinhoOutroUsuario) ==
            'S';
  }
}
