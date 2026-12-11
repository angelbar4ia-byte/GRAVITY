# Fase 8 · Finanzas: registro de movimientos por voz

> Borrador v0.1 (11/dic/2026) para aprobación del dueño. **Solo especificación: no hay código, migraciones ni cambios en `pubspec.yaml`.** Nace de las decisiones del dueño del 11/dic/2026 (sección 1). Base: D3 y D6 (el dinero nunca va a la IA en la nube ni a las bocinas), D5 y D19 (roles y libros), D8 (la voz no autoriza), D32 (Papá desconectado), D35 y D36 (tarjeta al límite sin excepciones, también en el servidor, y cola sin conexión), `docs/DISENO_UX_UI.md` (principio 6 y tarjeta de confirmación), `docs/modulos/finanzas/ESTRUCTURA_APP_PRESUPUESTO_SEMANAL.md` (5.2 «Captura de gastos por voz (a detalle)», 5.0 ter, 5.1 bis punto 8 y 6.9) y `docs/specs/fase-8-motor-de-voz.md` (la voz de salida).
>
> **No cambia ninguna decisión confirmada.** Lo que parece cambiar una está marcado «propuesta» y llega a las preguntas de la sección 13.
>
> **Todas las frases, cifras, cuentas y nombres de este documento son inventados**, para ilustrar. Hoy, en los ejemplos, es **viernes 11/dic/2026** (la semana va del lunes 7 al domingo 13).
>
> **Cómo se marca lo que se afirma.** `archivo:línea` se comprobó leyendo el archivo en esta sesión. **[leído en el paquete]** es código del paquete `speech_to_text` 7.5.0 leído en el caché de pub (`/root/.pub-cache/hosted/pub.dev/speech_to_text-7.5.0`), sin ejecutarlo. **[sin verificar]** no se pudo comprobar aquí (no hay teléfono ni red a pub.dev en esta sesión) y tiene su prueba en la sección 8 o 9. Lo demás es diseño de esta especificación.
>
> **De la aplicación «Costalk» que le gustó al dueño no se sabe nada aquí**: no se describe ni se supone cómo funciona. Lo que se tomó son **las cuatro cosas que el dueño dijo que le gustaron** (sección 1). Si hacen falta más pistas, la pregunta 12 pide capturas **sin cifras reales**.

## 1. Resultado buscado y decisiones del dueño (11/dic/2026)

**Resultado.** En el teléfono, la persona abre «Registrar por voz» y habla: *«cien de gasolina y ochenta de tortillas»*. Mientras habla, va apareciendo una lista de tarjetas, una por movimiento, con lo entendido (monto, categoría, cuenta, quién pagó, comercio, fecha, para quién). Lo dudoso sale en ámbar. Si falta algo, la app **pregunta solo eso** (en texto y, si la persona lo activó, con una frase fija en voz). Un toque en **Guardar** y queda en el libro, con *Deshacer*. Sin conexión, igual.

**Lo que decidió el dueño (11/dic/2026):**

1. El registro principal es **por voz** y vive en la pantalla de registro de Finanzas.
2. Le gustó: **(1)** una frase y se llenan solos los campos; **(2)** varios movimientos en una frase; **(3)** una lista que se arma mientras habla (línea de tiempo que crece); **(4)** conversación: la app contesta y pregunta solo lo que falta, en texto y opcionalmente en voz.
3. **Siempre se confirma antes de guardar** (principio 6 de `DISENO_UX_UI.md:47`): tarjeta con lo entendido, un toque en Guardar, lo dudoso en ámbar. **No se guarda sin confirmación.**
4. **Privacidad (D3, D6):** el dinero nunca va a la IA en la nube ni a bocinas. **El reconocimiento debe ser sin conexión en el teléfono**; si el modelo de español sin conexión no está, **la app no ofrece el micrófono** y explica cómo instalarlo. Ninguna frase, monto ni comercio se guarda en registros, bitácora, avisos ni errores. Sin audio guardado. Interpretación por **reglas locales y diccionario del hogar**, sin IA en la nube.

**Cómo se lee «no se guarda en registros, bitácora, avisos ni errores» (interpretación propuesta, pregunta 13).** El movimiento confirmado vive en el libro como cualquier otro (con su monto, su comercio y su categoría): eso es el dato del dueño, no un rastro de la voz. Lo prohibido es que **la función de voz** deje la frase dictada, el texto reconocido o los valores en: registros de depuración (`debugPrint`, `print`, logs nativos), mensajes de error y excepciones, avisos y notificaciones, la bitácora del libro (que seguirá registrando lo de siempre: quién, cuándo, qué cambió, y `via = voz`), analítica, el nombre de un archivo o la memoria que sobreviva a la pantalla.

**Qué NO es esta función:**

- **No es una conversación con GRAVITY (la IA).** No pasa por el asistente ni por el proveedor de IA. GRAVITY solo puede **abrir la pantalla** (como hoy abre las hojas, `app/lib/modulos/gravity/ordenes/barra_ordenes.dart:308-312`); lo dictado aquí no entra al chat ni a su historial.
- **No identifica ni autoriza** (D5, D8): quien habla es quien tiene la sesión; la voz no confirma nada. Guardar es siempre un toque.
- **No reemplaza el registro manual**, que sigue (sección 3.1).
- **No registra transferencias, depósitos, retiros ni pagos de deuda** en esta tanda (sección 4.8); no usa IA «de ayuda» para frases complejas (5.2, última línea, y 6.13 del diseño): **queda fuera**.

## 2. Qué hay hoy (hechos)

| Pieza | Estado | Dónde |
|---|---|---|
| Dictado del asistente | Una sola frase por toque: `Future<String?> escuchar()`. Usa `speech_to_text`, `es_MX`, modo dictado, `partialResults: false`, escucha hasta 30 s y corta tras 4 s de silencio. **No pide reconocimiento local** (no pasa `onDevice`) | `app/lib/modulos/gravity/conversacion/voz.dart:27-37`, `:57-82`, `:67-74` |
| Dónde hay micrófono | Solo Android; en Windows y web la entrada es «no disponible» y no se muestra el micrófono | `voz.dart:154-158` |
| `speech_to_text` | Versión **7.5.0** (`app/pubspec.yaml:84`; `app/pubspec.lock:1434-1441`). En Windows entra por `speech_to_text_windows` 1.0.1 (transitivo, `pubspec.lock:1450-1457`), que el propio changelog llama «primer borrador, aún no funciona bien» (CHANGELOG 7.3.0) | pub cache |
| Permiso del micrófono | `RECORD_AUDIO` ya declarado | `app/android/app/src/main/AndroidManifest.xml:19` |
| Captura de audio propia | **No hay** paquete (`record` o similar) en `pubspec.yaml`. Sí está `sherpa_onnx` 2.0.1 (síntesis de voz) | `app/pubspec.yaml:84-95` |
| Voz de salida | `MotorVoz` con `hablar(texto)`; usos `curso` y `asistente` (no hay uso de Finanzas); la fuente A solo ofrece voces del equipo que sirven sin conexión | `app/lib/modulos/gravity/voz/motor.dart:358`; `tipos.dart:20`; `docs/ROADMAP.md:257` |
| Interruptor de leer en voz alta | Apagado por omisión, se recuerda por persona | `voz.dart:164-176` |
| Botón (+) del teléfono | Lista de opciones (gasto, ingreso extra, hábito, consumo, SOS) filtrada por rol; cada una abre su hoja inferior dentro de `PantallaSegura` (sin capturas, I11) | `app/lib/app/pantallas/hoja_registrar.dart:32-58`; `registro_rapido.dart:17-42`; `navegacion.dart:346-356` |
| Ctrl + N en la laptop | Diálogo de 520 de ancho con la hoja de gasto | `registro_rapido.dart:45-67`; `app/lib/app/cascarones/cascaron_laptop.dart:54` |
| Hojas de Finanzas | `HojaRegistrarGasto` (categoría → cuenta → Guardar → «Guardado · Deshacer», meta < 10 s), `HojaIngresoExtra`, `HojaGastoDesdeRecibo` (propone y la persona confirma), `AvisoLimiteTarjeta`, `nueva_cuenta_en_hoja` | `app/lib/modulos/finanzas/pantallas/registro/hoja_gasto.dart:1-9`, `:47-68`; `hoja_ingreso_extra.dart:1-3`; `hoja_recibo.dart:1-6`; `aviso_limite_tarjeta.dart:1-8` |
| Libros donde se puede registrar | `librosParaRegistrar`: el activo si se puede escribir y los demás con permiso de escritura | `hoja_gasto.dart:32-37` |
| Registro de un gasto | `registrarGasto(libroId, cuentaOrigenId, líneas, fecha, nota, motivo, via, comercio)`; varias líneas comparten `grupoId`; sin categoría va a «Por clasificar» | `app/lib/modulos/finanzas/casos_uso/servicio_finanzas.dart:213-272`, `:276-280` |
| Ingreso extra, deshacer, anular | `registrarIngresoExtra`, `deshacer(resultado)` y `anular` (contraasiento con motivo) | `servicio_finanzas.dart:359`, `:295-299`, `:303` |
| Vía de captura | `ViaCaptura { manual, voz, imagen, qr, importacion }` ya existe en el dominio y en el servidor | `paquetes/finanzas_dominio/lib/src/libro.dart:167`; `supabase/migrations/20261021000000_finanzas_mvp1.sql:244` |
| Campos del movimiento | `realizadoPor` (quién lo hizo) y `registradoPor` (quién lo capturó), `comercio` (≤ 80), `categoriaId`, `grupoId`, `nota`, `enNombreDe` (albacea) | `libro.dart:190-220` |
| «Para quién» | **No existe** como campo. `enNombreDe` es del albacea, no un beneficiario. Una búsqueda de «beneficiari» no encuentra nada en el dominio ni en la app | `libro.dart:210-212`; búsqueda en `paquetes/finanzas_dominio/lib` y `app/lib/modulos/finanzas` |
| Tarjeta al límite | Se revisa **antes de guardar o encolar** con todo el lote junto; el servidor la repite (`FN001`) | `app/lib/modulos/finanzas/datos/repositorio.dart:157-160`, `:186-211`; `repositorio_supabase.dart:716-718`; `paquetes/finanzas_dominio/lib/src/limite_tarjeta.dart:1-17` |
| Cola sin conexión | Cada movimiento se encola con su UUID (idempotente) y sube por separado | `repositorio_supabase.dart:698-736` |
| Normalizar texto | `normalizarTexto` (sin acentos ni mayúsculas) en el dominio, hoy para los PDF | `paquetes/finanzas_dominio/lib/src/estado_cuenta_pdf/normalizar_texto.dart:23` |
| Sugerencias | Última categoría y última cuenta de la persona; 5 categorías frecuentes | `app/lib/modulos/finanzas/casos_uso/sugerencias.dart:1-23` |
| Roles | `puedeRegistrarEn` niega el registro a la cuenta maestra que no es la dueña (D19) | `navegacion.dart:346-351` |

**Dos hallazgos para quien integre:**

- **El dictado del asistente no exige reconocimiento sin conexión** (`voz.dart:67-74`, sin `onDevice`). Para esa pantalla puede ser aceptable (el texto ya va al asistente, con el filtro de D3), pero **no se debe reutilizar para Finanzas**. Finanzas tendrá su propia entrada (sección 8) y esa decisión sobre el asistente se plantea aparte (pregunta 11).
- **No existe «para quién»** en el libro. La voz lo entiende, pero guardarlo necesita una decisión (pregunta 4).

## 3. Experiencia

### 3.1 Dónde vive: complementa, no reemplaza

**Análisis de las dos opciones** (el dueño pidió que se analice y se proponga sin romper lo construido):

