import 'dart:io';

import 'package:get/get.dart';

import '../app/app_error.dart';
import '../app/app_helper.dart';
import '../app/app_socket_config.dart';
import '../model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import '../model/expedicao_separacao_item_consulta_model.dart';
import '../model/expedicao_separacao_item_model.dart';
import '../model/expedicao_separar_item_model.dart';
import '../model/falta_estoque_quantidade.dart';
import '../model/pagination/query_builder.dart';
import '../model/processo_executavel_model.dart';
import '../repository/expedicao_separacao_item/separacao_item_repository.dart';
import '../repository/expedicao_separacao_item/edicao_carrinho_separacao_repository.dart';
import '../repository/expedicao_separar_item/separar_item_repository.dart';
import 'carrinho_recovery_validation.dart';
import 'estagios_separacao.dart';
import 'separacao_carrinho_validacao.dart';
import 'socket_mutation_action.dart';
import 'pendencia_lote_separacao.dart';

typedef _Leitura = ExpedicaoSeparacaoItemModel;
typedef _Linha = Map<String, Object>;

class LoteSemItens extends AppError {
  LoteSemItens(super.message);
}

/// Prepara a foto antes da identificação. O administrador apenas autoriza.
/// O operador e o setor permanecem os do processo durante toda a operação.
class LoteSeparacao {
  final Future<void> Function() _enviar;
  bool _usado = false;
  LoteSeparacao._(this._enviar);

  Future<void> executar() async {
    if (_usado) throw AppError('Lote já utilizado. Confira o carrinho.');
    _usado = true;
    await runSocketMutation(_enviar);
  }

