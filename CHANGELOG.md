# Histórico do coletor Windows

## Ainda não publicado

- Após bipar, o desktop consulta o saldo do produto no servidor. Avisos de outros percursos ou estágios não entram no carrinho aberto.
- A validação da bipagem segue os limites da V51. Tentativas antigas comprovadamente fora desses limites são arquivadas para conferência sem reenvio.

- A bipagem individual e o F9 preservam a tentativa até a confirmação, mesmo após reiniciar o aplicativo. O desktop resolve o UUID sem repetir a gravação. Requer servidor com V000051.
- Avisos repetidos de registro, correção e exclusão de falta de outra sessão deixam de disparar releituras redundantes.

- A bipagem da separação preserva até 14 dígitos inteiros e quatro casas decimais. Conversões inexatas são recusadas. As grades e a sugestão do F9 usam o saldo exato.
- Registro, correção e exclusão de falta em outra estação atualizam o documento e os carrinhos abertos da mesma separação.

- A liberação da reserva do ERP mantém a separação em consulta quando o documento está pausado ou encerrado. A bipagem e os atalhos de alteração do carrinho exigem uma separação em andamento. A revisão física de recuperações F11 continua disponível.

## [1.3.0+28](https://github.com/cesar-carlos/expedicao/releases/tag/v1.3.0%2B28) · 18/12/2026

- O F4 usa `separacao.iniciar` para iniciar o documento e seu percurso em uma transação. A abertura exige recibo válido e releitura dos dois registros. Operadores com setor positivo precisam estar vinculados ao setor na separação.
- O desktop consulta a reserva do ERP antes de gravar, mesmo se perder o aviso. Avisos repetidos não reiniciam o prazo e o cancelamento confirmado na mesma conexão prevalece sobre respostas fora de ordem.

- Durante a reserva de 10 segundos do ERP, a separação e o carrinho ficam em consulta. O desktop confirma a liberação no servidor. Se a consulta falhar, clique na faixa para tentar novamente. Requer servidor com `separacao.cancelamento.consulta`.

