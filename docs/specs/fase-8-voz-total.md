# Fase 8 · Voz total: hacer todo en GRAVITY hablando (marco común, Música, Bicicleta y gimnasio, Lista de compras y ampliación de Finanzas)

> Borrador v0.1 (11/dic/2026) para aprobación del dueño. **Solo especificación: no hay código, migraciones ni cambios en `pubspec.yaml`.** Nace de la decisión del dueño del 11/dic/2026: *«quiero poder hacer TODO en GRAVITY por voz: nuevas rutas, agregar canciones, realizar nuevas playlists, etc.»* (`docs/DECISIONES.md:689` y `:691`), y de que pidió especificar cuatro cosas: (1) un **marco común** de voz para toda la app, (2) **Música**, (3) **Bicicleta y gimnasio**, (4) **Lista de compras de comida**; y ampliar Finanzas con **depósitos, retiros y transferencias** por voz (`DECISIONES.md:691`, punto c).
>
> Base: D1, D3, D5, D6, D8, D16, D32, D35 y D36 (`docs/DECISIONES.md`), `docs/DISENO_UX_UI.md` (principio 6, `:47`; tarjeta de confirmación, `:347`), `docs/specs/fase-8-motor-de-voz.md`, `docs/specs/fase-8-finanzas-registro-por-voz.md` (ya construido en parte), `docs/specs/fase-8-musica.md`, `docs/specs/fase-8-habitos-bicicleta.md`, `docs/specs/fase-8-habitos-gimnasio.md` y `docs/specs/fase-8-alimentacion-presupuesto-simple.md`.
>
> **No cambia ninguna decisión confirmada.** Lo que parece cambiar una, o choca con lo ya escrito en otra especificación, está marcado «propuesta» o «choque» y llega a las preguntas de la sección 12.
>
> **Todas las frases, cifras, cuentas, listas y rutas de este documento son inventadas**, para ilustrar. Hoy, en los ejemplos, es **viernes 11/dic/2026** (la semana va del lunes 7 al domingo 13); el próximo sábado es el 12.
>
> **Cómo se marca lo que se afirma.** `archivo:línea` se comprobó **leyendo el archivo en esta sesión**. **[sin verificar]** es todo lo que no se comprobó leyendo código o documentación real de este repositorio (comportamiento de Android o de servicios de música, términos de uso, nombres de funciones de plugins que no se leyeron, mediciones en el teléfono): tiene su prueba en la sección 9 o su pregunta en la 12. Lo demás es diseño de esta especificación. Los nombres de clases y archivos nuevos son **propuestos**.
>
> **No se describe la app «Costalk» ni se supone cómo funciona.**

---

## 1. Resultado buscado y lo que se SIENTE usarlo

### 1.1 Resultado

La persona toca **Hablar**, dice lo que quiere («nueva lista para cocinar que se llame Domingo de cocina», «hice diez con la placa cinco», «agrega leche y huevo a la lista», «el sábado la ruta Los Pinos», «retiré quinientos del cajero») y la app:

1. **Entiende por reglas locales**, sin mandar nada a una IA en la nube y con el reconocimiento **sin conexión** en el teléfono.
2. Muestra **una tarjeta por cosa entendida**, con lo que va a hacer y los campos tocables; lo dudoso sale en ámbar y lo que falta, en rojo.
3. **Pregunta solo lo que falta**, una pregunta a la vez, con botones.
4. **Escribe solo cuando la persona toca Confirmar.** La voz nunca confirma (D8, principio 6).
5. Ofrece **Deshacer**.

Y **la app funciona completa sin voz**: todo lo que se hace hablando se puede hacer por las pantallas de siempre, que no se tocan.

### 1.2 Qué se siente (la experiencia en una escena)

Sábado, 7:40, en el pasillo con el teléfono en la mano. La persona toca **Hablar** en la pantalla Hoy y dice: *«el sábado la ruta Los Pinos y sale a las ocho»*. Aparece una tarjeta «Salida del sábado · Ruta Los Pinos · 8:00» con un botón **Confirmar** grande; lo toca; la tarjeta se pliega en «Listo» y un aviso de cinco segundos dice *Deshacer*. Después, en el súper, abre la lista de compras, mantiene pulsado el micrófono y dice *«leche, dos kilos de tortillas a treinta y ocho el kilo, y un manojo de cilantro»*; salen tres tarjetas (una ámbar: «¿kilo o pieza?»), un toque en **Guardar todo**. Todo sin escribir, con el teléfono con la pantalla encendida y la voz **solo mientras se mantiene el dedo**.

### 1.3 Un solo lugar para hablar: tres opciones y la recomendación

| | A. Botón global flotante en toda la app | B. Un «Hablar» en GRAVITY (Hoy y barra de órdenes) que sirve para todo | C. Un micrófono por pantalla, cada uno con su propia lógica |
|---|---|---|---|
| Qué es | Un círculo siempre visible | Un botón en la pantalla principal de GRAVITY (`pantalla_principal.dart`, `hoy_telefono.dart:46` donde hoy está el panel) y una opción en el (+) | Un micrófono dentro de Finanzas, otro en compras, otro en gimnasio… |
| Descubrir | Fácil | Fácil: GRAVITY es «la app que une los módulos» (D1) | Difícil: hay que saber en qué pantalla se puede |
| Riesgo | Alto: en pantallas con captura bloqueada, en la bici en movimiento y con roles distintos aparecería donde no debe (principio 3: «nada de botones bloqueados») | Bajo: un solo punto, filtrado por rol | Medio: cada módulo reinventa la puerta del micrófono |
| Reutilización | — | Máxima: un solo motor, una sola puerta, una sola tarjeta | Mínima |

**Se propone B + micrófonos contextuales delgados.** Un solo motor y una sola **hoja de voz** (la misma tarjeta, la misma puerta del micrófono, las mismas reglas). Se abre desde:

1. **«Hablar»** en la pantalla principal de GRAVITY y como **primera opción de «Hablar» en el (+)** del teléfono (hoy el (+) ya trae «Registrar por voz» de Finanzas: `registro_rapido.dart:19`, `:63`).
2. **Micrófonos contextuales** dentro de las pantallas donde se tienen las manos ocupadas (lista de compras en el súper, sesión de gimnasio en curso, Planear la salida, Música): abren **la misma hoja** con el **contexto ya puesto** («estás en la sesión del gimnasio»), para que «hice diez» no se confunda con otra cosa.
3. **No hay botón global flotante** y **no hay palabra de activación** («Gravity») en el teléfono: el micrófono solo escucha **mientras la persona mantiene el dedo** o mientras la hoja de voz está abierta y en primer plano (3.9). La palabra de activación de la tablet (D14, `DECISIONES.md:316`, solo mientras carga) queda **fuera** de esta especificación.

**Dónde no hay micrófono** (pregunta cerrada por el dueño el 11/dic/2026 para Finanzas: «La tablet pública no pero la personal sí», `proveedores_voz.dart:26-28`): laptop (hoy sin micrófono: `voz.dart:154-158`), web, iOS y **tablet pública de la casa**. En esos equipos la hoja ofrece **«Escribir una orden»** con el **mismo intérprete**.

---

## 2. Qué hay hoy (hechos)

| Pieza | Estado | Dónde |
|---|---|---|
| Dictado del asistente | Una frase por toque (`Future<String?> escuchar()`). `speech_to_text`, `es_MX`, modo dictado, `partialResults: false`. **No pasa `onDevice`: no exige reconocimiento sin conexión** (el audio podría ir a Google) | `app/lib/modulos/gravity/conversacion/voz.dart:33`, `:57-82`, `:68-75` |
| Qué se hace con lo dictado en el asistente | Se manda **como un mensaje normal** al asistente en la nube (`enviar`), con contexto de hasta 6 turnos | `panel_conversacion.dart:134-160`; `conversacion.dart:83-123` |
| Reglas del dictado del asistente | «La voz no identifica (D5)», «la voz no autoriza (D8): las acciones que piden confirmación siguen pidiendo el botón» | `voz.dart:1-14` |
| Quién conversa con el asistente | Dueño, coadministrador y familiar | `panel_conversacion.dart:35-39` |
| Voz de salida del asistente | `vozSalidaProvider` devuelve «no disponible»; el motor de voz existe aparte (`MotorVoz`) con **dos usos**: `curso` y `asistente` | `voz.dart:160-162`; `app/lib/modulos/gravity/voz/tipos.dart:20` |
| Puerta estricta del dictado (Finanzas) | **Construida:** solo Android, API 33 o más, `onDevice: true` en cada escucha, `locales()` con 2 s de límite que debe listar `es_MX`, error de red = «sin modelo» y nunca se reintenta con red. **Apagada por omisión** hasta que la prueba de piso V0 la apruebe (`GRAVITY_PRUEBA_DICTADO`) | `app/lib/modulos/finanzas/voz/reconocedor/reconocedor_speech_to_text.dart:32`, `:93`, `:136-160`; `proveedores_voz.dart:23-24`; `docs/PRUEBA_PISO_DICTADO.md` |
| Interfaz del reconocedor estricto | `ReconocedorVoz` (parciales, modo continuo, local exigido, errores como código). **Vive dentro de Finanzas** y la tablet pública queda sin micrófono | `app/lib/modulos/finanzas/voz/reconocedor/reconocedor_voz.dart:94`; `proveedores_voz.dart:29` |
| Registro por voz de Finanzas | Dominio puro con números, fechas, segmentador, extractor, resolutor, revisión de lote, conversación y frases fijas (15); pantalla con tarjetas, dock y edición de campo; `registrarLoteVoz` guarda con `via = voz` en **una sola llamada** (límite de tarjeta del lote completo) | `paquetes/finanzas_dominio/lib/src/voz/*.dart`; `app/lib/modulos/finanzas/voz/casos_uso/registrar_lote_voz.dart:46-115` |
| «Guardar» dicho en voz (Finanzas) | **Hoy ya existe:** las palabras «guardar», «guarda», «guardalo», «guardar todo» y **«listo»** guardan si no hay rojo ni avisos | `paquetes/finanzas_dominio/lib/src/voz/conversacion.dart:451-463` |
| Herramientas de GRAVITY | Clase `Herramienta` con `escribe`, `soloLocal`, roles, `resumenConfirmacion`; el registro **no ejecuta** una que escribe si `confirmado` es falso y devuelve la tarjeta pendiente | `app/lib/nucleo/herramientas/herramienta.dart:73`, `:28` (Finanzas, Cuidados y Hábitos son solo locales); `registro_herramientas.dart:238-243` |
| Barra de órdenes | Solo navegación, sin IA. Su registro **no es** el del asistente en la nube, a propósito (ni «bicicleta» ni «entrenamiento» salen del dispositivo) | `app/lib/modulos/gravity/ordenes/catalogo_ordenes.dart:1-14`; `orden_bicicleta.dart:1-30`; `interprete_ordenes.dart:84-141` |
| Catálogo del asistente en la nube | JSON de herramientas de Finanzas, Hábitos (solo abrir pantallas), Cuidados y las cinco de lectura de Alimentación; una prueba exige que coincida con el registro | `supabase/functions/gravity-asistente/catalogo.json:1-6` |
| Filtro del servidor | Rechaza peticiones con **claves** de la bici o de ubicación (`ruta`, `distancia`, `salida`, `contacto`…); lo escrito a mano en un mensaje lo oculta `redactar` | `gravity-asistente/filtro_d3_privado.ts:1-8`; `contexto.ts:125` |
| Música | Una lista = **un enlace `https`** de uno de **27** anfitriones + nombre (1 a 60) + de 1 a 10 actividades; sin reproducción, sin cuenta, sin historial; «Abrir» lo hace un toque | `app/lib/nucleo/musica/contrato_musica.dart:36-60`; `servicio_musica.dart:68-115`; `abridor_musica.dart:20-55`; `docs/specs/fase-8-musica.md:38-100` |
| Música y la voz | La spec de Música **prohíbe que una orden de voz abra un enlace** (RM4, CA-M-17) y dice que «Abre música» solo abre la pantalla | `fase-8-musica.md:94`, `:518`, `:590` (PM-10), `:387` (F-M7) |
| Rutas de la bici | Escritas a mano, solo en el equipo (`ubicacion_local`, cifrado), sin GPS ni mapa; la laptop y la tablet pública ni las muestran | `app/lib/modulos/habitos/bicicleta/pantallas/rutas.dart:1-8`; `app/lib/app/bicicleta/rutas_bicicleta.dart:38`, `:88`; `fase-8-habitos-bicicleta.md:668-700` |
| Servicio de la bici | `elegirRuta(sábado, rutaId)`, `guardarSalida(SalidaCaptura)`, `marcarSali()`, `deshacerSalida()` | `servicio_bicicleta.dart:500`, `:774`, `:848`, `:881` |
| Gimnasio | Una serie: `hecha()` guarda reps y carga que se ven; `masReps`, `menosReps`, `masCarga`; `deshacer()` con **5 s**; `registrarSerie(reps, segundos, cargaPasos, bandaId)`. **La carga se guarda en pasos de la pila, no en kilos** (PG-04) | `controlador_sesion.dart:31`, `:241-251`, `:278`, `:385`; `servicio_gimnasio.dart:795-830`; `fase-8-habitos-gimnasio.md:193`, `:931` |
| Lista de compras | `agregar(nombre, cantidadMilesimas, precioUnitarioCentavos, comercio, unidad)`, `marcarComprado(...)`, `editar`, `borrar`, `regresar`; permisos: dueño y pareja marcan y editan todo, el familiar agrega y edita **solo lo suyo** | `servicio_presupuesto_simple.dart:505`, `:543`, `:581`, `:591`, `:628`; `paquetes/alimentacion_dominio/lib/src/permisos_presupuesto_simple.dart:79-95` |
| **Unidades** | El servidor ya admite **13** (kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, **manojo, bolsa, rollo**) pero el **enum de Dart tiene 10**: faltan las tres nuevas | `supabase/migrations/20261176000000_alimentacion_unidades_manojo_bolsa_rollo.sql:1-30`; `paquetes/alimentacion_dominio/lib/src/unidad_tienda.dart:35-45` |
| Lista «sin dinero» | `pendientesSinDinero`: nombre y cantidad, sin tipo de precio | `paquetes/alimentacion_dominio/lib/src/voz_sin_dinero.dart:31-50` |
| Movimientos | `TipoMovimiento` incluye `transferencia` («entre cuentas propias: depósito o retiro de efectivo, aportación a ahorro») y `pagoDeuda`; `registrarMovimiento` NO recibe `via`; `pagarDeuda` hace el abono | `paquetes/finanzas_dominio/lib/src/libro.dart:135-153`; `servicio_finanzas.dart:501-575`; `servicio_fase2.dart:476-520` |
| **Límite de tarjeta (D35)** | La regla solo revisa un `gasto` que sale de una tarjeta de crédito: **un retiro o una transferencia que sale de una tarjeta no se revisa** | `paquetes/finanzas_dominio/lib/src/limite_tarjeta.dart:185-189`; `:306-348` |
| Transferencia entre personas | Se **propone** por tres rutas y **el receptor confirma**; sin confirmación no se mueve nada | `app/lib/modulos/finanzas/datos/transferencias.dart:1-45`, `:370-419` |

