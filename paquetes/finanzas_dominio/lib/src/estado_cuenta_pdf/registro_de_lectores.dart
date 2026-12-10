/// El registro de lectores, el detector de plantilla (R7, R8) y el análisis
/// completo de un documento (lectura + cuadre + validaciones + advertencias +
/// reporte de forma).
library;

import 'cuadre_estado_cuenta.dart';
import 'documento_de_texto.dart';
import 'errores.dart';
import 'estado_cuenta_leido.dart';
import 'lector.dart';
import 'lector_banco_ejemplo.dart';
import 'reporte_de_forma.dart';
import 'validaciones_estado_cuenta.dart';

/// Todo lo que sale de analizar un [DocumentoDeTexto] (flujo de 4.1, hasta la
/// vista previa). **No guarda nada.**
class AnalisisDeEstadoCuenta {
  /// Error del documento (plantilla no reconocida, sin texto, varias cuentas,
  /// otra moneda…). Si lo hay, lo demás está vacío.
  final ErrorEstadoCuenta? error;
  final ResultadoLectura? lectura;
  final EvaluacionDeCuadres? cuadres;
  final List<FallaDeValidacion> validaciones;
  final List<AdvertenciaEstadoCuenta> advertencias;
  final ReporteDeForma reporte;

  AnalisisDeEstadoCuenta({
    this.error,
    this.lectura,
    this.cuadres,
    List<FallaDeValidacion> validaciones = const [],
    List<AdvertenciaEstadoCuenta> advertencias = const [],
    required this.reporte,
  }) : validaciones = List.unmodifiable(validaciones),
       advertencias = List.unmodifiable(advertencias);

  EstadoCuentaLeido? get estado => lectura?.estado;

  /// Todo lo que impide guardar: el error del documento, los campos
  /// obligatorios que faltan, las validaciones de forma y los cuadres que no
  /// cumplen o no se pudieron evaluar (R9).
  List<ErrorEstadoCuenta> get bloqueos => [
    ?error,
    if (lectura != null) ...lectura!.bloqueantes.map((p) => p.error),
    ...validaciones.map((v) => v.bloqueo),
    if (cuadres != null) ...cuadres!.bloqueos,
  ];

  /// `true` solo si se leyó, nada bloquea y todos los cuadres cumplen.
  bool get puedeGuardar => error == null && lectura != null && bloqueos.isEmpty;

  @override
  String toString() => 'AnalisisDeEstadoCuenta(${bloqueos.length} bloqueos)';
}

/// Los lectores que conoce la app (uno por emisor y versión de plantilla).
class RegistroDeLectores {
  final List<LectorEstadoCuenta> lectores;

  RegistroDeLectores(Iterable<LectorEstadoCuenta> lectores)
    : lectores = List.unmodifiable(lectores) {
    final ids = <String>{};
    for (final l in this.lectores) {
      if (!ids.add(l.id)) {
        throw ArgumentError('Lector repetido: ${l.id}');
      }
    }
  }

  /// Los lectores incluidos hoy: solo la plantilla ficticia «Banco Ejemplo».
  /// El del banco real del dueño se agrega cuando él lo pida (D36).
  factory RegistroDeLectores.predeterminado() =>
      RegistroDeLectores([lectorBancoEjemploTarjeta1]);

  LectorEstadoCuenta? porId(String id) {
    for (final l in lectores) {
      if (l.id == id) return l;
    }
    return null;
  }

  /// El lector que reconoce el documento. **Exactamente uno**: si ninguno lo
  /// reconoce, o si lo reconocen dos, o si a la plantilla le falta una sola
  /// frase obligatoria, lanza `plantilla_no_reconocida` (R7, R8). No hay lector
  /// genérico ni aproximado.
  LectorEstadoCuenta detectar(DocumentoDeTexto doc) {
    final candidatos = lectores.where((l) => l.reconoce(doc)).toList();
    if (candidatos.length != 1) {
      throw const ErrorEstadoCuenta(CodigosEstadoCuenta.plantillaNoReconocida);
    }
    return candidatos.single;
  }

  /// Lee y cuadra el documento. Nunca lanza por un PDF raro: el error sale en
  /// [AnalisisDeEstadoCuenta.error] con su código corto (R6).
  AnalisisDeEstadoCuenta analizar(
    DocumentoDeTexto doc, {
    ParametrosDePlausibilidad parametros = const ParametrosDePlausibilidad(),
  }) {
    final lectoresReporte = [
      for (final l in lectores) AnclasDeLector(l.id, l.anclasHalladas(doc)),
    ];
    AnalisisDeEstadoCuenta fallo(ErrorEstadoCuenta e, {String? plantilla}) =>
        AnalisisDeEstadoCuenta(
          error: e,
          reporte: ReporteDeForma(
            paginas: doc.paginas.length,
            lineas: doc.lineas.length,
            lectores: lectoresReporte,
            plantilla: plantilla,
            fallas: [e.codigoCompleto],
          ),
        );

    if (doc.parecePdfImagen) {
      return fallo(const ErrorEstadoCuenta(CodigosEstadoCuenta.sinTexto));
    }

    final LectorEstadoCuenta lector;
    try {
      lector = detectar(doc);
    } on ErrorEstadoCuenta catch (e) {
      return fallo(e);
    }

    final ResultadoLectura lectura;
    try {
      lectura = lector.leer(doc);
    } on ErrorEstadoCuenta catch (e) {
      return fallo(e, plantilla: lector.id);
    }

    final estado = lectura.estado;
    final cuadres = cuadrarEstadoCuenta(estado, forma: lector.forma);
    final validaciones = validarFormaEstadoCuenta(estado);
    final advertencias = advertenciasDeEstadoCuenta(
      estado,
      cuadres: cuadres,
      monedaDeclarada: lectura.monedaDeclarada,
      parametros: parametros,
    );
    final analisis = AnalisisDeEstadoCuenta(
      lectura: lectura,
      cuadres: cuadres,
      validaciones: validaciones,
      advertencias: advertencias,
      reporte: ReporteDeForma(
        paginas: doc.paginas.length,
        lineas: doc.lineas.length,
        lectores: lectoresReporte,
        plantilla: lector.id,
        lineasPorBloque: lectura.lineasPorBloque,
        fallas: [
          for (final p in lectura.bloqueantes) p.error.codigoCompleto,
          for (final v in validaciones) v.bloqueo.codigoCompleto,
          for (final c in cuadres.bloqueos) c.codigoCompleto,
        ],
        opcionalesAusentes: [
          for (final p in lectura.problemas)
            if (!p.bloquea) p.campo.codigo,
        ],
      ),
    );
    return analisis;
  }
}
