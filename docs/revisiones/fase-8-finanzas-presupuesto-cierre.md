# Revisión de calidad · Finanzas › Presupuesto (etapa 7, cierre)

Alcance: etapas 1 a 6 (migraciones 20261180 a 20261185, dominio, app laptop y teléfono). Lectura crítica más pruebas. No se tocó código de producción.

## Resultados reales de lo corrido
- SQL `correr.sh 165..170`: 438 afirmaciones en verde (línea base).
- Flutter `presupuesto_seccion`, `presupuesto_prevision`, `presupuesto_telefono`, `prevision_en_plan` (sin `hallazgo`): 84 pruebas en verde (incluye 360 dp con letra 2.0 en los cuatro estilos, día y noche, en el teléfono).
- Pruebas nuevas, todas confirmadas rojas a propósito: `paquetes/finanzas_dominio/test/revision_cierre_presupuesto_test.dart` (H-A1, H-A2, H-A3; 4 pruebas de regresión en verde), `supabase/tests/hallazgos_fase8_presupuesto.sql` (S1, S2 ABIERTOS; se corre con `bash supabase/tests/correr.sh hallazgos_fase8_presupuesto.sql`), `app/test/revision_calidad/f8_presupuesto_cierre_test.dart` (H-R1).
- Nota: `paquetes/finanzas_dominio` no tiene `dart_test.yaml`; la etiqueta `hallazgo` sale como aviso. Pido al arquitecto declararla (no pude escribir ahí).

## Alto
**H-A1 · Pago vinculado fuera de la semana de su partida cuenta doble.** `seguimiento.dart` `gastoDeLaSemana` (líneas 359-396, 442-457): solo reconoce el pago si el sobre está en las partidas del plan de esa semana; `armarPlanDelLibro` (l. 154) solo trae sobres abiertos, y un sobre pagado sale del plan vivo. Escenario: predial vence el lunes 11/ene; se paga el martes 3/nov de la semana siguiente a la última partida guardada; el pago ($1,560.00) cae en `sinPartida` y se resta del remanente, aunque ya se apartó durante 12 semanas. Es el caso "pago en otra semana" que la etapa 5 declaró sin cubrir; es el caso común (pagar unos días antes o después). Prueba: `H-A1` (esperado `sinPartida == 0`, actual 156000). Corrección: al reconocer pagos de previsión, buscar el sobre por `pagoMovimientoId` en la semana del movimiento aunque el sobre ya no esté abierto, y tratar el pago como cubierto por lo apartado (saldo de semanas cerradas) con la diferencia como sobregasto.

**H-A3 / S1 · El sobrante del ciclo siguiente no cuenta la aportación de la semana del pago.** `20261183…rpc.sql` l. 310-313: `fin_prevision_apartado` suma solo semanas cerradas; la semana del pago sigue abierta. El dominio (`efectoDelPagoDeSobre`, `sobreSiguiente`) sí la cuenta, y `gastoParaElCierre` da por gastada esa aportación sin liberarla. Escenario: 143,000 en semanas cerradas, última aportación 13,000, se paga 150,000: sobran 6,000 y el servidor deja `apartado_inicial = 0`; esos 6,000 desaparecen de la cuenta (ni siguen apartados ni vuelven al remanente). Pasa en cada ciclo cuyo recibo sale menor que lo estimado. Pruebas: `H-A3` (dominio vs fórmula del servidor) y `P8-S1` (SQL, deja 0 en vez de 6,000). Corrección: el servidor suma también la partida `prevision` del sobre en la semana abierta del movimiento (o el dominio deja de contarla y libera lo no usado), y añadir la prueba de contrato de la spec 10.3, hoy ausente para este caso.

## Medio
**H-A2 (CORREGIDO, 18/dic/2026) · Semana activada antes de crear el sobre: el mes suma una aportación que nunca se apartó.** Corrección: `previsionDelMesConFotos` en `presupuesto_armar.dart`; prueba `app/test/modulos/finanzas/prevision_mes_fotos_test.dart` (sin etiqueta `hallazgo`). `presupuesto_armar.dart` l. 450-458: la proyección (`previsionPorSemana`) cubre la semana de hoy aunque su foto no trae partida `prevision`; solo se sustituye si la foto la trae. Escenario: semana activada el lunes; el martes se crea el predial; Mes muestra +$130.00 de reserva que la semana no tiene, y Hoy/Armar no. Prueba `H-A2` (proyección 13000 contra 0 esperado). Corrección: si la semana tiene foto, su aporte de previsión es el de la foto (0 si no hay partida).