  static Future<LoteSeparacao> preparar(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel alvo, {
    Directory? diretorio,
    RevisaoLote? revisar,
    Future<void> Function()? atualizarTelas,
    required bool reconferir,
    required List<ExpedicaSeparacaoItemConsultaModel> visiveis,
  }) => runSocketMutation(() async {
    final operador = Get.find<ProcessoExecutavelModel>();
    final usuario = operador.codUsuario;
    final setor = operador.codSetorEstoque;
    final repo = EdicaoCarrinhoSeparacaoRepository(
      Get.find<AppSocketConfig>(),
      alvo,
    );
    void conferirProcesso() {
      final atual = Get.find<ProcessoExecutavelModel>();
      if (atual.codUsuario != usuario ||
          usuario <= 0 ||
          atual.codSetorEstoque != setor ||
          atual.codEmpresa != alvo.codEmpresa ||
          atual.codOrigem != alvo.codOrigem ||
          alvo.situacao != 'SEPARANDO' ||
          repo.socket.sessionId != repo.sessao ||
          repo.socket.recovery.blocksMutation) {
        throw AppError(
          '[50092] O processo ou a sessão mudou. Confira o carrinho.',
        );
      }
    }

    conferirProcesso();
    final versao = await repo.consultarVersao();
    final consulta = QueryBuilder()
        .equals('CodEmpresa', alvo.codEmpresa)
        .equals('CodSepararEstoque', alvo.codOrigem)
        .allRows();
    final pedido = await SepararItemRepository().select(consulta);
    final produtos = <int, ExpedicaoSepararItemModel>{};
    final linhas = <String>{};
    for (final p in pedido) {
      if (p.codEmpresa != alvo.codEmpresa ||
          p.codSepararEstoque != alvo.codOrigem ||
          !linhas.add(AppHelper.itemSequenceKey(p.item)) ||
          p.codProduto <= 0 ||
          produtos.containsKey(p.codProduto) ||
          p.codUnidadeMedida.trim() != p.codUnidadeMedida ||
          p.codUnidadeMedida.isEmpty ||
          p.codUnidadeMedida.length > 6 ||
          _demanda(p).isEmpty) {
        throw AppError(
          '[50092] Pedido duplicado, inválido ou com unidades ambíguas.',
        );
      }
      produtos[p.codProduto] = p;
    }
    bool permitido(int produto) =>
        AppHelper.setorPermitido(setor, produtos[produto]!.codSetorEstoque);

    final leituras = SeparacaoItemRepository();
    final antes = await leituras.select(consulta);
    final etapas = await EstagiosSeparacao.consultar(
      alvo.codEmpresa,
      alvo.codOrigem,
    );
    final etapa = etapas.exigir(
      alvo.codCarrinhoPercurso,
      alvo.item,
      carrinho: alvo.codCarrinho,
    );
    if (etapa.situacao != 'SEPARANDO' ||
        etapa.codUsuarioInicio != alvo.codUsuarioInicio ||
        etapa.codPercursoEstagio != alvo.codPercursoEstagio) {
      throw AppError(
        '[50092] O carrinho selecionado mudou. Atualize a separação.',
      );
    }
    await CarrinhoRecoveryValidation.assertLatestStage(
      etapa,
      situacao: 'SEPARANDO',
    );
    bool noCarrinho(_Leitura i) =>
        i.codCarrinhoPercurso == alvo.codCarrinhoPercurso &&
        AppHelper.sameGridItem(i.itemCarrinhoPercurso, alvo.item);
    final anteriores = <String>{};
    final ativos = <SeparacaoQuantidadeLote>[];
    final remover = <String, _Leitura>{};
    for (final i in antes) {
      if (i.codEmpresa != alvo.codEmpresa ||
          i.codSepararEstoque != alvo.codOrigem ||
          !anteriores.add(i.item) ||
          !RegExp(r'^[0-9]{5}$').hasMatch(i.item) ||
          i.item == '00000') {
        throw AppError('[50092] Leitura duplicada ou de outra separação.');
      }
      if (i.situacao == 'CA') continue;
      final estado = etapas
          .exigir(i.codCarrinhoPercurso, i.itemCarrinhoPercurso)
          .situacao;
      if (estado == 'CANCELADA') continue;
      if (!const {'SP', 'FN', 'QE'}.contains(i.situacao) ||
          produtos[i.codProduto]?.codUnidadeMedida != i.codUnidadeMedida ||
          i.quantidadeExata.isEmpty ||
          (estado == 'SEPARANDO' && i.situacao == 'FN') ||
          (estado != 'SEPARANDO' && i.situacao == 'SP')) {
        throw AppError('[50092] Leitura divergente. Confira o documento.');
      }
      if (!permitido(i.codProduto)) continue;
      if (reconferir) {
        if (noCarrinho(i) && i.situacao == 'SP') remover[i.item] = i;
      } else {
        ativos.add((
          codProduto: i.codProduto,
          codUnidadeMedida: i.codUnidadeMedida,
          quantidade: i.quantidadeExata,
        ));
      }
    }
    final itens = <_Linha>[];
    if (reconferir) {
      final exibidas = <String, _Leitura>{};
      for (final v in visiveis) {
        if (v.situacao != 'SP' ||
            !AppHelper.setorPermitido(setor, v.codSetorEstoque)) {
          continue;
        }
        final i = ExpedicaoSeparacaoItemModel.fromConsulta(v);
        if (exibidas.containsKey(i.item) || v.codCarrinho != alvo.codCarrinho) {
          throw AppError('[50092] Leitura duplicada ou de outro carrinho.');
        }
        exibidas[i.item] = i;
      }
      _conferirFoto(remover, exibidas.values);
      for (final i in remover.values) {
        if (i.codSeparador <= 0 ||
            i.sessionId.trim().isEmpty ||
            i.sessionId.trim() != i.sessionId ||
            i.sessionId.length > 1000) {
          throw AppError('[50092] Leitura sem operador ou sessão válida.');
        }
        itens.add({
          'Item': i.item,
          'CodProduto': i.codProduto,
          'CodUnidadeMedida': i.codUnidadeMedida,
          'Quantidade': i.quantidadeExata,
          'CodSeparador': i.codSeparador,
          'SessionId': i.sessionId,
        });
      }
    } else {
      final saldos = SeparacaoCarrinhoValidacao.pendentesParaSepararTudo(
        pedido: pedido
            .where((p) => permitido(p.codProduto))
            .map(
              (p) => (
                codProduto: p.codProduto,
                codUnidadeMedida: p.codUnidadeMedida,
                quantidade: _demanda(p),
              ),
            ),
        ativos: ativos,
      );
      for (final s in saldos) {
        itens.add({
          'CodProduto': s.codProduto,
          'CodUnidadeMedida': s.codUnidadeMedida,
          'Quantidade': s.quantidade,
        });
      }
    }
    if (itens.isEmpty) {
      final local = AppHelper.setorDefinido(setor) ? ' no seu setor' : '';
      throw LoteSemItens(
        reconferir
            ? 'Não há leituras físicas para reconferir$local.'
            : 'Não há saldo para separar$local.',
      );
    }
    conferirProcesso();
    return LoteSeparacao._(() async {
      conferirProcesso();
      final operacao = repo.prepararLote(
        reconferir: reconferir,
        usuario: usuario,
        versao: versao,
        itens: itens,
      );
      final registro = PendenciaLoteSeparacao(
        repo.socket,
        alvo.codEmpresa,
        alvo.codOrigem,
        usuario,
        diretorio: diretorio,
        revisar: revisar,
      );
      await registro.executar(
        operacao,
        () async {
          conferirProcesso();
          await operacao.enviar(repo.socket, repo.sessao, versao, itens);
        },
        () async {
          final depois = await leituras.select(consulta);
          if (repo.socket.sessionId != repo.sessao) {
            throw AppError('A sessão mudou durante a releitura do lote.');
          }
          if (reconferir) {
            _conferirFoto({
              for (final i in antes.where(noCarrinho))
                if (!remover.containsKey(i.item)) i.item: i,
            }, depois.where(noCarrinho));
          } else {
            final esperados = {
              for (final i in itens)
                (i['CodProduto'], i['CodUnidadeMedida']): i['Quantidade'],
            };
            for (final i in depois) {
              if (anteriores.contains(i.item) ||
                  i.sessionId != repo.sessao ||
                  !noCarrinho(i)) {
                continue;
              }
              if (i.codEmpresa != alvo.codEmpresa ||
                  i.codSepararEstoque != alvo.codOrigem ||
                  i.situacao != 'SP' ||
                  i.codSeparador != usuario ||
                  esperados.remove((i.codProduto, i.codUnidadeMedida)) !=
                      i.quantidadeExata) {
                throw AppError('[50092] Leitura divergente após separar tudo.');
              }
            }
            if (esperados.isNotEmpty) {
              throw AppError(
                '[50092] A releitura não confirmou o lote completo.',
              );
            }
          }
          await atualizarTelas?.call();
          if (repo.socket.sessionId != repo.sessao) {
            throw AppError('A conexão mudou durante a atualização das grades.');
          }
        },
      );
    });
  });

  static String _demanda(ExpedicaoSepararItemModel p) {
    final original = p.quantidadeOriginal;
    if (p.quantidade == 0 &&
        (original == null || FaltaEstoqueQuantidade.zero(original))) {
      return '0.0000';
    }
    return FaltaEstoqueQuantidade.quantidadeItem(original, p.quantidade);
  }

  static void _conferirFoto(
    Map<String, _Leitura> esperados,
    Iterable<_Leitura> atuais,
  ) {
    final vistos = <String>{};
    for (final i in atuais) {
      final e = esperados[i.item];
      if (e == null || !vistos.add(i.item) || !e.mesmaLeitura(i)) {
        throw AppError(
          '[50092] As leituras mudaram. Confira o carrinho antes de continuar.',
        );
      }
    }
    if (vistos.length != esperados.length) {
      throw AppError('[50092] A lista de leituras mudou. Atualize o carrinho.');
    }
  }
}
