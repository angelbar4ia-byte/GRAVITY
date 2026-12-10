/// Casos de uso del lector de estados de cuenta en PDF (Fase 8, F1): proponer
/// la tarjeta, armar los avisos de la vista previa y **guardar** el corte
/// (con `via = 'pdf'`, id estable, reimportar no duplica) y, solo si la persona
/// lo pide, los cargos del banco como gasto financiero.
///
/// - **Nada antes de confirmar (R3):** leer, cuadrar y mostrar la vista previa
///   no escriben nada. [ServicioEstadoCuentaPdf.guardar] es lo único que
///   escribe y exige señal (como la captura a mano de la regla 9).
/// - **Permisos por libro (D19):** solo quien escribe en el libro de la
///   tarjeta; la cuenta maestra solo lee; en el libro de Papá cada cambio pide
///   motivo.
/// - **El límite disponible del PDF es referencia (R13):** ni cambia el límite
///   de la ficha ni el disponible de D35; solo se avisa si difiere.
/// - **Cargos del banco (R14):** sin casilla marcada no se crea ningún
///   movimiento; con ella, `via = importacion` (no se bloquea por límite, D35)
///   e ids derivados del estado (reimportar no duplica).
/// - **Cero texto del PDF (R6):** los errores son frases fijas; nada de aquí
///   lleva cifras en un mensaje.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart';

import '../casos_uso/servicio_finanzas.dart';
import '../datos/repositorio.dart';
import 'claves_id_pdf.dart';

/// Una tarjeta donde se puede guardar el estado.
class TarjetaCandidata {
  const TarjetaCandidata({
    required this.deuda,
    required this.libroNombre,
    required this.esDeLibroRepresentado,
    required this.sugerida,
  });

  final Deuda deuda;
  final String libroNombre;

  /// El libro es el de Papá (representado): cada cambio pide un motivo.
  final bool esDeLibroRepresentado;

  /// El emisor del PDF coincide con el acreedor o el nombre de la tarjeta.
  final bool sugerida;

  String get titulo => deuda.titulo;
}

/// Los avisos de la vista previa (6.3). Ninguno bloquea y ninguno cambia nada.
enum IdAvisoPdf {
  limiteDisponibleDistinto,
  limiteDeLaFichaDistinto,
  sobregiro,
  tasaDistinta,
  fechaLimiteDistinta,
  posibleDuplicadoDeCargos,
}

/// Un aviso con su frase fija y, si hace falta, las cifras (que la pantalla
/// dibuja ocultables, no dentro del texto).
class AvisoDeVistaPrevia {
  const AvisoDeVistaPrevia(
    this.id,
    this.texto, {
    this.cifras = const [],
    this.abrirFicha = false,
    this.pideConfirmar = false,
  });

  final IdAvisoPdf id;
  final String texto;

  /// `(etiqueta, centavos)`: las cifras del aviso, con su rótulo.
  final List<({String etiqueta, int centavos})> cifras;

  /// Ofrece «Abrir la ficha» (el límite solo se edita ahí, R13).
  final bool abrirFicha;

  /// La persona debe confirmar para guardar (tasa distinta, regla 9).
  final bool pideConfirmar;
}

/// Un cargo del banco que se puede registrar como gasto financiero.
class CargoDelBanco {
  const CargoDelBanco(this.concepto, this.titulo, this.centavos);

  /// `intereses`, `comisiones` o `iva` (token fijo para el id).
  final String concepto;
  final String titulo;
  final int centavos;
}

/// Lo que la pantalla necesita saber de un corte para una tarjeta.
class VistaPreviaDeCorte {
  const VistaPreviaDeCorte({
    required this.estadoId,
    required this.yaGuardado,
    required this.avisos,
    required this.cargos,
    required this.cargosYaRegistrados,
  });

  /// El id estable del estado de cuenta (UUID v5, R11).
  final String estadoId;

  /// Ya hay un registro con el mismo corte **y los mismos valores**.
  final bool yaGuardado;
  final List<AvisoDeVistaPrevia> avisos;

  /// Los cargos que la casilla registraría (intereses, comisiones, IVA).
  final List<CargoDelBanco> cargos;

  /// Esos cargos ya están en el libro (con los ids derivados de este estado).
  final bool cargosYaRegistrados;