**H-R1 (CORREGIDO, 18/dic/2026) · N llamadas en serie por cada recarga.** Corrección: migración `20261188` (`fin_prevision_apartados(p_libro)`, una llamada por libro) y repositorio de la app; la prueba de `f8_presupuesto_cierre_test.dart` ya no lleva `hallazgo`. La migración la aplica el dueño. `repositorio_prevision_supabase.dart` l. 107-120: una RPC `fin_prevision_apartado` por sobre abierto, en cada `cargar()`, y `cargar()` se repite tras cada escritura y cada recarga por Realtime. Con 40 sobres son 40 viajes en serie (medido con fuente simulada). Prueba `H-R1`. Corrección: función por lote (`fin_prevision_apartados(p_libro)`) o calcular el apartado en cliente con las partidas que la RLS ya deja leer.

**S2 · `fin_prevision_vincular_pago` no limita fecha ni monto.** `20261183` l. 284-301: con un gasto sin categoría, un gasto de 1 centavo del 2020 liquida un sobre de 2027, y abre el ciclo siguiente. Lo puede hacer quien solo escribe (decisión 12 del dueño). Prueba SQL `P8-S2`. Corrección: exigir fecha dentro de una ventana (por ejemplo, desde 60 días antes de la creación del sobre) y cuenta de gasto del gasto previsible.

**Datos viejos en pantalla.** `presupuesto_prevision.dart` l. 83-96 prefiere el apartado del servidor (cargado una vez) sobre el cálculo local; tras cerrar una semana en esta sesión puede mostrarse un "falta" desactualizado hasta la siguiente recarga. No lo pude demostrar sin servidor real; se anota para verificación.

## Bajo
- `fin_prevision_ajustar` con `solo_este` mueve la fecha pero el ciclo siguiente sigue anclado al `primer_vencimiento` (no cambia): mover el predial de fecha para siempre no es posible sin crear otro gasto. Documentar o añadir alcance.
- Bitácora sin cifras (bien), pero un UPDATE que solo cambia un monto no deja renglón (documentado en 20261181); hay un hueco de auditoría de configuración de dinero.
- `ajustarADiaHabil` lanza `StateError` con 31 días inhábiles seguidos (dominio) y el equivalente SQL itera sin tope; calendario irreal, pero un error crearía pantalla roja.
- Textos viejos: `herramientaAbrirPresupuestoFinanzas` ("el teléfono vuelve al inicio hasta la etapa 4") y la descripción en `operaciones.g.dart` ("solo existe en la laptop") ya no son ciertos tras la etapa 6.
- `sugerenciasDescartadasProvider` guarda en `SharedPreferences` con llave global, no por persona (dos personas en un mismo teléfono comparten descartes; solo ids, sin cifras).
- Teléfono: la tarjeta Hoy muestra los vencimientos de pagos grandes (nombre y monto) en solo lectura; es coherente con la spec 4.6, pero el pie dice que los pagos grandes "se hacen en la laptop". Edita el monto de Imprevistos sin confirmación (pendiente ya conocido).

## Lo que revisé y está bien
- RLS: leer = `fin_puede(leer)`, escribir solo por RPC `security definer` con `search_path = ''` y permiso comprobado antes de revelar; sin DELETE; mensajes de error sin cifras ni nombres. Avisos de catálogo cerrado, sin dígitos ni «$»; la migración 185 reescribe 4 funciones y la diferencia contra las versiones previas es solo lo nuevo (comparado línea a línea; sin regresiones).
- Cliente-servidor: nombres y orden de parámetros de las 6 RPC coinciden; `regla` y `prioridad` viajan en snake_case que el servidor acepta; origen `prevision` y tipo `reserva` coinciden con la restricción `fin_partidas_prevision_reserva`.
- Dinero a IA o voz: ninguna herramienta ni orden lee las proveedoras de previsión; la voz solo navega.
- Redondeo: el techo con recálculo semanal suma exactamente el objetivo (propiedad probada con 6 montos por 6 plazos, incluido 99,999,999,999). Cruce de mes suma exacto en 160 semanas, incluido el cambio de año. 29/feb y fin de mes anclados coinciden con el servidor (`primer + n meses`).

## No pude verificar
Emulador o aparato real, TalkBack, contraste medido (solo las pruebas existentes de tema), tiempo de reconstrucción de proveedores con muchos compromisos (solo medí las RPC), contra un Supabase real (solo el Postgres local de las pruebas), la medición de 48 dp más allá de lo que ya cubren las pruebas existentes, concurrencia real (no corrí `concurrencia_prevision.sh`).
