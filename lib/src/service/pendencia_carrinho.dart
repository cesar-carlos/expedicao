import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../app/app_error.dart';
import '../model/expedicao_carrinho_percurso_estagio_model.dart';
import '../model/expedicao_separacao_item_model.dart';
import '../model/expedicao_separar_consulta_model.dart';
import 'recuperacao_operacao_carrinho.dart';

/// Uma confirmação por servidor, empresa, operador e separação.
/// Guarda apenas os dados de conferência. Não há envelope para reenvio.
class PendenciaCarrinho {
  final String servidor;
  final ExpedicaoSepararConsultaModel documento;
  final int usuario;
  final File _arquivo;

  PendenciaCarrinho._(
    this.servidor,
    this.documento,
    this.usuario,
    this._arquivo,
  );

  factory PendenciaCarrinho({
    required String servidor,
    required ExpedicaoSepararConsultaModel documento,
    required int usuario,
    Directory? diretorio,
  }) {
    return PendenciaCarrinho._(
      servidor,
      documento,
      usuario,
      ArquivoPendencia.base(
        servidor,
        documento.codEmpresa,
        documento.codSepararEstoque,
        usuario,
        diretorio,
      )._arquivo,
    );
  }

  File get _confirmado => File('${_arquivo.path}.confirmado');
  bool get confirmado => _confirmado.existsSync();
  bool get existe => _arquivo.existsSync() || confirmado;

  // Se a releitura cair após o recibo do carrinho, um estágio aberto
  // continua incompatível mesmo após encerrar o processo.
  Future<void> marcarConfirmado() async {
    await _arquivo.rename(_confirmado.path);
  }

  Future<void> exclusivo(Future<void> Function() executar) =>
      ArquivoPendencia(_arquivo).exclusivo(executar);

  Future<String> guardar(RecuperacaoOperacaoCarrinho foto) async {
    final etapa = foto.etapa;
    if (existe ||
        ArquivoPendencia(_arquivo).exclusaoQE.existsSync() ||
        ArquivoPendencia(_arquivo).leitura.existsSync() ||
        ArquivoPendencia(_arquivo).temLote ||
        ArquivoPendencia(_arquivo).temRecuperacao ||
        foto.usuario != usuario ||
        etapa.codEmpresa != documento.codEmpresa ||
        etapa.codOrigem != documento.codSepararEstoque) {
      throw AppError(
        'Confira a pendência original antes de gravar o carrinho.',
      );
    }
    final id = foto.operacao ?? const Uuid().v4();
    final dados = {
      'Versao': foto.operacao == null ? 1 : 2,
      if (foto.operacao != null) 'Operacao': foto.operacao,
      'Id': id,
      'Servidor': servidor,
      'Usuario': usuario,
      'Origem': documento.origem,
      'CodOrigem': documento.codOrigem,
      'Cancelar': foto.cancelamento,
      if (foto.versaoEdicao != null) 'VersaoEdicao': foto.versaoEdicao,
      'Estagio': etapa.toJson()..remove('NomeUsuarioInicio'),
      'Itens': [
        for (final i in foto.itens)
          {
            'Item': i.item,
            'Situacao': i.situacao,
            'CodProduto': i.codProduto,
            'CodUnidadeMedida': i.codUnidadeMedida,
            'CodSeparador': i.codSeparador,
            'Quantidade':
                i.quantidadeOriginal ?? i.quantidade.toStringAsFixed(4),
          },
      ],
    };
    final temporario = File('${_arquivo.path}.tmp');
    await temporario.writeAsString(jsonEncode(dados), flush: true);
    await temporario.rename(_arquivo.path);
    return id;
  }