  int get totalDeCargos => cargos.fold(0, (s, c) => s + c.centavos);

  bool get requiereConfirmarTasa => avisos.any((a) => a.pideConfirmar);
}

/// Lo que devolvió guardar.
class ResultadoDeGuardado {
  const ResultadoDeGuardado({
    required this.estado,
    required this.yaEstaba,
    required this.cargosCreados,
  });

  final EstadoDeCuenta estado;

  /// El corte ya estaba guardado con los mismos valores: no se agregó nada.
  final bool yaEstaba;

  /// Cuántos movimientos de cargos del banco se crearon.
  final int cargosCreados;
}

class ServicioEstadoCuentaPdf {
  ServicioEstadoCuentaPdf(this.base, {this.hayRed});

  final ServicioFinanzas base;

  /// Si hay red ahora (`null`: se supone que sí).
  final bool Function()? hayRed;

  DatosFinanzas get _d => base.datos;

  void _exigirSenal() {
    if (hayRed != null && !hayRed!()) throw ErrorFinanzas.necesitaConexion;
  }

  bool _puedeEscribir(String libroId) {
    try {
      base.exigirEscribir(libroId);
      return true;
    } on ErrorFinanzas {
      return false;
    }
  }

  // ----------------------------------------------------------- las tarjetas

  /// Las tarjetas (deudas activas con cuenta de tarjeta) de los libros donde la
  /// persona **puede escribir**, con la sugerida primero. Vacía para la cuenta
  /// maestra y para quien solo lee (R1, EC2).
  ///
  /// [estado] puede ser `null` (el PDF no se pudo leer y solo se ofrece
  /// capturar a mano): entonces ninguna se sugiere.
  List<TarjetaCandidata> tarjetas(EstadoCuentaLeido? estado) {
    final emisor = normalizarNombre(
      (estado?.emisor ?? '').replaceAll('_', ' '),
    );
    final lista = <TarjetaCandidata>[];
    for (final d in _d.deudas) {
      if (!d.activa) continue;
      final cuenta = d.cuentaPasivoId == null
          ? null
          : _d.cuenta(d.cuentaPasivoId!);
      if (cuenta?.tipo != TipoCuenta.tarjeta) continue;
      if (!_puedeEscribir(d.libroId)) continue;
      final libro = _d.libro(d.libroId);
      if (libro == null) continue;
      final nombre = normalizarNombre(d.acreedor ?? d.nombre);
      lista.add(
        TarjetaCandidata(
          deuda: d,
          libroNombre: libro.nombre,
          esDeLibroRepresentado: libro.tipo == TipoLibro.representado,
          sugerida: emisor.isNotEmpty && nombre.contains(emisor),
        ),
      );
    }
    lista.sort((a, b) {
      if (a.sugerida != b.sugerida) return a.sugerida ? -1 : 1;
      return a.titulo.compareTo(b.titulo);
    });
    return lista;
  }

  /// La tarjeta que se preselecciona: la **única** sugerida por el emisor, o la
  /// única que hay. Si hay duda, ninguna (la persona elige).
  TarjetaCandidata? preseleccion(List<TarjetaCandidata> candidatas) {
    final sugeridas = candidatas.where((t) => t.sugerida).toList();
    if (sugeridas.length == 1) return sugeridas.single;
    if (candidatas.length == 1) return candidatas.single;
    return null;
  }

  // ---------------------------------------------------------- vista previa

  Deuda _tarjeta(String deudaId) {
    final deuda = _d.deudas.where((d) => d.id == deudaId).firstOrNull;
    final cuenta = deuda?.cuentaPasivoId == null
        ? null
        : _d.cuenta(deuda!.cuentaPasivoId!);
    if (deuda == null || cuenta?.tipo != TipoCuenta.tarjeta) {
      throw const ErrorFinanzas(
        'Elige una tarjeta de crédito para guardar el estado de cuenta.',
      );
    }
    return deuda;
  }

  /// Los cargos del banco del corte (solo los de importe mayor que cero).
  List<CargoDelBanco> cargosDe(EstadoCuentaLeido e) => [
    if ((e.interesesOrdinarios ?? 0) > 0)
      CargoDelBanco('intereses', 'Intereses', e.interesesOrdinarios!),
    if ((e.comisiones ?? 0) > 0)
      CargoDelBanco('comisiones', 'Comisiones', e.comisiones!),
    if ((e.iva ?? 0) > 0) CargoDelBanco('iva', 'IVA', e.iva!),
  ];

