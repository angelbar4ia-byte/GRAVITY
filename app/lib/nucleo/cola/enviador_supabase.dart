/// Enviador de la cola hacia Supabase: cada `tipo` va a una tabla. Inserta con
/// `ON CONFLICT (id) DO NOTHING`, así un reenvío no duplica y sirve también
/// para el libro solo-agregar (no necesita permiso de actualizar).
///
/// Sigue el contrato del servidor (`supabase/README.md`, «Contrato para la
/// app»):
///
/// - **Mismo id y mismo contenido:** no hace nada y no falla (0 filas).
///   **Mismo id con otro contenido** en un libro solo agregar: 23505, un
///   duplicado real que requiere atención.
/// - **23503** (falta algo de lo que depende) se reintenta, sin detener la
///   ronda ([FaltaDependenciaEnvio]).
/// - **FN001** (compra con tarjeta que excede lo disponible, D36) también se
///   reintenta como [FaltaDependenciaEnvio]: un abono pudo subir después. A las
///   24 horas aproximadamente ([plazoLimiteTarjetaExcedido], límite propio:
///   57 intentos con la espera por omisión; no usa el de las demás
///   dependencias) pasa a "Por revisar" con [motivoLimiteTarjetaExcedido].
/// - **23514, 22023, 55000 y 42501** son permanentes: requieren atención.
/// - **Compra a meses (MSI)**: sube con UNA sola llamada a `fin_msi_crear`
///   ([funcionCrearMsi]), que crea cuenta, deuda, ficha y apertura en una
///   transacción: `FN001` deshace todo (no quedan restos) y un reenvío es
///   idempotente por id (`ya_estaba` es un éxito).
/// - **Columnas que pone el servidor** (`recibido_en`, `libro_origen_id`,
///   `libro_destino_id`, las generadas…): nunca se mandan
///   ([columnasQuePoneElServidor]).
/// - **Orden de subida** por dependencia ([nivelesDeSubidaFinanzas]).
/// - **Cambios de estado** (marcar la semana cerrada): `UPDATE` de solo esas
///   columnas, idempotente ([actualizaciones]).
///
/// Revisión de la Fase 0 (I4): sin sesión no envía (la petición saldría con la
/// llave pública y el servidor la negaría); los errores de red se reintentan,
/// y lo que el servidor no acepta queda en "requiere atención".
library;

import 'package:supabase_flutter/supabase_flutter.dart';

import '../base_local/base_local.dart' show OrigenRegistro;
import '../sesion/errores_red.dart';
import 'cola_sin_conexion.dart';
import 'contrato_alimentacion.dart';
import 'contrato_gimnasio.dart';
import 'contrato_habitos.dart' show onConflictDeHabitos;
import 'contrato_hogar.dart';
import 'contrato_pareja_bici.dart';
import 'contrato_servidor.dart';
import 'contrato_transferencias.dart';

/// Código (SQLSTATE) con que el servidor rechaza una compra con tarjeta que
/// excede lo disponible (`limite_tarjeta_excedido`, D36).
const codigoLimiteTarjetaExcedido = 'FN001';

/// Motivos (en español, sin códigos ni el texto del servidor) con que una compra
/// a meses rechazada por [funcionCrearMsi] queda en «Por revisar».
const motivoMsiSinPermiso =
    'No tienes permiso para guardar esta compra a meses. Pídele a quien '
    'administra el libro que la registre o que te dé acceso.';
const motivoMsiNoAceptada =
    'El servidor no aceptó los datos de esta compra a meses. Descártala y '
    'vuelve a registrarla; si se repite, avisa a soporte.';
const motivoMsiOtroContenido =
    'Ya hay una compra a meses con ese identificador y otro contenido. No se '
    'edita: descarta este registro, o dala de baja y vuelve a registrarla.';
const motivoMsiReglaDeLaTabla =
    'Los datos de la compra a meses no cumplen una regla del libro (montos, '
    'meses o fechas). Revísalos y vuelve a registrarla.';
const motivoMsiEstado =
    'El libro no admite esta compra a meses por ahora (por ejemplo, está '
    'archivado). Revísalo y vuelve a registrarla.';

class EnviadorSupabase implements EnviadorOrdenado {
  /// Envía siempre con [cliente].
  EnviadorSupabase(
    SupabaseClient cliente, {
    required this.tablas,
    this.actualizaciones = const {},
    this.funciones = const {},
    Map<String, ContratoRpc> rpcs = const {},
    this.alResponderFuncion,
    this.upserts = const {},
    this.borrados = const {},
    this.banderas = banderasPorHogar,
    this.niveles = nivelesDeSubidaDeLaApp,
    this.columnasDelServidor = columnasQuePoneElServidorDeLaApp,
    DateTime Function()? reloj,
  }) : rpcs = {...rpcsDeTransferencias, ...rpcs},
       _reloj = reloj ?? DateTime.now,
       _cliente = (() => cliente);