**Hallazgos para quien integre (detalle en las secciones que se indican):**

- **H1.** El dictado del asistente **no exige reconocimiento local** y manda el texto a la nube (`voz.dart:68-75`; `panel_conversacion.dart:159`). Todo lo nuevo de esta especificación **no puede** pasar por ahí: se propone unificar con la puerta estricta (3.10).
- **H2.** El código de Finanzas **ya acepta «guardar» y «listo» hablados** (`conversacion.dart:451-463`). Eso **choca** con la regla del dueño de hoy (*toda escritura se confirma con un toque*) y con `voz.dart:4-8`. Se propone dejar la voz solo como «llevar el foco al botón Guardar» (3.5, pregunta 3).
- **H3.** **La regla de límite de tarjeta (D35) tiene un hueco para retiros y transferencias:** `esCompraConTarjeta` solo mira `TipoMovimiento.gasto` (`limite_tarjeta.dart:185-189`). Si la hoja manual permite sacar una transferencia de una tarjeta de crédito **[sin verificar]**, ese dinero no se revisa contra lo disponible. La voz **no** lo ofrece (7.4) y se propone cerrar el hueco en dominio y servidor (pregunta 15).
- **H4.** `unidad_tienda.dart:35-45` sigue en **10 unidades**; sin las tres nuevas, «un manojo de cilantro» no se puede guardar con unidad (6.3). Es un requisito previo de `alimentacion`.
- **H5.** La spec de Música dice que **ninguna orden de voz abre un enlace** (`fase-8-musica.md:94`, `:518`, `:590`). Se conserva: la voz **propone** y un **toque** abre (4.5).
- **H6.** `ServicioFinanzas.registrarMovimiento` no recibe `via` (`servicio_finanzas.dart:501`): para que una transferencia por voz quede con `via = voz` hace falta un `armarMovimiento(…, via)` como el que ya existe para gastos e ingresos (`registrar_lote_voz.dart:62-103`).
- **H7.** El filtro del servidor mira **claves** del cuerpo, no el significado del texto (`filtro_d3_privado.ts:1-8`): **no** es defensa suficiente para una frase dictada sobre rutas o dinero. La defensa es **no mandarla** (3.4).

---

## 3. El marco común

### 3.1 Arquitectura: de la voz a la escritura

```
 micrófono ─▶ [1 Reconocer: local, estricto] ─▶ texto (solo en memoria)
                    │ (en laptop/tablet pública: «Escribir una orden»)
                    ▼
            [2 Normalizar] (sin acentos, números y fechas, sin dinero en el módulo neutral)
                    ▼
            [3 Clasificar intención] (verbos y palabras clave, lista CERRADA)
                    ▼
            [4 Intérprete del módulo] (Música, Bici, Gimnasio, Compras, Finanzas)
                    ▼  Propuesta (herramienta de voz + parámetros + campos + dudas)
            [5 Revisión] (rol, módulo activo, permisos, reglas del dominio)
                    ▼
            [6 Tarjeta de confirmación] ── toque: Confirmar ──▶ [7 Herramienta escribe]
                    │                                              │
                    └── pregunta lo que falta (conversación)       ▼
                                                              [8 Deshacer]
```

**Piezas (nombres propuestos):**

| Pieza | Qué es | Dónde (propuesto) |
|---|---|---|
| `TextoDeVoz` | Envoltorio **inmutable** del texto reconocido; `toString()` redactado; no se serializa; no se guarda | `paquetes/voz_dominio` (3.3) |
| `ReconocedorVoz` (movido) | La interfaz que hoy vive en Finanzas, pasa a ser **la del proyecto** | `app/lib/nucleo/voz/reconocedor/` (3.10) |
| `ClasificadorDeIntencion` | Dado el texto normalizado y el **contexto** (pantalla, rol), devuelve a qué intérprete le toca; sin IA | `paquetes/voz_dominio` |
| `InterpreteDeModulo` | Interfaz: `interpretar(TextoDeVoz, ContextoDeVozDelModulo) → PropuestaDeVoz`. Una implementación por módulo | cada módulo en su carpeta |
| `PropuestaDeVoz` | `herramienta` (nombre `<modulo>.<accion>`), `parametros`, `campos` (con confianza `segura`/`probable`/`dudosa`/`faltante` como en Finanzas), `preguntas` pendientes, `avisos` | `voz_dominio` |
| `HerramientaDeVoz` | Subclase de `Herramienta` (`herramienta.dart:73`) con `escribe = true`, `soloLocal = true` y `resumenConfirmacion` que arma la tarjeta | `app/lib/nucleo/herramientas/voz/` |
| `RegistroDeVoz` | **Registro propio**, separado del del asistente en la nube (igual que `registroDeOrdenes` de la barra, `catalogo_ordenes.dart:1-14`): ninguna herramienta de voz se ofrece al modelo de la nube | `app/lib/nucleo/herramientas/voz/` |
| `HojaDeVoz` | La pantalla común (dock, burbuja «Tú», tarjetas, pregunta, aviso «Guardado · Deshacer»). Generaliza la de Finanzas (`pantalla_registrar_por_voz.dart`, `dock_voz.dart`, `tarjeta_voz.dart`) | `app/lib/diseno/voz/` y `app/lib/modulos/gravity/voz_total/` |

**Por qué un registro de voz aparte.** La prueba `catalogo_servidor_test.dart` obliga a que el catálogo en la nube coincida con el registro (`catalogo.json:1-6`); meter las herramientas de voz en ese registro las **ofrecería al modelo en la nube** y sus nombres (`habitos.voz_bici_ruta_nueva`) saldrían del dispositivo. Con registro propio, **ninguna herramienta de voz está en `catalogo.json`** y una prueba lo vigila (prueba 8).

**Lo que sí reutiliza.** `RegistroHerramientas.ejecutar` (`registro_herramientas.dart:238-243`) ya devuelve la tarjeta pendiente si la herramienta escribe y no hay `confirmado`, y revisa rol, módulo activo, cuenta maestra y Papá desconectado (`_motivo`, `:258`). La hoja de voz **llama a ese mismo `ejecutar`** con `confirmado: true` solo cuando suena el toque. No se reescribe el permiso.

**Qué no cambia.** Finanzas conserva su propia pantalla y su dominio (`finanzas_dominio/lib/src/voz`): son la **referencia** de este marco, no se reescriben. La hoja común, ante una frase que es de Finanzas, **entrega** el texto a esa pantalla por un proveedor en memoria de un solo uso (`textoInicialDeVozProvider`, se lee y se borra), **nunca** por parámetros de ruta ni `extra` (podrían quedar en registros o en el estado restaurado).

### 3.2 Catálogo cerrado de herramientas de voz (con permisos por rol)

Formato del nombre: `<modulo>.<accion>` (`herramienta.dart:20`). **Todas escriben, todas son solo locales** (también las de Alimentación, aunque `modulosSoloLocal` solo lista Finanzas, Cuidados y Hábitos, `herramienta.dart:28`: **debe declararse explícitamente** `soloLocal = true` porque lleva precios, D3 y D35). **Ninguna se registra en el catálogo de la nube.** Todas **piden confirmación** (la tarjeta).

| Herramienta | Qué hace | Pide además | Confirmación | Deshacer |
|---|---|---|---|---|
| `musica.voz_nueva_lista` | Crea una lista: nombre, actividades, enlace (pegado) | Enlace por pegado, nunca dictado | 1 toque | Quitar con «Deshacer» (`deshacerQuitar`, `servicio_musica.dart:101`) |
| `musica.voz_cambiar_lista` | Renombra, cambia actividades, «poner primero» | — | 1 toque | Deshacer = estado anterior (guardado en memoria de la hoja) |
| `musica.voz_quitar_lista` | Quita una lista | — | 1 toque | `deshacerQuitar` |
| `musica.voz_abrir_lista` | **No escribe**: propone «Abrir» y un **toque** abre | — | El botón es el toque | — |
| `habitos.voz_bici_ruta_nueva` | Crea una ruta escrita a mano (solo en este equipo) | — | 1 toque | Borrar la ruta |
| `habitos.voz_bici_elegir_ruta` | Ruta de la salida del sábado (`elegirRuta`) | — | 1 toque | Volver a la anterior |
| `habitos.voz_bici_hora_salida` | Hora de la salida del sábado (`cambiarHoraSalida`, `servicio_bicicleta.dart:1067`) | — | 1 toque | Volver a la hora anterior |
| `habitos.voz_bici_registrar_salida` | Registra una salida (`guardarSalida`) o marca «Salí» (`marcarSali`) | — | 1 toque | `deshacerSalida` (`:881`) |
| `habitos.voz_gim_serie` | Guarda una serie (reps, segundos, placa, banda) | — | 1 toque (botón grande, 5.4) | `deshacer` de 5 s (`controlador_sesion.dart:31`, `:385`) |
| `habitos.voz_gim_terminar` | Termina la sesión (`terminar`) | — | 1 toque | Según la pantalla de siempre |
| `alimentacion.voz_lista_agregar` | Agrega productos a la lista | — | 1 toque (todo el lote) | Borrar los agregados (`borrar`, `:581`) |
| `alimentacion.voz_lista_comprado` | Marca comprado, con precio y tienda opcionales | — | 1 toque | `regresar` (`:628`) |
| `alimentacion.voz_lista_editar` | Cambia cantidad, unidad, precio o tienda de un pendiente | — | 1 toque | Valores anteriores |
| `alimentacion.voz_lista_quitar` | Quita un pendiente | — | 1 toque | Volver a agregarlo |
| `finanzas.voz_registrar_gastos` / `…ingreso_extra` | **Ya construidos** (pantalla de Finanzas) | — | 1 toque; 2 en atípico, duplicado y desde $100,000 | Contraasiento (`deshacer`) |
| `finanzas.voz_deposito` · `…retiro` · `…transferencia` · `…pago_tarjeta` | **Nuevos** (sección 7) | — | 1 toque; **2** en atípico, duplicado, desde $100,000 | Contraasiento |

**Roles (D5; resumen, la tabla completa está en 8.2).** Una herramienta de voz **hereda** el rol de su módulo; el registro la oculta a quien no puede usarla (`registro_herramientas.dart:258-290`):

- **Dueño y coadministrador:** todo lo de su módulo.
- **Familiar:** Hábitos (música, bici, gimnasio) y Alimentación (lista: agrega y edita solo lo suyo); Finanzas solo si tiene libro con escritura.
- **Cuidador y Casa:** **ninguna** herramienta de voz que escriba (Casa nunca toca dinero ni datos clínicos; la bocina sigue con sus frases fijas, D6).
- **Cuenta maestra:** solo lectura total (D19): **ninguna** herramienta de voz que escriba.
- **Papá (D32):** el módulo está desconectado: nada que nombre a Papá se ofrece ni se resuelve.

### 3.3 Interpretación local por reglas

**Sin IA en la nube en ninguna escritura.** Es el patrón de Finanzas (`finanzas_dominio/lib/src/voz`): normalizar, segmentar, extraer, resolver, preguntar.

**Un paquete de dominio neutral (propuesta).** Hoy la lógica de voz vive dentro de `finanzas_dominio`, y Hábitos y Alimentación **no deben importar un paquete de dinero** para entender «hice diez». Se propone `paquetes/voz_dominio` (Dart puro, sin `dart:io`, **sin dependencias de pub nuevas**), que reúne lo **neutral**:

| Va a `voz_dominio` | Se queda en `finanzas_dominio` |
|---|---|
| `normalizarTexto` (hoy en `estado_cuenta_pdf/normalizar_texto.dart:23`), tokens y rangos (`tokens_voz.dart`) | Montos en centavos, monedas («varos», «lucas»), límite, categorías, cuentas |
| **Números generales** (enteros, decimales y fracciones: «kilo y medio», «cuarto de kilo», «trece punto cinco», «dos horas diez», «veintiún») | Casos N1 a N17 de dinero (`numeros_hablados.dart`) que **usan** el general |
| Fechas habladas (`fechas_habladas.dart`: «ayer», «el sábado», «hace tres días») | — |
| Ordinales y referencias («la primera», «la otra», «esa lista») | — |
| `TextoDeVoz`, `FraseFijaBase`, niveles de confirmación, `CodigoErrorVoz` (`errores_voz.dart`), comandos cerrados | Frases fijas de dinero |

Es un **refactor de Finanzas** sin cambio de conducta: las pruebas de `finanzas_dominio/test` son la red de seguridad (pruebas 1 y 2). **Es un paquete interno del repositorio, no una dependencia de pub.dev:** no entra en `pubspec.yaml` como paquete externo; aun así se pide la aprobación del dueño (pregunta 5).

**Clasificación de intención.** Una tabla cerrada de **verbos y palabras clave por herramienta**, con el contexto de pantalla como desempate. Ejemplos (inventados):

| Se dice | Intención | Por qué |
|---|---|---|
| «hice diez con la placa cinco» (en la sesión de gimnasio) | `habitos.voz_gim_serie` | Verbo «hice» + contexto sesión |
| «hice diez…» (en cualquier otra pantalla) | Pregunta «¿Esto es una serie del gimnasio?» o «No te entendí» | Sin contexto no se adivina |
| «agrega leche a la lista» | `alimentacion.voz_lista_agregar` | «agrega» + «lista» |
| «nueva lista para cocinar» | `musica.voz_nueva_lista` | «lista» + actividad de Música |
| «lista» solo | Pregunta «¿De compras o de música?» | Dos módulos usan la palabra |
| «cien de gasolina» | Finanzas (`finanzas.voz_registrar_gastos`) | Monto + concepto |
| «abre presupuesto» | **Navegación** (barra de órdenes, sin IA) | Es navegación, no escritura |

**Orden de resolución:** (1) comandos cerrados (cancelar, deshacer), (2) contexto de pantalla, (3) verbo + palabra clave, (4) **si hay dos o más módulos posibles, se pregunta**; nunca se elige uno al azar.

### 3.4 Dónde SÍ y dónde NO cabría IA en la nube

**Regla de partida:** **ninguna escritura usa IA en la nube** y **nunca llega audio** a un servicio (por eso el reconocimiento es local). La IA, si se usa, solo podría **sugerir texto** que la persona ve **antes** de que algo se envíe y **nunca interpretar una orden de escritura**.

| Candidato | ¿Cabe? | Por qué |
|---|---|---|
| Entender órdenes de **Finanzas**, **gimnasio**, **bici**, **lista con precios** | **No** | D3, D6, D21, D35; la lista con precios nunca va a la IA (`DECISIONES.md:647`); molestias y rutas son locales (`fase-8-habitos-bicicleta.md:668-670`) |
| **Rutas** (inventar o sugerir recorridos) | **No** | La spec de la bici dice «ubicación y rutas nunca a la IA» (`:670`) y un lugar inventado en una ruta de carretera es un riesgo de seguridad **[sin verificar: no hay mapa que lo compruebe]** |
| **Música**: «ideas de nombres» o de géneros para una actividad | **Podría** (solo texto, sin enlaces), pero la spec de Música dice «nada de música a la IA» (`fase-8-musica.md:91`, RM1) | Hace falta que el dueño **revoque** esa regla de forma explícita; la IA **no puede dar enlaces válidos** (inventaría direcciones) |
| «Resumir» una conversación de voz para historial | **No** | No hay historial de voz (3.7) |

