import '../../model/repository_event_listener_model.dart';
import '../socket_event_repository.dart';

class AberturaConferenciaEventRepository extends SocketEventRepository {
  static final instancia = AberturaConferenciaEventRepository._();

  AberturaConferenciaEventRepository._() {
    bind('conferencia.carrinho.abrir.listen', Event.insert);
  }
}
