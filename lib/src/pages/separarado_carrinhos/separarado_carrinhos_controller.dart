import '../../repository/expedicao_separacao_item/edicao_carrinho_separacao_repository.dart';

import 'package:app_expedicao/src/service/percurso_separacao.dart';
import 'package:app_expedicao/src/service/separar_finalizar_service.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/service/socket_mutation_action.dart';
import 'package:app_expedicao/src/service/carrinho_recovery_validation.dart';

import 'dart:async';

import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/model/usuario_consulta.dart';
import 'package:app_expedicao/src/service/carrinho_service.dart';
import 'package:app_expedicao/src/model/expedicao_situacao_model.dart';
import 'package:app_expedicao/src/model/expedicao_item_situacao_model.dart';
import 'package:app_expedicao/src/model/repository_event_listener_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_model.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_consulta_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_item_model.dart';
import 'package:app_expedicao/src/service/recuperacao_operacao_carrinho.dart';
import 'package:app_expedicao/src/app/app_helper.dart';
import 'package:app_expedicao/src/repository/expedicao_separacao_item/salvar_carrinho_repository.dart';
import 'package:app_expedicao/src/service/carrinho_percurso_estagio_services.dart';
import 'package:app_expedicao/src/pages/common/message_dialog/message_dialog_view.dart';
import 'package:app_expedicao/src/service/carrinho_percurso_estagio_reabrir_service.dart';
import 'package:app_expedicao/src/service/separacao_carrinho_validacao.dart';
import 'package:app_expedicao/src/pages/common/widget/loading_process_dialog_generic_widget.dart';
import 'package:app_expedicao/src/pages/separarado_carrinhos/grid/separarado_carrinho_grid_controller.dart';
import 'package:app_expedicao/src/repository/expedicao_carrinho_percurso/carrinho_percurso_estagio_event_repository.dart';
import 'package:app_expedicao/src/pages/common/confirmation_dialog/confirmation_dialog_view.dart';
import 'package:app_expedicao/src/model/expedicao_carrinho_percurso_estagio_consulta_model.dart';
import 'package:app_expedicao/src/repository/expedicao_cancelamento/cancelamento_carrinho_separacao_repository.dart';
import 'package:app_expedicao/src/service/separacao_remover_item_service.dart';
import 'package:app_expedicao/src/model/expedicao_separar_consulta_model.dart';
import 'package:app_expedicao/src/service/separar_consultas_services.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/pages/separacao/separacao_page.dart';
import 'package:app_expedicao/src/pages/separar/separar_controller.dart';
import 'package:app_expedicao/src/app/app_socket_listen_log.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';

class _SaveCartResultado {
  const _SaveCartResultado.ok() : sucesso = true, message = null, detail = null;

  const _SaveCartResultado.erro(this.message, this.detail) : sucesso = false;

  factory _SaveCartResultado.fromError(Object err) {
    final error = AppError.fromUnknown(err);
    return _SaveCartResultado.erro(error.title, error.userDetail);
  }

  final bool sucesso;
  final String? message;
  final String? detail;
}

class SeparadoCarrinhosController extends GetxController {
  late ProcessoExecutavelModel _processoExecutavel;

  late SeparadoCarrinhoGridController _separadoCarrinhoGridController;
  late SepararConsultaServices _separarConsultaServices;
  late ExpedicaoSepararConsultaModel _separarConsulta;
  late UsuarioConsultaMoldel _usuarioLogado;
  bool _processando = false;
  bool get processando => _processando || _confirmandoReabertura;

  ProcessoExecutavelModel get processoExecutavel => _processoExecutavel;
  ExpedicaoSepararConsultaModel get separarConsulta => _separarConsulta;

  @override
  void onInit() {
    super.onInit();
    _usuarioLogado = Get.find<UsuarioConsultaMoldel>();
    _separarConsulta = Get.find<ExpedicaoSepararConsultaModel>();
    _separadoCarrinhoGridController =
        Get.find<SeparadoCarrinhoGridController>();
    _processoExecutavel = Get.find<ProcessoExecutavelModel>();

    _separarConsultaServices = SepararConsultaServices(
      codEmpresa: _processoExecutavel.codEmpresa,
      codSepararEstoque: _processoExecutavel.codOrigem,
    );

    _evetsCarrinhoGrid();
    _fillGridSeparadoCarrinhos();
  }

  @override
  void onReady() {
    super.onReady();
    _liteners();
  }

  Future<void> reloadFromServer() => _fillGridSeparadoCarrinhos();

  Future<void> _fillGridSeparadoCarrinhos() async {
    final cancelada =
        _separarConsulta.situacao == ExpedicaoSituacaoModel.cancelada;
    final selecionado = _separadoCarrinhoGridController.selectedItem;
    final separadoCarrinhos = await _separarConsultaServices
        .carrinhosPercurso();
    if (isClosed ||
        (!cancelada &&
            _separarConsulta.situacao == ExpedicaoSituacaoModel.cancelada)) {
      return;
    }
    _separadoCarrinhoGridController.removeAllGrid();
    _separadoCarrinhoGridController.addAllGrid(separadoCarrinhos);
    _separadoCarrinhoGridController.update();
    final grade = _separadoCarrinhoGridController;
    if (selecionado != null && grade.selectedItem != null) {
      grade.highlightItem(grade.selectedItem!);
    } else if (selecionado == null) {
      grade.highlightFirstRow();
    }
  }

  void addCart(ExpedicaoCarrinhoPercursoEstagioConsultaModel model) {
    _separadoCarrinhoGridController.addGrid(model);
    _separadoCarrinhoGridController.update();
  }