- O [cancelamento da separação pelo ERP](docs/contratos/listen-situacao.md#cancelamento-da-separação-pelo-erp) bloqueia a edição e a bipagem, inclusive no carrinho aberto. O desktop atualiza as grades e detecta o cancelamento ao reconectar se o aviso não chegou.

## [1.3.0+27](https://github.com/cesar-carlos/expedicao/releases/tag/v1.3.0%2B27) · 17/12/2026

- O instalador verifica novamente o destino e a cópia de segurança antes de cada substituição. Uma divergência interrompe as próximas cópias. Feche os módulos e repita a instalação antes de usar o coletor.
- A reinstalação aceita as pastas `som` e `Backups` do coletor, inclusive depois de um backup interrompido.
- O ZIP inclui [instruções de atualização em pasta nova](tool/LEIA-ME-ANTES-DE-ATUALIZAR.txt). A extração sobre arquivos existentes pode sobrescrever personalizações.

## [1.3.0+26](https://github.com/cesar-carlos/expedicao/releases/tag/v1.3.0%2B26) · 17/12/2026

- O instalador e o ZIP incluem os [seis sons compartilhados do Data7](docs/versoes.md#sons-compartilhados-do-data7) em `som`, ao lado do executável. Os sons internos do Flutter continuam separados.
- Ao detectar `C:\Data7\bin\Data7.exe`, o instalador mantém os sons em `C:\Data7\Expedicao\som` mesmo que o coletor esteja em outra pasta. As cópias de segurança distinguem as personalizações dos dois locais.
- A instalação aceita um destino que contém apenas a subpasta `som`. A desinstalação preserva os WAV, os demais arquivos dessa pasta e os backups.

## [1.3.0+25](https://github.com/cesar-carlos/expedicao/releases/tag/v1.3.0%2B25) · 17/12/2026

- O Inno Setup aceita uma pasta nova, vazia ou reconhecida como instalação do coletor. A validação também vale no modo silencioso.
- Antes de substituir um arquivo personalizado, o instalador [salva e verifica uma cópia](docs/versoes.md#backup-e-restauração). Uma falha no backup interrompe a atualização antes da substituição.
- O desinstalador confere o SHA-256 dos arquivos do pacote atual. Preserva arquivos modificados, extras e backups.
- O [teste integrado](docs/validacao-windows.md#testar-atualizações-do-inno-setup) cobre destino incorreto, personalização somente leitura, falha de backup, reinstalação e alteração após a instalação.

## [1.3.0+24](https://github.com/cesar-carlos/expedicao/releases/tag/v1.3.0%2B24) · 17/12/2026

- Ao atualizar na mesma pasta, o Inno Setup remove os 11 recursos originais do build 22 que ficaram fora do build 23. Funciona tanto na atualização direta quanto em estações que já passaram pelo build 23.
- A limpeza confere caminho e SHA-256. Preserva arquivos extras e cópias personalizadas dos recursos obsoletos. O desinstalador usa a lista do pacote atual.
- O empacotamento exclui o manifesto de teste do Flutter com caminhos locais. O [guia de atualização](docs/versoes.md#limpeza-durante-a-atualização) explica como instalar o pacote e validar a limpeza.

## [1.3.0+23](https://github.com/cesar-carlos/expedicao/releases/tag/v1.3.0%2B23) · 17/12/2026

- A distribuição para Windows x64 oferece apenas o instalador Inno Setup e o ZIP portátil, cada um com o respectivo SHA-256.
- O pacote inclui somente as imagens e os sons usados pelo coletor. A limpeza removeu 11 recursos, inclusive um logotipo duplicado.
- O [guia de versões](docs/versoes.md) explica como atualizar uma pasta existente e o [contrato HTTP](docs/contratos/consulta-http.md) descreve as duas consultas do desktop. Os requisitos do servidor permanecem os da versão 1.3.0+22.

## [1.3.0+22](https://github.com/cesar-carlos/expedicao/releases/tag/v1.3.0%2B22) · 17/12/2026

**Antes de atualizar**, confirme a V000032 e os eventos do servidor para os dois fluxos do F11. Siga o [roteiro de validação](docs/validacao-windows.md).

- O coletor verifica a versão ao abrir e exibe o número completo no rodapé. A empresa pode recomendar uma atualização ou exigir uma versão mínima. Consulte o [guia de versões](docs/versoes.md).
- O F11 permite iniciar a separação e recuperar itens de um carrinho cancelado. A grade mostra o que recuperar, ajustar ou retirar. A retomada preserva o progresso por produto e o aviso do supervisor até a leitura.
- F7 e F8 respeitam o setor do operador na separação. A reabertura pelo F6 e a retomada após perda de conexão conferem o resultado no servidor.
- Abertura, agrupamento, salvamento e cancelamento na conferência usam operações transacionais. O F12 dos dois documentos consulta recibos depois de uma queda.
- As confirmações informam as quantidades e os diálogos consecutivos mantêm os botões e atalhos disponíveis.
- Instalador Inno Setup em português para Windows x64, com pasta padrão `C:\Data7\Expedicao`, destino editável e substituição dos arquivos do pacote. Há também um ZIP portátil e os arquivos SHA-256.

## [1.2.11+21](https://github.com/cesar-carlos/expedicao/releases/tag/v1.2.11%2B21) · 12/12/2026

Cancelamento transacional do carrinho de separação e validação de versão na exclusão de uma falta.

## [1.2.10+20](https://github.com/cesar-carlos/expedicao/releases/tag/v1.2.10%2B20) · 12/12/2026

Registro de falta de estoque pelo F9 disponível em produção.

## [1.2.9+19](https://github.com/cesar-carlos/expedicao/releases/tag/v1.2.9%2B19) · 12/12/2026

Pacote para Windows x64.
