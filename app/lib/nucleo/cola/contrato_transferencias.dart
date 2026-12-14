/// Lo que la cola sabe de **proponer una transferencia entre personas** sin
/// señal (decisión del dueño, 11/dic/2026; migración `20261179`, función
/// `public.fin_proponer_transferencia`):
///
/// - **Tipo de la cola** [TipoColaTransferencias.proponer]
///   (`finanzas.transferencia.proponer`). Es dinero: es un tipo **personal**
///   ([esTipoPersonal], prefijo `finanzas.`), así que nunca se registra desde la
///   tablet de la casa solo con el nombre (D14).
/// - **Idempotencia:** el servidor es idempotente por `p_id`. El cliente genera
///   el UUID **al encolar** y es también el id del registro de la cola, de modo
///   que un doble toque (`encolar` ignora un id repetido) y cada reintento
///   mandan el **mismo** `p_id`. `p_fecha` se manda **siempre**, fijada al
///   encolar: si se omitiera, valdría la fecha del servidor y un reenvío al día
///   siguiente sería «otro contenido» (23505).
/// - **Errores:** red o 5xx se reintentan con el mismo `p_id` (espera creciente
///   de la cola). `23505`, `42501` y `22023` son un rechazo definitivo: no se
///   reintenta, el registro sale de los pendientes y la persona ve un motivo en
///   español, sin códigos, cifras ni el texto del servidor
///   ([traducirErrorDeTransferencia]).
/// - **Expiración:** una propuesta que lleva más de [plazoPropuestaTransferencia]
///   sin poder enviarse ya no se manda: pasa a «Por revisar» con
///   [motivoTransferenciaExpirada] (la otra persona no debe confirmar algo que se
///   pidió hace una semana).
/// - **D3 y D6:** ningún monto ni frase entra a un registro ni a un error. Este
///   archivo no importa nada de voz ni de asistente. La frase dictada **nunca**
///   llega aquí: solo el dato ya confirmado (ruta, cuenta, monto, fecha).
///
/// La prueba `test/nucleo/cola/contrato_transferencias_test.dart` lee la
/// migración y falla si un nombre de función o de parámetro deja de coincidir.
library;

import 'contrato_alimentacion.dart'
    show ContratoRpc, DestinoDeError, TraduccionDeError;

/// Tipos de la cola de las transferencias entre personas.
abstract final class TipoColaTransferencias {
  static const proponer = 'finanzas.transferencia.proponer';
}

/// Función del servidor que propone la transferencia.
const String funcionProponerTransferencia = 'fin_proponer_transferencia';

/// Nivel de subida: después de las cuentas (nivel 2 de
/// `nivelesDeSubidaFinanzas`) y de las subcuentas de la casa (nivel 3).
const int nivelProponerTransferencia = 3;

/// Cuánto se intenta enviar una propuesta antes de darla por vencida.
const Duration plazoPropuestaTransferencia = Duration(days: 7);

/// Parámetros exactos de la función (nombre → tipo SQL).
const Map<String, ContratoRpc> rpcsDeTransferencias = {
  TipoColaTransferencias.proponer: ContratoRpc(
    funcion: funcionProponerTransferencia,
    // `p_destino_persona` no tiene valor por omisión: va SIEMPRE en la carga,
    // en `null` si es a la casa.
    obligatorios: {
      'p_id': 'uuid',
      'p_cuenta_origen': 'uuid',
      'p_destino_persona': 'uuid',
      'p_monto_centavos': 'bigint',
    },
    nulosPermitidos: {'p_destino_persona'},
    // `p_subcuenta` es obligatoria a la casa y nula a una persona (lo valida el
    // servidor y la app antes de encolar). `p_fecha` tiene valor por omisión
    // en el servidor, pero la app la manda SIEMPRE.
    opcionales: {'p_fecha': 'date', 'p_nota': 'text', 'p_subcuenta': 'uuid'},
    exigidosPorLaApp: {'p_fecha'},
    nivel: nivelProponerTransferencia,
  ),
};

/// Motivos (en español, sin códigos, cifras ni el texto del servidor).
const motivoTransferenciaSinPermiso =
    'No se pudo enviar la propuesta: esa cuenta no es tuya o tu cuenta no '
    'propone transferencias. Revísalo o descártalo.';
const motivoTransferenciaNoAceptada =
    'El servidor no aceptó la propuesta de transferencia (la ruta, la cuenta, '
    'la subcuenta o el monto ya no valen). Revísala y vuelve a proponerla.';
const motivoTransferenciaIdEnUso =
    'Ya existe otra propuesta con ese identificador y otro contenido. '
    'Descarta esta y vuelve a proponerla.';
const motivoTransferenciaVersiones =
    'Esta versión de la app y el servidor no coinciden para proponer '
    'transferencias. Actualiza la app y vuelve a intentarlo.';
const motivoTransferenciaExpirada =
    'La propuesta de transferencia se quedó sin enviar por más de una semana. '
    'No se mandó: vuelve a proponerla si todavía hace falta.';

/// Aviso fijo de la tarjeta de voz cuando la propuesta queda en la cola. Texto
/// fijo: sin cifras (ni en notificaciones ni en registros).
const avisoTransferenciaSeEnviaConSenal = 'Se enviará cuando haya señal';

/// Traduce un error del servidor de [funcionProponerTransferencia] a lo que
/// debe hacer la cola. [clasificarReintento] dice si [codigo] es una falla
/// pasajera (red, servidor ocupado, token vencido: la misma clasificación de la
/// cola). Un código desconocido **no** se reintenta para siempre: pasa a «Por
/// revisar» con un motivo general.
TraduccionDeError traducirErrorDeTransferencia({
  required String? codigo,
  required bool Function(String? codigo) clasificarReintento,
}) {
  if (codigo == null || clasificarReintento(codigo)) {
    return const TraduccionDeError(DestinoDeError.reintentar);
  }
  const rechazo = DestinoDeError.rechazo;
  return switch (codigo) {
    '42501' => const TraduccionDeError(rechazo, motivoTransferenciaSinPermiso),
    '23505' => const TraduccionDeError(rechazo, motivoTransferenciaIdEnUso),
    '22023' => const TraduccionDeError(rechazo, motivoTransferenciaNoAceptada),
    'PGRST202' ||
    'PGRST204' ||
    '42883' => const TraduccionDeError(rechazo, motivoTransferenciaVersiones),
    _ => const TraduccionDeError(rechazo, motivoTransferenciaNoAceptada),
  };
}