  PercursoSeparacao get _contexto => PercursoSeparacao(
    _processoExecutavel.codEmpresa,
    _processoExecutavel.codOrigem,
  );

  Future<void> _validarAberto(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item,
    ExpedicaoCarrinhoPercursoEstagioModel etapa,
  ) async {
    if (item.codEmpresa != etapa.codEmpresa ||
        item.codOrigem != etapa.codOrigem ||
        item.origem != etapa.origem ||
        item.codCarrinho != etapa.codCarrinho ||
        item.codCarrinhoPercurso != etapa.codCarrinhoPercurso ||
        !AppHelper.sameGridItem(item.item, etapa.item) ||
        item.codUsuarioInicio != etapa.codUsuarioInicio ||
        item.codPercursoEstagio != etapa.codPercursoEstagio) {
      throw AppError('[50092] O estágio selecionado mudou. Atualize os dados.');
    }
    await _contexto.validarEstagio(etapa);
  }

  int get _revisaoERP => Get.isRegistered<SepararController>()
      ? Get.find<SepararController>().revisaoERP
      : 0;
  bool get _temporario =>
      Get.isRegistered<SepararController>() &&
      Get.find<SepararController>().temporario;
  bool get _bloqueada =>
      _separarConsulta.situacao != 'SEPARANDO' ||
      (Get.isRegistered<SepararController>() &&
          Get.find<SepararController>().bloqueiaCarrinho);

  Future<void> removeCart(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item,
  ) async {
    final revisao = _revisaoERP;
    if (_bloqueada) return;
    if (_separarConsulta.situacao == ExpedicaoSituacaoModel.cancelada) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Separação cancelada!',
        detail: 'Não é possível remover um carrinho já cancelada!',
      );