**Si el dueño decide abrir «ideas de nombres para una lista» (pregunta 9):** consentimiento **por función y por persona** (apagado por omisión) en Ajustes › Voz; el texto que saldría se **muestra completo antes** de enviarse y solo lleva el **nombre de la actividad** («cocinar») y lo que la persona escribió a mano en ese campo; nunca nombres de listas existentes, enlaces, ni lo dictado antes; pasa por el filtro de D3 del servidor; lo devuelto son **etiquetas de texto** que la persona elige o ignora. No forma parte de la primera entrega.

**Bloqueo del respaldo a la nube.** El asistente de la nube sigue existiendo para conversar. Si una frase **no se entendió** y trae una palabra sensible, **no se ofrece** «preguntárselo a GRAVITY»: se reutiliza la lista de palabras de `interprete_ordenes.dart:88-141` (entrenamiento, bici, molestia, dolor, ruta, antojo…) **ampliada** con dinero (peso, pesos, cuenta, tarjeta, saldo…), música (lista, canción, playlist) y compras (precio, tienda, lista). Con una de ellas la hoja dice «No te entendí» y ofrece **escribir** o la pantalla manual. El texto **no se manda** al asistente (H7).

### 3.5 Confirmaciones (regla 6) y qué hace la voz con ellas

**Regla del dueño (11/dic/2026), tal como se aplica aquí:** toda escritura se confirma **con un toque**; **la voz no confirma** (D8, `voz.dart:4-8`).

| Nivel | Cuándo | Qué pide |
|---|---|---|
| **C1** | Toda herramienta de voz | La tarjeta con lo entendido y **Confirmar** (≥ 48 dp; 72 dp en gimnasio y compras, donde se tienen las manos ocupadas) |
| **C2** | Finanzas: monto atípico, posible duplicado y desde $100,000; borrado de **una lista de música con otras actividades** (aviso) | Un segundo toque en el número o en «Sí, es otro» (como en `fase-8-finanzas-registro-por-voz.md:122`) |
| **C0** | Lo que **no escribe**: «abre la lista de cocinar» (abre el botón Abrir), «lee la lista», «qué toca hoy» | Sin tarjeta de confirmación; sí hay un toque para lo que abre una app externa (4.5) |

**Voz y los botones (propuesta, choque H2).** Las palabras «guardar», «listo», «confirmar» y «deshacer» **no escriben**: llevan el **foco al botón** correspondiente, lo resaltan y la hoja dice (en pantalla) «Toca Guardar para confirmar». Esto **cambia** lo ya construido en Finanzas (`conversacion.dart:451-463`, `puedeGuardar`); sería un cambio chico (pregunta 3). Si el dueño prefiere conservar «guardar» hablado, **solo** en Finanzas y **solo** sin avisos, ya está escrito; el marco no lo extiende a ningún otro módulo.

**La tarjeta** (componente `diseno`): ícono y nombre del módulo, una frase de lo que hará, campos tocables, ámbar «Revisa» (borde ámbar del tema, no rojo) y rojo «Falta» (bloquea Confirmar), **Cancelar**, y el texto **en letra** para todo número que importe (monto, kilos, distancia). Nada depende solo del color.

### 3.6 Deshacer

- **Qué hay:** cada herramienta de la tabla de 3.2 declara su deshacer. Las escrituras ya tienen el mecanismo (`deshacerQuitar`, `deshacerSalida`, `deshacer` de la serie, `regresar`, contraasiento de Finanzas).
- **El aviso** «Listo · Deshacer» dura **5 s** (como `duracionDeshacer`, `controlador_sesion.dart:31`) en gimnasio y **10 s** en lo demás (`hoja_gasto.dart:47-68` según la spec de Finanzas, que no se releyó aquí).
- **Pasado ese tiempo**, deshacer es **manual** en la pantalla del módulo. La voz **no** guarda «el último que hiciste» más allá de la hoja abierta (no hay historial, 3.7).
- **Voz:** «deshacer» lleva el foco al botón (3.5); en Finanzas «borra el último gasto» **propone** una tarjeta de anulación que se confirma con un toque (`fase-8-finanzas-registro-por-voz.md:124`).
- **Libro solo-agregar:** en Finanzas **nada se borra**; deshacer es un **contraasiento con motivo** (`servicio_finanzas.dart:342-350`).

### 3.7 Conversación de seguimiento

- **Una pregunta a la vez**, con 2 a 5 botones y el micrófono armado para contestar hablando; el orden de preguntas de cada módulo es fijo (para Finanzas, 4.6 de su spec).
- **Contexto de la hoja** (en memoria, sin persistir): último objeto tocado en esta hoja («la lista que acabas de crear») para entender «ponla también en leer» o «y también pan». **Vence** a los **2 minutos** sin hablar o al **cerrar la hoja**.
- **Tope:** 3 preguntas por propuesta; a la tercera sin resolver, se abre **la pantalla manual con lo ya entendido puesto** (no se pierde lo dicho) y la hoja se cierra.
- **Sin historial.** Ni la frase, ni la pregunta, ni la respuesta se escriben en ningún registro (`fase-8-finanzas-registro-por-voz.md:360-362` es la regla: el estado es un `Notifier` que se descarta, sin `RestorationMixin`, pantalla sin capturas).
- **Un módulo a la vez:** cambiar de módulo (de «lista» a «gasto») cierra las tarjetas pendientes **con aviso** y se pide un toque para descartarlas.

### 3.8 Voz de salida: frases fijas sin cifras

- **Apagada por omisión**, una preferencia **por persona**: «Leer las preguntas y avisos de voz» (la misma que pedía Finanzas; **un solo interruptor**, no uno por módulo, pregunta 20). Se habla con `MotorDeVoz.hablar`; se agrega **un solo valor `UsoVoz.ordenes`** (`tipos.dart:20`) en lugar de `finanzas`, `musica`, etc.
- **La función de voz recibe un `enum` de frases, no texto** (como `FraseFija`, `frases_fijas.dart`): no hay forma de pasarle una cifra, un precio, un nombre de lista, de ruta o de ejercicio.
- **Nunca dice:** cifras ni números en palabras, nombres de listas, canciones, rutas, productos, cuentas, comercios, personas ni lugares.
- **Excepción acotada:** «Lee la lista de compras» usa **solo** `pendientesSinDinero` (nombre y cantidad, sin precio) y solo si la persona lo pidió en esa hoja; **nunca** por bocina (D6: la lista con precios no sale y el resto de la bocina sigue con sus frases fijas aprobadas).
- **Silencio** en: modo privado de montos, tablet pública, modo Casa, **gimnasio con música o descanso** (la voz de salida compite con el audio, R-M-7 de la spec de Música) y **salida de bici en curso** (5.5). Frases nuevas (se suman a las 15 de Finanzas):

| Clave | Se dice |
|---|---|
| `preguntaQueLista` | «¿De compras o de música?» |
| `preguntaCualLista` | «¿Cuál lista?» |
| `preguntaActividad` | «¿Para qué actividad?» |
| `preguntaCuantas` | «¿Cuántas repeticiones?» |
| `preguntaPlaca` | «¿En qué placa?» |
| `preguntaUnidad` | «¿En qué unidad?» |
| `preguntaTienda` | «¿En qué tienda?» |
| `pegaElEnlace` | «Pega el enlace de la lista.» |
| `preguntaCuentaOrigen` | «¿De qué cuenta sale?» |
| `preguntaCuentaDestino` | «¿A qué cuenta llega?» |
| `cabe` · `yaCasi` · `sePaso` | «Todavía cabe en el presupuesto.» · «Ya casi llegas al monto.» · «Ya te pasaste del monto.» (el indicador que ya existe; **sin cifras**) |
| `tocaConfirmar` | «Toca confirmar para guardar.» |
| `soloPorPantalla` | «Eso se hace en la pantalla.» |

### 3.9 Límites de ruido y de seguridad

| Situación | Regla |
|---|---|
| **Ruido** (gimnasio, calle, cocina) | No hay forma segura de medir el ruido con lo que ya hay en el proyecto **[sin verificar]**. Mitigaciones: (1) **mantener pulsado para hablar** en lugar de modo continuo en gimnasio, compras y bici; (2) **gramática restringida** en la sesión de gimnasio (números, «hice», «placa», «banda», «segundos», «deshacer», «siguiente»): lo que no calza se ignora con la frase fija «No te entendí»; (3) la tarjeta **siempre** muestra los números **en letra**; (4) tras **2 fallos seguidos** se ofrece el teclado |
| **Música o letras de canciones** que el micrófono oye | Un fragmento de letra podría reconocerse como orden. Mitigación: ninguna herramienta ejecuta nada sin toque; en gimnasio y bici, la hoja solo escucha con el dedo puesto |
| **Otras personas** que hablan cerca | La voz **no identifica** a nadie (D5): quien tiene la sesión desbloqueada es quien registra; el aviso «Lo que digas aquí lo puede oír quien esté cerca» sale **la primera vez** |
| **Manos libres de verdad** | **No se promete**: confirmar siempre es un toque. Se reduce el esfuerzo (botón de 72 dp, valores ya puestos), no se elimina (pregunta 4) |
| **Seguridad en la bici** | **Nada de voz mientras corre el cronómetro de la salida** (la spec de la bici dice que el cronómetro «se hace parado, nunca en movimiento», `fase-8-habitos-bicicleta.md:356-366`). Sin GPS no se detecta el movimiento **[sin verificar]**, así que se usa como señal el **cronómetro en marcha**: con él activo, la hoja de voz **no se abre** desde Bicicleta |
| **Duración** | Una escucha dura hasta 30 s y se corta tras 4 s de silencio (como `voz.dart:68-75`); en modo mantener pulsado, mientras dure el dedo; 60 s sin hablar apagan el micrófono |
| **Segundo plano** | El micrófono **solo** funciona con la hoja abierta y la pantalla encendida. Sin servicios en segundo plano, sin palabra de activación (1.3) |
| **Capturas** | La hoja de voz va **siempre** dentro de `PantallaSegura` (sin capturas ni vista previa de apps recientes, `registro_rapido.dart:31-53`), porque el texto reconocido puede contener dinero o lugares |
| **Teléfono bloqueado o perdido** | Sin sesión abierta no hay reconocimiento (mismo bloqueo del resto) |
| **Dos escrituras seguidas** | Una **cola de tarjetas** por hoja; «Guardar todo (N)» solo guarda las del **mismo módulo** |

### 3.10 Unificación con el reconocedor estricto de Finanzas

**El problema (H1).** Hay dos puertas: la del asistente (`VozEntradaTelefono`, sin `onDevice`) y la de Finanzas (`ReconocedorSpeechToText`, estricta). Dejar dos significa que **la misma frase «cien de gasolina»** viaja local en una pantalla y puede salir a Google en la otra.

**Propuesta (cuatro pasos, sin romper nada):**

1. **U1.** Mover `ReconocedorVoz`, `PuertaVoz`, `ResultadoPuerta`, `EventoVoz` y `ReconocedorSpeechToText` de `modulos/finanzas/voz/reconocedor/` a `app/lib/nucleo/voz/reconocedor/`, y dejar un `export` en el sitio anterior para que Finanzas compile igual. Las pruebas de Finanzas (`reconocedor_falso`, puerta) pasan **sin cambios** (prueba 3).
2. **U2.** Mover `dictadoAprobadoPorV0Provider`, `esTabletPublicaProvider` y `reconocedorVozProvider` a `nucleo/voz/` (una sola compuerta de V0 para toda la app).
3. **U3.** El panel del asistente deja de usar `VozEntradaTelefono` y usa un **adaptador** `VozEntradaEstricta implements VozEntrada` (misma interfaz de `voz.dart:27-37`) montado sobre el reconocedor común: `escuchar()` devuelve la primera frase **final**. El panel **no cambia** (`panel_conversacion.dart:134-160`).
4. **U4.** `VozEntradaTelefono` se marca obsoleta y se borra al terminar V0.

**Resultado:** una sola puerta, un solo conjunto de pruebas de privacidad, un solo interruptor. **Costo:** si el A52 no aprueba V0 (Android < 13 o sin español sin conexión), **el panel del asistente también pierde el micrófono** y queda escribiendo. Es coherente con «la app funciona completa sin voz» y con «sin red no hay micrófono» que ya decidió el dueño para Finanzas. **Mientras V0 no se apruebe, no cambia nada** (el micrófono de los APK firmados sigue apagado en Finanzas y el del asistente sigue como hoy, ver pregunta 2).

**Alternativa B (si V0 falla):** `sherpa_onnx` + paquete de micrófono (`fase-8-finanzas-registro-por-voz.md:540-550`): **paquete nuevo que el dueño debe aprobar**; no se asume.

### 3.11 Vocabulario y nombres

- **Objetos con nombre propio** (listas de música, rutas, productos, ejercicios): se resuelven **por nombre contra los datos locales**, con `normalizarTexto`, tolerancia a un error de dedo y **ordinales** («la primera»). Dos coincidencias = **pregunta con botones**, nunca se elige una.
- **Alias aprendidos:** Finanzas ya aprende «apodos» con reglas estrictas (≤ 4 palabras, sin dígitos, sin frases; `alias.dart`). **Este marco no agrega aprendizaje** en la primera entrega: lo que no se entiende se corrige con la tarjeta.
- **Libre texto dictado** (nombre de una lista, de una ruta, una nota): se guarda **solo tras el toque** y solo el valor final; la frase completa se descarta.

---

## 4. Módulo Música (listas y canciones)

### 4.1 Qué es y qué no es (hechos)

- Una **lista** de GRAVITY es **un enlace `https`** de uno de **27 anfitriones** de servicios de música, con **nombre** (1 a 60), de **1 a 10 actividades** y **orden** (20 por actividad, tope de 100 por persona) (`contrato_musica.dart:36-60`; `fase-8-musica.md:265-293`). **No es** un reproductor, no tiene canciones adentro, no guarda cuenta, ni token, ni historial (`fase-8-musica.md:64-73`, RM3).
- **No hay entidad «canción»** en el proyecto: ni tabla, ni modelo, ni catálogo.
- «Abrir» llama a la app de música con **un toque** (`abridor_musica.dart:20-55`).
- Es un módulo **de Hábitos y personal** (RM2): cada persona ve las suyas; no lo usan la cuidadora, Casa, la cuenta maestra ni la tablet pública (`RepositorioMusicaNulo`, `contrato_musica.dart:5-14`).

### 4.2 Qué significa, con lo que hay, cada cosa que el dueño dijo