  /// Envía con el cliente que devuelva [cliente] en cada envío: en la tablet,
  /// el de la persona que entró con su PIN (I6).
  EnviadorSupabase.dinamico(
    SupabaseClient Function() cliente, {
    required this.tablas,
    this.actualizaciones = const {},
    this.funciones = const {},
    Map<String, ContratoRpc> rpcs = const {},
    this.alResponderFuncion,
    this.upserts = const {},
    this.borrados = const {},
    this.banderas = banderasPorHogar,
    this.niveles = nivelesDeSubidaDeLaApp,
    this.columnasDelServidor = columnasQuePoneElServidorDeLaApp,
    DateTime Function()? reloj,
  }) : rpcs = {...rpcsDeTransferencias, ...rpcs},
       _reloj = reloj ?? DateTime.now,
       _cliente = cliente;

  final SupabaseClient Function() _cliente;
  final DateTime Function() _reloj;

  /// Tabla de destino por tipo, p. ej. `{'finanzas.gasto': 'movimientos'}`.
  /// Cada módulo agrega la suya en su fase. Estos tipos **insertan** (con
  /// `ON CONFLICT (id) DO NOTHING`).
  final Map<String, String> tablas;

  /// Tipos que no insertan sino **cambian** una fila que ya está en el
  /// servidor, por `id`: tipo → tabla, p. ej.
  /// `{'finanzas.semana_cerrada': 'fin_semanas'}`. La carga lleva solo las
  /// columnas que cambian (`{'estado': 'cerrada'}`); el `id` del registro es el
  /// de la fila. Es idempotente: si la fila ya está así, no hace nada; si la
  /// fila aún no existe en el servidor, se reintenta (falta una dependencia).
  final Map<String, String> actualizaciones;

  /// Tipos que llaman a una **función** del servidor en lugar de escribir una
  /// tabla: tipo → función, p. ej. `{'habitos.sobres': 'hab_subir_sobres'}`. La
  /// carga son los parámetros de la función (`{'p_sobres': […]}`); deben ser
  /// idempotentes. Lo que responde la función (p. ej. los conflictos de
  /// `hab_subir_sobres`) va a [alResponderFuncion].
  final Map<String, String> funciones;

  /// Tipos que llaman a una **función con parámetros fijos** del servidor, con
  /// su propio nivel de subida y errores traducidos al español: el presupuesto
  /// de comida simple ([rpcsDePresupuesto]). La carga son los parámetros de la
  /// función y **solo** los que su contrato permite; el texto del servidor nunca
  /// llega a la persona ([traducirErrorDePresupuesto]). Incluye el cierre de la
  /// compra en una sola transacción ([TipoColaPresupuesto.registrarLote]), que
  /// exige `p_monto_esperado` ([ContratoRpc.exigidosPorLaApp]) y cuyos `AL001`,
  /// `AL010` y `FN001` se reintentan con su propio plazo. Siempre incluye
  /// [rpcsDeTransferencias] (proponer una transferencia entre personas).
  final Map<String, ContratoRpc> rpcs;

  /// Recibe lo que respondió una función de [funciones] (tipo y respuesta).
  final void Function(String tipo, Object? respuesta)? alResponderFuncion;

  /// Tipos que **suben por upsert** (`INSERT … ON CONFLICT (llave) DO UPDATE`,
  /// último gana): tipo → destino. Son los de tablas **editables**, como las de
  /// «Mi gimnasio» ([destinosUpsertGimnasio]). La fila lleva su propia llave
  /// (`id` o llave natural); el reenvío con el mismo contenido no duplica y con
  /// otro contenido gana el `modificado_en` más reciente.
  final Map<String, DestinoUpsert> upserts;

  /// Tipos que **borran** una fila por `id`: tipo → tabla. Idempotentes (borrar
  /// lo que ya no está no es un error).
  final Map<String, String> borrados;

  /// Tipos que fijan una **bandera del hogar** (una fila por `hogar_id`, sin
  /// `id`): tipo → tabla, p. ej. `{'hogar.conexion_papa': 'hogar_conexion_papa'}`.
  /// La carga es `{hogar_id, conectado}`. Se fija con «actualizar y, si no
  /// existe, crear» (ver [_fijarBandera]); es idempotente.
  final Map<String, String> banderas;

  /// Nivel de subida por tabla (ver [nivelesDeSubidaFinanzas] y
  /// [nivelesDeSubidaGimnasio]).
  final Map<String, int> niveles;

  /// Columnas que pone el servidor, por tabla: no se mandan.
  final Map<String, Set<String>> columnasDelServidor;