| | A. Sustituir las hojas por la pantalla de voz | B. Complementar: la voz es la primera opción y las hojas siguen |
|---|---|---|
| Lo construido | Se rompen `HojaRegistrarGasto`, `HojaIngresoExtra`, sus pruebas y la ruta de Ctrl + N | No se toca nada; las hojas quedan como «Registro manual» |
| Sin micrófono (Windows, sin permiso, sin modelo sin conexión) | Habría que reconstruir el manual dentro de la pantalla | El manual ya existe |
| Corrección de un campo | Hay que rehacer los selectores | Se **reutilizan** los selectores de categoría, cuenta y libro de la hoja de gasto y `nueva_cuenta_en_hoja` |
| Riesgo | Alto | Bajo |

**Se propone B.** En concreto:

1. En el (+) del teléfono, **«Registrar por voz»** pasa a ser la **primera** opción de Finanzas (con el mismo filtro de rol y de módulo que las demás, `opcionesRegistrar`, `navegacion.dart:353-356`). *Gasto* e *Ingreso extra* siguen debajo, como manuales. La hoja de recibo sigue donde está.
2. Es **una pantalla completa**, no una hoja inferior: la lista crece y la hoja de 520 de ancho de la laptop no le cabe. Se abre dentro de `PantallaSegura` como las demás (`registro_rapido.dart:36-40`).
3. **Arriba, a la derecha:** «Escribir en vez de hablar» y «Registro manual» (abre `HojaRegistrarGasto`). Escribir pasa por **el mismo intérprete** (sección 4): así la laptop y la tablet sin micrófono tienen la misma lista y las mismas preguntas.
4. Un movimiento de voz se guarda con `via = ViaCaptura.voz` y, si hay límite de tarjeta, la **misma** revisión que cualquier otro (sección 6.2).
5. `HojaIngresoExtra` se **sigue usando** como destino: *«me pagaron mil quinientos»* produce una tarjeta de ingreso que se guarda con `registrarIngresoExtra` (`servicio_finanzas.dart:359`), con la regla de 5.1 bis (los extras cuentan en la semana en que llegan).
6. `HojaGastoDesdeRecibo` y `AvisoLimiteTarjeta` no cambian. Esta última se **reutiliza** cuando una tarjeta de voz no cabe en la tarjeta de crédito (3.5).

### 3.2 Estados de la pantalla (teléfono)

Una sola pantalla con una barra inferior fija («dock»): botón de micrófono grande (mínimo 72 dp), una línea de estado y, cuando hay tarjetas, **«Guardar todo»**. Todo toque mide 48 dp o más. Ningún estado depende solo del color: lleva texto e icono (principio 9).

| Estado | Qué ve la persona | Qué pasa por dentro | Salida |
|---|---|---|---|
| **Sin comprobar** | Pantalla en blanco con «Revisando el micrófono…» (≤ 1 s) | Se comprueba permiso y modelo local (8.4); no se pide el permiso todavía | → Lista, Sin micrófono o Sin modelo |
| **Lista** | Mensaje de bienvenida con un ejemplo («Di: cien de gasolina y ochenta de tortillas») y el micrófono | Nada escucha | Toque en el micrófono → Escuchando |
| **Pidiendo permiso** | El diálogo del sistema; antes, una línea que dice para qué | Primera vez que se toca el micrófono, nunca al abrir | Concedido → Escuchando; negado → Sin micrófono |
| **Escuchando** | Micrófono pulsando (sin animación si el sistema pide reducir movimiento) y, abajo, el **texto parcial** que va entendiendo | `partialResults` activos; se re-arma solo tras cada frase (modo continuo) | Pausa → Procesando; toque → Detener; 60 s sin hablar → se apaga y lo dice |
| **Procesando** | «Entendiendo…» (debe durar menos de 300 ms, es solo reglas locales) | El intérprete corre en el hilo de la app | → Confirmando o Preguntando |
| **Confirmando** | Tarjetas nuevas en la lista, **Guardar todo (N)** habilitado | Nada se guardó | Guardar → Guardando; editar → Editando |
| **Preguntando** | Burbuja de la app con la pregunta y 2 a 5 botones de respuesta; el micrófono sigue armado para contestar hablando | La conversación (sección 5) | Respuesta → Confirmando |
| **Editando un campo** | Hoja inferior con **solo ese campo** (teclado numérico, lista de categorías, lista de cuentas, calendario corto) | Se reutilizan los selectores de `hoja_gasto.dart` | Elegir → vuelve a Confirmando |
| **Guardando** | «Guardando…» con el botón deshabilitado | Revisión de límite (3.5) y `agregarMovimientos` | → Guardado, o error |
| **Guardado** | Las tarjetas guardadas se pliegan en una línea «Guardado» y el aviso **«Guardado · Deshacer»** (`avisarGuardado`, `hoja_gasto.dart:47-68`); sin señal: «Guardado en el teléfono; se sube al volver la señal» (`mensajeGuardado`, `:39-41`) | Cola sin conexión | Se puede seguir hablando (la lista sigue) |
| **No entendí** | «No te entendí. Intenta otra vez o escribe.» con *Reintentar* y *Escribir* | Códigos de error sin texto (sección 7.3). Tras **2 fallos seguidos** ofrece el teclado, como pide 5.2, regla 10 | → Lista |
| **Sin micrófono** | Texto: «No tengo permiso para usar el micrófono», botón *Abrir ajustes del teléfono* y el campo para **escribir** | Permiso negado o negado para siempre | La pantalla sigue útil por texto |
| **Sin modelo sin conexión** | **No hay botón de micrófono.** Tarjeta: «Para hablar necesito el reconocimiento de voz sin conexión en español de México» con los pasos (8.4) y *Escribir* | `comprobar()` devolvió `sinModeloLocal` | Tras instalarlo y volver a la pantalla, aparece el micrófono |
| **Sin permiso de rol / cuenta maestra** | La opción **no aparece** en el (+) (no hay pantalla vacía ni botón bloqueado, principio 3) | `puedeRegistrarEn` (`navegacion.dart:346-351`) | — |
| **Sin libro donde escribir** | «No tienes un libro donde registrar» y *Registro manual* | `librosParaRegistrar` vacío | — |

**Modo avión.** Es el modo de uso normal: nada necesita red hasta que sube la cola. La prueba de piso (V0) usa precisamente el modo avión como señal de que el reconocimiento es local.

### 3.3 La lista que se arma (línea de tiempo)

Un solo desplazamiento vertical, lo más nuevo abajo, que va siguiendo al final mientras la persona no lo mueva:

1. **Burbuja «Tú»:** el texto reconocido de cada frase (parcial en gris que se vuelve final). **Solo en pantalla**: se descarta al salir (7.1). Se puede ocultar con «Ocultar lo que dije» (deja solo las tarjetas) y viene oculto si los montos están ocultos (`montosOcultosProvider`).
2. **Tarjeta de movimiento** (una por movimiento), con:
   - **Monto en grande** y **en letra** debajo («Ciento cincuenta pesos»): el error más caro es una cifra mal entendida, *«quince»* contra *«cincuenta»* (5.2, regla 1). El texto en letra también sirve al lector de pantalla.
   - Fila de campos, cada uno un botón de 48 dp que abre su selector: **categoría**, **cuenta**, **fecha**, **comercio**, **quién pagó** (solo si no es quien dicta) y **para quién** (solo si se dijo).
   - Marca de estado: normal; **ámbar «Revisa»** en el campo dudoso (borde ámbar del tema como `AvisoLimiteTarjeta`, no el rojo de peligro); **rojo «Falta»** en un campo obligatorio vacío (monto, cuenta) que además bloquea Guardar.
   - **Quitar** (X) y, en una tarjeta de ticket, las líneas.
3. **Burbuja «GRAVITY»** (no es la IA: es el nombre de la pantalla; **se propone «La app»** para no confundir, pregunta 12): las preguntas y avisos fijos (sección 5).
4. **Tarjeta de ticket:** si la frase es de un súper o comercio con varios rubros (*«súper: ochocientos de comida y ciento veinte de limpieza»*), sale **una** tarjeta con **líneas** que comparten `grupoId` (como un ticket dividido, 5.2 regla 4; `registrarGasto` con varias líneas, `servicio_finanzas.dart:213-272`). Varias compras sueltas **no** se agrupan (cada una es su movimiento).
5. **Guardar todo (N):** guarda las tarjetas completas en orden. **No se guarda nada sin pulsar.** Una tarjeta ámbar **no** bloquea Guardar (la persona la está viendo); una tarjeta roja sí. Una tarjeta con **monto atípico** o **posible duplicado** pide un segundo toque en ese número o en «Sí, es otro» (3.4).
6. **Edición con un toque:** tocar un campo abre su selector; elegir cierra y la tarjeta se actualiza y deja de estar en ámbar. Tocar el monto abre el teclado numérico. No hay pantallas intermedias.
7. **Deshacer:** *Deshacer* del aviso anula **todas** las tarjetas del lote guardado con contraasiento y el motivo de siempre (`deshacer`, `servicio_finanzas.dart:295-299`; `motivoDeshacer`). Nada se borra. «Borra el último gasto» dicho en voz **solo propone anular** (5.2, regla 5): muestra la tarjeta del último movimiento **de esa persona y de esta sesión** y pide confirmar.

### 3.4 Avisos de calidad antes de guardar

| Aviso | Cuándo | Qué hace |
|---|---|---|
| **Monto atípico** | El monto es mayor que 5 veces el percentil 90 de los últimos 90 días en esa categoría (con al menos 5 movimientos); sin historial, desde $5,000 (propuesta, pregunta 8) | La tarjeta muestra el monto en letra y pide pulsar «Es correcto» antes de poder guardar |
| **Posible duplicado** | Mismo libro, cuenta, categoría y monto en los últimos 10 minutos (propuesta), ya guardado o en la misma lista | Ámbar «Parece repetido»; botones *Quitar* y *Es otro* |
| **Semana ya cerrada** | La fecha cae en una semana cerrada del libro | Aviso con la regla de semanas cerradas que ya aplica el libro; se verifica en V2 qué hace hoy `registrarGasto` y se muestra tal cual (pregunta 14) |
| **Fecha futura** | «el viernes» dicho un lunes | No se propone: se pregunta (5.2) |
| **Gasto fijo ya programado** | Hay un pago fijo (Compromiso) de la misma categoría esta semana (5.2, prueba V7) | Solo **avisa** («Hay un pago fijo de esta categoría esta semana»); **vincular** automáticamente no se promete hasta verificar en V2 cómo marca hoy el servicio un compromiso como pagado (no hay función de vincular en `servicio_finanzas.dart`; solo `guardarCompromiso`, `:1002`) |

### 3.5 Tarjeta de crédito al límite (D35, D36)

La regla manda **sin excepciones** y la pantalla no ofrece forma de saltarla.

1. **Al armar la lista**, cada tarjeta de gasto con origen en tarjeta de crédito se revisa **junto con todas las demás de la lista, en orden** (`excesoDeCompras(datos, nuevos)` ya recibe un lote: `repositorio.dart:195-211`). Dos compras que caben solas pero no juntas: la **segunda** se marca.
2. Una tarjeta que **no cabe** muestra en rojo «No cabe en la tarjeta» (sin cifras en el texto fijo; las cifras salen del `ExcesoDeLimite` y solo en pantalla, con los montos ocultos si corresponde, `aviso_limite_tarjeta.dart:31-34`), un solo botón útil **«Registrar pago»** (el mismo `deudaParaPagar`, `:41-50`) y la opción de **cambiar la cuenta** de esa tarjeta. **Guardar todo queda deshabilitado mientras haya una tarjeta que no cabe**; la persona la quita, cambia de cuenta o registra primero un pago.
3. **No hay «guardar de todos modos» ni se edita el límite desde aquí** (el límite solo se edita en la ficha de la tarjeta, en la laptop; D35, D36).
4. **El servidor repite la regla** (`FN001`). Si algo pasó sin conexión y, al subir, el servidor la rechaza, rige lo de D36: reintento y, a las 24 h, «Por revisar». La pantalla no inventa un camino distinto.
5. Quedan fuera de la regla (como hoy): ingresos, anulaciones, pagos, cargos del banco, importaciones (`limite_tarjeta.dart:14-17`).

### 3.6 Laptop y tablet

