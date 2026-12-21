# Conferência no desktop

O ERP escolhe a ordem da fila e entrega o processo ao desktop. A responsabilidade permanece até a finalização explícita pelo F12, inclusive quando o operador muda de setor. A transferência supervisionada cabe ao ERP. O servidor valida o vínculo em cada ação. O setor de estoque de um produto não define quem pode conferir o documento.

| Situação | Como trabalhar |
| --- | --- |
| Com vínculo | Só o responsável trabalha. Salvar ou cancelar o carrinho de outro autor exige também a permissão correspondente na empresa. |
| Sem vínculo | Somente operadores sem setor de conferência (nulo ou zero) trabalham, em carrinhos distintos. |
| EM PAUSA ou PAUSADA | O ERP ignora ambas na fila. No processo aberto diretamente, confirme a retomada pelo [F4](../contratos/consultas.md#f4-da-conferência) ou, após o último F10, confirme **Retomar e finalizar** pelo [F12](../contratos/finalizacao-conferencia.md). Valem as mesmas condições de vínculo e setor das linhas anteriores. |
| Em conferência ou em andamento | O F5 envia histórico e observação com o código do operador. Só o autor da abertura edita as leituras de seu estágio CO. |

## Se a conexão cair

Abra a mesma conferência no mesmo computador, servidor e usuário. Aguarde a [verificação da tentativa original](../contratos/finalizacao-conferencia.md#recuperação-do-f4-e-do-f12). Confira a situação e o carrinho na grade. Se a operação foi aplicada, prossiga a partir do estado atual. Se não foi aplicada e a conferência continuar em pausa, confirme novamente apenas se ainda quiser retomar. Se houver divergência, preserve o arquivo de pendência para análise.

## Conferir um carrinho

1. Use F4 e leia a etiqueta. O servidor confirma o percurso herdado da separação e o estágio CO. A demanda vem do físico separado. As faltas QE ficam fora.
2. Leia o produto ou use o atalho `quantidade*código`. A [conversão de unidade](../contratos/conversao-unidade.md) precisa ser exata em quatro casas. Se houver duas unidades do mesmo produto, use um código que identifique a linha.
3. F7 preenche os saldos por produto e unidade. A lixeira retira a leitura selecionada. F8 cancela as leituras ativas do estágio em lote e mantém o histórico CA. Confira os [comandos e a recuperação após queda](../contratos/leituras-conferencia.md).
4. O [F10](../contratos/salvamento-conferencia.md) salva o carrinho. O [cancelamento](../contratos/cancelamento-conferencia.md) devolve o cadastro a SEPARADO. Para reunir carrinhos já conferidos, use o [agrupamento](../contratos/agrupar-carrinho.md).
5. O [F12 do documento](../contratos/finalizacao-conferencia.md) encerra a conferência e o percurso. O último F10 e o saldo zerado mantêm o documento em andamento até essa confirmação.

O F11 de recuperação de carrinho pertence à separação.
