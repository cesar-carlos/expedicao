import '../../model/repository_event_listener_model.dart';
import '../socket_event_repository.dart';

class CancelamentoCarrinhoEventRepository extends SocketEventRepository {
  static final instancia = CancelamentoCarrinhoEventRepository._();

  CancelamentoCarrinhoEventRepository._() {
    bind('separacao.iniciar.listen', Event.update);
    bind('separacao.carrinho.cancelar.listen', Event.update);
    bind('separacao.carrinho.separarTudo.listen', Event.update);
    bind('separacao.carrinho.reconferirTudo.listen', Event.update);
    bind('separacao.carrinho.salvar.listen', Event.update);
    bind('separacao.carrinho.recuperar.listen', Event.update);
    bind('separacao.carrinho.recuperar.itens.listen', Event.update);
    bind('separacao.carrinho.abrir.listen', Event.update);
    bind('separacao.carrinho.reabrir.listen', Event.update);
  }
}
