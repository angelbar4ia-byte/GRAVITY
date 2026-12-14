/// Une los pagos grandes (el repositorio de previsión) con lo de Finanzas para
/// que el plan semanal, la foto y el cierre los vean (Fase 8, etapa 5;
/// `docs/specs/fase-8-finanzas-presupuesto-seccion.md`, secciones 3.3 y 4.2).
///
/// El dominio arma el plan con `DatosFinanzas`; los pagos grandes viven en su
/// propio repositorio (sus escrituras van por RPC). Aquí se juntan **en
/// memoria**, sin escribir nada: una sola cascada, con la aportación de cada
/// sobre como una partida más (`OrigenPartida.prevision`). Lo que antes se
/// sumaba aparte (y contaba dos veces) ya no existe.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart';

import 'repositorio_prevision.dart';

/// Devuelve [base] con los gastos previsibles y sus sobres de [prevision].
///
/// Guarda el último resultado: mientras no cambie ninguna de las dos
/// entradas (misma instancia), devuelve el mismo objeto, para que armar el
/// plan muchas veces no copie las listas cada vez.
class FusionDePrevision {
  DatosFinanzas? _base;
  DatosPrevision? _prevision;
  DatosFinanzas? _resultado;

  DatosFinanzas aplicar(DatosFinanzas base, DatosPrevision prevision) {
    if (prevision.gastos.isEmpty && prevision.sobres.isEmpty) {
      // Sin pagos grandes no hay nada que unir (y la base puede traer los
      // suyos, como en las pruebas del dominio).
      return base;
    }
    if (identical(_base, base) && identical(_prevision, prevision)) {
      return _resultado!;
    }
    final r = base.copiar(
      gastosPrevisibles: prevision.gastos,
      sobresPrevision: prevision.sobres,
    );
    _base = base;
    _prevision = prevision;
    _resultado = r;
    return r;
  }
}