| Equipo | Qué se ofrece | Por qué |
|---|---|---|
| **Teléfono** (Android) | Todo: micrófono, escribir, manual | Es el equipo de «registrar en el momento» (D4) |
| **Laptop (Windows)** | **Sin micrófono hoy**: la entrada de voz es «no disponible» (`voz.dart:154-158`) y `speech_to_text_windows` está en borrador (CHANGELOG 7.3.0). Se ofrece **«Escribir una frase»** con la misma lista, tarjetas y preguntas, en un diálogo más ancho (hasta 720 dp, no los 520 de `registro_rapido.dart:55`) o como panel de Movimientos; atajo: Ctrl + N sigue abriendo el registro manual y se agrega Ctrl + Mayús + N para el de frase | La laptop es donde se planea; si el reconocimiento de la plan B (8.6) sale bien, el micrófono llegará aquí con la misma pantalla |
| **Tablet personal** (del dueño y la pareja, D14) | Igual que el teléfono, tras el PIN; al volver a la pantalla de bloqueo **se descarta lo no guardado** y se avisa | Es como el teléfono |
| **Tablet pública «Hogar»** (D14) | **No ofrece el registro financiero en modo Casa** (sin dinero); al registrar un gasto con nombre + PIN rige la misma sesión de 2 minutos: micrófono sí, **voz de salida no**, y lo no guardado se descarta al vencer | Se oye en la cocina; la voz de salida no debe decir nada del dinero cerca de otras personas |
| **Cuenta maestra (no dueña)** | La opción no aparece (solo lectura, D19) | `navegacion.dart:346-351` |
| **Persona bajo cuidado (Papá)** | No usa la app (D5); y con el módulo desconectado (D32) **«para papá» no se ofrece como destino** ni se resuelve contra su libro | D32 |

### 3.7 Letra 2.0 a 360 dp y los cuatro estilos

Reglas de maquetación (la sección 21 de `DISENO_UX_UI.md` pide letra al doble en 360 dp en el teléfono):

1. A 360 dp con letra 2.0, la **tarjeta apila sus campos**: uno por fila, de ancho completo, 48 dp mínimo, con el texto que **baja de línea** (nunca con puntos suspensivos en el monto ni en la cuenta).
2. El **monto** se escala hacia abajo hasta 0.75 de su tamaño antes de bajar de línea; el monto **en letra** siempre baja de línea.
3. El **dock** a letra 2.0 pasa a dos filas (micrófono + estado; debajo «Guardar todo», de ancho completo) y no ocupa más del 40 % de la altura: si no cabe, la lista queda desplazable y el dock **no** se desborda.
4. Los botones de respuesta de una pregunta bajan a una columna.
5. Nada se pinta con color solo: el ámbar lleva icono y la palabra «Revisa»; el rojo, «Falta».
6. **Estilos** (Futurista, Glass, Bento y Sport, D33, D34): la pantalla usa solo los componentes y tokens de `app/lib/diseno/` (el agente de diseño provee tarjeta, burbuja y dock). **Bento no esmerila**; Glass esmerila pero el texto debe pasar el contraste sobre el fondo real. Si un estilo no llega al contraste en esta pantalla, **cae a alto contraste** (D33). Finanzas pide calma y precisión (principio 2): sin sombras pesadas ni neón de relleno.
7. **Prueba** (como `app/test/modulos/finanzas/letra_grande_fase2_test.dart:1-5`): cuatro estilos × letra 1.0 y 2.0 × estados *Escuchando*, *tres tarjetas con una ámbar*, *pregunta con cinco botones*, *sin modelo sin conexión* y *No cabe en la tarjeta*, en 360 dp: cero desbordes y las acciones a la vista.

## 4. Lenguaje: lo que entiende y cómo lo entiende

### 4.1 Etapas (de 5.2, ahora con nombre de pieza)

| # | Etapa | Entra | Sale | Pieza (sección 6.1) |
|---|---|---|---|---|
| 1 | Reconocer | Voz | Texto (parcial y final) | Reconocedor local (app) |
| 2 | Normalizar | Texto | Texto sin acentos ni mayúsculas, números y monedas resueltos | `normalizador` |
| 3 | Segmentar | Texto normalizado | Una o varias frases-movimiento y atributos compartidos | `segmentador` |
| 4 | Extraer | Segmento | Borrador con campos y su confianza | `extractor` |
| 5 | Resolver | Borrador + contexto del hogar | Borrador con ids reales (cuenta, categoría, persona, libro) | `resolutor` |
| 6 | Revisar el lote | Lista de borradores | Avisos (límite, duplicado, atípico) | `revision_de_lote` |
| 7 | Conversar | Faltantes y dudas | Preguntas y respuestas | `conversacion` |

**Confianza** es un conjunto cerrado, no un número: `segura` (dicha de forma explícita y única), `probable` (inferida: ámbar), `dudosa` (varias lecturas: ámbar y pregunta), `faltante` (rojo).

### 4.2 Números hablados y monedas

Todo en **centavos** (`int`); la división y el redondeo usan las reglas R1 y R2 de `paquetes/finanzas_dominio/lib/src/dinero.dart:1-20`. El normalizador acepta números en palabras, en cifras (`150`, `1,500`, `$1,250.50`) y mezclados (`2 mil`).

| Regla | Detalle |
|---|---|
| Moneda | «pesos», «pesitos», «varos» (= pesos), «lucas» (1 luca = 1,000 pesos), «mil» solo |
| Unidades sueltas | «un peso», «veintiún pesos», «treinta y un pesos» (apócope), «ciento»/«cien», «quinientas» (femenino) |
| Centavos | «con cincuenta», «y cincuenta centavos», «pesos con veinticinco» → centavos |
| «y medio» | Después de una palabra de cantidad redonda suma **la mitad de esa unidad**: «mil y medio» = 1,500; «doscientos y medio» = 250 (ámbar, con la otra lectura 200.50 como botón); «veinte pesos y medio» = 20.50 |
| «luca y media», «dos lucas y media» | 1,500 y 2,500 |
| Dos números pegados sin «y» | «dos cincuenta», «tres veinte» son **ambiguos** (2.50 o 250): `dudosa`, **se pregunta**, no se adivina |
| Separadores en cifras | `1,500`, `1 500` = 1,500; `1.500` con tres decimales exactos es **dudosa** (1,500 o 1.5) |
| Límites | Monto > 0; desde $100,000 se pide la segunda confirmación; tope duro de $1,000,000 (más: «no lo registro por voz») |
| Pares que el reconocimiento confunde | quince/cincuenta, sesenta/setenta, trece/treinta y análogos: no se «arreglan» solos; el **monto en letra y en grande** de cada tarjeta es la defensa (3.3) |

**Casos de prueba de números** (las pruebas son del paquete `finanzas_dominio`; los valores en centavos):

| # | Se dice | Resultado | Confianza |
|---|---|---|---|
| N1 | «ciento cincuenta pesos» | 15000 | segura |
| N2 | «mil quinientos» | 150000 | segura |
| N3 | «dos mil trescientos cuarenta y cinco con cincuenta» | 234550 | segura |
| N4 | «cuarenta y cinco» | 4500 | segura |
| N5 | «doscientos y medio» | 25000 (alterna 20050) | dudosa |
| N6 | «mil y medio» | 150000 | probable |
| N7 | «dos lucas» | 200000 | segura |
| N8 | «luca y media» | 150000 | probable |
| N9 | «cien varos» | 10000 | segura |
| N10 | «veintiún pesos» | 2100 | segura |
| N11 | «ochenta pesos con veinticinco» | 8025 | segura |
| N12 | «veinte pesos y medio» | 2050 | probable |
| N13 | «dos cincuenta» | pregunta (250 o 2.50) | dudosa |
| N14 | `$1,250.50` | 125050 | segura |
| N15 | `1.500` | pregunta (1,500 o 1.5) | dudosa |
| N16 | «cero pesos», «menos cien» | rechazado (monto no válido) | — |
| N17 | «un millón de pesos» | rechazado (sobre el tope) | — |

### 4.3 Verbos y qué tipo de movimiento producen

| Tipo | Verbos y frases | Tarjeta |
|---|---|---|
| **Gasto** (esta tanda) | gasté, pagué, compré, me cobraron, me costó, saqué (de un súper), «de» + concepto sin verbo («cien de gasolina») | Gasto (`TipoMovimiento.gasto`) |
| **Ingreso extra** (esta tanda) | me pagaron, me depositaron, recibí, me cayeron | Ingreso extra (`registrarIngresoExtra`) |
| **Anular el último** (esta tanda) | borra / quita / anula el último | Propone anular (3.3) |
| Depósito, retiro, transferencia, pago de tarjeta (5.1 bis punto 8; 5.0 ter) | deposité, retiré, transferí, pagué la tarjeta | **No se registra por voz todavía**: la app dice la frase fija «Eso todavía no lo registro por voz; ábrelo en Transferir o en Deudas» y, si hay un monto, **no lo pierde**: ofrece abrir la pantalla manual con el monto puesto. Motivo: las transferencias entre personas se **confirman siempre** (5.0 ter) y los pagos de deuda tienen su propio flujo |

### 4.4 Cuentas, personas, categorías, comercio, fecha

**Cuenta de origen** («con la Nu», «en efectivo», «con débito», «de la cuenta compartida», «con la azul»):

1. Se normaliza (`normalizarTexto`) y se compara contra el **nombre de cada cuenta pagable** de los libros donde la persona puede escribir (`cuentasParaPagar`, `sugerencias.dart:20-45`) y contra los **apodos** del diccionario del hogar (4.7).
2. Una coincidencia única → `segura`. **Dos o más** («la BBVA» con débito y crédito) → `dudosa` y se **pregunta con botones**, nunca se elige una.
3. Sin cuenta dicha → la **última cuenta usada** por la persona (`SugerenciasGasto.ultimaCuentaId`, `sugerencias.dart:12-14`) como `probable` (ámbar); si no hay, `faltante`.
4. La cuenta fija también el **libro**. Si la frase da cuenta de dos libros distintos, son dos tarjetas con su libro cada una. Si la persona escribe en varios libros y la cuenta no lo decide, **se pregunta el libro**.
5. Una cuenta de un libro donde la persona no puede escribir **no se ofrece** ni se nombra: se trata como cuenta desconocida (no se revela que existe).

**Quién pagó** («pagó Alex», «le pagué a…» no): por omisión, quien dicta (`realizadoPor = registradoPor`). «Pagó Alex» solo vale si Alex es **miembro del libro** de la cuenta; si no, se pregunta. En el libro representado (Papá, D19), `_quien` y el motivo obligatorio mandan (`servicio_finanzas.dart:186-201`), y mientras Papá esté desconectado (D32) ese libro no se ofrece.

**Categoría** («gasolina», «tortillas», «pañales», «la luz», «tacos»): el catálogo de la plantilla de 5.2 (`categorias.dart`: nombre, subcategorías) más **sinónimos base** (gasolina → Transporte › Combustible; tortillas → Alimentación › Panadería y tortillería; tacos → Alimentación › Comidas fuera; el súper → Despensa y abarrotes; Uber → Transporte › Taxi y apps…) más los **apodos del hogar**. Sin coincidencia → `faltante` con **cinco botones** de las categorías sugeridas (`SugerenciasGasto.categorias`) y «Por clasificar» (el movimiento se puede guardar así: es la cuenta «Por clasificar» de hoy, `servicio_finanzas.dart:286-291`).

**Comercio** («en Soriana», «en la farmacia»): se guarda como `Movimiento.comercio` (≤ 80, `libro.dart:218-220`). Un comercio ya visto en el libro **propone su categoría más usada** (se calcula de los movimientos, sin tabla nueva).

**Fecha** (hoy es viernes 11/dic/2026; la semana empieza el lunes):

