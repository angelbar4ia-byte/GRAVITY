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
///   **Cerrar la compra** es UN solo registro ([TipoColaPresupuesto.registrarLote],
///   `ali_registrar_lote_simple`, migración `20261172`): el servidor inserta el
///   gasto en el libro de la casa y liga el lote en una transacción, así que ya
///   no hay un gasto de Finanzas por la cola de Finanzas ni un vínculo aparte. Va
///   en el nivel 0 (después de marcar los productos, que se subieron antes) y
///   lleva SIEMPRE `p_monto_esperado` (el total que la persona confirmó) y un id
///   de movimiento del teléfono (idempotente). [TipoColaPresupuesto.vincularLote]
///   (nivel 6) se conserva solo para reparar un gasto que ya existe.
/// - **Errores:** el servidor habla en español, pero **su texto nunca se muestra**:
///   [traducirErrorDePresupuesto] lo cambia por un motivo redactado aquí, sin
///   cifras. `P0002` (el producto o el movimiento aún no existe en el servidor)
///   se reintenta como dependencia; los demás errores del servidor son
///   permanentes y el registro pasa a «Por revisar» **con lo que se escribió**.
///   En el cierre de la compra: `AL001` (un precio cambió) y `AL010` (el lote
///   cambió en medio) se reintentan con el mismo id un rato
///   ([plazoLoteCambiado]); `FN001` (límite de la tarjeta) con la política de 24
///   horas ya existente; `AL002` a `AL009`, `42501`, `22023` y `55000` son
///   rechazos permanentes.
/// - **D3 y D6:** ningún precio ni monto entra a la voz, a la IA ni a los
///   registros de depuración. Este archivo no importa nada de voz ni de
///   asistente, y [descripcionPresupuesto] nunca incluye dinero.
///
/// La prueba `test/nucleo/cola/contrato_presupuesto_test.dart` lee las
/// migraciones y falla si cualquier nombre de función, de parámetro o de tipo
/// deja de coincidir con ellas.
library;

import 'dart:convert';

import 'cola_sin_conexion.dart'
    show motivoLimiteTarjetaExcedido, plazoLimiteTarjetaExcedido;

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

  /// Cierra la compra: gasto de Alimentación en el libro de la casa y vínculo
  /// del lote, en una transacción del servidor (`ali_registrar_lote_simple`).
  static const registrarLote = '${prefijo}registrar_lote';

  static const todos = {
    fijarMonto,
    quitarMonto,
    agregarItem,
    editarItem,
    borrarItem,
    marcarItem,
    regresarItem,
    vincularLote,
    registrarLote,
  };
}

/// Nivel de subida del vínculo de reparación ([TipoColaPresupuesto.vincularLote]):
/// después de `fin_movimientos` (nivel 5 en [nivelesDeSubidaFinanzas]), que el
/// servidor exige para ligar un gasto que ya existe. El cierre normal
/// ([TipoColaPresupuesto.registrarLote]) no lo necesita: va en el nivel 0.
const int nivelVincularLote = 6;

/// Función del servidor que cierra la compra en una sola transacción.
const String funcionRegistrarLote = 'ali_registrar_lote_simple';

/// Códigos estables del cierre de la compra → la clave que el servidor pone en
/// `message` (`supabase/migrations/20261172…` y `20261174…`). La app reconoce el CÓDIGO; la
/// clave solo sirve para que la prueba de contrato compruebe que siguen en la
/// migración. Nunca se muestran.
const Map<String, String> clavesDelCierreDeLote = {
  'AL001': 'lote_monto_cambio',
  'AL002': 'lote_sin_precio',
  'AL003': 'lote_no_comprado',
  'AL004': 'lote_ya_ligado',
  'AL005': 'lote_renglon_inexistente',
  'AL006': 'lote_movimiento_otro',
  'AL007': 'lote_libro_casa_sin_elegir',
  'AL008': 'lote_cuenta_invalida',
  'AL009': 'lote_categoria_faltante',
  'AL010': 'lote_cambio_en_curso',
};

