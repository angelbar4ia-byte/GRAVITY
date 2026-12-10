/// Lectores de estados de cuenta (Fase 8, 4.2): la interfaz, la ficha de
/// plantilla y el lector por geometría.
///
/// **Lectura por geometría, no por orden.** El texto de un PDF no sale en el
/// orden en que se lee; las líneas ya vienen armadas por la coordenada
/// vertical ([DocumentoDeTexto]). Para cada campo, el lector busca su
/// **etiqueta** y toma el valor **a la derecha, en la misma línea**, o en
/// **la línea de abajo, en la misma columna**. Un valor que no esté donde la
/// ficha dice es `campo_no_encontrado`: no se supone nada.
///
/// **Qué no se hace aquí:** abrir el PDF (eso es del extractor de la app),
/// ni guardar nada. El lector solo mira un [DocumentoDeTexto].
library;

import 'analizadores.dart';
import 'cuadre_estado_cuenta.dart';
import 'documento_de_texto.dart';
import 'errores.dart';
import 'estado_cuenta_leido.dart';
import 'normalizar_texto.dart';

/// Qué forma tiene el valor de un campo.
enum TipoDeValor {
  /// `1,234.56` → centavos.
  importe,

  /// `14-ENE-2027`.
  fecha,

  /// `15-DIC-2026 al 14-ENE-2027`: se toma el inicio.
  inicioDePeriodo,

  /// `78.4 %` → puntos base.
  porcentaje,

  /// El texto de un número de cuenta: **solo** se conservan los últimos 4
  /// dígitos. Toma el resto de la línea (el número va solo en su línea).
  terminacion,

  /// `38` o `38 meses`.
  meses,
}

/// Dónde buscar el valor respecto de la etiqueta.
enum ModoDeLectura { derechaOAbajo, soloDerecha, soloAbajo }

/// Una frase fija del formato del banco (nunca un dato personal) que sirve
/// para reconocer la plantilla (R7, R8).
class FraseAncla {
  final String id;
  final String frase;
  final bool obligatoria;

  const FraseAncla(this.id, this.frase, {this.obligatoria = true});
}

/// El título de un bloque (B1…B5). Su frase es también ancla.
class EncabezadoDeBloque {
  final String id;
  final String frase;
  final bool obligatorio;

  const EncabezadoDeBloque(this.id, this.frase, {this.obligatorio = true});
}

/// Dónde está un campo y cómo se lee.
class CampoDeFicha {
  final CampoEstadoCuenta campo;

  /// Id del bloque donde se busca la etiqueta (`null`: en todo el documento).
  final String? bloque;

  /// Etiquetas alternativas (la primera que se encuentre con valor legible).
  final List<String> etiquetas;
  final TipoDeValor tipo;

  /// Si falta, la importación se bloquea (R9); si no, queda nulo (R10).
  final bool obligatorio;
  final ModoDeLectura modo;

  const CampoDeFicha(
    this.campo, {
    this.bloque,
    required this.etiquetas,
    required this.tipo,
    this.obligatorio = true,
    this.modo = ModoDeLectura.derechaOAbajo,
  });
}

/// La ficha de una plantilla: todo lo que un lector necesita saber del
/// formato de un emisor. **Sin cifras ni datos**: solo frases fijas, etiquetas
/// y geometría.
class FichaDePlantilla {
  /// Id del emisor en minúsculas con guion bajo (`banco_ejemplo`).
  final String emisor;
  final String producto;
  final int version;
  final List<FraseAncla> anclas;
  final List<EncabezadoDeBloque> bloques;
  final List<CampoDeFicha> campos;

  /// Etiquetas del número de cuenta (para contar cuentas: una sola por PDF).
  final List<String> etiquetasDeCuenta;

  /// Etiquetas de la moneda y valores que se aceptan como pesos mexicanos.
  final List<String> etiquetasDeMoneda;
  final List<String> monedasAdmitidas;

  /// Lo que depende de la plantilla en los cuadres (C7).
  final FormaDeCuadre forma;

  const FichaDePlantilla({
    required this.emisor,
    required this.producto,
    required this.version,
    required this.anclas,
    required this.bloques,
    required this.campos,
    required this.etiquetasDeCuenta,
    this.etiquetasDeMoneda = const [],
    this.monedasAdmitidas = const [],
    this.forma = const FormaDeCuadre.subtotal(),
  });

