/// Casos de uso de los pagos grandes, la conversión de reservas, Imprevistos y
/// sus avisos (Fase 8, etapa 5;
/// `docs/specs/fase-8-finanzas-presupuesto-seccion.md`, secciones 3 a 6).
///
/// - Cada acción revisa el permiso en el libro antes de llamar al servidor
///   (espejo de `fin_puede`): **crear, ajustar, deshacer y dar de baja**
///   administran; **vincular un pago** lo puede quien escribe en el libro.
/// - Todo va por las RPC del servidor, idempotentes por el id del cliente
///   (`ClavesId`): un doble toque o un reintento no duplica nada. Sin señal se
///   lanza [ErrorFinanzas.conexion].
/// - Los errores del servidor se traducen aquí a mensajes en español, **sin
///   códigos ni cifras** (42501, 22023, 23505, 55000 y 23503).
/// - **La app propone y la persona confirma**: este servicio ejecuta lo que ya
///   se confirmó; no mueve dinero ni cambia nada solo.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart';

import '../datos/repositorio.dart';
import '../datos/repositorio_prevision.dart';
import '../estado/presupuesto_prevision.dart';
import 'servicio_finanzas.dart';

/// Qué operación se tradujo (cambia el texto de algunos errores).
enum OperacionDePrevision { crear, ajustar, vincular, deshacer, darDeBaja }

class ServicioPrevision {
  ServicioPrevision({required this.finanzas, required this.repositorio});

  final ServicioFinanzas finanzas;
  final RepositorioPrevision repositorio;

  Fecha get hoy => finanzas.hoy;

  /// Traduce lo que respondió el servidor a un mensaje claro, en español y sin
  /// códigos (`42501`, `22023`, `23505`, `55000`, `23503`).
  static ErrorFinanzas traducir(ErrorFinanzas e, OperacionDePrevision op) {
    if (e.sinConexion) return e;
    final codigo = e.codigoServidor;
    if (codigo == null) return e;
    final texto = switch ((codigo, op)) {
      ('42501', _) =>
        'No tienes permiso para hacer este cambio en los pagos grandes de '
            'este libro.',
      ('22023', OperacionDePrevision.crear) =>
        'Revisa los datos: el nombre, el monto, el ciclo, la fecha o las '
            'cuentas no son válidos.',
      ('22023', OperacionDePrevision.ajustar) =>
        'El monto o la fecha no son válidos. El monto no puede quedar por '
            'debajo de lo que ya tenías apartado al crear el sobre.',
      ('22023', OperacionDePrevision.vincular) =>
        'Ese movimiento no es un gasto vigente de este libro y de la '
            'categoría del pago grande.',
      ('23505', OperacionDePrevision.crear) =>
        'Ya tienes un pago grande con ese nombre. Elige otro nombre.',
      ('23505', OperacionDePrevision.vincular) =>
        'Ese gasto ya pagó otro sobre. Elige otro.',
      ('55000', OperacionDePrevision.ajustar) =>
        'Ese sobre ya está pagado o dado de baja: ya no se ajusta.',
      ('55000', OperacionDePrevision.vincular) =>
        'Ese sobre ya está pagado con otro gasto o fue dado de baja.',
      ('55000', OperacionDePrevision.deshacer) =>
        'No se puede deshacer este pago: el gasto sigue vigente (anúlalo '
            'primero en Movimientos) o el ciclo siguiente ya tiene historia.',
      ('23503', _) =>
        'Falta un dato del que depende este pago grande (la cuenta, la '
            'categoría o el gasto). Actualiza e inténtalo de nuevo.',
      _ =>
        'No se pudo guardar el cambio. No se perdió nada: revisa tu conexión '
            'e inténtalo de nuevo.',
    };
    return ErrorFinanzas(texto, codigoServidor: codigo);
  }

  Future<T> _servidor<T>(
    OperacionDePrevision op,
    Future<T> Function() accion,
  ) async {
    try {
      return await accion();
    } on ErrorFinanzas catch (e) {
      throw traducir(e, op);
    } on ArgumentError catch (e) {
      throw ErrorFinanzas('${e.message}');
    }
  }

  // ------------------------------------------------------------- crear

