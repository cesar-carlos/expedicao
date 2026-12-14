# Salvamento do carrinho de separação

O F12 dentro do carrinho e a ação de salvar na lista usam `separacao.carrinho.salvar`. O F12 da tela principal finaliza o documento separadamente. Esta revisão exige o servidor com o evento e os arquivos `carrinho.salvar.validar.sql` e `carrinho.salvar.concluir.sql`, posteriores à distribuição 1.1.40. Não há nova migração para esse evento.

## Como identificar o último uso

Consulte o histórico completo por empresa e carrinho, incluindo os usos encerrados e os demais documentos. Compare data e hora de início. Um percurso menor pode ter recebido o carrinho mais tarde. Em empate no mesmo percurso, compare o item como número. Se dois percursos empatarem no horário do último uso, ou se houver uso anterior ainda aberto, investigue antes de prosseguir. Verifique a sincronização dos relógios.

Quando a identidade do último estágio diverge, o coletor repete a consulta uma vez. Persistindo a divergência, confira os identificadores esperados e encontrados na mensagem. A [validação compartilhada](../../lib/src/service/carrinho_recovery_validation.dart) também atende a reabertura e a recuperação.

## Confirmação e gravação

1. Confira carrinho, percurso, estágio e número de registros. A consulta percorre todas as páginas. A permissão de salvar em nome de outro operador é `SalvaCarrinhoOutroUsuario`.
2. O [repositório](../../lib/src/repository/expedicao_separacao_item/salvar_carrinho_repository.dart) envia uma mutação com empresa, separação, carrinho, percurso, item do estágio, usuário do processo e `Itens`. Cada registro contém o item do scan ou da marca em cinco dígitos, produto, situação original e quantidade positiva em texto com quatro casas. Inclua `SP`, `FN` e `QE`. Exclua `CA`.
3. O servidor compara o conjunto confirmado com os dados persistidos. Na mesma transação converte os físicos `SP` em `FN`, preserva as faltas, recalcula o físico e finaliza o cadastro e o estágio.
4. O recibo deve corresponder à chave original e informar estágio `SEPARADO`. A sessão de origem relê o documento, os totais e os carrinhos. As demais sessões recebem [o aviso de salvamento](./listen-situacao.md). A situação do estágio sozinha não comprova o fechamento do documento.

## Se a operação falhar

| Resultado | Verificação |
| --- | --- |
| `50090` | Operador, documento, vínculo, percurso, estágio e destino ativo. |
| `50091` | Demanda, físicos e faltas dos demais carrinhos. |
| `50092` | Histórico completo, cadastro e conjunto de itens. Confira novamente antes de confirmar. |
| `INVALID_PAYLOAD` ou `NOT_FOUND` | Formato, duplicidade, versão da API e disponibilidade do evento. |
| Timeout, desconexão ou recibo divergente | Releia o estágio original, autor da finalização, físicos e marcas. Se já foi salvo, não repita. Só confirme novamente se continuar aberto e coerente. Divergências exigem revisão. |

Não há reenvio automático nem complementação por CRUD. A abertura e o F6 continuam em [etapas separadas](./cancelamento-carrinho.md). Consulte o [roteiro de homologação](../validacao-windows.md) e o contrato `docs/socket/salvamento-carrinho.md` no servidor.
