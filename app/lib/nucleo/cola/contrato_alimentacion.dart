/// Lo que la cola sabe del servidor del **presupuesto de comida simple**
/// (migraciones `20261168` a `20261170`, `supabase/README.md`, especificación
/// `docs/specs/fase-8-alimentacion-presupuesto-simple.md`, secciones 8 y 13):
///
/// - **Tipos de la cola** `alimentacion.presupuesto.*`, uno por función de
///   escritura del servidor. Ninguna tabla admite escritura directa: todo sube
///   llamando a una **función** (RPC) con la sesión de quien lo registró. Los
///   tipos son **personales** ([esTipoPersonal]): el dinero nunca sale con el
///   origen «tablet de la casa» (D14) y la cuenta Casa no ve nada del
///   presupuesto (D28).
/// - **Ids del teléfono:** el producto lleva su UUID desde que se agrega
///   (`p_id`), y es también el id del registro de la cola. Cada función del
///   servidor es **idempotente** (`ya_estaba`, `quitado = false`, borrar lo que
///   ya no está devuelve `false`): reenviar tras una respuesta perdida no duplica.
/// - **Orden de subida:** todo lo de la lista y el monto va en el nivel 0, así
///   que se conserva el orden en que se hicieron (agregar antes de marcar).
///   Ligar la compra con Finanzas ([TipoColaPresupuesto.vincularLote]) va en el
///   nivel 6: después de `fin_movimientos` (nivel 5), que el servidor exige.
/// - **Errores:** el servidor habla en español, pero **su texto nunca se muestra**:
///   [traducirErrorDePresupuesto] lo cambia por un motivo redactado aquí, sin
///   cifras. `P0002` (el producto o el movimiento aún no existe en el servidor)
///   se reintenta como dependencia; los demás errores del servidor son
///   permanentes y el registro pasa a «Por revisar» **con lo que se escribió**.
/// - **D3 y D6:** ningún precio ni monto entra a la voz, a la IA ni a los
///   registros de depuración. Este archivo no importa nada de voz ni de
///   asistente, y [descripcionPresupuesto] nunca incluye dinero.
///
/// La prueba `test/nucleo/cola/contrato_presupuesto_test.dart` lee las
/// migraciones y falla si cualquier nombre de función, de parámetro o de tipo
/// deja de coincidir con ellas.
library;

import 'dart:convert';

/// Tipos de la cola del presupuesto de comida simple.
abstract final class TipoColaPresupuesto {
  /// Prefijo de todos (para reconocerlos y para marcarlos como personales).
  static const prefijo = 'alimentacion.presupuesto.';

  static const fijarMonto = '${prefijo}fijar_monto';
  static const quitarMonto = '${prefijo}quitar_monto';
  static const agregarItem = '${prefijo}agregar_item';
  static const editarItem = '${prefijo}editar_item';
  static const borrarItem = '${prefijo}borrar_item';
  static const marcarItem = '${prefijo}marcar_item';
  static const regresarItem = '${prefijo}regresar_item';
  static const vincularLote = '${prefijo}vincular_lote';

  static const todos = {
    fijarMonto,
    quitarMonto,
    agregarItem,
    editarItem,
    borrarItem,
    marcarItem,
    regresarItem,
    vincularLote,
  };
}

/// Nivel de subida del lote ligado a Finanzas: después de `fin_movimientos`
/// (nivel 5 en [nivelesDeSubidaFinanzas]).
const int nivelVincularLote = 6;

/// Cuánto se reintenta una operación cuyo producto o movimiento el servidor
/// todavía no ve (`P0002`) antes de pasarla a «Por revisar»: **24 horas
/// aproximadamente**, como la tarjeta excedida. Da tiempo a que suba el alta del
/// producto o el gasto de Finanzas desde este u otro equipo.
const plazoProductoAusente = Duration(hours: 24);

