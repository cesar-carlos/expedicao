# Falta de estoque — este coletor

Registro das regras de negócio e dos pontos de implementação **deste desktop**, contra o servidor de expedição.

Contrato Socket **publicado no servidor de teste**. Modal **Registrar falta** (F9) no carrinho da separação, só em debug ou `--dart-define=FALTA_ESTOQUE_TESTE=true`. Não habilitar na build distribuída ao cliente. Não emular `QE` no insert/update de `separacao.item`. Excluir a marca: lixeira (`separacao.item.delete`) com o carrinho ainda `SEPARANDO`.

Revisão documental: 2026-12-04 (regras 28–33 e par Socket alinhados ao servidor; V000013 no Carpello é SQL, não evento novo).

## Leia nesta ordem

1. [Pedido ao servidor — resposta](./ajustes-servidor-socket.md) — contrato publicado: eventos, `CodUsuario`, `SessionId`, erros
2. [Regras de negócio](./regras.md) — D1–D4, 7+3, setor, regras 28–33
3. [Implementação no coletor](./implementacao.md) — o que já está no desktop de teste, Socket, lacunas

## Fonte no servidor (oficial)

Não duplicar plano SQL, migração nem evidência de homologação. Apontar:

| Papel | Caminho no servidor |
| --- | --- |
| Índice da feature | `docs/feature/falta-estoque/README.md` |
| Plano, D1–D7, matriz de saldos | `docs/feature/falta-estoque/pendencia-estoque-separacao.md` |
| Guia dos dois Flutter | `docs/socket/falta-estoque-cliente.md` |
| Regras 28–33 | `docs/expedicao/regras.md` |
| Situações `QE`, `SEPARADO PARCIAL`, `PENDENCIA ESTOQUE` | `docs/expedicao/situacoes.md` |
| Eventos `separacao.falta.*` | `docs/socket/separar.md` |
| HTTP `/contexto` `/registros` | **Não** é este coletor (`docs/http/falta-estoque-registro.md`, teste interno) |
| HTTP `/scans` | Fora do registro de falta |

O par Socket está publicado para **build de teste**. Existência do evento **não** libera o botão na APK de cliente.

## Estado

| Camada | Estado |
| --- | --- |
| Servidor (teste interno) | Par Socket publicado; toggle no desktop da API; `[NOT_FOUND]` com flags desligadas. V000010 rascunho. V000013 (Carpello 1.1.29) cria `QuantidadeFaltaEstoque` e alinha o fechamento a `SEPARANDO` **nessa linhagem**; contratos Socket inalterados |
| Contrato coletor | Publicado para **build de teste**; **não** liberado para operação no cliente |
| Este desktop (`app_expedicao`) | **Já no código de teste:** modal F9, Socket `separacao.falta.*` (`CodUsuario`, `CodSetorEstoqueUsuario`, `SessionId`), teto no modal/scan/F12, `QE` / `SEPARADO PARCIAL` / `PENDENCIA ESTOQUE`. `QuantidadeFaltaEstoque` mapeada (`0` se ausente). Lixeira da `QE` = `separacao.item.delete` com o carrinho ainda `SEPARANDO` (confirmação, sem desconto no físico, relê). Cancelar o carrinho apaga a `QE` antes de fechar o estágio. Reconferir tudo **não** apaga a marca. Sem JWT. F12 do documento: o coletor não cria `Conferir`; o resultado depende do SQL aplicado (regra 33). APK de cliente continua sem o botão |
| `exp` | Mesma orientação: não emular no Socket |

A primeira entrega **já está** no desktop de teste. APK de cliente só depois da liberação operacional do servidor. Atendimento posterior, inventário e ajuste de estoque ficam de fora. O que falta neste código: [implementacao.md](./implementacao.md#lacunas-que-ainda-valem).
