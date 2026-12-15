import '../../app/app_error.dart';
import '../../model/expedicao_situacao_model.dart';
import '../../model/repository_event_listener_model.dart';
import '../socket_event_repository.dart';

import '../finalizacao_documento_repository.dart';

class FinalizacaoSeparacaoEventRepository extends SocketEventRepository {
  static final instancia = FinalizacaoSeparacaoEventRepository._();

  FinalizacaoSeparacaoEventRepository._() {
    bind('separacao.finalizar.listen', Event.update);
  }
}

class FinalizacaoSeparacaoRepository extends FinalizacaoDocumentoRepository {
  static void validarCrud(String situacao, {String origem = 'SE'}) {
    if (origem.trim().toUpperCase() == 'SE' &&
        ExpedicaoSituacaoModel.resultadosSeparacao.contains(
          situacao.trim().toUpperCase(),
        )) {
      throw AppError(
        '[50092] Use separacao.finalizar para fechar o documento e o percurso.',
      );
    }
  }

  FinalizacaoSeparacaoRepository({
    required super.socket,
    required super.sessao,
    required super.separacao,
    required super.empresa,
    required super.percurso,
    required super.usuario,
  });
}
