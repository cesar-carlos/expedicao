# Regras de negócio do Coletor Desktop

Use este guia para decidir o que fazer na tela. Para investigar uma recusa, localize a regra pelo identificador e consulte [contrato, migração e teste](#rastreabilidade). Os critérios oficiais ficam no servidor em [regras de expedição](https://github.com/cesar-carlos/data7-expedicao-node/blob/main/docs/expedicao/regras.md) e [conferência](https://github.com/cesar-carlos/data7-expedicao-node/blob/main/docs/expedicao/conferencia.md). A fila e a transferência de responsabilidade pertencem ao ERP.

**Antes de agir, identifique a tela e o registro.** O documento reúne carrinhos. O estágio representa um uso do carrinho em um percurso. Confira empresa, documento, percurso, item do estágio e carrinho. Uma etiqueta pode ter vários usos. Em caso de empate de horário entre percursos que impeça identificar o último uso, interrompa a ação e solicite revisão.

## Atalhos por tela

| Tecla | Separação principal | Edição da separação | Conferência principal | Edição da conferência |
| --- | --- | --- | --- | --- |
| F4 | Adicionar carrinho | — | Abrir ou retomar | — |
| F5 | Histórico e observação | — | Histórico e observação | — |
| F6 | Reabrir salvo | Reabrir quando disponível | Escolher destino de agrupamento | — |
| F7 | — | Separar tudo | Assistente de agrupamento | Conferir tudo |
| F8 | — | Reconferir tudo | — | Reconferir tudo |
| F9 | Abrir carrinho selecionado | Registrar ou corrigir falta | Abrir carrinho selecionado | — |
| F10 | Salvar carrinho | — | Salvar carrinho | — |
| F11 | Recuperar carrinho | Recuperar itens | — | — |
| F12 | Finalizar separação | Salvar carrinho | Finalizar conferência | Salvar carrinho |
| Delete na lista | Cancelar carrinho | — | Cancelar carrinho | — |

Com um diálogo aberto, confira o texto da ação. F12 pode confirmar a pergunta ou a revisão em foco. Esc fecha o diálogo quando permitido. A lixeira de uma leitura opera sobre aquela linha. O cancelamento de um carrinho afeta o estágio inteiro.

No [modal de agrupamento](contratos/agrupar-carrinho.md#atalhos-no-modal), F6 agrupa uma linha, Delete desagrupa uma linha, F7 agrupa tudo e F8 desagrupa tudo. F12 fecha o modal sem finalizar a conferência.

## Permissões

As condições são cumulativas. Ver uma linha na grade não garante autorização para alterá-la. O servidor confere a empresa e o operador na gravação.

| Regra e ação | Quem pode executar | Limite da autorização |
| --- | --- | --- |
| S1 · Iniciar separação | Operador identificado pelo ERP. Setor positivo exige vínculo prévio com a separação. | A abertura direta sem setor admite setor nulo ou zero. F4 não cria a atribuição da fila. |
| S2 · Bipar, excluir, usar F7, F8, F9 ou F11 | Operador autorizado no documento e no carrinho | Se operador e produto têm setores de estoque positivos e diferentes, o item fica fora da ação. Sem setor em qualquer dos dois, passa o filtro de setor. |
| S3 · Reabrir carrinho SE | Autor ou operador com `EditaCarrinhoOutroUsuario` | Só o estágio salvo elegível. Um cancelado exige F11. |
| S4 · Revisar recuperação | Autor com reserva válida ou supervisor com `EditaCarrinhoOutroUsuario` e `SalvaCarrinhoOutroUsuario` na empresa | O supervisor confere o físico quando o histórico mudou. A ciência do aviso não refaz a retirada. |
| C1 · Trabalhar na conferência | Com vínculo, somente o responsável, mesmo após mudar de setor. Sem vínculo, conferentes sem setor de conferência podem operar em carrinhos distintos. | A autoria do estágio governa as leituras. Ter setor de estoque compatível com o produto não concede acesso à conferência. |
| S5 / C3 · Salvar ou cancelar carrinho de outro operador | Para salvar, `SalvaCarrinhoOutroUsuario`. Para cancelar, `ExcluiCarrinhoOutroUsuario`. Exige a permissão correspondente na empresa. | Cancelar uma falta exige a autoria da QE, inclusive no cancelamento integral. Continuam valendo as restrições do documento. Nenhuma dessas permissões transfere a responsabilidade ou concede F12 do documento. |
| C5 · Consultar histórico F4/F12 de outra estação | Supervisor com `EditaCarrinhoOutroUsuario` e `SalvaCarrinhoOutroUsuario` na empresa, em **Operações F4/F12** | Consulta decisões. Não assume a conferência nem libera pendências por ausência de registro. |

## Separação

```mermaid
flowchart TD
  A[AGUARDANDO] -->|F4 inicia ou confirma o percurso| B[SEPARANDO]
  B -->|F4 abre carrinho livre| C[Estágio SE aberto]
  A -->|F11 inicia e recupera em uma transação| C
  B -->|F11 recupera carrinho| C
  C -->|Salvar ou cancelar| D{Sem abertos e demanda coberta?}
  D -->|Não| B
  D -->|Sim| E[Fechamento automático na transação]
  B -->|F12 principal com validações atendidas| F[Fechamento explícito]
  E --> G[Reler documento, percurso e recibo]
  F --> G
```

### Situações e transições da separação

| Regra e estado inicial | Ação e condições | Resultado |
| --- | --- | --- |
| S1 · Documento `AGUARDANDO` | F4 inicia ou confirma o percurso SE e depois abre carrinho ativo e livre. F5 segue a regra de observação. | O documento pode ficar `SEPARANDO` mesmo se a abertura falhar. Confira o percurso antes de tentar novamente. |
| S2 · Documento e estágio `SEPARANDO` | Bipar ou usar F7 para os saldos positivos permitidos. F8 remove leituras físicas SP elegíveis, inclusive manuais, do estágio atual. | O total considera todos os carrinhos válidos. F8 preserva faltas QE, outros setores e outros carrinhos. |
| S3 · Estágio `SEPARADO` e documento `SEPARANDO` | F6 com percurso aberto e último uso válido | Reabre o mesmo estágio. Físicos FN voltam a SP. Faltas QE e cancelados CA permanecem. |
| S4 · Último uso cancelado | F11 principal em `AGUARDANDO` ou `SEPARANDO`. Em edição, exige estágio aberto e uso imediatamente anterior cancelado do mesmo carrinho. | No principal, inicia se necessário e abre o destino na mesma transação da recuperação. Em edição, acrescenta ao estágio atual. |
| S5 · Estágio `SEPARANDO` | F10 na lista ou F12 na edição salva. Delete na lista cancela integralmente. | Salvar deixa o estágio `SEPARADO` e físicos em FN. Cancelar deixa o estágio `CANCELADA` e retira a contribuição do estágio dos totais. Avaliar S6 nos dois casos. |
| S6 · Documento `SEPARANDO` | Último estágio aberto encerrado com demanda coberta ou F12 principal com todos os requisitos atendidos | Documento e percurso encerrados com recibo. O desktop não envia F12 adicional depois do fechamento automático. |
| S7 · Documento `EM PAUSA`, encerrado ou em outra situação sem edição | Consultar e conciliar pendências. Revisão física F11 segue as autorizações próprias. | Sem novas leituras. `CANCELADA` é definitiva para aquele documento. |

**S2 · Exemplo de saldo e precisão.** Para demanda de 10 UN, 3,5000 físicas e 2,0000 de falta ativa, restam 4,5000 UN. Uma leitura de 2 embalagens com fator multiplicador 1,2500 gera 2,5000 UN. O comando envia `"Quantidade": "2.5000"`. Sobram 2,0000 UN. Compare na unidade do pedido, com até 14 dígitos inteiros e quatro decimais. Recuse excesso de precisão, como 0,00005 UN. Nunca arredonde para fazer a leitura caber.

**S8 · F9.** Localize a ocorrência por empresa, separação e item do pedido. Sem falta ativa, registre o total. Com falta ativa, somente o autor da marca QE pode corrigir o total no destino original ou cancelar a marca. Passar de 2 para 3 acrescenta apenas 1 ao total de faltas. Para zerar, use a lixeira da QE com a versão original e o carrinho ainda aberto. Confira a [cobertura e a grade](contratos/bipagem-separacao.md#cobertura-antes-de-liberar-a-próxima-ação) após a decisão do servidor. No mobile, o F9 depende de debug ou de `FALTA_ESTOQUE_TESTE=true`.

**S4 · F11.** A origem deve pertencer à mesma separação ou a outra integralmente cancelada da mesma empresa. Confira a prévia por produto e unidade. Se o carrinho contém 8 e o saldo elegível é 5, recupere 5 e retire 3 após a confirmação. Produto ausente ou fora do setor fica integralmente em **Retirar**. Sem saldo elegível, não há recuperação. A origem só pode ser usada uma vez. [Adiar a revisão](contratos/recuperar-carrinho.md#restrições-por-carrinho) preserva F5 e os outros carrinhos. As sobras restringem o carrinho e o fechamento indicados pelo servidor. Conclua a [revisão física e a ciência](separacao/separacao_estoque_documentation.md#recuperar-carrinho-ou-itens-pelo-f11).

**S6 · Destino do documento.** Qualquer saldo descoberto, excesso ou estágio aberto impede concluir. Com cobertura exata, o servidor decide o destino conforme a operação.

| Cobertura | Situação | Destino |
| --- | --- | --- |
| Toda física | `SEPARADO` | Conferência para OB ou armazenagem para CP |
| Físico e falta | `SEPARADO PARCIAL` | Somente o físico segue para o destino |
| Toda em falta | `PENDENCIA ESTOQUE` | Sem destino vazio |

## Conferência

```mermaid
flowchart TD
  A[ERP entrega a conferência] --> B{Em pausa?}
  B -->|Não| C[F4 com trabalho pendente]
  B -->|Sim, há trabalho| D[Confirmar retomada no F4]
  C --> E[Estágio CO em CONFERINDO]
  D --> E
  E -->|Cancelar| F[Carrinho volta a SEPARADO]
  F --> C
  E -->|Salvar| G[Carrinho CONFERIDO]
  G -->|Restam carrinhos| C
  G -->|Tudo conferido| H[Confirmar F12 principal]
  B -->|Sim, tudo conferido| I[Confirmar retomar e finalizar no F12]
  H --> J[Validar e fechar documento e percurso]
  I --> J
```

### Situações e transições da conferência

| Regra e estado inicial | Ação e condições | Resultado |
| --- | --- | --- |
| C1 · `AGUARDANDO` | F4 com percurso SE herdado `SEPARADO` ou `SEPARADO PARCIAL` e carrinho elegível | Documento e percurso em `EM CONFERENCIA`. O novo estágio CO recebe as leituras. O vínculo da demanda permanece no SE. |
| C1 · `EM CONFERENCIA` ou `EM ANDAMENTO` | No primeiro caso, F4 exige percurso em conferência. No segundo, aceita ambos os estados de trabalho. | F4 abre um carrinho separado ou recupera o estágio aberto do próprio operador. Documento e percurso ficam em `EM CONFERENCIA`. |
| C1 / C5 · `EM PAUSA` ou `PAUSADA` | Percurso em uma dessas pausas ou em um dos dois estados de trabalho. Confirmar F4 para continuar ou F12 para retomar e finalizar se tudo estiver conferido. | A fila ignora as pausas. Enviar `RetomarPausa: true` e a versão da pausa somente após confirmação em pausa. Se mudou, renovar a consulta e a confirmação. |
| C2 · Trabalho em curso | F5 registra observação. No estágio próprio `CONFERINDO`, bipar ou usar F7 para completar os saldos do carrinho. F8 exclui as leituras ativas do carrinho. | Validar produto, unidade e demanda por carrinho. As leituras canceladas CA ficam fora dos totais. |
| C3 · Estágio `CONFERINDO` | Salvar com demanda atendida ou cancelar inclusive vazio ou parcial | Salvar deixa o estágio `CONFERIDO` e as leituras em FN. Cancelar devolve o cadastro a `SEPARADO` para nova conferência. O documento continua aberto. |
| C4 · Carrinhos `CONFERIDO` | Agrupar com documento e percurso em trabalho. Desagrupar exige o vínculo exato. | Origem passa a `AGRUPADO`, cadastro da origem fica livre e destino permanece conferido. As leituras ficam na origem. Desagrupar desfaz o vínculo e restaura a origem conferida. |
| C5 · Todos os carrinhos conferidos ou agrupados | F12 explícito valida vínculos, demanda e FN por carrinho, produto e unidade. Carrinho vazio ou diferença impede concluir. | Documento e percurso passam a `CONFERIDO` com recibo. Nem o último F10 nem o saldo zero encerram a conferência. |

## Cancelamento da separação pelo ERP

**S7.** Somente o ERP solicita o cancelamento do documento. Um estágio SE salvo, inclusive agrupado, impede cancelar. Se reaberto pelo F6, deixa de contar como salvo. O cancelamento individual de um carrinho não comprova cancelamento do documento.

```mermaid
flowchart TD
  A[Reserva do ERP por até 10 segundos] --> B[Bloquear leitor, edição e novos envios]
  B --> C{Aviso ou reconexão}
  C -->|CANCELADA confirmada| D[Somente consulta e conciliação]
  C -->|Liberação, expiração ou reconexão| E[Consultar servidor, empresa e documento atuais]
  E --> F{Resposta atual e exata?}
  F -->|Erro, ausente ou antiga| G[Manter bloqueio e reconsultar pela faixa]
  G --> E
  F -->|Sim| H{Situação e bloqueio}
  H -->|CANCELADA| D
  H -->|Reserva ativa| B
  H -->|Outra situação sem edição| D
  H -->|Livre e AGUARDANDO ou SEPARANDO| I[Revalidar a ação, operador e percurso]
```

O fim do prazo apenas dispara a consulta. O coletor também verifica a reserva na entrada e antes de enviar alterações, inclusive as que já aguardavam envio. Uma resposta atrasada de outra sessão não libera a edição. Se uma operação já saiu da estação, apure a decisão do servidor. Preserve o histórico e as pendências.

## Se a conexão cair

1. Pare de bipar e de movimentar produtos. Anote empresa, documento, carrinho, percurso, estágio, usuário e, se disponível, UUID da operação.
2. Reabra o mesmo processo com o mesmo operador, preferencialmente na estação e no perfil originais. Preserve os arquivos de pendência. Aguarde a consulta do estado e a atualização das grades.
3. Siga a linha correspondente. Um aviso ausente, uma tela antiga ou um tempo esgotado não comprovam falha. Nunca reconstrua ou reenvie automaticamente a gravação.

| Operação | Evidência necessária para continuar |
| --- | --- |
| S1 / S3 · F4 ou F6 da separação | Reler o documento, percurso, cadastro e estágio exato. No F6, confirmar a conversão FN para SP e a preservação das QE. |
| S2 / S8 · Bipagem, registro ou correção da falta | Resolver pelo UUID somente se faltar a decisão. Após outra queda com decisão salva, repetir somente consultas. Conferir o saldo atual, a cobertura da falta e as grades antes de liberar a pendência. O recibo histórico não garante o total atual. |
| S2 / S5 · F7, F8, salvar ou cancelar SE | Resolver a tentativa original pelo UUID. Após a decisão, conferir leituras, saldos e, quando aplicável, auditoria e fechamento. Ao salvar ou cancelar, exigir [prova estável ou arquivamento auditado pelo ERP](contratos/finalizacao-separacao.md#prova-de-recuperação-por-uuid). Na lixeira de QE, exigir [prova do cancelamento e saldo atual](contratos/excluir-cancelar-item.md#comprovação-da-exclusão-de-qe). |
| S4 · F11 | Resolver a operação e abrir o plano de revisão. Conferir retiradas já registradas. Se a reserva estiver em outra estação, aguardar ou pedir supervisão. Com plano comprovado, alterado e com sobras, `PodeRevisar=false` adia a revisão sem travar F5 e carrinhos livres. Não repetir retiradas. |
| S6 · F12 SE ou fechamento automático | Consultar o recibo do documento e o percurso original. O fechamento automático tem UUID próprio. Verificar separadamente a autoria e o efeito no carrinho. |
| S7 · Reserva ERP | Reconsultar pela faixa. Somente resposta atual com `Bloqueado=false` e situação editável permite voltar às validações da ação. |
| C1 / C5 · F4 ou F12 CO | Resolver o UUID e validar estágio ou recibo e grades antes de **Li e conferi**. Sem as cópias locais, pedir supervisão. A ausência no histórico recente é inconclusiva. |
| C2 · Leituras CO | Resolver o comando persistido e reler o estágio. Para F5, consultar os textos gravados antes de editar. |
| C3 / C4 · Salvar, cancelar ou agrupar CO | Conferir estágio, leituras, cadastro, auditoria ou vínculos. A lista de confirmação de salvamento e cancelamento fica em memória e se perde ao encerrar o aplicativo. Após reinício, revisar o histórico. |

Se o servidor selou a tentativa como não aplicada, confira os dados atuais e só então faça nova confirmação, com novo UUID, se ainda necessária. Se a decisão for desconhecida ou houver divergência, mantenha o bloqueio e solicite revisão. Não apague a pendência para liberar a tela.

## Rastreabilidade

Os índices de [separação](implementacoes/separacao.md) e [conferência](implementacoes/conferencia.md) usam os mesmos identificadores desta tabela e apontam para o código de cada ação.

Para o conjunto completo do desktop **1.3.0+31**, use todas as instâncias da API atualizadas e a base migrada pelo menos até **V000055**. A [V000056](https://github.com/cesar-carlos/data7-expedicao-node/blob/main/docs/socket/abertura-conferencia.md) otimiza o F4. A correção da ordenação do desktop independe dessa otimização.

Os números remetem às [regras oficiais do servidor na V56](https://github.com/cesar-carlos/data7-expedicao-node/blob/main/docs/expedicao/regras.md). As regras 1–6 tratam das chaves e responsabilidades, 12–18 das consultas e gravações e 23–27 das proteções comuns.

A tabela indica a migração que introduziu a garantia descrita quando há um marco documentado. Esses marcos isolados não bastam para instalar o coletor atual. Os testes exercitam o desktop com dados controlados. Autorização SQL, fila, transações e migrações exigem validação no servidor.

| Regra e contrato | Regras oficiais | Requisito ou marco do servidor | Testes do coletor |
| --- | --- | --- | --- |
| S1 · [Início e setor](contratos/consultas.md#f4-da-separação) | 41, 66–69 | API com `separacao.iniciar` e validação de vínculo, base de referência V55 | [Início e reserva](../test/src/service/percurso_separacao_test.dart) |
| S2 · [Bipagem](contratos/bipagem-separacao.md) e [lotes](separacao/f7-f8-por-setor.md) | 54–57 | V51 para bipagem, V28 para remoções e V29 para resolução dos lotes | [Leitor](../test/src/app/app_scan_quantidade_test.dart), [F7 e F8](../test/src/service/separar_tudo_test.dart), [pendências](../test/src/service/pendencia_leitura_test.dart) |
| S3 · [Reabertura](separacao/separacao_estoque_documentation.md#reabrir-ou-cancelar-um-carrinho) | 42 | V27 para histórico do ciclo de edição | [F6 e FN para SP](../test/src/service/percurso_separacao_test.dart) |
| S4 · [Recuperação e supervisão](contratos/recuperar-carrinho.md) | 43–44 | V30 para decisão, V31 para plano e ciência, V32 para reserva | [Dois fluxos](../test/src/pages/separar/recuperar_carrinho_test.dart), [quantidades](../test/src/service/separacao_recuperacao_quantidade_test.dart) |
| S5 · [Salvar](contratos/salvamento-carrinho.md) e [cancelar](contratos/cancelamento-carrinho.md) | 7–11, 63–65 | V29 para resolução do UUID | [Confirmações](../test/src/pages/separarado_carrinhos/separarado_carrinhos_controller_test.dart), [recuperação](../test/src/service/recuperacao_operacao_carrinho_test.dart) |
| S6 · [Fechamento explícito e automático](contratos/finalizacao-separacao.md) | 7–11, 63–65 | V26 e API com recibo automático | [Finalização](../test/src/pages/separar/finalizar_separacao_test.dart), [reconexão](../test/src/pages/separar/reconexao_separacao_test.dart) |
| S7 · [Reserva ERP](contratos/listen-situacao.md#cancelamento-da-separação-pelo-erp) | 70–77 | V46 para avisos persistentes. Desde V49, ERP usa `Expedicao.AssumirCancelamentoSeparacao` | [Bloqueio](../test/src/pages/separar/cancelamento_erp_test.dart), [liberação](../test/src/pages/separar/cancelamento_erp_reconexao_test.dart) |
| S8 · [Falta](feature/falta-estoque/regras.md) | 28–40 | V15 para correção e V51 para resolução de registro e correção | [F9](../test/src/service/separacao_falta_estoque_service_test.dart), [quantidades](../test/src/model/falta_estoque_quantidade_test.dart) |
| C1 · [Abertura e pausa](contratos/consultas.md#f4-da-conferência) | 45–46, 78–87 | V53 para responsabilidade, V54 para resolução de F4 | [Consulta e ordenação](../test/src/service/conferencia_situacao_carrinho_service_test.dart), [retomada](../test/src/pages/conferencia/reconexao_conferencia_test.dart) |
| C2 · [F5, leituras e lotes](contratos/leituras-conferencia.md) | 19–22, 78–87 | V53 | [Registro e observação](../test/src/service/leitura_conferencia_test.dart) |
| C3 · [Salvar](contratos/salvamento-conferencia.md) e [cancelar](contratos/cancelamento-conferencia.md) | 51–53, 58–60 | V22 para salvar e V24 para cancelar | [Recibos e auditoria](../test/src/service/salvamento_conferencia_test.dart), [grade](../test/src/pages/conferido_carrinhos/conferido_carrinhos_controller_test.dart) |
| C4 · [Agrupamento](contratos/agrupar-carrinho.md) | 47–50 | V21 | [Vínculos](../test/src/service/carrinho_agrupamento_recovery_test.dart), [grade](../test/src/pages/carrinho_agrupar/carrinhos_agrupar_grid_controller_test.dart) |
| C5 · [F12](contratos/finalizacao-conferencia.md) e [supervisão](conferencia/README.md#consultar-de-outra-estação) | 61–62, 84 | V25 para recibo, V54 para resolução e V55 para histórico detalhado | [Finalização](../test/src/pages/conferir/finalizar_conferencia_test.dart), [histórico](../test/src/pages/conferir/operacoes_conferencia_test.dart) |

Para executar os testes relacionados, na raiz do projeto use `flutter test test/src/service test/src/pages test/src/model test/src/app`. Complete a verificação com o [roteiro Windows](validacao-windows.md). Ao mudar uma regra, atualize a linha correspondente, o contrato, o exemplo operacional e o teste que reproduz a decisão.
