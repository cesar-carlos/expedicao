# AGENTS

Ponto de entrada para quem altera este coletor desktop (`app_expedicao`).

## Fonte oficial

Contratos **deste app**: `docs/README.md`. Comece por `docs/contratos/README.md`.

Fonte no servidor: `D:\Developer\Node\data7-api-pix Campo\docs`.

1. `docs/comunicacao.md` — HTTP + Socket.IO, handshake sem token, emergência na conexão
2. `docs/socket/protecoes-cliente.md` — já no servidor / escutar agora / ainda não (guia dos dois Flutter)
3. `docs/socket/listen.md` — o que o servidor emite; `servidor.emergencia.listen`
4. `docs/expedicao/regras.md` — regras 26–27 (lista / emergência) e 28–32 (falta de estoque)
5. `docs/socket/falta-estoque-cliente.md` — guia dos coletores (Socket `separacao.falta.*` em build de teste; não emular `QE` no Socket legado)

Neste repositório: `docs/contratos/protecoes-servidor.md`. Features do coletor: `docs/feature/README.md` (falta de estoque: **não** ligar botão na build de cliente).

## Regras em `.cursor/rules/`

- `atalhos-teclado.mdc` — F12 confirma, ESC fecha modal
- `socket-listen.mdc` — `allEvent`, situação, grade sem duplicar
- `protecoes-servidor.mdc` — `servidor.emergencia.listen`, `Where` lista, sem token
- `setor-estoque.mdc`, `item-chave.mdc`, `agrupar-carrinho.mdc`, `recuperar-carrinho.mdc`, `conversao-unidade.mdc`

## Estado (2026-12-01)

- Canal `servidor.emergencia.listen`: **já registrado** (`ServidorEmergenciaService`, `allEvent: true`).
- `Where` vai como lista (`QueryBuilder.buildWhereList()`). Handshake **sem token**.
- Não escuta `separar.consulta.listen` e não refaz a consulta no tick do listen.
- `exp` ainda deve espelhar o listener de emergência.
- Falta de estoque: modal na separação (debug / `FALTA_ESTOQUE_TESTE`) via `separacao.falta.*`. Sem JWT. Sem `QE` em `separacao.item`. APK de cliente continua sem o botão.