| El dueño dice | Qué significa en GRAVITY (honesto) | Qué NO se promete |
|---|---|---|
| **«Nuevas playlists»** / «hacer una lista» | **Crear una lista de GRAVITY**: **nombre** + **actividades** (dictados) + **enlace** (pegado). La playlist en sí vive en Spotify, YouTube Music, etc.; GRAVITY guarda el **enlace y el nombre** | Crear la playlist **dentro** de Spotify o YouTube Music |
| **«Agregar canciones»** (sentido 1) | **Guardar el enlace de una canción, álbum o artista suelto** como su propia lista de GRAVITY («Canción de la mañana»), con la actividad correspondiente | Que sea «una canción dentro de una lista»: GRAVITY no tiene esa estructura |
| **«Agregar canciones»** (sentido 2) | **Agregar una canción a una playlist que ya existe en tu servicio**: eso lo hace **tu app de música**. GRAVITY abre **tu lista** con un toque (4.5) y ahí la agregas | **No se puede hacer desde GRAVITY** sin integración con la cuenta (4.6) |
| **«Nombrar listas»** | Renombrar (`guardar` con `id`, `servicio_musica.dart:88`) | — |
| **«Esta lista también para leer»** | Agregar una actividad (hasta 10) | — |
| **«Pon primero la de cocinar»** | `ponerPrimero` (`servicio_musica.dart:105`) | — |
| **«Abre mi lista de cocinar»** | Muestra la tarjeta con **Abrir**; **un toque** la abre (4.5) | Que la voz abra el enlace sola (RM4, H5) |
| **«Qué canción suena»**, «pausa», «siguiente» | **Nada**: son controles de **otra app** (V2-b, no aprobado) | Todo control de reproducción |

### 4.3 El enlace no se dicta

Un enlace de 40 caracteres con símbolos **no se puede dictar** de forma fiable ni debe: un error de un carácter da otra lista. El enlace entra **solo por**:

1. **Pegar** (`Clipboard.getData`, ya usado en `app/lib/nucleo/seguridad/portapapeles_temporal.dart:24`, **sin paquete nuevo**), **solo cuando la persona toca «Pegar enlace»** (nunca se lee el portapapeles solo). Android 13 o más muestra un aviso del sistema cuando una app lee el portapapeles **[sin verificar]**. El enlace pasa por `mensajeDelEnlaceDeMusica` (`servicio_musica.dart:28-62`): `https`, 10 a 300 caracteres, sin coordenadas, de uno de los 27 anfitriones; se le quitan los parámetros de seguimiento al guardar (`limpiarEnlaceDeMusica`).
2. **Recibir un enlace compartido desde la app de música** (V1.1 de la spec de Música: **no aprobado**, `fase-8-musica.md:178`). Es **la vía más cómoda** para voz+compartir y se recomienda aprobarla (pregunta 7).
3. **Escribir** a mano.

**Consecuencia:** por voz se crea el **borrador** («Domingo de cocina · Cocinar · enlace: falta» en **rojo**). **Confirmar** queda **deshabilitado hasta que haya un enlace válido** (la lista sin enlace no es válida: `fase-8-musica.md:265`). La tarjeta ofrece **Pegar enlace**, **Abrir mi app de música** (para copiarlo) y **Escribir**. Si la persona sale de la app, el borrador **no se conserva** (3.7 y 3.9): se dice con la frase fija «Pega el enlace de la lista» al volver a pedirlo.

### 4.4 Frases y casos

(Hoy = viernes 11/dic/2026. Listas de prueba: *Cocina de domingo* [cocinar], *Fuerza A* [fuerza], *Calma* [descansar].)

| # | Frase | Resultado esperado |
|---|---|---|
| MU1 | «nueva lista para cocinar que se llame Domingo de cocina» | Tarjeta: nombre «Domingo de cocina», actividad Cocinar, enlace **faltante** (rojo); botón Pegar enlace |
| MU2 | (MU1, con enlace pegado de un anfitrión permitido) | Enlace válido; el servicio (p. ej. «Spotify») se muestra; Confirmar habilitado |
| MU3 | (MU1, con enlace de una página de mapas) | «Pega aquí solo listas de música…» (mensaje de `mensajeDelEnlaceDeMusica`); no se guarda |
| MU4 | «crea una lista para leer y descansar» | Dos actividades (Leer principal, Descansar); pregunta el nombre (no hay nombre) |
| MU5 | «ponle Calma a esa lista» (tras MU4) | Nombre = «Calma» (usa el contexto de la hoja, 3.7) |
| MU6 | «renombra la de cocinar a Domingos» | Cambio de nombre de *Cocina de domingo*; si hay dos de cocinar, pregunta «¿Cuál lista?» |
| MU7 | «pon la de fuerza primero» | `ponerPrimero` en la actividad Fuerza |
| MU8 | «también para el gimnasio» (tras elegir una lista) | Agrega actividad (hasta 10) |
| MU9 | «quita la lista Calma» | Tarjeta de quitar; Confirmar; «Deshacer» 10 s |
| MU10 | «abre mi lista de cocinar» | Tarjeta con **Abrir**; **no** se abre sola (H5); un toque abre; si no se pudo: «No se pudo abrir. Abre tu app de música y busca tu lista.» |
| MU11 | «agrega la canción Amanecer a mi lista» | **No se puede**: tarjeta explicativa «GRAVITY no agrega canciones dentro de tu lista de Spotify. Ábrela y agrégala ahí» con **Abrir mi lista**; no escribe nada |
| MU12 | «guarda esta canción para la bici» (con un enlace copiado) | Lista de una canción, actividad Bicicleta; el **nombre** se pregunta |
| MU13 | «lista» (sin más) | Pregunta «¿De compras o de música?» |
| MU14 | 21.ª lista en una actividad | «Ya tienes 20 listas para esto; quita una.» |
| MU15 | 101.ª lista | «Llegaste al tope de listas.» (sin culpa) |
| MU16 | El nombre dictado trae un nombre de persona | Aviso fijo «Mejor no escribas nombres de personas»; no se bloquea (el servidor no puede vigilarlo, `fase-8-musica.md:267`) |

### 4.5 «Abrir» y la regla de que la voz no abre enlaces

La regla de la spec de Música (RM4, CA-M-17, PM-10) se **conserva entera**: la voz **no** llama a `abrirEnlace`. La hoja muestra la tarjeta y el **botón Abrir es el toque**. Ese toque llama a `AbridorDeMusica.abrir` (`abridor_musica.dart:51-54`), que vuelve a validar `https` y anfitrión.

**Idea opcional (choque a decidir, pregunta 8).** *«Busca Amanecer»* podría **abrir la búsqueda** del servicio de música con un enlace de búsqueda, con un toque. Eso **manda al servicio de música lo que se dijo** (el título), no a una IA, y requiere conocer el formato de la dirección de búsqueda de cada servicio **[sin verificar]**; además el abridor hoy solo acepta direcciones de un anfitrión de música **como lista**, no distingue una búsqueda. No se incluye en la primera entrega.

### 4.6 Qué requeriría una integración con Spotify o YouTube Music, y qué no se puede prometer

Hoy está **descartada y no recomendada** en la spec de Música (`fase-8-musica.md:208-217`, «V2-c: Spotify con cuenta»). Para que «agrega esta canción a mi playlist» **funcionara desde GRAVITY** haría falta, como mínimo **[todo sin verificar: no se leyeron los términos ni la documentación de ningún servicio en esta sesión]**:

| Requisito | Qué implica |
|---|---|
| Iniciar sesión del dueño en el servicio (OAuth) | Un paquete y un **token guardado en el equipo**: choca con RM3 «sin cuenta, sin token» y con D3 si algún día pasa por la nube |
| Registrar GRAVITY como app ante el servicio | Cuenta de desarrollador, política de privacidad, y los **límites y requisitos de cada servicio** (cuotas, número de usuarios permitidos, revisión), que cambian |
| Buscar la canción en el catálogo del servicio | Lo dicho («Amanecer») **sale al servicio** (no es una IA, pero sale del teléfono) y la búsqueda por voz tiene errores |
| Permisos de **modificar playlists** | Por separado de leer |
| **Términos de uso** | Licencias y restricciones sobre qué se puede hacer con el catálogo, **que hay que leer en la fuente oficial antes de decidir** |

**Lo que NO se puede prometer en ningún caso:** reproducir audio dentro de GRAVITY, descargar canciones, grabar o guardar audio de servicios, extraer pistas o portadas, ni mezclar el audio de la app con el de la música (el foco de audio es V2-a, no aprobado, `fase-8-musica.md:188-197`). **Licencias y términos:** esta especificación **no** afirma qué permite ni qué prohíbe ningún servicio; si el dueño quiere esa integración, el primer paquete es **leer los términos y la documentación oficiales** y decidir con eso (pregunta 6).

### 4.7 Datos, roles y privacidad de Música por voz

- **Datos:** los de siempre (`hab_musica_listas`, RLS «solo tú»). **Sin migración.** Sin historial de voz.
- **Nunca a la IA ni a las bocinas** (RM1; D6): la hoja de voz **no** manda nombres de listas ni enlaces a nadie; la voz de salida **no** los dice (3.8).
- **Roles:** dueño, coadministrador y familiar con Hábitos; fuera: cuidador, Casa, cuenta maestra, tablet pública (el repositorio es el nulo y **la herramienta no existe**).
- **Palabras bloqueadas para la nube:** «lista», «playlist», «canción», «música» (3.4).

---

## 5. Bicicleta y gimnasio

### 5.1 Alcance y límites (hechos)

- **La bici:** rutas **escritas a mano**, **solo en el equipo** (`ubicacion_local`, cifrado), **sin GPS ni mapa** (V2 no aprobada) (`rutas.dart:1-8`). Una salida registra fecha, duración, distancia, desnivel, superficie, esfuerzo, clima, bicicleta y «salí acompañado» (casilla sin identidad). **La ruta nunca sale del teléfono sin consentimiento** (y hoy no hay ningún consentimiento que lo permita: `fase-8-habitos-bicicleta.md:668-670`; D21, excepción de pareja solo para día, hora y duración, `DECISIONES.md:606`).
- **El gimnasio:** una sesión de hoy (A, B, C; R1, R2), series con repeticiones, segundos, **placa de la pila** (no kilos) o banda; descanso con temporizador; «Una serie, un toque» (`controlador_sesion.dart:278`).
- **Molestias y dolor:** tipo `salud_local`, **nunca salen del equipo** (`fase-8-habitos-gimnasio.md:1000`); **no se capturan por voz** (5.4).

### 5.2 Bicicleta: planear la salida del sábado

**Lo que el dueño puede decir** (solo en el **teléfono** y la **tablet personal**; la laptop y la tablet pública no muestran rutas, `rutas.dart:6-7`):

| # | Frase | Resultado esperado |
|---|---|---|
| BI1 | «el sábado la ruta Los Pinos» | `elegirRuta(sábado 12/dic, rutaId)`; si no hay ruta con ese nombre, pregunta «¿Quieres crearla?» |
| BI2 | «ruta nueva Los Pinos cuarenta y dos kilómetros mixta dificultad tres» | Tarjeta: nombre «Los Pinos», distancia 42000 m, superficie mixta, dificultad 3; resto vacío. **Confirmar** crea la ruta **en este equipo** |
| BI3 | «desnivel seiscientos metros, tres horas» | Completa desnivel (600 m) y tiempo estimado (180 min) |
| BI4 | «nota: cruzar por el puente viejo» | Campo `nota` (≤ 200) con el texto libre **solo en el equipo** |
| BI5 | «el sábado salgo a las ocho» | `cambiarHoraSalida(480)` (`servicio_bicicleta.dart:1067`); si choca, el aviso ya existente (no impide guardar) |
| BI6 | «salí» (hoy sábado o domingo) | `marcarSali()` (1 toque en la tarjeta) |
| BI7 | «hice cuarenta y dos kilómetros en tres horas diez, mixta, esfuerzo cuatro» | `guardarSalida`: distanciaM 42000, duracionMin 190, superficie mixta, esfuerzo 4 |
| BI8 | «salí con mi pareja» | Marca **solo** «salí acompañado» (casilla). **No** guarda ningún nombre ni lo comparte |
| BI9 | «el domingo por la lluvia» (con BI7) | Fecha = domingo 13 (la semana empieza el lunes) |
| BI10 | «cuarenta y dos kilómetros» sin más, desde cualquier otra pantalla | «¿Es una salida de la bici?» (sin contexto no se adivina) |
| BI11 | Enlace de mapa dictado | **No se acepta**: «Pega el enlace de la ruta» (como la música: no se dicta un enlace); los enlaces con coordenadas viven en el tipo local |
| BI12 | «dónde estoy», «cómo llego», «navega» | «Eso se hace en la pantalla» (no hay GPS ni mapa) |

**Lo que NO se dicta:** coordenadas, direcciones de casa, el contacto de emergencia y su teléfono (`fase-8-habitos-bicicleta.md:702`).

### 5.3 Seguridad en la bici: nada que distraiga

1. **Con el cronómetro de la salida en marcha** (`empezarCronometro`, `servicio_bicicleta.dart:652`) **la hoja de voz no se abre** desde Bicicleta ni desde Hoy: se ve «Termina la salida para hablar». La voz de salida está en silencio.
2. **Registrar lo que hice** se hace **al terminar**, parado (`fase-8-habitos-bicicleta.md:356-366`).
3. **Planear** (BI1 a BI5) se hace **antes** de salir, en casa.
4. **V2 (mapa, GPS en vivo) no está aprobada**: cualquier «voz durante la ruta» **queda fuera** y exigiría una especificación de seguridad propia (botones grandes, voz breve, bloqueo táctil: `fase-8-habitos-bicicleta.md:845`).
5. El texto de seguridad de siempre («Esta guía no sustituye tu prudencia ni las reglas de tránsito») no cambia.

### 5.4 Gimnasio: marcar series y la sesión en curso

**Contexto obligatorio:** las órdenes de gimnasio **solo** se interpretan **dentro de la sesión en curso** (micrófono contextual en `sesion_en_curso.dart`); fuera de ella no se adivinan (BI10, MU13). Gramática **restringida** (3.9).

| # | Frase (sesión en curso) | Resultado esperado |
|---|---|---|
| GI1 | «hice diez» | Tarjeta: serie del ejercicio actual, 10 repeticiones; **placa**: la sugerida (ámbar) |
| GI2 | «hice diez con la placa cinco» | Reps 10, `cargaPasos` 5 |
| GI3 | «hice diez con cuarenta kilos» | **Los kilos no se guardan** (PG-04: la carga es en pasos): si el dueño **confirmó** cuántos kilos vale una placa (campo `confirmado` del aparato, `fase-8-habitos-gimnasio.md:331`), se convierte y la tarjeta muestra «placa N» en ámbar; si **no**, pregunta «¿En qué placa?» con botones. Nunca se inventa el valor del Marcy (`fase-8-habitos-gimnasio.md:193`, CA-G-04) |
| GI4 | «veinte segundos» | Serie por tiempo (`segundos`, p. ej. plancha) |
| GI5 | «con la banda azul» | `bandaId` de la banda de ese nombre en el inventario de la persona; si no existe, pregunta |
| GI6 | «otra igual» | Repite reps y placa de la serie anterior |
| GI7 | «deshacer» | Lleva el foco al botón Deshacer (5 s) |
| GI8 | «siguiente ejercicio» · «saltar descanso» | **Controles de pantalla** (no escriben datos): mueven el índice o el temporizador (`saltarDescanso`, `controlador_sesion.dart:448`) |
| GI9 | «terminé la sesión» | Tarjeta de `terminar` con Confirmar grande |
| GI10 | «me duele la rodilla» / «molestia» | **No se procesa.** «Eso lo anotas tú en la pantalla de molestias.» No se guarda la frase (dato de salud local, D13, y palabra bloqueada, 3.4) |
| GI11 | Frase que no calza con la gramática (letra de la música) | «No te entendí.»; **no** se guarda ni se muestra |

