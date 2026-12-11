/// Avisos de la pantalla de voz que dependen de los datos del libro y no del
/// dominio de la frase (spec fase-8 registro por voz, 3.4): un pago fijo
/// (Compromiso) de la misma categoría en la semana, y una fecha dictada que
/// cae en una semana cerrada. Funciones puras: sin red, sin texto dictado.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart';

import '../../estado/proveedores.dart' show ContextoFinanzas;

/// Qué tan parecido debe ser el monto del gasto al del pago fijo para
/// proponer vincularlos: dentro de este porcentaje del monto del compromiso
/// (respuesta del dueño, 11/dic/2026: categoría **y** monto parecido). El
/// borde es inclusivo: justo 20 % sí; un centavo más, no.
const margenMontoPagoFijoPorCiento = 20;

/// ¿[monto] es parecido a [esperado] (mismo orden de magnitud, sin
/// comparar con cero)? Cálculo entero, sin decimales.
bool montoParecidoAlPagoFijo(int monto, int esperado) {
  if (esperado <= 0 || monto <= 0) return false;
  final diferencia = (monto - esperado).abs();
  return diferencia * 100 <= esperado * margenMontoPagoFijoPorCiento;
}

/// Un pago fijo que coincide con un gasto de la tarjeta [borradorId].
class PagoFijoCoincide {
  const PagoFijoCoincide({
    required this.borradorId,
    required this.compromisoId,
    required this.nombre,
    required this.vencimiento,
  });

  final String borradorId;
  final String compromisoId;
  final String nombre;
  final Vencimiento vencimiento;

  @override
  String toString() => 'PagoFijoCoincide($compromisoId)';
}

/// La fecha de un borrador: la dictada o, si no la hay, hoy.
Fecha fechaDelBorrador(BorradorMovimiento b, Fecha hoy) =>
    b.fecha.valor ?? hoy;

/// Pagos fijos activos del libro del gasto, de la **misma categoría** y de
/// **monto parecido** ([montoParecidoAlPagoFijo]), con un
/// vencimiento en la semana de la fecha del gasto que aún no esté cumplido ni
/// vinculado. Solo gastos con libro y categoría ya elegidos.
List<PagoFijoCoincide> pagosFijosQueCoinciden(
  DatosFinanzas d,
  List<BorradorMovimiento> borradores,
  Fecha hoy,
) {
  final salida = <PagoFijoCoincide>[];
  final usados = <String>{};
  for (final b in borradores) {
    if (b.tipo != TipoBorrador.gasto) continue;
    final libroId = b.libro.valor;
    final categoriaId = b.categoria.valor;
    if (libroId == null || categoriaId == null) continue;
    final semana = Semana.de(fechaDelBorrador(b, hoy));
    final venc = vencimientosEntre(d, libroId, semana.inicio, semana.fin)
        .where((v) => v.origen == OrigenOcurrencia.compromiso);
    for (final v in venc) {
      final c = d.compromisosDe(libroId).where((c) => c.id == v.origenId);
      if (c.isEmpty || !c.first.activo) continue;
      if (c.first.categoriaId != categoriaId) continue;
      final monto = b.monto.valor;
      if (monto == null || !montoParecidoAlPagoFijo(monto, c.first.monto)) {
        continue;
      }
      final hecha = d.ocurrencias.any(
        (o) =>
            o.libroId == libroId &&
            o.origenId == v.origenId &&
            o.fechaProgramada == v.fecha.programada &&
            (o.estado == EstadoOcurrencia.cumplida || o.movimientoId != null),
      );
      if (hecha) continue;
      // Un mismo vencimiento solo se propone a una tarjeta.
      final clave = '${v.origenId}|${v.fecha.programada}';
      if (!usados.add(clave)) continue;
      salida.add(
        PagoFijoCoincide(
          borradorId: b.id,
          compromisoId: v.origenId,
          nombre: v.concepto,
          vencimiento: v,
        ),
      );
    }
  }
  return salida;
}

/// `true` si la semana de [fecha] está cerrada en el libro.
bool semanaCerradaDe(DatosFinanzas d, String libroId, Fecha fecha) =>
    d.semanaGuardada(libroId, Semana.de(fecha))?.estado ==
    EstadoSemana.cerrada;

/// «Fecha dicha: 12 oct 2026», la nota de lo registrado en la semana actual.
String notaFechaDicha(Fecha f) {
  const meses = [
    'ene', 'feb', 'mar', 'abr', 'may', 'jun',
    'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
  ];
  return 'Fecha dicha: ${f.dia} ${meses[f.mes - 1]} ${f.anio}';
}


