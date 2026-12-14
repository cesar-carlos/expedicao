# Documentação do coletor Windows

Para integrar o desktop à API, comece pelos [contratos](./contratos/README.md). Para executar o projeto, consulte o [README da aplicação](../README.md).

## Antes de atualizar os coletores

**Esta revisão exige a API com [F12 transacional](./contratos/salvamento-carrinho.md)**. Verifique a presença de `separacao.carrinho.salvar` e dos arquivos SQL de execução na distribuição posterior à 1.1.40. A versão indicada no manifesto sozinha não comprova compatibilidade.

Instale primeiro o **servidor 1.1.40** ou uma versão compatível. O desktop 1.2.11+21 usa `separacao.carrinho.cancelar` mesmo quando o carrinho está sem faltas. A API 1.1.39 não oferece esse evento. Confira a [base atendida](./feature/falta-estoque/README.md#compatibilidade-do-f9-por-base).

O **F9 está habilitado no desktop** desde 1.2.10+20. Abra um carrinho em edição com a separação em andamento. A API valida a operação. No coletor móvel `exp`, o recurso ainda requer modo debug ou `--dart-define=FALTA_ESTOQUE_TESTE=true`. Consulte o [teste com os dois coletores](./validacao-windows.md#teste-com-os-dois-coletores).

## Guias por tarefa

| Preciso de ajuda para… | Onde consultar |
| --- | --- |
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

Após a reconexão, o coletor recarrega o documento ativo e o carrinho aberto. Se uma gravação ficar sem resposta, confira os dados persistidos antes de repetir a operação. Os estudos de [concorrência](./contratos/concorrencia-idempotencia.md), [erros após gravação](./contratos/erros-pos-gravacao.md) e [recuperação de totais](./contratos/recuperacao-grades-totais.md) incluem propostas e limites dos testes. A validação com dois coletores continua pendente.

## Fontes do servidor

Na pasta `D:\Developer\Node\expedicao-server\docs`, consulte:

- `comunicacao.md`, `contratos/`, `socket/listen.md` e `socket/protecoes-cliente.md` para transporte e eventos.
- `expedicao/regras.md`, `expedicao/situacoes.md` e `expedicao/erros.md` para regras e diagnóstico.
- `socket/cancelamento-carrinho.md` para a operação integral e `feature/instalador/versao-1.1.40-homologacao.md` para a validação no servidor.
- `socket/falta-estoque-cliente.md` para o contrato do F9 e `feature/falta-estoque/` para migrações e evidências por base.