/// Cuánto se reintenta, con el mismo id de movimiento, un cierre que el servidor
/// rechaza porque un precio cambió (`AL001`) o el lote cambió en medio (`AL010`)
/// antes de pasarlo a «Por revisar»: **15 minutos aproximadamente** (propuesta:
/// otro equipo puede estar corrigiendo el precio; no tiene sentido esperar
/// horas con un total ya confirmado que dejó de ser cierto).
const plazoLoteCambiado = Duration(minutes: 15);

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
    this.exigidosPorLaApp = const {},
    this.nulosPermitidos = const {},
    this.nivel = 0,
  });

  /// Nombre de la función (`/rest/v1/rpc/<funcion>`).
  final String funcion;

  /// Parámetros que la carga **siempre** lleva: nombre → tipo SQL.
  final Map<String, String> obligatorios;

  /// Parámetros que la carga puede llevar (el servidor tiene valor por omisión).
  final Map<String, String> opcionales;

  /// Parámetros de [opcionales] que la **app** exige siempre aunque el servidor
  /// tenga valor por omisión (p. ej. `p_monto_esperado` del cierre de la
  /// compra: sin él no se sube). Deben estar en [opcionales].
  final Set<String> exigidosPorLaApp;

  /// Parámetros de [obligatorios] que **siempre van en la carga pero pueden ir
  /// en `null`** (el servidor no les da valor por omisión: omitirlos es
  /// `PGRST202`; p. ej. `p_destino_persona` nulo = la casa).
  final Set<String> nulosPermitidos;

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
    // Sin `p_persona_id` el monto es del hogar; con él, de esa persona (solo la
    // propia). Sin `p_umbral_cerca_pb` el servidor hereda el aviso «Ya casi».
    opcionales: {'p_persona_id': 'uuid', 'p_umbral_cerca_pb': 'integer'},
  ),
  TipoColaPresupuesto.quitarMonto: ContratoRpc(
    funcion: 'ali_quitar_monto_semanal',
    obligatorios: {'p_hogar_id': 'uuid', 'p_semana': 'date'},
    opcionales: {'p_persona_id': 'uuid'},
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
      // `20261175`: tienda y unidad opcionales. Un cuerpo anterior (sin ellos)
      // sigue valiendo.
      'p_comercio': 'text',
      'p_unidad': 'text',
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
      'p_comercio': 'text',
      'p_unidad': 'text',
      'p_quitar_comercio': 'boolean',
      'p_quitar_unidad': 'boolean',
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
      'p_comercio': 'text',
      'p_unidad': 'text',
      'p_quitar_comercio': 'boolean',
      'p_quitar_unidad': 'boolean',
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
  TipoColaPresupuesto.registrarLote: ContratoRpc(
    funcion: funcionRegistrarLote,
    obligatorios: {
      'p_hogar_id': 'uuid',
      'p_movimiento_id': 'uuid',
      'p_cuenta_origen_id': 'uuid',
      'p_ids': 'uuid[]',
    },
    opcionales: {
      'p_nota': 'text',
      'p_fecha': 'date',
      'p_monto_esperado': 'bigint',
    },
    exigidosPorLaApp: {'p_monto_esperado'},
  ),
};

/// `ali_fijar_libro_casa(p_hogar_id, p_libro_id) -> {libro_casa_id,
/// ya_estaba}` (migración `20261174`): guarda el libro compartido de las
/// compras de la casa. Dueño y pareja; `42501` a los demás y `22023` si el
/// libro no es compartido activo del hogar. **No sube por la cola** (necesita
/// señal, como una lectura; es idempotente): sección 17.3 de la especificación.
const String funcionFijarLibroCasa = 'ali_fijar_libro_casa';

/// Parámetros que manda la app a [funcionFijarLibroCasa] (todos obligatorios).
/// Para la prueba de contrato.
const Map<String, String> parametrosFijarLibroCasa = {
  'p_hogar_id': 'uuid',
  'p_libro_id': 'uuid',
};

/// Las funciones de **lectura** del servidor (no suben por la cola: necesitan
/// señal). Mismos nombres de parámetro que las migraciones.
const String funcionResumenPresupuesto = 'ali_resumen_presupuesto_simple';
const String funcionEstadoPresupuesto = 'ali_estado_presupuesto_simple';