  /// `emisor/producto@versión` (R7).
  String get id => '$emisor/$producto@$version';
}

/// Un campo que no se pudo leer.
class ProblemaDeLectura {
  final CampoEstadoCuenta campo;
  final String codigo;

  /// Si bloquea la importación (campo obligatorio).
  final bool bloquea;

  const ProblemaDeLectura(this.campo, this.codigo, {required this.bloquea});

  ErrorEstadoCuenta get error => ErrorEstadoCuenta(codigo, campo.codigo);

  @override
  String toString() => 'ProblemaDeLectura(${error.codigoCompleto})';
}

/// Lo que entrega un lector.
class ResultadoLectura {
  final EstadoCuentaLeido estado;
  final List<ProblemaDeLectura> problemas;

  /// Líneas por bloque (`cabecera`, `b1`, …) para el reporte de forma.
  final Map<String, int> lineasPorBloque;
  final Map<String, bool> anclas;

  /// Si el PDF declara la moneda (si no, se asume pesos con una advertencia).
  final bool monedaDeclarada;

  ResultadoLectura({
    required this.estado,
    required List<ProblemaDeLectura> problemas,
    required Map<String, int> lineasPorBloque,
    required Map<String, bool> anclas,
    required this.monedaDeclarada,
  }) : problemas = List.unmodifiable(problemas),
       lineasPorBloque = Map.unmodifiable(lineasPorBloque),
       anclas = Map.unmodifiable(anclas);

  List<ProblemaDeLectura> get bloqueantes =>
      problemas.where((p) => p.bloquea).toList();

  @override
  String toString() => 'ResultadoLectura(${estado.plantilla})';
}

/// Un lector por emisor y plantilla, versionados (R7).
abstract interface class LectorEstadoCuenta {
  /// `emisor/tarjeta@N`.
  String get id;
  String get emisor;
  int get version;

  /// Lo que este lector sabe de los cuadres de su plantilla.
  FormaDeCuadre get forma;

  /// Qué frases ancla (por id) aparecen en el documento.
  Map<String, bool> anclasHalladas(DocumentoDeTexto doc);

  /// `true` solo si aparecen **todas** las frases ancla obligatorias.
  bool reconoce(DocumentoDeTexto doc);

  /// Lee el documento. Lanza [ErrorEstadoCuenta] si no es de esta plantilla,
  /// si trae más de una cuenta o si la moneda no es pesos.
  ResultadoLectura leer(DocumentoDeTexto doc);
}

/// Un lector que se rige por una [FichaDePlantilla]. El de cada emisor es una
/// ficha; el motor de lectura es el mismo.
class LectorPorFicha implements LectorEstadoCuenta {
  final FichaDePlantilla ficha;

  const LectorPorFicha(this.ficha);

  /// Tolerancia horizontal al buscar «en la misma columna» (puntos).
  static const double toleranciaDeColumna = 10;

  /// Salto vertical máximo hasta «la línea de abajo» (puntos).
  static const double saltoVerticalMaximo = 40;

  /// Cuántos fragmentos seguidos se juntan para formar un valor (`$` + importe).
  static const int fragmentosPorValor = 3;

  @override
  String get id => ficha.id;

  @override
  String get emisor => ficha.emisor;

  @override
  int get version => ficha.version;

  @override
  FormaDeCuadre get forma => ficha.forma;

  @override
  Map<String, bool> anclasHalladas(DocumentoDeTexto doc) => {
    for (final a in ficha.anclas) a.id: _hay(doc, a.frase),
    for (final b in ficha.bloques) b.id: _hay(doc, b.frase),
  };

  @override
  bool reconoce(DocumentoDeTexto doc) {
    final halladas = anclasHalladas(doc);
    for (final a in ficha.anclas) {
      if (a.obligatoria && !(halladas[a.id] ?? false)) return false;
    }
    for (final b in ficha.bloques) {
      if (b.obligatorio && !(halladas[b.id] ?? false)) return false;
    }
    return true;
  }

