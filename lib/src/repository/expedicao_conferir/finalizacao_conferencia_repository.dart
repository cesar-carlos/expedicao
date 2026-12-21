import '../../model/repository_event_listener_model.dart';
import '../socket_event_repository.dart';

import '../finalizacao_documento_repository.dart';

class FinalizacaoConferenciaEventRepository extends SocketEventRepository {
  static final instancia = FinalizacaoConferenciaEventRepository._();

  FinalizacaoConferenciaEventRepository._() {
    bind('conferencia.finalizar.listen', Event.update);
  }
}

class FinalizacaoConferenciaRepository extends FinalizacaoDocumentoRepository {
  FinalizacaoConferenciaRepository({
    required super.socket,
    required super.sessao,
    super.versaoPausa,
    super.operacao,
    required int conferencia,
    required super.separacao,
    required super.empresa,
    required super.percurso,
    required super.usuario,
  }) : super(conferencia: conferencia);
}