  String _idEstado(Deuda deuda, EstadoCuentaLeido e) => idDeEstadoCuentaPdf(
    deudaId: deuda.id,
    fechaCorte: '${e.fechaCorte}',
    huellaCanonica: e.huellaCanonica,
  );

  /// Lo que se muestra de [estado] para la tarjeta [deudaId]: si ya estaba
  /// guardado y los avisos (6.3). **Solo lee**: no escribe nada.
  VistaPreviaDeCorte vistaPrevia(EstadoCuentaLeido estado, String deudaId) {
    final deuda = _tarjeta(deudaId);
    final corte = estado.fechaCorte;
    final id = _idEstado(deuda, estado);
    final cargos = cargosDe(estado);
    final yaGuardado = _d.estadosDeCuenta.any((x) => x.id == id);
    final idsCargos = {
      for (final c in cargos) idDeCargoDelBanco(id, c.concepto),
    };
    final existentes = _d.movimientos.map((m) => m.id).toSet();
    final cargosYa =
        cargos.isNotEmpty && idsCargos.every((i) => existentes.contains(i));
    return VistaPreviaDeCorte(
      estadoId: id,
      yaGuardado: yaGuardado,
      cargos: cargos,
      cargosYaRegistrados: cargosYa,
      avisos: corte == null ? const [] : _avisos(deuda, estado, corte, idsCargos),
    );
  }

  List<AvisoDeVistaPrevia> _avisos(
    Deuda deuda,
    EstadoCuentaLeido e,
    Fecha corte,
    Set<String> idsDeEstosCargos,
  ) {
    final avisos = <AvisoDeVistaPrevia>[];
    final cuenta = _d.cuenta(deuda.cuentaPasivoId!);

    // Límite disponible distinto del que calcula el libro al corte.
    final pdf = e.limiteDisponible;
    final libro = disponibleDelLibroAlCorte(_d, deuda.id, corte);
    if (pdf != null && libro != null && pdf != libro) {
      avisos.add(
        AvisoDeVistaPrevia(
          IdAvisoPdf.limiteDisponibleDistinto,
          'El límite disponible de tu estado de cuenta es distinto del que '
          'calcula la app a esa fecha. Puede ser por compras sin capturar, '
          'pagos pendientes o compras a meses. No se cambia nada: es solo una '
          'referencia.',
          cifras: [
            (etiqueta: 'Según el estado de cuenta', centavos: pdf),
            (etiqueta: 'Según la app al corte', centavos: libro),
            (etiqueta: 'Diferencia', centavos: pdf - libro),
          ],
        ),
      );
    }

    // Límite de la ficha distinto del límite de crédito del PDF.
    final limitePdf = e.limiteCredito;
    final limiteFicha = cuenta?.limiteCentavos;
    if (limitePdf != null &&
        limiteFicha != null &&
        limiteFicha > 0 &&
        limitePdf != limiteFicha) {
      avisos.add(
        AvisoDeVistaPrevia(
          IdAvisoPdf.limiteDeLaFichaDistinto,
          'El límite de crédito de tu estado de cuenta es distinto del de la '
          'ficha de la tarjeta. El límite solo se cambia en la ficha.',
          cifras: [
            (etiqueta: 'Según el estado de cuenta', centavos: limitePdf),
            (etiqueta: 'En la ficha', centavos: limiteFicha),
          ],
          abrirFicha: true,
        ),
      );
    }

    // Sobregiro: se muestra tal cual, como referencia.
    if (pdf != null && pdf < 0) {
      avisos.add(
        AvisoDeVistaPrevia(
          IdAvisoPdf.sobregiro,
          'Tu estado de cuenta muestra un límite disponible negativo '
          '(sobregiro). Aquí se ve tal cual; en el resto de la app el '
          'disponible nunca baja de cero.',
          cifras: [(etiqueta: 'Límite disponible', centavos: pdf)],
        ),
      );
    }

    // Tasa distinta de la de la deuda: avisa y pide confirmar (regla 9).
    final tasa = e.tasaOrdinariaPb;
    if (tasa != null &&
        deuda.tasaAnualPuntosBase > 0 &&
        tasa != deuda.tasaAnualPuntosBase) {
      avisos.add(
        const AvisoDeVistaPrevia(
          IdAvisoPdf.tasaDistinta,
          'La tasa de este estado de cuenta es distinta de la de la deuda. El '
          'corte se guarda con la tasa que dice el PDF y la tasa de la deuda '
          'no se cambia sola.',
          pideConfirmar: true,
        ),
      );
    }

    // Fecha límite distinta de la que calcula el calendario de la deuda.
    final limite = e.fechaLimitePago;
    if (limite != null) {
      try {
        final pagos = deuda.pagosEntre(
          corte,
          corte.sumarDias(70),
          _d.calendario,
        );
        if (pagos.isNotEmpty && pagos.first.ajustada != limite) {
          avisos.add(
            const AvisoDeVistaPrevia(
              IdAvisoPdf.fechaLimiteDistinta,
              'La fecha límite de pago de este estado de cuenta no coincide '
              'con la que calcula el calendario de la deuda. No se mueve el '
              'calendario.',
            ),
          );
        }
      } catch (_) {
        // Sin calendario utilizable: no hay nada que comparar.
      }
    }

    // Posible duplicado: ya hay un gasto financiero de la tarjeta con el mismo
    // importe cerca del corte (capturado a mano o de otra importación).
    final importes = {
      for (final c in cargosDe(e)) c.centavos,
      if (cargosDe(e).length > 1) cargosDe(e).fold(0, (s, c) => s + c.centavos),
    };
    if (importes.isNotEmpty) {
      final ocupados = {
        for (final m in _d.movimientos)
          if (m.anulaA != null) m.anulaA!,
      };
      final hay = _d.movimientos.any(
        (m) =>
            m.tipo == TipoMovimiento.gasto &&
            m.cuentaOrigenId == deuda.cuentaPasivoId &&
            m.anulaA == null &&
            !ocupados.contains(m.id) &&
            !idsDeEstosCargos.contains(m.id) &&
            esCargoDelBanco(_d, m) &&
            importes.contains(m.monto) &&
            m.fecha.diasHasta(corte).abs() <= 10,
      );
      if (hay) {
        avisos.add(
          const AvisoDeVistaPrevia(
            IdAvisoPdf.posibleDuplicadoDeCargos,
            'Parece que ya registraste estos cargos del banco cerca del '
            'corte. Si marcas la casilla de abajo podrían quedar repetidos.',
          ),
        );
      }
    }
    return avisos;
  }