| Se dice | Resultado | Confianza |
|---|---|---|
| (nada), «hoy» | 11/dic | segura |
| «ayer» | 10/dic | segura |
| «antier», «anteayer» | 9/dic | segura |
| «el lunes» | 7/dic (el más reciente que ya pasó) | segura |
| «el viernes» (hoy es viernes) | 4/dic (hace 7 días) | probable (ámbar: «¿hoy o el viernes pasado?») |
| «hace tres días» | 8/dic | segura |
| «el 5» / «el cinco de diciembre» | 5/dic | segura |
| «el 20» | 20/nov (el 20 de este mes aún no llega) | probable |
| «el domingo» | 6/dic | segura |
| «mañana», «el sábado que viene» | **no** se propone fecha futura: se pregunta | dudosa |

**Para quién** («para papá», «de los niños», «para Mateo»): se reconoce *«para X»* y *«de los niños»* y se resuelve contra los nombres y apodos de **personas del hogar**. Mientras no exista un campo (pregunta 4), la tarjeta lo muestra y, al guardar, **se anota en la nota como «Para: Mateo»** (≤ 40 caracteres, sin dígitos). Con D32, «papá» **no** se resuelve a su libro.

### 4.5 Varios movimientos en una frase

**Algoritmo del segmentador** (reglas, sin IA):

1. Se normaliza y se **marcan los montos** (el normalizador consume «cuarenta y cinco» entero; **la «y» dentro de un número no corta**).
2. Cada monto abre un **segmento**. La preposición («de», «en», «por», «para») y las palabras entre ese monto y el siguiente son su **concepto**, con **dos órdenes posibles**: *monto + concepto* («cien de gasolina») o *concepto + monto* («leche cuarenta y cinco»). Se decide por la **primera pareja**; si el resto no sigue el mismo orden, se baja a `dudosa` y se pregunta.
3. **Separadores**: «y», «luego», «después», «también», «más», una pausa larga del reconocedor o una coma, **solo cuando** lo que sigue tiene otro monto.
4. **Atributos compartidos**: una cuenta, una fecha o un «pagó X» dichos **una vez al final** («…, en efectivo», «…, con la Nu», «…, ayer») **se aplican a todos los segmentos que no traen el suyo**, y se muestran en cada tarjeta (se corrigen con un toque).
5. **Ticket**: si la frase abre con un comercio o «súper» y dos puntos («súper: …») o con «en <comercio>», los segmentos son **líneas de una tarjeta de ticket** que comparten `grupoId`.
6. Tope: **hasta 8 movimientos por frase**; más: «Son muchos a la vez; dime los primeros ocho» (frase fija).

**Casos de prueba de frases** (hoy = vie 11/dic/2026; cuentas del hogar de prueba: *Efectivo*, *Nu* [tarjeta de Ana], *BBVA Azul* [tarjeta, apodo «la azul»], *BBVA Débito*, *Compartida* [libro compartido]; personas: Ana, Alex; último uso de Ana: *Efectivo*):

| # | Frase | Resultado esperado |
|---|---|---|
| F1 | «gasté 150 pesos en gasolina con la Nu» | 15000 · Transporte › Combustible · cuenta *Nu* · hoy · una tarjeta |
| F2 | «cien de gasolina y ochenta de tortillas» | Dos: 10000 Combustible; 8000 Panadería y tortillería; cuenta *Efectivo* en ámbar (la de siempre) en ambas |
| F3 | «leche cuarenta y cinco y pan ochenta en efectivo» | Dos: 4500 Lácteos y huevo; 8000 Panadería; cuenta *Efectivo* en ambas (dicha, `segura`) |
| F4 | «gasté doscientos en el súper y cincuenta en el estacionamiento con la Nu» | Dos: 20000 Despensa y abarrotes; 5000 Estacionamiento y peajes; *Nu* aplicada a las dos |
| F5 | «súper: ochocientos de comida y ciento veinte de limpieza con la compartida» | **Un ticket** con dos líneas: 80000 Despensa; 12000 Productos de limpieza; total 92000; mismo `grupoId`; cuenta *Compartida* (y por ella, su libro) |
| F6 | «ayer pagué mil doscientos de luz» | 120000 · Vivienda y servicios › Luz · fecha 10/dic; aviso de pago fijo si lo hay (3.4) |
| F7 | «doscientos ochenta de pañales para Mateo con la compartida» | 28000 · Hijos y familia › Pañales y artículos de bebé · para: Mateo · cuenta *Compartida* |
| F8 | «cien pesos de tacos» | 10000 · Alimentación › Comidas fuera · cuenta ámbar *Efectivo* (sin cuenta dicha) |
| F9 | «compré algo» | Sin monto: **pregunta «¿De cuánto fue?»**; sin tarjeta guardable |
| F10 | «cien con la azul» | 10000 · categoría `faltante` (botones) · cuenta *BBVA Azul* por el apodo |
| F11 | «cincuenta con la BBVA» | **Pregunta** «¿Con cuál?»: *BBVA Azul* o *BBVA Débito* (dos coincidencias) |
| F12 | «pagó Alex doscientos de gasolina» | `realizadoPor = Alex` si es miembro del libro de la cuenta; si no, pregunta «¿Quién pagó?» |
| F13 | «me pagaron mil quinientos» | Tarjeta de **ingreso extra** 150000 en la cuenta por omisión (ámbar) |
| F14 | «gasté dos cincuenta de dulces» | **Pregunta** de monto: 2.50 o 250 (N13) |
| F15 | «el lunes cien de gasolina» | 10000 · fecha 7/dic |
| F16 | «borra el último gasto» | Tarjeta de **anulación propuesta** del último movimiento de la persona en esta sesión; sin él: «No hay nada que borrar en esta sesión» |
| F17 | «deposité tres mil en BBVA» | No se registra: frase fija de 4.3 y ofrece abrir lo manual con el monto |
| F18 | «cien de gasolina» dos veces seguidas | La segunda marca «Parece repetido» (3.4) |
| F19 | «cuatro mil de la tele con la Nu» con la Nu sin lugar | Tarjeta roja «No cabe en la tarjeta» y **Registrar pago** (3.5) |
| F20 | «ochenta de Soriana» donde Soriana ya se vio como Despensa | 8000 · comercio Soriana · categoría Despensa (`probable`, del historial) |
| F21 | «dos mil de tinte y mil de medicinas en efectivo ayer» | Dos con fecha 10/dic y cuenta *Efectivo*; categorías por sinónimos o botones |
| F22 | «gasté cien pesos en» (frase cortada) | Pregunta «¿En qué fue?» con cinco categorías |
| F23 | «cuarenta mil pesos de la camioneta» | Monto con **segunda confirmación** por atípico (3.4) |
| F24 | frase sin ningún monto ni verbo («buenos días») | «No entendí un movimiento» (ni se guarda ni se registra el texto) |

### 4.6 Ambigüedad: preguntar solo lo que falta

Orden fijo de preguntas por tarjeta, **una a la vez**, y solo las que aplican:

1. **Monto** (faltante o ambiguo: N5, N13, N15).
2. **Cuenta** (varias coincidencias, o ninguna y sin cuenta usada antes).
3. **Libro** (la persona escribe en varios y la cuenta no lo decide).
4. **Quién pagó** (nombre que no es miembro del libro).
5. **Categoría** (solo si es `faltante`; si es `probable` se muestra en ámbar y **no** se pregunta).
6. **Fecha** (futura o ambigua).

Lo `probable` **no interrumpe**: se muestra en ámbar y se corrige con un toque. Lo `dudosa` o `faltante` obligatorio **sí** pregunta. Si hay varias tarjetas con la misma duda, se pregunta **una vez** («¿Con qué cuenta fueron los dos?»).

### 4.7 Diccionario del hogar y aprendizaje local

**Qué es.** Una tabla de **apodos → entidad**: «la azul» → cuenta *BBVA Azul*; «el chofer» → Transporte › Taxi y apps; «el súper de siempre» → comercio *Soriana*; «los niños» → personas del hogar. No es un historial de lo dicho.

**Qué se guarda (y solo esto):**

| Campo | Contenido | Límites |
|---|---|---|
| `alias` | La palabra o expresión que la persona usó, normalizada (sin acentos, minúsculas) | Hasta 4 palabras y 40 caracteres; **sin dígitos**; sin signos |
| `tipo` | `cuenta`, `categoria`, `persona` o `comercio` | Conjunto cerrado |
| `destino_id` | El id de la cuenta, categoría, persona o comercio elegido | UUID |
| `libro_id` | El libro al que pertenece el destino (los apodos de un libro privado no se ven en otro, D19) | UUID |
| `veces`, `actualizado_en` | Contador y fecha | Enteros |

**Qué NUNCA se guarda:** el **audio**; la **frase completa** ni el texto reconocido; **montos**, fechas, nombres de comercio dentro de una frase, ni el orden en que se dijeron; la lista de tarjetas; el rastro de qué se dictó cuándo. Tampoco se guarda un `alias` con dígitos o con más de 4 palabras (se descarta y no se aprende).

**Cuándo aprende.** Cuando la persona **cambia un campo** de una tarjeta, la app sabe cuál fue la **expresión de concepto o de cuenta** que originó el valor (el intérprete devuelve su posición, no su texto) y, **a la primera corrección**, ofrece **«Recordaré "pan" como Panadería y tortillería · Deshacer»**. La persona lo ve y puede deshacerlo; nada aprende en silencio. Una corrección de **monto** o **fecha** **no** enseña nada.

**Dónde vive.** **V4:** en el dispositivo (base local cifrada, `app/lib/nucleo/base_local`), por persona y por libro, **sin sincronizar**. **Otra tanda (backend, no se escribe aquí):** una tabla del servidor, por libro y con RLS como el libro, para que los apodos del hogar se compartan entre quienes ven ese libro (sección 6.4). **Ajustes › Finanzas › Voz y apodos** lista, edita y borra cada apodo y tiene **«Borrar todo lo aprendido»**.

## 5. Conversación

**Sin IA en la nube.** La conversación es una **máquina de estados en Dart puro**: el intérprete (4) produce borradores y una **lista de preguntas pendientes**; la pantalla hace una a la vez; la respuesta se interpreta con el mismo intérprete en un **modo corto** (respuestas de una o dos palabras) o con un toque.

### 5.1 Turnos

| Turno | La app dice (texto) | Botones | Se contesta con |
|---|---|---|---|
| Cuenta | «¿Con qué cuenta fue?» | Las cuentas posibles (máx. 5) y «Otra» | «con la Nu», «efectivo», «la primera», o un toque |
| Cuenta ambigua | «¿Con cuál?» | Las coincidencias | «la azul», «débito» |
| Categoría | «¿De qué categoría?» | 5 sugeridas + «Por clasificar» | «gasolina», «por clasificar» |
| Monto | «¿De cuánto fue?» o «¿Cuánto fue: $250 o $2.50?» | Las lecturas | «doscientos cincuenta» |
| Quién pagó | «¿Quién pagó?» | Miembros del libro | «Alex» |
| Libro | «¿En cuál libro?» | Libros con escritura | nombre del libro |
| Fecha | «¿Qué día fue?» | Hoy, ayer, antier, «Otro día» | «ayer», «el lunes» |
| Confirmar | «Revisa y toca Guardar.» | Guardar todo | «guardar», «listo» (llevan el foco al botón; **no guardan**) |
| Cerrar | — | — | «cancelar», «ya» |

**Comandos de voz permitidos (lista cerrada):** *guardar*, *guarda*, *guardar todo*, *listo* y *confirmar* (**no guardan**: llevan el foco al botón «Guardar todo» y avisan «Revisa y toca Guardar»; **el guardado exige siempre un toque**, decisión del dueño del 11/dic/2026, sin importar si hay avisos), *cancelar* (el «ya» suelto ya no cancela: es una palabra de uso común), *quita el segundo*, *deshacer* (**no anula**: lleva el foco al botón «Deshacer lo último»; el contraasiento exige el toque, igual que «guardar»), *cámbialo a ayer*, *el segundo es en efectivo*, *borra el último gasto*. **«Guardar» dicho en voz no guarda ni salta los avisos de monto atípico ni duplicado ni el de límite de tarjeta**; la voz no autoriza (D8) lo que pide un toque deliberado.

