/// El límite disponible del estado de cuenta (LDE), rectificable a mano
/// (`docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md`, parte 1,
/// entrega E1). Dart puro, en centavos enteros con signo.
///
/// - Es **referencia**: no cambia el límite de la ficha, no cambia el
///   disponible de D35 (límite − saldo − pendientes − MSI) y no desbloquea ni
///   bloquea ninguna compra.
/// - **Rectificar es agregar** un registro más reciente del mismo corte con
///   `rectifica_a` apuntando al anterior; el anterior no se toca.
/// - Nunca se rellena con un cálculo propio: lo escribe la persona o lo lee el
///   lector de PDF.
library;

import 'ahorro_datos.dart';
import 'fecha.dart';

/// Error de la conciliación con un mensaje listo para la interfaz: sin cifras,
/// sin comercios y sin el nombre de la tarjeta.
class ErrorConciliacion implements Exception {
  const ErrorConciliacion(this.mensaje);

  final String mensaje;

  @override
  String toString() => 'ErrorConciliacion: $mensaje';
}

// ---------------------------------------------------------------- el importe

final RegExp _importeSinSigno = RegExp(
  r'^(?:(?:\d{1,3}(?:,\d{3})+|\d{1,12})(?:\.\d{1,2})?|\.\d{1,2})$',
);

/// Lee un importe en pesos con signo y devuelve **centavos** enteros, o `null`
/// si no es un importe válido.
///
/// Acepta `120`, `1,234.56`, `$ 1,234.56`, `-120.00` y `(120.00)` (el
/// paréntesis es negativo). Rechaza el texto basura, dos signos (`--5`,
/// `-(5)`, `(-5)`), un signo al final y el formato europeo `1.234,56` (coma
/// decimal): el mismo criterio estricto que el lector de PDF, para no
/// confundir miles con decimales en una cifra que no se puede comprobar.
int? importeConSigno(String texto) {
  var t = texto.replaceAll(RegExp(r'[\s$]'), '');
  if (t.isEmpty) return null;
  var negativo = false;
  if (t.startsWith('(') && t.endsWith(')')) {
    negativo = true;
    t = t.substring(1, t.length - 1);
  } else if (t.startsWith('-')) {
    negativo = true;
    t = t.substring(1);
  }
  if (!_importeSinSigno.hasMatch(t)) return null;
  t = t.replaceAll(',', '');
  final partes = t.split('.');
  final pesos = partes[0].isEmpty ? 0 : int.parse(partes[0]);
  final dec = partes.length < 2 ? '00' : partes[1].padRight(2, '0');
  final centavos = pesos * 100 + int.parse(dec);
  return negativo ? -centavos : centavos;
}

// ------------------------------------------------------- advertencia y cuadre

/// Advertencia (no bloqueo): un LDE mayor que el límite de crédito. Puede
/// haber saldo a favor. [limiteCredito] es el del PDF o, si no hay, el de la
/// ficha de la tarjeta.
bool limiteDisponibleExcedeElLimite(int limiteDisponible, int? limiteCredito) =>
    limiteCredito != null &&
    limiteCredito > 0 &&
    limiteDisponible > limiteCredito;

/// El cuadre `límite − uso` del estado contra lo que la persona escribe.
class CuadreLimiteDisponible {
  const CuadreLimiteDisponible({
    required this.segunElEstado,
    required this.escrito,
  });

  /// `límite de crédito − uso de la línea`, según los datos del PDF.
  final int segunElEstado;

  /// Lo que la persona pone.
  final int escrito;

  /// `true` si no coinciden: se pide la confirmación explícita.
  bool get difiere => segunElEstado != escrito;
}

