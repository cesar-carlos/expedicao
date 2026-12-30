# Salvamento do carrinho de separação

O F12 dentro do carrinho e a ação de salvar na lista usam `separacao.carrinho.salvar`. O F12 da tela principal finaliza o documento separadamente. Esta revisão exige o servidor com o evento e os arquivos `carrinho.salvar.validar.sql` e `carrinho.salvar.concluir.sql`, posteriores à distribuição 1.1.40. Atualize primeiro o servidor com V000029 para distinguir tentativas em sessões do mesmo operador.

Salvar e cancelar, inclusive com QE, validam o limite de 8 MiB antes do envio. Contar os dois bytes de `42` e o JSON UTF-8 do evento com prefixo da sessão e do envelope serializado como string, incluindo escapes. Em excesso, interromper sem dividir o comando. F7 e F8 mantêm a mesma regra.

Na recuperação, uso no mesmo segundo só admite desempate pelo item numérico no mesmo percurso, com encerramento comprovado. Rejeitar sobreposição, empate relevante entre percursos e uso posterior a estágio ainda aberto.

## Como identificar o último uso

Consulte o histórico completo por empresa e carrinho, incluindo os usos encerrados e os demais documentos. Compare data e hora de início. Um percurso menor pode ter recebido o carrinho mais tarde. Em empate no mesmo percurso, compare o item como número. Se dois percursos empatarem no horário do último uso, ou se houver uso anterior ainda aberto, investigue antes de prosseguir. Verifique a sincronização dos relógios.

Quando a identidade do último estágio diverge, o coletor repete a consulta uma vez. Persistindo a divergência, confira os identificadores esperados e encontrados na mensagem. A [validação compartilhada](../../lib/src/service/carrinho_recovery_validation.dart) também atende a reabertura e a recuperação.

## Confirmação e gravação

1. Confira o carrinho, o percurso e o estágio. A confirmação mostra separadamente o número de registros de separação e o de faltas de estoque. Cada registro conta uma vez, independentemente da quantidade. A consulta percorre todas as páginas e exclui os cancelados. A permissão de salvar em nome de outro operador é `SalvaCarrinhoOutroUsuario`.
2. O [repositório](../../lib/src/repository/expedicao_separacao_item/salvar_carrinho_repository.dart) envia uma mutação com empresa, separação, carrinho, percurso, item do estágio, usuário do processo, `Operacao` UUID v4, `VersaoEdicao` e `Itens`. O desktop consulta `separacao.carrinho.edicao` antes de montar a lista. Se o F7 ou o F8 modificar o estágio após essa consulta, a versão vence. Consulte a [recuperação após queda](./finalizacao-separacao.md#pendência-durante-f7-ou-f8-de-outra-sessão). Cada registro contém o item do scan ou da marca em cinco dígitos, produto, situação original e quantidade positiva em texto com quatro casas. Inclua `SP`, `FN` e `QE`. Exclua `CA`.
3. O servidor compara o conjunto confirmado com os dados persistidos. Na mesma transação converte os físicos `SP` em `FN`, preserva as faltas, recalcula o físico e finaliza o cadastro e o estágio.
4. O recibo e o aviso contêm as cinco chaves do estágio, `CodUsuario`, `Operacao` e `Situacao=SEPARADO`. A sessão de origem relê o documento, os totais e os carrinhos. As demais sessões recebem [o aviso de salvamento](./listen-situacao.md). A situação do estágio sozinha não comprova o fechamento do documento.

## Se a operação falhar

| Resultado | Verificação |
| --- | --- |
| `50090` | Operador, documento, vínculo, percurso, estágio e destino ativo. |
| `50091` | Demanda, físicos e faltas dos demais carrinhos. |
| `50092` | Histórico completo, cadastro e conjunto de itens. Confira novamente antes de confirmar. |
| `INVALID_PAYLOAD` ou `NOT_FOUND` | Formato, duplicidade, versão da API e disponibilidade do evento. |
| Timeout, desconexão ou recibo divergente | Releia o estágio original, autor da finalização, físicos e marcas. Se já foi salvo, não repita. Só confirme novamente se continuar aberto e coerente. Divergências exigem revisão. |

Não há reenvio automático nem complementação por CRUD. A [abertura e o F6](./cancelamento-carrinho.md#contrato-de-abertura-do-desktop) têm comandos transacionais próprios. Consulte o [roteiro de homologação](../validacao-windows.md) e o contrato `docs/socket/salvamento-carrinho.md` no servidor.

## Recuperação de um F12 sem confirmação

Verifique também o [fechamento automático do documento](./finalizacao-separacao.md#fechamento-ao-salvar-ou-cancelar). Na compra com físico e armazenagem confirmada, o cadastro fica em `LIBERADO` e o estágio em `SEPARADO`.

O desktop persiste localmente o estágio, o operador e os itens confirmados antes do envio. Após perda de resposta ou recibo inválido, o desktop [resolve o UUID](./separar-conferir-tudo.md#resolução-de-uma-tentativa-na-v000029). Em seguida, a [recuperação](../../lib/src/service/recuperacao_operacao_carrinho.dart) consulta todas as páginas dos itens do estágio e o histórico da empresa e do carrinho. A consulta independe da seleção atual da grade.

- **Salvo** exige o estágio original em `SEPARADO`, o operador da gravação como autor da finalização e cadastro compatível. Cada físico confirmado como `SP` ou `FN` deve estar em `FN`. Cada `QE` deve conservar a própria chave e situação. O conjunto ativo precisa coincidir por item, produto, unidade, separador e quantidade. A comparação preserva o decimal recebido pelo Socket até a quarta casa.
- **Ainda aberto** exige `SEPARANDO`, vínculo e cadastro válidos. Com UUID impedido, aceite alterações de outra sessão somente com [prova estável dos saldos e das faltas](finalizacao-separacao.md#prova-de-recuperação-por-uuid). Confira os dados e inicie uma nova confirmação.
- **Divergente** mantém as gravações bloqueadas. Isso inclui uso sobreposto, empate entre percursos ou divergência de autor, marca e quantidade em uma gravação local confirmada. Mesmo após uma resposta positiva, o coletor confere o estágio e cada item antes de remover a pendência. Se houver [reutilização posterior comprovada](finalizacao-separacao.md#retomada-de-salvar-e-cancelar-após-reinício), o cadastro precisa corresponder ao uso atual.

A verificação permanece pendente até uma leitura estável e coerente na sessão do Socket, mesmo se a tela original fechar. Ao reabrir o documento o desktop [retoma a conferência da operação](finalizacao-separacao.md#retomada-de-salvar-e-cancelar-após-reinício) antes de permitir outra gravação.