/// Una función del servidor que sube un tipo de la cola.
class ContratoRpc {
  const ContratoRpc({
    required this.funcion,
    required this.obligatorios,
    this.opcionales = const {},
    this.nivel = 0,
  });

  /// Nombre de la función (`/rest/v1/rpc/<funcion>`).
  final String funcion;

  /// Parámetros que la carga **siempre** lleva: nombre → tipo SQL.
  final Map<String, String> obligatorios;

  /// Parámetros que la carga puede llevar (el servidor tiene valor por omisión).
  final Map<String, String> opcionales;

  /// Nivel de subida (ver [nivelVincularLote]).
  final int nivel;

  /// Todos los parámetros que la carga puede llevar.
  Set<String> get permitidos => {...obligatorios.keys, ...opcionales.keys};
}

/// Tipo de la cola → función del servidor, con sus parámetros EXACTOS.
const Map<String, ContratoRpc> rpcsDePresupuesto = {
  TipoColaPresupuesto.fijarMonto: ContratoRpc(
    funcion: 'ali_fijar_monto_semanal',
    obligatorios: {
      'p_hogar_id': 'uuid',
      'p_semana': 'date',
      'p_monto_centavos': 'bigint',
    },
  ),
  TipoColaPresupuesto.quitarMonto: ContratoRpc(
    funcion: 'ali_quitar_monto_semanal',
    obligatorios: {'p_hogar_id': 'uuid', 'p_semana': 'date'},
  ),
  TipoColaPresupuesto.agregarItem: ContratoRpc(
    funcion: 'ali_agregar_item_simple',
    obligatorios: {
      'p_hogar_id': 'uuid',
      'p_id': 'uuid',
      'p_nombre': 'text',
      'p_cantidad_milesimas': 'integer',
    },
    opcionales: {
      'p_precio_unitario_centavos': 'bigint',
      'p_semana': 'date',
      'p_agregado_en': 'timestamptz',
    },
  ),
  TipoColaPresupuesto.editarItem: ContratoRpc(
    funcion: 'ali_editar_item_simple',
    obligatorios: {'p_id': 'uuid'},
    opcionales: {
      'p_nombre': 'text',
      'p_cantidad_milesimas': 'integer',
      'p_precio_unitario_centavos': 'bigint',
      'p_quitar_precio': 'boolean',
    },
  ),
  TipoColaPresupuesto.borrarItem: ContratoRpc(
    funcion: 'ali_borrar_item_simple',
    obligatorios: {'p_id': 'uuid'},
  ),
  TipoColaPresupuesto.marcarItem: ContratoRpc(
    funcion: 'ali_marcar_item_simple',
    obligatorios: {'p_id': 'uuid'},
    opcionales: {
      'p_precio_unitario_centavos': 'bigint',
      'p_cantidad_milesimas': 'integer',
      'p_comprado_en': 'timestamptz',
    },
  ),
  TipoColaPresupuesto.regresarItem: ContratoRpc(
    funcion: 'ali_regresar_item_simple',
    obligatorios: {'p_id': 'uuid'},
  ),
  TipoColaPresupuesto.vincularLote: ContratoRpc(
    funcion: 'ali_vincular_lote_simple',
    obligatorios: {
      'p_hogar_id': 'uuid',
      'p_movimiento_id': 'uuid',
      'p_ids': 'uuid[]',
    },
    nivel: nivelVincularLote,
  ),
};

/// Las funciones de **lectura** del servidor (no suben por la cola: necesitan
/// señal). Mismos nombres de parámetro que las migraciones.
const String funcionResumenPresupuesto = 'ali_resumen_presupuesto_simple';
const String funcionEstadoPresupuesto = 'ali_estado_presupuesto_simple';

/// Parámetros de lectura que manda la app (`p_persona_id` no: el monto es del
/// hogar). Para la prueba de contrato.
const Map<String, Map<String, String>> parametrosDeLectura = {
  funcionResumenPresupuesto: {'p_hogar_id': 'uuid', 'p_semana': 'date'},
  funcionEstadoPresupuesto: {'p_hogar_id': 'uuid', 'p_semana': 'date'},
};