  @override
  int nivelDeSubida(String tipo) {
    final rpc = rpcs[tipo];
    if (rpc != null) return rpc.nivel;
    final destino = upserts[tipo];
    if (destino != null) return niveles[destino.tabla] ?? 0;
    final borra = borrados[tipo];
    if (borra != null) {
      return niveles[claveDeBorrado(borra)] ?? niveles[borra] ?? 0;
    }
    final cambia = actualizaciones[tipo];
    if (cambia != null) {
      return niveles[claveDeActualizacion(cambia)] ?? niveles[cambia] ?? 0;
    }
    final bandera = banderas[tipo];
    if (bandera != null) return niveles[bandera] ?? 0;
    final tabla = tablas[tipo];
    return tabla == null ? 0 : (niveles[tabla] ?? 0);
  }

  @override
  Future<ResultadoEnvio> enviar(PeticionEnvio peticion) async {
    final cliente = _cliente();
    if (cliente.auth.currentSession == null) return ResultadoEnvio.sinSesion;
    final rpc = rpcs[peticion.tipo];
    if (rpc != null) return _llamarRpc(cliente, rpc, peticion);
    final funcion = funciones[peticion.tipo];
    if (funcion != null) return _llamarFuncion(cliente, funcion, peticion);
    final cambia = actualizaciones[peticion.tipo];
    final upsert = upserts[peticion.tipo];
    final borra = borrados[peticion.tipo];
    final bandera = banderas[peticion.tipo];
    final tabla =
        upsert?.tabla ?? borra ?? cambia ?? bandera ?? tablas[peticion.tipo];
    if (tabla == null) {
      throw RechazoEnvio(
        'La app no sabe a dónde subir "${peticion.tipo}" (falta su tabla).',
      );
    }
    // D14: el dinero (y lo personal) nunca sale con el origen "tablet de la
    // casa" (solo el nombre, sin PIN); `encolar` ya lo impide, y esto cubre un
    // registro viejo o un tipo mal declarado.
    if (peticion.origen == OrigenRegistro.tabletCasa &&
        (tabla.startsWith('fin_') || esTipoPersonal(peticion.tipo))) {
      throw const RechazoEnvio(
        'Lo personal pide nombre y PIN: no se sube desde la tablet de la casa '
        'solo con el nombre (D14).',
      );
    }
    // La bandera del hogar es del dueño: nunca sale con el origen «tablet de la
    // casa» (solo el nombre, sin PIN).
    if (bandera != null && peticion.origen == OrigenRegistro.tabletCasa) {
      throw const RechazoEnvio(
        'La conexión de Papá la cambia el dueño con su sesión: no se sube desde '
        'la tablet de la casa solo con el nombre (D14).',
      );
    }
    try {
      if (bandera != null) {
        await _fijarBandera(cliente, bandera, peticion);
      } else if (upsert != null) {
        await _upsertar(cliente, upsert, peticion);
      } else if (borra != null) {
        await _borrar(cliente, borra, peticion);
      } else if (cambia != null) {
        await _actualizar(cliente, tabla, peticion);
      } else {
        await _insertar(cliente, tabla, peticion);
      }
      return ResultadoEnvio.enviado;
    } on PostgrestException catch (error) {
      if (error.code == '23503') {
        throw FaltaDependenciaEnvio(_motivoDeDependencia(error));
      }
      if (error.code == codigoLimiteTarjetaExcedido) {
        // D36: no es un rechazo permanente; un abono encolado después (de este
        // u otro dispositivo) pudo subir el disponible. Se reintenta y, a las
        // ~24 horas (límite propio, sin afectar el de 23503), queda en "Por
        // revisar" con un motivo ya redactado.
        throw const FaltaDependenciaEnvio(
          motivoLimiteTarjetaExcedido,
          motivoLegible: true,
          plazoMaximo: plazoLimiteTarjetaExcedido,
        );
      }
      final resultado = clasificarErrorPostgrest(error.code);
      if (resultado == ResultadoEnvio.rechazado) {
        throw RechazoEnvio(motivoDeRechazo(error, tabla: tabla));
      }
      return resultado;
    } on FaltaDependenciaEnvio {
      rethrow;
    } on RechazoEnvio {
      rethrow;
    } catch (error) {
      // Sin red: la cola reintenta con espera creciente. Cualquier otro error
      // (no es de red) requiere atención.
      if (esErrorDeRed(error)) rethrow;
      throw RechazoEnvio('Error al subir: $error');
    }
  }