  // ----------------------------------------------------------------- guardar

  /// Guarda el corte leído de un PDF en [deudaId]: **solo agregar**, con
  /// `via = 'pdf'`, id UUID v5 de `estado-cuenta:<deuda>:<corte>:<huella>` y
  /// `limite_disponible_origen = 'pdf'`. Si ya había un registro igual,
  /// no hace nada y lo dice ([ResultadoDeGuardado.yaEstaba]).
  ///
  /// Con [registrarCargos] (casilla **sin marcar por omisión**, P4) agrega,
  /// además, los intereses, comisiones e IVA como gasto financiero desde la
  /// tarjeta, con la fecha del corte y `via = importacion`.
  ///
  /// [confirmoTasa] es obligatorio si la tasa del PDF difiere de la de la deuda.
  /// [motivo]: en el libro de Papá, 3 caracteres visibles.
  ///
  /// **Necesita señal.** Lanza [ErrorFinanzas] con frases fijas.
  Future<ResultadoDeGuardado> guardar({
    required AnalisisDeEstadoCuenta analisis,
    required String deudaId,
    bool registrarCargos = false,
    bool confirmoTasa = false,
    String? motivo,
  }) async {
    final e = analisis.estado;
    if (e == null || !analisis.puedeGuardar) {
      throw const ErrorFinanzas(
        'Las cifras de este PDF no cuadran entre sí: no se guarda nada.',
      );
    }
    _exigirSenal();
    final deuda = _tarjeta(deudaId);
    base.exigirEscribir(deuda.libroId);
    final quien = base.quienDe(deuda.libroId, motivo);

    final corte = e.fechaCorte;
    final limite = e.fechaLimitePago;
    final saldo = e.saldoAlCorteParaGuardar;
    final pagoMinimo = e.pagoMinimo;
    final pagoSinIntereses = e.pagoSinInteresesParaGuardar;
    if (corte == null ||
        limite == null ||
        saldo == null ||
        pagoMinimo == null ||
        pagoSinIntereses == null) {
      throw const ErrorFinanzas(
        'Falta un dato del estado de cuenta: no se guarda nada.',
      );
    }
    final vista = vistaPrevia(e, deudaId);
    if (vista.requiereConfirmarTasa && !confirmoTasa) {
      throw const ErrorFinanzas(
        'La tasa del PDF es distinta de la de la deuda: confirma para guardar.',
      );
    }

    final id = vista.estadoId;
    final existente = _d.estadosDeCuenta.where((x) => x.id == id).firstOrNull;
    final vigente = estadoVigenteDelCorte(_d.estadosDeCuenta, deudaId, corte);
    EstadoDeCuenta estado;
    final yaEstaba = existente != null;
    if (existente != null) {
      estado = existente;
    } else {
      // Más reciente que el vigente del corte aunque el reloj vaya atrasado
      // (una corrección entra como el registro más reciente, regla 12).
      final ahora = vigente != null && !base.ahora.isAfter(vigente.registradoEn)
          ? vigente.registradoEn.add(const Duration(milliseconds: 1))
          : base.ahora;
      final disponible = e.limiteDisponible;
      estado = EstadoDeCuenta(
        id: id,
        libroId: deuda.libroId,
        deudaId: deudaId,
        fechaCorte: corte,
        fechaLimitePago: limite,
        saldoAlCorte: saldo,
        pagoMinimo: pagoMinimo,
        pagoSinIntereses: pagoSinIntereses,
        intereses: e.interesesParaGuardar ?? 0,
        cargos: e.cargosParaGuardar ?? 0,
        tasaDeclaradaPb: e.tasaDeclaradaParaGuardar,
        catPb: e.catPb,
        limiteDisponible: disponible,
        limiteDisponibleOrigen: disponible == null
            ? null
            : OrigenLimiteDisponible.pdf,
        via: ViaEstadoCuenta.pdf,
        limiteCredito: e.limiteCredito,
        registradoEn: ahora,
      );
    }

    // Los cargos se validan ANTES de escribir el estado: si no hay dónde
    // registrarlos, no queda un corte guardado a medias.
    var movimientos = <Movimiento>[];
    if (registrarCargos && vista.cargos.isNotEmpty) {
      final destino = _cuentaDeGastoFinanciero();
      final existentes = _d.movimientos.map((m) => m.id).toSet();
      final ahora = base.ahora;
      for (final c in vista.cargos) {
        final cargoId = idDeCargoDelBanco(id, c.concepto);
        if (existentes.contains(cargoId)) continue;
        movimientos.add(
          Movimiento(
            id: cargoId,
            tipo: TipoMovimiento.gasto,
            fecha: corte,
            registradoEn: ahora,
            cuentaOrigenId: deuda.cuentaPasivoId!,
            cuentaDestinoId: destino,
            monto: c.centavos,
            realizadoPor: quien.realizadoPor,
            registradoPor: base.personaId,
            via: ViaCaptura.importacion,
            nota: '${c.titulo} del estado de cuenta',
            motivo: motivo?.trim().isEmpty ?? true ? null : motivo!.trim(),
            enNombreDe: quien.enNombreDe,
          ),
        );
      }
    }

    if (!yaEstaba) {
      await base.repositorio.agregarEstadoDeCuenta(estado);
    }
    if (movimientos.isNotEmpty) {
      await base.repositorio.agregarMovimientos(movimientos);
    }
    base.avisarCambioDeLibro(deuda.libroId);
    return ResultadoDeGuardado(
      estado: estado,
      yaEstaba: yaEstaba,
      cargosCreados: movimientos.length,
    );
  }

  /// La cuenta de **gasto financiero** del hogar (intereses y cargos).
  String _cuentaDeGastoFinanciero() {
    final cuenta = _d.cuentas
        .where(
          (c) =>
              c.tipo == TipoCuenta.gastoFinanciero &&
              c.estado == EstadoCuenta.activa,
        )
        .firstOrNull;
    if (cuenta == null) {
      throw const ErrorFinanzas(
        'Falta la cuenta de gasto financiero (intereses y cargos) para '
        'registrar los cargos del banco. Créala primero en Cuentas.',
      );
    }
    return cuenta.id;
  }
}