/// Tarjetas cuya fecha cae en una semana cerrada y la persona **aún no
/// confirmó** qué hacer (respuesta del dueño: «solicitar confirmación de
/// fecha»). Sin una elección explícita no se puede guardar. Una elección vale
/// solo para la fecha en que se hizo: si la fecha cambia, se vuelve a pedir.
///
/// - [confirmadas]: id -> fecha con la que se eligió «Guardar con la fecha
///   dicha».
/// - [pasadasAHoy]: ids que se eligió registrar con la fecha de hoy (solo
///   cuentan mientras su fecha siga siendo la de hoy).
List<String> borradoresConFechaPorConfirmar(
  DatosFinanzas d,
  List<BorradorMovimiento> borradores,
  Fecha hoy, {
  required Map<String, Fecha> confirmadas,
  required Set<String> pasadasAHoy,
}) {
  final pendientes = <String>[];
  for (final b in borradores) {
    final libroId = b.libro.valor;
    if (libroId == null) continue;
    final fecha = fechaDelBorrador(b, hoy);
    if (!semanaCerradaDe(d, libroId, fecha)) continue;
    // «Pasada a hoy» vale solo mientras la fecha siga siendo hoy (V-M3): si
    // luego se editó a otra fecha de una semana cerrada, se vuelve a pedir.
    if (pasadasAHoy.contains(b.id) && fecha == hoy) continue;
    if (confirmadas[b.id] == fecha) continue;
    pendientes.add(b.id);
  }
  return pendientes;
}


/// Por qué no se puede crear el libro nuevo (el botón «Crear» queda apagado).
enum BloqueoLibroNuevo { soloLectura, sinPareja, variasPersonas, yaExiste }

/// Lo que se le propone a la persona al nombrar un libro que no existe: un
/// libro **compartido con su pareja** (respuesta del dueño, 11/dic/2026).
class PropuestaLibroNuevo {
  const PropuestaLibroNuevo({
    required this.nombre,
    this.parejaId,
    this.parejaNombre,
    this.bloqueo,
  });

  final String nombre;
  final String? parejaId;
  final String? parejaNombre;
  final BloqueoLibroNuevo? bloqueo;

  bool get sePuedeCrear => bloqueo == null && parejaId != null;

  @override
  String toString() => 'PropuestaLibroNuevo';
}

String _claveDeNombre(String n) =>
    n.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// Evalúa si [nombre] se puede crear como libro compartido con la pareja. Lo
/// que exige hoy el servicio: que no sea la cuenta maestra (solo lectura),
/// 2 o más adultos con Finanzas y que no exista ya un compartido con ese
/// nombre. La «pareja» es la **única** otra persona adulta con Finanzas del
/// hogar (sin la cuenta maestra); si hay más de una o ninguna, no se elige
/// por la persona.
PropuestaLibroNuevo propuestaDeLibroNuevo(
  ContextoFinanzas c,
  String nombre,
) {
  if (c.soloLecturaTotal) {
    return PropuestaLibroNuevo(
      nombre: nombre,
      bloqueo: BloqueoLibroNuevo.soloLectura,
    );
  }
  final clave = _claveDeNombre(nombre);
  final existe = c.datos.libros.any(
    (l) => l.tipo == TipoLibro.compartido && _claveDeNombre(l.nombre) == clave,
  );
  if (existe) {
    return PropuestaLibroNuevo(
      nombre: nombre,
      bloqueo: BloqueoLibroNuevo.yaExiste,
    );
  }
  final maestra = c.carga.cuentaMaestra;
  final otros = [
    for (final p in c.carga.adultosConFinanzas)
      if (p != c.personaId &&
          (maestra == null || c.carga.personas[p] != maestra))
        p,
  ];
  if (otros.isEmpty) {
    return PropuestaLibroNuevo(
      nombre: nombre,
      bloqueo: BloqueoLibroNuevo.sinPareja,
    );
  }
  if (otros.length > 1) {
    return PropuestaLibroNuevo(
      nombre: nombre,
      bloqueo: BloqueoLibroNuevo.variasPersonas,
    );
  }
  return PropuestaLibroNuevo(
    nombre: nombre,
    parejaId: otros.single,
    parejaNombre: c.carga.personas[otros.single] ?? 'tu pareja',
  );
}