/// Parámetros de lectura que manda la app (`p_persona_id` solo cuando se mira
/// el monto de una persona; sin él, el del hogar). Para la prueba de contrato.
const Map<String, Map<String, String>> parametrosDeLectura = {
  funcionResumenPresupuesto: {
    'p_hogar_id': 'uuid',
    'p_semana': 'date',
    'p_persona_id': 'uuid',
  },
  funcionEstadoPresupuesto: {
    'p_hogar_id': 'uuid',
    'p_semana': 'date',
    'p_persona_id': 'uuid',
  },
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

  /// Falta algo que quizá aún no sube (`P0002`, `23503`) o la causa puede
  /// pasar sola (`AL001`, `AL010`, `FN001` del cierre de la compra): se
  /// reintenta sin detener la ronda y, al cumplirse [TraduccionDeError.plazo]
  /// (por omisión [plazoProductoAusente]), pasa a «Por revisar».
  dependencia,

  /// El servidor no lo acepta: pasa a «Por revisar» con [TraduccionDeError.motivo].
  rechazo,
}

class TraduccionDeError {
  const TraduccionDeError(this.destino, [this.motivo, this.plazo]);

  final DestinoDeError destino;

  /// Redactado aquí, nunca copiado del servidor. `null` solo al reintentar.
  final String? motivo;

