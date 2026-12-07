# Falta de estoque — este coletor

Registro das regras de negócio e dos pontos de implementação **deste desktop**, contra o servidor de expedição.

Contrato Socket **publicado no servidor de teste**. Modal **Registrar falta** (F9) no carrinho da separação, só em debug ou `--dart-define=FALTA_ESTOQUE_TESTE=true`. Não habilitar na build distribuída ao cliente. Não emular `QE` no insert/update de `separacao.item`. Excluir a marca: lixeira (`separacao.item.delete`) com o carrinho ainda `SEPARANDO`.

## Compatibilidade do F9 por base

Revisão de 07/12/2026. As três rotas abaixo habilitam os mesmos eventos de consulta e gravação da correção. O coletor usa o contexto retornado pela API. A versão do executável não comprova qual migração foi verificada na base atendida.

| Base de destino | Rota documentada pelo servidor |
| --- | --- |
| Carpello | V000013 → V000015 |
| Estacao com o snapshot intermediário reconhecido | V000014 → V000015 |
| Estacao V9 limpa, com histórico verificado | V000009 → V000016 diretamente |

A homologação da V000016 ocorreu em uma cópia da Estacao. Para diagnosticar uma recusa de migração, confira a base atendida e a versão verificada no log de inicialização da API. Evidência no repositório do servidor em `docs/feature/falta-estoque/homologacao-estacao-v16.md`.

O envio de correio depende das flags da instalação. O servidor serializa envio, correção e cancelamento por documento. A confirmação da falta no F9 não comprova entrega ou leitura no ERP. As tabelas de permissão e controle de scans HTTP foram preservadas para uso futuro. A proposta de remoção V000011 foi arquivada. O coletor continua usando o mesmo Socket e a mesma validação de setor.

## Quando o F9 mostra “Linha já possui ocorrência.”

A API permite **uma ocorrência de falta ativa por linha do pedido**. A linha é identificada por empresa, documento de separação e item solicitado (`CodEmpresa + CodSepararEstoque + Item`). O mesmo operador pode registrar faltas em outras linhas. Duas linhas do mesmo produto têm chaves distintas. Se ambas usam a mesma unidade e o servidor não consegue atribuir o scan físico a uma delas, o registro pode ser recusado com `[50090] Scan sem vínculo inequívoco.` Essa recusa tem causa diferente do aviso de ocorrência existente.

Se a linha já tem falta de **2 unidades** e o operador identifica mais **1**, o total desejado passa a **3**. Na build de teste, quando a API devolve um contexto de correção válido, o F9 abre **Alterar falta de estoque** com o total atual. O operador informa **3**, preenche a observação e confirma. A correção preserva a ocorrência e a marca `QE`. A lixeira é a ação de cancelamento.

### Diagnóstico do aviso

1. Confira o `Item` solicitado em `separar.item.consulta`. Se a linha já traz `QuantidadeFaltaEstoque > 0`, o coletor pode exibir o aviso a partir da grade e consultar diretamente `separacao.falta.correcao.contexto`.
2. Se a grade indicava zero, confira a resposta de `separacao.falta.contexto`. O servidor responde `[50090] Linha já possui ocorrência.` quando a falta ou a quantidade retirada da venda é diferente de zero para aquela chave. Essa mensagem direciona o F9 à consulta de correção. Após cancelamento confirmado, releia a grade. Se os saldos de falta e retirada estão zerados e o último histórico é `CANCELAMENTO`, um novo registro válido reativa a mesma ocorrência.
3. Se a tela continuar em **Registrar falta**, verifique na build em uso se houve envio de `separacao.falta.correcao.contexto` para a mesma chave e qual foi o resultado. O aviso também pode aparecer enquanto a consulta está pendente. Um timeout ou `[NOT_FOUND]` mantém o aviso. Para uma recusa `[50090]` na correção, leia a mensagem específica e confira a condição indicada, como autoria, estágio original, conferência ou retirada da venda. A captura da tela, sozinha, não identifica qual dessas situações ocorreu.

Quando a mensagem de `[50090]` informa que a correção exige migração, o F9 encerra o carregamento e mostra a mensagem do servidor na própria janela. Esc, Cancelar ou F12 fecham o aviso e devolvem o controle ao carrinho. A falta permanece com o total anterior. O log dessa recusa, isoladamente, não explica uma janela do Windows sem resposta.

No fluxo legado, Enter, Confirmar ou F12 apenas fecham o aviso. O conflito de revisão `[50092]` durante a gravação exige reler o contexto e confirmar o total novamente. [Contrato e tratamento dos erros](./implementacao.md)

## Leia nesta ordem

1. [Pedido ao servidor — resposta](./ajustes-servidor-socket.md) — contrato publicado: eventos, `CodUsuario`, `SessionId`, erros
2. [Regras de negócio](./regras.md) — D1–D4, 7+3, setor, regras 28–39
3. [Implementação no coletor](./implementacao.md) — o que já está no desktop de teste, Socket, lacunas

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

O par Socket está publicado para **build de teste**. Existência do evento **não** libera o botão na APK de cliente.

## Estado

| Camada | Estado |
| --- | --- |
| Servidor (teste interno) | Par Socket de registro publicado; correção homologada nas cópias Estacao/Carpello conforme a rota da base. Toggle no desktop da API; `[NOT_FOUND]` com flags desligadas. V000010 rascunho. V000013/V000014 alinham F12 a `SEPARANDO` |
| Contrato coletor | Publicado para **build de teste**; **não** liberado para operação no cliente |
| Este desktop (`app_expedicao`) | **Já no código de teste:** modal F9, Socket `separacao.falta.*` (`CodUsuario`, `CodSetorEstoqueUsuario`, `SessionId`, seleção explícita do carrinho — regra 38), teto no modal/scan/F12, `QE` / `SEPARADO PARCIAL` / `PENDENCIA ESTOQUE`. Enter: código → quantidade (restante) → observação → confirma e fecha. `QuantidadeFaltaEstoque` mapeada (`0` se ausente). Bloqueio por ocorrência da linha pedida: não chama contexto/registro. Com suporte à correção o F9 vira **Alterar falta** (`separacao.falta.correcao.*`, destino da QE no contexto). Sem suporte à correção: aviso no modal; Enter/Confirmar fecha. Lixeira da `QE` = `separacao.item.delete` com o carrinho ainda `SEPARANDO` (confirmação, sem desconto no físico, relê). Cancelar o carrinho apaga a `QE` antes de fechar o estágio. Reconferir tudo **não** apaga a marca. Sem JWT. F12 do documento: o coletor não cria `Conferir`; o resultado depende do SQL aplicado (regra 33). APK de cliente continua sem o botão |
| `exp` | Mesma orientação: não emular no Socket |

A primeira entrega **já está** no desktop de teste. APK de cliente só depois da liberação operacional do servidor. Atendimento posterior, inventário e ajuste de estoque ficam de fora. O que falta neste código: [implementacao.md](./implementacao.md#lacunas-que-ainda-valem).