  /// Crea el pago grande y el sobre de su primer ciclo. [gastoId] lo pone la
  /// pantalla **una vez por formulario**: tocar dos veces o reintentar manda el
  /// mismo id y el servidor devuelve el mismo sobre.
  Future<String> crear({
    required String gastoId,
    required String libroId,
    required String nombre,
    required String cuentaGastoId,
    required int monto,
    required Fecha primerVencimiento,
    String? categoriaId,
    int? cicloMeses,
    ReglaDiaInhabil regla = ReglaDiaInhabil.siguienteDiaHabil,
    int apartadoInicial = 0,
    String? cuentaDestinoId,
    Prioridad prioridad = Prioridad.necesario,
    bool protegida = false,
  }) async {
    finanzas.exigirAdministrar(libroId);
    final gasto = GastoPrevisible(
      id: gastoId,
      libroId: libroId,
      nombre: nombre.trim(),
      cuentaGastoId: cuentaGastoId,
      categoriaId: categoriaId,
      montoEstimado: monto,
      cicloMeses: cicloMeses,
      primerVencimiento: primerVencimiento,
      regla: regla,
      prioridad: prioridad,
      protegida: protegida,
    );
    try {
      gasto.validar();
    } on ArgumentError catch (e) {
      throw ErrorFinanzas('${e.message}');
    }
    if (apartadoInicial < 0 || apartadoInicial > monto) {
      throw const ErrorFinanzas(
        'Lo que ya tienes apartado no puede pasar del monto del pago.',
      );
    }
    return _servidor(
      OperacionDePrevision.crear,
      () => repositorio.crear(
        gastoId: gastoId,
        libroId: libroId,
        nombre: gasto.nombre,
        cuentaGastoId: cuentaGastoId,
        monto: monto,
        primerVencimiento: primerVencimiento,
        categoriaId: categoriaId,
        cicloMeses: cicloMeses,
        regla: regla,
        apartadoInicial: apartadoInicial,
        cuentaDestinoId: cuentaDestinoId,
        prioridad: prioridad,
        protegida: protegida,
      ),
    );
  }

  // ------------------------------------------------------------ ajustar

  String _libroDeSobre(String sobreId) {
    final s = repositorio.actuales.sobre(sobreId);
    final g = s == null ? null : repositorio.actuales.gasto(s.gastoId);
    if (g == null) throw const ErrorFinanzas('Ese pago grande ya no existe.');
    return g.libroId;
  }

  /// Cambia el monto y/o el vencimiento del sobre abierto. Con
  /// [AlcanceDelAjuste.esteYSiguientes] cambia también el monto de los ciclos
  /// siguientes. Rige desde la semana siguiente si la actual ya está activada
  /// (su plan es una foto).
  Future<void> ajustar({
    required String sobreId,
    int? objetivo,
    Fecha? vencimiento,
    AlcanceDelAjuste alcance = AlcanceDelAjuste.soloEste,
  }) async {
    finanzas.exigirAdministrar(_libroDeSobre(sobreId));
    if (objetivo == null && vencimiento == null) {
      throw const ErrorFinanzas('No cambiaste nada.');
    }
    if (objetivo != null && (objetivo < 1 || objetivo > maximoMontoPrevisible)) {
      throw const ErrorFinanzas('Escribe un monto mayor que cero.');
    }
    return _servidor(
      OperacionDePrevision.ajustar,
      () => repositorio.ajustar(
        sobreId: sobreId,
        objetivo: objetivo,
        vencimiento: vencimiento,
        alcance: alcance,
      ),
    );
  }

  // ------------------------------------------------------- pagar y deshacer

  /// Vincula un gasto ya registrado como el pago del sobre. Lo puede hacer
  /// quien escribe en el libro (el servidor lo vuelve a comprobar).
  Future<String?> pagarDesdeSobre({
    required String sobreId,
    required String movimientoId,
  }) async {
    finanzas.exigirEscribir(_libroDeSobre(sobreId));
    return _servidor(
      OperacionDePrevision.vincular,
      () => repositorio.vincularPago(
        sobreId: sobreId,
        movimientoId: movimientoId,
      ),
    );
  }

  Future<void> deshacerPago(String sobreId) async {
    finanzas.exigirAdministrar(_libroDeSobre(sobreId));
    return _servidor(
      OperacionDePrevision.deshacer,
      () => repositorio.deshacerPago(sobreId),
    );
  }

  Future<void> darDeBaja(String gastoId) async {
    final g = repositorio.actuales.gasto(gastoId);
    if (g == null) throw const ErrorFinanzas('Ese pago grande ya no existe.');
    finanzas.exigirAdministrar(g.libroId);
    return _servidor(
      OperacionDePrevision.darDeBaja,
      () => repositorio.darDeBaja(gastoId),
    );
  }

  // -------------------------------------------------------- convertir reserva

  /// Convierte una reserva en pago grande, **una por una y con la confirmación
  /// de la persona** (ya dada). Crea el pago grande y después da de baja la
  /// reserva para no contarla doble; si la baja falla, deshace el pago grande y
  /// la reserva queda como estaba (todo o nada). Con el id estable de la
  /// reserva, repetir la conversión no crea otro pago grande.
  ///
  /// [monto], [cicloMeses] y [vencimiento] salen de la propuesta o de lo que
  /// la persona completó: nunca se inventan.
  Future<void> convertirReserva(
    ConversionDeReserva propuesta, {
    required int monto,
    required int? cicloMeses,
    required Fecha vencimiento,
    ReglaDiaInhabil regla = ReglaDiaInhabil.siguienteDiaHabil,
    String? cuentaDestinoId,
    int apartadoInicial = 0,
  }) async {
    final reserva = propuesta.reserva;
    finanzas.exigirAdministrar(reserva.libroId);
    final id = idEstable(ClavesId.previsionDeReserva(reserva.id));
    try {
      propuesta
          .gastoPropuesto(
            id,
            monto: monto,
            ciclo: cicloMeses,
            vencimiento: vencimiento,
            regla: regla,
          )
          .validar();
    } on ArgumentError catch (e) {
      throw ErrorFinanzas('${e.message}');
    }
    await crear(
      gastoId: id,
      libroId: reserva.libroId,
      nombre: reserva.nombre,
      cuentaGastoId: reserva.cuentaGastoId,
      categoriaId: reserva.categoriaId,
      monto: monto,
      primerVencimiento: vencimiento,
      cicloMeses: cicloMeses,
      regla: regla,
      cuentaDestinoId: cuentaDestinoId,
      apartadoInicial: apartadoInicial,
      prioridad: reserva.prioridad,
      protegida: reserva.protegida,
    );
    try {
      await finanzas.darDeBajaCompromiso(reserva.id);
    } catch (_) {
      // Compensación: sin la baja de la reserva, el pago grande contaría doble.
      try {
        await repositorio.darDeBaja(id);
      } catch (_) {
        // Si tampoco se pudo, la pantalla avisa del posible doble conteo.
      }
      throw const ErrorFinanzas(
        'No se pudo convertir la reserva y quedó como estaba. No se perdió '
        'nada: inténtalo de nuevo.',
      );
    }
  }

