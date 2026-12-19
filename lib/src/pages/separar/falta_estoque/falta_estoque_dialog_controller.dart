import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:app_expedicao/src/app/app_dialog_close.dart';
import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_helper.dart';
import 'package:app_expedicao/src/app/app_raw_keyboard.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_correcao_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separar_item_consulta_model.dart';
import 'package:app_expedicao/src/model/falta_estoque_item_lookup.dart';
import 'package:app_expedicao/src/model/falta_estoque_quantidade.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/pages/common/message_dialog/message_dialog_view.dart';
import 'package:app_expedicao/src/pages/separar/grid/separar_grid_controller.dart';
import 'package:app_expedicao/src/service/separacao_falta_estoque_service.dart';

class FaltaEstoqueDialogController extends GetxController {
  FaltaEstoqueDialogController({
    required this.codUsuario,
    required this.codCarrinho,
    required this.codCarrinhoPercurso,
    required this.itemCarrinhoPercurso,
    this.codSetorEstoque,
    this._grid,
    this.temOcorrenciaLocal,
    SeparacaoFaltaEstoqueService? service,
  }) : _service = service ?? SeparacaoFaltaEstoqueService();

  final int codUsuario;
  final int codCarrinho;
  final int codCarrinhoPercurso;
  final String itemCarrinhoPercurso;
  final int? codSetorEstoque;
  final SepararGridController? _grid;
  final bool Function(ExpedicaoSepararItemConsultaModel linha)?
  temOcorrenciaLocal;
  final SeparacaoFaltaEstoqueService _service;
  final _closeGuard = DialogCloseGuard();

  late FocusNode formFocusNode;
  late FocusNode codigoFocusNode;
  late FocusNode totalFocusNode;
  late FocusNode motivoFocusNode;
  late TextEditingController codigoController;
  late TextEditingController totalController;
  late TextEditingController motivoController;

  ExpedicaoSepararItemConsultaModel? linha;
  ExpedicaoSeparacaoFaltaContextoModel? contexto;
  ExpedicaoSeparacaoFaltaCorrecaoContextoModel? contextoCorrecao;
  String? codigoErro;
  String? motivoErro;
  String? erroCarregar;
  String? _codigoValidado;
  String? _totalSugeridoContrato;
  bool carregando = false;
  bool enviando = false;
  bool _fechado = false;
  int _versaoCodigo = 0;
  int _numeroConsulta = 0;

  bool get _inativo => _fechado || _closeGuard.isClosing;

  bool _vigente(int numero, ExpedicaoSepararItemConsultaModel alvo) =>
      !_inativo && numero == _numeroConsulta && identical(linha, alvo);

  bool _mesmaLinha(int empresa, int documento, String item) {
    final alvo = linha;
    return alvo != null &&
        alvo.codEmpresa == empresa &&
        alvo.codSepararEstoque == documento &&
        AppHelper.sameGridItem(alvo.item, item);
  }

  bool _ocorrenciaExistente = false;
  bool _correcaoTentada = false;
  Future<void> _consultaAtual = Future.value();

  bool get itemValidado => linha != null;
  bool get modoCorrecao => contextoCorrecao != null;
  bool get modoLegadoComOcorrencia => jaTemOcorrencia && !modoCorrecao;
  bool get podeEditarDados =>
      itemValidado && !enviando && !modoLegadoComOcorrencia;

  String get titulo =>
      modoCorrecao ? 'Alterar falta de estoque' : 'Registrar falta';

  String get tituloProduto {
    if (linha == null) return '';
    final descricao =
        contextoCorrecao?.descricaoProduto?.trim() ??
        contexto?.descricaoProduto?.trim();
    if (descricao != null && descricao.isNotEmpty) return descricao;
    return linha!.nomeProduto;
  }

  String? get resumoSaldos {
    final correcao = contextoCorrecao;
    if (correcao != null) {
      return _resumoSaldos(
        demanda: correcao.demanda,
        fisico: correcao.fisico,
        falta: correcao.falta,
      );
    }
    final atual = contexto;
    if (atual == null) return null;
    return _resumoSaldos(
      demanda: atual.demanda,
      fisico: atual.fisico,
      falta: atual.falta,
    );
  }

