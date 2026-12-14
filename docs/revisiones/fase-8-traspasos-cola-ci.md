# Revisión de calidad — Fase 8: traspasos por voz, cola de propuestas y CI

Rama `claude/zen-pasteur-b0jblz`. Revisión adversarial posterior a
`fase-8-registro-voz-alimentacion-ci.md`. No se tocó código de producción; solo
se agregaron pruebas (las marcadas `hallazgo` fallan a propósito y el CI las
excluye con `--exclude-tags hallazgo`).

## Veredicto

No se encontraron fugas de dinero ni de datos clínicos hacia la IA o la voz de
salida, ni de frases dictadas hacia registros o notificaciones. La migración
`20261179`, el permiso en el servidor y la declaración de `RECORD_AUDIO` solo en
depuración aguantaron. Hay **3 hallazgos altos**, **8 medios** y **8 bajos**. Lo
más grave:

1. Decir «deshacer» **ejecuta** un contraasiento sin tocar nada (contradice la
   spec y la regla «la voz no confirma»; con escucha continua es peligroso).
2. Una propuesta de transferencia sin señal se rinde en **unas 12 horas**
   (20 intentos), no en los 7 días decididos, y la persona lee «Falló 20
   veces…» en «Por revisar».
3. Un error que no es de Finanzas llega a pantalla tal cual con «No se pudo:
   …» (texto técnico y datos del movimiento).

Nada de esto se verificó en un teléfono ni contra un Supabase real.

## Pruebas y mediciones corridas

| Qué | Comando | Resultado |
|---|---|---|
| Voz de dominio (controles) | `cd paquetes/finanzas_dominio && dart test test/voz/revision_traspasos_calidad_test.dart --exclude-tags hallazgo` | 4 pasan |
| Voz de dominio (hallazgos) | igual con `-t hallazgo` | 7 fallan a propósito |
| Tienda e invisibles | `cd paquetes/alimentacion_dominio && dart test test/revision_tienda_invisibles_t8_test.dart` (con y sin `-t hallazgo`) | 1 control pasa; 1 hallazgo falla |
| App (controles) | `cd app && flock /tmp/flutter.lock flutter test --exclude-tags hallazgo test/revision_calidad/t8_traspasos_cola_ci_test.dart` | 5 pasan |
| App (hallazgos) | igual con `-t hallazgo` | 8 fallan a propósito |
| Sonda de servidor | `app/test/revision_calidad/correr_sonda_t8.sh` | 3 controles pasan; U+2800 pasa la normalización (hallazgo), sale con 3 |
| Suite SQL | `supabase/tests/correr.sh 164_… 162_… 105_… 163_…` | todo pasa (276 afirmaciones) |
| Concurrencia | `supabase/tests/concurrencia_proponer_transferencia.sh` | todo pasa (escenarios A, B, C) |
| Análisis | `flutter analyze` sobre mis archivos de prueba | sin problemas |

Flutter local 3.47.9; el CI fija 3.47.7.

## Hallazgos ALTOS

### T-A4 · «deshacer» dicho ejecuta el contraasiento sin un toque
- `paquetes/finanzas_dominio/lib/src/voz/conversacion.dart:704-709` acepta
  «deshacer/deshaz» y devuelve `AccionDeTurno.deshacerLote`;
  `app/lib/modulos/finanzas/voz/estado/sesion_voz.dart:572` llama a `deshacer()`
  directamente.
- La spec fase-8-voz-total 3.5/3.6 dice que «guardar», «confirmar» y «deshacer»
  solo llevan el foco al botón; la regla del producto es que la voz no escribe en
  el libro.
- Escenario: escucha continua; se guarda un gasto; el televisor dice «deshaz eso»
  o la persona lo comenta en voz alta: se escribe un contraasiento (y el libro es
  solo-agregar, así que queda para siempre).
- Prueba: `app/test/revision_calidad/t8_traspasos_cola_ci_test.dart`, T-A4.
- Arreglo: `deshacer` debe pedir foco al botón «Deshacer» como «guardar».

### T-A1 · La propuesta sin señal se rinde en ~12 h, no en 7 días
- La cola cuenta como intento también los fallos de red; con espera creciente y
  tope de 30 min, 20 intentos son unas 12 h (medido: «a las 12 h», 20 intentos,
  motivo «Falló 20 veces: sin respuesta clara del servidor»).
  `app/lib/nucleo/cola/cola_sin_conexion.dart:~880-892`.
- `plazoPropuestaTransferencia` (7 días,
  `app/lib/nucleo/cola/contrato_transferencias.dart:48`) casi nunca se alcanza;
  la spec 7.7 y DECISIONES no coinciden sobre el plazo.
- Escenario: viaje de un fin de semana sin datos; el lunes la propuesta está en
  «Por revisar» y lleva un texto técnico.
- Arreglo: para este tipo, los fallos de red usan plazo por tiempo (como
  `FaltaDependenciaEnvio.plazoMaximo` de FN001) y no un tope de intentos.

### T-A3 · Error no previsto visible con texto técnico y datos
- `app/lib/modulos/finanzas/pantallas/comunes.dart:727`:
  `'No se pudo: $error'` para cualquier error que no sea `ErrorFinanzas`. Una
  excepción de Drift/SQLite o de red puede incluir SQL, parámetros (monto,
  cuenta) o rutas. `mensajeDeErrorGuardar` (sesion_voz.dart:1066) es código
  muerto y ya tenía el texto fijo correcto.
- Prueba: T-A3 (el aviso trae «monto=…», «cuenta=…», «Bad state»).
- Arreglo: texto fijo en español y detalle solo al registro técnico sin cifras.

## Hallazgos MEDIOS

