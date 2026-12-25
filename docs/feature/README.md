# Features deste coletor

Pasta de **plano e orientação** para implementações deste desktop (`app_expedicao`). Não substitui os [contratos](../contratos/README.md) nem a documentação do servidor.

Presença de pasta aqui **não** significa tela, botão ou rota no app. Separar: planejado neste coletor, implementado no código, liberado pelo servidor, distribuído ao cliente.

Fonte no servidor: `D:\Developer\Node\expedicao-server\docs\feature`. Contratos HTTP/Socket dos clientes ficam lá em `docs/http/` e `docs/socket/`.

## Guias especializados

Para localizar todas as ações do desktop, use os índices de [separação](../implementacoes/separacao.md), [conferência](../implementacoes/conferencia.md) ou [infraestrutura](../implementacoes/comum.md).

| Feature | Pasta | Estado neste desktop |
| --- | --- | --- |
| Falta de estoque | [falta-estoque](./falta-estoque/README.md) | Modal F9 + Socket no desktop Windows (registro e correção V15). Lixeira cancela `QE` com o carrinho aberto. [Implementação](./falta-estoque/implementacao.md) |

## Como manter

- Uma pasta por feature. Neste índice, só navegação e estado.
- Regras de negócio e pontos de implementação do **coletor** ficam na pasta da feature.
- Contrato vigente (envelope, evento, rota) continua em `docs/contratos/`.
- Plano, SQL, homologação e flags do servidor não se copiam para cá: apontar o arquivo fonte.
- Instrução conflitante: valer a atualização mais recente e o contrato **liberado** pelo servidor.
