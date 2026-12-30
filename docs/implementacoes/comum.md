# Infraestrutura, interface e distribuição

Abra apenas a linha relacionada ao ajuste. Para um evento específico, consulte também o contrato da operação em [SE](separacao.md) ou [CO](conferencia.md).

| Ajuste | Referência | Entrada no código | Teste inicial |
| --- | --- | --- | --- |
| Perfil SE e CO | [Empresa e operador](../contratos/consultas.md#perfil-do-operador) | [Entrada](../../lib/src/pages/splash/splash_controller.dart) · [Validação](../../lib/src/service/usuario_service.dart) | [Perfil e reconexão](../../test/src/service/protecoes_se_test.dart) |
| Envelope, validação de `Session` e `ResponseIn` e emergência | [Socket.IO](../contratos/consulta-socket.md) · [Proteções](../contratos/protecoes-servidor.md) | [Conexão](../../lib/src/app/app_socket_config.dart) · [Emergência](../../lib/src/app/servidor_emergencia_service.dart) | [Contrato](../../test/src/app/socket_contract_test.dart) |
| Filtros e ordenação | [Where](../contratos/where.md) · [Páginas](../contratos/paginacao.md) | [Consulta](../../lib/src/model/pagination/query_builder.dart) · [Páginas](../../lib/src/model/pagination/paged_query.dart) | [Filtros](../../test/src/model/pagination/query_builder_test.dart) · [Páginas](../../test/src/model/pagination/paged_query_test.dart) |
| Avisos entre estações | [listen e allEvent](../contratos/listen-situacao.md) | [Eventos](../../lib/src/repository/socket_event_repository.dart) | [Entrega](../../test/src/repository/socket_event_dispatch_test.dart) |
| Reconexão e pendências | [Resposta perdida](../contratos/consulta-socket.md#recuperação-da-conexão-e-gravação-incerta) | [Recuperação](../../lib/src/app/socket_recovery.dart) | [Queda](../../test/src/app/socket_recovery_test.dart) · [Estações](../../test/src/app/two_collectors_recovery_test.dart) |
| Scanner e unidades | [Conversão](../contratos/conversao-unidade.md) | [Entrada](../../lib/src/app/app_scan_quantidade.dart) · [Conversão](../../lib/src/app/app_helper.dart) | [Scanner](../../test/src/app/app_scan_quantidade_test.dart) |
| Identidade na grade | [Item e sequência](../contratos/item-chave.md) | [Chaves](../../lib/src/app/app_helper.dart) | [Comparação](../../test/src/app/app_helper_grid_item_test.dart) |
| Diálogos e teclado | [Modais](../contratos/modais.md) · [Teclas](../../.cursor/rules/atalhos-teclado.mdc) | [Fechamento](../../lib/src/app/app_dialog_close.dart) | [Sobreposição](../../test/src/pages/common/dialogos_sobrepostos_test.dart) · [Sequência](../../test/src/pages/common/confirmacoes_seguidas_test.dart) |
| Erros e mensagens | [Códigos](../contratos/erros.md) | [Erro](../../lib/src/app/app_error.dart) | [Mensagem](../../test/src/app/app_error_test.dart) |
| HTTP e versão mínima | [HTTP](../contratos/consulta-http.md) · [Versões](../versoes.md) | [HTTP](../../lib/src/app/app_client_http.dart) · [Política](../../lib/src/service/controle_versao.dart) | [Versão](../../test/src/service/controle_versao_test.dart) · [Aviso](../../test/src/pages/splash/aviso_versao_test.dart) |
| Windows, Inno Setup, som e ZIP | [Distribuição](../validacao-windows.md#validar-a-distribuição) · [Compatibilidade](../README.md#antes-de-atualizar-os-coletores) | [Versão](../../pubspec.yaml) · [Instalador](../../tool/setup.iss) · [Pacote](../../tool/empacotar-windows.ps1) | [Atualização](../../tool/testar-atualizacao-windows.ps1) |
