# Conferência no desktop

Consulte o [fluxo e as transições da conferência](../regras-de-negocio.md#conferência) e os [atalhos por tela](../regras-de-negocio.md#atalhos-por-tela). F10 na lista e F12 na edição salvam o carrinho. Para encerrar o documento, use F12 na tela principal.

O ERP escolhe a ordem da fila e entrega o processo ao desktop. A responsabilidade permanece até a finalização explícita pelo F12, inclusive quando o operador muda de setor. A transferência supervisionada cabe ao ERP. O servidor valida o vínculo em cada ação. O setor de estoque de um produto não define quem pode conferir o documento.

| Situação | Como trabalhar |
| --- | --- |
| Com vínculo | Só o responsável trabalha. Salvar ou cancelar o carrinho de outro autor exige também a permissão correspondente na empresa. |
| Sem vínculo | Somente operadores sem setor de conferência (nulo ou zero) trabalham, em carrinhos distintos. |
| EM PAUSA ou PAUSADA | O ERP ignora ambas na fila. No processo aberto diretamente, confirme a retomada pelo [F4](../contratos/consultas.md#f4-da-conferência) ou, após o último F10, confirme **Retomar e finalizar** pelo [F12](../contratos/finalizacao-conferencia.md). Valem as mesmas condições de vínculo e setor das linhas anteriores. |
| Em conferência ou em andamento | O F5 envia histórico e observação com o código do operador. Só o autor da abertura edita as leituras de seu estágio CO. |

## Se a conexão cair

Abra a mesma conferência no mesmo computador, perfil Windows, servidor e usuário. O aplicativo verifica o resultado do F4 ou F12 antes de carregar as grades. Se a leitura da grade falhar, a decisão já obtida permanece em disco e as gravações continuam bloqueadas.

Após a validação, confira a faixa de resultado e a situação atual da conferência. Clique em **Li e conferi** para liberar as próximas operações. Sair do aplicativo antes desse clique preserva a pendência. Se a conexão cair novamente, aguarde a revalidação e confirme a leitura do aviso atualizado. Se o resultado divergir do que ficou salvo, as gravações continuam bloqueadas. Se a tentativa foi aplicada, prossiga do estado atual. Uma tentativa não aplicada pode coincidir com uma finalização feita por outra pessoa. Consulte a grade antes de decidir se ainda precisa executar a ação.

## Consultar de outra estação

Se o arquivo principal desaparecer, o coletor recupera a tentativa pela cópia de reserva. Reabra a conferência com o mesmo operador e confira o resultado antes de clicar em **Li e conferi**. Não exclua arquivos de pendência.

Se perder o computador ou as duas cópias da pendência, peça a um supervisor que abra a mesma conferência pelo ERP e clique em **Operações F4/F12**. A lista mostra até 50 decisões recentes da empresa e conferência, com horário local, autor, resultado, percurso e UUID. No F4, mostra também o carrinho e, quando aplicado, o estágio. Códigos históricos sem comprovação aparecem como indisponíveis. Clique em **Atualizar** para consultar novamente. Ao cair a conexão, os resultados saem da tela e o coletor consulta de novo ao reconectar. Role para consultar registros anteriores. Use **Fechar** ou Esc para sair.

O supervisor deve ter as permissões de editar e salvar carrinho de outro usuário na empresa. A consulta não transfere responsabilidade, não confirma a leitura na estação original e não repete nem resolve operações. A ausência de um UUID na lista não prova que a operação falhou. Confira o estado no servidor antes de repetir qualquer ação. Consulte o [contrato de recuperação](../contratos/finalizacao-conferencia.md#recuperação-do-f4-e-do-f12).

## Conferir um carrinho

1. Use F4 e leia a etiqueta. O servidor confirma o percurso herdado da separação e o estágio CO. A demanda vem do físico separado. As faltas QE ficam fora.
2. Leia o produto ou use o atalho `quantidade*código`. A [conversão de unidade](../contratos/conversao-unidade.md) precisa ser exata em quatro casas. Se houver duas unidades do mesmo produto, use um código que identifique a linha.
3. F7 preenche os saldos por produto e unidade. A lixeira retira a leitura selecionada. F8 cancela as leituras ativas do estágio em lote e mantém o histórico CA. Confira os [comandos e a recuperação após queda](../contratos/leituras-conferencia.md).
4. O [F10](../contratos/salvamento-conferencia.md) salva o carrinho. O [cancelamento](../contratos/cancelamento-conferencia.md) devolve o cadastro a SEPARADO. Para reunir carrinhos já conferidos, use o [agrupamento](../contratos/agrupar-carrinho.md).
5. O [F12 do documento](../contratos/finalizacao-conferencia.md) encerra a conferência e o percurso. O último F10 e o saldo zerado mantêm o documento em andamento até essa confirmação.

O F11 de recuperação de carrinho pertence à separação.
