abstract class ExpedicaoSituacaoModel {
  static const aguardando = 'AGUARDANDO';
  static const emPausa = 'EM PAUSA';
  static const pausada = 'PAUSADA';
  static const emAndamento = 'EM ANDAMENTO';
  static const emSeparacao = 'EM SEPARACAO';
  static const emConverencia = 'EM CONFERENCIA';
  static const emEntrega = 'EM ENTREGA';
  static const separando = 'SEPARANDO';
  static const separado = 'SEPARADO';
  static const conferindo = 'CONFERINDO';
  static const conferido = 'CONFERIDO';
  static const embalando = 'EMBALANDO';
  static const embalado = 'EMBALADO';
  static const entregue = 'ENTREGUE';
  static const finalizada = 'FINALIZADA';
  static const cancelada = 'CANCELADA';
  static const devolvida = 'DEVOLVIDA';
  static const agrupado = 'AGRUPADO';
  static const naoLocalizada = 'NÃO LOCALIZADO';
  static const separadoParcial = 'SEPARADO PARCIAL';
  static const pendenciaEstoque = 'PENDENCIA ESTOQUE';

  static const pausasConferencia = {emPausa, pausada};
  static const emCursoCO = {emConverencia, emAndamento};
  static const retomaveisCO = {...pausasConferencia, ...emCursoCO};

  static bool permiteAbrirCO(String documento, String? percurso) =>
      switch (documento) {
        aguardando => percurso == separado || percurso == separadoParcial,
        emConverencia => percurso == emConverencia,
        emAndamento => emCursoCO.contains(percurso),
        emPausa || pausada => retomaveisCO.contains(percurso),
        _ => false,
      };

  static const resultadosSeparacao = {
    separado,
    separadoParcial,
    pendenciaEstoque,
  };

  static bool fechadaComFalta(String situacao) {
    return situacao == separadoParcial || situacao == pendenciaEstoque;
  }

  static bool encerrada(String situacao) {
    return situacao == separado ||
        situacao == cancelada ||
        fechadaComFalta(situacao);
  }

  static bool permiteEdicaoSE(String estado) =>
      estado == aguardando || estado == separando;

  static bool retrocedeSeparacao(String atual, String recebida) =>
      (atual == conferido && recebida != cancelada && recebida != conferido) ||
      (atual == cancelada && recebida != cancelada) ||
      (encerrada(atual) && !encerrada(recebida) && recebida != conferido);

  // Um aviso da edição de observações pode chegar depois do F12.
  static bool retrocedeConferencia(String atual, String recebida) =>
      atual == conferido &&
      const {aguardando, ...retomaveisCO}.contains(recebida);

  static bool bloqueiaObservacao(String situacao) {
    return situacao == separado ||
        situacao == conferido ||
        fechadaComFalta(situacao);
  }

  static Map<String, String> situacao = {
    aguardando: 'Aguardando',
    emPausa: 'Em Pausa',
    pausada: 'Pausada',
    emAndamento: 'Em Andamento',
    emSeparacao: 'Em Separação',
    emConverencia: 'Em Conferência',
    emEntrega: 'Em Entrega',
    separando: 'Separando',
    separado: 'Separado',
    conferindo: 'Conferindo',
    conferido: 'Conferido',
    embalando: 'Embalando',
    embalado: 'Embalado',
    entregue: 'Entregue',
    finalizada: 'Finalizada',
    cancelada: 'Cancelada',
    devolvida: 'Devolvida',
    agrupado: 'Agrupado',
    naoLocalizada: 'Não Localizada',
    separadoParcial: 'Separado parcial',
    pendenciaEstoque: 'Pendência de estoque',
    '': '',
  };
}
