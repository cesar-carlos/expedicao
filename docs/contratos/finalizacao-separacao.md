# F12 do documento de separação

Exige a V000026 e a versão do servidor que grava o recibo também no fechamento automático. Atualize o servidor e aplique a migração antes dos coletores. Os repositórios bloqueiam insert e update diretos das três situações finais no documento e no percurso SE antes do envio. O servidor também recusa o fechamento antigo pelo CRUD. O [F12 no carrinho](./salvamento-carrinho.md) continua em `separacao.carrinho.salvar`.

## Confirmação

Na tela de separação, o botão e o teclado compartilham uma trava desde a primeira consulta até o fim da atualização. Esc desiste no modal. O documento deve estar `SEPARANDO` com um percurso SE em `EM SEPARACAO`. O desktop confere as páginas de produtos, as quantidades físicas e faltas, os estágios e as leituras. As quantidades usam quatro casas decimais. A soma física e a de QE são comparadas separadamente por produto e unidade. Depois da confirmação, valida novamente empresa, documento, origem, percurso, carrinhos e sessão. O servidor refaz as verificações dentro da transação.

Um único pedido Socket.IO `separacao.finalizar`, prefixado pelo ID da conexão, leva `Session = socket.id`, `ResponseIn` exclusivo e uma lista `Mutation` com um objeto.

```json
[{"CodEmpresa":1,"CodSepararEstoque":2,"CodCarrinhoPercurso":9,"CodUsuario":3,"Operacao":"02e0fb08-69b7-4886-a08a-4ff5f52edac3"}]
```

Os códigos são inteiros positivos. Cada confirmação gera um UUID v4. O servidor grava o recibo na transação de fechamento e responde em `Mutation` com os mesmos campos e `Situacao`. A repetição idêntica do comando no servidor recupera o recibo sem emitir outro aviso. O desktop nunca repete a mutação automaticamente.

| Situação confirmada | Resultado |
| --- | --- |
| `SEPARADO` | Cobertura física integral |
| `SEPARADO PARCIAL` | O destino recebe somente o físico, a QE permanece registrada |
| `PENDENCIA ESTOQUE` | Falta total, sem destino vazio |

O servidor gera conferência OB ou armazenagem CP conforme a operação. Após o commit, o coletor relê o documento, o percurso, as leituras, os estágios e as grades. Não envia `separar.update` nem `carrinho.percurso.update` para concluir. O início e o F5 preservam seus contratos.

## Fechamento ao salvar ou cancelar

O operador confirma apenas o [salvamento](./salvamento-carrinho.md) ou o [cancelamento](./cancelamento-carrinho.md). Quando o último estágio aberto termina e a demanda fica coberta, o servidor valida a conclusão na transação do carrinho e grava o recibo com o operador e um UUID v4 próprio. Após o commit, emite o aviso do carrinho e `separacao.finalizar.listen`. O coletor não envia um F12 complementar.

O desktop relê a separação, o percurso SE original e `separacao.finalizar.recibo`. Com a separação aberta, a consulta deve retornar uma lista vazia. Com a separação fechada, exige exatamente um recibo válido da empresa, documento, percurso e situação observados. Também valida estágios e leituras. Um F12 concorrente pode ter concluído o documento. A autoria do salvamento ou cancelamento depende da verificação independente do estágio e dos itens originais.

Se a resposta do carrinho se perder ou a releitura falhar, o desktop guarda a verificação em memória. A recuperação exige o estágio encerrado se já recebeu confirmação do carrinho ou constatou o fechamento do documento. Na CP com físico, a armazenagem libera o cadastro e conserva o estágio salvo em `SEPARADO`. A tela que acompanhava um percurso aberto conserva sua chave até verificar o recibo mesmo quando a faixa muda antes do aviso ou ocorre uma reconexão.

## Avisos e recuperação

`separacao.finalizar.listen` usa o mesmo recibo após o commit. A tela filtra empresa e documento, trata avisos de outras sessões e avisos locais tardios e recarrega os dados. A resposta normal atualiza a origem uma vez. Um aviso antigo do F5 não pode reabrir a faixa.

Em queda de conexão ou resposta incerta, a recuperação consulta `separacao.finalizar.recibo` com a sessão atual, novo `ResponseIn` e o seguinte `Where`.

```json
[{"key":"CodEmpresa","value":1},{"key":"CodSepararEstoque","value":2}]
```

- Com documento e percurso abertos, espera `Data: []`. O operador deve revisar a tela antes de outra ação.
- Com o documento fechado, a recuperação de um envio incerto exige um único recibo compatível. Só o UUID e o autor originais confirmam sucesso local. Se outro operador finalizou, a tela reflete a situação real.
- OB total ou parcial admite avanço do percurso para conferência, pausa, embalagem, entrega e finalização. CP e pendência de estoque exigem a situação do recibo.
- Recibo ausente ou divergente na reconciliação de fechamento, percurso ambíguo ou recarga incompleta mantêm o bloqueio. Não há gravação de reparo.
- A verificação pendente fica em memória. Após reiniciar, a tela confere a situação e o percurso sem atribuir autoria. Documentos já encerrados antes da atualização podem não ter recibo. A consulta de um histórico não cria um recibo retroativo.

Os testes de serviço ficam em `test/src/service/service_socket_contract_test.dart` e o teste da tela em `test/src/pages/separar/finalizar_separacao_test.dart`.
