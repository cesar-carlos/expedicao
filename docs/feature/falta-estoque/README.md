# Falta de estoque — este coletor

No carrinho da separação em edição, pressione **F9** ou clique em **Registrar falta**. O recurso está disponível no Windows desde a versão 1.2.10+20. A separação precisa estar em andamento.

## Registrar, corrigir ou cancelar

1. Informe o item da separação, o código de barras ou o código do produto e pressione **Enter**. Se houver mais de uma linha possível, informe o item da separação, por exemplo `00001`. Confira o produto e os saldos.
2. Para registrar, confira o restante sugerido. Se o pedido é de 10 e você separou 7, informe **3** quando faltarem todas as unidades restantes. Para corrigir, informe o **novo total** em **Alterar falta de estoque**. Se já faltavam 2 e falta mais 1, digite **3**. Manter a quantidade original fecha a janela sem gravar, mesmo se você editar apenas a observação.
3. Pressione **Enter** para passar à observação, informe o motivo e confirme com **Enter** ou **F12**. **Esc** fecha a janela. Após o sucesso, confira a marca `QE` na grade do carrinho. No exemplo, o físico continua em 7.

Para cancelar **uma falta**, use a lixeira da marca `QE` enquanto o estágio original estiver `SEPARANDO`. Confira o produto e o total antes de confirmar. Zero não é uma correção. **Reconferir tudo** preserva as marcas. O [cancelamento integral](../../contratos/cancelamento-carrinho.md) inclui o carrinho inteiro e todas as suas faltas.

## O que o F12 confirma

| Onde | Resultado esperado |
| --- | --- |
| Janela do F9 | Confirma o registro ou a alteração da falta. Se houver apenas um aviso de ocorrência existente, fecha o aviso. |
| [Carrinho](../../contratos/salvamento-carrinho.md) | Salva o estágio e preserva as marcas `QE`. Com o estágio fechado, a API recusa correção e exclusão. |
| [Documento](../../contratos/finalizacao-separacao.md) | Com V000026, solicita o fechamento da separação. Confira a situação após a releitura. Com cobertura completa de 7 físicas e 3 faltantes, o resultado esperado é `SEPARADO PARCIAL` e conferência de 7. Falta total resulta em `PENDENCIA ESTOQUE`, sem conferência vazia. |

Se a resposta do F12 do documento se perder, o coletor consulta o recibo e atualiza as grades após a reconexão. Confira a situação antes de outra ação. Se o documento continuar `SEPARANDO`, o fechamento permanece pendente.

## Compatibilidade do F9 por base

As rotas abaixo habilitam os mesmos eventos de consulta e gravação da correção. O coletor usa o contexto retornado pela API. A versão do executável não comprova qual migração foi verificada na base atendida.

| Base de destino | Rota documentada pelo servidor |
| --- | --- |
| Carpello e Copecal nas rotas compatíveis | V000013 → V000015 |
| Estacao com o snapshot intermediário reconhecido | V000014 → V000015 |
| Estacao V9 limpa, com histórico verificado | V000009 → V000016 diretamente |