**Cómo se confirma sin las manos** (choque con «manos libres», pregunta 4): la tarjeta de la serie trae un **botón Confirmar de 72 dp** con los valores ya puestos; el flujo es: **hablar (dedo puesto) → mirar → un toque**. Es lo mismo que hoy («Una serie, un toque»), pero **sin tocar − y +**. Si el dueño aceptara «listo» hablado solo para series (reversible con Deshacer, sin dinero, sin datos de salud), es una **excepción acotada** que hoy **no** se propone.

**Modo foco y música:** la voz de salida va **apagada** durante el descanso (R-M-7); el aviso del fin del descanso sigue siendo **vibración y marca visual** (`fase-8-habitos-gimnasio.md:753`).

### 5.5 Datos, roles y privacidad de bici y gimnasio por voz

- **Datos:** los de siempre. Las **rutas** y el vínculo salida↔ruta **no suben**; las **salidas** y las **series** suben a tu hogar con RLS «solo tú» como hoy. **Sin migración.**
- **Nunca a la IA ni a las bocinas.** Ni «bici» ni «entrenamiento» salen del dispositivo (`orden_bicicleta.dart:1-30`); el filtro del servidor es segunda puerta (H7).
- **Roles:** dueño, coadministrador y familiar (Hábitos es de cada quien); **no** cuidador, Casa, cuenta maestra ni tablet pública.
- **Pareja:** el modo pareja de la bici comparte **solo día, hora y duración** (`DECISIONES.md:606`); la voz **no** agrega nada a lo compartido ni dice con quién.
- **La frase dictada jamás va a notificaciones, bitácora ni registros** (los títulos de aviso siguen siendo los discretos del catálogo).

---

## 6. Lista de compras de comida

### 6.1 Qué hay y para quién (hechos)

La lista simple de Alimentación (`servicio_presupuesto_simple.dart`) tiene `nombre` (hasta 80), **cantidad en milésimas**, **precio unitario en centavos**, **tienda** (hasta 60 caracteres), **unidad** y semana. El gasto es **del hogar** (`DECISIONES.md:647`). **Permisos:** dueño y pareja agregan, editan, marcan y regresan todo; el **familiar** agrega y edita **solo lo suyo**, no marca comprado y ve el indicador, no las cifras (`permisos_presupuesto_simple.dart:79-95`; `DECISIONES.md:676`). Los precios **nunca** van a la IA ni a las bocinas (`DECISIONES.md:647`, `fase-8-alimentacion-presupuesto-simple.md:103`).

### 6.2 Qué se puede decir

| # | Frase | Resultado esperado |
|---|---|---|
| CO1 | «agrega leche» | Una tarjeta: «Leche», cantidad 1 (ámbar), sin unidad, sin precio |
| CO2 | «agrega leche, huevo y jitomate» | **Tres** tarjetas en un lote (un solo «Guardar todo (3)») |
| CO3 | «dos kilos de tortillas a treinta y ocho el kilo» | Tortillas, 2 kg, **precio unitario 3800** (centavos), unidad kg |
| CO4 | «medio kilo de queso» | Cantidad 500 milésimas de kg (0.5) |
| CO5 | «kilo y medio de manzana» | 1,500 milésimas de kg |
| CO6 | «cuarto de kilo de jamón» | 250 milésimas de kg |
| CO7 | «un manojo de cilantro» | Cilantro, 1, **manojo** (requisito H4) |
| CO8 | «una bolsa de arroz» | 1 bolsa (requisito H4) |
| CO9 | «dos rollos de papel» | 2 rollos (requisito H4) |
| CO10 | «una docena de huevo» | 1 docena (**no** se divide entre 12, `tienda_unidad_test.dart:451`) |
| CO11 | «en Soriana» (tras CO2) | Tienda «Soriana» en las tres (atributo compartido, como en Finanzas 4.5) |
| CO12 | «ya compré la leche» | `marcarComprado` de «Leche» (si hay una sola coincidencia); sin precio → se pregunta o queda sin precio |
| CO13 | «compré la leche a veintidós pesos en Soriana» | Comprado, precio unitario 2200, tienda Soriana |
| CO14 | «pagué ciento veinte por todo el jamón» (precio **total**) | **Pregunta** «¿Precio por kilo o total?»; si es total, se **calcula** el unitario y la tarjeta muestra el total resultante **redondeado** (si no divide exacto, ver 6.4) |
| CO15 | «cambia la leche a dos litros» | `editar`: cantidad 2, unidad l |
| CO16 | «quita el cilantro» | `borrar` del pendiente (solo lo propio si es familiar) |
| CO17 | «qué falta» | **C0**: lee nombres y cantidades con `pendientesSinDinero`, sin precios; solo si la lectura en voz está activada |
| CO18 | «cuánto queda» | **Pantalla:** el restante en cifras (para quien ve cifras: dueño y pareja); **voz:** solo `cabe`, `yaCasi` o `sePaso` (3.8) |
| CO19 | «leche» dos veces (ya en la lista) | Ámbar «Ya está en la lista» con «Es otro» o «Sumar» |
| CO20 | Familiar dice «ya compré la leche» | **No hay** herramienta `voz_lista_comprado` para él: «Eso lo marcan el dueño o la pareja» (frase fija `soloPorPantalla`) |
| CO21 | «agrega una pieza de pan» a las 3 a.m. | Igual (no hay horario): se agrega a la semana de hoy |

### 6.3 Unidades: el conjunto cerrado de 13

**Conjunto cerrado:** `kg`, `g`, `l`, `ml`, `pieza`, `paquete`, `caja`, `botella`, `lata`, `docena`, **`manojo`, `bolsa`, `rollo`** (migración `20261176…sql:1-30`; CHECK de la tabla y validador en el servidor). **Requisito previo H4:** el enum `UnidadCompra` (`unidad_tienda.dart:35-45`) **debe ampliarse a 13** (agente `alimentacion`) antes de que la voz las ofrezca.

| Se dice | Unidad |
|---|---|
| «kilo(s)», «kilogramo» | `kg` |
| «gramo(s)» | `g` |
| «litro(s)» | `l` |
| «mililitro(s)» | `ml` |
| «pieza(s)», «unidad» | `pieza` |
| «paquete(s)» | `paquete` |
| «caja(s)» | `caja` |
| «botella(s)» | `botella` |
| «lata(s)» | `lata` |
| «docena(s)» | `docena` |
| «manojo(s)», «ramo» | `manojo` |
| «bolsa(s)» | `bolsa` |
| «rollo(s)» | `rollo` |

Cualquier otra palabra («costal», «sobre») **no se mapea**: la unidad queda vacía y se pregunta «¿En qué unidad?» con botones de las 13. Nunca se adivina.

**Cantidades habladas** (a **milésimas**): enteros, «medio» (500), «cuarto» (250), «tres cuartos» (750), «y medio» (+500), decimales («dos punto cinco»); las ambiguas («dos cincuenta») **se preguntan**. Tope: 9,999.999 (`dinero.dart:19`).

### 6.4 Precio, tienda y «cuánto queda»

- **Precio:** el dueño dice **precio por unidad** («a treinta y ocho el kilo»); el **total** del renglón lo calcula la app. Se usan los números de **dinero** (centavos, R1 y R2 de `dinero.dart`) del dominio de Finanzas **solo** para el parseo de montos de la lista: **`alimentacion_dominio` no debe importar `finanzas_dominio`**; el parseo de montos se obtiene del `voz_dominio` neutral (3.3), que expone **solo** «un monto dicho → centavos» sin conocer cuentas, categorías ni libro. Tope del precio unitario: 10,000,000 centavos (`dinero.dart:16`).
- **Redondeo del total dicho (CO14):** cuando el total no divide exacto por la cantidad, el precio unitario sería fraccionario y la lista guarda **centavos enteros**. Cómo redondea `totalDeRenglon` **[sin verificar]**; mientras no se verifique, la voz **no acepta el total**: pregunta «¿Precio por [unidad]?» y el dueño lo dice o lo escribe (pregunta 13).
- **Tienda** (hasta 60, `fase-8-alimentacion-presupuesto-simple.md:508`): la «tienda más barata» se decide por el último precio y se muestran varias tiendas (`DECISIONES.md:691`, punto a). Por voz solo se **fija** la tienda dictada; la comparación se ve en pantalla.
- **«Cuánto queda»:** el monto semanal y el restante son **dinero**: **solo en pantalla** y solo para quien ve cifras. La voz de salida dice **solo** el indicador (`cabe`, `yaCasi`, `sePaso`), con el umbral «Ya casi» editable (`DECISIONES.md:684`).
- **Cerrar la compra en Finanzas** (`registrarCompraEnFinanzas`, `servicio_presupuesto_simple.dart:686`): **fuera** de esta tanda: por voz **no** se crea ningún movimiento de Finanzas desde la lista (es una escritura de dinero con otro flujo, D35/D36).

### 6.5 Datos, roles y privacidad de la lista por voz

- **Sin migración** (el servidor ya tiene las 13 unidades). Sin historial de voz.
- **Voz y precios:** la hoja de la lista corre en `PantallaSegura` y **respeta «montos ocultos»**: los precios dictados se **ocultan** en la tarjeta y la burbuja «Tú» con el modo privado.
- **Roles:** dueño y pareja todo; **familiar**: solo `voz_lista_agregar`, `voz_lista_editar` y `voz_lista_quitar` **de lo suyo**; **no** cuidador, Casa, cuenta maestra, tablet pública. **La bocina sigue sin «agrega leche a la lista»** (D6, `DECISIONES.md:160`): eso va por teléfono o laptop.
- **Palabras bloqueadas para la nube:** «precio», «tienda», «lista», «súper» (3.4).

---

## 7. Ampliación de Finanzas: depósitos, retiros y transferencias por voz

> Esta sección **amplía** `fase-8-finanzas-registro-por-voz.md` (que dejaba esto «fuera de esta tanda», `:230` y `:682`). Decisión del dueño del 11/dic/2026 (`DECISIONES.md:691`, punto c). **Todo lo de dinero es solo local** (D3), **nunca a bocinas** (D6) y **siempre se confirma** (regla 6).

### 7.1 Qué entiende y qué movimiento produce

| Se dice | Tipo (`TipoMovimiento`, `libro.dart:135-153`) | Cuenta origen → destino | Notas |
|---|---|---|---|
| «deposité tres mil en BBVA» | `transferencia` | **Efectivo** del libro → BBVA (débito) | Depósito de efectivo al banco |
| «metí quinientos a mi cuenta» | `transferencia` | Efectivo → la cuenta dicha o la última usada (ámbar) | — |
| «retiré quinientos del cajero» | `transferencia` | Cuenta de **débito/banco** → **Efectivo** | Retiro de efectivo |
| «pasé dos mil de BBVA a la Nu débito» | `transferencia` | Entre cuentas **propias** líquidas | Puede ser de otro libro (aportación): `registrarMovimiento` lo permite para `transferencia` (`servicio_finanzas.dart:529-535`) |
| «le mandé mil a mi pareja» · «aporté tres mil a la casa» | **Transferencia entre personas** (propuesta, 7.3) | Por una de las **tres rutas** permitidas (`transferencias.dart:23-35`) | **No** mueve nada hasta que el receptor confirme |
| «pagué mil quinientos a la Nu desde BBVA» | `pagoDeuda` (**abono**) | Cuenta líquida → la cuenta pasivo de la deuda (`servicio_fase2.dart:476-520`) | Sube lo disponible de la tarjeta (D35) |
| «me depositaron mil» · «me cayeron mil» | **Ingreso extra** (ya construido) | — | **No** es un depósito propio |
| «pasé mil a ahorro» · «retiré de ahorro» | **Fuera** (bolsas y retiros de ahorro exigen señal: `servicio_fase2.dart:962`, `necesitaConexion`) | — | `esoNoPorVoz`; se abre la pantalla de ahorro con el monto puesto |

**La palabra «depósito» es ambigua** («yo deposité» frente a «me depositaron»): el intérprete **pregunta** cuando solo oye «depósito» o «depositaron» sin sujeto claro («¿Lo depositaste tú o te lo depositaron?», dos botones). Nunca se adivina: son movimientos distintos (transferencia propia frente a ingreso).

### 7.2 Cuenta origen y cuenta destino

1. Se resuelven con el **mismo resolutor** que el gasto (`resolutor.dart`): `normalizarTexto`, apodos del hogar, y **solo cuentas de libros donde la persona puede escribir** (D5/D19).
2. **Origen ≠ destino:** si la frase nombra la misma cuenta dos veces, pregunta.
3. **Dos cuentas con el mismo nombre** (`BBVA débito` y `BBVA crédito`) → pregunta con botones, **nunca** se elige.
4. **Sin cuenta dicha:** depósito = origen **Efectivo** si hay una sola de efectivo; retiro = destino **Efectivo**; lo demás **no se adivina** (rojo, se pregunta con botones). La «última cuenta usada» (`sugerencias.dart`) solo propone en **ámbar** para el lado del banco.
5. **Cuenta de un libro sin permiso de escritura:** se trata como desconocida (no se revela que existe).
6. **Origen y destino de libros distintos:** solo para `transferencia` y `pagoDeuda` (`servicio_finanzas.dart:529-535`); si son de libros que la persona **no puede escribir los dos**, no se ofrece.
7. **Libro representado (Papá, D19) desconectado (D32):** ni la cuenta ni la palabra «papá» se resuelven.
8. **Saldo:** si la cuenta de origen quedaría en negativo, aviso **ámbar** «La cuenta quedaría en negativo» **solo si** el dominio ya calcula el saldo de forma confiable **[sin verificar la función exacta]**; **no bloquea** (misma regla que el registro manual).

### 7.3 Transferencia entre personas

La transferencia entre personas **nunca la registra una sola persona** (`ESTRUCTURA_APP_PRESUPUESTO_SEMANAL.md:172`): se **propone** y **el receptor la confirma** (`transferencias.dart:1-12`, `fin_proponer_transferencia`, `:419`; el servidor es quien registra el movimiento al confirmar).

- La voz **solo propone**: la tarjeta dice «**Proponer** una transferencia» (no «Transferir»), muestra la ruta (p. ej. «Pareja → dueño») y el monto; **Confirmar** = enviar la propuesta. La frase fija de salida (si la voz de salida está activa): «Propuesta enviada. Falta que la confirme la otra persona.» (`anunciaResultado`: se omite en tablet, modo Casa y modo privado.)
- **Rutas permitidas:** las tres de siempre (pareja→dueño, dueño→casa, pareja→casa). **Papá→persona** queda **fuera** por D32.
- **Sin señal se encola** (decisión del dueño, 11/dic/2026; migración `20261179`, `fin_proponer_transferencia` idempotente por `p_id`): la propuesta se guarda en la cola sin conexión (tipo `finanzas.transferencia.proponer`, `contrato_transferencias.dart`) con su **id (UUID) y su fecha fijados al encolar**, y se envía al volver la red **sin duplicarse**. La tarjeta dice, con texto fijo y sin cifras, «Se enviará cuando haya señal.». Un doble toque manda el mismo id y no crea otra. Detalle en 7.7.
- **Quién ve qué:** la voz **no** muestra la propuesta a otros; el receptor la ve en su sesión.