  bool get jaTemOcorrencia {
    if (_ocorrenciaExistente) return true;
    if (linha != null && _detectarOcorrenciaLocal(linha!)) return true;
    final falta = contexto?.falta;
    if (falta == null) return false;
    final contrato = FaltaEstoqueQuantidade.paraContrato(falta);
    return FaltaEstoqueQuantidade.positiva(contrato);
  }

  bool _detectarOcorrenciaLocal(ExpedicaoSepararItemConsultaModel atual) {
    if (temOcorrenciaLocal != null) return temOcorrenciaLocal!(atual);
    return atual.temFaltaRegistrada;
  }

  static bool recusaPorOcorrenciaExistente(Object error) {
    final app = AppError.fromUnknown(error);
    if (app.identifier != '50090') return false;
    final n = app.userMessage.toLowerCase();
    return n.contains('já possui ocorrência') ||
        n.contains('ja possui ocorrencia') ||
        n.contains('já tem falta') ||
        n.contains('ja tem falta');
  }

  static bool recusaCorrecaoIndisponivel(Object error) {
    final app = AppError.fromUnknown(error);
    if (app.identifier == '50090') return false;
    if (app.identifier == 'NOT_FOUND') return true;
    if (app.isConnectionFailure) return true;
    final n = '${app.message} ${app.userMessage}'.toLowerCase();
    return n.contains('timeout') || n.contains('timed out');
  }

  static String _resumoSaldos({
    required String demanda,
    required String fisico,
    required String falta,
  }) {
    return 'Pedida ${FaltaEstoqueQuantidade.paraExibicao(demanda)}'
        '  ·  Separada ${FaltaEstoqueQuantidade.paraExibicao(fisico)}'
        '  ·  Falta ${FaltaEstoqueQuantidade.paraExibicao(falta)}';
  }

  SepararGridController get _gridAtual {
    return _grid ?? Get.find<SepararGridController>();
  }

  @override
  void onInit() {
    super.onInit();
    formFocusNode = FocusNode(skipTraversal: true);
    codigoFocusNode = FocusNode();
    totalFocusNode = FocusNode();
    motivoFocusNode = FocusNode();
    codigoController = TextEditingController();
    totalController = TextEditingController();
    motivoController = TextEditingController();
    codigoController.addListener(_onCodigoDigitado);
    motivoController.addListener(_onMotivoDigitado);
    _selecionarAoFocar(codigoFocusNode, codigoController);
    _selecionarAoFocar(totalFocusNode, totalController);
  }

  @override
  void onReady() {
    super.onReady();
    codigoFocusNode.requestFocus();
  }

  @override
  void onClose() {
    _fechado = true;
    codigoController.removeListener(_onCodigoDigitado);
    motivoController.removeListener(_onMotivoDigitado);
    formFocusNode.dispose();
    codigoFocusNode.dispose();
    totalFocusNode.dispose();
    motivoFocusNode.dispose();
    codigoController.dispose();
    totalController.dispose();
    motivoController.dispose();
    super.onClose();
  }

  KeyEventResult handleKeyEvent(AppRawKeyEvent event) {
    if (!isRawKeyDown(event)) return KeyEventResult.ignored;

    if (event.logicalKey == LogicalKeyboardKey.f12) {
      confirmar();
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.escape) {
      cancelar();
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      return _onEnter();
    }

    return KeyEventResult.ignored;
  }