      return;
    }

    if (item.situacao == ExpedicaoSituacaoModel.cancelada) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho já cancelado!',
        detail: 'Não é possível cancelar um carrinho já cancelado!',
      );

      return;
    }

    if (item.situacao == ExpedicaoSituacaoModel.separado) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho já finalizado!',
        detail: 'Não é possível cancelar um carrinho já finalizado!',
      );

      return;
    }

    if (_processando) return;
    _separadoCarrinhoGridController.highlightItem(item);
    _processando = true;
    var conferirConflito = false;
    final remocao = SeparacaoRemoverItemService(percursoEstagioConsulta: item);
    try {
      final preparo = await LoadingProcessDialogGenericWidget.show(
        context: Get.context!,
        process: () async {
          final original = await _carregarCarrinhoEstagio(item);
          if (original == null) {
            throw AppError('[50092] Estágio original não encontrado.');
          }
          await _validarAberto(item, original.estagio);
          final versao = await EdicaoCarrinhoSeparacaoRepository(
            Get.find<AppSocketConfig>(),
            item,
          ).consultarVersao();
          final foto = RecuperacaoOperacaoCarrinho(
            operacao: const Uuid().v4(),
            versaoEdicao: versao,
            etapa: original.estagio,
            usuario: _processoExecutavel.codUsuario,
            cancelamento: true,
            confirmados: await RecuperacaoOperacaoCarrinho.consultarItens(
              original.estagio,
            ),
          );
          final faltas = await remocao.prepararQuebras(
            _processoExecutavel,
            marcas: foto.itens.where(
              (i) => ExpedicaoItemSituacaoModel.isQuebra(i.situacao),
            ),
          );
          return (foto: foto, faltas: faltas);
        },
      );
      final faltas = preparo.faltas;
      if (isClosed) return;
      final resumo = resumoCancelamento(
        preparo.foto.itens.map((registro) => registro.situacao),
      );
      final confirmation = await ConfirmationDialogView.show(
        context: Get.context!,
        message: 'Cancelar o carrinho ${item.codCarrinho}?',
        lista: faltas.isNotEmpty,
        detail: [
          resumo,
          'Percurso ${item.codCarrinhoPercurso} · Estágio ${item.item}',
          if (faltas.isNotEmpty) ...[
            '',
            'Faltas de estoque a cancelar',
            for (final falta in faltas) falta.resumo,
          ],
        ].join('\n'),
      );
      if (_bloqueada ||
          revisao != _revisaoERP ||
          confirmation != true ||
          isClosed) {
        return;
      }

      await LoadingProcessDialogGenericWidget.show<bool>(
        context: Get.context!,
        process: () async {
          return runSocketMutation(() async {
            final atual = await _carregarCarrinhoEstagio(item);
            if (atual == null) {
              throw AppError(
                '[50092] Não foi possível confirmar o estágio selecionado.',
              );
            }
            final carrinhoPercursoEstagio = atual.estagio;
            if (carrinhoPercursoEstagio.codUsuarioInicio !=
                    _processoExecutavel.codUsuario &&
                _usuarioLogado.excluiCarrinhoOutroUsuario != 'S') {
              throw AppError(
                'Carrinho não pode ser cancelado. Solicite para o usuario ${carrinhoPercursoEstagio.nomeUsuarioInicio} fazer o cancelamento!',
              );
            }

            if (ExpedicaoSituacaoModel.encerrada(
              carrinhoPercursoEstagio.situacao,
            )) {
              throw AppError('O estágio do carrinho já foi encerrado.');
            }
            if (Get.isRegistered<SepararController>()) {
          await Get.find<SepararController>().consultarF11(carrinho:item.codCarrinho);
        }
        await _validarAberto(item, carrinhoPercursoEstagio);
            await _finalizacao(preparo.foto).acompanharFoto(
              enviar: () => CancelamentoCarrinhoSeparacaoRepository().cancelar(
                etapa: item,
                usuario: preparo.foto.usuario,
                operacao: preparo.foto.operacao!,
                versaoEdicao: preparo.foto.versaoEdicao!,
                faltas: faltas,
              ),
              foto: preparo.foto,
            );
            return true;
          });
        },
      );
    } catch (erro) {
      final codigo = AppError.fromUnknown(erro).identifier;
      conferirConflito = codigo == '50090' || codigo == '50092';
    } finally {
      try {
        final recovery = Get.find<AppSocketConfig>().recovery;
        if (!isClosed && recovery.needsRefresh) {
          await recovery.refresh();
        } else if (!isClosed && Get.isRegistered<SepararController>()) {
          await Get.find<SepararController>().recarregarDocumento();
        } else if (!isClosed) {
          await reloadFromServer();
        }
        if (conferirConflito && !isClosed) {
          await CarrinhoRecoveryValidation.reloadAndValidate(
            codEmpresa: item.codEmpresa,
            codDocumento: item.codOrigem,
            conferencia: false,
          );
        }
      } catch (erro) {
        Get.find<AppSocketConfig>().recovery.invalidate();
        if (!isClosed) {
          await MessageDialogView.showError(context: Get.context!, error: erro);
        }
      } finally {
        _processando = false;
      }
    }
  }

  Future<void> editCart(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item,
  ) async {
    final revisao = _revisaoERP;
    if (_temporario) return;
    bool viewMode =
        [
          ExpedicaoSituacaoModel.cancelada,
          ExpedicaoSituacaoModel.separado,
        ].contains(item.situacao) ||
        _bloqueada;

    final carrinhoQueryBuilder = QueryBuilder()
        .equals('CodEmpresa', item.codEmpresa)
        .equals('CodCarrinho', item.codCarrinho);

    final carrinho = await CarrinhoService().select(carrinhoQueryBuilder);

    final carrinhosPercursoEstagioQueryBuilder = QueryBuilder()
        .equals('CodEmpresa', item.codEmpresa)
        .equals('CodCarrinhoPercurso', item.codCarrinhoPercurso)
        .equals('CodCarrinho', item.codCarrinho)
        .equals('Item', AppHelper.itemSequenceKey(item.item));

    final carrinhosPercursoEstagio = await CarrinhoPercursoEstagioServices()
        .select(carrinhosPercursoEstagioQueryBuilder);

    if (carrinho.length != 1 || carrinhosPercursoEstagio.length != 1) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho não encontrado!',
        detail: 'Carrinho não encontrado na tabela percurso estagio!',
      );

      return;
    }

    //TOOD:: ADD SOLICITACAO DE SENHA
    final carrinhoPercursoEstagio = carrinhosPercursoEstagio.single;

    final editViewMode =
        (_usuarioLogado.editaCarrinhoOutroUsuario == 'S' || viewMode);

    final editUsuario =
        (carrinhoPercursoEstagio.codUsuarioInicio !=
        _processoExecutavel.codUsuario);

    if (editUsuario && !editViewMode) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho não pertence a você!',
        detail:
            '''Carrinho não pode ser editado. Solicite para o usuario ${carrinhoPercursoEstagio.nomeUsuarioInicio} editar!''',
      );

      return;
    }

    if (!viewMode) {
      if (_processando) return;
      try {
        await _validarAberto(item, carrinhoPercursoEstagio);
      } catch (erro) {
        if (!isClosed) {
          await MessageDialogView.showError(context: Get.context!, error: erro);
        }
        return;
      }
    }
    if (isClosed || _processando || _temporario || revisao != _revisaoERP) {
      return;
    }
    await SeparacaoPage.show(
      size: Get.size,
      canCloseWindow: false,
      context: Get.context!,
      percursoEstagioConsulta: item,
    );
  }

  Future<bool> saveCart(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item,
  ) async {
    if (_bloqueada) return false;
    if (_processando || isClosed) return false;
    _processando = true;
    try {
      return await _confirmarSalvamento(item);
    } catch (erro) {
      if (!isClosed) {
        await MessageDialogView.showError(context: Get.context!, error: erro);
      }
      return false;
    } finally {
      _processando = false;
    }
  }

  Future<bool> _confirmarSalvamento(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item,
  ) async {
    final revisao = _revisaoERP;
    if (_separarConsulta.situacao == ExpedicaoSituacaoModel.cancelada) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Separação cancelada!',
        detail: 'Não é possível salvar um carrinho de uma separação cancelada!',
      );
      return false;
    }

    if (_separarConsulta.situacao == ExpedicaoSituacaoModel.separado) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Separação já finalizada!',
        detail:
            'Não é possível salvar um carrinho de uma separação finalizada!',
      );
      return false;
    }

    if (item.situacao == ExpedicaoSituacaoModel.separado) {
      await MessageDialogView.show(
        canCloseWindow: false,
        context: Get.context!,
        message: 'Carrinho já finalizado!',
        detail: 'Não é possível salvar um carrinho que esteja finalizado!',
      );
      return false;
    }

    if (item.situacao == ExpedicaoSituacaoModel.cancelada) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho já cancelado!',
        detail: 'Não é possível salvar um carrinho que esteja cancelado!',
      );
      return false;
    }

    final carrinhoEstagio = await _carregarCarrinhoEstagio(item);
    if (carrinhoEstagio == null) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho não encontrado!',
        detail: 'Carrinho não encontrado na tabela percurso estágio!',
      );
      return false;
    }

    final carrinhoPercursoEstagio = carrinhoEstagio.estagio;
    if (carrinhoPercursoEstagio.situacao == ExpedicaoSituacaoModel.separado) {
      await MessageDialogView.show(
        canCloseWindow: false,
        context: Get.context!,
        message: 'Carrinho já finalizado!',
        detail: 'Não é possível salvar um carrinho que esteja finalizado!',
      );
      return false;
    }

    if (carrinhoPercursoEstagio.situacao == ExpedicaoSituacaoModel.cancelada) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho já cancelado!',
        detail: 'Não é possível salvar um carrinho que esteja cancelado!',
      );
      return false;
    }

    if (carrinhoPercursoEstagio.codUsuarioInicio !=
            _processoExecutavel.codUsuario &&
        _usuarioLogado.salvaCarrinhoOutroUsuario != 'S') {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho não pertence a você!',
        detail:
            'Carrinho não pode ser salvo. Solicite para o usuário ${carrinhoPercursoEstagio.nomeUsuarioInicio} salvar!',
      );
      return false;
    }

    final versao = await EdicaoCarrinhoSeparacaoRepository(
      Get.find<AppSocketConfig>(),
      item,
    ).consultarVersao();
    final itensSeparacaoCarrinho = await _itensNaoCanceladosDoCarrinho(item);
    if (itensSeparacaoCarrinho.isEmpty) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho vazio!',
        detail: 'Adicione itens ao carrinho para finalizar!',
      );
      return false;
    }

    final erroFalta = await _inconsistenciaFaltaEstoque();
    if (erroFalta != null) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Falta de estoque inválida!',
        detail: erroFalta,
      );
      return false;
    }

    if (isClosed) return false;
    final resumo = resumoSalvamento(
      itensSeparacaoCarrinho.map((registro) => registro.situacao),
    );
    final bool? confirmation = await ConfirmationDialogView.show(
      context: Get.context!,
      message: 'Salvar o carrinho ${item.codCarrinho}?',
      detail:
          '$resumo\nPercurso ${item.codCarrinhoPercurso} · Estágio ${item.item}',
    );

    if (_bloqueada ||
        revisao != _revisaoERP ||
        confirmation != true ||
        isClosed) {
      return false;
    }
    late _SaveCartResultado resultado;
    try {
      resultado =
          await LoadingProcessDialogGenericWidget.show<_SaveCartResultado>(
            context: Get.context!,
            process: () async {
              try {
                return await runSocketMutation(
                  () =>
                      _persistirSaveCart(item, itensSeparacaoCarrinho, versao),
                );
              } catch (err) {
                return _SaveCartResultado.fromError(err);
              }
            },
          );
    } catch (err) {
      resultado = _SaveCartResultado.fromError(err);
    }

    try {
      if (!isClosed) {
        final recovery = Get.find<AppSocketConfig>().recovery;
        if (!resultado.sucesso || recovery.needsRefresh) {
          recovery.invalidate();
          await recovery.refresh();
        } else if (Get.isRegistered<SepararController>()) {
          await Get.find<SepararController>().recarregarDocumento();
        } else {
          await reloadFromServer();
          await _atualizarSituacaoSeparacao();
        }
      }
    } catch (erro) {
      Get.find<AppSocketConfig>().recovery.invalidate();
      if (!isClosed) {
        await MessageDialogView.show(
          context: Get.context!,
          message: resultado.sucesso
              ? 'Carrinho salvo. Falha ao atualizar a tela.'
              : 'Confira o carrinho antes de continuar.',
          detail: '${resultado.detail ?? ""} ${AppError.display(erro)}'.trim(),
        );
      }
      return resultado.sucesso;
    }
    if (isClosed) return resultado.sucesso;
    if (!resultado.sucesso) {
      await MessageDialogView.show(
        context: Get.context!,
        message: resultado.message ?? 'Não foi possível salvar o carrinho',
        detail:
            resultado.detail ??
            'Confira os dados atualizados antes de confirmar novamente.',
      );
      return false;
    }

    return true;
  }

  static ({int fisicos, int faltas}) _contarRegistros(
    Iterable<String> situacoes,
  ) {
    final fisicos = situacoes
        .where(ExpedicaoItemSituacaoModel.isFisicoAtivo)
        .length;
    final faltas = situacoes.where(ExpedicaoItemSituacaoModel.isQuebra).length;
    return (fisicos: fisicos, faltas: faltas);
  }

  static String resumoCancelamento(Iterable<String> situacoes) {
    final (:fisicos, :faltas) = _contarRegistros(situacoes);
    if (fisicos == 0 && faltas == 0) {
      return 'O carrinho está vazio e será liberado.';
    }
    return [
      'O carrinho será liberado.',
      if (fisicos == 1)
        '1 registro de separação será cancelado.'
      else if (fisicos > 1)
        '$fisicos registros de separação serão cancelados.',
      if (faltas == 1)
        '1 falta de estoque será cancelada.'
      else if (faltas > 1)
        '$faltas faltas de estoque serão canceladas.',
    ].join('\n');
  }

  static String resumoSalvamento(Iterable<String> situacoes) {
    final (:fisicos, :faltas) = _contarRegistros(situacoes);
    final separacao = switch (fisicos) {
      0 => 'Nenhum produto separado',
      1 => '1 registro de separação',
      _ => '$fisicos registros de separação',
    };
    final estoque = switch (faltas) {
      0 => 'Nenhuma falta de estoque',
      1 => '1 falta de estoque',
      _ => '$faltas faltas de estoque',
    };
    return '$separacao\n$estoque';
  }

  SepararFinalizarService _finalizacao(RecuperacaoOperacaoCarrinho foto) {
    if (_separarConsulta.codEmpresa != foto.etapa.codEmpresa ||
        _separarConsulta.codSepararEstoque != foto.etapa.codOrigem) {
      throw AppError('[50092] O carrinho não pertence à separação atual.');
    }
    return SepararFinalizarService(
      documento: _separarConsulta.copyWith(),
      percurso: foto.etapa.codCarrinhoPercurso,
      usuario: foto.usuario,
      sessao: Get.find<AppSocketConfig>().sessionId ?? '',
    );
  }

  Future<_SaveCartResultado> _persistirSaveCart(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item,
    List<ExpedicaSeparacaoItemConsultaModel> confirmados,
    String versao,
  ) async {
    final carrinhoEstagio = await _carregarCarrinhoEstagio(item);
    if (carrinhoEstagio == null) {
      return const _SaveCartResultado.erro(
        'Carrinho não encontrado!',
        'Carrinho não encontrado na tabela percurso estágio!',
      );
    }

    final carrinhoPercursoEstagio = carrinhoEstagio.estagio;
    if (carrinhoPercursoEstagio.situacao == ExpedicaoSituacaoModel.separado) {
      return const _SaveCartResultado.erro(
        'Carrinho já finalizado!',
        'Não é possível salvar um carrinho que esteja finalizado!',
      );
    }

    if (carrinhoPercursoEstagio.situacao == ExpedicaoSituacaoModel.cancelada) {
      return const _SaveCartResultado.erro(
        'Carrinho já cancelado!',
        'Não é possível salvar um carrinho que esteja cancelado!',
      );
    }

    if (confirmados.isEmpty) {
      return const _SaveCartResultado.erro(
        'Carrinho vazio!',
        'Adicione itens ao carrinho para finalizar!',
      );
    }

    final erroFalta = await _inconsistenciaFaltaEstoque();
    if (erroFalta != null) {
      return _SaveCartResultado.erro('Falta de estoque inválida!', erroFalta);
    }

    final cartIsValid = await _separarConsultaServices.cartIsValid(
      item.codCarrinho,
      itemCarrinhoPercurso: item.item,
      codCarrinhoPercurso: item.codCarrinhoPercurso,
    );

    if (!cartIsValid) {
      return const _SaveCartResultado.erro(
        'Carrinho não pode ser salvo!',
        'Quantidade separada maior que a quantidade a separar!',
      );
    }

    if (carrinhoPercursoEstagio.codUsuarioInicio !=
            _processoExecutavel.codUsuario &&
        _usuarioLogado.salvaCarrinhoOutroUsuario != 'S') {
      throw AppError('O operador não pode salvar este carrinho.');
    }
    await _validarAberto(item, carrinhoPercursoEstagio);
    final socket = Get.find<AppSocketConfig>();
    final foto = RecuperacaoOperacaoCarrinho(
      operacao: const Uuid().v4(),
      etapa: carrinhoPercursoEstagio,
      usuario: _processoExecutavel.codUsuario,
      cancelamento: false,
      versaoEdicao: versao,
      confirmados: confirmados.map(ExpedicaoSeparacaoItemModel.fromConsulta),
    );
    await _finalizacao(foto).acompanharFoto(
      enviar: () => SalvarCarrinhoRepository(socket).salvar(
        etapa: item,
        usuario: foto.usuario,
        operacao: foto.operacao!,
        versaoEdicao: versao,
        confirmados: confirmados,
      ),
      foto: foto,
    );

    return const _SaveCartResultado.ok();
  }

  bool _confirmandoReabertura = false;

  Future<bool> reopenCart(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item,
  ) async {
    if (_bloqueada) return false;
    if (_confirmandoReabertura || _processando) return false;
    _confirmandoReabertura = true;
    try {
      return await _confirmarReabertura(item);
    } finally {
      _confirmandoReabertura = false;
    }
  }

  Future<bool> _confirmarReabertura(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item,
  ) async {
    final revisao = _revisaoERP;
    if (_processando) {
      return false;
    }

    await _atualizarSituacaoSeparacao();

    if (_separarConsulta.situacao == ExpedicaoSituacaoModel.cancelada) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Separação cancelada!',
        detail:
            'Não é possível reabrir um carrinho de uma separação cancelada!',
      );
      return false;
    }

    if (_separarConsulta.situacao != ExpedicaoSituacaoModel.separando) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Não é possível reabrir!',
        detail: 'Só é possível reabrir o carrinho enquanto a separação estiver em andamento.',
      );
      return false;
    }

    if (item.situacao == ExpedicaoSituacaoModel.cancelada) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho já cancelado!',
        detail: 'Não é possível reabrir um carrinho que esteja cancelado!',
      );
      return false;
    }

    if (item.situacao != ExpedicaoSituacaoModel.separado) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho não finalizado!',
        detail: 'Só é possível reabrir um carrinho que esteja finalizado!',
      );
      return false;
    }

    final carrinhoEstagio = await _carregarCarrinhoEstagio(item);
    if (carrinhoEstagio == null) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho não encontrado!',
        detail: 'Carrinho não encontrado na tabela percurso estágio!',
      );
      return false;
    }

    final carrinhoPercursoEstagio = carrinhoEstagio.estagio;
    if (carrinhoPercursoEstagio.situacao == ExpedicaoSituacaoModel.cancelada) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho já cancelado!',
        detail: 'Não é possível reabrir um carrinho que esteja cancelado!',
      );
      return false;
    }

    if (carrinhoPercursoEstagio.situacao != ExpedicaoSituacaoModel.separado) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho não finalizado!',
        detail: 'Só é possível reabrir um carrinho que esteja finalizado!',
      );
      return false;
    }

    if (carrinhoPercursoEstagio.codUsuarioInicio !=
            _processoExecutavel.codUsuario &&
        _usuarioLogado.editaCarrinhoOutroUsuario != 'S') {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Carrinho não pertence a você!',
        detail:
            'Carrinho não pode ser reaberto. Solicite para o usuário ${carrinhoPercursoEstagio.nomeUsuarioInicio} reabrir!',
      );
      return false;
    }

    final bool? confirmation = await ConfirmationDialogView.show(
      context: Get.context!,
      message:
          'Reabrir o carrinho ${item.codCarrinho} (percurso ${item.codCarrinhoPercurso}, estágio ${item.item})?',
      detail: 'Ao reabrir, o carrinho poderá ser alterado novamente.',
    );

    if (_bloqueada || revisao != _revisaoERP || confirmation != true) {
      return false;
    }

    if (_processando) {
      return false;
    }

    _separadoCarrinhoGridController.highlightItem(item);
    _processando = true;
    late _SaveCartResultado resultado;
    try {
      resultado =
          await LoadingProcessDialogGenericWidget.show<_SaveCartResultado>(
            context: Get.context!,
            process: () async {
              try {
                return await runSocketMutation(
                  () => _persistirReopenCart(item),
                );
              } catch (err) {
                return _SaveCartResultado.fromError(err);
              }
            },
          );
    } catch (err) {
      resultado = _SaveCartResultado.fromError(err);
    } finally {
      try {
        if (!isClosed) {
          final recovery = Get.find<AppSocketConfig>().recovery;
          if (recovery.needsRefresh) {
            await recovery.refresh();
          } else if (Get.isRegistered<SepararController>()) {
            await Get.find<SepararController>().recarregarDocumento();
          } else {
            await reloadFromServer();
          }
        }
      } catch (erro) {
        Get.find<AppSocketConfig>().recovery.invalidate();
        resultado = _SaveCartResultado.fromError(erro);
      } finally {
        _processando = false;
      }
    }

    if (!resultado.sucesso) {
      await MessageDialogView.show(
        context: Get.context!,
        message: resultado.message ?? 'Não foi possível reabrir o carrinho',
        detail: resultado.detail ?? 'Não foi possível reabrir o carrinho.',
      );
      return false;
    }

    return true;
  }

  Future<_SaveCartResultado> _persistirReopenCart(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item,
  ) async {
    final headerOk = await _atualizarSituacaoSeparacao();
    if (!headerOk ||
        _separarConsulta.situacao != ExpedicaoSituacaoModel.separando) {
      return const _SaveCartResultado.erro(
        'Não é possível reabrir!',
        'Só é possível reabrir o carrinho enquanto a separação estiver em andamento.',
      );
    }

    final carrinhoEstagio = await _carregarCarrinhoEstagio(item);
    if (carrinhoEstagio == null) {
      return const _SaveCartResultado.erro(
        'Carrinho não encontrado!',
        'Carrinho não encontrado na tabela percurso estágio!',
      );
    }

    final carrinhoPercursoEstagio = carrinhoEstagio.estagio;
    if (carrinhoPercursoEstagio.situacao == ExpedicaoSituacaoModel.cancelada) {
      return const _SaveCartResultado.erro(
        'Carrinho já cancelado!',
        'Não é possível reabrir um carrinho que esteja cancelado!',
      );
    }

    if (carrinhoPercursoEstagio.situacao != ExpedicaoSituacaoModel.separado) {
      return const _SaveCartResultado.erro(
        'Carrinho não finalizado!',
        'Só é possível reabrir um carrinho que esteja finalizado!',
      );
    }

    if (carrinhoPercursoEstagio.codUsuarioInicio !=
            _processoExecutavel.codUsuario &&
        _usuarioLogado.editaCarrinhoOutroUsuario != 'S') {
      return _SaveCartResultado.erro(
        'Carrinho não pertence a você!',
        'Carrinho não pode ser reaberto. Solicite para o usuário ${carrinhoPercursoEstagio.nomeUsuarioInicio} reabrir!',
      );
    }

    if (item.codOrigem != _contexto.documento ||
        item.codEmpresa != _contexto.empresa ||
        item.origem != 'SE' ||
        item.codUsuarioInicio != carrinhoPercursoEstagio.codUsuarioInicio ||
        item.codPercursoEstagio != carrinhoPercursoEstagio.codPercursoEstagio ||
        item.codCarrinhoPercurso !=
            carrinhoPercursoEstagio.codCarrinhoPercurso ||
        item.codCarrinho != carrinhoPercursoEstagio.codCarrinho ||
        !AppHelper.sameGridItem(item.item, carrinhoPercursoEstagio.item)) {
      throw AppError('A seleção do carrinho mudou. Atualize o documento.');
    }
    await CarrinhoPercursoEstagioReabrirService(
      carrinho: carrinhoEstagio.carrinho,
      carrinhoPercursoEstagio: carrinhoPercursoEstagio,
    ).execute();
    await _validarAberto(item, carrinhoPercursoEstagio.reabrir());
    _separadoCarrinhoGridController.updateGrid(item.reabrir());
    _separadoCarrinhoGridController.update();
    await _sincronizarSituacaoSeparacaoSeguro();

    return const _SaveCartResultado.ok();
  }

  Future<bool> _atualizarSituacaoSeparacao() async {
    final atual = await _separarConsultaServices.separar();
    if (isClosed ||
        atual == null ||
        atual.codEmpresa != _separarConsulta.codEmpresa ||
        atual.codSepararEstoque != _separarConsulta.codSepararEstoque) {
      return false;
    }
    if (atual.situacao == ExpedicaoSituacaoModel.cancelada &&
        Get.isRegistered<SepararController>()) {
      Get.find<SepararController>().receberCancelamento();
    }
    if (ExpedicaoSituacaoModel.retrocedeSeparacao(
      _separarConsulta.situacao,
      atual.situacao,
    )) {
      return false;
    }
    _separarConsulta.situacao = atual.situacao;
    return true;
  }

  Future<void> _sincronizarSituacaoSeparacaoSeguro() async {
    try {
      await _sincronizarSituacaoSeparacao();
    } catch (error) {
      AppSocketListenLog.error('SeparadoCarrinhosController.situacao', error);
    }
  }

  Future<void> _sincronizarSituacaoSeparacao() async {
    final ok = await _atualizarSituacaoSeparacao();
    if (!ok) {
      AppSocketListenLog.error(
        'SeparadoCarrinhosController.situacao',
        'consulta da separação retornou vazia',
      );
      return;
    }

    AppSocketListenLog.applied(
      origem: 'SeparadoCarrinhosController.consulta',
      situacao: _separarConsulta.situacao,
    );

    if (Get.isRegistered<SepararController>()) {
      Get.find<SepararController>().aplicarSituacao(_separarConsulta.situacao);
    }
    update();
  }

  Future<
    ({
      ExpedicaoCarrinhoModel carrinho,
      ExpedicaoCarrinhoPercursoEstagioModel estagio,
    })?
  >
  _carregarCarrinhoEstagio(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item,
  ) async {
    final carrinhoQueryBuilder = QueryBuilder()
        .equals('CodEmpresa', item.codEmpresa)
        .equals('CodCarrinho', item.codCarrinho);

    final carrinho = await CarrinhoService().select(carrinhoQueryBuilder);

    final carrinhosPercursoEstagioQueryBuilder = QueryBuilder()
        .equals('CodEmpresa', item.codEmpresa)
        .equals('CodCarrinhoPercurso', item.codCarrinhoPercurso)
        .equals('CodCarrinho', item.codCarrinho)
        .equals('Item', AppHelper.itemSequenceKey(item.item));

    final carrinhosPercursoEstagio = await CarrinhoPercursoEstagioServices()
        .select(carrinhosPercursoEstagioQueryBuilder);

    if (carrinho.length != 1 || carrinhosPercursoEstagio.length != 1) {
      return null;
    }

    return (
      carrinho: carrinho.single,
      estagio: carrinhosPercursoEstagio.single,
    );
  }

  Future<String?> _inconsistenciaFaltaEstoque() async {
    final itens = await _separarConsultaServices.leiturasAtivas();
    final pedido = await _separarConsultaServices.itensSaparar();
    final ativos = itens.where(
      (el) => el.situacao != ExpedicaoItemSituacaoModel.cancelado,
    );

    return SeparacaoCarrinhoValidacao.inconsistenciaFaltaEstoque(
      aSeparar: pedido.map(
        (el) => (
          codProduto: el.codProduto,
          codUnidadeMedida: el.codUnidadeMedida,
          quantidadeEscala4: el.demandaEscala4,
        ),
      ),
      fisico: ativos
          .where((el) => !ExpedicaoItemSituacaoModel.isQuebra(el.situacao))
          .map(
            (el) => (
              codProduto: el.codProduto,
              codUnidadeMedida: el.codUnidadeMedida,
              quantidadeEscala4: el.quantidadeEscala4,
            ),
          ),
      faltas: ativos
          .where((el) => ExpedicaoItemSituacaoModel.isQuebra(el.situacao))
          .map(
            (el) => (
              codProduto: el.codProduto,
              codUnidadeMedida: el.codUnidadeMedida,
              quantidadeEscala4: el.quantidadeEscala4,
            ),
          ),
    );
  }

  Future<List<ExpedicaSeparacaoItemConsultaModel>>
  _itensNaoCanceladosDoCarrinho(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item,
  ) async {
    final itensSeparacao = await _separarConsultaServices.itensSeparacao();
    return itensSeparacao
        .where(
          (el) =>
              el.pertenceAoEstagio(
                codEmpresa: item.codEmpresa,
                codCarrinhoPercurso: item.codCarrinhoPercurso,
                item: item.item,
                codCarrinho: item.codCarrinho,
              ) &&
              el.situacao != ExpedicaoItemSituacaoModel.cancelado,
        )
        .toList();
  }

  bool _podeSalvarCarrinho(ExpedicaoCarrinhoPercursoEstagioConsultaModel item) {
    return item.situacao != ExpedicaoSituacaoModel.cancelada &&
        item.situacao != ExpedicaoSituacaoModel.separado &&
        !_bloqueada;
  }

  bool _podeReabrirCarrinho(
    ExpedicaoCarrinhoPercursoEstagioConsultaModel item,
  ) {
    return SeparacaoCarrinhoValidacao.podeReabrir(
      situacaoSeparacao: _separarConsulta.situacao,
      situacaoCarrinho: item.situacao,
    );
  }

  ExpedicaoCarrinhoPercursoEstagioConsultaModel? _carrinhoParaAtalho() {
    final selecionado = _separadoCarrinhoGridController.selectedItem;
    if (selecionado != null) return selecionado;
    final itens = _separadoCarrinhoGridController.itensSort;
    return itens.where(_podeSalvarCarrinho).firstOrNull ?? itens.firstOrNull;
  }

  Future<void> editCartFromShortcut() async {
    final item = _carrinhoParaAtalho();
    if (item == null) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Nenhum carrinho!',
        detail: 'Adicione um carrinho para editar.',
      );
      return;
    }

    await editCart(item);
  }

  Future<void> saveCartFromShortcut() async {
    final item = _separadoCarrinhoGridController.selectedItem;
    if (item == null || !_podeSalvarCarrinho(item)) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Nenhum carrinho!',
        detail: 'Selecione um carrinho aberto antes de salvar.',
      );
      return;
    }

    await saveCart(item);
  }

  Future<void> reopenCartFromShortcut() async {
    final selecionado = _separadoCarrinhoGridController.selectedItem;
    if (selecionado != null && _podeReabrirCarrinho(selecionado)) {
      await reopenCart(selecionado);
      return;
    }

    await MessageDialogView.show(
      context: Get.context!,
      message: 'Selecione um carrinho finalizado.',
      detail: 'Confira o carrinho antes de reabrir pelo F6.',
    );
  }

  Future<void> removeCartFromShortcut() async {
    final item = _separadoCarrinhoGridController.selectedItem;
    if (item == null || !_podeSalvarCarrinho(item)) {
      await MessageDialogView.show(
        context: Get.context!,
        message: 'Selecione um carrinho aberto.',
        detail: 'Confira o carrinho antes de cancelar.',
      );
      return;
    }

    await removeCart(item);
  }

  void _evetsCarrinhoGrid() {
    _separadoCarrinhoGridController.onPressedRemove = (item) async {
      await removeCart(item);
    };

    _separadoCarrinhoGridController.onPressedEdit = (item) async {
      await editCart(item);
    };

    _separadoCarrinhoGridController.onPressedSave = (item) async {
      await saveCart(item);
    };

    _separadoCarrinhoGridController.onPressedReopen = (item) async {
      await reopenCart(item);
    };
  }

  void _liteners() {
    final carrinhoPercursoEvent =
        CarrinhoPercursoEstagioEventRepository.instancia;
    const uuid = Uuid();

    //insert carrinho
    carrinhoPercursoEvent.addListener(
      RepositoryEventListenerModel(
        id: uuid.v4(),
        event: Event.insert,
        allEvent: false,
        callback: (data) async {
          if (isClosed ||
              _separarConsulta.situacao == ExpedicaoSituacaoModel.cancelada) {
            return;
          }
          for (var el in data.mutation) {
            try {
              final car =
                  ExpedicaoCarrinhoPercursoEstagioConsultaModel.fromJson(el);

              if (car.codEmpresa != _processoExecutavel.codEmpresa ||
                  car.origem != _processoExecutavel.origem ||
                  car.codOrigem != _processoExecutavel.codOrigem) {
                continue;
              }

              final alreadyInGrid = _separadoCarrinhoGridController.itens.any(
                (el) =>
                    el.codCarrinhoPercurso == car.codCarrinhoPercurso &&
                    el.item == car.item,
              );
              if (alreadyInGrid) {
                _separadoCarrinhoGridController.updateGrid(car);
              } else {
                _separadoCarrinhoGridController.addGrid(car);
              }
              _separadoCarrinhoGridController.update();
              AppSocketListenLog.applied(
                origem: 'SeparadoCarrinhosController.insert',
                situacao: car.situacao,
                extra: 'carrinho=${car.codCarrinho} item=${car.item}',
              );
            } catch (error) {
              AppSocketListenLog.error(
                'SeparadoCarrinhosController.insert',
                error,
              );
            }
          }
        },
      ),
    );

    //Update carrinho
    carrinhoPercursoEvent.addListener(
      RepositoryEventListenerModel(
        id: uuid.v4(),
        event: Event.update,
        allEvent: true,
        callback: (data) async {
          if (isClosed ||
              _separarConsulta.situacao == ExpedicaoSituacaoModel.cancelada) {
            return;
          }
          for (var el in data.mutation) {
            try {
              final car =
                  ExpedicaoCarrinhoPercursoEstagioConsultaModel.fromJson(el);

              if (car.codEmpresa != _processoExecutavel.codEmpresa ||
                  car.origem != _processoExecutavel.origem ||
                  car.codOrigem != _processoExecutavel.codOrigem) {
                continue;
              }

              _separadoCarrinhoGridController.updateGrid(car);
              _separadoCarrinhoGridController.update();
              AppSocketListenLog.applied(
                origem: 'SeparadoCarrinhosController.update',
                situacao: car.situacao,
                extra: 'carrinho=${car.codCarrinho} item=${car.item}',
              );
            } catch (error) {
              AppSocketListenLog.error(
                'SeparadoCarrinhosController.update',
                error,
              );
            }
          }
        },
      ),
    );

    //Delete carrinho
    carrinhoPercursoEvent.addListener(
      RepositoryEventListenerModel(
        id: uuid.v4(),
        event: Event.delete,
        allEvent: false,
        callback: (data) async {
          if (isClosed ||
              _separarConsulta.situacao == ExpedicaoSituacaoModel.cancelada) {
            return;
          }
          for (var el in data.mutation) {
            try {
              final car =
                  ExpedicaoCarrinhoPercursoEstagioConsultaModel.fromJson(el);

              if (car.codEmpresa != _processoExecutavel.codEmpresa ||
                  car.origem != _processoExecutavel.origem ||
                  car.codOrigem != _processoExecutavel.codOrigem) {
                continue;
              }

              _separadoCarrinhoGridController.removeGrid(car);
              _separadoCarrinhoGridController.update();
              AppSocketListenLog.applied(
                origem: 'SeparadoCarrinhosController.delete',
                situacao: car.situacao,
                extra: 'carrinho=${car.codCarrinho} item=${car.item}',
              );
            } catch (error) {
              AppSocketListenLog.error(
                'SeparadoCarrinhosController.delete',
                error,
              );
            }
          }
        },
      ),
    );
  }
}
