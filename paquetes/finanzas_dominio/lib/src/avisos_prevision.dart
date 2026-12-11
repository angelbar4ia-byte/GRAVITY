/// Avisos de los sobres de pagos grandes (sección 6 de
/// `docs/specs/fase-8-finanzas-presupuesto-seccion.md`; D3, D6 y D20). Dart
/// puro.
///
/// Son de **catálogo cerrado**: el título es el de [TipoAlerta] (máximo 40
/// caracteres, sin dígitos, sin «$» y sin nombres) y la frase fija es la que se
/// ve al abrir el aviso **dentro de Finanzas**. **Nunca** llevan cifras, el
/// nombre del gasto ni el de la cuenta. El objeto es el `libro` y la clave
/// trae solo ids y la fecha del aviso.
///
/// Decisiones del dueño (12/dic/2026):
///
/// - el aviso del vencimiento sale **4 y 1 semanas antes**
///   ([semanasDeAvisoDeVencimiento]);
/// - llega a **todos los que escriben en el libro** ([destinatariosDeAvisoDePrevision]),
///   no solo a quien administra;
/// - con el libro de Papá **desconectado** no se emite nada, y no existe un
///   aviso «para papá»;
/// - ninguno es crítico (tope de D20: 3 avisos no críticos al día y sin molestar
///   de 22:00 a 07:00, que resuelve `planearDia`).
library;

import 'alertas.dart';
import 'avisos_app.dart';
import 'conciliacion_estado.dart' show destinatariosDeAvisoDeConciliacion;
import 'fecha.dart';
import 'libros.dart';
import 'prevision.dart';
import 'semana.dart';

/// Frase fija de «el sobre no alcanza» (sin cifras).
const fraseAvisoSobreNoAlcanza =
    'Un pago grande necesita más ahorro cada semana.';

/// Frase fija de «el pago grande vence pronto» (sin cifras).
const fraseAvisoSobreVence =
    'Un pago grande vence pronto. Revisa si el sobre alcanza.';

/// Semanas antes del vencimiento en que avisa: 4 y 1.
const List<int> semanasDeAvisoDeVencimiento = [4, 1];

/// Las dos clases de aviso de los sobres.
enum TipoAvisoPrevision {
  noAlcanza(TipoAlerta.sobreNoAlcanza, fraseAvisoSobreNoAlcanza),
  vence(TipoAlerta.sobreVence, fraseAvisoSobreVence);

  const TipoAvisoPrevision(this.tipoDeAlerta, this.frase);

  /// El tipo del catálogo de alertas.
  final TipoAlerta tipoDeAlerta;

  /// La frase fija (sin cifras).
  final String frase;
}

/// Los avisos de los sobres que corresponden **hoy**, listos para emitir con
/// `fin_emitir_aviso` (idempotentes por clave):
///
/// - `sobre_no_alcanza`: un sobre abierto con estado «no alcanza» (uno por
///   sobre y semana; la clave lleva el lunes de la semana de [hoy]);
/// - `sobre_vence`: el sobre abierto está a [semanasDeAviso] semanas o menos
///   del vencimiento ajustado y todavía no vence. Sale **solo el aviso más
///   cercano** que ya tocó (4 semanas antes, y luego 1 semana antes); la clave
///   lleva la fecha de ese aviso.
///
/// Un sobre cubierto, pagado, cancelado o vencido sin pagar no emite `vence`
/// (lo vencido se ve en «Lo que falta»). [evaluaciones] son las de
/// [evaluarSobre].
List<AvisoPorEmitir> avisosDePrevision({
  required String libroId,
  required Iterable<EvaluacionDeSobre> evaluaciones,
  required Fecha hoy,
  List<int> semanasDeAviso = semanasDeAvisoDeVencimiento,
}) {
  final lunes = '${Semana.de(hoy).inicio}';
  final avisos = <AvisoPorEmitir>[];
  for (final e in evaluaciones) {
    final objeto = '$libroId-${e.sobre.id}';
    if (e.estado == EstadoDerivadoDelSobre.noAlcanza) {
      avisos.add(
        AvisoPorEmitir(
          tipo: TipoAlerta.sobreNoAlcanza,
          objetoTipo: 'libro',
          objetoId: libroId,
          clave: claveDeAviso(TipoAlerta.sobreNoAlcanza, objeto, lunes),
        ),
      );
    }
    if (e.estado != EstadoDerivadoDelSobre.apartando &&
        e.estado != EstadoDerivadoDelSobre.noAlcanza) {
      continue;
    }
    // Vence: el aviso más cercano que ya tocó y el pago aún no llega.
    if (hoy.despuesDe(e.vencimientoAjustado)) continue;
    final fechas =
        [
          for (final s in semanasDeAviso)
            e.vencimientoAjustado.sumarDias(-7 * s),
        ]..sort();
    Fecha? toca;
    for (final f in fechas) {
      if (!f.despuesDe(hoy)) toca = f;
    }
    if (toca == null) continue;
    avisos.add(
      AvisoPorEmitir(
        tipo: TipoAlerta.sobreVence,
        objetoTipo: 'libro',
        objetoId: libroId,
        clave: claveDeAviso(TipoAlerta.sobreVence, objeto, '$toca'),
      ),
    );
  }
  return List.unmodifiable(avisos);
}

/// A quién llega un aviso de los sobres: **todas las personas que escriben en
/// el libro** (decisión del dueño). Un lector, la pareja de un libro personal,
/// la cuenta maestra, el familiar y la cuidadora no lo reciben (D19); el
/// resultado son ids únicos y ordenados.
///
/// Con el libro de Papá **desconectado** ([papaDesconectado]) no hay
/// destinatarios: el servidor no genera avisos de ese libro (D32). No existe un
/// aviso «para papá».
List<String> destinatariosDeAvisoDePrevision(
  Libro libro, {
  required Fecha hoy,
  bool papaDesconectado = false,
  Set<String> sinEscritura = const {},
  Set<String> sinRolFinanzas = const {},
}) {
  if (libro.tipo == TipoLibro.representado && papaDesconectado) {
    return const [];
  }
  return destinatariosDeAvisoDeConciliacion(
    libro,
    hoy: hoy,
    sinEscritura: sinEscritura,
    sinRolFinanzas: sinRolFinanzas,
  );
}
