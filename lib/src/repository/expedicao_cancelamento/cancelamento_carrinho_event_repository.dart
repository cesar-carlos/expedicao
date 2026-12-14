import '../../model/repository_event_listener_model.dart';
import '../socket_event_repository.dart';

class CancelamentoCarrinhoEventRepository extends SocketEventRepository {
  static final instancia = CancelamentoCarrinhoEventRepository._();

  CancelamentoCarrinhoEventRepository._() {
    bind('separacao.carrinho.cancelar.listen', Event.update);
    bind('separacao.carrinho.salvar.listen', Event.update);
  }
}