**Lo que dice la pantalla puede llevar cifras y nombres** (es la pantalla del dueño de los datos, con los montos ocultos cuando corresponde); **lo que dice la voz, no** (5.3).

### 5.2 Las preguntas no se guardan

Ni la pregunta ni la respuesta se escriben en ningún registro. El estado de la conversación vive en memoria de la pantalla (un `Notifier` que se descarta al salir) y **no** se restaura tras cerrar la app (no usa `RestorationMixin`, y la pantalla se marca sin capturas).

### 5.3 Respuestas en voz: frases fijas (D6)

**Solo si la persona lo activó** (preferencia por persona, apagada por omisión, como `leerEnVozAlta`, `voz.dart:164-176`; en Ajustes › Voz, un interruptor propio «Leer las preguntas del registro por voz»). Se habla con el motor ya construido (`MotorDeVoz.hablar`, `motor.dart:358`), que necesita **un valor nuevo `UsoVoz.finanzas`** (`tipos.dart:20`; lo pide a quien dirige ese paquete: sección 12).

**La voz no dice nunca:** cifras ni números en palabras, comercios, cuentas, bancos, nombres de personas ni categorías. **Garantía por construcción:** la función de voz recibe un `enum FraseFija`, **no un texto**: no hay forma de pasarle una cifra. El texto hablado de cada valor está en el código, fijo.

| Clave | Se dice |
|---|---|
| `escuchando` | «Te escucho.» |
| `reviseYGuarda` | «Entendí tus movimientos. Revisa y guarda.» |
| `preguntaMonto` | «Necesito saber cuánto fue.» |
| `preguntaCuenta` | «¿Con qué cuenta?» |
| `preguntaCategoria` | «¿De qué categoría?» |
| `preguntaQuienPago` | «¿Quién pagó?» |
| `preguntaLibro` | «¿En cuál libro?» |
| `preguntaFecha` | «¿Qué día fue?» |
| `revisaCampoAmbar` | «Revisa lo que está en amarillo.» |
| `noEntendi` | «No te entendí. Intenta otra vez.» |
| `guardado` | «Listo, guardado.» |
| `sinSenal` | «Guardado en el teléfono. Se sube cuando vuelva la señal.» |
| `noCabeEnTarjeta` | «Esa compra no cabe en la tarjeta.» |
| `esoNoPorVoz` | «Eso todavía no lo registro por voz.» |
| `muchosMovimientos` | «Son muchos a la vez. Dime los primeros.» |

Sin modo Casa, sin tablet pública y sin modo privado de montos activo se omiten **las que anuncian el resultado** (`guardado`, `sinSenal`); con el modo privado activo **no se lee nada** (DISENO_UX_UI.md:309). Nunca por bocinas ni por el puente de casa (D6): esta función **no** llama a `PuenteCasa`.

## 6. Dominio y datos

### 6.1 Qué vive en `paquetes/finanzas_dominio` (Dart puro, centavos, sin `dart:io` ni Flutter)

Carpeta nueva `lib/src/voz/`, exportada por `finanzas_dominio.dart`. Todo es una función o una clase inmutable sin estado global; **ninguna clase retiene el texto dictado ni lo imprime**:

| Pieza | Responsabilidad |
|---|---|
| `numeros_hablados.dart` | Letras y cifras → centavos con confianza (tabla N1 a N17, reglas R1/R2 de `dinero.dart`) |
| `fechas_habladas.dart` | «ayer», «el lunes», «hace tres días»… → `Fecha`, dado `hoy` y el lunes como inicio de semana |
| `lexico.dart` | Verbos, preposiciones, sinónimos base de categorías, apócopes (constantes) |
| `segmentador.dart` | 4.5: segmentos, atributos compartidos, ticket |
| `extractor.dart` | Segmento → `BorradorMovimiento` con `CampoVoz<T>{valor?, confianza, alternativas, posicion}` donde `posicion` es un rango de índices, **no** una subcadena |
| `resolutor.dart` | Borrador + `ContextoDeVoz` (cuentas pagables, árbol de categorías, personas, última cuenta, comercios vistos, `DiccionarioDelHogar`) → ids reales; usa `normalizarTexto` |
| `revision_de_lote.dart` | Lote → avisos: límite de tarjeta (llama a `excesoDeCompras`, `limite_tarjeta.dart`), duplicado, atípico, fecha futura |
| `conversacion.dart` | Estado puro: borradores, cola de preguntas, `responder(...)`, comandos cerrados |
| `frases_fijas.dart` | `enum FraseFija` y su texto hablado (5.3) |
| `alias.dart` | `derivarAlias(texto, posicion)`: devuelve el apodo candidato o `null` si lleva dígitos, más de 4 palabras o más de 40 caracteres |

**API única de entrada:** `InterpreteDeVoz(ctx).interpretar(String texto, {String? preguntaActual}) → ResultadoInterpretacion` (borradores, preguntas, avisos). El `texto` entra, se usa y **no se conserva**.

**Garantías probadas:** `toString()` de todo objeto del paquete no contiene el texto de entrada; los mensajes de `ErrorFinanzas` de voz son constantes (nunca interpolan texto, monto ni comercio); `dart analyze` prohíbe `print` (se agrega la regla `avoid_print` al paquete).

### 6.2 Cómo se conecta con el libro, el límite, la conciliación y la cola

1. **Guardar** = convertir cada `BorradorMovimiento` completo en `Movimiento` con `via = ViaCaptura.voz` y llamar a `agregarMovimientos` **una vez para todo el lote** (`repositorio_supabase.dart:698-736`). Como el servicio actual (`registrarGasto`) recibe **un** origen por llamada, V2 agrega un caso de uso `registrarLoteVoz` en `app/lib/modulos/finanzas/casos_uso/` que arma los movimientos con las **mismas reglas** que `registrarGasto` (permiso, `_quien` y motivo del libro representado, cuenta «Por clasificar», comercio limpio, `grupoId` solo en tickets) y llama al repositorio; no duplica reglas: **extrae** la parte común de `registrarGasto` (`servicio_finanzas.dart:213-272`) a una función compartida y las dos la usan. Lo que se prueba: que el lote y el gasto manual producen **movimientos idénticos** salvo `via`.
2. **Límite de tarjeta (D35, D36).** La revisión del lote (3.5) corre **antes** de habilitar Guardar y **otra vez dentro de `agregarMovimientos`** (`:716-718`), que lanza `ErrorLimiteTarjeta` y **no encola nada** si alguna compra no cabe. Como `agregarMovimientos` revisa todo el lote junto antes de encolar, o se encolan todas o ninguna por esta causa. Si el servidor rechaza una al subir (`FN001`), rige D36 (reintento y, a las 24 h, «Por revisar»). **Ningún camino de voz toca el servidor aparte del repositorio**; no hay forma de saltar la regla.
3. **Conciliación (D36).** Un movimiento de voz es un movimiento normal del libro: entra a la conciliación con el estado de cuenta como cualquier otro (`via = voz` no lo excluye; las importaciones sí quedan fuera de la regla del límite pero eso no cambia). La **fecha** dicha («ayer») es la que cuenta para emparejar. No hay trabajo especial.
4. **Cola sin conexión.** Cada movimiento se encola con su UUID (idempotente) y sube solo (`:719-726`); un doble toque en Guardar **no duplica** (mismo `id` y mismo contenido, `:705-708`). El UUID se genera **al armar la tarjeta**, no al guardar.
5. **Anular** usa `anular`/`deshacer` (contraasiento con motivo). Un lote entero se deshace con un toque.
6. **Bitácora.** Lo de siempre (quién, cuándo, qué, `via`); la función de voz **no escribe** en ella el texto dictado (1).

### 6.3 Roles y permisos (resumen; detalle en 7.2)

El intérprete **solo conoce** las cuentas, libros y personas que la persona **puede usar para escribir** (`librosParaRegistrar`, `hoja_gasto.dart:32-37`; `permiso(libroId)`, `servicio_finanzas.dart:126-137`). Lo que no puede escribir no se ofrece ni se nombra. El **servidor decide siempre** (RLS, D5): la pantalla es solo comodidad.

**Roles que piden confirmación (5.0 ter).** Hoy un movimiento de voz **no** crea estado «pendiente». La regla 7 de 5.2 («quien no tiene permiso de captura dicta un borrador que el titular confirma») **no se implementa en esta tanda**: no se encontró en `servicio_finanzas.dart` un registro de borradores para otra persona. Se anota para el servicio de confirmaciones (pregunta 10).

### 6.4 Tablas y migraciones (descripción; **es otra tanda, no se escribe aquí**)

| Tabla propuesta | Para qué | Notas |
|---|---|---|
| `fin_apodos` | Diccionario del hogar (4.7), compartido por libro | Columnas: `id`, `hogar_id`, `libro_id`, `tipo`, `alias_normalizado`, `destino_id`, `veces`, `actualizado_por`, `actualizado_en`. `CHECK (alias_normalizado ~ '^[^0-9]{1,40}$')` y a lo más 4 palabras. **Sin columna de frase ni de texto libre.** RLS: quien lee el libro lee sus apodos; quien escribe en el libro los escribe. Se borra en cascada con el destino |
| Columna `para_quien` en `fin_movimientos` (si el dueño la quiere, pregunta 4) | Beneficiario como dato propio | Sin ella, se usa la nota |
| Cambio en el límite de «nota» | Ninguno | `_limpio` ya acepta 200 (`servicio_finanzas.dart:203-207`) |

**No hace falta tabla para el reconocimiento ni para el historial de frases**: no existen.

### 6.5 Código en la app (carpetas, propuesta)

`app/lib/modulos/finanzas/voz/` con `reconocedor/` (interfaz y adaptadores), `casos_uso/registrar_lote_voz.dart`, `estado/sesion_voz.dart` (Notifier efímero) y `pantallas/voz/` (pantalla, tarjeta, burbuja, dock, hoja de edición de campo). La **interfaz del reconocedor** es nueva y **distinta de `VozEntrada`** (`voz.dart:27-37`): necesita resultados parciales, modo continuo, exigir local y errores como códigos; el asistente conserva la suya sin cambios.

## 7. Seguridad y privacidad

### 7.1 Lo que se prohíbe, y cómo se hace cumplir

| # | Regla | Cómo se cumple y se prueba |
|---|---|---|
| S1 | **Sin audio guardado ni enviado.** | No se abre ningún `File` de audio; el reconocedor entrega texto. Con `speech_to_text` el audio lo maneja el sistema operativo (por eso la exigencia de reconocimiento local, sección 8). Prueba: revisión de código y prueba de que no hay dependencia de grabación a archivo |
| S2 | **Ninguna frase, texto reconocido, monto ni comercio en registros, errores, avisos ni bitácora de la función.** | (a) `avoid_print` y prohibición de `debugPrint` en `lib/modulos/finanzas/voz/` y en `finanzas_dominio/lib/src/voz/` por una prueba que lee los fuentes; (b) los errores de voz son **códigos** (`CodigoErrorVoz`: `sinPermiso`, `sinModeloLocal`, `sinReconocedor`, `ocupado`, `sinAudio`, `noEntendi`, `tiempo`, `desconocido`); el texto crudo que da el paquete (`errorMsg`) se mapea a un código y se descarta; (c) `toString` redactado; (d) una prueba **inyecta una frase centinela** («centinela quinientos pesos soriana») y verifica que no aparece en ningún `debugPrint` capturado, ni en un `ErrorFinanzas`, ni en un aviso, ni en un registro de la bitácora, ni en el `toString` de ningún estado |
| S3 | **Los avisos y notificaciones de la función no llevan nada.** | No hay notificaciones de voz. Los avisos de límite y de conciliación conservan sus frases fijas de D36 |
| S4 | **El texto dictado no sale del teléfono.** | No hay llamada de red en el paquete de voz; el único tráfico es el del repositorio al subir el **movimiento confirmado**. Prueba: el paquete `finanzas_dominio` no importa nada de red (ya lo comprueba `arquitectura_estado_cuenta_test.dart` para PDF; se agrega la misma para `voz/`) |
| S5 | **La frase no pasa por el asistente ni su historial.** | La pantalla no usa `vozEntradaProvider` ni el panel de conversación; la herramienta de GRAVITY solo abre la pantalla |
| S6 | **El campo de escribir no aprende de la persona.** | `enableSuggestions: false`, `autocorrect: false`, `enableIMEPersonalizedLearning: false` (campos de `TextField` en Flutter; se confirman al compilar), sin autocompletado, sin portapapeles al pegar la frase |
| S7 | **Sin capturas ni vista previa de apps recientes.** | `PantallaSegura` como el resto de los registros (`registro_rapido.dart:36-40`; FLAG_SECURE, I11) |
| S8 | **Lo que se muestra con los montos ocultos se oculta.** | `montosOcultosProvider`: en la tarjeta, la burbuja «Tú» y el monto en letra |
| S9 | **Lo aprendido no lleva datos.** | `alias` sin dígitos y de hasta 4 palabras (4.7); prueba con las 8 frases de la tabla de abajo |