/// El cuadre de [estado] con el LDE [escrito]: `null` si el estado no trae los
/// datos del PDF (límite de crédito y uso de la línea), caso en que no se pide
/// ninguna confirmación.
CuadreLimiteDisponible? cuadreDeLimiteDisponible(
  EstadoDeCuenta estado,
  int escrito,
) {
  final limite = estado.limiteCredito;
  final uso = estado.usoDeLaLinea;
  if (limite == null || uso == null) return null;
  return CuadreLimiteDisponible(segunElEstado: limite - uso, escrito: escrito);
}

// ------------------------------------------------------------- rectificar

/// Agrega la rectificación del LDE de [vigente] (el registro vigente de ese
/// corte): un registro **nuevo** con todo copiado del vigente, el LDE nuevo,
/// `limiteDisponibleOrigen = manual` y `rectificaA = vigente.id`. Nada se
/// edita.
///
/// - [id] lo calcula quien llama de forma estable (el mismo valor desde el
///   mismo vigente da el mismo id: reenviar no duplica).
/// - Si el LDE ya es [limiteDisponible], devuelve [vigente] sin crear nada.
/// - Si el estado trae los datos del PDF y `límite − uso` difiere de lo
///   escrito, exige [confirmoCuadre] (la rectificación humana manda sobre una
///   lectura equivocada, solo como referencia).
EstadoDeCuenta rectificarLimiteDisponible(
  EstadoDeCuenta vigente, {
  required int limiteDisponible,
  required String id,
  required DateTime registradoEn,
  bool confirmoCuadre = false,
}) {
  if (vigente.limiteDisponible == limiteDisponible) return vigente;
  final cuadre = cuadreDeLimiteDisponible(vigente, limiteDisponible);
  if (cuadre != null && cuadre.difiere && !confirmoCuadre) {
    throw const ErrorConciliacion(
      'Confirma que es lo que dice tu estado de cuenta.',
    );
  }
  return vigente.rectificado(
    id: id,
    limiteDisponible: limiteDisponible,
    registradoEn: registradoEn,
  );
}

// ------------------------------------------------------------ vigencia

/// El registro vigente de cada corte de la deuda [deudaId] (el más reciente
/// por `registradoEn`, luego `id`; regla 12 de la Fase 2), del corte más
/// antiguo al más reciente.
List<EstadoDeCuenta> estadosVigentesDeLaDeuda(
  Iterable<EstadoDeCuenta> estados,
  String deudaId,
) {
  final porCorte = <Fecha, EstadoDeCuenta>{};
  for (final e in estados) {
    if (e.deudaId != deudaId) continue;
    final actual = porCorte[e.fechaCorte];
    if (actual == null ||
        e.registradoEn.isAfter(actual.registradoEn) ||
        (e.registradoEn == actual.registradoEn &&
            e.id.compareTo(actual.id) > 0)) {
      porCorte[e.fechaCorte] = e;
    }
  }
  return porCorte.values.toList()
    ..sort((a, b) => a.fechaCorte.compareTo(b.fechaCorte));
}

/// El registro vigente del corte [corte] de [deudaId], o `null`.
EstadoDeCuenta? estadoVigenteDelCorte(
  Iterable<EstadoDeCuenta> estados,
  String deudaId,
  Fecha corte,
) {
  for (final e in estadosVigentesDeLaDeuda(estados, deudaId)) {
    if (e.fechaCorte == corte) return e;
  }
  return null;
}

/// El historial de un corte, del más antiguo al más reciente: cada registro
/// con su límite disponible y de dónde salió («Leído del PDF: … · Rectificado a
/// mano: …»). Solo los registros que traen límite disponible.
List<EstadoDeCuenta> historialDeLimiteDisponible(
  Iterable<EstadoDeCuenta> estados,
  String deudaId,
  Fecha corte,
) =>
    [
      for (final e in estados)
        if (e.deudaId == deudaId &&
            e.fechaCorte == corte &&
            e.limiteDisponible != null)
          e,
    ]..sort((a, b) {
      final r = a.registradoEn.compareTo(b.registradoEn);
      return r != 0 ? r : a.id.compareTo(b.id);
    });
