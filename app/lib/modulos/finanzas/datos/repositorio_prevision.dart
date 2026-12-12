/// Dónde viven los pagos grandes y sus sobres (Fase 8, etapa 5;
/// `docs/specs/fase-8-finanzas-presupuesto-seccion.md`, secciones 3.2, 3.3 y
/// 8.3; migraciones `20261181` a `20261185`).
///
/// Dos versiones detrás de la misma interfaz, como las fugas y la dispersión:
/// - [RepositorioPrevisionEnMemoria]: pruebas y modo demostración. **Imita al
///   servidor**: los mismos errores (`42501`, `22023`, `23505`, `55000`), la
///   misma idempotencia y el mismo saldo apartado.
/// - `RepositorioPrevisionSupabase` (`repositorio_prevision_supabase.dart`):
///   lee las dos tablas y escribe **solo por RPC**.
///
/// Ninguna escritura va por la cola sin conexión (las dos tablas no admiten
/// `insert` directo): sin señal lanzan [ErrorFinanzas.conexion] y la pantalla
/// lo dice con sus botones deshabilitados.
///
/// El **saldo apartado nunca se guarda**: se pide al servidor
/// (`fin_prevision_apartado`) y vive solo en memoria, en
/// [DatosPrevision.apartados]. Nada de esto va a la IA ni a las bocinas (D3,
/// D6).
library;

import 'dart:async';

import 'package:finanzas_dominio/finanzas_dominio.dart';

import 'ids.dart';
import 'repositorio.dart' show ErrorFinanzas;

/// Lo cargado de los pagos grandes de todos los libros que la persona ve.
class DatosPrevision {
  const DatosPrevision({
    this.gastos = const [],
    this.sobres = const [],
    this.apartados = const {},
  });

  final List<GastoPrevisible> gastos;
  final List<SobrePrevision> sobres;

  /// Saldo apartado de cada sobre abierto **según el servidor**
  /// (`fin_prevision_apartado`). Solo en memoria: se vuelve a pedir en cada
  /// carga y nunca entra a la copia local. Si falta, la pantalla lo calcula con
  /// el dominio (misma suma).
  final Map<String, int> apartados;

  static const vacio = DatosPrevision();

  GastoPrevisible? gasto(String id) {
    for (final g in gastos) {
      if (g.id == id) return g;
    }
    return null;
  }

  SobrePrevision? sobre(String id) {
    for (final s in sobres) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// Gastos activos del libro.
  List<GastoPrevisible> gastosDe(String libroId) => [
    for (final g in gastos)
      if (g.libroId == libroId && g.activo) g,
  ];

  /// Sobres del libro (de gastos activos o no) en cualquier estado.
  List<SobrePrevision> sobresDe(String libroId) => [
    for (final s in sobres)
      if (gasto(s.gastoId)?.libroId == libroId) s,
  ];

  /// El sobre abierto de un gasto, si lo tiene.
  SobrePrevision? abiertoDe(String gastoId) {
    for (final s in sobres) {
      if (s.gastoId == gastoId && s.abierto) return s;
    }
    return null;
  }

  /// Los sobres abiertos de gastos activos del libro, con su gasto.
  List<({GastoPrevisible gasto, SobrePrevision sobre})> abiertosDe(
    String libroId,
  ) => [
    for (final g in gastosDe(libroId))
      if (abiertoDe(g.id) case final s?) (gasto: g, sobre: s),
  ];

  DatosPrevision copiar({
    List<GastoPrevisible>? gastos,
    List<SobrePrevision>? sobres,
    Map<String, int>? apartados,
  }) => DatosPrevision(
    gastos: gastos ?? this.gastos,
    sobres: sobres ?? this.sobres,
    apartados: apartados ?? this.apartados,
  );
}

/// Alcance de un ajuste (`p_alcance`).
enum AlcanceDelAjuste {
  soloEste('solo_este'),
  esteYSiguientes('este_y_siguientes');