  @override
  ResultadoLectura leer(DocumentoDeTexto doc) {
    if (!reconoce(doc)) {
      throw const ErrorEstadoCuenta(CodigosEstadoCuenta.plantillaNoReconocida);
    }
    _verificarUnaCuenta(doc);
    final monedaDeclarada = _verificarMoneda(doc);

    final regiones = _regiones(doc);
    final valores = <CampoEstadoCuenta, Object>{};
    final problemas = <ProblemaDeLectura>[];
    for (final c in ficha.campos) {
      final region = c.bloque == null ? doc.lineas : (regiones[c.bloque] ?? []);
      final valor = _leerCampo(c, region, doc);
      if (valor == null) {
        problemas.add(
          ProblemaDeLectura(
            c.campo,
            CodigosEstadoCuenta.campoNoEncontrado,
            bloquea: c.obligatorio,
          ),
        );
      } else {
        valores[c.campo] = valor;
      }
    }
    return ResultadoLectura(
      estado: EstadoCuentaLeido.desdeValores(
        plantilla: ficha.id,
        emisor: ficha.emisor,
        valores: valores,
      ),
      problemas: problemas,
      lineasPorBloque: {
        for (final e in regiones.entries) e.key: e.value.length,
      },
      anclas: anclasHalladas(doc),
      monedaDeclarada: monedaDeclarada,
    );
  }

  // ---- Detección ----------------------------------------------------------

  static bool _hay(DocumentoDeTexto doc, String frase) {
    final f = normalizarTexto(frase);
    return doc.lineas.any((l) => l.normalizado.contains(f));
  }

  /// Los bloques se apilan de arriba abajo: cada uno va desde la línea de su
  /// encabezado hasta el siguiente encabezado. Lo anterior al primero es la
  /// `cabecera`.
  Map<String, List<LineaDeTexto>> _regiones(DocumentoDeTexto doc) {
    final lineas = doc.lineas;
    final inicios = <String, int>{};
    for (final b in ficha.bloques) {
      final frase = normalizarTexto(b.frase);
      final i = lineas.indexWhere((l) => l.normalizado.contains(frase));
      if (i >= 0) inicios[b.id] = i;
    }
    final orden = inicios.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    final regiones = <String, List<LineaDeTexto>>{
      'cabecera': orden.isEmpty
          ? List.of(lineas)
          : lineas.sublist(0, orden.first.value),
      for (final b in ficha.bloques) b.id: const <LineaDeTexto>[],
    };
    for (var k = 0; k < orden.length; k++) {
      final fin = k + 1 < orden.length ? orden[k + 1].value : lineas.length;
      regiones[orden[k].key] = lineas.sublist(orden[k].value + 1, fin);
    }
    return regiones;
  }

  // ---- Una cuenta, una moneda --------------------------------------------

  void _verificarUnaCuenta(DocumentoDeTexto doc) {
    final terminaciones = <String>{};
    for (final etiqueta in ficha.etiquetasDeCuenta) {
      for (final c in _buscar(doc.lineas, normalizarEtiqueta(etiqueta))) {
        for (final texto in _candidatos(c, doc, TipoDeValor.terminacion)) {
          final t = terminacionDeCuenta(texto);
          if (t != null) {
            terminaciones.add(t);
            break;
          }
        }
      }
    }
    if (terminaciones.length > 1) {
      throw const ErrorEstadoCuenta(CodigosEstadoCuenta.variasCuentas);
    }
  }

  /// Devuelve si el PDF declara la moneda. Lanza `moneda_no_admitida` si
  /// alguna declaración no es pesos mexicanos.
  bool _verificarMoneda(DocumentoDeTexto doc) {
    final admitidas = {
      for (final m in ficha.monedasAdmitidas) normalizarTexto(m),
    };
    var declarada = false;
    for (final etiqueta in ficha.etiquetasDeMoneda) {
      for (final c in _buscar(doc.lineas, normalizarEtiqueta(etiqueta))) {
        final valor = _candidatos(c, doc, TipoDeValor.terminacion).firstOrNull;
        if (valor == null) continue;
        declarada = true;
        if (!admitidas.contains(normalizarTexto(valor))) {
          throw const ErrorEstadoCuenta(CodigosEstadoCuenta.monedaNoAdmitida);
        }
      }
    }
    return declarada;
  }

  // ---- Campos ---------------------------------------------------------------