### 7.4 Límite de tarjeta (D35), sin excepciones

La regla vigente: «una compra con tarjeta que excede lo disponible se bloquea **sin excepciones**; un abono sube lo disponible» (`DECISIONES.md:645`). Decisión del dueño (11/dic/2026): la regla D35 **también** bloquea un retiro o una transferencia que **sale de una tarjeta de crédito** y excede lo disponible. En el dominio lo hace `esDisposicionConTarjeta` / `esCompraConTarjeta` (`limite_tarjeta.dart`) y lo repite el repositorio (`exigirLimiteDeTarjeta`); el servidor lo hace la migración `20261177` con el mismo mensaje (`FN001`). Por voz:

| Caso | Regla |
|---|---|
| **Gasto con tarjeta** en el mismo lote | Sigue **igual** (`excesoDeCompras` junto con todo el lote; Guardar deshabilitado si una no cabe; botón único **Registrar pago**) |
| **Retiro o transferencia con una tarjeta de crédito como ORIGEN** («saqué dos mil de la Nu en el cajero») | **No se registra por voz** (H3, `retiroDeTarjeta`): aunque el límite ya lo revisa, el libro hoy **rechaza** una transferencia de un pasivo a un activo (`fin_a_validar`, 22023), así que una disposición de efectivo con tarjeta no existe como movimiento. Aviso fijo y se ofrece lo manual. **Pendiente (backend/dueño):** si algún día el libro admite la disposición de efectivo, la voz podrá ofrecerla pasando por el mismo límite |
| **Pago de una tarjeta con otra tarjeta de crédito** (origen = tarjeta) | **No se ofrece**: el origen de un pago debe ser una cuenta **líquida** (efectivo o banco) |
| **Pago de tarjeta (abono)** | Es un `pagoDeuda`; sube lo disponible. En un **lote mixto** («pagué dos mil a la Nu y compré tres mil de tele con la Nu») la voz **ordena los pagos antes de las compras**, porque el servidor revisa **una por una** (`D36`: una compra encolada cuyo abono subió después se reintenta, pero el orden correcto evita el rechazo `FN001`). `excesoDeCompras` ya suma los abonos del lote (`limite_tarjeta.dart:321-326`) |
| **Cargos del banco, intereses, importaciones** | Quedan fuera de la voz (como hoy) |
| **Servidor** | `FN001` y la cola con **24 h** hacia «Por revisar» **no cambian** (D36). La voz **no** tiene camino distinto ni forma de saltarla |
| **Intereses de un pago** | La voz paga **solo capital**; los intereses y el IVA (gasto financiero) se registran con el estado de cuenta (`libro.dart:151-152`). Si la persona dice «pagué mil con intereses», la hoja ofrece abrir lo manual |

### 7.5 Confirmación siempre, y las dobles

1. **Toda** tarjeta de depósito, retiro, transferencia o pago pide **Confirmar con un toque** (C1). **La voz no confirma** (3.5).
2. **Segundo toque (C2):** desde **$100,000**, **monto atípico** (5 × percentil 90 de 90 días en esa pareja de cuentas, con ≥ 5 movimientos; sin historial, desde $5,000, igual que el gasto) y **posible duplicado** (misma pareja origen→destino y monto en 10 minutos). **Tope duro** de $1,000,000: «no lo registro por voz».
3. **Entre cuentas propias: confirmación solo de la persona.** Entre **personas**: la propuesta la confirma quien la hace y **luego** la otra.
4. **El monto va en grande y en letra**, con la **cuenta origen y la destino** en filas separadas y con un **icono de flecha** (nada solo por color). Es el error más caro: «quince/cincuenta», «depósito» frente a «retiro», origen frente a destino **invertidos**. La tarjeta **resalta en ámbar la dirección** («Sale de Efectivo → entra a BBVA») cuando el verbo es ambiguo.
5. **Libro solo-agregar:** ningún movimiento se borra; «Deshacer» es un **contraasiento con motivo** (`servicio_finanzas.dart:342-350`). Un movimiento **anulado** no vuelve a contar para el límite.
6. **Libro representado:** pide **motivo** y va en nombre del titular (`_quien`), como el gasto (`fase-8-finanzas-registro-por-voz.md:468`).
7. **`via = voz`** en cada movimiento (`ViaCaptura.voz`, `libro.dart:167`): requisito H6 (`armarMovimiento` con `via`).

### 7.7 Estado de la implementación (11/dic/2026)

**Hecho (dominio + app, probado con el reconocedor falso):**
- `paquetes/finanzas_dominio/lib/src/voz/traspasos_voz.dart`: `interpretarTraspaso`, preguntas con botones (`sujetoDelDeposito`, `monto`, `origen`, `destino`, `subcuenta`), `revisarTraspasos` (D35 con `excesoDeCompras`, monto muy alto desde $100,000, atípico, posible duplicado en 10 minutos) y `movimientoDeTraspaso` (`via = voz`).
- App: tarjeta `TarjetaTraspasoVoz` (monto grande y en letra, origen y destino en renglones con flecha, dirección en ámbar si el verbo fue ambiguo, avisos de segundo toque, bloqueo D35 con «Registrar pago», montos ocultos con S8) y `SesionVoz.confirmarTraspaso`.
- **Un toque confirma; la voz no.** «Guardar», «confirmar» o «listo» solo llevan el foco al botón (`enfocarGuardar` / `enfocarConfirmar`).
- «Depósito» ambiguo se pregunta; «me lo depositaron» pasa al ingreso extra ya existente (sin mover efectivo).
- Entre personas **solo propone** (`RepositorioTransferencias.enviarPropuesta`, `fin_proponer_transferencia`), con las tres rutas; pide la **cuenta propia de la que sale** (`p_cuenta_origen`; si hay una sola, sale sola en ámbar) y, a la casa, la subcuenta, con botones. «Papá» no existe: sin ruta ni nombre.
- **Propuesta sin señal (11/dic/2026):**
  - **Contrato con el servidor:** `p_id` (el id de la tarjeta, generado al armarla y el mismo en todos los reintentos), `p_cuenta_origen`, `p_destino_persona` (nulo si va a la casa; se fija al armar la tarjeta), `p_monto_centavos`, `p_fecha` (**siempre**, fijada al encolar), `p_nota` (la voz no manda nota) y `p_subcuenta`. El registro de la cola usa el mismo id.
  - **Cola:** tipo `finanzas.transferencia.proponer` (personal: nunca desde la tablet de la casa), nivel de subida 3 (después de cuentas y subcuentas), espera creciente de la cola (hasta 20 intentos) y **expiración a los 7 días** sin poder enviarse (pasa a «Por revisar», no se manda). Con red o 5xx se reintenta con el mismo `p_id`.
  - **Rechazo definitivo** (`23505`, `42501`, `22023`; cualquier otro código no transitorio igual): no se reintenta, sale de la cola (descartado) y la persona lee un motivo en español sin códigos, cifras ni el texto del servidor (`traducirErrorDeTransferencia`). Si pasa al enviar desde la tarjeta, la tarjeta se quita y el aviso sale en pantalla; si pasa después, en segundo plano, queda en «Por revisar» con ese motivo.
  - **Éxito:** estado «pendiente de respuesta del receptor»; tras un reenvío se lee el estado real desde `fin_transferencias` (el receptor pudo responder entre tanto) y la lista de transferencias se vuelve a leer cuando la cola sube lo pendiente.
  - **Privacidad:** la frase dictada nunca llega a la cola ni a un error (solo ruta, cuenta, monto y fecha ya confirmados); el aviso es texto fijo; ningún monto en notificaciones, registros ni errores. Pruebas: `test/nucleo/cola/cola_transferencias_test.dart`, `test/modulos/finanzas/voz/pantalla_voz_traspasos_test.dart` (frase centinela) y `paquetes/finanzas_dominio/test/voz/voz_traspasos_test.dart`.
  - **Hallazgo corregido:** el cliente llamaba a `fin_proponer_transferencia` con la firma vieja (`p_ruta`), que la migración `20261133` ya había eliminado; ahora usa la firma real (`p_id`, `p_cuenta_origen`, `p_destino_persona`…) también en la pantalla manual de Transferencias, que ahora pide «Sale de» cuando hay más de una cuenta propia.
- Movimientos propios: `ServicioFinanzas.registrarMovimiento(via: voz, id: …)`; el id se genera al armar la tarjeta, así que un doble toque no duplica. Pago de tarjeta = `pagoDeuda` líquida → pasivo.

**Recortes de esta primera entrega (documentados, no inventados):**
1. **Un traspaso por frase** (`unTraspasoPorFrase`). Un lote mixto (FT14: pago y compra en la misma frase) **no** se admite: se dicen por separado; el límite se revisa igual en cada guardado.
2. **La fecha es siempre hoy** (`traspasoSoloHoy`).
3. **Ahorro** queda fuera (`ahorroNoPorVoz`).
4. **Saldo negativo en ámbar (7.2, punto 8): no implementado**; sin función de saldo verificada.
5. Un depósito, retiro o traspaso en un libro **representado** no se ofrece (Papá no existe para la voz).
6. La confirmación del receptor de la propuesta sigue en la pantalla de Transferencias; la voz no la confirma.

**Pendiente para backend / dueño (no se inventó nada):**
- Disposición de efectivo con tarjeta de crédito (FT7): exige que `fin_a_validar` admita pasivo → activo; hoy responde 22023.
- ~~Propuesta sin señal~~: **resuelto** (11/dic/2026): se encola con la operación idempotente de la migración `20261179` (ver 7.7). Queda pendiente de verificar contra un servidor real (no hay uno en esta sesión) y, en un dispositivo, la experiencia sin señal de punta a punta.
- Mensaje `FN001` para retiros/transferencias desde tarjeta: la app usa el mismo texto que para gastos (`ExcesoDeLimite.texto`); una prueba lo compara con las migraciones `20261159` y `20261177`.

### 7.6 Casos de frase (hoy = viernes 11/dic/2026; cuentas inventadas: *Efectivo*, *BBVA Débito*, *Nu Débito*, *Nu Crédito*, *Compartida*)

| # | Frase | Resultado esperado |
|---|---|---|
| FT1 | «deposité tres mil en BBVA» | `transferencia` Efectivo → BBVA Débito, 300000; origen y destino en filas; pide Confirmar |
| FT2 | «depositaron mil quinientos» | **Pregunta** «¿Lo depositaste tú o te lo depositaron?» |
| FT3 | «me depositaron mil quinientos» | **Ingreso extra** (flujo existente) |
| FT4 | «retiré quinientos del cajero de BBVA» | Transferencia BBVA Débito → Efectivo, 50000 |
| FT5 | «retiré quinientos» (sin cuenta, una sola de débito) | Origen BBVA Débito en ámbar (única), destino Efectivo |
| FT6 | «retiré quinientos» (dos de débito) | Pregunta «¿De qué cuenta sale?» con botones |
| FT7 | «saqué quinientos de la Nu crédito» | **Rechazado por voz** (H3): `esoNoPorVoz` + abrir manual con el monto |
| FT8 | «pasé dos mil de BBVA a Nu Débito» | Transferencia entre cuentas propias, 200000 |
| FT9 | «pasé dos mil de BBVA a BBVA» | Pregunta (origen igual a destino) |
| FT10 | «aporté tres mil a la casa» | **Propuesta** dueño → casa, 300000 (necesita señal) |
| FT11 | «le pasé mil a mi pareja» (la persona es el dueño) | **Sin ruta permitida** dueño→pareja: se ofrece lo manual; **no** se inventa una ruta |
| FT12 | «pagué mil quinientos a la Nu desde BBVA» | `pagoDeuda` BBVA Débito → pasivo de Nu Crédito, 150000 |
| FT13 | «pagué la Nu con la Nu» | Rechazado: el origen de un pago no puede ser una tarjeta |
| FT14 | «pagué dos mil a la Nu y compré tres mil de tele con la Nu» | Dos tarjetas; **el pago va primero**; la compra se revisa con el abono (si aun así no cabe, rojo «No cabe en la tarjeta» y **Registrar pago**) |
| FT15 | «pagué todo lo de la tarjeta» | Pregunta el monto (la voz **no** calcula «todo») |
| FT16 | «transferí cuarenta mil de BBVA a Nu Débito» | Segundo toque (C2) por atípico/desde la regla; si pasa de $100,000, igual |
| FT17 | «retiré diez millones» | «No lo registro por voz» (sobre el tope) |
| FT18 | «deposité mil» dos veces seguidas | La segunda: «Parece repetido» con «Sí, es otro» |
| FT19 | «deposité mil en el cofre» (cuenta que no existe) | Pregunta con botones de las cuentas; **no** crea cuentas (crear cuentas es otra pantalla) |
| FT20 | Cuenta maestra no dueña | La opción **no aparece** |

---

## 8. Seguridad y privacidad transversal

### 8.1 Reglas (cada una con su prueba)

| # | Regla | Cómo se cumple |
|---|---|---|
| S1 | **Sin audio guardado ni enviado** | El reconocedor entrega texto; no hay paquete de grabación a archivo; el audio lo maneja el sistema (por eso la puerta estricta). Revisión de código y de `pubspec.yaml` |
| S2 | **Ninguna frase dictada, texto reconocido, monto, precio, nombre de lista, de ruta o de producto en registros, errores, avisos, bitácora, analítica ni nombres de archivo** | `avoid_print`; prohibido `debugPrint` en las carpetas de voz; los errores son **códigos** (`CodigoErrorVoz`); `toString` redactado en todo estado y propuesta; **prueba con frase centinela** que atraviesa todo el recorrido (pruebas 110 a 114) |
| S3 | **El texto dictado no sale del teléfono** | `voz_dominio` y los intérpretes **no importan nada de red**; la única salida es el **dato confirmado** que sube como cualquier otro (movimiento, serie, lista) |
| S4 | **La frase no pasa por el asistente en la nube ni por su historial** | La hoja de voz no usa `ConversacionAsistente` ni `clienteAsistenteProvider`; no hay ruta de código de la hoja al cliente; palabras sensibles bloquean el respaldo (3.4) |
| S5 | **La voz no identifica ni autoriza** (D5, D8) | Sesión = identidad; confirmar = toque; sin huella de voz; sin palabra de activación |
| S6 | **Dinero y datos clínicos nunca a IA en la nube ni a bocinas** (D3, D6) | Las herramientas de voz son `soloLocal`; el resultado no tiene `paraIa` (`ResultadoHerramienta`, `herramienta.dart:140`); la hoja no llama a `PuenteCasa` |
| S7 | **Rutas y ubicación nunca salen del teléfono sin consentimiento** | Rutas solo en `ubicacion_local`; no hay consentimiento que las exporte hoy |
| S8 | **Sin capturas** | La hoja va dentro de `PantallaSegura` |
| S9 | **Montos ocultos** | Con `montosOcultosProvider`, tarjetas, burbuja «Tú» y monto en letra se ocultan |
| S10 | **El campo «Escribir» no aprende del teclado** | `enableSuggestions: false`, `autocorrect: false`, `enableIMEPersonalizedLearning: false` **[sin verificar el nombre exacto en la versión de Flutter del proyecto]** |
| S11 | **Una sola compuerta** | `dictadoAprobadoPorV0Provider` gobierna todo micrófono; si V0 no aprueba, **ningún** micrófono |
| S12 | **Avisos y notificaciones de voz: ninguno** | No hay notificaciones de voz; los avisos existentes conservan sus frases fijas |
| S13 | **Todo en español, sin culpa** | Textos fijos de la hoja y de cada módulo, sin juicio |

