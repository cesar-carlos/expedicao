import 'package:get/get.dart';

class AppEventState extends GetxController {
  bool _canCloseWindow = true;
  final _dialogos = <Object, bool>{};

  bool get canCloseWindow =>
      _dialogos.isEmpty ? _canCloseWindow : _dialogos.values.last;
  set canCloseWindow(bool value) => _canCloseWindow = value;

  bool abrirDialogo(Object chave, bool permiteFecharJanela) {
    if (_dialogos.containsKey(chave)) return false;
    _dialogos[chave] = permiteFecharJanela;
    return true;
  }

  void fecharDialogo(Object chave) => _dialogos.remove(chave);
}