### 7.2 Roles y casos especiales

| Caso | Regla |
|---|---|
| **Dueño y pareja (co-administrador)** | Todo lo de los libros donde escriben (D5, D19) |
| **Familiar** | Solo si tiene Finanzas y permiso de escritura en algún libro (`puedeRegistrarEn`); los libros salen de `librosParaRegistrar` |
| **Cuidadora y hermana (cuidador)** | Registran **solo gastos de cuidado** desde su pantalla de Cuidados, que **no** es esta; y Cuidados está desconectado (D32). La pantalla de voz **no se ofrece** al rol cuidador |
| **Cuenta maestra no dueña** | Solo lectura total: la opción no aparece (D19) |
| **Persona bajo cuidado** | No usa la app (D5) |
| **Papá desconectado (D32)** | El libro de Papá, sus cuentas, albaceas y la palabra «papá» como destino **no se ofrecen** mientras el interruptor esté apagado; la lista de cuentas del intérprete se arma **sin** ellas. Al reactivarlo, vuelven |
| **Libro de Papá reactivado** | Cada movimiento pide **motivo** y va en nombre del titular (`_quien`, `servicio_finanzas.dart:186-201`): la voz pide el motivo con una pregunta más antes de poder guardar |
| **Tablet pública y modo Casa** | Sin registro financiero y **sin micrófono ni voz de salida** (respuesta del dueño, 11/dic/2026: la tablet pública no; la tablet personal sí, con la misma puerta estricta del teléfono); se descarta lo no guardado al vencer los 2 minutos (D14) |
| **Teléfono perdido o bloqueado** | Mismo bloqueo que el resto de Finanzas (PIN/huella); el reconocimiento no funciona sin la sesión abierta |
| **Otras personas escuchando** | El micrófono recoge a quien esté cerca: la voz **no identifica** a nadie (D5); quien tiene la sesión es quien registra. El aviso «Lo que digas aquí lo puede oír quien esté cerca» sale **la primera vez** |

### 7.3 Códigos de error (sin texto)

`CodigoErrorVoz` cierra el conjunto; la pantalla muestra el mensaje fijo de cada uno. Nunca se interpola una frase. El mapeo de los errores del plugin (`error_audio_error`, `error_network`, `error_no_match`, `error_language_unavailable`, `error_language_not_supported`, `error_busy`, `error_permission`, etc., **[leído en el paquete]** `SpeechToTextPlugin.kt:754-780`) a estos códigos se prueba con una tabla; `error_network` o `error_server` con el reconocimiento exigido local **significan que algo salió del modo local** y se tratan como `sinModeloLocal`, nunca se reintenta con red.

## 8. Reconocimiento sin conexión: qué se verificó y qué no

**Pregunta.** ¿Permite `speech_to_text` 7.5.0 **exigir** el reconocimiento sin conexión en Android? **Respuesta corta: no, no con garantía.** Hay una opción para pedirlo, pero el código del paquete **cambia en silencio al reconocedor normal** cuando no puede cumplirla, y no hay una llamada que diga «el modelo de español sin conexión está instalado» en todas las versiones de Android.

### 8.1 Evidencia **[leído en el paquete]**

(`speech_to_text-7.5.0/android/src/main/kotlin/com/csdcorp/speech_to_text/SpeechToTextPlugin.kt`; la opción de Dart es `SpeechListenOptions(onDevice: true)`, ejemplo en `example/lib/main.dart:397-402`.)

| # | Hecho | Dónde |
|---|---|---|
| E1 | La documentación de Dart dice: *«if true the listen attempts to recognize locally with speech never leaving the device. If it cannot do this the listen attempt will fail»* | `lib/speech_to_text.dart:425-428` |
| E2 | **El código no cumple lo que dice la documentación.** El reconocedor local solo se crea si el Android es 12 (API 31) o mayor **y** `isOnDeviceRecognitionAvailable` es verdadero; **si no, el `else` crea el reconocedor normal** (`createSpeechRecognizer`) sin avisar ni fallar | `:623-636` |
| E3 | En Android menor de 12 (`minSdkForOnDeviceSpeechSupport = 31`, `:102`) lo único que hace `onDevice` es agregar `EXTRA_PREFER_OFFLINE`, que es una **preferencia**, no una exigencia, y el reconocedor puede ignorarla | `:687-689` |
| E4 | **Fallo de caché del intent:** `createRecognizer` arma el intent con `onDevice = false` (`:650`) y `setupRecognizerIntent` solo lo rearma si cambian idioma, resultados parciales, modo o pausa, **no** si cambia `onDevice` (`:656-661`). Si coinciden con la primera construcción (p. ej. el idioma del teléfono ya es es-MX), el intent se queda **sin** `EXTRA_PREFER_OFFLINE` | `:650`, `:654-661`, `:687-689` |
| E5 | `locales()` solo reporta los idiomas **instalados sin conexión** en Android 13 (API 33) o mayor **con** el permiso de micrófono ya concedido (`:373-386`). En Android menor, devuelve la lista de la app de Google (`:394-402`), que incluye idiomas de red. Además **no contesta nunca** si el reconocedor local no está disponible (`:374`, sin `else`) ni si `checkRecognitionSupport` da error (`:388-391`): la llamada de Dart **se queda esperando** | `:366-402` |
| E6 | `initialize()` solo comprueba que haya **algún** reconocedor (de red o local), no que sea local | `:526-540` |
| E7 | El error `error_language_unavailable` / `error_language_not_supported` existe (`:771-772`) y puede ayudar a detectar el modelo faltante **al intentar escuchar**, no antes | `:754-780` |
| E8 | El README del paquete, para el caso en que no funciona, dice instalar el idioma en *Settings › Voice › Languages › Offline speech recognition* (de la app de Google) | `README.md:486` |

### 8.2 Qué se concluye

1. **No hay forma, con solo este paquete, de garantizar en todo teléfono que el audio no sale.** En un Android 12 o 13 con el reconocedor local de Google instalado y el idioma bajado, `onDevice: true` **sí** usa el reconocedor local (E2). Si falta cualquier condición, **cae en silencio** al de red (E2, E3).
2. **Lo que sí se puede hacer sin cambiar el paquete** (se propone como **puerta de entrada**, 8.4): solo ofrecer el micrófono cuando se cumpla *todo*: Android ≥ 13, permiso concedido, `isOnDevice` vía `locales()` **con tiempo máximo** (E5) incluyendo `es_MX` (o `es-419`/`es_ES` si el dueño lo acepta) y, en cada escucha, `onDevice: true`. Y **prueba de piso en el A52** (V0).
3. **Si el A52 no cumple** (Android menor de 13, o el reconocedor local no tiene español de México): el micrófono **no se ofrece** y la pantalla funciona por texto hasta decidir la alternativa (8.6).
4. **Del A52 no consta en el repositorio qué versión de Android tiene.** Hay que leerla (`adb shell getprop ro.build.version.sdk`) en V0. No se afirma aquí.

### 8.3 Lo que **no** se pudo verificar en esta sesión **[sin verificar]**

| # | Qué falta | Cómo comprobarlo (V0) |
|---|---|---|
| X1 | Versión de Android del Galaxy A52 de pruebas | `adb shell getprop ro.build.version.release` y `ro.build.version.sdk` |
| X2 | Que el A52 tenga el reconocedor local con **español (México)** instalado y que `locales()` lo liste | Pantalla de sondeo en modo desarrollador (solo códigos, sin frases) que imprime la lista de `locales()` con tiempo máximo |
| X3 | Que con el **modo avión** y `onDevice: true` se reconozca una frase | Hablar con el avión puesto: si reconoce, el audio es local (condición necesaria). Si da `error_network`, no hay modelo local |
| X4 | Que **no salga tráfico** mientras se reconoce (prueba fuerte, no solo el avión) | Con red y la pantalla de «Uso de datos» del sistema: el consumo de la app y de la app de Google no debe subir durante 20 frases; si es posible, `adb shell dumpsys netstats` antes y después |
| X5 | Calidad con números y modismos («mil quinientos», «lucas», «varos», «doscientos y medio») | Lista fija de 40 frases de prueba (sin cifras reales) y tasa de aciertos en el A52 |
| X6 | Si re-armar el reconocedor entre frases (modo continuo) hace sonar el «bip» del sistema y cuántas frases pierde | Escuchar 10 frases seguidas y anotar |
| X7 | Los pasos **exactos** para instalar el español sin conexión en el A52 (marca y versión de Android) | Registrarlos con capturas **sin cifras**; esos pasos son el texto de la tarjeta «Sin modelo sin conexión» |
| X8 | Que `SpeechListenOptions(onDevice: true)` exista como se usa en la versión fija 7.5.0 | Se vio usado en el ejemplo del paquete (`example/lib/main.dart:397-402`); se confirma al compilar |

### 8.4 La puerta de entrada (`comprobar()`)

Se ejecuta al abrir la pantalla y al volver a ella; **no pide permisos ni abre el micrófono**:

1. Plataforma Android; si no (Windows, web, iOS): `noDisponibleAqui` → solo texto.
2. Android < 13 (API < 33): `sinModeloLocal` con el texto «Necesito Android 13 o más para reconocer tu voz sin conexión» (a menos que V0 muestre otra cosa en el A52).
3. Sin permiso del micrófono: **todavía no se pide**; `listoPeroSinPermiso`. En 8.1 E5, `locales()` solo es fiable con permiso: se pide **al primer toque en el micrófono**, y, **antes** de escuchar, se llama `locales()` (con tiempo máximo de 2 s: sin respuesta = `sinModeloLocal`).
4. `es_MX` ausente de las locales **sin conexión**: `sinModeloLocal` con los pasos de X7.
5. Todo bien: `listo`.
6. **En cada escucha** se pasa `onDevice: true`. Si llega `error_network`, `error_server` o `error_language_unavailable`, se detiene, se marca `sinModeloLocal` y la pantalla cambia al estado de 3.2; **no se reintenta con red**.

El texto de la tarjeta de «Sin modelo» queda en `finanzas/voz/` como constante; no lleva nada de la persona.

**Nota (11/dic/2026, decisión del dueño): la versión de Android.** El paso 2 lee la API por un canal nativo mínimo, de solo lectura y sin paquete ni permiso nuevo: `gravity/plataforma`, método `sdkInt` (devuelve `Build.VERSION.SDK_INT`; cualquier otro método responde `notImplemented`). Está en `MainActivity.kt` junto a los canales de pantalla segura y pantalla encendida; el lado Dart es `sdkDeAndroidPorCanal()`. Si el canal falla o devuelve `null`, la puerta queda cerrada (`versionDesconocida`). Pruebas Dart con el canal simulado en `app/test/nucleo/plataforma/canal_plataforma_test.dart`; el Kotlin lo compila el CI de Android. Esto no enciende el dictado: `dictadoAprobadoPorV0Provider` sigue en `false` hasta la prueba de piso en el A52.

### 8.5 La alternativa A: `speech_to_text` con puerta estricta (propuesta principal)