  /// Llama a una función del servidor (`rpc`) con la carga como parámetros.
  /// Los datos de Hábitos jamás se tratan como filas del libro, y nada de la
  /// carga se escribe en los mensajes de error.
  Future<ResultadoEnvio> _llamarFuncion(
    SupabaseClient cliente,
    String funcion,
    PeticionEnvio peticion,
  ) async {
    if (peticion.origen == OrigenRegistro.tabletCasa) {
      throw const RechazoEnvio(
        'Lo personal pide nombre y PIN: no se sube desde la tablet de la casa '
        'solo con el nombre (D14).',
      );
    }
    // Las molestias (salud_local) y las rutas y el contacto (ubicacion_local)
    // nunca salen del equipo, ni cifrados (PG-03, D-B).
    if (cargaLlevaSobreSoloLocal(peticion.carga)) {
      throw const RechazoEnvio(
        'Hay datos que solo viven en este equipo y no se suben.',
      );
    }
    try {
      final respuesta = await cliente.rpc(funcion, params: peticion.carga);
      alResponderFuncion?.call(peticion.tipo, respuesta);
      return ResultadoEnvio.enviado;
    } on PostgrestException catch (error) {
      final resultado = clasificarErrorPostgrest(error.code);
      if (resultado == ResultadoEnvio.rechazado) {
        throw RechazoEnvio(
          'El servidor no aceptó el lote (${error.code ?? 'sin código'}).',
        );
      }
      return resultado;
    } catch (error) {
      if (esErrorDeRed(error)) rethrow;
      throw const RechazoEnvio('No se pudo subir el lote.');
    }
  }

  /// Llama a la función del [contrato] con la carga como parámetros (presupuesto
  /// de comida simple). Es dinero: nunca sale con el origen «tablet de la casa»
  /// (D14), la carga solo lleva los parámetros del contrato y **nada de ella ni
  /// del texto del servidor** se escribe en un mensaje de error (D3, D6).
  ///
  /// Todo éxito de la función (incluido `ya_estaba`) es un envío. Los errores
  /// del servidor se traducen ([traducirErrorDePresupuesto]): `P0002` falta algo
  /// que quizá aún no sube y se reintenta como dependencia; lo demás permanente
  /// pasa a «Por revisar» con un motivo redactado.
  Future<ResultadoEnvio> _llamarRpc(
    SupabaseClient cliente,
    ContratoRpc contrato,
    PeticionEnvio peticion,
  ) async {
    if (peticion.origen == OrigenRegistro.tabletCasa) {
      throw const RechazoEnvio(
        'El presupuesto de comida pide nombre y PIN: no se sube desde la '
        'tablet de la casa solo con el nombre (D14).',
      );
    }
    final permitidos = contrato.permitidos;
    final sobran = [
      for (final clave in peticion.carga.keys)
        if (!permitidos.contains(clave)) clave,
    ];
    final faltan = [
      for (final clave in [
        ...contrato.obligatorios.keys,
        ...contrato.exigidosPorLaApp,
      ])
        if (contrato.nulosPermitidos.contains(clave)
            ? !peticion.carga.containsKey(clave)
            : peticion.carga[clave] == null)
          clave,
    ];
    if (sobran.isNotEmpty || faltan.isNotEmpty) {
      // Solo los nombres de los parámetros, nunca sus valores.
      throw RechazoEnvio(
        'Error de la app: este cambio del presupuesto no trae los parámetros '
        'que el servidor espera (${[...faltan, ...sobran].join(', ')}). Avisa a '
        'soporte.',
      );
    }
    final esTransferencia = contrato.funcion == funcionProponerTransferencia;
    if (esTransferencia) {
      // El `p_id` es el id del registro: así cada reintento manda el MISMO id.
      if (peticion.carga['p_id'] != peticion.id) {
        throw const RechazoEnvio(
          'Error de la app: la propuesta de transferencia no trae su '
          'identificador. Avisa a soporte.',
        );
      }
      if (_reloj().difference(peticion.creadoEn) > plazoPropuestaTransferencia) {
        throw const RechazoEnvio(motivoTransferenciaExpirada);
      }
    }
    try {
      await cliente.rpc(contrato.funcion, params: peticion.carga);
      return ResultadoEnvio.enviado;
    } on PostgrestException catch (error) {
      bool esPasajera(String? codigo) =>
          clasificarErrorPostgrest(codigo) == ResultadoEnvio.reintentar &&
          codigo != '23503';
      final traduccion = esTransferencia
          ? traducirErrorDeTransferencia(
              codigo: error.code,
              clasificarReintento: esPasajera,
            )
          : traducirErrorDePresupuesto(
              funcion: contrato.funcion,
              codigo: error.code,
              mensaje: error.message,
              clasificarReintento: esPasajera,
            );
      switch (traduccion.destino) {
        case DestinoDeError.reintentar:
          return ResultadoEnvio.reintentar;
        case DestinoDeError.dependencia:
          throw FaltaDependenciaEnvio(
            traduccion.motivo!,
            motivoLegible: true,
            plazoMaximo: traduccion.plazo ?? plazoProductoAusente,
          );
        case DestinoDeError.rechazo:
          throw RechazoEnvio(traduccion.motivo!);
      }
    } on RechazoEnvio {
      rethrow;
    } catch (error) {
      if (esErrorDeRed(error)) rethrow;
      throw RechazoEnvio(
        esTransferencia
            ? motivoTransferenciaNoAceptada
            : 'No se pudo subir este cambio del presupuesto de comida. Revísalo '
                  'o descártalo.',
      );
    }
  }