  KeyEventResult _onEnter() {
    if (enviando) return KeyEventResult.handled;

    if (modoLegadoComOcorrencia) {
      confirmar();
      return KeyEventResult.handled;
    }

    if (motivoFocusNode.hasFocus) {
      confirmar();
      return KeyEventResult.handled;
    }

    if (totalFocusNode.hasFocus) {
      if (podeEditarDados) {
        focarObservacao();
      } else {
        confirmar();
      }
      return KeyEventResult.handled;
    }

    if (codigoFocusNode.hasFocus) {
      if (itemValidado &&
          codigoController.text.trim() == _codigoValidado &&
          podeEditarDados) {
        focarQuantidade();
        return KeyEventResult.handled;
      }
      validarCodigo();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void focarQuantidade() {
    _focarDepoisDoFrame(totalFocusNode);
  }

  void focarObservacao() {
    _focarDepoisDoFrame(motivoFocusNode);
  }

  void _focarDepoisDoFrame(FocusNode node) {
    final versao = _versaoCodigo;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_inativo || versao != _versaoCodigo || !node.canRequestFocus) return;
      node.requestFocus();
    });
  }

  void _selecionarAoFocar(FocusNode node, TextEditingController controller) {
    node.addListener(() {
      if (_fechado || !node.hasFocus) return;
      final texto = controller.text;
      if (texto.isEmpty) return;
      controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: texto.length,
      );
    });
  }

  void _onMotivoDigitado() {
    if (motivoErro == null) return;
    if (motivoController.text.trim().isEmpty) return;
    motivoErro = null;
    update();
  }

  bool validarMotivo() {
    final texto = motivoController.text.trim();
    if (texto.isEmpty || texto.length > 1000) {
      motivoErro = 'Informe a observação (1 a 1000 caracteres).';
      update();
      focarObservacao();
      return false;
    }
    motivoErro = null;
    update();
    return true;
  }

  bool _aplicarErroDeCampo(AppError error) {
    if (error.identifier != 'INVALID_PAYLOAD') return false;
    final n = error.userMessage.toLowerCase();
    if (!n.contains('motivo') &&
        !n.contains('observação') &&
        !n.contains('observacao')) {
      return false;
    }
    motivoErro = 'Informe a observação (1 a 1000 caracteres).';
    focarObservacao();
    return true;
  }

  void _onCodigoDigitado() {
    if (!itemValidado) return;
    if (codigoController.text.trim() == _codigoValidado) return;
    _versaoCodigo++;
    _numeroConsulta++;
    carregando = false;
    motivoController.clear();
    linha = null;
    contexto = null;
    contextoCorrecao = null;
    erroCarregar = null;
    codigoErro = null;
    motivoErro = null;
    _codigoValidado = null;
    _totalSugeridoContrato = null;
    _ocorrenciaExistente = false;
    _correcaoTentada = false;
    totalController.clear();
    update();
  }

  Future<void> onSubmittedCodigo(String? value) async {
    await validarCodigo();
  }

  Future<bool> validarCodigo() async {
    if (enviando) return false;

    final resultado = FaltaEstoqueItemLookup.encontrar(
      codigo: codigoController.text,
      itens: _gridAtual.itens,
      codSetorEstoque: codSetorEstoque,
      porBarras: _gridAtual.findBarCode,
    );

    if (!resultado.ok) {
      linha = null;
      contexto = null;
      contextoCorrecao = null;
      erroCarregar = null;
      codigoErro = resultado.mensagem;
      _codigoValidado = null;
      _ocorrenciaExistente = false;
      _correcaoTentada = false;
      update();
      codigoFocusNode.requestFocus();
      return false;
    }

    final versao = _versaoCodigo;
    linha = resultado.linha;
    codigoErro = null;
    _codigoValidado = codigoController.text.trim();
    _gridAtual.highlightItem(linha!.item, scrollMain: false);

    if (_detectarOcorrenciaLocal(linha!)) {
      _ocorrenciaExistente = true;
      contexto = null;
      erroCarregar = null;
      carregando = false;
      update();
      await _carregarContextoCorrecao();
      if (_inativo || versao != _versaoCodigo) return false;
      if (modoCorrecao) focarQuantidade();
      return true;
    }

    _sugerirTotalDaLinha();
    update();
    focarQuantidade();
    await carregarContexto();
    return !_inativo && versao == _versaoCodigo;
  }

  Future<void> carregarContexto() async {
    final atual = linha;
    if (atual == null) return;

    if (_ocorrenciaExistente || _detectarOcorrenciaLocal(atual)) {
      _ocorrenciaExistente = true;
      erroCarregar = null;
      carregando = false;
      update();
      await _carregarContextoCorrecao();
      return;
    }

    final consulta = _consultarContexto(atual);
    _consultaAtual = consulta;
    await consulta;
  }

  Future<void> carregarContextoCorrecao() async {
    await _carregarContextoCorrecao(forcar: true);
  }

  Future<void> _carregarContextoCorrecao({bool forcar = false}) async {
    final atual = linha;
    if (atual == null) return;
    if (_correcaoTentada && !forcar) return;

    final consulta = _consultarContextoCorrecao(atual);
    _consultaAtual = consulta;
    await consulta;
  }

  Future<void> _consultarContexto(
    ExpedicaoSepararItemConsultaModel atual,
  ) async {
    final numero = ++_numeroConsulta;
    carregando = true;
    erroCarregar = null;
    _ocorrenciaExistente = false;
    contexto = null;
    update();

    try {
      final carregado = await _service.consultar(
        codEmpresa: atual.codEmpresa,
        codSepararEstoque: atual.codSepararEstoque,
        item: atual.item,
        codUsuario: codUsuario,
        codSetorEstoque: codSetorEstoque,
      );
      if (!_vigente(numero, atual)) return;
      contexto = carregado;
      _sugerirTotalDoContexto();
      carregando = false;
      _ocorrenciaExistente = false;
      update();
    } catch (e) {
      if (!_vigente(numero, atual)) return;
      carregando = false;
      if (recusaPorOcorrenciaExistente(e)) {
        _ocorrenciaExistente = true;
        erroCarregar = null;
        update();
        await _carregarContextoCorrecao();
        return;
      }
      erroCarregar = AppError.display(e);
      update();
    }
  }

  Future<void> _consultarContextoCorrecao(
    ExpedicaoSepararItemConsultaModel atual,
  ) async {
    final numero = ++_numeroConsulta;
    carregando = true;
    erroCarregar = null;
    update();

    try {
      final carregado = await _service.consultarCorrecao(
        codEmpresa: atual.codEmpresa,
        codSepararEstoque: atual.codSepararEstoque,
        item: atual.item,
        codUsuario: codUsuario,
        codSetorEstoque: codSetorEstoque,
      );
      if (!_vigente(numero, atual)) return;
      _correcaoTentada = true;
      if (!carregado.correspondeA(
        codEmpresa: atual.codEmpresa,
        codSepararEstoque: atual.codSepararEstoque,
        item: atual.item,
      )) {
        contextoCorrecao = null;
        carregando = false;
        update();
        return;
      }
      contextoCorrecao = carregado;
      if (motivoController.text.isEmpty && carregado.motivo != null) {
        motivoController.text = carregado.motivo!;
      }
      _sugerirTotalDaCorrecao();
      carregando = false;
      update();
    } catch (e) {
      if (!_vigente(numero, atual)) return;
      _correcaoTentada = true;
      contextoCorrecao = null;
      carregando = false;
      if (!recusaCorrecaoIndisponivel(e)) {
        erroCarregar = AppError.display(e);
      }
      update();
    }
  }

  void _sugerirTotalDaLinha() {
    final atual = linha;
    if (atual == null) return;
    if (atual.saldoEscala4 > 0) {
      _aplicarSugestao(FaltaEstoqueQuantidade.deEscala4Int(atual.saldoEscala4));
    }
  }

  void _sugerirTotalDoContexto() {
    final atual = contexto;
    if (atual == null) return;
    _aplicarSugestao(
      FaltaEstoqueQuantidade.restante(atual.demanda, atual.fisico),
    );
  }

  void _sugerirTotalDaCorrecao() {
    final atual = contextoCorrecao;
    if (atual == null) return;
    _aplicarSugestao(FaltaEstoqueQuantidade.paraContrato(atual.falta));
  }

  void _aplicarSugestao(String? restoContrato) {
    if (restoContrato == null || restoContrato.isEmpty) return;
    final atual = FaltaEstoqueQuantidade.paraContrato(totalController.text);
    // Uma resposta atrasada não deve substituir uma entrada inválida
    // pelo saldo total e permitir gravar uma quantidade diferente.
    if (atual.isEmpty && totalController.text.trim().isNotEmpty) return;
    final usuarioEditou =
        FaltaEstoqueQuantidade.positiva(atual) &&
        atual != _totalSugeridoContrato;
    if (usuarioEditou) return;
    totalController.text = FaltaEstoqueQuantidade.paraExibicao(restoContrato);
    _totalSugeridoContrato = restoContrato;
    if (totalFocusNode.hasFocus) {
      totalController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: totalController.text.length,
      );
    }
  }

  void cancelar() {
    if (enviando) return;
    _closeGuard.close(result: false, context: formFocusNode.context);
  }

  Future<void> confirmar() async {
    if (enviando || _inativo) return;
    final versao = _versaoCodigo;
    bool interromper() => _inativo || enviando || versao != _versaoCodigo;

    if (carregando) {
      await _consultaAtual;
      if (interromper() || carregando) return;
    }

    if (!itemValidado) {
      final ok = await validarCodigo();
      if (!ok || interromper() || carregando) return;
    }

    if (modoCorrecao) {
      await _confirmarCorrecao();
      return;
    }

    if (jaTemOcorrencia) {
      if (!_correcaoTentada) {
        await _carregarContextoCorrecao();
        if (interromper() || carregando) return;
        if (modoCorrecao) {
          await _confirmarCorrecao();
          return;
        }
      }
      await _encerrarPorOcorrenciaExistente();
      return;
    }

    if (contexto == null) {
      await carregarContexto();
      if (interromper() || carregando) return;
      if (modoCorrecao) {
        await _confirmarCorrecao();
        return;
      }
      if (jaTemOcorrencia) {
        await _encerrarPorOcorrenciaExistente();
        return;
      }
      if (contexto == null) {
        await _mostrarErro(
          erroCarregar ??
              AppError(
                '[50090] Não foi possível carregar o contexto da falta.',
              ),
        );
        return;
      }
    }

    final registro = contexto!;
    if (!_mesmaLinha(
      registro.codEmpresa,
      registro.codSepararEstoque,
      registro.item,
    )) {
      await _mostrarErro(AppError('Item alterado. Valide o código novamente.'));
      return;
    }
    if (!validarMotivo()) return;

    enviando = true;
    update();

    try {
      await _service.registrar(
        contexto: registro,
        totalDisplay: totalController.text,
        motivo: motivoController.text,
        codUsuario: codUsuario,
        codSetorEstoque: codSetorEstoque,
        codCarrinho: codCarrinho,
        codCarrinhoPercurso: codCarrinhoPercurso,
        itemCarrinhoPercurso: itemCarrinhoPercurso,
      );
      if (_inativo) return;
      _closeGuard.close(result: true, context: formFocusNode.context);
    } catch (e) {
      if (_inativo) return;
      final error = AppError.fromUnknown(e);
      enviando = false;
      if (Get.isRegistered<AppSocketConfig>() &&
          Get.find<AppSocketConfig>().recovery.blocksMutation) {
        await _mostrarErro(error);
        if (!_inativo) cancelar();
        return;
      }
      if (_aplicarErroDeCampo(error)) {
        update();
        return;
      }
      update();

      if (error.identifier == '50092') {
        await carregarContexto();
        await _mostrarErro(error);
        return;
      }

      await _mostrarErro(error);
    }
  }

  Future<void> _confirmarCorrecao() async {
    final atual = contextoCorrecao;
    if (atual == null) {
      await _encerrarPorOcorrenciaExistente();
      return;
    }

    if (!_mesmaLinha(atual.codEmpresa, atual.codSepararEstoque, atual.item)) {
      await _mostrarErro(AppError('Item alterado. Valide o código novamente.'));
      return;
    }
    final novoTotal = FaltaEstoqueQuantidade.paraContrato(totalController.text);
    final totalAtual = FaltaEstoqueQuantidade.paraContrato(atual.falta);
    if (novoTotal == totalAtual) {
      _closeGuard.close(result: false, context: formFocusNode.context);
      return;
    }

    if (!validarMotivo()) return;

    enviando = true;
    update();

    try {
      await _service.corrigir(
        contexto: atual,
        totalDisplay: totalController.text,
        motivo: motivoController.text,
        codUsuario: codUsuario,
        codSetorEstoque: codSetorEstoque,
      );
      if (_inativo) return;
      _closeGuard.close(result: true, context: formFocusNode.context);
    } catch (e) {
      if (_inativo) return;
      final error = AppError.fromUnknown(e);
      enviando = false;
      if (Get.isRegistered<AppSocketConfig>() &&
          Get.find<AppSocketConfig>().recovery.blocksMutation) {
        await _mostrarErro(error);
        if (!_inativo) cancelar();
        return;
      }
      if (_aplicarErroDeCampo(error)) {
        update();
        return;
      }
      update();

      if (error.identifier == '50092') {
        contextoCorrecao = null;
        _correcaoTentada = false;
        await _carregarContextoCorrecao(forcar: true);
        await _mostrarErro(error);
        return;
      }

      await _mostrarErro(error);
    }
  }

  Future<void> _encerrarPorOcorrenciaExistente() async {
    if (_fechado || _closeGuard.isClosing) return;
    _closeGuard.close(result: false, context: formFocusNode.context);
  }

  Future<void> _mostrarErro(Object error) async {
    if (_inativo) return;
    final context = formFocusNode.context ?? Get.context;
    if (context == null) return;
    await MessageDialogView.showError(context: context, error: error);
  }
}