| | |
|---|---|
| Costo | Cero paquetes nuevos; solo código en `app/lib/modulos/finanzas/voz/reconocedor/` |
| Riesgo | Depende de que el A52 pase X1 a X4; E2 a E5 son comportamientos del paquete que no se pueden cambiar; **cada versión de Android o de Google puede cambiar el comportamiento** |
| Plataformas | Solo Android |
| Mitigación | La puerta (8.4), el mapeo de errores (7.3) y la **prueba de piso repetible** (V0) cada vez que se actualice el paquete o el sistema |

### 8.6 La alternativa B: reconocimiento local propio con `sherpa_onnx` (ya en el proyecto)

`sherpa_onnx` 2.0.1 ya es una dependencia aprobada (`app/pubspec.yaml:95`; síntesis de voz, fuente B del motor) y su paquete también incluye **reconocimiento** (`lib/src/online_recognizer.dart`, `offline_recognizer.dart`; el segundo lista Whisper, Paraformer, SenseVoice, Moonshine y otros modelos). **[Leído en el paquete 2.0.1; no ejecutado.]**

| | |
|---|---|
| Qué garantiza | **El audio nunca sale**: el motor y el modelo corren dentro de la app; no hay reconocedor del sistema al que caer |
| Qué hace falta | (1) **Un paquete de captura de micrófono** que hoy **no está** en `pubspec.yaml` (p. ej. `record`): **dependencia nueva, la aprueba el dueño**; (2) un **modelo de español** descargable con el gestor de descargas del motor de voz (sección 4.2.2 de `fase-8-motor-de-voz.md`: huella, Wi-Fi, instalación atómica) o dentro del APK; (3) detección de fin de frase (`lib/src/vad.dart` existe en el paquete) para armar la lista por segmentos |
| Qué **no** está verificado **[sin verificar]** | Que exista un modelo **de español** con licencia que lo permita y calidad suficiente para números y modismos mexicanos; su **tamaño** (se estima en decenas o centenas de MB y se mide); su **velocidad** en el A52 (RTF) y que dé resultados parciales (un modelo «en línea» da parciales; uno «fuera de línea» como Whisper reconoce por segmento, no por palabra); si las palabras sugeridas (`hotwordsFile`, `offline_recognizer.dart:304`) aplican a ese modelo para dar prioridad a los apodos del hogar |
| Ventajas extra | **Funcionaría en Windows** (el mismo código, otro micrófono) y la tablet; las palabras del diccionario del hogar pueden pasar al reconocedor |
| Costo de trabajo | Alto: captura, VAD, descarga y gestión del modelo, pruebas en el A52 y la laptop. Es una etapa propia, **V0b**, que solo se abre si V0 falla o si el dueño prefiere garantía total |

### 8.7 Otras vías (solo mencionadas)

- **Vosk** (modelo pequeño de español de unos 39 MB, Apache 2.0, según `ESTRUCTURA_APP_PRESUPUESTO_SEMANAL.md:3165`): **[sin verificar]**; no hay plugin en el proyecto y se sumaría un tercer motor. No se recomienda frente a `sherpa_onnx`, que ya está aprobado.
- **Reconocimiento del sistema de Windows**: `speech_to_text_windows` está en borrador y el reconocimiento de Windows puede usar la nube según la configuración del usuario; no se ofrece.

### 8.8 Recomendación

**Hacer primero V0 con la alternativa A** (un día de trabajo del dueño con el A52). Si X1 a X4 pasan: se sigue con A y el dueño decide si acepta que dependa del sistema. **Si no pasan, o si el dueño prefiere garantía**: abrir V0b (alternativa B). La pregunta 2 pide su decisión sobre el paquete de captura **antes** de que se necesite.

## 9. Pruebas

Convenciones: dominio con `dart test` en `paquetes/finanzas_dominio`; app con `flutter test` en `app/`; los datos de prueba son los inventados de 4.5; **las pruebas de privacidad inyectan una frase centinela** y la buscan en todo lo capturable. Las pruebas que dependen de un teléfono son de V0 y las hace el dueño.

| # | Grupo | Prueba | Resultado esperado |
|---|---|---|---|
| 1 | Números | N1 a N17 de 4.2 | Cada fila con su monto en centavos y su confianza |
| 2 | Números | Propiedad: para todo entero de 1 a 100,000 pesos, la forma hablada → número → igual | Sin diferencias |
| 3 | Números | Pares confundibles: «quince» y «cincuenta» dan 1500 y 5000 | Sin mezcla |
| 4 | Fechas | Tabla de 4.4 con hoy = vie 11/dic/2026 | Cada fila con su fecha; «el viernes» da 4/dic con ámbar |
| 5 | Fechas | Cambio de mes y de año (hoy = 2/ene/2027, «el 30» y «ayer») | 30/dic/2026 y 1/ene/2027 |
| 6 | Fechas | La semana empieza el lunes | «el lunes» nunca devuelve un domingo |
| 7 | Frases | F1 a F24 de 4.5 | Cada una con su resultado exacto |
| 8 | Segmentación | La «y» de «cuarenta y cinco» no corta; la de «cuarenta y cinco y ochenta» sí | Dos montos |
| 9 | Segmentación | Atributo compartido al final se aplica a todos los segmentos sin cuenta propia | Verificado en F3 y F4 |
| 10 | Segmentación | Más de 8 montos | Solo 8 y la frase fija `muchosMovimientos` |
| 11 | Ticket | F5 | Un `grupoId`, dos líneas, total 92000, líneas sumando |
| 12 | Resolución | Apodo «la azul» → cuenta correcta; «la BBVA» → pregunta | F10, F11 |
| 13 | Resolución | Cuenta de un libro sin permiso de escritura | Tratada como desconocida y **sin revelar su nombre** |
| 14 | Resolución | «Pagó Alex» donde Alex no es miembro del libro | Pregunta de quién pagó |
| 15 | Resolución | Libro de Papá desconectado: «para papá» y sus cuentas | Ni se resuelven ni se ofrecen |
| 16 | Ambigüedad | Solo se pregunta lo faltante; lo `probable` no interrumpe | F2 y F8 sin pregunta; F9 con una sola |
| 17 | Ambigüedad | Orden fijo de preguntas (monto → cuenta → libro → quién pagó → categoría → fecha) | Respetado |
| 18 | Conversación | Responder «con la Nu», «efectivo», «la primera», «ayer» | La tarjeta se completa; no se pide otra vez |
| 19 | Conversación | Comando «guardar» / «guarda todo» / «listo» (con o sin avisos) | **Nunca guarda**; el foco va al botón y se pide el toque (decisión del dueño, 11/dic/2026) |
| 20 | Conversación | Comando «borra el último gasto» | Propone anular solo el último de la persona en esta sesión; contraasiento al confirmar |
| 21 | Límite | Dos compras que caben solas y no juntas con la misma tarjeta | La segunda marcada «No cabe»; Guardar todo deshabilitado |
| 22 | Límite | Un abono previo levanta el bloqueo | Se puede guardar |
| 23 | Límite | Sin límite definido | Nada se bloquea |
| 24 | Límite | `agregarMovimientos` con un lote donde una no cabe | `ErrorLimiteTarjeta`; **nada** encolado |
| 25 | Límite | Importaciones, pagos y anulaciones | No se bloquean |
| 26 | Cola | Guardar sin conexión | Mensaje «Guardado en el teléfono…» y los movimientos en cola con `via = voz` |
| 27 | Cola | Doble toque en Guardar todo | Sin duplicados (mismos UUID) |
| 28 | Cola | Servidor rechaza uno con `FN001` al subir | Conserva el comportamiento de D36 (reintento y «Por revisar» a las 24 h) |
| 29 | Libro | Lote de voz y gasto manual con los mismos datos | Movimientos idénticos salvo `via` |
| 30 | Libro | Deshacer un lote | Un contraasiento por movimiento, con motivo; nada borrado |
| 31 | Libro | Libro representado | Pide motivo antes de guardar y registra `enNombreDe` |
| 32 | Conciliación | Movimiento de voz con fecha «ayer» | Se empareja por esa fecha |
| 33 | Privacidad | **Frase centinela** en todo el recorrido (reconocer, interpretar, preguntar, guardar, error) | No aparece en `debugPrint`, `ErrorFinanzas`, avisos, bitácora, `toString` de estados ni nombres de archivo |
| 34 | Privacidad | Fuentes de `voz/` en el dominio y en la app | Sin `print`, sin `debugPrint`, sin importar red |
| 35 | Privacidad | Errores del reconocedor | Mapeo completo a `CodigoErrorVoz`; ninguno interpola texto |
| 36 | Privacidad | Salir de la pantalla y volver | La lista y la burbuja «Tú» no sobreviven; sin restauración de estado |
| 37 | Privacidad | Con los montos ocultos | Tarjetas, monto en letra y burbuja «Tú» ocultos |
| 38 | Privacidad | Campo de escribir | `enableSuggestions`, `autocorrect` y aprendizaje del teclado apagados |
| 39 | Privacidad | Voz de salida | Cada `FraseFija` sin dígitos, sin números en palabras y sin `$`; la función de voz **no acepta texto**, solo el `enum` |
| 40 | Privacidad | Modo privado, modo Casa y tablet pública | No se habla nada |
| 41 | Aprendizaje | Corregir categoría de «pan» | Ofrece «Recordaré…» con *Deshacer*; guarda solo alias, tipo, destino, libro |
| 42 | Aprendizaje | Corregir monto o fecha | No aprende nada |
| 43 | Aprendizaje | Ocho expresiones: con dígito, de 5 palabras, de 41 caracteres, vacía, con monto («cien de gasolina»), con fecha, frase completa, con nombre de comercio y monto | **No** se guarda ninguna; la que cumple (≤ 4 palabras, sin dígitos) sí |
| 44 | Aprendizaje | Borrar un apodo y «Borrar todo lo aprendido» | Efectivo y definitivo |
| 45 | Aprendizaje | Apodo de un libro privado | No se resuelve para quien no ve ese libro (D19) |
| 46 | Reconocimiento | Puerta de entrada con un reconocedor falso: Android 12, sin permiso, sin es-MX, `locales()` colgado | Cada caso da el código y el estado correctos; el colgado vence a los 2 s |
| 47 | Reconocimiento | Llegan `error_network` / `error_server` con local exigido | `sinModeloLocal`; **no** se reintenta |
| 48 | Reconocimiento | En Windows, web, iOS | Sin botón de micrófono; sí «Escribir» |
| 49 | Roles | Cuenta maestra no dueña | La opción no aparece |
| 50 | Roles | Cuidador, familiar sin Finanzas | La opción no aparece |
| 51 | Roles | Pareja en el libro de él o ella, y en el compartido | Solo los libros con escritura; el servidor repite la regla |
| 52 | Roles | Tablet pública con PIN | Micrófono sí, voz de salida no, lo no guardado se descarta |
| 53 | Accesibilidad | 4 estilos × letra 1.0 y 2.0 en 360 dp × 5 estados (3.7) | Cero desbordes; acciones visibles; ningún estado solo por color |
| 54 | Accesibilidad | Lector de pantalla | Cada tarjeta se lee como una frase («Gasto de ciento cincuenta pesos, transporte, combustible, cuenta Nu, hoy. Revisa la cuenta»); el monto en letra se anuncia |
| 55 | Accesibilidad | Objetivos táctiles | ≥ 48 dp en todos; micrófono ≥ 72 |
| 56 | Accesibilidad | «Reducir movimiento» del sistema | El micrófono no pulsa |
| 57 | UX | Registro de una frase simple | De abrir a guardar en menos de 10 s en el A52 (V0/V5) |
| 58 | UX | La opción de voz es la primera del (+) y las hojas manuales siguen funcionando | Pruebas existentes de `HojaRegistrarGasto` e `HojaIngresoExtra` en verde, sin cambios |
| 59 | Dispositivo (V0) | X1 a X7 de 8.3 | Anotados por el dueño |
| 60 | Dispositivo (V0) | 40 frases de piso en el A52 con modo avión | Tasa de aciertos y lista de lo que falla |

