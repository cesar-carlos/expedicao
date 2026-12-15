# AGENTS

Ponto de entrada para quem altera este coletor desktop (`app_expedicao`).

## Fonte oficial

Contratos **deste app**: `docs/README.md`. Comece por `docs/contratos/README.md`.

Fonte no servidor: `D:\Developer\Node\expedicao-server\docs`.

1. `docs/comunicacao.md` — HTTP + Socket.IO, handshake sem token, emergência na conexão
2. `docs/socket/protecoes-cliente.md` — já no servidor / escutar agora / ainda não (guia dos dois Flutter)
3. `docs/socket/listen.md` — o que o servidor emite; `servidor.emergencia.listen`
4. `docs/expedicao/regras.md` — regras 26–27 (lista / emergência) e 28–39 (falta de estoque; 39 = correção V15)
5. `docs/socket/falta-estoque-cliente.md` — guia dos coletores (Socket `separacao.falta.*`; não emular `QE` no insert/update legado; lixeira `separacao.item.delete` cancela a marca com o carrinho aberto; **bloqueio por ocorrência da linha**; **correção do total sem excluir QE**)
6. `docs/socket/cancelamento-carrinho.md` — servidor 1.1.40, uma única mutação `separacao.carrinho.cancelar` com todas as marcas e suas versões, inclusive `Quebras: []` quando não houver faltas. Sem reenvio automático.

7. `docs/socket/salvamento-carrinho.md` — F12 do carrinho após a 1.1.40. Uma mutação `separacao.carrinho.salvar` com SP, FN e QE confirmados. Validar o recibo e reler. Sem repetição nem gravações CRUD complementares. Último uso por data e hora, desempate por item numérico somente no mesmo percurso. [Contrato local](docs/contratos/salvamento-carrinho.md).

8. [Finalização da separação](docs/contratos/finalizacao-separacao.md) — F12 do documento com V000026. Usar `separacao.finalizar`, ouvir `.listen` e consultar `.recibo` na recuperação. Sem reenvio automático ou fechamento complementar pelo CRUD.

Neste repositório: `docs/contratos/protecoes-servidor.md`. Features do coletor: `docs/feature/README.md` (falta de estoque: F9 disponível em produção desde a versão 1.2.10+20). Bloqueio por ocorrência: chave `CodEmpresa+CodSepararEstoque+Item`; se `QuantidadeFaltaEstoque > 0` **não** chamar `separacao.falta.contexto`/`registro` — com suporte à correção consultar `separacao.falta.correcao.contexto`. `[50090] Linha já possui ocorrência.` no contexto inicial **não** é concorrência (`[50092]`) e **não** se repete.

## Regras em `.cursor/rules/`

- `atalhos-teclado.mdc` — F12 confirma, ESC fecha modal
- `socket-listen.mdc` — `allEvent`, situação, grade sem duplicar
- `protecoes-servidor.mdc` — `servidor.emergencia.listen`, `Where` lista, sem token
- `setor-estoque.mdc`, `item-chave.mdc`, `agrupar-carrinho.mdc`, `recuperar-carrinho.mdc`, `conversao-unidade.mdc`

## Estado (2026-12-14)

- Canal `servidor.emergencia.listen`: **já registrado** (`ServidorEmergenciaService`, `allEvent: true`).
- `Where` vai como lista (`QueryBuilder.buildWhereList()`). Handshake **sem token**.
- Não escuta `separar.consulta.listen` e não refaz a consulta no tick do listen.
- O `exp` também registra o listener de emergência. A falta no móvel ainda depende de debug ou `FALTA_ESTOQUE_TESTE`.
- Falta de estoque: modal F9 no carrinho via `separacao.falta.*`. Sem JWT. Sem `QE` em `separacao.item` insert/update (constante `QE` só para ler/preservar). Lixeira (`separacao.item.delete`) cancela a `QE` só com o carrinho ainda `SEPARANDO`; depois do F12 continua `[50090]` (também `Conferencia ja existente…` / `Quebra ja retirada da venda.`). A lixeira envia a `VersaoQuebra` original. O cancelamento integral é transacional no servidor. Reconferir tudo **não** apaga a marca. Sem `separacao.falta.delete`. `CodSetorEstoqueUsuario` no `Where` e na `Mutation` (setor do processo; `0` se não houver). Bind só se usuário e produto forem `> 0`. `Mutation.SessionId` = sessão do operador (mesmo valor dos scans `SP`); o servidor não inventa `falta-qe:<UUID>`. Seleção explícita do carrinho na Mutation (regra 38): `CodCarrinho`, `CodCarrinhoPercurso`, `ItemCarrinhoPercurso` (5 dígitos) do estágio aberto no F9. Correção V15 (regra 39): linha com ocorrência ativa consulta `separacao.falta.correcao.contexto` e grava `separacao.falta.correcao`; destino da QE vem do contexto; total substitui; zero continua lixeira; sem suporte à correção permanece o aviso legado. `QuantidadeFaltaEstoque` mapeada (`0` se ausente). Enter no modal: código → quantidade (restante da linha, ou total atual na correção) → observação → confirma e fecha. Bloqueio por ocorrência: só a linha pedida (`Item`); se `QuantidadeFaltaEstoque > 0` não chama contexto/registro. `[50090] Linha já possui ocorrência.` no contexto inicial não se repete e **não** é `[50092]`. F12 do documento: o coletor **não** cria `Conferir`. Com V000006 o cabeçalho `SEPARANDO` silencia (regra 33); com V000013 (Carpello 1.1.29) o SQL pode fechar 7+3. Relê a situação.