  Object? _leerCampo(
    CampoDeFicha c,
    List<LineaDeTexto> region,
    DocumentoDeTexto doc,
  ) {
    for (final etiqueta in c.etiquetas) {
      for (final coincidencia in _buscar(
        region,
        normalizarEtiqueta(etiqueta),
      )) {
        for (final texto in _candidatos(coincidencia, doc, c.tipo, c.modo)) {
          final valor = _interpretar(c.tipo, texto);
          if (valor != null) return valor;
        }
      }
    }
    return null;
  }

  static Object? _interpretar(TipoDeValor tipo, String texto) {
    try {
      switch (tipo) {
        case TipoDeValor.importe:
          return analizarImporte(texto);
        case TipoDeValor.fecha:
          return analizarFechaConMes(texto);
        case TipoDeValor.inicioDePeriodo:
          final partes = normalizarTexto(texto).split(' al ');
          if (partes.length != 2) return null;
          final inicio = analizarFechaConMes(partes[0]);
          analizarFechaConMes(partes[1]);
          return inicio;
        case TipoDeValor.porcentaje:
          return analizarPorcentaje(texto);
        case TipoDeValor.terminacion:
          return terminacionDeCuenta(texto);
        case TipoDeValor.meses:
          return analizarMeses(texto);
      }
    } on ErrorEstadoCuenta {
      return null;
    }
  }

  // ---- Geometría ------------------------------------------------------------

  /// Dónde aparece una etiqueta: los fragmentos `primero..ultimo` de una línea
  /// cuyo texto unido es la etiqueta.
  static Iterable<_Etiqueta> _buscar(
    List<LineaDeTexto> lineas,
    String etiqueta,
  ) sync* {
    for (final linea in lineas) {
      final fr = linea.fragmentos;
      for (var i = 0; i < fr.length; i++) {
        var acumulado = '';
        for (var j = i; j < fr.length; j++) {
          final parte = fr[j].paraEtiqueta;
          acumulado = acumulado.isEmpty ? parte : '$acumulado $parte';
          if (acumulado == etiqueta) {
            yield _Etiqueta(linea, i, j);
            break;
          }
          if (!etiqueta.startsWith(acumulado)) break;
        }
      }
    }
  }

  /// Textos candidatos a ser el valor de [e], en orden: a la derecha en su
  /// línea y luego en la línea de abajo, en la misma columna.
  static Iterable<String> _candidatos(
    _Etiqueta e,
    DocumentoDeTexto doc,
    TipoDeValor tipo, [
    ModoDeLectura modo = ModoDeLectura.derechaOAbajo,
  ]) sync* {
    if (modo != ModoDeLectura.soloAbajo) {
      yield* _juntar(e.linea.fragmentos.sublist(e.ultimo + 1), tipo);
    }
    if (modo == ModoDeLectura.soloDerecha) return;

    final pagina = doc.paginas[e.linea.pagina];
    final siguiente = e.linea.indice + 1;
    if (siguiente >= pagina.lineas.length) return;
    final abajo = pagina.lineas[siguiente];
    if (abajo.y - e.linea.y > saltoVerticalMaximo) return;
    final izquierda = e.linea.fragmentos[e.primero].x - toleranciaDeColumna;
    final derecha = e.linea.fragmentos[e.ultimo].xFinal + toleranciaDeColumna;
    final inicio = abajo.fragmentos.indexWhere(
      (f) => f.xFinal >= izquierda && f.x <= derecha,
    );
    if (inicio < 0) return;
    yield* _juntar(abajo.fragmentos.sublist(inicio), tipo);
  }

  /// Une fragmentos consecutivos: de uno en uno hasta [fragmentosPorValor] (un
  /// `$` suelto más el importe), o todo el resto si es un número de cuenta o
  /// un texto libre.
  static Iterable<String> _juntar(
    List<FragmentoDeTexto> resto,
    TipoDeValor tipo,
  ) sync* {
    if (resto.isEmpty) return;
    if (tipo == TipoDeValor.terminacion) {
      yield resto.map((f) => f.texto).join(' ');
      return;
    }
    final tope = resto.length < fragmentosPorValor
        ? resto.length
        : fragmentosPorValor;
    for (var k = 1; k <= tope; k++) {
      yield resto.take(k).map((f) => f.texto).join(' ');
    }
  }
}

class _Etiqueta {
  final LineaDeTexto linea;
  final int primero;
  final int ultimo;
  const _Etiqueta(this.linea, this.primero, this.ultimo);
}