- **T-M1 · «pasé», «mandé», «metí» secuestran gastos comunes.**
  `traspasos_voz.dart:204-215, 393-407`. «Pasé por el súper y gasté trescientos
  en leche» crea una transferencia entre cuentas; «mandé a arreglar la lavadora
  por mil quinientos» da `sinRutaEntrePersonas`; «metí gasolina por trescientos»
  arma un depósito completo. Pruebas: tres casos en
  `revision_traspasos_calidad_test.dart`. Arreglo: exigir un destino/origen
  reconocido, o dejar que el gasto gane cuando hay comercio o categoría.
- **T-M2 · «aporté mil a mi mamá / a Luis» se vuelve propuesta a la casa.** El
  destino no reconocido cae en `aCasa`. Debe preguntar o rechazar. Prueba en el
  mismo archivo.
- **T-B1 · «confirmar» no es comando** (`noEntendi`), aunque DECISIONES y la
  spec 7.7 lo prometen. La prueba existente de `pantalla_voz_traspasos_test.dart`
  pasa en vacío (espera que no se guarde, y no se guarda porque no entiende).
- **T-M5 · `enviarPropuesta` puede colgarse.** `transferencias.dart:583-614`:
  tras subir, `_estadoReal` lee toda `fin_transferencias` sin plazo
  (`FuenteTablasSupabase` no tiene timeout). La pantalla queda en «guardando» y
  `decir()` descarta las frases en silencio. Prueba T-M5. Arreglo: plazo de la
  lectura y, si vence, resultado «enviada, sin estado».
- **T-M4 · «Por revisar» muestra `finanzas.transferencia.proponer`.**
  `registros_atencion.dart:217`. Falta descripción con palabras; además
  «Reintentar» sobre una propuesta vencida nunca puede funcionar. Prueba T-M4.
- **T-M3 · Sin aviso de duplicado en propuestas.** `traspasos_voz.dart:142,
  1121`: dos propuestas idénticas quedan; una en cola es invisible para quien la
  hizo. Prueba en el archivo de dominio.
- **T-M6 · El CI no corre `dart test` de los paquetes ni la suite SQL.**
  `.github/workflows/construir.yml:30` solo corre `flutter test` en `app`; la
  voz, el límite de tarjeta y las migraciones viven fuera. Prueba T-M6.
- **T-M7 · La recepción tardía puede perderse al parar el micrófono (no
  verificado en dispositivo).** `sesion_voz.dart:491-493`: `detener()` no espera
  el resultado final y se cancela la suscripción enseguida; en
  `speech_to_text` 7.5.0 el final llega después de `stop()`. Se modeló desde el
  código del plugin; falta confirmarlo en el teléfono (prueba V0).

## Hallazgos BAJOS

- **T-B2 · «ya» = cancelar** y vacía todas las tarjetas (`conversacion.dart:692`).
  Palabra muy común al hablar.
- **A-B3 · Más invisibles pasan la normalización de comercio** (U+2800, U+061C,
  U+034F, U+180B-D, U+206A-F, U+FE00-0E, etiquetas U+E0000+, U+FFF9-B) en la
  migración `20261178` y en su espejo Dart. Confirmado en el servidor con U+2800.
  Pruebas: `revision_tienda_invisibles_t8_test.dart` y la sonda SQL.
- **T-B3 · Los secretos de Supabase están en el `env` del paso «Compilar
  Windows» en cualquier rama** (`construir.yml:221-`); solo el script comprueba
  la rama. Impacto bajo (la llave publicable es pública), pero el comentario dice
  «solo en main o en la rama del dueño». Mover la condición al `env`.
- `FraseFija.propuestaEnviada` sería falsa para una propuesta en cola (no hay
  `propuestaEnCola`); la salida hablada aún no está conectada.
- `ResultadoPropuesta.estado` se ignora en la interfaz.
- `_estadoReal` lee toda la tabla; con muchas propuestas es lento.
- El error de parámetros faltantes de la cola muestra nombres de parámetros.
- La spec dice que «guardar» también lleva el foco de TalkBack, pero no hay
  `SemanticsService.announce`.

## Controles que aguantaron

- Migración `20261179`: permiso antes de la búsqueda, bloqueo consultivo,
  concurrencia (escenarios A, B, C) sin duplicar.
- Migración `20261177`: inerte hoy (`fin_a_validar` ya rechaza), con segunda capa.
- `RECORD_AUDIO` solo en el manifiesto de depuración; el manifiesto del plugin
  está vacío; la compuerta es `kDebugMode`; `GRAVITY_PRUEBA_DICTADO` solo en la
  línea `--debug`.
- Etiqueta de Release con `run_attempt`; el Release exige Supabase; secretos por
  paso en `android-play`; ningún paso imprime secretos.
- «Papá» se rechaza; «aporté mil a la casa» es solo una propuesta; «guardar» y
  «listo» solo mueven el foco.
- Con montos ocultos, `AvisoLimiteTarjeta` no muestra cifras.
- Tarjeta de traspaso a 360 dp con letra 1.0 y 2.0: sin desborde (la prueba de
  la matriz existente solo cubría tarjetas de gasto) y botones de 48 dp o más.

## Pendientes y preguntas para el dueño

1. ¿Plazo de la propuesta sin señal: 7 días como en DECISIONES? (T-A1).
2. ¿«Deshacer» por voz debe existir sin toque? Recomiendo que no (T-A4).
3. ¿Se acepta que «ya» deje de cancelar?
4. Prueba V0 en el teléfono: pérdida de la frase final al parar (T-M7) y
   TalkBack con «guardar».
5. Proponer a quien corresponda: ampliar el CI con `dart test` por paquete y la
   suite SQL.

Los reportes de la prueba de Windows/Release no se pudieron ejecutar aquí (GitHub
Actions).
