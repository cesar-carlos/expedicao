# Consulta HTTP

Query PascalCase. Validação Zod no servidor antes do controller. Página: `Page`, `Offset`, `Limit` — as mesmas constantes de [paginação](./paginacao.md).

O coletor de expedição **não** usa estas rotas para carrinho, separar ou conferir. Isso vai por [Socket.IO](./consulta-socket.md).

A conexão HTTP **não** exige token.

Revisado em 2026-12-01 contra `docs/contratos/consulta-http.md`, `docs/http/login-app.md` e `docs/http/README.md` do servidor. As rotas abaixo são o contrato disponível; não significam que este desktop já as consome. Prefixo `/expedicao/falta-estoque`: teste interno da API — este desktop registra falta no Socket. [Falta de estoque](../feature/falta-estoque/README.md).

## Query de página

Desde a versão 1.3.0+22, a abertura do desktop usa `GET /expedicao/versaoapp` com `NomeApp=app_expedicao` e paginação explícita. O [controle de versões](../versoes.md) distingue a recomendação da exigência mínima.

| Query | Padrão | Regra |
| --- | --- | --- |
| `Page` | 1 | Maior que 0 |
| `Offset` | `(Page - 1) * Limit` | Se vier, substitui o cálculo a partir de `Page` |
| `Limit` | 1500 | Informado pelo cliente é respeitado (teto técnico `SQL_INT_MAX`) |

`Offset` seleciona a página que contém o deslocamento: `page = floor(Offset / Limit) + 1`. O deslocamento efetivo é `(page - 1) * Limit`. Exemplo: `Offset=75&Limit=50` retorna a página 2 a partir de 50. `Offset=0` prevalece sobre `Page`. Enviar múltiplos de `Limit`; não assumir deslocamento arbitrário como no Socket.IO.

## Limitações dos filtros HTTP

Os controllers escolhem o primeiro filtro aplicável; **não** combinam os filtros:

| Rota | Prioridade |
| --- | --- |
| `/usuarios` | `CodUsuario` → `NomeUsuario` → `CodEmpresa` → `Ativo=S` → todos |
| `/expedicao/login-app` | `CodLoginApp` → `Nome` → `Ativo=S` → todos |
| `/expedicao/versaoapp` | `CodVersaoApp` → `NomeApp` → `Ativo=S` → todos |

`Ativo=N` é válido, mas sozinho retorna a lista geral. `NomeUsuario=Joao&Ativo=S` busca pelo nome sem restringir o status. Não usar esses filtros como garantia de autorização ou de seleção exclusiva de ativos/inativos.

## Resposta de lista

```json
{
  "message": "N usuário(s) encontrado(s)",
  "data": [],
  "total": 0,
  "page": 1,
  "limit": 1500,
  "totalPages": 0,
  "offset": 0
}
```

`offset` pode ser omitido conforme a busca, inclusive em `/usuarios` por empresa ou apenas `Ativo=S`. Não exigir esse campo para decodificar a lista.

`total` chama a mesma consulta **sem** página explícita. O helper aplica então o padrão 1500: `total` reflete no máximo 1500 linhas. A página de `data` segue o `Limit` pedido.

Consulta por chave única (`CodUsuario`, `CodLoginApp`, `CodVersaoApp`) devolve `{ "message": "…", "data": { }, "total": 1 }`, sem campos de página. Registro ausente: 404 com `message`. O registro fica em `data`, não na raiz.

Parâmetro inválido: 400 com `message` e `errors[]`. Demais falhas: texto prefixado em `message`. [Erros](./erros.md).

## Rotas

| Método | Caminho | Filtros de negócio |
| --- | --- | --- |
| `GET` | `/usuarios` | `CodUsuario`, `NomeUsuario`, `CodEmpresa`, `Ativo` |
| `GET` | `/expedicao/login-app` | `Nome`, `CodLoginApp`, `Ativo` |
| `POST` | `/expedicao/login-app` | body `Nome`, `Senha` |
| `POST` | `/expedicao/create-login-app` | body `Nome`, `Senha`, `CodUsuario`, `FotoUsuario` |
| `PUT` | `/expedicao/login-app?CodLoginApp=` | `Senha`, `Ativo`, `CodUsuario`, `FotoUsuario` |
| `GET` | `/expedicao/versaoapp` | `NomeApp`, `CodVersaoApp`, `Ativo` |

Não existem `/versaoapp` na raiz nem `/expedicao/consult-login-app`. Login e atualização respondem 200 `{ message, user }`; criação responde 201 com esse mesmo formato. Não confundir `user` dessas operações com `data` das consultas.

`POST` / `PUT` / `DELETE` em `/usuarios` respondem 405. Inclusão de usuário do aplicativo fica em `/expedicao/create-login-app`.

Senha do login-app: bcrypt 12 rounds. A consulta não devolve senha. Foto entra e sai em base64.

O desktop autentica a tela de configuração localmente e usa HTTP em dois momentos.

- Na configuração da API, `AppClientHttp.ping` chama `GET /health`. O status 200 confirma a resposta HTTP. Banco, conexão Socket.IO e permissões precisam de verificações próprias.
- Ao abrir, o [controle de versões](../versoes.md) consulta `GET /expedicao/versaoapp`. Se a consulta falhar ou a versão instalada estiver abaixo da mínima, a abertura dos documentos fica bloqueada até uma nova verificação bem-sucedida. Uma resposta válida sem regra aplicável permite continuar.

O cliente usa 8 s para conexão e 20 s para envio e leitura. O teste de conexão usa 8 s também para envio e leitura.

Carrinho, separação e conferência usam Socket.IO. `/expedicao/separacao` e `/expedicao/conferir`, sem `/notify`, respondem 501; não são fallback HTTP para falha do socket.

`POST /internal/sockets/emergencia` é loopback do operador: emite `servidor.emergencia.listen`. Este coletor **não** chama essa rota — só escuta o Socket.IO. [Proteções](./protecoes-servidor.md).

`POST /expedicao/separacao/notify` e `PUT /expedicao/conferir/notify` emitem listen (`{ Data }` / `{ Mutation }`) e respondem 204. HTTP interno; **não** é o picking deste desktop.

## Falta de estoque (HTTP — este desktop não consome)

Prefixo `/expedicao/falta-estoque` (`/token`, `/permissoes`, `/contexto`, `/registros`, `/scans`, `/vinculos`) é teste interno da API. Este desktop usa `separacao.falta.contexto` e `separacao.falta.registro` no Socket. Excluir a marca `QE` com o carrinho aberto é `separacao.item.delete`, não HTTP. Não misturar com `AppClientHttp.ping`. Detalhe: [implementação](../feature/falta-estoque/implementacao.md).