  // ------------------------------------------------------------ Imprevistos

  /// Activa Imprevistos: crea la categoría «Imprevistos» si no existe (la
  /// persona ya lo confirmó) y la partida variable con rol imprevistos, al
  /// [monto] que dijo (por omisión el 5 % del ingreso semanal). Lo no gastado
  /// vuelve al remanente. Repetir no crea otra: el id es estable.
  Future<Sobre> activarImprevistos(String libroId, {required int monto}) async {
    finanzas.exigirAdministrar(libroId);
    if (monto <= 0) {
      throw const ErrorFinanzas('Escribe un monto mayor que cero.');
    }
    if (sobreImprevistos(finanzas.datos, libroId) != null) {
      throw const ErrorFinanzas('Imprevistos ya está activo en este libro.');
    }
    var categoria = categoriaImprevistos(finanzas.datos);
    categoria ??= await finanzas.crearCategoria(
      nombre: 'Imprevistos',
      prioridad: Prioridad.necesario,
      protegida: false,
    );
    final cuenta = finanzas.datos.arbol.cuentaGastoDe(categoria.id);
    if (cuenta == null) {
      throw const ErrorFinanzas(
        'La categoría Imprevistos no tiene cuenta de gasto.',
      );
    }
    final sobre = Sobre(
      id: idEstable(ClavesId.imprevistos(libroId)),
      libroId: libroId,
      cuentaGastoId: cuenta,
      nombre: 'Imprevistos',
      montoSemanal: monto,
      prioridad: Prioridad.necesario,
      modoArrastre: ModoArrastre.alRemanente,
      rol: RolSobre.imprevistos,
    );
    await finanzas.guardarSobre(sobre);
    return sobre;
  }

  /// Cambia lo que se aparta para Imprevistos (por ejemplo, al promedio real de
  /// las últimas ocho semanas, que la app solo propone).
  Future<void> cambiarMontoDeImprevistos(Sobre sobre, int monto) async {
    finanzas.exigirAdministrar(sobre.libroId);
    if (!sobre.esImprevistos) {
      throw const ErrorFinanzas('Ese no es el sobre de Imprevistos.');
    }
    if (monto <= 0) {
      throw const ErrorFinanzas('Escribe un monto mayor que cero.');
    }
    await finanzas.guardarSobre(sobre.conMonto(monto));
  }

  // ------------------------------------------------------------------ avisos

  /// Emite `sobre_no_alcanza` de los sobres que no alcanzan (lo calcula el
  /// dominio; `sobre_vence` lo genera el servidor 4 y 1 semanas antes). Sin
  /// cifras ni nombres: solo el tipo, el libro y una clave con ids y fecha.
  /// Idempotente por clave; [yaEmitidas] evita repetir llamadas en la sesión.
  /// **Nunca lanza**; sin señal no se encola.
  Future<int> emitirAvisos(
    String libroId,
    Iterable<EvaluacionDeSobre> evaluaciones,
    Set<String> yaEmitidas,
  ) async {
    try {
      if (finanzas.soloLectura || !finanzas.permiso(libroId).escribir) {
        return 0;
      }
      final libro = finanzas.datos.libro(libroId);
      if (libro == null || libro.archivado) return 0;
      var creados = 0;
      for (final a in avisosDePrevision(
        libroId: libroId,
        evaluaciones: evaluaciones,
        hoy: hoy,
      )) {
        if (a.tipo != TipoAlerta.sobreNoAlcanza) continue;
        if (yaEmitidas.contains(a.clave)) continue;
        try {
          creados += await finanzas.repositorio.emitirAviso(
            libroId: libroId,
            tipo: a.tipo.clave,
            objetoTipo: a.objetoTipo,
            objetoId: a.objetoId,
            clave: a.clave,
          );
          yaEmitidas.add(a.clave);
        } on ErrorFinanzas catch (e) {
          if (e.sinConexion || e.topeAlcanzado) return creados;
        }
      }
      return creados;
    } catch (_) {
      return 0;
    }
  }
}
