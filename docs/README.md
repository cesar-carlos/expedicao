# Documentação do coletor Windows

Para integrar o desktop à API, comece pelos [contratos](./contratos/README.md). Para executar o projeto, consulte o [README da aplicação](../README.md).

## Antes de atualizar os coletores

**Confirme a migração V000028 na base de destino e a compatibilidade SQL 130 ou superior.** A versão do instalador e a resposta do `/health` sozinhas não comprovam que a base e os eventos estão prontos. Com a operação pausada, atualize o servidor e os dois coletores. Execute o [roteiro de F7 e F8](./validacao-windows.md#f7-e-f8-por-setor) antes de liberar o uso.

O desktop consulta `separacao.carrinho.edicao` antes de preparar F7, F8, [salvamento](./contratos/salvamento-carrinho.md) ou [cancelamento](./contratos/cancelamento-carrinho.md). A [compatibilidade do F9](./feature/falta-estoque/README.md#compatibilidade-do-f9-por-base) inclui requisitos próprios de registro e correção de faltas.

O **F9 está habilitado no desktop** desde 1.2.10+20. Abra um carrinho em edição com a separação em andamento. A API valida a operação. No coletor móvel `exp`, o recurso ainda requer modo debug ou `--dart-define=FALTA_ESTOQUE_TESTE=true`. Consulte o [teste com os dois coletores](./validacao-windows.md#teste-com-os-dois-coletores).

## Guias por tarefa

| Preciso de ajuda para… | Onde consultar |
| --- | --- |
| Conferir o efeito de F7 e F8 sobre as quantidades | [Regra por setor e exemplo com dois carrinhos](./separacao/f7-f8-por-setor.md) |
| Operar o carrinho e finalizar a separação | [Separação](./separacao/separacao_estoque_documentation.md) |
| Conferir produtos e agrupar carrinhos | [Conferência](./conferencia/README.md) e [agrupamento](./contratos/agrupar-carrinho.md) |
| Usar `5*codigo`, converter unidades ou entender produtos repetidos | [Leitor e conversão](./contratos/conversao-unidade.md) |
| Registrar, corrigir ou cancelar uma falta | [F9 e compatibilidade por base](./feature/falta-estoque/README.md) e [regras de negócio](./feature/falta-estoque/regras.md) |
| Cancelar o carrinho inteiro | [Condições, recusa por percurso fechado e auditoria](./contratos/cancelamento-carrinho.md) |
| Gerar e validar uma versão de teste | [Build Windows e roteiro de validação](./validacao-windows.md) |
| Investigar uma recusa | [Erros](./contratos/erros.md), [setor](./contratos/setor-estoque.md) e [chave de item](./contratos/item-chave.md) |
| Retomar após queda ou resposta perdida | [Recuperação de conexão e gravação incerta](./contratos/consulta-socket.md#recuperação-da-conexão-e-gravação-incerta) |
| Manter a documentação | [Orientações do repositório](../AGENTS.md) e [índice de funcionalidades](./feature/README.md) |

## Integração e limites

O desktop usa Socket.IO na expedição e `GET /health` no teste da configuração da API. O handshake atual dispensa token. Os filtros seguem como lista em `Where`. O coletor escuta `servidor.emergencia.listen`. Consulte [proteções](./contratos/protecoes-servidor.md) e [eventos de situação](./contratos/listen-situacao.md).

Após a reconexão, o coletor recarrega o documento ativo e o carrinho aberto. Se uma gravação ficar sem resposta, confira os dados persistidos antes de repetir a operação. Os estudos de [concorrência](./contratos/concorrencia-idempotencia.md), [erros após gravação](./contratos/erros-pos-gravacao.md) e [recuperação de totais](./contratos/recuperacao-grades-totais.md) incluem propostas e limites dos testes. Os testes de integração do F7 e do F8 usaram dados sintéticos. A homologação manual com as duas telas na base de destino é uma etapa separada.

## Fontes do servidor

Na pasta `D:\Developer\Node\expedicao-server\docs`, consulte:

- `comunicacao.md`, `contratos/`, `socket/listen.md` e `socket/protecoes-cliente.md` para transporte e eventos.
- `expedicao/regras.md`, `expedicao/situacoes.md` e `expedicao/erros.md` para regras e diagnóstico.
- `socket/salvamento-carrinho.md` para F7, F8 e salvamento, `socket/abertura-carrinho.md` para a versão de edição e `socket/cancelamento-carrinho.md` para o cancelamento integral.
- `socket/falta-estoque-cliente.md` para o contrato do F9 e `feature/falta-estoque/` para migrações e evidências por base.
