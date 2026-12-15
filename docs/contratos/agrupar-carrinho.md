# Agrupar carrinho

Só **conferência**. Separação não agrupa.

Junta carrinhos já `CONFERIDO` num **destino**. Não copia nem move `ItemConferencia`. O estágio de origem vira `AGRUPADO`, o cadastro físico volta `LIBERADO` e grava `CarrinhoPercursoAgrupamento` apontando para o destino. O destino **permanece** `CONFERIDO`.

Não confundir com **salvar** o carrinho (F10: `CONFERINDO` → `CONFERIDO`) nem com **cancelar** (Del na grade de conferidos).

No **F10**, o coletor verifica se o último estágio é o CO em `CONFERINDO` da empresa e do carrinho selecionados. Apenas nessa confirmação, a `Mutation` de `carrinho.update` inclui também `CodConferir` (o `CodOrigem` do CO), `CodCarrinhoPercurso` e `ItemCarrinhoPercurso` (o `Item` do CO com cinco dígitos, diferente de `00000`). O retorno continua sendo o cadastro. O coletor grava primeiro o cadastro, depois o estágio e por fim os itens. O desagrupamento usa exclusivamente `conferencia.carrinho.desagrupar`.

## Duas entradas

| Onde | Atalho | Papel do carrinho |
| --- | --- | --- |
| Grade de conferidos (`ConferidoCarrinhosController.groupCart`) | F6 na linha, ou F6 na tela | O carrinho **selecionado** (ou o primeiro `CONFERIDO`) é o **destino** |
| Cabeçalho da conferência | F7 Assistente | Bipa o **destino** neste documento, depois abre o mesmo modal |

F6 permite consulta em modo de visualização quando a conferência ou o percurso está fechado. F7 exige uma etiqueta exata e única no documento, sem estágios cancelados. Editar a etiqueta invalida a seleção anterior. Para editar pelo F6 ou F7, o documento e o percurso SE herdado devem estar em `EM CONFERENCIA` ou `EM ANDAMENTO`. O operador precisa pertencer ao processo CO da empresa e conferência selecionadas.

## Seleção e conferência das chaves

O modal lê todas as páginas de `carrinho.percurso.agrupamento.consulta` por empresa, percurso, origem CO e documento. Confirma o destino por carrinho e estágio, recusa duplicidades e retira o destino da lista de origens. Uma etiqueta repetida na grade não seleciona uma origem. A comparação usa `sameBarCode` para desconsiderar espaços de CHAR.

O indicador `CarrinhoAgrupador` deriva dos vínculos ativos. Um destino pode receber outras origens enquanto ficar `CONFERIDO`, sem vínculo como origem. A grade inclui carrinhos que não sejam destinos e estejam livres de vínculo ou agrupados neste destino. Linhas em `EMBALANDO` ou `EM ENTREGA` são apenas informativas.

## Atalhos no modal

| Tecla | Ação |
| --- | --- |
| F6 | Agrupar a linha (selecionada, senão o primeiro `CONFERIDO`) |
| Del | Desagrupar a linha (selecionada, senão o primeiro `AGRUPADO`). Ignorado se o scan tem foco |
| F7 | Agrupar tudo |
| F8 | Desagrupar tudo |
| ESC | Fecha (mesmo efeito do X e do botão Fechar) |
| F12 | Fecha o modal — agrupar já gravou; consome o evento para não finalizar a conferência atrás |

O botão Fechar permanece sem indicação de F12. A recarga substitui as linhas mesmo quando a lista fica vazia. Ao fechar, o modal remove o callback e ignora leituras tardias.

## Comandos transacionais

O serviço exige suporte a `conferencia.carrinho.agrupar` e `conferencia.carrinho.desagrupar`. Cada confirmação envia uma única `Mutation` com uma lista de um objeto. Não há gravações CRUD complementares. O servidor executa a transação e publica o respectivo `.listen` após o commit.

| Campo | Regra |
| --- | --- |
| `CodEmpresa`, `CodConferir`, `CodCarrinhoPercurso`, `CodUsuario`, `CodCarrinhoAgrupador` | Inteiros positivos. O último identifica o destino. |
| `Operacao` | UUID v4 novo por confirmação. Repetir o mesmo comando com esse UUID no servidor devolve o recibo original sem novo aviso. |
| `ItemDestino` | Item do estágio CO do destino, cinco dígitos, diferente de zero. |
| `Todos` | Booleano verdadeiro para F7/F8, falso para linha ou scan. |
| `Origens` | De 1 a 1500 objetos com `CodCarrinho` e `ItemCarrinhoPercurso`. Desagrupar exige ainda `ItemAgrupamento`. Todos os itens têm cinco dígitos e são positivos. |

O lote contém todos os elegíveis visíveis. O coletor compara a seleção com uma releitura e o servidor confere o conjunto na transação. O lote não é dividido em comandos menores. Para agrupar, origem e destino estão `CONFERIDO` e a origem não possui vínculo ativo. Para desagrupar, a origem está `AGRUPADO`, com cadastro `LIBERADO` e vínculo exato para o destino. O servidor cancela esse vínculo, registra auditoria AG e devolve a origem a `CONFERIDO`.

O recibo repete o comando, inclui `ItemAgrupamento` em cada origem nos dois sentidos e acrescenta `Situacao` no topo, `AGRUPADO` ou `CONFERIDO`. A ordem pode mudar. A sessão, a operação, os tipos, as chaves e a unicidade de origens e vínculos são verificados antes de aceitar o resultado.

## Recuperação e atualização das telas

O histórico inclui usos cancelados. Vale a data e hora de início mais recente, com desempate por item numérico no mesmo percurso. Um empate relevante entre percursos impede a ação. A reutilização do físico bloqueia alterações no estágio antigo mesmo se o cadastro voltar a ficar livre.

Após o recibo o coletor confirma as origens, o destino, vínculos, estágios e cadastros. Relê documento, percurso, listas da conferência e modal aberto, incluindo os dados do destino. O aviso de outra sessão dispara a mesma atualização de telas. As consultas de releitura são separadas. Em falha, desconexão ou resposta incerta, o operador precisa revisar o estado persistido antes de nova gravação. O coletor não repete comandos nem compensa gravações.

A recuperação verifica os dois sentidos do vínculo. Um estágio agrupado exige um vínculo ativo único. Todo vínculo ativo exige origem e destino compatíveis, distintos e sem encadeamento. O histórico admite avanço de estado para embalagem e entrega. Vínculos cancelados não contam como ativos.

Os [testes de serviço](../../test/src/service/carrinho_agrupamento_recovery_test.dart) simulam o socket. Os [testes da grade](../../test/src/pages/carrinho_agrupar/carrinhos_agrupar_grid_controller_test.dart) verificam etiquetas e chaves.
