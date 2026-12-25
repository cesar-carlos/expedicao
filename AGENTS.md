# Coletor Desktop Windows · app_expedicao

## Escolha a tarefa

Abra **um** índice. Localize a linha pela ação e pela tela. Siga apenas os links necessários para o ajuste.

- [Separação (SE)](docs/implementacoes/separacao.md) — F4 a F12, bipagem, falta, carrinhos e bloqueio ERP.
- [Conferência (CO)](docs/implementacoes/conferencia.md) — abertura, pausa, leituras, agrupamento, fechamento e supervisão.
- [Comum](docs/implementacoes/comum.md) — Socket.IO, conexão, grades, unidades, diálogos, versões e instalador.

Para buscar sem abrir os índices completos, use `rg -i 'F11' docs/implementacoes/separacao.md`. Em tarefas transversais, siga também as linhas afetadas. Para detalhes de uma regra, filtre [a matriz](docs/regras-de-negocio.md) pelo código da linha, por exemplo `rg '^\| S8 ' docs/regras-de-negocio.md`. Use a seção indicada do contrato e as regras aplicáveis de [.cursor/rules](.cursor/rules/). Reserve históricos e roteiros de distribuição para tarefas que os exijam.

## Regras globais

- Desktop e móvel compartilham a API. Confirme mudanças de contrato em `D:\Developer\Node\expedicao-server\docs` na seção da operação em `socket/` ou `expedicao/`. A [referência local](docs/contratos/README.md) descreve este cliente.
- Respeite empresa, documento, operador e estágio da ação. Preserve a precisão decimal. Socket.IO sem token, `Where` em lista, emergência ativa.
- Em queda ou resposta incerta, preserve pendências, consulte a decisão prevista no contrato e releia o estado antes de liberar ações. Nunca repita gravações automaticamente ou complete comandos transacionais por CRUD.
- Em alterações Dart, comece por `flutter test <arquivo da linha>` e `flutter analyze`. Amplie os testes conforme o impacto. Atualize o contrato se a regra mudar e mantenha os links da implementação ao mover código ou testes.