  /// `INSERT … ON CONFLICT (llave) DO NOTHING`, sin las columnas del servidor.
  ///
  /// Si la carga trae [claveFilasAntes] o [claveFilasDespues] (un MSI con su
  /// cuenta pasivo, su deuda y la apertura de su cuenta), es un **alta con
  /// dependencias** y sube entera con una sola llamada a [funcionCrearMsi]
  /// ([_crearMsi]): el servidor la crea en una transacción y, si la rechaza
  /// (`FN001`), no deja nada.
  Future<void> _insertar(
    SupabaseClient cliente,
    String tabla,
    PeticionEnvio peticion,
  ) async {
    final antes = _pasos(peticion.carga[claveFilasAntes]);
    final despues = _pasos(peticion.carga[claveFilasDespues]);
    final cuerpo = {
      for (final MapEntry(:key, :value) in peticion.carga.entries)
        if (key != claveFilasAntes && key != claveFilasDespues) key: value,
    };
    final fila = {
      ...sinColumnasDelServidor(tabla, cuerpo, columnas: columnasDelServidor),
      'id': peticion.id,
    };
    _conValoresPorOmision(tabla, fila, peticion);
    if (antes.isEmpty && despues.isEmpty) {
      await _insertarFila(cliente, tabla, fila);
      return;
    }
    if (tabla != 'fin_msi') {
      throw RechazoEnvio('La tabla $tabla no admite filas de dependencia.');
    }
    await _crearMsi(cliente, fila, antes, despues, peticion);
  }

  /// Crea una compra a meses con UNA llamada a [funcionCrearMsi]: la cuenta
  /// pasivo y la deuda (de [antes]), la ficha ([ficha]) y, si hay, la apertura
  /// (de [despues]), con las mismas columnas que se mandarían a cada tabla. El
  /// servidor lo hace todo o nada. `ya_estaba = true` (un reenvío tras una
  /// respuesta perdida) es un éxito. `FN001` y `23503` salen tal cual para que
  /// [enviar] los reintente como dependencia; `42501`, `22023`, `23505`,
  /// `23514` y `55000` se rechazan con un motivo en español, sin códigos.
  Future<void> _crearMsi(
    SupabaseClient cliente,
    Map<String, Object?> ficha,
    List<({String tabla, Map<String, Object?> fila})> antes,
    List<({String tabla, Map<String, Object?> fila})> despues,
    PeticionEnvio peticion,
  ) async {
    Map<String, Object?>? unica(
      List<({String tabla, Map<String, Object?> fila})> pasos,
      String tabla,
    ) {
      final de = [
        for (final p in pasos)
          if (p.tabla == tabla) p.fila,
      ];
      return de.length == 1 ? de.single : null;
    }

    final cuenta = unica(antes, 'fin_cuentas');
    final deuda = unica(antes, 'fin_deudas');
    final apertura = unica(despues, 'fin_movimientos');
    final sobra = antes.length != 2 ||
        despues.length > 1 ||
        despues.any((p) => p.tabla != 'fin_movimientos') ||
        (despues.isNotEmpty && apertura == null);
    if (cuenta == null || deuda == null || sobra) {
      throw const RechazoEnvio(
        'La compra a meses no trae su cuenta y su deuda (o trae piezas de '
        'más).',
      );
    }
    Map<String, Object?> lista(String tabla, Map<String, Object?> fila) {
      final limpia = sinColumnasDelServidor(
        tabla,
        fila,
        columnas: columnasDelServidor,
      );
      _conValoresPorOmision(tabla, limpia, peticion);
      return limpia;
    }

    try {
      await cliente.rpc(
        funcionCrearMsi,
        params: {
          parametroMsiCuenta: lista('fin_cuentas', cuenta),
          parametroMsiDeuda: lista('fin_deudas', deuda),
          parametroMsiFicha: ficha,
          if (apertura != null)
            parametroMsiApertura: lista('fin_movimientos', apertura),
        },
      );
    } on PostgrestException catch (error) {
      final motivo = switch (error.code) {
        '42501' => motivoMsiSinPermiso,
        '22023' => motivoMsiNoAceptada,
        '23505' => motivoMsiOtroContenido,
        '23514' => motivoMsiReglaDeLaTabla,
        '55000' => motivoMsiEstado,
        _ => null,
      };
      if (motivo != null) throw RechazoEnvio(motivo);
      rethrow;
    }
  }

