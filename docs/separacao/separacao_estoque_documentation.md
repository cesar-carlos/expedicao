# Separação de estoque

Para validar a operação no Windows, consulte o [roteiro de testes](../validacao-windows.md). Veja também as regras do [leitor para produtos repetidos](../contratos/conversao-unidade.md#mesmo-produto-em-várias-linhas) e o [diagnóstico do F9](../feature/falta-estoque/README.md).

## Recuperar carrinho ou itens pelo F11

Use **Recuperar Carrinho** quando o último uso da etiqueta foi cancelado nesta separação ou em outra separação que foi integralmente cancelada na mesma empresa. A grade de carrinhos pode estar vazia. O sistema consulta o histórico da etiqueta, inclusive os estágios cancelados.

1. Na tela de separação, pressione **F11**. Em `AGUARDANDO`, a janela mostra **Iniciar separação e recuperar**. Em `SEPARANDO`, mostra **Recuperar Carrinho**.
2. Leia a etiqueta do carrinho ativo e `LIBERADO`. Escolha **Continuar**. Essa ação consulta os dados sem reservar o carrinho. Não é preciso usar F4 antes.
3. Confira as separações de origem e destino, os códigos, as unidades e as quantidades em **Recuperar** e **Retirar**. Em carrinhos grandes, use a roda do mouse ou a barra de rolagem da grade para conferir até o último produto. Passe o mouse sobre uma descrição abreviada para ler o nome completo. Verifique o conteúdo físico do carrinho. Se ele não corresponder à prévia, desista com **Esc** e confira a etiqueta. Sem saldo permitido, a única opção é **Fechar**.
4. Confirme com **1 - Sim** ou **F12**. Aguarde o sucesso antes de retirar fisicamente as sobras indicadas. Cada estágio de origem pode ser aproveitado uma vez, inclusive quando só parte do conteúdo é aproveitável.
5. Confira a faixa `SEPARANDO`, o novo estágio do carrinho e as quantidades recuperadas. O servidor mantém o estágio cancelado no histórico. Se recusar o pedido, desfaz também o início da separação solicitado pelo F11.

**Com o carrinho já aberto em edição**, use **Recuperar itens (F11)** se o uso imediatamente anterior desse mesmo carrinho foi cancelado nesta separação ou em outra integralmente cancelada. A recuperação acrescenta ao estágio aberto apenas o que ainda cabe no pedido e no setor do operador. As bipagens existentes e as faltas ativas reduzem o saldo. Veja o [exemplo de cálculo](../contratos/recuperar-carrinho.md#quantidade-recuperada).

Nos dois fluxos, a coluna **Situação** indica o que fazer com as unidades restantes de cada produto. A prévia já desconta as unidades físicas registradas no carrinho de destino.

| Situação | Recuperar | Retirar | Exemplo |
| --- | --- | --- | --- |
| Recuperar integralmente | Maior que zero | Zero | O pedido aceita as 6 unidades restantes. |
| Recuperar parcialmente | Maior que zero | Maior que zero | De 6 unidades, recupere 4 e retire 2 após a confirmação. |
| Retirar integralmente | Zero | Maior que zero | O produto saiu do pedido e sobram 6 unidades. |
| Sem ajuste | Zero | Zero | As unidades já estão contabilizadas no carrinho. |

**Após a confirmação do servidor**, confira a etiqueta e a grade **Recuperação confirmada**. **Recuperado** mostra o que entrou na separação. **Sobra** mostra o excedente previsto. **Retirado** mostra o total já registrado. **Pendente** indica a diferença.

1. Confira o conteúdo físico antes de retirar qualquer produto. Na linha da sobra, escolha **Registrar** e informe o **total já retirado**, incluindo o que registrou antes.
2. Se a sobra era de 4 unidades e você retirou 2, registre 2. Quando retirar as outras 2, informe 4. O sistema aceita até quatro casas decimais.
3. Confira o retorno de cada registro. Quando todas as retiradas estiverem concluídas, use **Conferi e retirei as sobras** ou F12. Sem sobras, use **Conferi os produtos**. **Revisar depois** ou Esc libera a estação e conserva a pendência. Retome com F11.

**Se a conexão cair**, reabra a separação de destino com o mesmo operador. A estação original pode resolver uma tentativa sem resposta. Recuperações já gravadas e ainda sem revisão também aparecem em outra estação do mesmo servidor. Confira a etiqueta, o percurso e o estágio. Se aparecer o tempo da reserva, use **Atualizar** ou F12 para consultar a disponibilidade. A outra estação pode renovar a reserva de até dois minutos. Aguarde a grade antes de movimentar produtos.

**Ao retomar**, mesmo que outra estação tenha liberado o carrinho sem registrar nenhuma retirada, escolha **Contar** em cada linha com sobra. Informe quanto do excedente ainda está fisicamente no carrinho, inclusive zero. Deixe de fora os produtos que pertencem ao pedido. Confira o valor e use **Confirmar contagem**. Só depois de contar todas as sobras volte a retirar produtos e usar **Registrar**.

Por exemplo, se a sobra era 10 e o sistema já registrou 4 retiradas, aparecem 6 pendentes. Se restam somente 3 de excesso no carrinho, informe **3** na contagem. O sistema registra o acumulado de 7 e ficam 3 para retirar. Se encontrar mais que as 6 pendentes, pare e solicite supervisão.

Se o carrinho mudou, a coluna **Sobra** é histórica. Verifique o conteúdo atual e evite repetir retiradas. Se a recuperação não foi aplicada, não retire produtos por essa tentativa. Consulte o [diagnóstico de recusas e resposta perdida](../contratos/recuperar-carrinho.md#falha-e-revisão).

**Supervisão F11** permite que um supervisor autorizado escolha uma revisão pendente da separação. Use **Consultar reserva** quando outra estação estiver revisando. Se houver sobras e o histórico mudou, somente um supervisor poderá concluir após conferir fisicamente o carrinho. Não use o plano antigo para repetir retiradas.

Se você recuperou o carrinho e também tem permissão de supervisor, a tela identifica a **Supervisão** quando o histórico mudou e havia sobras previstas. Confira o carrinho antes de confirmar. O aviso de leitura vale tanto para a recuperação pela tela inicial quanto para a recuperação dentro do carrinho.

Se a conexão cair ao confirmar a supervisão, reabra a mesma separação na estação em que confirmou, com seu usuário de supervisor. O aplicativo consulta a revisão original. Se a grade reaparecer, confira o carrinho antes de confirmar novamente.

Quando aparecer **Revisão confirmada**, confira o carrinho, a separação, o percurso e o estágio. Use **Li o aviso** ou F12. Essa ação registra a leitura somente nesta estação. Não repita as retiradas. Se usar **Ler depois** ou Esc, o aviso ficará salvo mesmo se fechar o aplicativo. Use F11 ou reabra a mesma separação com seu usuário para confirmar a leitura antes de continuar.

## Reabrir ou cancelar um carrinho

Use **Reabrir Carrinho (F6)** para editar um estágio finalizado (`SEPARADO`) enquanto o documento permanece `SEPARANDO`. O operador deve ser o autor ou ter permissão para editar carrinho de outro usuário. Para recuperar um estágio cancelado, consulte [F11](../contratos/recuperar-carrinho.md).

Para retirar apenas uma falta, use a lixeira da marca. Para cancelar todo o estágio, confira o carrinho e as faltas na confirmação. Se a API recusar o percurso após F6, siga o [diagnóstico de cancelamento integral](../contratos/cancelamento-carrinho.md).

## 🏗️ Arquitetura do Sistema

### Estrutura de Páginas

#### 1. **SepararPage** (`lib/src/pages/separar/`)

- **Página principal** para gerenciamento geral da separação
- Contém interface para adicionar carrinhos, gerenciar observações e finalizar separação
- **Localização**: `lib/src/pages/separar/separar_page.dart`

#### 2. **SeparacaoPage** (`lib/src/pages/separacao/`)

- **Página modal** para execução detalhada da separação
- Interface para escaneamento de produtos e validação de quantidades
- **Localização**: `lib/src/pages/separacao/separacao_page.dart`

### Controllers Principais

#### **SepararController** (`lib/src/pages/separar/separar_controller.dart`)

```dart
class SepararController extends GetxController {
  // Gerencia o fluxo geral de separação
  // Controla carrinhos e validações
  // Gerencia estados da separação

  Future<void> onAdicionarCarrinho() // Adiciona carrinho à separação
  Future<void> btnFinalizarSeparacao() // Finaliza o processo de separação
  Future<void> recuperarCarrinho() // Recupera carrinho cancelado
  Future<void> btnAdicionarObservacao() // Adiciona observações/histórico
}
```

#### **SeparacaoController** (`lib/src/pages/separacao/separacao_controller.dart`)

```dart
class SeparacaoController extends GetxController {
  // Controla a separação individual de itens
  // Gerencia escaneamento de códigos de barras
  // Valida quantidades e setores de estoque

  Future<void> _addItemSeparacao() // Adiciona item à separação
  Future<void> onSepararTudo() // Separa todos os itens de uma vez
  Future<void> onReconferirTudo() // Reconferir todos os itens
  Future<void> onRecuperarItens() // Recupera o saldo do uso anterior do mesmo carrinho
}
```

## 🔧 Serviços de Separação

| Operação | Serviço e responsabilidade |
| --- | --- |
| Adicionar carrinho (F4) | [SepararServices.iniciar](../../lib/src/service/separar_services.dart) prepara o percurso e o documento para a abertura comum. |
| Recuperar carrinho ou itens (F11) | [PercursoSeparacao.prepararRecuperacao](../../lib/src/service/percurso_separacao.dart) valida o histórico, solicita a [recuperação em uma transação](../contratos/recuperar-carrinho.md) e relê o destino. Em `AGUARDANDO`, o próprio comando inicia a separação. |
| Bipar um produto | [SeparacaoAdicionarItemService.add](../../lib/src/service/separacao_adicionar_item_service.dart) registra uma leitura física individual. |
| Separar ou reconferir tudo (F7 e F8) | [LoteSeparacao](../../lib/src/service/lote_separacao.dart) prepara os lotes por setor. |
| Finalizar o documento (F12) | [SepararFinalizarService](../../lib/src/service/separar_finalizar_service.dart) solicita o fechamento e verifica o resultado. O servidor cria a conferência ou a armazenagem quando aplicável. |

### **SepararConsultaServices** (`lib/src/service/separar_consultas_services.dart`)

```dart
class SepararConsultaServices {
  Future<ExpedicaoSepararConsultaModel?> separar() // Consulta dados da separação
  Future<List<ExpedicaoSepararItemConsultaModel>> itensSaparar() // Consulta itens para separar
  Future<List<ExpedicaoSeparacaoItemConsultaModel>> itensSeparacao() // Consulta itens separados
  Future<bool> isComplete() // Verifica se separação está completa
  Future<bool> cartIsValid(int codCarrinho) // Valida carrinho
  Future<bool> existsOpenCart() // Verifica se existem carrinhos abertos
}
```

## 📊 Modelos de Dados

### **ExpedicaoSepararModel** (`lib/src/model/expedicao_separar_model.dart`)

```dart
class ExpedicaoSepararModel {
  final int codEmpresa;
  final int codSepararEstoque;
  final int codTipoOperacaoExpedicao;
  final String tipoEntidade;
  final int codEntidade;
  final String nomeEntidade;
  final String situacao;
  final DateTime data;
  final String hora;
  final int codPrioridade;
  final String? historico;
  final String? observacao;
  // Campos de cancelamento...
}
```

### **ExpedicaoSeparacaoItemModel** (`lib/src/model/expedicao_separacao_item_model.dart`)

```dart
class ExpedicaoSeparacaoItemModel {
  final int codEmpresa;
  final int codSepararEstoque;
  final String item;
  final String sessionId;
  final String situacao;
  final int codCarrinhoPercurso;
  final String itemCarrinhoPercurso;
  final int codSeparador;
  final String nomeSeparador;
  final DateTime dataSeparacao;
  final String horaSeparacao;
  final int codProduto;
  final String codUnidadeMedida;
  final double quantidade;
}
```

### **ExpedicaoSepararItemConsultaModel** (`lib/src/model/expedicao_separar_item_consulta_model.dart`)

```dart
class ExpedicaoSepararItemConsultaModel {
  final int codEmpresa;
  final int codSepararEstoque;
  final String item;
  final int codProduto;
  final String nomeProduto;
  final String codUnidadeMedida;
  final String nomeUnidadeMedida;
  final int? codSetorEstoque;
  final String? nomeSetorEstoque;
  final String? codigoBarras;
  final String? endereco;
  final double quantidade;
  final double quantidadeSeparacao;
  // Outros campos...
}
```

### **ExpedicaoSeparacaoItemConsultaModel** (`lib/src/model/expedicao_separacao_item_consulta_model.dart`)

```dart
class ExpedicaSeparacaoItemConsultaModel {
  final int codEmpresa;
  final int codSepararEstoque;
  final String item;
  final int codCarrinho;
  final String nomeCarrinho;
  final int codProduto;
  final String nomeProduto;
  final int codSeparador;
  final String nomeSeparador;
  final DateTime dataSeparacao;
  final String horaSeparacao;
  final double quantidade;
  // Outros campos...
}
```

### **ExpedicaoSepararItemUnidadeMedidaConsultaModel** (`lib/src/model/expedicao_separar_item_unidade_medida_consulta_model.dart`)

```dart
class ExpedicaoSepararItemUnidadeMedidaConsultaModel {
  final int codEmpresa;
  final int codSepararEstoque;
  final int codProduto;
  final String codUnidadeMedida;
  final String unidadeMedidaDescricao;
  final String tipoFatorConversao; // 'M' ou outro
  final double fatorConversao;
  final String? codigoBarras; // ConversaoUnidadeMedida.Codigo (alias SQL CodigoBarras)
}
```

## 🔍 Regras de Validação

### **1. Validação de Código de Barras/Código do Produto**

```dart
// Verifica se o produto existe na lista de separação
if (!_separarGridController.existsBarCode(scanValue.trim()) &&
    !_separarGridController.existsCodProduto(
        AppHelper.tryStringToIntOrZero(scanValue.trim()))) {
  // ERRO: Produto não encontrado na lista de separação
}
```

### **2. Validação de Setor de Estoque**

Contrato completo: [setor-estoque.md](../contratos/setor-estoque.md).

Bloqueia só se **usuário e item** tiverem setor **maior que zero** e os códigos forem diferentes. `null` ou `0` no usuário ou no item libera. Separação usa `codSetorEstoque` no usuário; conferência usa `codSetorConferencia`. O item é sempre `codSetorEstoque`.

```dart
if (!AppHelper.setorPermitido(
      _processoExecutavel.codSetorEstoque, // ou codSetorConferencia
      item.codSetorEstoque,
    )) {
  // ERRO: Produto fora do setor
}
```

### **3. Validação de Quantidade**

```dart
// Verifica se a quantidade não excede o necessário
if ((qtdConferencia + itemSepararConsulta.quantidadeSeparacao) >
    itemSepararConsulta.quantidade) {
  // ERRO: Quantidade maior que a quantidade a separar
}
```

### **4. Conversão de Unidades de Medida**

Contrato: [conversao-unidade.md](../contratos/conversao-unidade.md).

No banco: `ConversaoUnidadeMedida.Codigo`. No modelo: `codigoBarras` (alias SQL `CodigoBarras`). Carga na tela inicial (`itensSapararUnidades`), documento inteiro, páginas de 500, memória em `_itemUnids`. O carrinho reusa.

O leitor aceita `5*codigo` (ou código de barras) além do campo **Quantidade**. O parse do atalho vem **antes** da busca; depois valem as mesmas regras: `Codigo` antes de `CodProduto`, fator de conversão, setor, teto da linha (incluindo falta). Sem `*` o campo Quantidade continua como hoje. Não usar `isBarCode` (tamanho > 6) para achar conversão. Aplicar o fator **antes** de validar quantidade restante.

```dart
final unidadeMedida = _separarGridController.findUnidadeByCodigo(scanValue);
if (unidadeMedida != null &&
    unidadeMedida.codProduto == itemSepararConsulta.codProduto) {
  if (unidadeMedida.tipoFatorConversao != 'M') {
    qtdConferencia = qtdConfDigitada / unidadeMedida.fatorConversao;
  } else {
    qtdConferencia = qtdConfDigitada * unidadeMedida.fatorConversao;
  }
}
```

### **5. Validação de Carrinho**

```dart
Future<bool> cartIsValid(int codCarrinho) {
  // Verifica se quantidade separada não excede quantidade a separar
  // Agrupa por produto e soma quantidades
  // Retorna false se algum produto exceder
}
```

### **6. Validação de Separação Completa**

```dart
Future<bool> isComplete() {
  // Verifica se todos os itens foram separados completamente
  return itensSaparar.every((el) => el.quantidade == el.quantidadeSeparacao);
}
```

## 🎯 Estados e Situações

### **Estados da Separação** (`ExpedicaoSituacaoModel`)

```dart
abstract class ExpedicaoSituacaoModel {
  static const aguardando = 'AGUARDANDO';
  static const separando = 'SEPARANDO';
  static const separado = 'SEPARADO';
  static const cancelada = 'CANCELADA';
  static const finalizada = 'FINALIZADA';
  // Outros estados...
}
```

### **Estados do Carrinho** (`ExpedicaoCarrinhoSituacaoModel`)

```dart
abstract class ExpedicaoCarrinhoSituacaoModel {
  static const emSeparacao = 'EM SEPARACAO';
  static const liberado = 'LIBERADO';
  static const separando = 'SEPARANDO';
  static const separado = 'SEPARADO';
  static const cancelado = 'CANCELADO';
  // Outros estados...
}
```

### **Estados dos Itens** (`ExpedicaoItemSituacaoModel`)

```dart
abstract class ExpedicaoItemSituacaoModel {
  static const String separado = 'SP';
  static const String cancelado = 'CA';
  static const String pendente = 'PE';
  static const String conferido = 'CO';
  // Outros estados...
}
```

## ⌨️ Atalhos de Teclado

### **SepararPage**

- **F4**: Adicionar Carrinho
- **F5**: Histórico/Observação
- **F11**: Recuperar Carrinho
- **F12**: Finalizar Separação
- **ESC**: Sair (com confirmação)

### **SeparacaoPage**

- **F7**: Separar tudo
- **F8**: Reconferir tudo
- **F9**: Registrar falta (disponível em produção desde 1.2.10+20)
- **F11**: Recuperar itens
- **F12**: Finalizar carrinho
- **ESC**: Fechar modal

## 🔄 Fluxo de Separação

### **1. Inicialização**

1. Usuário acessa a página de separação
2. Sistema carrega dados da separação
3. Sistema verifica se há carrinhos em andamento

### **2. Escolha do carrinho**

Para recuperar um carrinho cancelado, siga o [fluxo do F11](#recuperar-carrinho-ou-itens-pelo-f11). Para a abertura comum, use F4.

1. Usuário clica em "Adicionar Carrinho" (F4)
2. Sistema exibe dialog de seleção de carrinho
3. Sistema valida se carrinho está liberado
4. Sistema adiciona carrinho ao processo de separação

### **3. Escaneamento de Produtos**

1. Usuário escaneia código de barras ou digita código do produto
2. Sistema valida se produto existe na lista de separação
3. Sistema verifica setor (`AppHelper.setorPermitido`: usuário `codSetorEstoque`, item `codSetorEstoque`; `null` ou `0` libera)
4. Usuário informa quantidade
5. Sistema aplica conversão de unidades se necessário
6. Sistema valida se quantidade não excede o necessário
7. Sistema adiciona item ao carrinho

### **4. Operações em Lote**

[Veja o exemplo do F7 e do F8 por setor](./f7-f8-por-setor.md). **F8 também remove as bipagens manuais permitidas anteriores ao F7** no estágio atual. O total da separação continua incluindo os outros carrinhos.

- [**Separar tudo (F7)**](../contratos/separar-conferir-tudo.md) inclui no carrinho os saldos pendentes permitidos pelo setor do operador.
- [**Reconferir tudo (F8)**](../contratos/reconferir-tudo.md) remove em uma transação as leituras físicas permitidas do carrinho. Mantém as faltas (`QE`), as leituras dos outros setores e dos outros carrinhos.
- **Registrar falta (F9)**: O F9 sugere o saldo restante da linha pedida. Se ela já possui ocorrência ativa, a V15 abre **Alterar falta de estoque** com o total atual. Confirmar substitui esse total e preserva a marca `QE`. A lixeira da linha `QE` (`separacao.item.delete`) cancela a ocorrência só com o carrinho ainda `SEPARANDO`; reconferir tudo **não** apaga a marca. [Falta de estoque](../feature/falta-estoque/README.md)
- [**Recuperar itens (F11)**](#recuperar-carrinho-ou-itens-pelo-f11) traz o saldo elegível do estágio cancelado imediatamente anterior do mesmo carrinho.

### **5. Finalização**

**F12 no carrinho** valida e salva o estágio. Para produtos com falta, confere o físico ativo mais as marcas `QE` por produto e unidade contra a demanda. As marcas permanecem separadas do físico.

**[F12 na tela principal](../contratos/finalizacao-separacao.md)** verifica pendências e carrinhos abertos. O desktop envia um único comando `separacao.finalizar`. O servidor fecha o documento e o percurso na mesma transação e grava o recibo.

Ao salvar ou cancelar o último carrinho aberto, o servidor também pode finalizar a separação se a demanda estiver coberta. O desktop relê os dados e exibe `SEPARADO`, `SEPARADO PARCIAL` ou `PENDENCIA ESTOQUE` conforme o resultado. Se a conexão cair, aguarde a [verificação do fechamento](../contratos/finalizacao-separacao.md#fechamento-ao-salvar-ou-cancelar).

## 🔧 Funcionalidades Especiais

### **1. Conversão de Unidades**

- Sistema suporta múltiplas unidades de medida por produto
- Conversão automática baseada em fator de conversão
- Tipo de fator: 'M' (multiplicação) ou outro (divisão)

### **2. Validação de Setor**

Contrato: [setor-estoque.md](../contratos/setor-estoque.md).

- Usuário só separa produtos do próprio setor (`ProcessoExecutavelModel.codSetorEstoque`)
- Conferência usa a mesma regra com `codSetorConferencia` no usuário e `codSetorEstoque` no item
- Libera se o usuário **ou** o item estiver sem setor (`null` ou `0`; só `> 0` conta)
- Vale no scan, na exclusão do item no carrinho e no **Registrar falta** (`AppHelper.setorPermitido`: usuário × produto, só se os dois forem `> 0`)
- F7, F8 e os dois fluxos do F11 respeitam a mesma regra de setor na separação. As grades continuam mostrando todos os itens.

### **3. Controle de Sessão**

- Cada item separado é associado a uma sessão
- Permite rastreamento de quem separou cada item
- Registra data e hora da separação

### **4. Integração com Socket**

- Atualizações em tempo real
- Sincronização entre usuários
- Notificações de mudanças de estado

## 📡 Sistema de Eventos e Listeners

A regra vigente de `allEvent`, situação e grade **não** está neste arquivo (trechos abaixo misturam `SEPARANDO` com carrinho finalizado). Use:

- [Listen da situação](../contratos/listen-situacao.md)
- [Proteções do servidor](../contratos/protecoes-servidor.md) — `servidor.emergencia.listen` já neste desktop
- [Chave de Item](../contratos/item-chave.md)
- [Modais](../contratos/modais.md)

### **Arquitetura de Eventos**

O sistema utiliza um padrão de eventos em tempo real baseado em Socket.IO para sincronização entre usuários e atualizações automáticas da interface.

### **Event Contracts** (`lib/src/contract/event_contract.dart`)

```dart
abstract class EventContract {
  List<RepositoryEventListenerModel> get listener;
  void addListener(RepositoryEventListenerModel listerner);
  void removeListener(RepositoryEventListenerModel listerner);
  void removeListeners(List<RepositoryEventListenerModel> listerners);
  void removeListenerById(String id);
  void removeAllListener();
}
```

### **Tipos de Eventos** (`lib/src/model/repository_event_listener_model.dart`)

```dart
enum Event { insert, update, delete, emergencia }

class RepositoryEventListenerModel {
  String id;                    // ID único do listener
  Event event;                  // Tipo de evento (insert, update, delete, emergencia)
  Callback callback;            // Função callback executada no evento
  bool allEvent;                // Se deve escutar eventos da própria sessão
}
```

### **Modelo de Evento Base** (`lib/src/model/basic_event_model.dart`)

```dart
class BasicEventModel {
  String session;                               // ID da sessão que gerou o evento
  String responseIn;                           // Timestamp de resposta
  List<Map<String, dynamic>> mutation;         // Dados da mutação
}
```

### **Repositórios de Eventos Específicos**

#### **1. SeparacaoItemEventRepository**

```dart
class SeparacaoItemEventRepository implements EventContract {
  // Eventos escutados:
  // - 'separacao.item.insert.listen'
  // - 'separacao.item.update.listen'
  // - 'separacao.item.delete.listen'
}
```

#### **2. SepararEventRepository**

```dart
class SepararEventRepository implements EventContract {
  // Eventos escutados:
  // - 'separar.insert.listen'
  // - 'separar.update.listen'
  // - 'separar.delete.listen'
}
```

#### **3. SepararItemEventRepository**

```dart
class SepararItemEventRepository implements EventContract {
  // Eventos escutados:
  // - 'separar.item.insert.listen'
  // - 'separar.item.update.listen'
  // - 'separar.item.delete.listen'
}
```

#### **4. CarrinhoPercursoEstagioEventRepository**

```dart
class CarrinhoPercursoEstagioEventRepository implements EventContract {
  // Eventos escutados:
  // - 'carrinho.percurso.estagio.insert.listen'
  // - 'carrinho.percurso.estagio.update.listen'
  // - 'carrinho.percurso.estagio.delete.listen'
}
```

### **Implementação de Listeners nos Controllers**

#### **SeparacaoController - Listeners Implementados**

```dart
void _liteners() {
  const uuid = Uuid();
  final carrinhoPercursoEvent = CarrinhoPercursoEstagioEventRepository.instancia;
  final separacaoItemEvent = SeparacaoItemEventRepository.instancia;
  final separarEvent = SepararEventRepository.instancia;

  // 1. UPDATE CARRINHO PERCURSO
  final updateCarrinhoPercurso = RepositoryEventListenerModel(
    id: uuid.v4(),
    event: Event.update,
    callback: (data) async {
      for (var el in data.mutation) {
        final itemConsulta = ExpedicaoCarrinhoPercursoEstagioConsultaModel.fromJson(el);

        if (itemConsulta.codEmpresa == percursoEstagioConsulta.codEmpresa &&
            itemConsulta.codCarrinhoPercurso == percursoEstagioConsulta.codCarrinhoPercurso &&
            itemConsulta.item == percursoEstagioConsulta.item) {

          // Verifica se carrinho foi finalizado
          if (itemConsulta.situacao == ExpedicaoSituacaoModel.separando) {
            await MessageDialogView.show(
              context: Get.context!,
              message: 'Carrinho finalizado!',
              detail: 'Carrinho finalizado pelo usuario ${itemConsulta.nomeUsuarioFinalizacao}!',
            );
            _viewMode.value = true;
          }

          // Verifica se carrinho foi cancelado
          if (itemConsulta.situacao == ExpedicaoSituacaoModel.cancelada) {
            await MessageDialogView.show(
              context: Get.context!,
              message: 'Carrinho cancelado!',
              detail: 'Cancelado pelo usuario: ${cancelamentos.nomeUsuarioCancelamento}!',
            );
            _viewMode.value = true;
          }

          update();
        }
      }
    },
  );

  // 2. INSERT SEPARAÇÃO ITEM
  final insertSeparacaoItem = RepositoryEventListenerModel(
    id: uuid.v4(),
    event: Event.insert,
    callback: (data) async {
      for (var el in data.mutation) {
        final itemConsulta = ExpedicaSeparacaoItemConsultaModel.fromJson(el);
        if (itemConsulta.codEmpresa == percursoEstagioConsulta.codEmpresa &&
            ExpedicaoOrigemModel.separacao == percursoEstagioConsulta.origem &&
            itemConsulta.codSepararEstoque == percursoEstagioConsulta.codOrigem &&
            itemConsulta.codCarrinho == percursoEstagioConsulta.codCarrinho) {

          _separacaoGridController.addGrid(itemConsulta);
          _separacaoGridController.update();
        }
      }
    },
  );

  // 3. DELETE SEPARAÇÃO ITEM
  final deleteSeparacaoItem = RepositoryEventListenerModel(
    id: uuid.v4(),
    event: Event.delete,
    callback: (data) async {
      for (var el in data.mutation) {
        final sep = ExpedicaSeparacaoItemConsultaModel.fromJson(el);
        _separacaoGridController.removeGrid(sep);
        _separacaoGridController.update();
      }
    },
  );

  // 4. UPDATE SEPARAR
  final separar = RepositoryEventListenerModel(
    id: uuid.v4(),
    event: Event.update,
    callback: (data) async {
      for (var el in data.mutation) {
        final item = ExpedicaoSepararModel.fromJson(el);

        if (item.codEmpresa == percursoEstagioConsulta.codEmpresa &&
            item.codSepararEstoque == percursoEstagioConsulta.codOrigem &&
            percursoEstagioConsulta.origem == ExpedicaoOrigemModel.separacao) {

          if (item.situacao == ExpedicaoSituacaoModel.cancelada) {
            setViewMode();
          }
          update();
        }
      }
    },
  );

  // Registra os listeners
  carrinhoPercursoEvent.addListener(updateCarrinhoPercurso);
  separacaoItemEvent.addListener(insertSeparacaoItem);
  separacaoItemEvent.addListener(deleteSeparacaoItem);
  separarEvent.addListener(separar);

  _pageListerner.add(updateCarrinhoPercurso);
  _pageListerner.add(insertSeparacaoItem);
  _pageListerner.add(deleteSeparacaoItem);
  _pageListerner.add(separar);
}
```

#### **SepararController - Listeners Implementados**

```dart
_liteners() {
  const uuid = Uuid();
  final separarEvent = SepararEventRepository.instancia;
  final carrinhoPercursoEvent = SepararItemEventRepository.instancia;

  // 1. UPDATE SEPARAR ITEM CONSULTA
  final separarItemConsulta = RepositoryEventListenerModel(
    id: uuid.v4(),
    event: Event.update,
    callback: (data) async {
      for (var el in data.mutation) {
        final item = ExpedicaoSepararItemConsultaModel.fromJson(el);

        if (_separarConsulta.codEmpresa == item.codEmpresa &&
            _separarConsulta.codSepararEstoque == item.codSepararEstoque) {

          _separarGridController.updateGrid(item);
          _separarGridController.update();
        }
      }
    },
  );

  // 2. UPDATE SEPARAR
  final separar = RepositoryEventListenerModel(
    id: uuid.v4(),
    event: Event.update,
    callback: (data) async {
      for (var el in data.mutation) {
        final item = ExpedicaoSepararModel.fromJson(el);

        if (_separarConsulta.codEmpresa == item.codEmpresa &&
            _separarConsulta.codSepararEstoque == item.codSepararEstoque) {

          _expedicaoSituacao = item.situacao;
          _separarConsulta.situacao = item.situacao;
          update();
        }
      }
    },
  );

  carrinhoPercursoEvent.addListener(separarItemConsulta);
  separarEvent.addListener(separar);

  _pageListerner.add(separar);
  _pageListerner.add(separarItemConsulta);
}
```

#### **SeparadoCarrinhosController - Listeners Implementados**

```dart
_liteners() {
  final carrinhoPercursoEvent = CarrinhoPercursoEstagioEventRepository.instancia;
  const uuid = Uuid();

  // 1. INSERT CARRINHO
  carrinhoPercursoEvent.addListener(
    RepositoryEventListenerModel(
      id: uuid.v4(),
      event: Event.insert,
      callback: (data) async {
        for (var el in data.mutation) {
          final car = ExpedicaoCarrinhoPercursoEstagioConsultaModel.fromJson(el);

          if (car.codEmpresa == _processoExecutavel.codEmpresa &&
              car.origem == _processoExecutavel.origem &&
              car.codOrigem == _processoExecutavel.codOrigem) {

            _separadoCarrinhoGridController.addGrid(car);
            _separadoCarrinhoGridController.update();
          }
        }
      },
    ),
  );

  // 2. UPDATE CARRINHO
  carrinhoPercursoEvent.addListener(
    RepositoryEventListenerModel(
      id: uuid.v4(),
      event: Event.update,
      callback: (data) async {
        for (var el in data.mutation) {
          final car = ExpedicaoCarrinhoPercursoEstagioConsultaModel.fromJson(el);

          if (car.codEmpresa == _processoExecutavel.codEmpresa &&
              car.origem == _processoExecutavel.origem &&
              car.codOrigem == _processoExecutavel.codOrigem) {

            _separadoCarrinhoGridController.updateGrid(car);
            _separadoCarrinhoGridController.update();
          }
        }
      },
    ),
  );
}
```

### **Controle de Sessão nos Eventos**

```dart
// Filtro para evitar processar eventos da própria sessão
if (basicEvent.session == _appSocket.socket.id && !element.allEvent) {
  return; // Não processa evento da própria sessão
}
```

### **Gerenciamento de Listeners**

#### **Adicionar Listener**

```dart
repository.addListener(RepositoryEventListenerModel(
  id: uuid.v4(),
  event: Event.update,
  callback: (data) async {
    // Lógica do callback
  },
));
```

#### **Remover Listeners**

```dart
// Remove listener específico
repository.removeListener(listener);

// Remove múltiplos listeners
repository.removeListeners(_pageListerner);

// Remove todos os listeners
repository.removeAllListener();
```

#### **Cleanup no onClose**

```dart
@override
void onClose() {
  _removeliteners(); // Remove todos os listeners da página
  super.onClose();
}
```

### **Eventos de Outros Módulos Relacionados**

#### **CarrinhoEventRepository**

- `carrinho.insert.listen`
- `carrinho.update.listen`
- `carrinho.delete.listen`

#### **ConferirEventRepository**

- `conferir.insert.listen`
- `conferir.update.listen`
- `conferir.delete.listen`

#### **ArmazenarEventRepository**

- `armazenar.insert.listen`
- `armazenar.update.listen`
- `armazenar.delete.listen`

#### **UsuarioEventRepository**

- `usuario.insert.listen`
- `usuario.update.listen`
- `usuario.delete.listen`

### **Benefícios do Sistema de Eventos**

1. **Sincronização em Tempo Real**: Múltiplos usuários veem atualizações instantaneamente
2. **Consistência de Dados**: Evita inconsistências entre sessões
3. **Notificações Automáticas**: Usuários são notificados sobre mudanças importantes
4. **Controle de Sessão**: Evita processamento de eventos da própria sessão
5. **Flexibilidade**: Sistema permite adicionar/remover listeners dinamicamente

### **Considerações para Mobile**

1. **Reconexão Automática**: Implementar reconexão quando perder conexão
2. **Cache Local**: Manter dados localmente para funcionamento offline
3. **Sincronização**: Sincronizar quando voltar online
4. **Bateria**: Otimizar para não consumir bateria excessivamente
5. **Push Notifications**: Implementar notificações push para eventos importantes

## 📱 Adaptação para Mobile

### **Considerações para Mobile**

#### **1. Interface Touch-Friendly**

- Botões maiores para facilitar toque
- Swipe gestures para navegação
- Feedback haptic para ações importantes

#### **2. Escaneamento Mobile**

- Integração com câmera do dispositivo
- Suporte a códigos QR e códigos de barras
- Flash automático para ambientes escuros

#### **3. Navegação Simplificada**

- Bottom navigation para principais funções
- Floating Action Button para ações frequentes
- Drawer menu para configurações

#### **4. Offline Support**

- Cache local de dados
- Sincronização quando online
- Indicador de status de conexão

#### **5. Performance**

- Lazy loading de dados
- Paginação de listas
- Cache de imagens e dados

### **Estrutura Sugerida para Mobile**

```
lib/
├── features/
│   └── separacao/
│       ├── data/
│       │   ├── models/
│       │   ├── repositories/
│       │   └── services/
│       ├── domain/
│       │   ├── entities/
│       │   ├── repositories/
│       │   └── usecases/
│       └── presentation/
│           ├── pages/
│           ├── widgets/
│           └── controllers/
```

## 🧪 Testes Sugeridos

### **1. Testes Unitários**

- Validação de regras de negócio
- Conversão de unidades
- Cálculos de quantidade
- Validação de setor

### **2. Testes de Integração**

- Fluxo completo de separação
- Integração com serviços
- Sincronização de dados

### **3. Testes de UI**

- Navegação entre telas
- Responsividade
- Acessibilidade

## 📝 Notas de Implementação

### **Pontos Críticos**

1. **Validação de Quantidade**: Sempre verificar se não excede o necessário
2. **Setor de Estoque**: `AppHelper.setorPermitido`. Contrato: [setor-estoque.md](../contratos/setor-estoque.md)
3. **Conversão de Unidades**: Aplicar corretamente baseado no tipo de fator
4. **Estados**: Manter consistência entre diferentes estados
5. **Performance**: Otimizar consultas e carregamento de dados

### **Melhorias Sugeridas**

1. **Cache Inteligente**: Implementar cache com invalidação automática
2. **Offline First**: Permitir trabalho offline com sincronização posterior
3. **Analytics**: Rastrear métricas de performance e uso
4. **Notificações**: Push notifications para eventos importantes
5. **Biometria**: Autenticação biométrica para segurança

## 🔗 Dependências Principais

- **GetX**: Gerenciamento de estado e navegação
- **Socket.IO**: Comunicação em tempo real
- **HTTP**: Comunicação com API
- **Local Storage**: Persistência local de dados

---

_Documentação gerada com base na análise completa do código de separação de estoque. Esta documentação serve como guia para implementação mobile mantendo todas as funcionalidades e regras de negócio do sistema original._