### 8.2 Tabla de roles (resumen)

Leyenda: **Sí** = tiene la herramienta de voz; **—** = no existe para él (no se muestra); **Lee** = solo consulta sin escribir.

| Rol | Música | Bici | Gimnasio | Lista de compras | Finanzas (gastos, ingresos) | Finanzas (depósito, retiro, transf., pago) | Micrófono |
|---|---|---|---|---|---|---|---|
| **Dueño** | Sí | Sí (solo en su equipo) | Sí | Sí | Sí | Sí | Teléfono y tablet personal |
| **Coadministrador (pareja)** | Sí | Sí | Sí | Sí | Sí (sus libros y los compartidos) | Sí (en libros con escritura) | Ídem |
| **Familiar** | Sí (si tiene Hábitos) | Sí | Sí | **Agrega y edita lo suyo**; no marca comprado | Solo si tiene libro con escritura | Solo si tiene libro con escritura | Teléfono |
| **Cuidador / hermana** | — | — | — | — | — | — | — (y D32 desconecta Cuidados) |
| **Casa** (tablet pública, bocinas) | — | — | — | — (la bocina solo lee con frases fijas, D6) | — | — | **Sin micrófono en la tablet pública**; bocinas solo frases fijas |
| **Cuenta maestra (no dueña)** | — | — | — | Lee (sin escribir) | — | — | — |
| **Papá** | No usa la app (D5; D32) | — | — | — | — | — | — |

Reglas añadidas: «**Cada quien ve lo suyo**» (D5) se aplica al **resolver nombres** (una lista de otra persona no existe para el resolutor); y «**el servidor decide siempre**» (RLS): la pantalla es solo comodidad.

---

## 9. Pruebas (numeradas)

Convenciones: dominio con `dart test` (`paquetes/voz_dominio`, `finanzas_dominio`, `alimentacion_dominio`, `habitos_dominio`); app con `flutter test` en `app/`. Datos de prueba inventados. Las **pruebas de privacidad inyectan una frase centinela** («centinela quinientos pesos soriana ruta los pinos») y la buscan en todo lo capturable. Las marcadas **(D)** son del dueño en el A52.

### 9.1 Marco

| # | Prueba | Esperado |
|---|---|---|
| 1 | Refactor: las pruebas de `finanzas_dominio/test` (voz) tras extraer `voz_dominio` | En verde **sin cambios** |
| 2 | Números generales: «kilo y medio», «cuarto de kilo», «trece punto cinco», «dos horas diez», «veintiún» | 1500, 250, 13.5, 130 min, 21 |
| 3 | Mover el reconocedor a `nucleo/voz` con el `export` antiguo | Pruebas de puerta y reconocedor falso de Finanzas **sin cambios** |
| 4 | Una sola compuerta V0 | Sin V0: ni el panel del asistente ni Finanzas ni la hoja de voz ofrecen micrófono |
| 5 | Adaptador `VozEntradaEstricta` | `escuchar()` devuelve la primera frase **final**; el panel pasa sus pruebas actuales |
| 6 | `RegistroDeVoz`: rol por herramienta | Cada herramienta aparece solo para los roles de 8.2 |
| 7 | Cuenta maestra no dueña | **Ninguna** herramienta de voz que escriba |
| 8 | `catalogo.json` | **No** contiene ninguna herramienta de voz; `catalogo_servidor_test` sigue en verde |
| 9 | Toda herramienta de voz | `escribe == true`, `soloLocal == true`, `paraIa == null` |
| 10 | `RegistroHerramientas.ejecutar` sin `confirmado` | Devuelve `pendienteDeConfirmacion` y **no escribe** (todas) |
| 11 | La hoja llama a `ejecutar(confirmado: true)` | Solo tras el toque en Confirmar; ninguna otra ruta lo hace |
| 12 | Palabras «guardar», «listo», «confirmar», «deshacer» dichas | **No escriben**; llevan el foco al botón (3.5) |
| 13 | Clasificador: «lista» sola | Pregunta «¿De compras o de música?» |
| 14 | Clasificador: «hice diez» fuera de la sesión | «No te entendí» / pregunta, sin tarjeta |
| 15 | Dos módulos posibles | **Siempre** pregunta; nunca elige |
| 16 | Palabras sensibles + frase no entendida | **No** se ofrece enviar al asistente; sin ninguna llamada al cliente |
| 17 | Tope de 3 preguntas | A la tercera abre la pantalla manual con lo entendido |
| 18 | Contexto de la hoja | Vence a los 2 min y al cerrar |
| 19 | Salir y volver | Sin estado restaurado: tarjetas y burbuja «Tú» no sobreviven |
| 20 | Cambiar de módulo con tarjetas pendientes | Aviso y toque para descartar |
| 21 | `textoInicialDeVozProvider` | Se lee **una vez** y se borra; no hay texto en rutas ni `extra` |
| 22 | Voz de salida | Cada frase fija **sin dígitos, sin números en palabras, sin `$`**; la función **no acepta texto**, solo `enum` |
| 23 | Voz de salida con modo privado, tablet pública o modo Casa | Silencio |
| 24 | Voz de salida durante el descanso del gimnasio o la salida de la bici | Silencio |
| 25 | `UsoVoz.ordenes` | Un solo valor nuevo en `tipos.dart` |
| 26 | Puerta estricta en tablet personal | Micrófono sí; en la pública, no |
| 27 | Laptop, web, iOS | Sin micrófono; «Escribir una orden» con el mismo intérprete |
| 28 | Errores del reconocedor | Mapeo completo a `CodigoErrorVoz`; ninguno interpola texto |
| 29 | `error_network`/`error_server` con local exigido | `sinModeloLocal`; **no** se reintenta |
| 30 | Palabras bloqueadas (3.4) | Lista cubierta por una prueba de tabla |

### 9.2 Música

| # | Prueba | Esperado |
|---|---|---|
| 31 | MU1 a MU16 | Cada frase con su resultado exacto |
| 32 | Confirmar sin enlace | Deshabilitado |
| 33 | Enlace pegado de anfitrión permitido | Habilitado; servicio mostrado |
| 34 | Enlace de mapa o `http://` o con espacios | Mensaje de `mensajeDelEnlaceDeMusica`; no se guarda |
| 35 | Parámetros de seguimiento (`si`, `utm_*`) | Se quitan al guardar |
| 36 | El portapapeles | **Nunca** se lee sin el toque en «Pegar enlace» |
| 37 | «Abrir» por voz | **No** llama a `abrirEnlace`; solo el toque (RM4 / CA-M-17) |
| 38 | «Agrega la canción X a mi lista» | Tarjeta explicativa; **no escribe** |
| 39 | Límites: 20 por actividad, 100 por persona, 10 actividades, nombre 1 a 60 | Mensajes de siempre |
| 40 | Quitar y Deshacer | `deshacerQuitar` restituye id y orden |
| 41 | Rol cuidador, Casa, maestra, tablet pública | La herramienta no existe (`RepositorioMusicaNulo`) |
| 42 | Música a IA o bocinas | Sin llamadas (CA-M-23, CA-M-25 siguen verdes) |
| 43 | Frase de música con palabra sensible | No se ofrece a la nube |
| 44 | No hay historial | Ningún método guarda qué se abrió ni cuándo |

### 9.3 Bicicleta y gimnasio

| # | Prueba | Esperado |
|---|---|---|
| 45 | BI1 a BI12 | Cada frase con su resultado |
| 46 | Cronómetro de salida en marcha | La hoja de voz **no se abre** desde Bicicleta |
| 47 | Ruta creada por voz | Vive **solo** en `ubicacion_local`; **no** en la cola ni en la subida diferida |
| 48 | Laptop y tablet pública | Sin voz de rutas |
| 49 | Enlace de ruta dictado | No se acepta; «Pega el enlace» |
| 50 | Frase de bici con palabras (`ruta`, `distancia`, `salida`) | No llega al asistente; filtro del servidor como segunda puerta (CA-B-27 sigue verde) |
| 51 | «Salí con mi pareja» | Solo la casilla; ningún nombre, nada compartido |
| 52 | Fecha «el domingo» | 13/dic; la semana empieza el lunes |
| 53 | GI1 a GI11 | Cada frase con su resultado |
| 54 | Kilos sin conversión confirmada | Pregunta «¿En qué placa?»; **no** se guarda ningún kilo |
| 55 | Kilos con conversión confirmada | Se muestra la placa en ámbar |
| 56 | Gramática restringida | Frase fuera de la gramática: ignorada, sin guardar ni mostrar |
| 57 | «Me duele» o «molestia» | No se procesa; no se guarda ni se muestra la frase |
| 58 | Modo mantener pulsado | El micrófono se apaga al soltar |
| 59 | Botón Confirmar de la serie | ≥ 72 dp; la serie se guarda solo con el toque |
| 60 | Deshacer de 5 s | `deshacer()` quita la última serie |
| 61 | Rol cuidador, Casa, maestra | La herramienta no existe |

### 9.4 Lista de compras

| # | Prueba | Esperado |
|---|---|---|
| 62 | CO1 a CO21 | Cada frase con su resultado |
| 63 | Las 13 unidades | Cada palabra de 6.3 mapea a su código; «costal» no mapea y pregunta |
| 64 | Enum de Dart | `UnidadCompra` tiene **13** valores y coinciden con el CHECK del servidor |
| 65 | «medio», «cuarto», «y medio», «dos punto cinco» | 500, 250, +500, 2500 milésimas |
| 66 | «dos cincuenta» | Pregunta |
| 67 | Lote de tres productos | Un solo «Guardar todo (3)»; un toque; tres renglones |
| 68 | Precio unitario | `precioUnitarioCentavos` correcto; total calculado |
| 69 | Precio total dictado | **Pregunta**; no se guarda un total sin verificar el redondeo |
| 70 | Familiar | Solo agrega, edita y quita **lo suyo**; no marca comprado |
| 71 | Dueño y pareja | Todo |
| 72 | «Cuánto queda» | Pantalla con cifras para quien las ve; **voz con una de tres frases fijas, sin cifras** |
| 73 | Precios con «montos ocultos» | Ocultos en tarjeta y burbuja |
| 74 | Voz de salida de la lista | Solo con `pendientesSinDinero` (nunca precios); apagada por omisión |
| 75 | Bocinas | `alimentacion.voz_lista_*` **no** se ofrecen a Casa ni al puente |
| 76 | Lista con precios | Nunca al asistente ni a IA (arquitectura: la hoja no importa el cliente) |
| 77 | Cerrar compra en Finanzas por voz | **No existe** |
| 78 | Duplicado «leche» | Ámbar «Ya está en la lista» |
| 79 | Tienda dictada | Se guarda recortada (≤ 60), no pasa a Finanzas, avisos ni bitácora |

### 9.5 Finanzas (ampliación)

| # | Prueba | Esperado |
|---|---|---|
| 80 | FT1 a FT20 | Cada frase con su resultado |
| 81 | «Depósito» ambiguo | Pregunta de sujeto; «me depositaron» = ingreso |
| 82 | Origen = destino | Pregunta |
| 83 | Misma cuenta con dos nombres parecidos | Pregunta; nunca elige |
| 84 | Cuenta de libro sin escritura | Tratada como desconocida y sin revelar el nombre |
| 85 | Retiro de tarjeta de crédito | **Rechazado por voz**; abre lo manual con el monto |
| 86 | Pago con tarjeta como origen | Rechazado |
| 87 | Lote mixto pago + compra | El pago se ordena **antes**; `excesoDeCompras` lo cuenta |
| 88 | Compra que no cabe aun con el lote | Rojo «No cabe en la tarjeta», Guardar deshabilitado, botón **Registrar pago** |
| 89 | Hueco de D35 | Prueba de dominio que **documenta** (y tras la pregunta 15, **prueba**) que un retiro/transferencia desde tarjeta se revisa |
| 90 | Sin límite definido | Nada se bloquea (regla existente) |
| 91 | Servidor: `FN001` al subir | D36 (reintento y 24 h a «Por revisar») sin cambios |
| 92 | `via = voz` en el movimiento de la transferencia | Se guarda (H6) |
| 93 | Atípico, duplicado, ≥ $100,000 | Segundo toque |
| 94 | Sobre el tope de $1,000,000 | «No lo registro por voz» |
| 95 | Transferencia entre personas | **Propone**; no mueve nada; el receptor confirma |
| 96 | Rutas de transferencia | Solo las tres permitidas; Papá→persona no se ofrece (D32) |
| 97 | Sin señal en la propuesta | «Esto necesita conexión»; no guarda |
| 98 | Deshacer | Contraasiento con motivo; nada se borra |
| 99 | Libro representado | Pide motivo y registra `enNombreDe` |
| 100 | Cuenta maestra, cuidador | La opción no aparece |
| 101 | Voz de salida de dinero | Solo frases fijas; ninguna con cifra, cuenta ni nombre |
| 102 | Pago «con intereses» | Ofrece lo manual; no divide |
| 103 | Saldo negativo | Aviso ámbar solo si el dominio lo calcula; no bloquea |

### 9.6 Privacidad, roles y accesibilidad transversales

| # | Prueba | Esperado |
|---|---|---|
| 110 | **Frase centinela** en todo el recorrido (reconocer, clasificar, interpretar, preguntar, confirmar, error) | No aparece en `debugPrint`, `print`, mensajes de error, avisos, bitácora, `toString` de estados, nombres de archivo ni excepciones |
| 111 | Fuentes de las carpetas de voz | Sin `print`, sin `debugPrint`, sin importar red ni `dart:io` en los dominios |
| 112 | `voz_dominio` no importa nada de `finanzas_dominio`, `habitos_dominio` ni `alimentacion_dominio` | Verde (arquitectura) |
| 113 | `alimentacion_dominio` y `habitos_dominio` no importan `finanzas_dominio` | Verde |
| 114 | La hoja de voz no importa `clienteAsistenteProvider` ni `conversacionAsistenteProvider` | Verde |
| 115 | Hoja dentro de `PantallaSegura` | FLAG_SECURE activo |
| 116 | Campo «Escribir» | Sin sugerencias, autocorrección ni aprendizaje del teclado |
| 117 | No hay notificaciones de voz | Verde |
| 118 | Roles (8.2) | Tabla completa en una sola prueba de matriz |
| 119 | Tablet pública con PIN | Micrófono según la regla de cada módulo; voz de salida no |
| 120 | 4 estilos × letra 1.0 y 2.0 × 360 dp × (tarjeta de lista con enlace faltante, serie con 3 campos, lote de 3 productos, transferencia con origen y destino, «sin modelo sin conexión») | Cero desbordes; acciones visibles; nada solo por color |
| 121 | Lector de pantalla | Cada tarjeta se lee como una frase y el número en letra se anuncia |
| 122 | Objetivos táctiles | ≥ 48 dp; Confirmar de gimnasio y compras ≥ 72 dp |
| 123 | «Reducir movimiento» | El micrófono no pulsa |
| 124 | **(D)** V0 de Finanzas en el A52 (ya especificada) | Decide si hay micrófono para **todo** (S11) |
| 125 | **(D)** Frases de piso de cada módulo, con modo avión, sin cifras reales | Tasa de aciertos y lista de fallos |
| 126 | **(D)** Ruido real: gimnasio con música y cocina | Cuántas frases falsas; si hay órdenes fantasma |
| 127 | **(D)** «Mantener pulsado» frente a modo continuo | Cuál se prefiere |
| 128 | **(D)** Pegar enlace con el aviso del portapapeles de Android 14 | Qué ve la persona y cuántos toques son |