  /// Si faltara, el servidor pondría la hora de cada intento y un reenvío
  /// tras una respuesta perdida sería "otro contenido" (23505). La hora en
  /// que se registró es la del dispositivo y no cambia entre reintentos.
  void _conValoresPorOmision(
    String tabla,
    Map<String, Object?> fila,
    PeticionEnvio peticion,
  ) {
    for (final MapEntry(:key, :value)
        in (_valoresPorOmision[tabla] ?? const {}).entries) {
      fila[key] ??= value(peticion);
    }
  }

  Future<void> _insertarFila(
    SupabaseClient cliente,
    String tabla,
    Map<String, Object?> fila,
  ) => cliente
      .from(tabla)
      .upsert(
        fila,
        onConflict: onConflictDeInsercion(tabla),
        ignoreDuplicates: true,
      );

  /// Lee [claveFilasAntes] / [claveFilasDespues]. Una forma o una tabla que no
  /// se espera no se manda: [RechazoEnvio].
  static List<({String tabla, Map<String, Object?> fila})> _pasos(
    Object? crudo,
  ) {
    if (crudo == null) return const [];
    if (crudo is! List) {
      throw const RechazoEnvio('Las filas de dependencia no tienen la forma esperada.');
    }
    final pasos = <({String tabla, Map<String, Object?> fila})>[];
    for (final p in crudo) {
      final tabla = p is Map ? p['tabla'] : null;
      final fila = p is Map ? p['fila'] : null;
      if (tabla is! String || fila is! Map || fila['id'] is! String) {
        throw const RechazoEnvio(
          'Una fila de dependencia no trae su tabla o su id.',
        );
      }
      if (!tablasEnAltaConDependencias.contains(tabla)) {
        throw RechazoEnvio('La tabla $tabla no admite filas de dependencia.');
      }
      pasos.add((tabla: tabla, fila: fila.cast<String, Object?>()));
    }
    return pasos;
  }

  /// `on_conflict` del «insertar y no pisar» de [tabla]: `persona_id,id` en
  /// las tablas de Hábitos que ya tienen esa llave primaria
  /// ([onConflictDeHabitos], p. ej. `hab_objetivos`) y `id` en las demás (el
  /// libro de Finanzas).
  static String onConflictDeInsercion(String tabla) =>
      onConflictDeHabitos[tabla] ?? 'id';

  /// Fija una bandera del hogar (`hogar_conexion_papa`): primero `UPDATE
  /// conectado WHERE hogar_id = …`; si la fila no existe, `INSERT … ON CONFLICT
  /// DO NOTHING` y, por si otro equipo la creó en ese instante con otro valor,
  /// se vuelve a actualizar. No usa el `upsert` de PostgREST porque este
  /// también cambiaría `hogar_id`, que solo tiene permiso de INSERT. Solo manda
  /// las columnas con permiso ([columnasQueSeMandanBanderas]); lo que pone el
  /// servidor (`cambiado_por`, `cambiado_en`) nunca va. Idempotente: un reenvío
  /// con el mismo valor no cambia nada.
  Future<void> _fijarBandera(
    SupabaseClient cliente,
    String tabla,
    PeticionEnvio peticion,
  ) async {
    final hogar = peticion.carga['hogar_id'];
    final valor = peticion.carga[columnaDeLaBandera];
    if (hogar is! String || valor is! bool) {
      throw const RechazoEnvio(
        'La bandera del hogar no trae el hogar o su valor.',
      );
    }
    Future<List<Map<String, dynamic>>> actualizar() => cliente
        .from(tabla)
        .update({columnaDeLaBandera: valor})
        .eq('hogar_id', hogar)
        .select('hogar_id');
    if ((await actualizar()).isNotEmpty) return;
    await cliente
        .from(tabla)
        .upsert(
          {'hogar_id': hogar, columnaDeLaBandera: valor},
          onConflict: 'hogar_id',
          ignoreDuplicates: true,
        );
    await actualizar();
  }