/// Tablas de las que lee la app (la escritura es solo por función).
abstract final class TablasPresupuesto {
  static const montos = 'ali_presupuesto_semanal';
  static const lista = 'ali_lista_simple';
}

// ---------------------------------------------------------------------------
// Errores del servidor → motivos en español, sin texto crudo
// ---------------------------------------------------------------------------

/// Qué hace la cola con un error del servidor.
enum DestinoDeError {
  /// Falla pasajera (sin señal, servidor ocupado): se reintenta.
  reintentar,

  /// Falta algo que quizá aún no sube (`P0002`, `23503`): se reintenta sin
  /// detener la ronda y, a las [plazoProductoAusente], pasa a «Por revisar».
  dependencia,

  /// El servidor no lo acepta: pasa a «Por revisar» con [TraduccionDeError.motivo].
  rechazo,
}

class TraduccionDeError {
  const TraduccionDeError(this.destino, [this.motivo]);

  final DestinoDeError destino;

  /// Redactado aquí, nunca copiado del servidor. `null` solo al reintentar.
  final String? motivo;
}

/// Motivos (en español, sin códigos, cifras ni el texto del servidor).
const motivoPresupuestoSinPermiso =
    'Tu cuenta no puede hacer este cambio en el presupuesto de comida. Pídelo '
    'al dueño o a la pareja.';
const motivoPresupuestoNoAceptado =
    'El servidor no aceptó este cambio del presupuesto de comida. Revísalo o '
    'descártalo; si se repite, avisa a soporte.';
const motivoPresupuestoAusente =
    'Este cambio es de un producto que el servidor no encuentra: quizá ya lo '
    'quitaron o todavía no subió. Revisa la lista; si no hace falta, '
    'descártalo.';
const motivoPresupuestoMovimientoAusente =
    'El gasto de la compra todavía no está en Finanzas. Revisa que se haya '
    'registrado; si no, descarta esto y cierra la compra otra vez.';
const motivoPresupuestoVersiones =
    'La app y el servidor no coinciden en esta operación. Avisa a soporte; '
    'no se perdió nada de lo que escribiste.';
const motivoPresupuestoTope =
    'El hogar llegó al tope de productos o de montos guardados. Borra lo que '
    'ya no uses.';
const motivoPresupuestoFecha =
    'La fecha de este cambio está muy lejos de hoy (el servidor admite hasta '
    '90 días atrás). Revisa la fecha de tu teléfono.';
const motivoPresupuestoIdEnUso =
    'Ese producto tiene el mismo identificador que otro de otra persona. '
    'Descártalo y vuelve a agregarlo.';

/// Trozos del texto que escribe el servidor y que [traducirErrorDePresupuesto]
/// **reconoce** para elegir el motivo (jamás se muestran). La prueba de
/// contrato comprueba que cada uno sigue escrito en las migraciones; en
/// minúsculas.
const List<String> fragmentosDelServidor = [
  'libro compartido de las compras de la casa',
  'no escribes en el libro de la casa',
  'la suma de los productos',
  'ya está en otro movimiento',
  'respalda otras compras',
  'está anulado',
  'debe ser un gasto',
  'solo se ligan productos comprados',
  'ya está comprado',
  'no se edita',
  'antes de haberlo agregado',
  'hasta 90 días atrás',
];

bool _tiene(String? mensaje, String fragmento) =>
    (mensaje ?? '').toLowerCase().contains(fragmento);