  const AlcanceDelAjuste(this.clave);
  final String clave;
}

/// Todo lo que la app lee y escribe de los pagos grandes.
abstract interface class RepositorioPrevision {
  DatosPrevision get actuales;
  Stream<DatosPrevision> get cambios;

  /// Vuelve a leer todo del servidor (y pide el saldo apartado de cada sobre
  /// abierto). Sin señal lanza [ErrorFinanzas] con `sinConexion`.
  Future<void> cargar();

  /// Crea el gasto [gastoId] y el sobre de su ciclo 1 en una sola operación.
  /// **Idempotente por [gastoId]**: repetir la llamada con el mismo contenido
  /// devuelve el mismo sobre. Devuelve el id del sobre.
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
    String? bienId,
    int apartadoInicial = 0,
    String? cuentaDestinoId,
    Prioridad prioridad = Prioridad.necesario,
    bool protegida = false,
  });

  /// Cambia el objetivo y/o el vencimiento de un sobre abierto.
  Future<void> ajustar({
    required String sobreId,
    int? objetivo,
    Fecha? vencimiento,
    AlcanceDelAjuste alcance = AlcanceDelAjuste.soloEste,
  });

  /// Liquida el sobre con un gasto ya registrado y abre el del ciclo siguiente.
  /// Idempotente. Devuelve el id del sobre siguiente (o nulo).
  Future<String?> vincularPago({
    required String sobreId,
    required String movimientoId,
  });

  /// Reabre un sobre pagado cuyo gasto se anuló.
  Future<void> deshacerPago(String sobreId);

  /// Da de baja el gasto y cancela su sobre abierto.
  Future<void> darDeBaja(String gastoId);
}

// ============================================================ en memoria

/// Imita al servidor para las pruebas y la demostración.
class RepositorioPrevisionEnMemoria implements RepositorioPrevision {
  RepositorioPrevisionEnMemoria({
    DatosPrevision datos = DatosPrevision.vacio,
    this.datosDeFinanzas,
    this.puede,
  }) : _datos = datos; // ignore: prefer_initializing_formals

  /// Lo de Finanzas (movimientos, semanas, cuentas) para validar el pago y
  /// calcular el apartado igual que el servidor.
  final DatosFinanzas Function()? datosDeFinanzas;

  /// Permiso del servidor: `puede(libroId, 'administrar' | 'escribir')`. Nulo
  /// = todo permitido.
  final bool Function(String libroId, String nivel)? puede;

  /// Simula que no hay señal: toda llamada lanza [ErrorFinanzas.conexion].
  bool sinSenal = false;

  DatosPrevision _datos;
  final _cambios = StreamController<DatosPrevision>.broadcast();

  @override
  DatosPrevision get actuales => _datos;

  @override
  Stream<DatosPrevision> get cambios => _cambios.stream;

  void cerrar() => _cambios.close();

  void _publicar(DatosPrevision d) {
    _datos = d;
    if (!_cambios.isClosed) _cambios.add(d);
  }

  void _senal() {
    if (sinSenal) throw ErrorFinanzas.conexion;
  }

  Never _falla(String codigo, String mensaje) =>
      throw ErrorFinanzas(mensaje, codigoServidor: codigo, mensajeServidor: mensaje);

  void _exige(String libroId, String nivel, String mensaje) {
    final f = puede;
    if (f != null && !f(libroId, nivel)) _falla('42501', mensaje);
  }

  @override
  Future<void> cargar() async {
    _senal();
    _publicar(_datos.copiar(apartados: _apartados()));
  }

  /// El saldo apartado como lo calcula el servidor: apartado inicial más lo
  /// asignado a ese sobre en semanas **cerradas**.
  int _apartadoDe(SobrePrevision s) {
    final d = datosDeFinanzas?.call();
    var suma = s.apartadoInicial;
    if (d != null) {
      for (final w in d.semanas) {
        if (w.estado != EstadoSemana.cerrada) continue;
        for (final p in w.partidas) {
          if (p.origen == OrigenPartida.prevision && p.origenId == s.id) {
            suma += p.asignado;
          }
        }
      }
    }
    return suma;
  }

