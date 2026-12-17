import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:app_expedicao/src/app/app_color.dart';
import 'package:app_expedicao/src/model/versao_app.dart';

class AvisoVersao extends StatefulWidget {
  final VersaoApp? instalada;
  final PoliticaVersao? politica;
  final VoidCallback responder;
  final VoidCallback configurar;
  final VoidCallback sair;

  const AvisoVersao({
    super.key,
    required this.instalada,
    required this.politica,
    required this.responder,
    required this.configurar,
    required this.sair,
  });

  @override
  State<AvisoVersao> createState() => _AvisoVersaoState();
}

class _AvisoVersaoState extends State<AvisoVersao> {
  static const _releases = 'https://github.com/cesar-carlos/expedicao/releases';
  bool _mostrarLink = false;

  Future<void> _abrir() async {
    try {
      if (await launchUrl(
        Uri.parse(_releases),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // O operador ainda pode copiar o endereço se não houver navegador.
    }
    if (mounted) setState(() => _mostrarLink = true);
  }

  @override
  Widget build(BuildContext context) {
    final regra = widget.politica;
    final instalada = widget.instalada;
    final falha = regra == null || instalada == null;
    final obrigatoria = !falha && regra.bloqueia(instalada);
    final titulo = falha
        ? 'Não foi possível verificar a versão'
        : obrigatoria
        ? 'Atualização obrigatória'
        : 'Atualização disponível';
    final mensagem = falha
        ? instalada == null
              ? 'Não foi possível ler a versão do aplicativo. Reinstale o coletor ou procure o suporte.'
              : 'Verifique a conexão e a configuração da API. Para entrar, tente consultar a versão novamente.'
        : obrigatoria
        ? 'Este servidor exige a versão ${regra.minima} ou superior. Feche o coletor e instale a atualização antes de continuar.'
        : 'A versão ${regra.disponivel} já está disponível. Você pode atualizar agora ou continuar com a versão instalada.';

    return Material(
      color: AppColor.backgroundColor,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(
                LogicalKeyboardKey.f12,
                includeRepeats: false,
              ): widget.responder,
              const SingleActivator(
                LogicalKeyboardKey.escape,
                includeRepeats: false,
              ): widget.sair,
            },
            child: Card(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 510),
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    if (instalada != null) ...[
                      const SizedBox(height: 8),
                      Text('Versão instalada: $instalada'),
                    ],
                    const SizedBox(height: 16),
                    Text(mensagem),
                    if (_mostrarLink) SelectableText(_releases),
                    const SizedBox(height: 22),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        TextButton(
                          onPressed: widget.sair,
                          child: const Text('Sair'),
                        ),
                        if (falha && instalada != null)
                          TextButton(
                            onPressed: widget.configurar,
                            child: const Text('Configurar API'),
                          )
                        else
                          OutlinedButton(
                            onPressed: _abrir,
                            child: const Text('Abrir downloads'),
                          ),
                        FilledButton(
                          autofocus: true,
                          onPressed: widget.responder,
                          child: Text(
                            falha || obrigatoria
                                ? 'Verificar novamente'
                                : 'Continuar',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
