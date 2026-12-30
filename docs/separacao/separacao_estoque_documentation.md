# Separação de estoque

Para validar a operação no Windows, consulte o [roteiro de testes](../validacao-windows.md). Veja também as regras do [leitor para produtos repetidos](../contratos/conversao-unidade.md#mesmo-produto-em-várias-linhas) e o [diagnóstico do F9](../feature/falta-estoque/README.md).

Consulte o [fluxo e as situações da separação](../regras-de-negocio.md#separação), as [permissões](../regras-de-negocio.md#permissões) e os [atalhos por tela](../regras-de-negocio.md#atalhos-por-tela). Se a faixa indicar cancelamento em andamento, siga o [procedimento do ERP](../regras-de-negocio.md#cancelamento-da-separação-pelo-erp).

## Fluxo de separação

### **1. Inicialização**

1. Usuário acessa a página de separação
2. Sistema carrega dados da separação
3. Sistema verifica se há carrinhos em andamento

### **2. Escolha do carrinho**

Para recuperar um carrinho cancelado, siga o [fluxo do F11](#recuperar-carrinho-ou-itens-pelo-f11). Para a abertura comum, use F4.

1. Usuário clica em "Adicionar Carrinho" (F4)
2. Sistema exibe dialog de seleção de carrinho
3. Confira a etiqueta e a disponibilidade do carrinho ativo e liberado.
4. O [F4](../contratos/consultas.md#f4-da-separação) inicia ou confirma o percurso antes de abrir o carrinho. Se a abertura falhar, confira a situação do documento e a grade antes de prosseguir.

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
- **Registrar falta (F9)**. O F9 sugere o saldo restante da linha pedida. Se ela já possui ocorrência ativa, a V15 abre **Alterar falta de estoque** com o total atual. Confirmar substitui esse total e preserva a marca `QE`. A lixeira da linha `QE` (`separacao.item.delete`) cancela a ocorrência só com o carrinho ainda `SEPARANDO`; reconferir tudo **não** apaga a marca. [Falta de estoque](../feature/falta-estoque/README.md)
- [**Recuperar itens (F11)**](#recuperar-carrinho-ou-itens-pelo-f11) traz o saldo elegível do estágio cancelado imediatamente anterior do mesmo carrinho.

### **5. Finalização**

**F10 na lista ou F12 no carrinho** valida e salva o estágio. Para produtos com falta, confere o físico ativo mais as marcas `QE` por produto e unidade contra a demanda. As marcas permanecem separadas do físico.

**[F12 na tela principal](../contratos/finalizacao-separacao.md)** verifica pendências e carrinhos abertos. O desktop envia um único comando `separacao.finalizar`. O servidor fecha o documento e o percurso na mesma transação e grava o recibo.

Ao salvar ou cancelar o último carrinho aberto, o servidor também pode finalizar a separação se a demanda estiver coberta. O desktop relê os dados e exibe `SEPARADO`, `SEPARADO PARCIAL` ou `PENDENCIA ESTOQUE` conforme o resultado. Se a conexão cair, aguarde a [verificação do fechamento](../contratos/finalizacao-separacao.md#fechamento-ao-salvar-ou-cancelar).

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

**Se adiar a revisão**, use F11 para retomá-la. Com sobras, confira o carrinho antes de editá-lo ou concluir a separação. Você pode usar F5 e trabalhar nos demais carrinhos liberados. Sem sobras, dê ciência mesmo se a edição estiver disponível. Se outra estação já concluiu a revisão, clique na faixa de situação do carrinho para atualizar.

**Ao retomar**, mesmo que outra estação tenha liberado o carrinho sem registrar nenhuma retirada, escolha **Contar** em cada linha com sobra. Informe quanto do excedente ainda está fisicamente no carrinho, inclusive zero. Deixe de fora os produtos que pertencem ao pedido. Confira o valor e use **Confirmar contagem**. Só depois de contar todas as sobras volte a retirar produtos e usar **Registrar**.

Por exemplo, se a sobra era 10 e o sistema já registrou 4 retiradas, aparecem 6 pendentes. Se restam somente 3 de excesso no carrinho, informe **3** na contagem. O sistema registra o acumulado de 7 e ficam 3 para retirar. Se encontrar mais que as 6 pendentes, pare e solicite supervisão.

Se o carrinho mudou, a coluna **Sobra** é histórica. Verifique o conteúdo atual e evite repetir retiradas. Se a recuperação não foi aplicada, não retire produtos por essa tentativa. Consulte o [diagnóstico de recusas e resposta perdida](../contratos/recuperar-carrinho.md#falha-e-revisão).

**Supervisão F11** permite que um supervisor autorizado escolha uma revisão pendente da separação. Use **Consultar reserva** quando outra estação estiver revisando. Se houver sobras e o histórico mudou, somente um supervisor poderá concluir após conferir fisicamente o carrinho. Não use o plano antigo para repetir retiradas. Se você não tiver permissão para concluir, o sistema salva a revisão para depois. Solicite a conferência física ao supervisor. F5 e os demais carrinhos liberados continuam disponíveis.

Se você recuperou o carrinho e também tem permissão de supervisor, a tela identifica a **Supervisão** quando o histórico mudou e havia sobras previstas. Confira o carrinho antes de confirmar. O aviso de leitura vale tanto para a recuperação pela tela inicial quanto para a recuperação dentro do carrinho.

Se a conexão cair ao confirmar a supervisão, reabra a mesma separação na estação em que confirmou, com seu usuário de supervisor. O aplicativo consulta a revisão original. Se a grade reaparecer, confira o carrinho antes de confirmar novamente.

Quando aparecer **Revisão confirmada**, confira o carrinho, a separação, o percurso e o estágio. Use **Li o aviso** ou F12. Essa ação registra a leitura somente nesta estação. Não repita as retiradas. Se usar **Ler depois** ou Esc, o aviso ficará salvo mesmo se fechar o aplicativo. Use F11 ou reabra a mesma separação com seu usuário para confirmar a leitura antes de continuar.

## Reabrir ou cancelar um carrinho

Use **Reabrir Carrinho (F6)** para editar um estágio finalizado (`SEPARADO`) enquanto o documento permanece `SEPARANDO`. O operador deve ser o autor ou ter permissão para editar carrinho de outro usuário. Para recuperar um estágio cancelado, consulte [F11](../contratos/recuperar-carrinho.md).

Para retirar apenas uma falta, use a lixeira da marca. Para cancelar todo o estágio, confira o carrinho e as faltas na confirmação. Se a API recusar o percurso após F6, siga o [diagnóstico de cancelamento integral](../contratos/cancelamento-carrinho.md).

## Leitor e quantidades

O [leitor](../contratos/conversao-unidade.md) aceita quantidade no campo ou no formato `5*codigo`. Pesquisa primeiro o código de conversão e depois o código do produto. Aplique o fator antes de conferir o saldo. Confira também a [regra de setor](../contratos/setor-estoque.md) e a [chave da linha](../contratos/item-chave.md).

Exemplo de campos de uma leitura já convertida para UN, com duas embalagens de 1,2500 UN cada. O [comando completo](../contratos/bipagem-separacao.md) inclui a identidade do estágio, o operador e a operação.

```json
{
  "CodProduto": 5,
  "CodUnidadeMedida": "UN",
  "Quantidade": "2.5000"
}
```

Preserve o decimal exato até a quarta casa. Confira a quantidade física e a falta na linha atual do pedido. A grade reflete a releitura do servidor, inclusive as alterações de outras estações.

## O que atualiza a tela

| Ação | Pedido | Como conferir |
| --- | --- | --- |
| Bipar | `separacao.item.bipar` | Validar o recibo e reler o item e o saldo. O aviso remoto `separacao.item.insert.listen` exige o mesmo documento e estágio. |
| Registrar ou corrigir falta | `separacao.falta.registro` ou `separacao.falta.correcao` | Ao receber o respectivo aviso `.listen`, atualizar os dados do documento afetado. Conferir também o saldo após a lixeira da QE. |
| Salvar ou cancelar carrinho | [Salvar](../contratos/salvamento-carrinho.md) ou [cancelar](../contratos/cancelamento-carrinho.md) | Conferir o estágio original e verificar se houve fechamento automático do documento. |
| Receber reserva ou cancelamento do ERP | [Consultar o bloqueio](../contratos/listen-situacao.md#cancelamento-da-separação-pelo-erp) | Preservar as pendências. Um aviso de estágio não libera o documento. |

Após uma queda, siga o [roteiro de recuperação](../regras-de-negocio.md#se-a-conexão-cair). Para manutenção, consulte os [eventos e filtros de sessão](../contratos/listen-situacao.md), as [proteções do servidor](../contratos/protecoes-servidor.md), os [modais](../contratos/modais.md) e os [testes por regra](../regras-de-negocio.md#rastreabilidade).
