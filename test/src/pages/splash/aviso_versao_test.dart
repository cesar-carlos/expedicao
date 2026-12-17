import 'dart:async';

import 'package:app_expedicao/src/app/app_api_file_init.dart';
import 'package:app_expedicao/src/app/app_client_http.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/api_server_model.dart';
import 'package:app_expedicao/src/model/versao_app.dart';
import 'package:app_expedicao/src/pages/splash/splash_controller.dart';
import 'package:app_expedicao/src/pages/splash/splash_page.dart';
import 'package:app_expedicao/src/pages/splash/widget/aviso_versao.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Socket extends AppSocketConfig {
  int inicios = 0;
  @override
  bool get startSocketOnInit => false;
  @override
  Future<bool> ensureStarted({Duration timeout = const Duration(seconds: 15)}) {
    inicios++;
    return Completer<bool>().future;
  }
}

class _Api extends Fake implements AppClientHttp {
  int chamadas = 0;
  String? nome;
  @override
  Future<Response<T>> get<T>(String endPoint) async {
    chamadas++;
    if (nome == null) throw TimeoutException('rede');
    final linhas = [
      if (nome!.isNotEmpty)
        {
          'CodVersaoApp': 1,
          'NomeApp': nome,
          'Ativo': 'S',
          'Versao': '1.3.0+23',
        },
    ];
    return Response<T>(
      requestOptions: RequestOptions(path: endPoint),
      data: {
        'page': 1,
        'limit': 1500,
        'total': linhas.length,
        'data': linhas,
      } as T,
    );
  }
}

void main() {
  late _Api api;
  late _Socket socket;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppApiFileInit.setConfg(
      ApiServerModel(hostServer: 'localhost', port: '1234'),
    );
    PackageInfo.setMockInitialValues(
      appName: 'app_expedicao',
      packageName: 'app_expedicao',
      version: '1.3.0',
      buildNumber: '22',
      buildSignature: '',
    );
    api = _Api();
    socket = _Socket();
    Get.put<AppSocketConfig>(socket);
    Get.put<AppClientHttp>(api);
    Get.lazyPut<SplashController>(() => SplashController());
  });
  tearDown(Get.reset);

  Future<void> abrir(WidgetTester tester) async {
    await tester.pumpWidget(const GetMaterialApp(home: SplashPage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
  }

  testWidgets('F12 aceita a atualização opcional uma única vez', (
    tester,
  ) async {
    api.nome = 'app_expedicao';
    await abrir(tester);
    expect(find.text('Versão instalada: 1.3.0+22'), findsOneWidget);
    expect(find.text('Continuar'), findsOneWidget);
    expect(socket.inicios, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    expect(socket.inicios, 1);
    expect(api.chamadas, 1);
  });
  testWidgets(
    'erro e versão obrigatória não permitem avançar até nova consulta válida',
    (tester) async {
      await abrir(tester);
      expect(find.text('Configurar API'), findsOneWidget);
      api.nome = 'app_expedicao.minima';
      await tester.tap(find.text('Verificar novamente'));
      await tester.pumpAndSettle();
      expect(find.text('Atualização obrigatória'), findsOneWidget);
      expect(find.text('Continuar'), findsNothing);
      expect(find.text('Abrir downloads'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.f12);
      await tester.pumpAndSettle();
      expect(socket.inicios, 0);
      api.nome = '';
      await tester.tap(find.text('Verificar novamente'));
      await tester.pump();
      expect(api.chamadas, 4);
      expect(socket.inicios, 1);
    },
  );
  testWidgets('ESC encerra a tela de bloqueio sem liberar o documento', (
    tester,
  ) async {
    var fechou = false;
    await tester.pumpWidget(
      MaterialApp(
        home: AvisoVersao(
          instalada: VersaoApp.parse('1.3.0+22'),
          politica: PoliticaVersao(minima: VersaoApp.parse('1.4.0')),
          responder: () => fail('avançou'),
          configurar: () => fail('configurou'),
          sair: () => fechou = true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(fechou, isTrue);
  });
}