  /// `INSERT … ON CONFLICT (llave) DO UPDATE`, sin las columnas del servidor.
  /// La fila lleva **su** llave ([DestinoUpsert.llevaId]: el `id` v4 o v5 de la
  /// carga, no el de la petición de la cola, que cambia en cada edición). El
  /// servidor aplica el último cambio gana por `modificado_en`: un reenvío o un
  /// cambio más viejo no pisa lo nuevo y no es un error.
  Future<void> _upsertar(
    SupabaseClient cliente,
    DestinoUpsert destino,
    PeticionEnvio peticion,
  ) async {
    final fila = sinColumnasDelServidor(
      destino.tabla,
      peticion.carga,
      columnas: columnasDelServidor,
    );
    if (destino.llevaId && fila['id'] is! String) {
      throw const RechazoEnvio('La fila no trae su identificador (id).');
    }
    if (destino.tabla == tablaSalidaCompartida) {
      _exigirSoloLoCompartible(fila);
    }
    // Si faltara, el servidor tomaría la hora de cada intento; la del
    // dispositivo no cambia entre reintentos (último gana, CA-G-32).
    fila['modificado_en'] ??= _registradoEn(peticion);
    await cliente
        .from(destino.tabla)
        .upsert(fila, onConflict: destino.onConflict);
  }

  /// La salida compartida lleva **solo** `fecha`, `inicio`,
  /// `duracion_prevista_min` y `modificado_en`: una clave de más (de ruta, lugar,
  /// distancia, bicicleta o contacto, o de las que pone el servidor) no sube
  /// nunca. El mensaje nombra la clave, no su valor.
  static void _exigirSoloLoCompartible(Map<String, Object?> fila) {
    final permitidas = columnasQueSeMandanPareja[tablaSalidaCompartida]!;
    for (final clave in fila.keys) {
      if (claveProhibidaEnSalidaCompartida(clave)) {
        throw RechazoEnvio(
          'La salida compartida nunca lleva datos de ruta, lugar, distancia, '
          'bicicleta ni contacto ($clave).',
        );
      }
      if (!permitidas.contains(clave)) {
        throw RechazoEnvio(
          'La salida compartida solo lleva el día, la hora y la duración '
          'prevista ($clave no).',
        );
      }
    }
  }

  /// `DELETE` de lo que la persona compartió con su pareja
  /// ([tablaSalidaCompartida]): **siempre con filtro** (`fecha=eq.<día>` o
  /// `persona_id=eq.<persona>`); PostgREST con `safeupdate` niega un `DELETE`
  /// sin condición. La política de la tabla solo deja borrar lo propio.
  /// Idempotente.
  Future<void> _borrarCompartida(
    SupabaseClient cliente,
    PeticionEnvio peticion,
  ) async {
    final fecha = peticion.carga['fecha'];
    if (fecha is String) {
      await cliente.from(tablaSalidaCompartida).delete().eq('fecha', fecha);
      return;
    }
    final persona = peticion.personaId;
    if (peticion.carga['todas'] == true && persona != null) {
      await cliente
          .from(tablaSalidaCompartida)
          .delete()
          .eq('persona_id', persona);
      return;
    }
    throw const RechazoEnvio(
      'El borrado de lo compartido no dice qué día (o todo) ni de quién.',
    );
  }

  /// `DELETE FROM tabla WHERE id = …` (el `id` de la carga). Idempotente.
  Future<void> _borrar(
    SupabaseClient cliente,
    String tabla,
    PeticionEnvio peticion,
  ) async {
    if (tabla == tablaSalidaCompartida) {
      return _borrarCompartida(cliente, peticion);
    }
    final id = peticion.carga['id'];
    if (id is! String) {
      throw const RechazoEnvio('El borrado no dice qué fila borrar (id).');
    }
    await cliente.from(tabla).delete().eq('id', id);
  }

  /// `UPDATE tabla SET <cambios> WHERE id = … AND <alguna columna distinta>`.
  /// El filtro hace idempotente el reenvío: el servidor no deja "cerrar" una
  /// semana ya cerrada (55000), y tras una respuesta perdida eso no es un
  /// error. Con 0 filas se distingue "ya estaba así" de "la fila no existe".
  Future<void> _actualizar(
    SupabaseClient cliente,
    String tabla,
    PeticionEnvio peticion,
  ) async {
    final cambios = sinColumnasDelServidor(
      tabla,
      peticion.carga,
      columnas: columnasDelServidor,
    )..remove('id');
    if (cambios.isEmpty) {
      throw const RechazoEnvio('El cambio no dice qué columnas actualizar.');
    }
    final distintos = [
      for (final MapEntry(:key, :value) in cambios.entries)
        value == null ? '$key.not.is.null' : '$key.neq.${_literal(value)}',
    ].join(',');
    final cambiadas = await cliente
        .from(tabla)
        .update(cambios)
        .eq('id', peticion.id)
        .or(distintos)
        .select('id');
    if (cambiadas.isNotEmpty) return;

    var yaEstaAsi = cliente.from(tabla).select('id').eq('id', peticion.id);
    for (final MapEntry(:key, :value) in cambios.entries) {
      yaEstaAsi = value == null
          ? yaEstaAsi.isFilter(key, null)
          : yaEstaAsi.eq(key, value);
    }
    if ((await yaEstaAsi).isEmpty) {
      throw FaltaDependenciaEnvio(
        'La fila ${peticion.id} de $tabla aún no existe en el servidor '
        '(¿falta que suba?).',
      );
    }
  }