## 10. Paquetes de trabajo

Cada paquete tiene un agente dueño. **Nadie hace commit** (lo integra el arquitecto). Las dependencias van entre paréntesis.

| Etapa | Qué | Dueño | Depende de | Hecho cuando |
|---|---|---|---|---|
| **V0** | **Prueba de piso del reconocimiento sin conexión en el A52.** Una pantalla de sondeo en modo desarrollador que solo muestra códigos y la lista de `locales()` (sin frases, sin registros), las 40 frases de piso, el modo avión y el tráfico (X1 a X8). El dueño la corre y reporta. **Decide A o B** | `asistente` (voz) con `plataforma` (permisos y compilación) | Nada | Informe de X1 a X8 firmado por el dueño; decisión A, B o «solo texto por ahora» |
| **V0b** | *(solo si V0 falla o el dueño prefiere garantía total)* Reconocimiento local propio con `sherpa_onnx`: paquete de captura, modelo, VAD, descarga | `asistente` | V0; aprobación del dueño del paquete nuevo | Pasa 59 y 60 con el reconocedor propio |
| **V1** | **Dominio** `finanzas_dominio/lib/src/voz/`: números, fechas, léxico, segmentador, extractor, resolutor, revisión de lote, conversación, frases fijas, alias. Pruebas 1 a 20, 21 a 25 (parte de dominio), 34, 39 (dominio), 41 a 45 (dominio) | `finanzas` | Nada (en paralelo con V0) | `dart test` en verde en `paquetes/finanzas_dominio`; `dart analyze` limpio |
| **V2** | **Pantalla**: opción en el (+), pantalla completa, tarjetas, línea de tiempo, edición de un campo, deshacer, escribir, aviso de límite, estados de 3.2, `registrarLoteVoz` y extracción de la parte común de `registrarGasto`; interfaz del reconocedor, adaptador A con la puerta (8.4) y reconocedor falso. Pruebas 24 a 38, 46 a 58 | `finanzas` con `diseno` (tarjeta, burbuja, dock, tokens y contraste en los cuatro estilos) | V1; y V0 para encender el micrófono real | `flutter analyze` y `flutter test` en verde; capturas de los cuatro estilos a 360 dp y letra 2.0 para el dueño |
| **V3** | **Conversación y voz de salida**: turnos con botones y respuesta hablada, comandos cerrados, `UsoVoz.finanzas`, las 15 frases fijas, preferencia y ajuste | `finanzas` con `asistente` (motor de voz) | V2 | Pruebas 18 a 20, 39, 40 en verde; el dueño oye las frases en el A52 |
| **V4** | **Aprendizaje y diccionario**: «Recordaré…», Ajustes › Finanzas › Voz y apodos, almacenamiento local cifrado. **Aparte (otra tanda):** tabla `fin_apodos` con su RLS | `finanzas` (local); `backend` (migración, otra tanda) | V2 | Pruebas 41 a 45 en verde; la migración, en su propia tanda |
| **V5** | **Revisión de calidad**: privacidad (33 a 40 con revisión de código a mano), roles (49 a 52), accesibilidad (53 a 56), medición de las 10 s (57) y de los ámbares reales en el A52; informe en `docs/revisiones/` | `calidad` | V2, V3 y V4 | Cero bloqueantes y cero importantes abiertos; el dueño prueba 40 frases reales **sin pasarme cifras** |

**Orden.** V0 y V1 **en paralelo** desde el día uno; V2 empieza al terminar V1 (el modo «Escribir» no necesita V0); V3 y V4 pueden ir en paralelo tras V2; V5 cierra. **Compuerta:** el micrófono real no se enciende para el dueño hasta que V0 lo apruebe.

## 11. Riesgos

| # | Riesgo | Efecto | Mitigación |
|---|---|---|---|
| R1 | `speech_to_text` cae en silencio al reconocedor de red (E2, E3, E4) | El audio podría salir; incumple D3 y la decisión del dueño | Puerta estricta (8.4), `onDevice: true` en cada escucha, `error_network` = parar (7.3), V0 en el A52 y **repetirla tras cada actualización del paquete o de Android**; alternativa B lista |
| R2 | `locales()` se cuelga (E5) | La pantalla se queda en «Revisando» | Tiempo máximo de 2 s → `sinModeloLocal` |
| R3 | El A52 tiene Android menor de 13 o no tiene español de México sin conexión | No hay micrófono hasta decidir | Texto como respaldo desde el primer día; alternativa B |
| R4 | El reconocimiento entiende mal números o modismos («lucas», «varos») | Montos equivocados | Monto en grande y en letra, atípico, segunda confirmación; nunca se guarda sin pulsar; V0 mide el acierto |
| R5 | Modo continuo hace «bip» y pierde palabras entre frases | Mala experiencia | Probar en V0 (X6); si es grave, una frase por toque como hoy en el asistente (`voz.dart:57-82`) y la lista sigue creciendo por frase |
| R6 | Ambigüedad de «y» y de orden (monto/concepto) | Segmentos mal armados | Cada tarjeta se edita con un toque; ante duda se baja a `dudosa` y se pregunta; 24 frases y propiedades en V1 |
| R7 | Alguien conecta el dictado al chat de GRAVITY por comodidad | El dinero llegaría al modelo en la nube (D3) | Regla S5 y la prueba 34 (sin importar `vozEntradaProvider` ni el panel de conversación) |
| R8 | El diccionario aprende datos sensibles sin querer | Fuga de montos o frases en el servidor | Alias sin dígitos, ≤ 4 palabras, CHECK en la base, lista de 8 casos negativos (prueba 43) |
| R9 | «Para quién» sin campo propio | Dato de baja calidad en la nota | Pregunta 4; se anota «Para: X» con límite y sin dígitos |
| R10 | Voz de salida cerca de otras personas | Privacidad | Apagada por omisión; sin cifras ni nombres; apagada en tablet pública y modo privado |
| R11 | Lotes grandes con varias tarjetas y una no cabe | Frustración | Se marca cuál y por qué (sin cifras); se puede quitar o cambiar cuenta; Registrar pago |
| R12 | Duplicar reglas de `registrarGasto` | Se desincronizan | Se extrae la parte común (6.2) y la prueba 29 las compara |
| R13 | Nada de esto se ha probado en el A52 ni en la laptop | Sorpresas | V0, V2 y V5 en el aparato; mientras tanto todo está «sin probar en dispositivo» |

## 12. Lo que se pide a otras áreas (para el reporte del arquitecto)

- **`asistente` (motor de voz):** agregar `UsoVoz.finanzas` en `app/lib/modulos/gravity/voz/tipos.dart:20`; V0 y, si se abre, V0b; una interfaz de reconocedor con parciales (sin tocar `VozEntrada`, que el asistente usa).
- **`diseno`:** tarjeta de movimiento con campos tocables, burbuja, dock con micrófono, estados ámbar/rojo con texto e icono, y contraste en los cuatro estilos (3.7).
- **`backend`** (otra tanda, no ahora): tabla `fin_apodos` con RLS y el `CHECK` de 6.4; y, si el dueño responde que sí a la pregunta 4, la columna `para_quien`.
- **`plataforma`:** compilación y permiso en V0; dependencia nueva solo si el dueño aprueba V0b (paquete de captura).
- **`calidad`:** V5.
- **Documentos para el arquitecto:** `docs/ROADMAP.md` y `docs/DECISIONES.md` **no se tocaron**; las decisiones de la sección 13 son propuestas.

## 13. Preguntas para el dueño (con mi recomendación)

1. **Dónde vive.** ¿«Registrar por voz» como **primera opción del (+)** y de Finanzas, con **Gasto**, **Ingreso extra** y el **recibo** como opciones manuales que siguen (3.1, opción B)? **Recomiendo que sí**: no rompe nada y la voz tiene respaldo manual.
2. **Reconocimiento sin conexión.** `speech_to_text` 7.5.0 **no puede exigirlo** (sección 8). ¿Autorizas **V0** (probar en tu A52, con modo avión) y, **si falla**, abrir **V0b** con `sherpa_onnx` para reconocer, lo que traería **un paquete nuevo de captura de micrófono** y la descarga de un modelo de español? **Recomiendo V0 ya, V0b solo si falla.** Mientras tanto, la pantalla funciona escribiendo.
3. **Escribir la frase como respaldo y para la laptop.** ¿Aceptas «Escribir una frase» (mismo intérprete, sin micrófono) en la laptop y como respaldo del teléfono? **Recomiendo que sí.** No sustituye el micrófono; en Windows hoy es lo único posible.
4. **«Para quién».** El libro no tiene ese campo. ¿Lo guardo **en la nota como «Para: Mateo»** (rápido, sin migración) o quieres un **campo propio** (otra tanda, sirve para reportes por persona)? **Recomiendo la nota ahora y el campo después si lo usas.**
5. **El concepto dicho** («tortillas»). ¿Guardo la palabra de concepto (≤ 40 caracteres, sin dígitos) como **nota** del movimiento, o solo la categoría? **Recomiendo solo la categoría** (el movimiento ya dice «Panadería y tortillería»); la nota queda para «Para: …».
6. **Apodos del hogar:** ¿**por libro** (como pide D19: un apodo de un libro privado no se ve en otro) y **locales al principio**, sincronizados después con una tabla (otra tanda)? Pediste «por hogar»; **recomiendo por libro** porque la regla de permisos lo exige.
7. **Voz de salida:** ¿se activa por omisión? **Recomiendo apagada** (como «Leer las respuestas en voz alta») y solo con las **15 frases fijas** de 5.3, **sin** cifras, cuentas, nombres ni categorías; en tablet pública y modo privado, **silencio**. ¿Quieres otra frase?
8. **Umbrales:** monto atípico (5× el percentil 90 de 90 días; sin historial, $5,000) y duplicado (mismo libro, cuenta, categoría y monto en 10 minutos). ¿Los ajusto? **Recomiendo dejarlos editables en Ajustes y empezar con estos.**
9. **Tablet pública «Hogar»:** con nombre + PIN, ¿permites micrófono? **Recomiendo que sí, sin voz de salida y descartando lo no guardado a los 2 minutos.**
10. **Transferencias, depósitos, retiros y pagos de tarjeta por voz** (5.1 bis, punto 8): ¿quedan **fuera de esta tanda** con la frase «Eso todavía no lo registro por voz» y paso a la pantalla manual con el monto puesto? **Recomiendo que sí**: las transferencias entre personas se confirman siempre (5.0 ter) y los pagos tienen su flujo. Y la regla 7 de 5.2 (borrador que el titular confirma) **tampoco** entra: no hay servicio de borradores hoy.
11. **El dictado del asistente** (`voz.dart:67-74`) **no exige reconocimiento local**: su audio podría ir a Google. No es de esta tanda; ¿lo pasamos a «local si se puede»? **Recomiendo plantearlo aparte** cuando V0 diga qué hace el A52.
12. **Costalk y nombre de la voz de la app.** No conozco esa aplicación; si quieres algo más de ella, pásame **capturas sin cifras reales** (puedes tapar montos y nombres). Y en la pantalla, ¿la burbuja de respuesta se llama **«La app»** (mi recomendación, para no confundirla con la IA de GRAVITY) o «GRAVITY»?
13. **«Nada en registros ni bitácora».** Mi lectura: el movimiento confirmado se guarda **normal** en el libro (con su monto y comercio), y la función de voz **no** deja la frase, el texto reconocido ni los valores en registros, errores, avisos, analítica ni bitácora. ¿Es lo que quieres?
14. **Semana cerrada.** Si dices «el lunes» y esa semana ya cerró, ¿la app avisa y aplica la regla que ya tiene el libro (se verifica en V2)? **Recomiendo que sí; no invento una regla nueva.**
15. **Guardar con ámbar.** Una tarjeta con campos en amarillo, ¿se guarda con un toque (la estás viendo) o exige tocar cada amarillo? **Recomiendo un toque**, con un segundo solo para monto atípico, duplicado y para montos desde $100,000.