  /// Solo con [DestinoDeError.dependencia]: cuánto se reintenta antes de pasar
  /// a «Por revisar». `null` = [plazoProductoAusente].
  final Duration? plazo;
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

// Cierre de la compra (`ali_registrar_lote_simple`): sin cifras y sin el texto
// del servidor. Todos dicen qué hacer; ninguno pierde lo escrito (el registro
// sigue en «Por revisar» para reintentar o descartar).
const motivoLoteMontoCambio =
    'Un precio de la lista cambió después de que confirmaste el total, así que '
    'no se registró la compra. Revisa el total y cierra la compra otra vez.';
const motivoLoteCambioEnCurso =
    'La lista cambió mientras se cerraba la compra y no se registró. Revisa el '
    'total y cierra la compra otra vez.';
const motivoLoteSinPrecio =
    'Algún producto de la compra no tiene precio. Ponle precio y cierra la '
    'compra otra vez.';
const motivoLoteNoComprado =
    'Algún producto ya no está marcado como comprado. Revisa la lista y cierra '
    'la compra otra vez.';
const motivoLoteYaLigado =
    'Algún producto ya está ligado a otro gasto de Finanzas. Revisa la lista.';
const motivoLoteRenglonInexistente =
    'Algún producto de la compra ya no está en la lista. Revisa la lista y '
    'cierra la compra otra vez.';
const motivoLoteMovimientoOtro =
    'Ese gasto ya existe en Finanzas con otro contenido o fue anulado. Cierra '
    'la compra otra vez: se registrará como un gasto nuevo.';
const motivoLoteLibroSinElegir =
    'Falta elegir el libro compartido de las compras de la casa. Elígelo y '
    'cierra la compra otra vez.';
const motivoLoteCuentaInvalida =
    'La cuenta de pago no es una cuenta del libro de la casa o ya no está '
    'activa. Elige otra y cierra la compra otra vez.';
const motivoLoteCategoriaFaltante =
    'No está la categoría Alimentación del sistema en Finanzas. Revisa las '
    'categorías del libro o avisa a soporte.';
const motivoLoteSinPermiso =
    'Tu cuenta no puede cerrar la compra: la cierran el dueño o la pareja, y '
    'hace falta poder escribir en el libro de la casa.';
const motivoLoteFecha =
    'La fecha de la compra está muy lejos de hoy y el servidor no la acepta. '
    'Revisa la fecha de tu teléfono y cierra la compra otra vez.';
const motivoLoteDatos =
    'Los datos de la compra no cumplen las reglas (cantidad de productos, '
    'importe mayor que cero o la fecha de la compra). Revisa la lista y cierra '
    'la compra otra vez.';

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
  // Tienda y unidad (`20261175`).
  'indica la tienda o la unidad',
  'la tienda',
  'la unidad debe ser',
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
  if (funcion == funcionRegistrarLote) {
    final cierre = _traducirCierreDeLote(codigo, mensaje);
    if (cierre != null) return cierre;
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

/// Los errores de `ali_registrar_lote_simple` (cierre de la compra). `null` si
/// el código no es de los suyos: lo resuelve la traducción general (versión,
/// producto ausente…). El texto del servidor solo se mira para reconocer el
/// caso de fecha de `22023`; nunca se muestra.
TraduccionDeError? _traducirCierreDeLote(String codigo, String? mensaje) {
  TraduccionDeError rechazo(String motivo) =>
      TraduccionDeError(DestinoDeError.rechazo, motivo);
  switch (codigo) {
    // Un precio cambió o el lote cambió en medio: se reintenta con el MISMO id
    // un rato (el servidor no dejó nada) y, si persiste, a «Por revisar».
    case 'AL001':
      return const TraduccionDeError(
        DestinoDeError.dependencia,
        motivoLoteMontoCambio,
        plazoLoteCambiado,
      );
    case 'AL010':
      return const TraduccionDeError(
        DestinoDeError.dependencia,
        motivoLoteCambioEnCurso,
        plazoLoteCambiado,
      );
    // Límite de la tarjeta: la política de 24 horas que ya existe (un abono
    // encolado después puede subir lo disponible).
    case 'FN001':
      return const TraduccionDeError(
        DestinoDeError.dependencia,
        motivoLimiteTarjetaExcedido,
        plazoLimiteTarjetaExcedido,
      );
    case 'AL002':
      return rechazo(motivoLoteSinPrecio);
    case 'AL003':
      return rechazo(motivoLoteNoComprado);
    case 'AL004':
      return rechazo(motivoLoteYaLigado);
    case 'AL005':
      return rechazo(motivoLoteRenglonInexistente);
    case 'AL006' || '23505':
      return rechazo(motivoLoteMovimientoOtro);
    case 'AL007':
      return rechazo(motivoLoteLibroSinElegir);
    // La cuenta no es del libro (AL008), no está activa (55000) o no existe
    // (23503 del validador del libro): permanente, la cuenta salió del servidor.
    case 'AL008' || '55000' || '23503':
      return rechazo(motivoLoteCuentaInvalida);
    case 'AL009':
      return rechazo(motivoLoteCategoriaFaltante);
    case '42501':
      return rechazo(motivoLoteSinPermiso);
    case '22023':
      return rechazo(
        _tiene(mensaje, 'hasta 90 días atrás')
            ? motivoLoteFecha
            : motivoLoteDatos,
      );
  }
  return null;
}

/// Tienda o unidad que el servidor rechazó (`22023`, migración `20261175`):
/// sin el texto del servidor ni lo que se escribió.
String? _motivoDeTiendaOUnidad(String funcion, String? mensaje) {
  const funciones = {
    'ali_agregar_item_simple',
    'ali_editar_item_simple',
    'ali_marcar_item_simple',
  };
  if (!funciones.contains(funcion)) return null;
  if (_tiene(mensaje, 'indica la tienda o la unidad')) {
    return 'Este cambio pone y quita la tienda o la unidad al mismo tiempo. '
        'Corrígelo y vuelve a intentarlo.';
  }
  if (_tiene(mensaje, 'la unidad debe ser')) {
    return 'La unidad no es una de las que acepta el servidor (kg, g, l, ml, '
        'pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo). Elige otra y vuelve '
        'a intentarlo.';
  }
  if (_tiene(mensaje, 'la tienda')) {
    return 'El nombre de la tienda no cumple las reglas (de 1 a 60 letras, '
        'sin caracteres raros). Corrígelo o déjalo vacío y vuelve a '
        'intentarlo.';
  }
  return null;
}

String _motivoDe22023(String funcion, String? mensaje) {
  if (_tiene(mensaje, 'hasta 90 días atrás')) return motivoPresupuestoFecha;
  final tienda = _motivoDeTiendaOUnidad(funcion, mensaje);
  if (tienda != null) return tienda;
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
        return 'Falta elegir el libro compartido de las compras de la casa. '
            'Elígelo y vuelve a cerrar la compra.';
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
    TipoColaPresupuesto.registrarLote => 'Cerrar la compra de la lista',
    _ => 'Cambio',
  };
  final base = 'Presupuesto de comida · $que';
  return nombre == null || nombre.trim().isEmpty ? base : '$base: $nombre';
}