  /// Valor de un filtro de PostgREST (`columna.neq.valor`): entre comillas si
  /// lleva caracteres que separan.
  static String _literal(Object valor) {
    final texto = '$valor';
    if (!RegExp(r'[,()":\\]').hasMatch(texto)) return texto;
    final escapado = texto.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
    return '"$escapado"';
  }

  static Object? _registradoEn(PeticionEnvio peticion) =>
      peticion.creadoEn.toUtc().toIso8601String();

  /// Columnas con valor del dispositivo si la carga no las trae.
  static const Map<String, Map<String, Object? Function(PeticionEnvio)>>
  _valoresPorOmision = {
    'fin_movimientos': {'registrado_en': _registradoEn},
  };

  /// Por qué el servidor no aceptó un registro (queda en "requiere atención").
  ///
  /// Con [tabla] da el motivo propio de la tabla: en la salida compartida,
  /// 55000 es «Activa el modo pareja» ([motivoFaltaModoPareja]) y 42P10 es un
  /// error de la app (la llave del conflicto), no del servidor.
  static String motivoDeRechazo(PostgrestException error, {String? tabla}) {
    if (tabla == tablaSalidaCompartida) {
      switch (error.code) {
        case '55000':
          return motivoFaltaModoPareja;
        case '42P10':
          return 'Error de la app: la llave del conflicto de lo compartido no '
              'existe en el servidor (42P10). Avisa a soporte.';
        case '42703':
          return 'Error de la app: mandó una columna que no existe en lo '
              'compartido (42703). Avisa a soporte.';
      }
    }
    return _motivoGeneral(error);
  }

  static String _motivoGeneral(PostgrestException error) =>
      switch (error.code) {
        '42501' => 'Sin permiso para guardarlo (42501).',
        '23505' =>
          'Ya existe un registro con ese identificador y otro contenido '
              '(duplicado, 23505): ${error.message}',
        '23514' =>
          'Los datos no cumplen una regla de la tabla (23514): '
              '${error.message}',
        '22023' =>
          'El servidor no acepta esa combinación (22023): ${error.message}',
        '55000' => 'El estado actual no lo permite (55000): ${error.message}',
        final codigo =>
          'El servidor no lo aceptó (${codigo ?? 'sin código'}): '
              '${error.message}',
      };

  static String _motivoDeDependencia(PostgrestException error) =>
      'Falta algo de lo que depende (23503); se reintenta: ${error.message}';
}

/// Decide si un error de PostgREST se reintenta o se rechaza (requiere
/// atención). Solo se reintenta lo pasajero.
///
/// El contrato del servidor: **23503** (falta algo de lo que depende) se
/// reintenta; **23505** (mismo id con otro contenido: un duplicado real),
/// **23514** (regla de la tabla), **22023** (regla de negocio), **55000**
/// (estado) y **42501** (sin permiso) son permanentes. Ninguno de estos
/// últimos es de las clases que se reintentan (08, 40001, 40P01, 53, 57).
ResultadoEnvio clasificarErrorPostgrest(String? codigo) {
  if (codigo == null) return ResultadoEnvio.reintentar;
  // Llave foránea: quizá el registro del que depende aún no sube.
  if (codigo == '23503') return ResultadoEnvio.reintentar;
  // Token vencido o inválido (PGRST301 a 303): se renueva y se reintenta.
  if (codigo.startsWith('PGRST3')) return ResultadoEnvio.reintentar;
  // Sin conexión con la base (PGRST000 a 003), servidor ocupado o caído.
  if (codigo.startsWith('PGRST0')) return ResultadoEnvio.reintentar;
  // Estado HTTP sin cuerpo de PostgREST (3 cifras; los de PostgreSQL son 5).
  final http = codigo.length == 3 ? int.tryParse(codigo) : null;
  if (http != null && (http >= 500 || http == 408 || http == 429)) {
    return ResultadoEnvio.reintentar;
  }
  // PostgreSQL: conexión (08…), conflicto de serialización o bloqueo
  // (40001, 40P01), recursos (53…) o intervención del operador (57…: tiempo
  // agotado, servidor arrancando o apagándose).
  if (codigo.startsWith('08') ||
      codigo == '40001' ||
      codigo == '40P01' ||
      codigo.startsWith('53') ||
      codigo.startsWith('57')) {
    return ResultadoEnvio.reintentar;
  }
  // Integridad (23505, 23514…), datos inválidos (22…), estado (55000), sin
  // permiso por RLS o columna (42501), columna o tabla desconocida (42…,
  // PGRST2…) y demás: requiere atención.
  return ResultadoEnvio.rechazado;
}