/// Traduce un error del servidor de [funcion] (nombre de la función SQL) a lo
/// que debe hacer la cola y, si es un rechazo, al motivo para la persona.
///
/// [clasificarReintento] dice si [codigo] es una falla pasajera (la misma
/// clasificación de la cola: red, bloqueos, servidor ocupado, token vencido).
TraduccionDeError traducirErrorDePresupuesto({
  required String funcion,
  required String? codigo,
  required String? mensaje,
  required bool Function(String? codigo) clasificarReintento,
}) {
  if (codigo == null || clasificarReintento(codigo)) {
    return const TraduccionDeError(DestinoDeError.reintentar);
  }
  // No existe lo que se pide: otro equipo aún no sube el alta, o ya lo quitaron.
  if (codigo == 'P0002' || codigo == '23503') {
    return TraduccionDeError(
      DestinoDeError.dependencia,
      funcion == 'ali_vincular_lote_simple' && _tiene(mensaje, 'movimiento')
          ? motivoPresupuestoMovimientoAusente
          : motivoPresupuestoAusente,
    );
  }
  // La función o un parámetro no existen en el servidor: error de versión.
  if (codigo == 'PGRST202' || codigo == 'PGRST204' || codigo == '42883') {
    return const TraduccionDeError(
      DestinoDeError.rechazo,
      motivoPresupuestoVersiones,
    );
  }
  switch (codigo) {
    case '42501':
      return TraduccionDeError(
        DestinoDeError.rechazo,
        switch (funcion) {
          'ali_editar_item_simple' =>
            'Tu cuenta solo edita los productos que agregó. Pídelo al dueño o '
                'a la pareja.',
          'ali_borrar_item_simple' =>
            'Tu cuenta solo quita los productos que agregó. Pídelo al dueño o '
                'a la pareja.',
          'ali_fijar_monto_semanal' || 'ali_quitar_monto_semanal' =>
            'Tu cuenta no cambia el monto de comida. Lo cambian el dueño o la '
                'pareja.',
          'ali_vincular_lote_simple' =>
            _tiene(mensaje, 'no escribes en el libro de la casa')
                ? 'No tienes permiso para escribir en el libro de la casa, '
                      'así que esta compra no se puede ligar a Finanzas.'
                : 'Tu cuenta no liga compras con Finanzas. Lo hacen el dueño '
                      'o la pareja.',
          _ => motivoPresupuestoSinPermiso,
        },
      );
    case '23505':
      return const TraduccionDeError(
        DestinoDeError.rechazo,
        motivoPresupuestoIdEnUso,
      );
    case '54000':
      return const TraduccionDeError(
        DestinoDeError.rechazo,
        motivoPresupuestoTope,
      );
    case '22023':
      return TraduccionDeError(
        DestinoDeError.rechazo,
        _motivoDe22023(funcion, mensaje),
      );
  }
  return const TraduccionDeError(
    DestinoDeError.rechazo,
    motivoPresupuestoNoAceptado,
  );
}