  Future<void> resolver(
    Future<void> Function(RecuperacaoOperacaoCarrinho) conferir, {
    String? id,
  }) async {
    if (!existe) return;
    if (confirmado && _arquivo.existsSync()) {
      throw AppError(
        'Há duas pendências para o mesmo documento. Confira o carrinho.',
      );
    }
    final arquivo = confirmado ? _confirmado : _arquivo;
    final dados =
        jsonDecode(await arquivo.readAsString()) as Map<String, dynamic>;
    final etapa = ExpedicaoCarrinhoPercursoEstagioModel.fromJson({
      ...dados['Estagio'] as Map<String, dynamic>,
      'NomeUsuarioInicio': '',
    });
    final nova = dados['Versao'] == 2;
    if ((!nova && dados['Versao'] != 1) ||
        (nova
            ? dados['Operacao'] != dados['Id']
            : dados.containsKey('Operacao')) ||
        dados['Id'] is! String ||
        (id != null && dados['Id'] != id) ||
        dados['Servidor'] != servidor ||
        dados['Usuario'] != usuario ||
        dados['Origem'] != documento.origem ||
        dados['CodOrigem'] != documento.codOrigem ||
        etapa.codEmpresa != documento.codEmpresa ||
        etapa.codOrigem != documento.codSepararEstoque) {
      throw AppError('A pendência não corresponde à confirmação original.');
    }
    final foto = RecuperacaoOperacaoCarrinho(
      etapa: etapa,
      usuario: usuario,
      cancelamento: dados['Cancelar'],
      operacao: dados['Operacao'],
      versaoEdicao: dados['VersaoEdicao'],
      confirmados: [
        for (final i in dados['Itens'] as List)
          ExpedicaoSeparacaoItemModel.fromJson({
            ...i as Map<String, dynamic>,
            'CodEmpresa': etapa.codEmpresa,
            'CodSepararEstoque': etapa.codOrigem,
            'CodCarrinhoPercurso': etapa.codCarrinhoPercurso,
            'ItemCarrinhoPercurso': etapa.item,
            'NomeSeparador': '',
            'SessionId': '',
            'DataSeparacao': etapa.dataInicio.toIso8601String(),
          }),
      ],
    );
    await conferir(foto);
    // A resolução pode ter promovido o arquivo durante a releitura.
    await concluir();
  }

  /// Usado apenas sob a mesma trava da escrita, após resposta definitiva.
  Future<void> concluir() async {
    await (confirmado ? _confirmado : _arquivo).delete();
  }
}

/// F7, F8, F11, salvamento e cancelamento usam a mesma trava no Windows.
class ArquivoPendencia {
  final File _arquivo;
  ArquivoPendencia(this._arquivo);
  factory ArquivoPendencia.base(
    String servidor,
    int empresa,
    int documento,
    int usuario,
    Directory? diretorio,
  ) {
    final raiz = diretorio?.path ?? Platform.environment['LOCALAPPDATA'];
    if (raiz == null ||
        raiz.isEmpty ||
        servidor.isEmpty ||
        usuario <= 0 ||
        empresa <= 0 ||
        documento <= 0) {
      throw AppError(
        'Não foi possível identificar o local de recuperação do carrinho.',
      );
    }
    final host = base64Url.encode(utf8.encode(servidor));
    return ArquivoPendencia(
      File(
        '$raiz/Data7/Expedicao/pendencias/$host/$empresa-$documento-$usuario.json',
      ),
    );
  }
  File get retomadaCO => File('${_arquivo.path}.retomada-co');
  File get leituraCO => File('${_arquivo.path}.co');
  File get exclusaoQE => File('${_arquivo.path}.exclusao-qe');
  File get leitura => File('${_arquivo.path}.leitura');
  File get lote => File('${_arquivo.path}.lote');
  File get recuperacao => File('${_arquivo.path}.f11');
  File get revisaoAdiada => File('${recuperacao.path}.adiada');
  File get recuperacaoConfirmada => File('${recuperacao.path}.confirmado');
  File get supervisao => File('${recuperacao.path}.supervisao');
  File get avisoSupervisao => File('${supervisao.path}.aviso');
  bool get temRecuperacao =>
      recuperacao.existsSync() ||
      recuperacaoConfirmada.existsSync() ||
      supervisao.existsSync() ||
      avisoSupervisao.existsSync();
  File get loteConfirmado => File('${lote.path}.confirmado');
  bool get temLote => lote.existsSync() || loteConfirmado.existsSync();
  bool get temCarrinho =>
      _arquivo.existsSync() || File('${_arquivo.path}.confirmado').existsSync();

  // O bloqueio também cobre outra instância Windows do mesmo documento.
  Future<void> exclusivo(Future<void> Function() executar) async {
    await _arquivo.parent.create(recursive: true);
    final trava = await File('${_arquivo.path}.lock')
        .open(mode: FileMode.append);
    try {
      try {
        await trava.lock();
      } on FileSystemException {
        throw AppError(
          'Outra janela está conferindo este carrinho. Aguarde e atualize a separação.',
        );
      }
      await executar();
    } finally {
      await trava.close();
    }
  }
}
