# Falta de estoque — este coletor

Registro das regras de negócio e dos pontos de implementação **deste desktop**, contra o servidor de expedição.

Contrato Socket **publicado no servidor de teste**. Modal **Registrar falta** (F8) na separação, só em debug ou `--dart-define=FALTA_ESTOQUE_TESTE=true`. Não habilitar na build distribuída ao cliente. Não emular `QE` em `separacao.item`.

Revisão documental: 2026-12-01.

## Leia nesta ordem

1. [Pedido ao servidor — resposta](./ajustes-servidor-socket.md) — contrato publicado: eventos, `CodUsuario`, erros
2. [Regras de negócio](./regras.md) — D1–D4, 7+3, o que o coletor não decide
3. [Implementação no coletor](./implementacao.md) — Socket `separacao.falta.*`, o que não fazer, lacunas deste app

## Fonte no servidor (oficial)

Não duplicar plano SQL, migração nem evidência de homologação. Apontar:

| Papel | Caminho no servidor |
| --- | --- |
| Índice da feature | `docs/feature/falta-estoque/README.md` |
| Plano, D1–D7, matriz de saldos | `docs/feature/falta-estoque/pendencia-estoque-separacao.md` |
| Guia dos dois Flutter | `docs/socket/falta-estoque-cliente.md` |
| Regras 28–32 | `docs/expedicao/regras.md` |
| Situações `QE`, `SEPARADO PARCIAL`, `PENDENCIA ESTOQUE` | `docs/expedicao/situacoes.md` |
| Eventos `separacao.falta.*` | `docs/socket/separar.md` |
| HTTP `/contexto` `/registros` | **Não** é este coletor (`docs/http/falta-estoque-registro.md`, teste interno) |
| HTTP `/scans` | Fora do registro de falta |

O par Socket está publicado para **build de teste**. Existência do evento **não** libera o botão na APK de cliente.

## Estado

| Camada | Estado |
| --- | --- |
| Servidor (teste interno) | Par Socket publicado; toggle no desktop da API; `[NOT_FOUND]` com flags desligadas; V000010 rascunho |
| Contrato coletor | Publicado para **build de teste**; **não** liberado para operação no cliente |
| Este desktop (`app_expedicao`) | Modal na linha do pedido (debug / define de teste). Sem JWT. APK de cliente continua sem o botão |
| `exp` | Mesma orientação: não emular no Socket |

Quando o servidor marcar o contrato como liberado, implementar só o que [implementacao.md](./implementacao.md) descreve para a primeira entrega. Atendimento posterior, inventário e ajuste de estoque ficam de fora.