Antes de atualizar o desktop, confirme na API os eventos `separacao.carrinho.cancelar` (1.1.40, inclusive para `Quebras: []`) e `separacao.carrinho.salvar` (**posterior à 1.1.40**), com os respectivos arquivos SQL. A 1.1.40 sozinha não cobre o F12 desta revisão. Desde 1.2.11+21, a lixeira exige `VersaoQuebra` no contexto de correção. Veja o [controle de versão](./implementacao.md#cancelamento-com-controle-de-versão).

Confira também a habilitação do registro via Socket e a migração verificada no log da base atendida. A mensagem `Migrações automáticas verificadas version=V000019` identifica a revisão da base. Ela não comprova a presença dos eventos do carrinho.

A homologação da V000016 ocorreu em uma cópia da Estacao. Para diagnosticar uma recusa de migração, confira a base atendida e a versão verificada no log de inicialização da API. Evidência no repositório do servidor em `docs/feature/falta-estoque/homologacao-estacao-v16.md`.

O envio de correio depende das flags da instalação. O servidor serializa envio, correção e cancelamento por documento. A confirmação da falta no F9 não comprova entrega ou leitura no ERP. As tabelas de permissão e controle de scans HTTP foram preservadas para uso futuro. A proposta de remoção V000011 foi arquivada. O coletor continua usando o mesmo Socket e a mesma validação de setor.

## Quando o F9 mostra “Linha já possui ocorrência.”

A API permite **uma ocorrência de falta ativa por linha do pedido**. A linha é identificada por empresa, documento de separação e item solicitado (`CodEmpresa + CodSepararEstoque + Item`). O mesmo operador pode registrar faltas em outras linhas. Duas linhas do mesmo produto têm chaves distintas. Se ambas usam a mesma unidade e o servidor não consegue atribuir o scan físico a uma delas, o registro pode ser recusado com `[50090] Scan sem vínculo inequívoco.` Essa recusa tem causa diferente do aviso de ocorrência existente.

Para corrigir, o servidor exige o mesmo autor, setor permitido e estágio original aberto. Conferência ou armazenagem ativa, retirada da venda e ocorrência cancelada impedem a alteração. Reabrir o carrinho não dispensa essas verificações.

### Diagnóstico do aviso

1. Confira o `Item` solicitado em `separar.item.consulta`. Se a linha já traz `QuantidadeFaltaEstoque > 0`, o coletor pode exibir o aviso a partir da grade e consultar diretamente `separacao.falta.correcao.contexto`.
2. Se a grade indicava zero, confira a resposta de `separacao.falta.contexto`. O servidor responde `[50090] Linha já possui ocorrência.` quando a falta ou a quantidade retirada da venda é diferente de zero para aquela chave. Essa mensagem direciona o F9 à consulta de correção. Após cancelamento confirmado, releia a grade. Se os saldos de falta e retirada estão zerados e o último histórico é `CANCELAMENTO`, um novo registro válido reativa a mesma ocorrência.
3. Se a tela continuar em **Registrar falta**, verifique na build em uso se houve envio de `separacao.falta.correcao.contexto` para a mesma chave e qual foi o resultado. O aviso também pode aparecer enquanto a consulta está pendente. Um timeout ou `[NOT_FOUND]` mantém o aviso. Para uma recusa `[50090]` na correção, leia a mensagem específica e confira a condição indicada, como autoria, estágio original, conferência ou retirada da venda. A captura da tela, sozinha, não identifica qual dessas situações ocorreu.

Quando a mensagem de `[50090]` informa que a correção exige migração, o F9 encerra o carregamento e mostra a mensagem do servidor na própria janela. Esc, Cancelar ou F12 fecham o aviso e devolvem o controle ao carrinho. A falta permanece com o total anterior. O log dessa recusa, isoladamente, não explica uma janela do Windows sem resposta.

No fluxo legado, Enter, Confirmar ou F12 apenas fecham o aviso. O conflito de revisão `[50092]` durante a gravação exige reler o contexto e confirmar o total novamente. [Contrato e tratamento dos erros](./implementacao.md)

## Consulta por tarefa

Para localizar o código e os testes do F9, filtre por S8 no [índice da separação](../../implementacoes/separacao.md). Para quedas, consulte [a recuperação de SP e F9](../../contratos/bipagem-separacao.md#se-a-conexão-cair).

1. [Regras de negócio](./regras.md) — saldos por linha, setor e fechamento.
2. [Implementação no coletor](./implementacao.md) — eventos atuais, campos, erros e limites da validação.

Somente para pesquisa histórica — [Pedido original à API](./ajustes-servidor-socket.md) — histórico da integração de dezembro de 2026.

## Fonte no servidor (oficial)

Não duplicar plano SQL, migração nem evidência de homologação. Apontar:

| Papel | Caminho no servidor |
| --- | --- |
| Índice da feature | `docs/feature/falta-estoque/README.md` |
| Plano, D1–D7, matriz de saldos | `docs/feature/falta-estoque/pendencia-estoque-separacao.md` |
| Guia dos dois Flutter | `docs/socket/falta-estoque-cliente.md` |
| Regras 28–39 | `docs/expedicao/regras.md` |
| Situações `QE`, `SEPARADO PARCIAL`, `PENDENCIA ESTOQUE` | `docs/expedicao/situacoes.md` |
| Eventos `separacao.falta.*` | `docs/socket/separar.md` (registro) e `docs/socket/falta-estoque-cliente.md#correção-do-total-sem-excluir-qe--v000015` |
| HTTP `/contexto` `/registros` | **Não** é este coletor (`docs/http/falta-estoque-registro.md`, teste interno) |
| HTTP `/scans` | Fora do registro de falta |

A disponibilidade do F9 no Windows não garante que a API esteja habilitada na base do cliente. Valide os eventos Socket e as migrações antes do uso.

## Observação na correção

Ao reabrir uma ocorrência, o F9 preenche a observação com o último `Motivo` disponível, preservando acentos e quebras de linha. Se a API omitir esse campo, preencha a observação manualmente. Trocar de item limpa o texto anterior. Informe de 1 a 1000 caracteres após retirar espaços das extremidades.

Consulte as [pendências de implementação](./implementacao.md#lacunas-que-ainda-valem) e o [roteiro de teste](../../validacao-windows.md).