---

## 10. Paquetes de trabajo (etapas, agentes dueños, orden y dependencias)

Nadie hace commit; lo integra el arquitecto. **Antes de empezar:** el dueño responde las preguntas **1 a 5** de la sección 12 (marco) y la prueba de piso V0 (`docs/PRUEBA_PISO_DICTADO.md`) sigue su curso.

| Etapa | Qué | Dueño | Depende de | Hecho cuando |
|---|---|---|---|---|
| **VT0** | Respuestas del dueño a 1 a 5 y 15; V0 en el A52 (ya en marcha) | arquitecto + dueño | — | Preguntas respondidas; V0 con decisión |
| **VT1** | **`paquetes/voz_dominio`**: normalizador, números generales, fechas, ordinales, `TextoDeVoz`, comandos cerrados, `FraseFijaBase`, `CodigoErrorVoz`, clasificador. **Refactor de `finanzas_dominio`** para usarlo. Pruebas 1, 2, 13 a 15, 22, 28, 30 | `asistente` (paquete) con `finanzas` (refactor de su paquete) | VT0 (pregunta 5) | `dart test` y `dart analyze` en verde en los tres paquetes |
| **VT2** | **Puerta común**: mover `ReconocedorVoz` y la compuerta a `nucleo/voz`, adaptador `VozEntradaEstricta`, tablet personal con micrófono. Pruebas 3 a 5, 26 a 29 | `plataforma` (carpeta) con `asistente` (adaptador) | VT0 (pregunta 2) | Pruebas de Finanzas y del panel en verde sin cambios |
| **VT3** | **Hoja de voz común**: `RegistroDeVoz`, `HerramientaDeVoz`, hoja, tarjeta, pregunta, deshacer, voz de salida (`UsoVoz.ordenes`), bloqueo de palabras sensibles, «Escribir una orden». Pruebas 6 a 12, 16 a 25, 110 a 123 | `asistente` con `diseno` (tarjeta, dock, tokens, contraste en 4 estilos) | VT1, VT2 | Pruebas en verde; capturas de 4 estilos a 360 dp y letra 2.0 |
| **VT4** | **Lista de compras**: `alimentacion.voz_lista_*`, 13 unidades en el enum (H4), intérprete de cantidades y precios. Pruebas 62 a 79 | `alimentacion` | VT3 | Pruebas 62 a 79 en verde |
| **VT5** | **Música**: `musica.voz_*`, borrador sin enlace, «Pegar enlace», tarjeta de «agregar canción» explicativa. Pruebas 31 a 44 | `habitos` | VT3 | Pruebas 31 a 44 en verde |
| **VT6** | **Gimnasio**: gramática restringida, `habitos.voz_gim_*`, botón de 72 dp, mantener pulsado. Pruebas 53 a 61 | `habitos` | VT3 | Pruebas 53 a 61 en verde |
| **VT7** | **Bicicleta**: rutas por voz, elegir ruta, hora, registrar salida; bloqueo con cronómetro. Pruebas 45 a 52 | `habitos` | VT3 | Pruebas 45 a 52 en verde |
| **VT8** | **Finanzas, ampliación** (sección 7): intérprete de depósito/retiro/transferencia/pago, `armarMovimiento(via)` (H6), orden pagos antes de compras, propuesta de transferencia entre personas. Cierre del hueco de D35 (si el dueño lo aprueba) en dominio, repositorio y **servidor** | `finanzas` (dominio y app); `backend` (solo si se cierra el hueco en el servidor: migración, otra tanda) | VT3; Finanzas V2 a V5 estables | Pruebas 80 a 103 en verde |
| **VT9** | **Revisión de calidad**: privacidad (110 a 117 con revisión de código a mano), roles (118 a 119), accesibilidad (120 a 123), medición en el A52 (125 a 128); informe en `docs/revisiones/` | `calidad` | VT4 a VT8 | Cero bloqueantes e importantes abiertos |

**Orden.** VT0 → (VT1 y VT2 en paralelo) → VT3 → (VT4, VT5, VT6 y VT7 en paralelo, cada uno en su carpeta) → VT8 → VT9. **Compuerta:** el micrófono real no se enciende para el dueño hasta que V0 lo apruebe; mientras tanto **todo funciona escribiendo**.

**Lo que se pide a otras áreas (para el reporte del arquitecto):**

- **`plataforma`:** la carpeta `app/lib/nucleo/voz/`, la compuerta única y el canal de Android (`gravity/plataforma`) que ya existe para `sdkInt`.
- **`diseno`:** tarjeta de confirmación común, burbuja, dock, «mantener pulsado», estados ámbar y rojo con texto e ícono.
- **`backend`:** nada en esta tanda salvo, si el dueño aprueba la pregunta 15, la revisión de retiros y transferencias desde tarjeta en el servidor.
- **`casa`:** sin cambios; **confirmar** que las cinco frases fijas de la bocina siguen igual y que ninguna herramienta de voz nueva llega al puente.
- **Documentos:** `docs/DECISIONES.md` y `docs/ROADMAP.md` **no se tocaron**.

---

## 11. Riesgos

| # | Riesgo | Efecto | Mitigación |
|---|---|---|---|
| R1 | El reconocimiento cae en silencio al de red (`speech_to_text`, spec de Finanzas 8.1) | El audio podría salir; rompe D3 | Puerta estricta única, `onDevice: true` en cada escucha, V0 y repetirla tras actualizar el paquete o Android; alternativa B con `sherpa_onnx` (paquete a aprobar) |
| R2 | El panel del asistente pierde el micrófono al unificar (3.10) | Menos comodidad | La app funciona completa sin voz; el panel sigue escribiendo; el dueño decide (pregunta 2) |
| R3 | **Choque H2**: «guardar» hablado en Finanzas frente a la regla del dueño | Una escritura sin toque | Cambio chico (3.5); el dueño decide (pregunta 3) |
| R4 | **Hueco H3** de D35 en retiros y transferencias desde tarjeta | Se saltaría el límite sin que nadie lo vea | La voz no lo ofrece; cerrar en dominio y servidor (pregunta 15) |
| R5 | Una orden de voz se interpreta como otra (lista de compras o de música; serie o letra de canción) | Dato equivocado | Contexto de pantalla, gramática restringida, preguntar con dos módulos posibles, confirmación siempre, deshacer |
| R6 | Números mal entendidos («quince/cincuenta», «dos cincuenta») | Cantidades o montos equivocados | Número en grande y en **letra**, ambiguas se preguntan, segunda confirmación en dinero |
| R7 | Ruido, música o gente cerca | Frases fantasma | Mantener pulsado, gramática restringida, nada se ejecuta sin toque (3.9) |
| R8 | Voz mientras se anda en bici | Accidente | Hoja bloqueada con el cronómetro en marcha; sin voz de salida; V2 sin aprobar (5.3) |
| R9 | **Expectativa de «agregar canciones» y playlists** | Se cree que GRAVITY toca Spotify | Texto fijo y tarjeta explicativa (4.2, MU11); la integración requiere decisión y lectura de términos (4.6) |
| R10 | Un enlace de música dictado y mal entendido | Lista equivocada | El enlace **no se dicta** (4.3) |
| R11 | Texto de la hoja a la nube por comodidad | Dinero, rutas o precios llegan a la IA | Reglas S4 y S6, palabras bloqueadas, pruebas 16, 76, 114 |
| R12 | El texto dictado queda en una ruta, un estado restaurado o un registro | Fuga | `textoInicialDeVozProvider` de un solo uso, sin `RestorationMixin`, `toString` redactado, prueba centinela |
| R13 | Duplicar reglas entre módulos | Se desincronizan | Cada intérprete **arma** con las mismas funciones del módulo (como `registrarLoteVoz`, `armarGasto`) y una prueba compara con el manual |
| R14 | Kilos mal convertidos en gimnasio | Datos falsos | Los kilos **no se guardan**; solo con conversión confirmada del aparato (GI3) |
| R15 | Precio total mal redondeado en la lista | Totales distintos | La voz solo acepta precio **unitario**; el total dictado se pregunta (6.4) |
| R16 | `voz_dominio` rompe Finanzas al extraerse | Regresión en lo ya construido | Extracción con las pruebas de Finanzas como red; cambio de conducta = ninguno |
| R17 | Nada de esto está probado en el A52, la tablet ni la laptop | Sorpresas | Todo queda «sin probar en dispositivo» hasta las pruebas (D) 124 a 128 |
| R18 | Alcance enorme («todo por voz») | Se pierde el foco | Una sola hoja, un solo motor, módulos en orden, cada uno con su paquete y su prueba |

---

## 12. Preguntas para el dueño (con mi recomendación)

**Marco**

1. **Dónde hablar.** ¿Un botón **«Hablar»** en la pantalla principal de GRAVITY y en el (+), más micrófonos contextuales (compras, sesión de gimnasio, Planear la salida, Música) que abren la **misma** hoja, **sin** botón global flotante y **sin** palabra de activación en el teléfono? **Recomiendo que sí** (1.3).
2. **Unificar el dictado del asistente** con la puerta estricta (3.10): el panel también usaría reconocimiento **sin conexión**, y si tu A52 no aprueba V0 el panel quedaría **sin micrófono**. **Recomiendo que sí, pero solo cuando V0 se apruebe**; mientras tanto no cambia nada y el dictado actual del asistente sigue como está.
3. **«Guardar» y «listo» dichos en voz** ya guardan en Finanzas si no hay avisos (H2), pero tu regla de hoy dice **un toque siempre**. ¿Las palabras solo **llevan el foco al botón Guardar** (y aparece «Toca Guardar»)? **Recomiendo que sí.** Si prefieres conservar «guardar» hablado en Finanzas, queda solo allí y solo sin avisos.
4. **Manos libres en el gimnasio.** Con la regla de «un toque», la voz ahorra tocar − y +, pero **no** te quita el toque de Confirmar (72 dp). ¿Aceptas eso o quieres que «listo» hablado confirme **solo las series** (reversible con Deshacer, sin dinero ni salud)? **Recomiendo el toque** y evaluar después de probarlo.
5. **Un paquete interno nuevo `paquetes/voz_dominio`** (Dart puro, sin dependencias de pub.dev) para que Hábitos y Alimentación no importen un paquete de dinero. **Recomiendo que sí.**

**Música**

6. **«Agregar canciones» y «nuevas playlists».** Con lo que existe, GRAVITY **crea listas de enlaces con nombre y actividades** y abre tu app con un toque; **no** puede agregar canciones dentro de tus playlists de Spotify o YouTube Music. ¿Está bien ese alcance? Y ¿quieres que un paquete aparte **lea los términos y la documentación oficiales** de esos servicios (no se leyeron aquí) para decidir si una integración con cuenta vale la pena? **Recomiendo el alcance actual y la lectura de términos solo si de verdad la quieres.**
7. **Recibir un enlace compartido** desde la app de música (V1.1, `fase-8-musica.md:178`, no aprobado): es lo que hace práctico «nueva lista por voz» (hablas el nombre y **compartes** el enlace). **Recomiendo aprobarlo.** Mientras tanto, «Pegar enlace» con un toque.
8. **Buscar una canción** («busca Amanecer») abriendo la búsqueda de tu servicio con un toque: lo que digas **sale a ese servicio**, no a una IA. **Recomiendo dejarlo fuera de la primera entrega.**
9. **IA en la nube para música**: hoy la spec dice **nunca** (`fase-8-musica.md:91`). ¿Quieres abrir **«ideas de nombres»** (solo texto, solo si lo activas, con vista previa de lo que saldría)? **Recomiendo que no por ahora.** Para **rutas**, **no** en ningún caso.

**Bicicleta y gimnasio**

10. **Nada de voz con la salida en marcha** (cronómetro activo) y rutas **solo en el teléfono y la tablet personal**. **Recomiendo que sí** (5.3).
11. **Kilos en el gimnasio:** como la carga se guarda en **placas**, «hice diez con cuarenta kilos» pregunta «¿en qué placa?» mientras no confirmes cuántos kilos vale una placa. ¿Confirmas ese dato del aparato cuando lo mides? **Recomiendo que sí**; mientras, se dice la placa.

**Lista de compras**

12. **Unidades:** las 13 con manojo, bolsa y rollo; requiere ampliar el enum de Dart (H4). ¿Confirmas? **Recomiendo que sí.**
13. **Precio dictado:** ¿solo **por unidad** (a treinta y ocho el kilo), preguntando si dices un **total**? **Recomiendo que sí** hasta verificar el redondeo.
14. **Quién marca comprado por voz:** solo dueño y pareja (como en pantalla); el familiar solo agrega y edita lo suyo. **Recomiendo que sí.**

**Finanzas**

15. **Hueco del límite de tarjeta (H3):** retiros y transferencias desde una tarjeta de crédito **no** se revisan contra lo disponible. ¿Se **cierra** en el dominio, el repositorio y el servidor (como D36), y por voz **no** se ofrece nunca? **Recomiendo que sí.**
16. **Transferencias entre personas por voz:** solo **proponen** y el receptor confirma (D19). ¿Bien? **Recomiendo que sí.**
17. **«Depósito» ambiguo:** ¿preguntar siempre «¿lo depositaste tú o te lo depositaron?» cuando no haya sujeto claro? **Recomiendo que sí.**

**Transversal**

18. **Tablet personal con micrófono** y tablet pública sin él (como respondiste para Finanzas). ¿Igual para todo? **Recomiendo que sí.**
19. **Voz de salida:** **un solo interruptor** por persona, apagado por omisión, solo frases fijas sin cifras ni nombres (3.8). **Recomiendo que sí.** ¿Quieres otra frase?
20. **Orden de construcción:** VT1/VT2 → VT3 → **Compras**, Música, Gimnasio, Bici → **Finanzas ampliado** → calidad (sección 10). **Recomiendo ese orden:** lo de menor riesgo y de más uso primero; el dinero al final, con lo demás probado.
21. **Laptop sin micrófono:** «Escribir una orden» con el mismo intérprete. **Recomiendo que sí.**
