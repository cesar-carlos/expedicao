# Documentação do coletor Windows

**Implementações por tarefa** — [Separação](implementacoes/separacao.md) · [Conferência](implementacoes/conferencia.md) · [Infraestrutura, interface e distribuição](implementacoes/comum.md)

Cada linha reúne o contrato, os arquivos Dart e o teste inicial. Para um ajuste pontual, escolha a tela e a ação. Use os guias abaixo para operação, homologação ou distribuição.

Consulte as [regras de negócio](regras-de-negocio.md) para identificar [atalhos por tela](regras-de-negocio.md#atalhos-por-tela), [permissões](regras-de-negocio.md#permissões), transições e [testes por regra](regras-de-negocio.md#rastreabilidade).

Para integrar o desktop à API, comece pelos [contratos](./contratos/README.md). Para executar o projeto, consulte o [README da aplicação](../README.md).

## Antes de atualizar os coletores

Para instalar a [versão 1.3.0+31](../CHANGELOG.md), pause a operação, confirme a base de destino e a compatibilidade SQL 130 ou superior, aplique as migrações até a **V000055** e atualize todas as instâncias da API antes de substituir os coletores. Evite misturar versões. O retorno de `/health` e a [política de versões](./versoes.md) não comprovam a migração da base.

Para testar o código posterior à versão +31, atualize primeiro todas as instâncias da API. Confira o modo `Recuperacao=S` com validação por linha, `ItemSolicitadoQE`, `VinculoCOValido` e a consulta de bloqueios do F11. O [roteiro de quedas ao salvar ou cancelar](./validacao-windows.md#queda-ao-salvar-ou-cancelar-o-carrinho) exige esses contratos. A versão do instalador já publicado não inclui essas mudanças.

| Recurso | O que conferir no servidor |
| --- | --- |
| [F7, F8](./contratos/separar-conferir-tudo.md#resolução-de-uma-tentativa-na-v000029), salvamento e cancelamento na separação | V000029 para resolver tentativas interrompidas. |
| [F11 da separação](./contratos/recuperar-carrinho.md) | V000030 a V000032 para prévia, resolução, plano, ciência e revisão exclusiva nos dois fluxos. Confira `TeveReserva`, `SegundosReserva` e `PodeRevisar`. |
| [Cancelamento pelo ERP](./contratos/listen-situacao.md#cancelamento-da-separação-pelo-erp) | V000046 para avisos persistentes. O fim dos dez segundos exige nova consulta antes de liberar a edição. |
| [Bipagem e F9](./contratos/bipagem-separacao.md) | V000051 e API com `separacao.falta.cobertura` e resolução do UUID de SP e F9 mesmo com novos lançamentos desligados. |
| [Leituras da conferência](./contratos/leituras-conferencia.md) | V000053 para registro e resolução das leituras. |
| [F4 e F12 do documento](./contratos/finalizacao-conferencia.md#recuperação-do-f4-e-do-f12) | V000054 para identificar a pausa e resolver o UUID, exigido também fora da pausa. |
| [Supervisão da conferência](./conferencia/README.md#consultar-de-outra-estação) | V000055 para consultar o histórico detalhado. |

Antes de liberar o uso, valide [F7 e F8](./validacao-windows.md#f7-e-f8-por-setor), [F11](./validacao-windows.md#recuperação-atômica-por-f11) e [F4 e F12 da conferência](./validacao-windows.md#retomada-da-conferência-pelo-f4-e-f12).

O desktop consulta `separacao.carrinho.edicao` antes de preparar F7, F8, [salvamento](./contratos/salvamento-carrinho.md) ou [cancelamento](./contratos/cancelamento-carrinho.md). A [compatibilidade do F9](./feature/falta-estoque/README.md#compatibilidade-do-f9-por-base) inclui requisitos próprios de registro e correção de faltas.

O **F9 está habilitado no desktop** desde 1.2.10+20. Abra um carrinho em edição com a separação em andamento. A API valida a operação. No coletor móvel `exp`, o recurso ainda requer modo debug ou `--dart-define=FALTA_ESTOQUE_TESTE=true`. Consulte o [teste com os dois coletores](./validacao-windows.md#teste-com-os-dois-coletores).

## Guias por tarefa

| Preciso de ajuda para… | Onde consultar |
| --- | --- |
| Conferir o efeito de F7 e F8 sobre as quantidades | [Regra por setor e exemplo com dois carrinhos](./separacao/f7-f8-por-setor.md) |
| Operar o carrinho e finalizar a separação | [Separação](./separacao/separacao_estoque_documentation.md) |
| Recuperar um carrinho cancelado ou completar os itens do carrinho aberto | [Como usar o F11](./separacao/separacao_estoque_documentation.md#recuperar-carrinho-ou-itens-pelo-f11) e [diagnóstico de recusas](./contratos/recuperar-carrinho.md#falha-e-revisão) |
| Conferir produtos e agrupar carrinhos | [Conferência](./conferencia/README.md) e [agrupamento](./contratos/agrupar-carrinho.md) |
| Usar `5*codigo`, converter unidades ou entender produtos repetidos | [Leitor e conversão](./contratos/conversao-unidade.md) |
| Registrar, corrigir ou cancelar uma falta | [F9 e compatibilidade por base](./feature/falta-estoque/README.md) e [regras de negócio](./feature/falta-estoque/regras.md) |
| Cancelar o carrinho inteiro | [Condições, recusa por percurso fechado e auditoria](./contratos/cancelamento-carrinho.md) |
| Gerar e validar uma versão de teste | [Build Windows e roteiro de validação](./validacao-windows.md) |
| Investigar uma recusa | [Erros](./contratos/erros.md), [setor](./contratos/setor-estoque.md) e [chave de item](./contratos/item-chave.md) |
| Retomar após queda ou resposta perdida | [Recuperação de conexão e gravação incerta](./contratos/consulta-socket.md#recuperação-da-conexão-e-gravação-incerta) |
| Manter a documentação | [Orientações do repositório](../AGENTS.md) e [índice de funcionalidades](./feature/README.md) |

## Integração e limites

O desktop usa Socket.IO na expedição. As [consultas HTTP](./contratos/consulta-http.md) testam a conexão em `/health` e verificam a versão em `/expedicao/versaoapp`. O handshake atual dispensa token. Os filtros seguem como lista em `Where`. O coletor escuta `servidor.emergencia.listen`. Consulte [proteções](./contratos/protecoes-servidor.md) e [eventos de situação](./contratos/listen-situacao.md).

Se a resposta se perder, preserve os arquivos de pendência e siga o roteiro da operação. No [F4 e F12 da conferência](./conferencia/README.md#se-a-conexão-cair), aguarde a decisão do servidor e a atualização das grades antes de confirmar a leitura. Um aviso ausente não comprova falha da gravação.

Os estudos de [concorrência](./contratos/concorrencia-idempotencia.md), [erros após gravação](./contratos/erros-pos-gravacao.md) e [recuperação de totais](./contratos/recuperacao-grades-totais.md) incluem propostas e limites dos testes. Os testes de integração do F7 e do F8 usaram dados sintéticos. A homologação manual com as duas telas na base de destino é uma etapa separada.

## Fontes do servidor

Na pasta `D:\Developer\Node\expedicao-server\docs`, consulte:

- `comunicacao.md`, `contratos/`, `socket/listen.md` e `socket/protecoes-cliente.md` para transporte e eventos.
- `expedicao/regras.md`, `expedicao/situacoes.md` e `expedicao/erros.md` para regras e diagnóstico.
- `socket/recuperacao-carrinho.md` e regras 43 e 44 de `expedicao/regras.md` para os dois fluxos do F11.
- `socket/salvamento-carrinho.md` para F7, F8 e salvamento, `socket/abertura-carrinho.md` para a versão de edição e `socket/cancelamento-carrinho.md` para o cancelamento integral.
- `socket/falta-estoque-cliente.md` para o contrato do F9 e `feature/falta-estoque/` para migrações e evidências por base.
- `expedicao/conferencia.md` e `socket/abertura-conferencia.md` para responsabilidade, pausa e recuperação da conferência.
