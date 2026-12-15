import '../../model/repository_event_listener_model.dart';
import '../socket_event_repository.dart';

class AgrupamentoConferenciaEventRepository extends SocketEventRepository {
  static final instancia = AgrupamentoConferenciaEventRepository._();
  AgrupamentoConferenciaEventRepository._() {
    bind('conferencia.carrinho.agrupar.listen', Event.update);
    bind('conferencia.carrinho.desagrupar.listen', Event.update);
  }
}