String _motivoDe22023(String funcion, String? mensaje) {
  if (_tiene(mensaje, 'hasta 90 días atrás')) return motivoPresupuestoFecha;
  switch (funcion) {
    case 'ali_fijar_monto_semanal':
      return 'El monto o la semana no cumplen las reglas (el monto va de '
          '\$0.01 a \$1,000,000.00 y la semana empieza en lunes). Corrígelos '
          'y vuelve a fijarlo.';
    case 'ali_quitar_monto_semanal':
      return 'El monto de una semana pasada no se quita porque ya se vio. '
          'Fija otro monto si hace falta.';
    case 'ali_agregar_item_simple':
      return 'Los datos del producto no cumplen las reglas (nombre de 1 a 80 '
          'letras, cantidad mayor que cero y precio de \$0.01 a \$100,000.00) '
          'o su semana está fuera de lo permitido. Corrígelos y vuelve a '
          'agregarlo.';
    case 'ali_editar_item_simple':
      return _tiene(mensaje, 'no se edita')
          ? 'Este producto ya está comprado y no se edita. Regrésalo a '
                'pendiente y vuelve a cambiarlo.'
          : 'Los datos del producto no cumplen las reglas (nombre de 1 a 80 '
                'letras, cantidad mayor que cero y precio de \$0.01 a '
                '\$100,000.00). Corrígelos y vuelve a editarlo.';
    case 'ali_borrar_item_simple':
      return 'Un producto comprado no se quita. Regrésalo a pendiente '
          'primero.';
    case 'ali_marcar_item_simple':
      if (_tiene(mensaje, 'ya está comprado')) {
        return 'Este producto ya estaba comprado con otros datos. Revisa la '
            'lista.';
      }
      if (_tiene(mensaje, 'antes de haberlo agregado')) {
        return 'La hora de la compra es anterior a la del producto. Revisa la '
            'fecha de tu teléfono.';
      }
      return 'El precio o la cantidad del ticket no cumplen las reglas. '
          'Corrígelos y vuelve a marcarlo.';
    case 'ali_regresar_item_simple':
      return 'Esta compra ya está en Finanzas: se corrige allá con una '
          'anulación.';
    case 'ali_vincular_lote_simple':
      if (_tiene(mensaje, 'libro compartido de las compras de la casa')) {
        return 'El dueño todavía no elige el libro compartido de las compras '
            'de la casa. Cuando lo elija, vuelve a cerrar la compra.';
      }
      if (_tiene(mensaje, 'la suma de los productos')) {
        return 'La suma de los productos ya no es el monto del gasto '
            'registrado en Finanzas. Revisa la lista y la compra.';
      }
      if (_tiene(mensaje, 'ya está en otro movimiento') ||
          _tiene(mensaje, 'respalda otras compras')) {
        return 'Algún producto ya está ligado a otro gasto de Finanzas. '
            'Revisa la lista.';
      }
      if (_tiene(mensaje, 'está anulado') ||
          _tiene(mensaje, 'debe ser un gasto')) {
        return 'El gasto de Finanzas está anulado o no es de la casa. Cierra '
            'la compra otra vez.';
      }
      if (_tiene(mensaje, 'solo se ligan productos comprados')) {
        return 'Solo se ligan productos comprados y con precio. Revisa la '
            'lista.';
      }
      return 'El servidor no pudo ligar esta compra con Finanzas. Revísala '
          'en la lista.';
  }
  return motivoPresupuestoNoAceptado;
}

// ---------------------------------------------------------------------------
// «Por revisar»: cómo se llama cada registro (sin dinero)
// ---------------------------------------------------------------------------

/// Texto corto de un registro del presupuesto para «Por revisar». Solo lleva el
/// nombre del producto (nunca precios ni montos) y es `null` si [tipo] no es
/// del presupuesto.
String? descripcionPresupuesto(String tipo, String cargaJson) {
  if (!tipo.startsWith(TipoColaPresupuesto.prefijo)) return null;
  String? nombre;
  try {
    final carga = jsonDecode(cargaJson);
    if (carga is Map && carga['p_nombre'] is String) {
      nombre = carga['p_nombre'] as String;
    }
  } catch (_) {
    nombre = null;
  }
  final que = switch (tipo) {
    TipoColaPresupuesto.agregarItem => 'Agregar un producto',
    TipoColaPresupuesto.editarItem => 'Cambiar un producto',
    TipoColaPresupuesto.borrarItem => 'Quitar un producto',
    TipoColaPresupuesto.marcarItem => 'Marcar un producto como comprado',
    TipoColaPresupuesto.regresarItem => 'Regresar un producto a pendiente',
    TipoColaPresupuesto.fijarMonto => 'Fijar el monto semanal',
    TipoColaPresupuesto.quitarMonto => 'Quitar el monto semanal',
    TipoColaPresupuesto.vincularLote => 'Ligar la compra con Finanzas',
    _ => 'Cambio',
  };
  final base = 'Presupuesto de comida · $que';
  return nombre == null || nombre.trim().isEmpty ? base : '$base: $nombre';
}