  Map<String, int> _apartados() => {
    for (final s in _datos.sobres)
      if (s.abierto) s.id: _apartadoDe(s),
  };

  /// Lo que responde `fin_prevision_apartado` para [sobreId].
  int? apartadoDe(String sobreId) {
    final s = _datos.sobre(sobreId);
    return s == null ? null : _apartadoDe(s);
  }

  static bool _nombreValido(String n) {
    final t = n.trim();
    if (t.isEmpty || t.length > 80 || t != n) return false;
    return !RegExp(
      '[\\u0000-\\u001F\\u007F-\\u009F\\u00AD\\u200B-\\u200F\\u2028-\\u202E\\u2060-\\u2064\\uFEFF]',
    ).hasMatch(t);
  }

  String _idSobre(String gastoId, int ciclo) =>
      idEstable('sobre-prevision:$gastoId:$ciclo');

  @override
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
    String? bienId,
    int apartadoInicial = 0,
    String? cuentaDestinoId,
    Prioridad prioridad = Prioridad.necesario,
    bool protegida = false,
  }) async {
    _senal();
    _exige(
      libroId,
      'administrar',
      'Sin permiso para administrar los gastos previsibles de ese libro.',
    );
    final previo = _datos.gasto(gastoId);
    if (previo != null) {
      final s = _datos.sobres
          .where((x) => x.gastoId == gastoId && x.ciclo == 1)
          .firstOrNull;
      if (s != null &&
          previo.libroId == libroId &&
          previo.nombre == nombre &&
          previo.cuentaGastoId == cuentaGastoId &&
          previo.categoriaId == categoriaId &&
          previo.montoEstimado == monto &&
          previo.cicloMeses == cicloMeses &&
          previo.primerVencimiento == primerVencimiento &&
          s.apartadoInicial == apartadoInicial) {
        return s.id;
      }
      _falla('23505', 'Ese identificador ya se usó con otro contenido.');
    }
    if (!_nombreValido(nombre)) {
      _falla('22023', 'El nombre debe tener de 1 a 80 caracteres visibles.');
    }
    if (monto < 1 || monto > maximoMontoPrevisible) {
      _falla(
        '22023',
        'El monto estimado debe ser mayor a cero y caber en el sistema.',
      );
    }
    if (cicloMeses != null && !ciclosPermitidosEnMeses.contains(cicloMeses)) {
      _falla(
        '22023',
        'El ciclo es bimestral, trimestral, semestral o anual (o ninguno).',
      );
    }
    if (apartadoInicial < 0 || apartadoInicial > monto) {
      _falla(
        '22023',
        'Lo que ya tienes apartado no puede pasar del monto del gasto.',
      );
    }
    final df = datosDeFinanzas?.call();
    if (df != null) {
      final cuenta = df.cuenta(cuentaGastoId);
      if (cuenta == null || cuenta.tipo != TipoCuenta.deGasto) {
        _falla('22023', 'La cuenta de gasto no es válida.');
      }
      if (cuentaDestinoId != null) {
        final dest = df.cuenta(cuentaDestinoId);
        if (dest == null ||
            dest.clase != ClaseCuenta.activo ||
            dest.estado != EstadoCuenta.activa) {
          _falla(
            '22023',
            'La cuenta donde se aparta es una cuenta de dinero activa de este '
                'libro.',
          );
        }
      }
    }
    final repetido = _datos.gastos.any(
      (g) =>
          g.libroId == libroId &&
          g.activo &&
          g.nombre.trim().toLowerCase() == nombre.trim().toLowerCase(),
    );
    if (repetido) {
      _falla(
        '23505',
        'Ya hay un gasto previsible activo con ese nombre en este libro.',
      );
    }
    final gasto = GastoPrevisible(
      id: gastoId,
      libroId: libroId,
      nombre: nombre,
      cuentaGastoId: cuentaGastoId,
      categoriaId: categoriaId,
      montoEstimado: monto,
      cicloMeses: cicloMeses,
      primerVencimiento: primerVencimiento,
      regla: regla,
      prioridad: prioridad,
      protegida: protegida,
      bienId: bienId,
    );
    final sobre = SobrePrevision(
      id: _idSobre(gastoId, 1),
      gastoId: gastoId,
      vencimiento: primerVencimiento,
      objetivo: monto,
      apartadoInicial: apartadoInicial,
      cuentaDestinoId: cuentaDestinoId,
    );
    final d = _datos.copiar(
      gastos: [..._datos.gastos, gasto],
      sobres: [..._datos.sobres, sobre],
    );
    _publicar(d.copiar(apartados: {...d.apartados, sobre.id: apartadoInicial}));
    return sobre.id;
  }

  SobrePrevision _sobreOFalla(String id, String libroPermiso, String nivel) {
    final s = _datos.sobre(id);
    final g = s == null ? null : _datos.gasto(s.gastoId);
    if (s == null || g == null) {
      _falla('42501', 'Sin permiso para cambiar ese sobre de pagos grandes.');
    }
    _exige(g.libroId, nivel, libroPermiso);
    return s;
  }

  void _reemplazarSobre(SobrePrevision nuevo, {GastoPrevisible? gasto}) {
    final sobres = [
      for (final s in _datos.sobres) s.id == nuevo.id ? nuevo : s,
    ];
    final gastos = gasto == null
        ? _datos.gastos
        : [for (final g in _datos.gastos) g.id == gasto.id ? gasto : g];
    final d = _datos.copiar(gastos: gastos, sobres: sobres);
    _publicar(d.copiar(apartados: _apartadosDe(d)));
  }

  Map<String, int> _apartadosDe(DatosPrevision d) => {
    for (final s in d.sobres)
      if (s.abierto) s.id: _apartadoDeEn(d, s),
  };

  int _apartadoDeEn(DatosPrevision d, SobrePrevision s) {
    final antes = _datos;
    _datos = d;
    try {
      return _apartadoDe(s);
    } finally {
      _datos = antes;
    }
  }

  @override
  Future<void> ajustar({
    required String sobreId,
    int? objetivo,
    Fecha? vencimiento,
    AlcanceDelAjuste alcance = AlcanceDelAjuste.soloEste,
  }) async {
    _senal();
    final s = _sobreOFalla(
      sobreId,
      'Sin permiso para cambiar ese sobre de pagos grandes.',
      'administrar',
    );
    if (alcance == AlcanceDelAjuste.esteYSiguientes && objetivo == null) {
      _falla(
        '22023',
        'Para cambiar también los siguientes ciclos indica el nuevo monto.',
      );
    }
    if (!s.abierto) {
      _falla('55000', 'El sobre ya está pagado o cancelado: ya no se ajusta.');
    }
    if (objetivo != null) {
      if (objetivo < 1 || objetivo > maximoMontoPrevisible) {
        _falla('22023', 'El monto debe ser mayor a cero y caber en el sistema.');
      }
      if (objetivo < s.apartadoInicial) {
        _falla(
          '22023',
          'El monto no puede quedar por debajo de lo que ya tenías apartado '
              'al crear el sobre.',
        );
      }
    }
    final g = _datos.gasto(s.gastoId)!;
    _reemplazarSobre(
      s.copiar(objetivo: objetivo, vencimiento: vencimiento),
      gasto: alcance == AlcanceDelAjuste.esteYSiguientes
          ? GastoPrevisible(
              id: g.id,
              libroId: g.libroId,
              nombre: g.nombre,
              cuentaGastoId: g.cuentaGastoId,
              categoriaId: g.categoriaId,
              montoEstimado: objetivo!,
              cicloMeses: g.cicloMeses,
              primerVencimiento: g.primerVencimiento,
              regla: g.regla,
              prioridad: g.prioridad,
              protegida: g.protegida,
              sobranteA: g.sobranteA,
              bienId: g.bienId,
              activo: g.activo,
            )
          : null,
    );
  }

  @override
  Future<String?> vincularPago({
    required String sobreId,
    required String movimientoId,
  }) async {
    _senal();
    final s = _sobreOFalla(
      sobreId,
      'Sin permiso para registrar el pago de ese sobre.',
      'escribir',
    );
    final g = _datos.gasto(s.gastoId)!;
    if (s.estado == EstadoDelSobre.cancelado) {
      _falla('55000', 'El sobre está cancelado: ya no se paga.');
    }
    if (s.estado == EstadoDelSobre.pagado) {
      if (s.pagoMovimientoId == movimientoId) {
        // Idempotente: el mismo par devuelve el mismo ciclo siguiente.
        return _datos.sobres
            .where((x) => x.gastoId == s.gastoId && x.ciclo == s.ciclo + 1)
            .firstOrNull
            ?.id;
      }
      _falla('55000', 'El sobre ya está pagado con otro movimiento.');
    }
    final df = datosDeFinanzas?.call();
    final m = df?.movimientos.where((x) => x.id == movimientoId).firstOrNull;
    if (df == null || m == null) {
      _falla(
        '22023',
        'Ese movimiento no es un gasto vigente de este libro y de la '
            'categoría del gasto previsible.',
      );
    }
    final vista = df.vista(g.libroId);
    final anulado = df.movimientos.any((x) => x.anulaA == m.id);
    final categoriaOk =
        g.categoriaId == null ||
        (m.categoriaId != null &&
            df.arbol.conDescendientes(g.categoriaId!).contains(m.categoriaId));
    final esDeLibro = vista.movimientos.any((x) => x.id == m.id);
    if (m.tipo != TipoMovimiento.gasto ||
        m.estadoInicial != EstadoMovimiento.confirmado ||
        m.anulaA != null ||
        anulado ||
        !esDeLibro ||
        !categoriaOk) {
      _falla(
        '22023',
        'Ese movimiento no es un gasto vigente de este libro y de la '
            'categoría del gasto previsible.',
      );
    }
    final otro = _datos.sobres
        .where((x) => x.id != s.id && x.pagoMovimientoId == movimientoId)
        .firstOrNull;
    if (otro != null) {
      _falla('23505', 'Ese movimiento ya pagó otro sobre.');
    }
    final apartado = _apartadoDe(s);
    var sobrante = 0;
    if (g.sobranteA == DestinoDelSobrante.siguienteCiclo) {
      final falta = apartado - m.monto;
      sobrante = falta < 0
          ? 0
          : (falta > g.montoEstimado ? g.montoEstimado : falta);
    }
    final pagado = s.copiar(
      estado: EstadoDelSobre.pagado,
      pagoMovimientoId: movimientoId,
      pagadoEl: m.fecha,
    );
    final sobres = [
      for (final x in _datos.sobres) x.id == s.id ? pagado : x,
    ];
    String? siguiente;
    if (g.cicloMeses != null && g.activo) {
      final idN = _idSobre(g.id, s.ciclo + 1);
      final venc = g.vencimientoDelCiclo(s.ciclo + 1);
      final previo = sobres.where((x) => x.id == idN).firstOrNull;
      final nuevo = SobrePrevision(
        id: idN,
        gastoId: g.id,
        ciclo: s.ciclo + 1,
        vencimiento: venc,
        objetivo: g.montoEstimado,
        apartadoInicial: sobrante,
        cuentaDestinoId: s.cuentaDestinoId,
      );
      if (previo != null && previo.estado != EstadoDelSobre.cancelado) {
        _falla(
          '55000',
          'El ciclo siguiente de este gasto ya tiene su propia historia.',
        );
      }
      if (previo != null) {
        sobres[sobres.indexOf(previo)] = nuevo;
      } else {
        sobres.add(nuevo);
      }
      siguiente = idN;
    }
    final d = _datos.copiar(sobres: sobres);
    _publicar(d.copiar(apartados: _apartadosDe(d)));
    return siguiente;
  }

  @override
  Future<void> deshacerPago(String sobreId) async {
    _senal();
    final s = _sobreOFalla(
      sobreId,
      'Sin permiso para deshacer el pago de ese sobre.',
      'administrar',
    );
    final g = _datos.gasto(s.gastoId)!;
    if (s.estado == EstadoDelSobre.apartando) return;
    if (s.estado != EstadoDelSobre.pagado) {
      _falla('55000', 'El sobre está cancelado: no se reabre.');
    }
    final df = datosDeFinanzas?.call();
    final movimientoId = s.pagoMovimientoId!;
    final vigente =
        df != null &&
        !df.movimientos.any((x) => x.anulaA == movimientoId) &&
        df.movimientos.any((x) => x.id == movimientoId);
    if (vigente) {
      _falla('55000', 'El pago sigue vigente: anula primero el gasto que lo pagó.');
    }
    if (!g.activo) {
      _falla('55000', 'El gasto está dado de baja: sus sobres ya no se reabren.');
    }
    final siguiente = _datos.sobres
        .where((x) => x.gastoId == g.id && x.ciclo == s.ciclo + 1)
        .firstOrNull;
    var sobres = [..._datos.sobres];
    if (siguiente != null && siguiente.estado != EstadoDelSobre.cancelado) {
      if (siguiente.estado == EstadoDelSobre.pagado ||
          _apartadoDe(siguiente) > siguiente.apartadoInicial) {
        _falla(
          '55000',
          'El ciclo siguiente ya tiene historia: no se puede deshacer este '
              'pago.',
        );
      }
      sobres = [
        for (final x in sobres)
          x.id == siguiente.id
              ? x.copiar(estado: EstadoDelSobre.cancelado)
              : x,
      ];
    }
    sobres = [
      for (final x in sobres)
        x.id == s.id
            ? SobrePrevision(
                id: x.id,
                gastoId: x.gastoId,
                ciclo: x.ciclo,
                vencimiento: x.vencimiento,
                objetivo: x.objetivo,
                apartadoInicial: x.apartadoInicial,
                cuentaDestinoId: x.cuentaDestinoId,
              )
            : x,
    ];
    final d = _datos.copiar(sobres: sobres);
    _publicar(d.copiar(apartados: _apartadosDe(d)));
  }

  @override
  Future<void> darDeBaja(String gastoId) async {
    _senal();
    final g = _datos.gasto(gastoId);
    if (g == null) {
      _falla('42501', 'Sin permiso para dar de baja ese gasto previsible.');
    }
    _exige(
      g.libroId,
      'administrar',
      'Sin permiso para dar de baja ese gasto previsible.',
    );
    if (!g.activo) return;
    final gastos = [
      for (final x in _datos.gastos)
        x.id == gastoId
            ? GastoPrevisible(
                id: x.id,
                libroId: x.libroId,
                nombre: x.nombre,
                cuentaGastoId: x.cuentaGastoId,
                categoriaId: x.categoriaId,
                montoEstimado: x.montoEstimado,
                cicloMeses: x.cicloMeses,
                primerVencimiento: x.primerVencimiento,
                regla: x.regla,
                prioridad: x.prioridad,
                protegida: x.protegida,
                sobranteA: x.sobranteA,
                bienId: x.bienId,
                activo: false,
              )
            : x,
    ];
    final sobres = [
      for (final s in _datos.sobres)
        s.gastoId == gastoId && s.abierto
            ? s.copiar(estado: EstadoDelSobre.cancelado)
            : s,
    ];
    final d = _datos.copiar(gastos: gastos, sobres: sobres);
    _publicar(d.copiar(apartados: _apartadosDe(d)));
  }
}
