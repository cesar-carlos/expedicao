# F7 e F8 por setor na separação

Na tela **Separação – Edição** do desktop, **F7** completa os saldos permitidos no carrinho aberto. **F8** remove as leituras físicas permitidas desse carrinho para que o operador possa separar os produtos novamente. Ambos mantêm o carrinho aberto e todos os produtos visíveis.

**Antes de confirmar o F8**, confira o carrinho selecionado. A operação também remove as bipagens manuais e as leituras anteriores ao último F7. Se você puder editar o carrinho de outra pessoa, as leituras dela seguem a mesma regra de setor.

## Quais produtos entram na operação?

Vale o setor de estoque do operador que abriu o processo. A identificação administrativa apenas autoriza a ação. O servidor confere o setor do operador na empresa e o setor de cada linha do pedido.

| Setor do operador | Setor do produto | F7 — Separar tudo | F8 — Reconferir tudo |
| --- | --- | --- | --- |
| 7 | 7 | Completa o saldo | Remove as leituras físicas do estágio atual |
| 7 | 8 | Ignora o saldo | Preserva as leituras |
| 7 | Nulo ou zero | Completa o saldo | Remove as leituras físicas do estágio atual |
| Nulo ou zero | Qualquer | Completa todos os saldos | Remove todas as leituras físicas do estágio atual |

O F7 desconta do pedido as quantidades físicas válidas de **todos os carrinhos** e as faltas de estoque ativas. O F8 só remove leituras em separação (`SP`) do estágio selecionado. Os dois preservam faltas (`QE`), registros cancelados (`CA`) e leituras finalizadas (`FN`). Uma falta reduz o saldo pendente e aparece em **Qtd. Falta Estoque**. Ela não aumenta a **Qtd. Separada**.

## Exemplo com dois carrinhos

O operador do setor 7 está no carrinho A. O carrinho B já foi salvo. Cada produto tem uma única linha no pedido. As quantidades abaixo estão em unidades.

| Produto | Setor | Pedido | Falta em A | Físico em B | Físico em A antes | Em A após F7 | Em A após F8 |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| P1 | 7 | 10 | 2 | 3 | 1 | 5 | 0 |
| P2 | 8 | 8 | 0 | 0 | 4 | 4 | 4 |
| P3 | Sem setor | 5 | 0 | 0 | 0 | 5 | 0 |

1. Pressione **F7** e confirme. Para P1, faltam `10 − 2 − 3 − 1 = 4` unidades. O desktop adiciona uma leitura de 4 de P1 e outra de 5 de P3. O recibo conta **2 leituras**.
2. Pressione **F8** no mesmo carrinho e confirme. Se a unidade inicial de P1 veio de uma única bipagem, saem **3 leituras** de A, duas de P1 e uma de P3.
3. Confira a grade do documento. P1 mantém 3 unidades separadas em B e 2 de falta em A. P2 mantém as 4 unidades do setor 8. P3 volta a ter 5 pendentes.

O móvel acompanha as mudanças do desktop. Ao receber o aviso, atualiza o saldo da mesma separação inclusive se estiver em outro carrinho ou setor. O carrinho selecionado no móvel permanece o mesmo.

## Quando a operação não prossegue

| O que ocorreu | Como continuar |
| --- | --- |
| Não há saldo para separar no seu setor | Confira as quantidades separadas e as faltas. Ainda pode haver saldo de outro setor. |
| Não há leituras físicas para reconferir no seu setor | Confira o estágio aberto. Uma falta isolada não habilita o F8. Para cancelar uma falta, use a [lixeira da marca](../feature/falta-estoque/README.md). |
| O mesmo produto aparece em mais de uma linha do pedido | Os dois lotes são bloqueados, mesmo com unidades iguais. Confira a composição do pedido antes de continuar. |
| A grade mudou ou apareceu `[50092]` | Aguarde a releitura e confira o estágio e os itens. Uma confirmação antiga perde a validade. |
| A conexão caiu durante a confirmação | Reconecte e confira os totais antes de decidir sobre outra ação. A operação pode ter sido concluída. O aplicativo consulta o recibo mesmo após reiniciar e não reenvia o lote. |
| A revisão informa que o lote continua sem recibo | Confira o carrinho, as quantidades e as faltas. Escolha **Não** para manter a pendência e consultar depois. **Sim** pede ao servidor que confirme o lote se já foi aplicado ou impeça sua execução tardia. Aguarde a releitura das grades. Se a conexão cair novamente, a pendência permanece. |
| A mensagem excede 8 MiB | Nenhum item foi enviado. Solicite a revisão do documento ao responsável. |

O F7 e o F8 desta página se aplicam à **separação**. Para concluir o carrinho, use **F12 dentro do carrinho** ou **F10 na grade de carrinhos**. O F12 da tela principal [finaliza o documento](../contratos/finalizacao-separacao.md).

## Referências técnicas

- [Regra de setor](../contratos/setor-estoque.md), [contrato do F7](../contratos/separar-conferir-tudo.md) e [contrato do F8](../contratos/reconferir-tudo.md).
- [Roteiro de homologação com V000029](../validacao-windows.md#f7-e-f8-por-setor).
- [Recuperação de salvamento ou cancelamento após alterações remotas](../contratos/finalizacao-separacao.md#pendência-durante-f7-ou-f8-de-outra-sessão).
