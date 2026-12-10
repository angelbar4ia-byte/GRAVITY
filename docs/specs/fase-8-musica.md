# Fase 8 · Hábitos: Música (listas por actividad, un toque para abrirlas desde cualquier módulo)

> **Versión 0.1** (8/dic/2026), **propuesta** para el dueño. Es **solo especificación**: no hay código, ni SQL, ni pruebas, ni cambios en ningún `pubspec.yaml` ni en el manifiesto de Android. Escribe el agente `habitos`. El número de bloque lo asigna el arquitecto.
>
> **Base:** `CLAUDE.md`; `docs/DECISIONES.md` (D3, D5, D6, D13, D14, D21 y D29 para el estilo); `docs/ROADMAP.md` (11.1, 11.2 y el control de cambios 3.0 sobre paquetes aprobados); `docs/DISENO_UX_UI.md` (secciones 2, 4, 5, 6, 9, 11, 12, 17 y 20); el diseño de Hábitos v1.18 (`docs/modulos/habitos/diseno-app-habitos.md`: Anexo E «Bicicleta de 4 horas: visor de ruta y música (Spotify)», E.3, E.5, E.7 y las filas de música de las secciones de onboarding, Ajustes y SOS); `docs/specs/fase-8-habitos-bicicleta.md` (3.6, 3.12 y 16); `docs/specs/fase-8-habitos-gimnasio.md` (8.6 y 25); `docs/specs/fase-8-motor-de-voz.md` (solo para no confundir voz con música y para el límite de las bocinas); las migraciones `20261153…`, `20261155…` y `20261156…`; y el código real de `paquetes/habitos_dominio/`, `app/lib/` y `app/android/`.
>
> **Decisión del dueño que esta especificación cumple** (25/nov/2026; `fase-8-habitos-bicicleta.md:943`, `fase-8-habitos-gimnasio.md:1051`, `supabase/README.md:549`): **la música será un módulo propio**, no parte de la bici ni del gimnasio. Se usa al **cocinar, leer, en la bici, en el gimnasio, al orar y quizá para trabajar**.
>
> **Cómo se marca lo que se afirma.**
> - **VERIFICADO**: lo leí en el repositorio, con `archivo:línea` (HM-nn en 1.5).
> - **PROPUESTO (PM-nn)**: lo resuelvo yo; el dueño puede vetarlo. Se reúnen en 12.1.
> - **Decisión del dueño, no aprobado**: depende de un paquete, un permiso, un servicio o un dato que solo el dueño puede aprobar. **Esta especificación no recomienda instalar nada sin esa aprobación** (ROADMAP, control de cambios 3.0: los paquetes se aprueban uno por uno, con versión exacta).
> - **[no verificado]**: no pude comprobarlo en esta sesión (no se consultó pub.dev ni documentación de terceros hoy; lo que dicen otras especificaciones se cita con su fuente y su fecha).
>
> No hay datos personales reales: todo ejemplo (listas, enlaces, nombres) es **inventado**.

---

## 0. Resumen en una página

**Qué se propone.** Un módulo **Música** dentro de Hábitos (como Bicicleta y Mi gimnasio: entrada propia, rutas propias, pantalla propia) que hace una sola cosa bien: **guardar tus listas de música por actividad y abrirlas con un toque en la app de música que ya usas**, desde donde estés. No es un reproductor, no se conecta a ninguna cuenta y no sabe qué escuchas.

1. **V1 (M1 a M7), sin ningún paquete ni permiso nuevo.** Diez actividades (bicicleta, gimnasio fuerza, gimnasio regenerativo, traslado, cocinar, leer, orar o devocional, trabajar, descansar y «otras» para las personalizadas); la pantalla Música para ordenarlas; un **botón «Música» compartido** que cualquier módulo pone en su pantalla (bici, gimnasio, receta, lector, oración, bloque de trabajo) y que **abre la lista sugerida de esa actividad con un toque**; sugerencia **fija por contexto**, sin IA y sin enviar nada a ninguna nube; y la tablet de la casa **sin listas personales**.
2. **V1.1, sin paquete, solo con tu visto bueno:** recibir un enlace **compartido desde la app de música** (cambio de manifiesto y de un canal nativo, sin permiso nuevo) y, si la quieres, una **lista de la casa** que no use ninguna cuenta personal.
3. **V2 en adelante, solo con aprobación del dueño, una por una:** que la música **baje cuando la app habla**, controlar la reproducción y ver «lo que suena», integrar Spotify y usar Bluetooth. Cada una necesita un paquete, un permiso o un servicio que **hoy no existe** en `app/pubspec.yaml`; la sección 3 da para cada una el paquete, la licencia, los permisos y **qué datos saldrían**. Ninguna se construye sin esa aprobación.

**Lo que más pesa en el diseño.**

- **Casi todo ya existe.** La tabla `hab_musica_listas`, su RLS «solo tú», los 27 anfitriones permitidos, la cola sin conexión, la validación y el abridor de enlaces ya están construidos para la bicicleta (HM-01 a HM-06). **La única migración propuesta es ampliar una lista de valores** (`actividad`: de 5 a 10 ids, PM-02) y, opcional, un alcance de borrado «música». Ninguna tabla nueva, ninguna columna nueva.
- **Lo que nunca se guarda:** qué escuchaste, cuándo, cuántas veces, con qué cuenta, ni ningún token. El diseño propone una entidad `SesionMusica` (historial de uso, `diseno-app-habitos.md:1464`): **esta especificación la descarta** (PM-04, conflicto C-M2).
- **Hoy nadie puede crear una lista que no sea de bicicleta** y el gimnasio **no tiene** el botón «Abrir mi lista» que su especificación reservó (HM-05, HM-07). Este módulo cierra esas dos puntas sueltas.
- **La tablet de la casa no muestra listas personales** y **GRAVITY no mueve música por las bocinas** (D6 sigue en propuesta): solo se fija el límite (sección 7).

**Qué necesito del dueño** (sección 13, con recomendación en cada una): si Música vive dentro de Hábitos o es un módulo de primer nivel; si las diez actividades son las tuyas; una lista para varias actividades; compartir listas con la pareja; lista de la casa; recibir enlaces compartidos; las bocinas; y cuándo volver a hablar de las versiones con paquetes.

---

## 1. Resultado buscado y alcance

### 1.1 Qué entrega este bloque, por versiones

**Resultado de la V1.** Estás a punto de cocinar, leer, orar, salir en la bici o empezar la serie: tocas **Música** en esa misma pantalla y **se abre tu lista de esa actividad** en tu app de música; vuelves a GRAVITY y todo sigue donde lo dejaste. Cambiar o agregar listas se hace en una pantalla, **pegando el enlace** que copias de tu app de música. Sin culpa, sin IA y sin que nada de lo que escuchas entre a GRAVITY.

| Versión | Qué entra | Paquete, permiso o servicio nuevo | Estado |
|---|---|---|---|
| **V1** (M1 a M7) | Diez actividades; pantalla Música (ordenar, agregar, quitar, «usar también en…»); botón compartido «Música» en bici, gimnasio, receta, lector, oración o devocional y bloques de trabajo y traslado; sugerencia fija por contexto; limpieza de parámetros de seguimiento del enlace; borrar mis listas; orden de GRAVITY «abre música» (navega, no abre enlaces) | **Ninguno.** Usa `url_launcher` (`app/pubspec.yaml:47`) y el abridor que ya existe (HM-06) | Se puede construir al aprobar esta especificación |
| **V1.1** | Recibir un enlace compartido desde la app de música; lista de la casa (si el dueño la pide) | **Ningún paquete.** Un filtro de intención y un canal nativo (como los de FLAG_SECURE y pantalla encendida, HM-17); la lista de la casa pide tabla propia de Casa | **Decisión del dueño, no aprobado** (preguntas 5 y 6) |
| **V2-a** | La música baja cuando la app habla (foco de audio) | Candidato `audio_session` (3.3) | **Decisión del dueño, no aprobado** |
| **V2-b** | Controles y «ahora suena» de otras apps | Acceso especial a notificaciones; paquete **no evaluado** (3.4) | **Decisión del dueño, no aprobado; no recomendado** |
| **V2-c** | Spotify con cuenta | `spotify_sdk` (3.5) | **Decisión del dueño, no aprobado; no recomendado** |
| **V2-d** | Bluetooth | Permiso de Bluetooth; paquete **no evaluado** (3.6) | **Decisión del dueño, no aprobado; no hace falta para oír música** |
| **Aparte** | Música por las bocinas de la casa (D6) | Lo decide el dueño dentro de D6 | **Pendiente de D6.** Aquí solo el límite (3.7, 7) |

**Dónde vive cada cosa** (carpetas del agente `habitos`, `docs/ROADMAP.md` 11.2):

| Pieza | Carpeta | Estado |
|---|---|---|
| Dominio puro (actividades, sugerencia, limpieza del enlace, servicio derivado) | `paquetes/habitos_dominio/lib/src/musica/` (el paquete no tiene dependencias). Hoy `ListaMusica`, `ActividadMusica` y la lista de anfitriones están dentro de `bici/enlaces.dart` (HM-03): se **mueven** a `musica/` y `bici/` los **re-exporta** para no romper nada | Por escribir (M1) |
| Casos de uso, estado y pantallas | `app/lib/modulos/habitos/musica/` (carpeta nueva dentro de las propias) | Por escribir (M5) |
| Ampliar el check de `actividad`, alcance de borrado y pruebas SQL | `supabase/migrations/` y `supabase/tests/` (agente `backend`) | Por escribir (M2) |
| Contrato neutral de «música por actividad», abridor sin nombre de bici, acceso por equipo, ruta, tipos locales | `app/lib/nucleo/` y `app/lib/app/` (agente `plataforma`) | Por escribir (M3) |
| Botón compartido, hoja «Música para…», fila de lista, maquetas | `app/lib/diseno/` (agente `diseno`) | Por escribir (M4) |

### 1.2 Qué NO es (límites que se dicen en la app)

| No es | Cómo se dice y se cumple |
|---|---|
| **Un reproductor** | No suena nada dentro de GRAVITY. Abre **tu** app de música con tu lista; la pausa, el salto y el volumen son de esa app y de los controles de Android (los mismos que ya usas, `fase-8-habitos-bicicleta.md:292`). Lo dice la pantalla Música en una línea |
| **Una cuenta ni una integración con Spotify, Amazon Music ni otro servicio** | GRAVITY **no inicia sesión** en ningún servicio y **no guarda cuenta ni token** (7). Solo guarda un enlace `https` que tú pegaste |
| **Un catálogo, un recomendador ni una IA** | No busca canciones, no recomienda, no aprende de lo que escuchas. La lista sugerida para cada actividad es **la primera de tu orden** (4.3); ninguna función de este módulo llama a una IA |
| **Un historial ni unas estadísticas de escucha** | No se guarda qué, cuándo, cuánto ni cuántas veces se abrió (PM-04; 5.3). No hay «tus más escuchadas» |
| **Un control de las bocinas de la casa** | GRAVITY no manda música a las bocinas ni a Home Assistant (D6, 3.7, 7) |
| **Compartir con otras personas** | Cada quien tiene sus listas (Hábitos es personal, D21). La pareja usa Amazon Music: sus listas son suyas |
| **Un recordatorio** | No hay notificaciones de música ni «es hora de tu playlist»: la música se abre cuando **tú** la tocas |

### 1.3 Queda fuera

| Queda fuera | Va a |
|---|---|
| **Controles dentro de la app («reproducir, pausar, saltar y ver lo que suena», `diseno-app-habitos.md:1432`) y la integración con Spotify** (etapa 2 del diseño, `:1439`) | V2-b y V2-c: decisiones del dueño, no aprobadas (3.4, 3.5) |
| **«La música baja cuando la app habla»** (`:1433`; CA-B-48 de la bici) | V2-a (3.3). Depende de decidir el manejo del foco de audio en el motor de voz (P3.2b) |
| **Música para el SOS y la calma de los antojos** (`:1593`) | Solo la **sugerencia** de la actividad `descansar` desde la pantalla SOS, sin registrar nada (4.3, CA-M-10); el SOS es de Hábitos eliminar |
| **Letras, podcasts, radio, descargas** | No se evalúan: si el enlace es de un servicio permitido y es una lista o un programa, se abre; GRAVITY no distingue |
| **Mapas, clima, rutas** | Son de la bicicleta; **un enlace de ruta no es música** y el servidor lo rechaza (HM-02) |
| **Personas bajo cuidado y cuidadora** | No usan Hábitos (D5); no ven Música |

### 1.4 Reglas que no se rompen

| # | Regla | De dónde sale | Cómo se cumple aquí |
|---|---|---|---|
| RM1 | **Dinero y datos clínicos nunca a la IA ni a las bocinas; nada de música a la IA** | D3, D6; diseño `:1446` («no se envían datos de música a la IA») | Ninguna función llama a una IA; ninguna herramienta de GRAVITY devuelve nombres ni enlaces de listas; nada se dice ni se envía por bocinas (7) |
| RM2 | **Hábitos es personal**: cada persona ve solo lo suyo; la cuenta maestra no lo lee | D5, D21 | La tabla ya usa `persona_id = persona_actual()` y `hab_activa(hogar_id)` (HM-01); no cambia |
| RM3 | **Sin cuenta, sin token, sin historial** | Decisión del dueño de esta tarea; PM-04 | No existe columna ni tabla para ellos; una prueba revisa el esquema (CA-M-13) |
| RM4 | **Nada se abre sin un toque** | PB-15 y CA-B-14 de la bicicleta | Los métodos de abrir solo los llaman botones; ningún temporizador, aviso, orden de voz ni arranque abre un enlace (CA-M-17) |
| RM5 | **Solo servicios de música** | Decisión del dueño del 7/dic/2026; migración `20261156` | Se reutilizan **tal cual** la lista exacta de 27 anfitriones y su validación; no se amplía sin migración (HM-02) |
| RM6 | **Tono sin culpa; acción diaria en 3 toques o menos** | `.claude/agents/habitos.md`; `fase-3-habitos.md:73` | Abrir la lista sugerida son **1 toque**; escoger otra, 2; agregar una lista nueva, 4 (6.2) |
| RM7 | **La app funciona completa sin IA, sin red y sin las otras apps** | `.claude/agents/habitos.md` | Si no hay app de música o el enlace no abre, dice «No se pudo abrir» y nada se rompe |
| RM8 | **Nada fijo en el código de las pantallas** | Diseño `:72` | Las actividades, la lista de parámetros de seguimiento y el mapa contexto→actividad son datos del dominio (4) |
| RM9 | **Sin secretos ni datos reales en el repositorio; sin paquetes sin aprobación** | `CLAUDE.md`; control de cambios 3.0 | La V1 no agrega dependencias ni permisos (CA-M-16) |

### 1.5 Lo verificado en el repositorio

| # | Hallazgo | Fuente |
|---|---|---|
| HM-01 | **La tabla ya existe** y es de la persona: `hab_musica_listas` con `id` (v4), `nombre` (1 a 60), `actividad` (solo `bicicleta`, `fuerza`, `regenerativo`, `traslado`, `devocional`), `app` (`spotify`, `amazon_music`, `otra`), `enlace` (10 a 300, `https://`, sin espacios ni control), `orden` (1 a 20), `modificado_en`; RLS «solo tú» por `hab_a_propio`, `_leer`, `_agregar`, `_editar` y `_borrar` con `persona_id = persona_actual()` y `hab_activa(hogar_id)`; tope de **100 filas** por persona; sin trigger de bitácora | `supabase/migrations/20261153000000_habitos_bicicleta.sql:134-150`, `:285-304`, `:329` |
| HM-02 | **27 anfitriones exactos** (Spotify 2, Amazon Music 13 tiendas, YouTube y YouTube Music 4, Apple Music 1, Deezer 3, SoundCloud 2, Tidal 2) en una restricción del servidor y **la misma lista palabra por palabra** en el dominio; un enlace de ruta o de mapa da 23514. Pruebas SQL 135 y 138 | `supabase/migrations/20261156000000_habitos_musica_servicios_permitidos.sql:49-63`; `paquetes/habitos_dominio/lib/src/bici/enlaces.dart:167-205`, `:218-227`; `supabase/tests/135_hab_musica_listas.sql`, `138_hab_musica_servicios.sql` |
| HM-03 | **El dominio** tiene `ActividadMusica` (los mismos 5 valores), `AppMusica`, `ListaMusica.validar()` (nombre, 10 a 300, `https`, sin coordenadas, anfitrión permitido, orden 1 a 20) y el texto «Pega aquí solo listas de música…». Está dentro de `bici/` y no tiene función de **sugerencia**, de **servicio derivado** ni de **limpieza** | `enlaces.dart:114-134`, `:229-290` |
| HM-04 | **Borrado:** `todo` borra las listas; `bicicleta` y `entrenamiento` **no** (decisión del 25/nov/2026). No existe un alcance «música»; el espejo de la app dice `incluyeMusica => this == todo` | `20261155000000_habitos_musica_aparte_y_llaves_por_persona_2.sql:9-12`, `:82`; `app/lib/nucleo/sensibles/mis_datos.dart:262`, `:322-324`; `supabase/README.md:487`, `:549` |
| HM-05 | **Hoy solo se puede crear una lista desde Ajustes de la bicicleta** (tarjeta «Mis listas de música»), y siempre queda `actividad = bicicleta` y `app = otra` (los valores por defecto de `guardarLista`). `orden` = número de listas + 1, recortado a 1–20 (con 20 listas se repite el 20; el desempate es el nombre) | `app/lib/modulos/habitos/bicicleta/pantallas/ajustes.dart:136-160`, `:383-420`; `.../casos_uso/servicio_bicicleta.dart:1430-1458`; `app/lib/nucleo/bici/repositorio_bici.dart:490-506` |
| HM-06 | **Abrir:** `EnlacesExternos.abrirHttps` solo acepta `https` y llama a `launchUrl(..., externalApplication)`; si falla devuelve `false` y la pantalla dice «No se pudo abrir». El botón «Abrir mi lista» de Planear toma la primera lista de la bici o muestra una hoja si hay varias. El abridor se pone en el arranque y por omisión es el nulo | `app/lib/nucleo/bici/enlaces_externos.dart:39-47`, `:73-77`; `app/lib/modulos/habitos/bicicleta/pantallas/planear.dart:232-264`, `:399-402`; `app/lib/app/bicicleta/proveedores_bicicleta.dart:62-75`; `app/lib/app/arranque.dart:173` |
| HM-07 | **El gimnasio no tiene el botón «Abrir mi lista»:** su especificación lo «reservó para cuando exista» y ningún archivo de `app/lib/modulos/habitos/gimnasio/` menciona música ni el abridor de enlaces | `docs/specs/fase-8-habitos-gimnasio.md:710-712`; búsqueda de `musica`, `lista` y `EnlacesExternos` en esa carpeta |
| HM-08 | **El `pubspec.yaml` tiene** `url_launcher` (47), `shared_preferences` (46), `flutter_tts` 4.2.5 (88) y `audioplayers` 6.8.1 (98) (estos dos, del motor de voz). **No tiene** ningún paquete de sesión de audio, servicio de audio, Bluetooth, Spotify, medios ni Cast (búsqueda de `audio_service`, `audio_session`, `just_audio`, `bluetooth`, `spotify`, `media`, `cast` sin resultados) | `app/pubspec.yaml` |
| HM-09 | **Manifiesto:** los permisos son `INTERNET`, `USE_BIOMETRIC`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, `VIBRATE`, `CAMERA` y `RECORD_AUDIO`; `<queries>` ya declara `https`, `tel`, `sms` y `geo`; **no hay ningún filtro de «compartir»**: la única intención de la actividad es `MAIN` y `LAUNCHER` | `app/android/app/src/main/AndroidManifest.xml:3-19`, `:50-53`, `:80-126` |
| HM-10 | **Tablet:** los contextos son General, Cocina, Gimnasio y Cuidados; la tablet pública usa la cuenta Hogar, y Hábitos solo se abre con nombre y PIN. La tablet pública **no recibe la llave ni muestra lo sensible** de Hábitos. La bicicleta y el gimnasio ya recortan qué pantallas existen por equipo | `app/lib/nucleo/tablet/usuarios_tablet.dart:22-27`; `app/lib/app/tablet/pantalla_modo_casa.dart:19-58`; D14 y D21 (`DECISIONES.md:307-337`, `:478`); `app/lib/app/bicicleta/acceso_bicicleta.dart:108-125` |
| HM-11 | **Cocina:** el «paso a paso» de la receta es memoria de sesión y su lectura en voz alta está pensada para las bocinas (D6); la tarjeta de Cocina de la tablet dice «Todavía no se muestra en la tablet de la casa». **No hay una pantalla de receta paso a paso** donde poner el botón; sí hay menú y platillos | `app/lib/modulos/alimentacion/casos_uso/lectura_voz.dart:1-22`; `pantalla_modo_casa.dart:24-32`; `app/lib/modulos/alimentacion/pantallas/menu.dart`, `despensa_platillos.dart` |
| HM-12 | **Rutas de Hábitos:** `lector` (Biblia) no es reservada; `oracion`, `devocional`, `sos` y `diario` sí (PIN, FLAG_SECURE, nunca en la tablet pública). Las órdenes de GRAVITY `habitos.abrir_bicicleta` y `habitos.abrir_entrenamiento` solo navegan | `app/lib/modulos/habitos/habitos.dart:61-130`; `app/lib/app/navegacion.dart:54-70`; `app/lib/modulos/gravity/ordenes/orden_bicicleta.dart:4`, `:40`; `orden_entrenamiento.dart:4`, `:39` |
| HM-13 | **El diseño** pide: app de música por persona (`:1430`), listas por actividad «bicicleta, entrenamiento de fuerza (A, B, C), regenerativo, traslado, descanso y adoración o devocional» (`:1431`), controles dentro de la app (`:1432`), música que baja cuando la app habla (`:1433`), lista de adoración en el devocional (`:1434`), etapa 1 sin integración y etapa 2 con Spotify (`:1438-1439`), `ListaMusica` y **`SesionMusica`** (id, sesión, lista, inicio, fin) (`:1463-1464`), lista de calma para antojos (`:1593`) y la pregunta abierta «¿qué tipo de música usas en la bicicleta y en el gimnasio?» (`:1476`) | `docs/modulos/habitos/diseno-app-habitos.md` |
| HM-14 | **Voz y bocinas:** D6 es **propuesta**; el motor de voz no tiene uso `bocinas` mientras no se decida; `audio_session` 0.2.4 (MIT) y `audio_service` 0.18.19 (MIT) se **evalúan** en P3.2b y **no están aprobados**; no hay manejo de foco de audio hoy | `DECISIONES.md:147-165`; `docs/specs/fase-8-motor-de-voz.md:711-745`, `:762`, `:841`; `ROADMAP.md` (control de cambios 3.0) |
| HM-15 | **Precedente de canal nativo sin paquete y sin permiso:** `FLAG_SECURE` y `FLAG_KEEP_SCREEN_ON` por canal en `MainActivity`; el dueño aprobó el segundo el 24/nov/2026 | `app/lib/nucleo/seguridad/pantalla_segura.dart`; `app/lib/nucleo/gimnasio/pantalla_encendida.dart:1-30`; `fase-8-habitos-gimnasio.md:1022-1026` |
| HM-16 | **La API documentada** describe la tabla con las 5 actividades (se genera `operaciones.g.dart` desde `api/openapi.yaml`) y el filtro `actividad` | `api/openapi.yaml:4984-5046`, `:15185`; `app/lib/modulos/ajustes/desarrollador/operaciones.g.dart:3805-3815` |

### 1.6 Conflictos y desajustes con otras decisiones (para el arquitecto)

| # | Conflicto | Propuesta |
|---|---|---|
| C-M1 | El gimnasio reservó «Abrir mi lista» (HM-07) y la bicicleta lo construyó solo para ella; Ajustes de la bici es hoy el único lugar donde se crean listas (HM-05) | Música toma las dos cosas: el botón compartido y la pantalla de listas. Ajustes de la bici conserva solo un acceso «Mis listas de música ▸» que lleva a Música (M5) |
| C-M2 | **El diseño propone `SesionMusica`** (historial de inicio y fin por lista, HM-13); la decisión de esta tarea es **no guardar historial** | **Descartarla** (PM-04). Pedido al arquitecto: quitarla de `diseno-app-habitos.md:1464` |
| C-M3 | El diseño pone «controles dentro de la app», «ver lo que suena» y «la música baja cuando la app habla» como parte de la música (HM-13) | La V1 es la **etapa 1** del diseño (enlaces y controles de medios de Android). Lo demás va a V2 con aprobación (3). Actualizar el diseño |
| C-M4 | El diseño dice «cada quien elige su app de música en Ajustes» (`:1430`); con enlaces, **quien abre el enlace es Android**, no GRAVITY, y no hay forma de forzar la app | La «app» es **derivada del enlace** (Spotify, Amazon Music…) y solo sirve para mostrar el nombre del servicio; no hay ajuste de «app preferida» (PM-05) |
| C-M5 | `hab_musica_listas.actividad` solo admite 5 valores (HM-01): no caben cocinar, leer, trabajar ni descansar | Migración mínima de PM-02 (5.2) |
| C-M6 | `orden` es de 1 a 20 **por persona** en la práctica (HM-05): con listas por actividad se agotaría | `orden` pasa a ser **por actividad** sin tocar el servidor (4.4): el tope de 100 filas por persona ya existe |
| C-M7 | Las piezas de abrir enlaces tienen nombre de bicicleta (`nucleo/bici/enlaces_externos.dart`, `app/bicicleta/proveedores_bicicleta.dart`, HM-06) y Alimentación o el lector no deberían importar de ahí | Pedido a `plataforma`: un contrato neutral (`app/lib/nucleo/musica/`) que Hábitos implementa y los demás módulos consumen (PM-06) |
| C-M8 | **D6 está en propuesta** y la voz de la casa depende de ella | Aquí solo el límite (3.7, 7); nada se especifica sobre las bocinas |
| C-M9 | El agente `habitos` tiene `docs/specs/fase-3-*` y `docs/specs/fase-8-habitos-*`; este archivo se llama `fase-8-musica.md` por instrucción expresa | El arquitecto confirma el nombre o lo renombra a `fase-8-habitos-musica.md` |
| C-M10 | **Módulo propio:** ¿primer nivel (`Modulo.musica` en la matriz de permisos y en el servidor) o dentro de Hábitos? | Pregunta 1. Recomendación: dentro de Hábitos (PM-01) |

---

## 2. Convenciones y palabras

Se aplican las convenciones de `fase-0-cimientos.md` (sección 4) y las de la Fase 3 (`fase-3-habitos.md`, sección 3). Identificadores en español sin acentos; textos de la interfaz en español de México, con acentos y de tú.

| Palabra | Significa aquí |
|---|---|
| **Lista** | Un enlace `https` a una lista, álbum, programa o mezcla de un servicio de música permitido, con un nombre que tú le pones y **una actividad** |
| **Actividad** | Para qué usas la lista: una de las diez de 4.1 |
| **Contexto** | La pantalla o el momento desde donde se toca «Música» (la planeación de la bici, la sesión de gimnasio, la receta…) |
| **Lista sugerida** | La de menor `orden` de la actividad del contexto (4.3). No es una recomendación: es **tu primera** |
| **Servicio** | El nombre del servicio, **derivado del anfitrión del enlace** (Spotify, Amazon Music, YouTube Music, YouTube, Apple Music, Deezer, SoundCloud, Tidal). Solo se muestra; no es una cuenta |
| **Botón Música** | El componente compartido que cualquier módulo pone en su pantalla (6.3) |

**Convenciones propias.**

1. **El dominio es Dart puro, sin dependencias y sin reloj propio**; ninguna cifra es `double`.
2. **Todo lo que decide qué lista se sugiere es una función pura y determinista** (mismas entradas, mismas salidas), sin azar, sin reloj y sin red: se prueba con tablas de ejemplos.
3. **Último cambio gana** (`modificado_en`), como el resto de `hab_*`; ids UUID v4 (como hoy, `ids_bici.dart:55`).
4. **El servidor y el dominio comparten la lista de anfitriones**: quien cambie una cambia la otra, con otra migración (`20261156…`, encabezado). Esta especificación **no la cambia**.

---

## 3. Qué entra sin paquetes y qué necesita aprobación del dueño

### 3.1 La V1 sin paquetes nuevos

La V1 usa solo lo que **ya existe** (HM-06, HM-08, HM-09):

| Necesidad | Cómo se resuelve sin paquete nuevo |
|---|---|
| Abrir una lista | `launchUrl` con la app externa (`AbridorUrlLauncher`), solo `https`; Android entrega el enlace a la app de música si está instalada, o a la persona al navegador (el comportamiento depende del teléfono **[no verificado en aparato]**) |
| Comprobar si hay app que abra el enlace (Android 11 o más) | `<queries>` de `https`, **ya declarado** |
| Pausa, salto y volumen | **Los controles de medios de Android** (cortina de notificaciones, audífonos, botón de la pulsera) y la propia app de música: no hay código |
| Guardar y sincronizar | La tabla, la base local y la cola de la bicicleta (`habitos.musica_lista`, `contrato_bici.dart:48`), **sin cambios** de columnas |
| Preferencias de este equipo (mostrar o no el botón en cada módulo) | `shared_preferences` o la copia local de Hábitos, como el aviso del banco del gimnasio (`aviso_banco.dart:39`) |
| Windows (laptop) | `url_launcher` funciona en Windows **[no verificado en esta sesión]**; la laptop sirve sobre todo para **organizar** las listas con teclado |

**Cambios de la V1 fuera del `pubspec`** (los hacen otras áreas, sección 12.2; ninguno pide un permiso nuevo): una migración que amplía una lista de valores (5.2); un contrato neutral en `nucleo/` (PM-06); validadores de la cola con las nuevas actividades (`validacion_bici.dart:199-224`); un alcance de borrado opcional.

### 3.2 Recibir un enlace compartido (V1.1) — **decisión del dueño, no aprobado**

| | |
|---|---|
| **Qué es** | Desde la app de música, tocar *Compartir › GRAVITY* abre el alta de una lista con el enlace ya pegado. Ahorra copiar y pegar |
| **Qué haría falta** | Un filtro de intención `SEND` de texto en el manifiesto y un canal nativo en `MainActivity` (el mismo patrón que `FLAG_SECURE` y pantalla encendida, HM-15). **Ningún paquete.** Hoy no hay ningún filtro de compartir (HM-09) |
| **Permisos** | Ninguno nuevo. Aviso honesto: GRAVITY aparecería en la hoja «Compartir» de **cualquier** app que comparta texto. La app **solo acepta** un texto que sea un enlace de un servicio permitido (`esEnlaceDeMusica`) y, si no, dice «Eso no parece una lista de música» y no guarda nada |
| **Datos que salen** | Ninguno: el texto entra, no sale |
| **Estado** | **Decisión del dueño, no aprobado** (pregunta 6). Recomendación: sí, después de usar la V1 unas semanas |

### 3.3 Que la música baje cuando la app habla (V2-a) — **decisión del dueño, no aprobado**

| | |
|---|---|
| **Qué es** | Aceptación del diseño (`:1433`) y CA-B-48 de la bicicleta: cuando GRAVITY habla (receta, descanso del gimnasio, aviso de hidratación), el volumen de la app de música baja y vuelve después |
| **Qué haría falta** | Manejo del **foco de audio** de Android. Candidato `audio_session` 0.2.4 (MIT), ya señalado para evaluarse en P3.2b del motor de voz (HM-14; fuente: esa especificación, no re-verificado hoy); **no está aprobado** |
| **Permisos** | Ninguno conocido **[no verificado]** |
| **Datos que salen** | Ninguno |
| **Nota** | Es **del motor de voz**, no de Música: Música no lo construye; solo lo consume si el dueño lo aprueba allá. Mientras tanto, voz y música pueden sonar a la vez (R-M-7) |

### 3.4 Controles y «ahora suena» de otras apps (V2-b) — **decisión del dueño, no aprobado; no recomendado**

| | |
|---|---|
| **Qué es** | Pausar, saltar y **ver qué canción suena** dentro de GRAVITY aunque suene en otra app (`diseno-app-habitos.md:1432`) |
| **Qué haría falta** | En Android, leer las sesiones de medios de **otra** app exige que GRAVITY sea un **servicio de acceso a las notificaciones**, un acceso especial que la persona concede en Ajustes del sistema **[conocimiento de la plataforma Android, no verificado en esta sesión]**. **No hay paquete evaluado**; `audio_service` sirve para publicar el audio **propio** y no para controlar el de otra app **[no verificado]** |
| **Qué datos saldrían** | Nada fuera del teléfono si se programa bien, **pero** ese acceso permite que la app lea **todas las notificaciones** del teléfono (mensajes, bancos, salud): es un riesgo de privacidad mucho mayor que la ventaja |
| **Regla si algún día se aprueba** | «Ahora suena» vive **solo en memoria**, nunca se guarda, nunca va a Supabase, a la IA ni a las bocinas |
| **Recomendación** | **No.** Los controles de medios de Android ya dan pausa y salto sin permiso (3.1) |

### 3.5 Spotify con cuenta (V2-c) — **decisión del dueño, no aprobado; no recomendado**

| | |
|---|---|
| **Qué haría falta** | `spotify_sdk` 4.3.4 (Apache-2.0), una app registrada en el panel de desarrolladores de Spotify con la cuenta Premium del dueño (fuente: `fase-8-habitos-bicicleta.md:249-257`, verificado el 23/nov/2026; **no re-verificado hoy**) |
| **Límites** | El diseño recuerda los del modo desarrollo (Premium para quien registra, 5 usuarios, endpoints reducidos) y manda **verificar lo vigente antes de programar** (`diseno-app-habitos.md:1442`) |
| **Permisos y manifiesto** | `<queries>` del paquete y esquema de retorno de la autenticación |
| **Datos que salen** | La autenticación y el estado de reproducción van a **Spotify**. **GRAVITY no guardaría la cuenta ni ningún token** en el servidor ni en la base local; lo que el SDK guarde por su cuenta **no está verificado** |
| **Pareja** | Usa Amazon Music, cuya API el diseño da por cerrada (`:1445`): solo enlaces |
| **Recomendación** | **No integrar.** El enlace da lo mismo para elegir la lista |

### 3.6 Bluetooth (V2-d) — **decisión del dueño, no aprobado; no hace falta para oír música**

Oír música por unos audífonos o una bocina **Bluetooth** lo hace Android con la app de música: **GRAVITY no necesita Bluetooth** y no pide permiso. Solo haría falta si el dueño quisiera que la app **sepa a qué salida está conectada** (por ejemplo, avisar «estás en la bocina de la casa»): eso pide el permiso de Bluetooth de Android 12 o más (`BLUETOOTH_CONNECT`), un paquete **no evaluado** y revela qué aparatos tiene la persona. El único paquete Bluetooth ya examinado en el proyecto, `flutter_blue_plus` 2.3.15 (`fase-8-habitos-bicicleta.md:282-284`), es para sensores de baja energía, tiene **licencia propia** (libre para uso personal, comercial con licencia) y **no sirve para esto** **[no verificado]**. **Recomendación:** no hacer nada.

### 3.7 Música por las bocinas de la casa (D6): solo el límite

**Decisión aparte del dueño, dentro de D6 (propuesta). No se especifica aquí el control de las bocinas.** El límite que sí queda fijado:

1. **Nada de Música sale hacia las bocinas ni hacia el puente de casa** (Home Assistant). El código de Música **no importa** `puente_casa.dart` ni crea `UsoVoz.bocinas` (misma regla que la regla 12 del motor de voz, `fase-8-motor-de-voz.md:841`).
2. La cuenta de rol **Casa** (Hogar) **no lee** `hab_musica_listas` (RLS «solo tú», HM-01).
3. Las bocinas Xiaomi son **bocinas con Chromecast integrado** (D6, `DECISIONES.md:149`): oír música en ellas lo hace **la app de música del teléfono** con su propio botón de transmitir, **sin que GRAVITY intervenga** y sin que pase nada por GRAVITY. Eso **no es una función de GRAVITY** y no requiere ninguna decisión **[no verificado en aparato]**.
4. Si el dueño decide algún día que GRAVITY **pida música** a las bocinas (una frase fija «pon música» a una bocina), sería una función de D6 y del agente `casa`, con su propia especificación, y **solo con una lista de la casa** (3.8): nunca con las listas personales.

### 3.8 Lista de la casa — **decisión del dueño, no aprobado**

Si el dueño quiere una lista que **cualquiera de la casa abra desde la tablet pública** (por ejemplo «Cocina»):

- **No puede ser `hab_musica_listas`** (es de una persona, HM-01). Sería una **tabla propia del módulo Casa** (fuera del prefijo `hab_`), configurada por el dueño y la pareja (como la configuración del hogar, D19) y leída por el rol Casa; solo enlaces de la lista de 27 anfitriones; cuota pequeña. La especificaría `casa` con `backend`.
- **No usa ninguna cuenta personal.** GRAVITY no inicia sesión en nada. **Aviso honesto:** al tocar «Abrir», Android entrega el enlace a la app de música **instalada en esa tablet**, y **con qué cuenta está iniciada esa app no lo controla GRAVITY**; se recomienda que la tablet pública tenga una cuenta propia de la casa o ninguna (pregunta 5).
- Mientras no se decida, **la tablet pública no muestra Música** (7.2).

---

## 4. Reglas (sin IA)

Todas son **funciones puras del dominio** (`paquetes/habitos_dominio/lib/src/musica/`).

### 4.1 Las diez actividades (PROPUESTO, PM-02)

| Id (`actividad`) | Texto | Origen | Valor hoy en el servidor |
|---|---|---|---|
| `bicicleta` | Bicicleta | Diseño `:1431` | Sí |
| `fuerza` | Gimnasio · fuerza (A, B y C) | Diseño `:1431` | Sí |
| `regenerativo` | Gimnasio · regenerativo | Diseño `:1431` | Sí |
| `traslado` | Traslado | Diseño `:1431` | Sí |
| `devocional` | Orar y devocional | Diseño `:1431`; el dueño dice «orar» | Sí |
| `cocinar` | Cocinar | Decisión del dueño, 25/nov | **No: se agrega** |
| `leer` | Leer | Decisión del dueño, 25/nov | **No: se agrega** |
| `trabajar` | Trabajar | Decisión del dueño («quizá») | **No: se agrega** |
| `descansar` | Descansar y calma | Diseño `:1431` («descanso») y `:1593` («calma para antojos») | **No: se agrega** |
| `otra` | Otras (personalizadas) | Decisión del dueño de esta tarea («personalizadas») | **No: se agrega** |

- **Se conserva `devocional`** como id de «orar» para no migrar filas viejas ni cambiar nada que ya use ese valor (PM-02).
- **Personalizadas = `otra`.** Una lista personalizada se llama como la persona quiera («Limpiar la casa») y se agrupa en «Otras». **No hay actividades personalizadas con nombre propio**: ninguna pantalla las dispara, así que **no hay sugerencia automática** para ellas (se abren desde Música). Evita una columna nueva.
- **Una lista tiene una actividad.** Para usar la misma lista en otra actividad: **«Usar también en…»** crea **una copia** con otro id y otra actividad (4.4). Alternativa con columna `actividades` en la pregunta 3.

### 4.2 Qué se guarda de una lista

`nombre` (1 a 60), `enlace` (de 27 anfitriones, 10 a 300), `actividad`, `app` (derivada, 4.5) y `orden`. **Nada más.** El nombre es texto libre que el servidor no puede vigilar: la pantalla recomienda **no escribir nombres de personas ni datos personales** (R-M-2).

### 4.3 Sugerencia por contexto (PROPUESTO, PM-03)

Es una **tabla fija**; ninguna función mira el historial, la hora ni la IA.

| Contexto (dónde está la persona) | Actividad sugerida | Quién pone el botón |
|---|---|---|
| Bicicleta › Planear la salida, y la tarjeta de Hoy de la salida | `bicicleta` | Hábitos (ya tiene «Abrir mi lista», HM-06) |
| Gimnasio › Sesión de hoy y sesión en curso, plantillas A, B y C | `fuerza` | Hábitos (gimnasio) |
| Gimnasio › Sesión de hoy y en curso, plantillas R1 y R2 | `regenerativo` | Hábitos (gimnasio) |
| Alimentación › menú del día y platillo (donde se ve la receta) | `cocinar` | Alimentación (HM-11) |
| Hábitos › Lector (lectura de la Biblia) | `leer` | Hábitos |
| Hábitos › Oración y Devocional (pantallas reservadas) | `devocional` | Hábitos |
| Hoy › bloque de agenda de tipo `trabajo` | `trabajar` | Hábitos |
| Hoy › bloque de agenda de tipo `traslado` | `traslado` | Hábitos; **no se ofrece durante la lección de inglés en audio** (la lección es voz y audio, R-M-7) |
| Hábitos › SOS (pausa de antojo) | `descansar` | Hábitos eliminar; **no escribe ni registra que se tocó** (CA-M-10) |
| Pantalla Música, sin contexto | — (la persona elige) | Música |

**Regla de la lista sugerida.** Dentro de la actividad, la de **menor `orden`**; empate por nombre (como hoy, `repositorio_bici.dart:497-500`). **Si no hay ninguna de esa actividad, no hay sugerida** y el botón dice «Agregar música para cocinar»: **no se cae en una lista de otra actividad** (sería una sorpresa).

**Lo que la sugerencia NO hace:** no abre nada sola, no suena sola, no manda avisos, no aprende, no usa la hora, no mira lo que escuchaste.

### 4.4 Orden y copias

- `orden` pasa a ser **por actividad** (de 1 a 20 dentro de la actividad). La app asigna el siguiente de **su actividad**, no «número de listas + 1» (HM-05). Más de 20 en una actividad se rechaza con «Ya tienes 20 listas para esto; quita una.» El tope de **100 listas por persona** ya existe (HM-01).
- **«Poner primero»** asigna `orden = 1` y recorre las demás de esa actividad (un toque en la fila).
- **«Usar también en…»** copia (nombre, enlace) con id nuevo, actividad nueva y el siguiente `orden` de esa actividad. Si se llega a 100, dice «Llegaste al tope de listas.» sin culpa.

### 4.5 Servicio derivado del enlace (PROPUESTO, PM-05)

El nombre del servicio sale del anfitrión (tabla de 27 → 8 servicios) y **solo se muestra**. La columna `app` se llena con `spotify` o `amazon_music` si corresponde y con `otra` en los demás (YouTube, Apple Music, Deezer, SoundCloud, Tidal); **no se amplía su check** (hoy siempre queda `otra`, HM-05). No hay «app preferida» (C-M4).

### 4.6 Limpieza del enlace al guardarlo (PROPUESTO, PM-07)

Los enlaces que se copian con «Compartir» suelen traer parámetros de seguimiento. Se **quitan** al guardar los de una **lista corta editable del dominio**: `si` y los que empiezan con `utm_`. Se **conservan** los que identifican la lista (`list`, `v`, `t`, `p`, `context`…). **No toca el anfitrión ni la ruta ni agrega nada**; es idempotente. El motivo: no guardar identificadores de una cuenta («cuenta del servicio, tokens: nunca»). **[no verificado en esta sesión:** que un parámetro `si` de un enlace compartido de Spotify identifique a quien lo comparte; es lo que reportan los servicios en general, y la regla es inocua si no es así.**]**

### 4.7 Qué hace «Abrir»

1. Valida otra vez que sea `https` y de un anfitrión permitido (defensa en profundidad; ya se validó al guardar).
2. Llama a `abrirHttps`. Si devuelve `true`, **no hace nada más** (no guarda que se abrió).
3. Si devuelve `false`: «No se pudo abrir. Abre tu app de música y busca tu lista.» y ofrece **Copiar el enlace** (portapapeles del sistema, sin paquete). Sin reintentos automáticos.

### 4.8 Mensajes (catálogo)

Ningún mensaje usa *fallaste, fracaso, perdiste, culpa, castigo, vergüenza* ni `!` (`MensajesHabitos.prohibidas`). Ejemplos propuestos: «Aún no tienes música para cocinar.» · «Agregar una lista» · «Pega aquí solo listas de música: Spotify, Amazon Music, YouTube Music, YouTube, Apple Music, Deezer, SoundCloud o Tidal.» (ya existe, `enlaces.dart:229`) · «No se pudo abrir.» · «Guardado · Deshacer.» · «Música baja con tu app de música, no con GRAVITY.» (aviso de la pantalla, 6.1).

---

## 5. Modelo de datos

### 5.1 Qué se guarda y dónde

| Dato | Dónde vive | ¿Sale del dispositivo? | Quién lo ve |
|---|---|---|---|
| **Listas** (nombre, enlace, actividad, app, orden) | `hab_musica_listas` (ya existe, HM-01) y su espejo local `MusicaListas` (`base_local.dart:323-335`) | Sí, a **tu hogar** (Supabase con RLS) | Solo tú |
| **Preferencias del equipo** (mostrar o no el botón en cada módulo) | Copia local del equipo | **No** | Solo ese equipo |
| **Lista sugerida, servicio, orden en la actividad, enlaces limpios** | **No se guardan: se calculan** | — | — |
| **Qué escuchaste, cuándo, cuántas veces; cuenta; tokens; qué app abrió; nombres de canciones o artistas** | **No existen** (5.3) | — | — |
| **Datos para una IA** | **No existe** | — | — |

**Por qué los enlaces van en claro y no cifrados ni solo en el teléfono.** Son enlaces a listas de servicios de música, como los de la bicicleta (HM-01); la laptop debe mostrarlos (es donde más cómodo se organizan) y el dueño pidió que Hábitos fuera «solo tú» por RLS. El riesgo residual (un nombre de lista o un enlace privado que insinúe algo personal, R-M-2 y R-M-3) queda bajo RLS y se mitiga con las reglas de arriba; la alternativa más estricta está en R-M-3.

### 5.2 La migración propuesta (backend, M2)

**Propuesta PM-02 · Ampliar solo el check de `actividad`.** Una migración nueva, hacia adelante, que **reemplaza** la restricción de `hab_musica_listas.actividad` por una con las **diez** actividades de 4.1 (las 5 de hoy más `cocinar`, `leer`, `trabajar`, `descansar` y `otra`). **Ampliar una lista de valores no invalida ninguna fila existente.**

- **No hay tabla nueva ni columna nueva.** La sugerencia sale de `orden`; la copia se hace con filas; el servicio sale del enlace.
- **Se descartan a propósito** las columnas que se habían pensado: **`favorita`** (la «primera» ya es `orden = 1`, 4.3), **`ultima_vez`** (es historial de uso, RM3 y PM-04) y **`actividades` múltiples** (cuesta una columna `text[]`, su validación en servidor, en la cola y en la base local para ahorrar copias de filas; **pregunta 3** lo deja al dueño con la recomendación de copiar filas).
- **El espejo local no cambia** (la columna `actividad` local es texto sin restricción, `base_local.dart:326-333`), así que **no hay migración de la base local**.
- **El servidor debe seguir rechazando** un valor fuera de las diez, cualquier columna extra y todo lo de la sección 5.3.
- **Opcional, en la misma migración (PM-08): alcance de borrado `musica`.** Hoy solo `todo` borra las listas (HM-04); una persona que quiera borrar **solo** sus listas tendría que quitarlas una por una. Se agrega `hab_borrar_mis_datos('musica')`, que borra **solo** `hab_musica_listas` y no toca sobres, modos ni `epoca_nube`. `bicicleta` y `entrenamiento` **siguen sin tocarlas**. Obliga a reescribir dos funciones grandes (como hizo `20261155`): es el único riesgo de la migración (R-M-12). *Si se veta:* quitar la fila de «Mis datos» y dejar solo «Quitar» por lista y `todo`.

**Qué debe actualizar backend en lo existente:** el número de migración y de prueba SQL (la última integrada es `20261156000000` y la 138; en el árbol de trabajo hay además, sin integrar, una `20261157000000_habitos_bici_pareja.sql` y una prueba 139 de otra tarea: **este bloque toma el siguiente libre que le dé el arquitecto**); la entrada de `supabase/README.md` (`:487`, `:542`, `:549-551`); y la documentación de la tabla en `api/openapi.yaml` (pedido a `asistente`).

### 5.3 Qué NO se almacena, nunca

| Qué | Por qué | Cómo se garantiza |
|---|---|---|
| **Historial de lo que escuchó** (qué, cuándo, cuánto, cuántas veces; ni «última vez abierta») | Es un registro de conducta sin función en la V1; el diseño lo proponía (`SesionMusica`) y se descarta (PM-04) | No hay columna ni tabla; abrir **no llama** al repositorio ni a la cola (CA-M-09, 13) |
| **Cuenta del servicio** (usuario, correo, identificador, nombre de perfil) | GRAVITY no inicia sesión en ningún servicio | Sin columna; el enlace con usuario ya se rechaza (`credenciales`, `enlaces.dart`) |
| **Tokens** (OAuth, de SDK, de sesión) | No hay integración | Sin columna; sin paquete de integración (CA-M-16) |
| **Parámetros que identifican a quien compartió el enlace** | Cuenta o seguimiento por la puerta de atrás | Se limpian al guardar (4.6) |
| **Nombres de canciones, artistas, letras, duraciones** | GRAVITY no sabe qué suena (3.4) | Sin columna |
| **Dónde, con quién ni en qué actividad concreta se abrió** | Sería un diario | Abrir no escribe nada |
| **Que la música se abrió desde el SOS** | Revelaría un hábito a eliminar | Sin registro y sin cola (CA-M-10) |

### 5.4 Cola, local primero

Se reutiliza **sin cambios** la cola de la bicicleta (`habitos.musica_lista` y `habitos.musica_lista_borrar`, `contrato_bici.dart:48`, `:54`, `:103`): alta y borrado sin conexión, mismo id al reintentar, sin duplicados. Cambia solo el validador (`validacion_bici.dart:199-224`), que debe aceptar las diez actividades. Las columnas que viajan no cambian (`contrato_bici.dart:186-193`). **Todo funciona sin red.**

---

## 6. Pantallas y flujos

Siguen `DISENO_UX_UI.md`: teléfono (lo que se hace en el momento), laptop (organizar) y tablet (sección 7.2). **Personalidad:** la de Hábitos (calma) en las pantallas M1 a M4; el **botón compartido hereda la personalidad de la pantalla que lo contiene** (Sport en la bici y el gimnasio, contemplativa en oración y lector; `personalidad_modulo.dart:208`). **No se crea una personalidad nueva.** Todas con estados **vacío, cargando, sin conexión y error**, sin reintentos automáticos.

### 6.1 Mapa de pantallas

| # | Pantalla | Versión | Teléfono | Laptop | Tablet personal | Tablet pública |
|---|---|---|---|---|---|---|
| M1 | **Música** (listas agrupadas por actividad; botón *Abrir* en cada fila; *Poner primero*; menú: editar, usar también en…, quitar) | V1 | Sí | Sí (principal) | Sí | **No** |
| M2 | **Agregar o editar una lista** (nombre, enlace pegado, actividad) | V1 | Sí | Sí | Sí | **No** |
| M3 | **Hoja «Música para…»** (la sugerida arriba; las otras de la actividad; *Agregar una lista*) | V1 | Sí | Sí | Sí | **No** |
| M4 | **Ajustes › Música** (mostrar el botón en cada módulo; «Qué se guarda y qué no»; *Mis datos de música*) | V1 | Sí | Sí | Sí | **No** |
| M5 | **Botón «Música»** en la bici, el gimnasio, la receta, el lector, la oración y el devocional, y los bloques de trabajo y traslado | V1 | Sí | Sí | Sí | **No** |
| M6 | **Recibir un enlace compartido** (el alta con el enlace ya pegado) | V1.1 | Sí | No | Sí | No |

**Navegación.** Dentro de Hábitos: una fila **Música** en la pantalla de Hábitos (junto a Bicicleta y Mi gimnasio) con rutas nuevas `musica`, `musica/agregar`, `musica/ajustes` (relativas a `/habitos`, como `rutasHabitos`, `habitos.dart:61`). El parámetro `?actividad=` de la ruta `musica` solo **preselecciona** la actividad. Ninguna de las pantallas es «reservada» (los enlaces públicos de listas no son sensibles); **sin FLAG_SECURE** salvo cuando el botón vive dentro de una pantalla que ya es reservada (oración, devocional, SOS: ahí el botón hereda su protección, HM-12).

### 6.2 Flujos clave (V1)

| # | Flujo | Pasos | Toques |
|---|---|---|---|
| F-M1 | **Abrir la música de lo que haces** (hay lista sugerida) | En la pantalla de origen → *Música* → se abre la app de música | **1** |
| F-M2 | **Abrir otra lista de la misma actividad** | *Música* (caret ▾) → elegir | **2** |
| F-M3 | **Primera lista** | Pantalla Música o botón «Agregar música para cocinar» → *Agregar una lista* → pegar enlace, nombre, actividad → Guardar | **4** (más pegar) |
| F-M4 | **Mover una lista a otra actividad también** | Fila → menú → *Usar también en…* → actividad | 3 |
| F-M5 | **Poner primera** | Fila → *Poner primero* | 1 |
| F-M6 | **Quitar una lista** | Fila → menú → *Quitar* → «Quitada · Deshacer» | 2 |
| F-M7 | **Desde la voz** | «Abre música» → se abre la pantalla Música (la persona toca *Abrir*) | 1 + el de la persona |
| F-M8 | **Sin app de música** | *Música* → «No se pudo abrir. Abre tu app de música y busca tu lista.» → *Copiar el enlace* | 2 |

### 6.3 El botón compartido «Música» (M5)

- **Un componente en `app/lib/diseno/`** con cuatro estados: **con lista sugerida** («Música · *Cocina*» y un caret para elegir otra), **sin lista de esa actividad** («Agregar música para cocinar»), **sin Hábitos o equipo sin permiso** (no se muestra) y **no se pudo abrir** (aviso). Tamaño táctil de **64 dp** en las pantallas en movimiento (bici, gimnasio) y de 48 dp en el resto.
- **Contrato neutral (PM-06).** `app/lib/nucleo/musica/` define una interfaz pequeña, **sin dependencia de Hábitos**: «dame la lista sugerida para esta actividad» y «ábrela». **Hábitos la implementa** (proveedor sobrescrito en el arranque, como `abridorDeEnlacesProvider`, HM-06); Alimentación, el lector y los demás **solo consumen el contrato y el componente**. Sin Hábitos activo o sin permiso (cuidador, Hogar, cuenta maestra, tablet pública), la implementación nula **oculta el botón**.
- **Sin salir del contexto.** El botón abre la app de música y GRAVITY queda **en segundo plano con su pantalla intacta**. El cronómetro de la bici y el descanso del gimnasio se calculan con **instantes** (`fase-8-habitos-bicicleta.md:202`, PB-20; `fase-8-habitos-gimnasio.md:656`), así que **siguen contando** aunque GRAVITY pase a segundo plano. Que Android conserve la pantalla de origen al volver, y que la música siga sonando, **se comprueba en el A52** (sección 10). Mientras no se apruebe V2-a, **no hay hoja intermedia obligatoria**: con una sola lista es directo; con varias, el caret abre M3.
- **En la bici**, al abrir desde Planear sale la misma línea de escucha exterior que ya existe (`fase-8-habitos-bicicleta.md`, 4.2 y HB-05).

### 6.4 Pantalla M1, Música

```
┌──────────────────────────────────┐
│ ◀ Música                      ⚙ │
├──────────────────────────────────┤
│ Abre tus listas en tu app de     │
│ música. GRAVITY no reproduce ni  │
│ guarda lo que escuchas.          │
│                                  │
│ Bicicleta                        │
│  ▸ Rodada larga      Spotify  [Abrir] │
│ Gimnasio · fuerza                │
│  ▸ Pesas             YouTube Music [Abrir] │
│ Cocinar                          │
│  ▸ Cocina tranquila  Amazon Music [Abrir] │
│  ▸ Domingo           Amazon Music [Abrir] │
│ Leer · Orar · Trabajar · …       │
│  (sin listas)  [Agregar una lista]│
├──────────────────────────────────┤
│ [ + Agregar una lista ]          │
└──────────────────────────────────┘
```

Los nombres de arriba son **ejemplos inventados**. Cada fila anuncia a un lector de pantalla «Lista Cocina tranquila, de Amazon Music, para cocinar. Botón Abrir».

### 6.5 Textos fijos de la pantalla

Línea bajo el título: «Abre tus listas en tu app de música. GRAVITY no reproduce ni guarda lo que escuchas.» · En M2, bajo el campo del enlace: «Copia el enlace de la lista desde tu app de música (Compartir › Copiar enlace) y pégalo aquí. Solo se guarda el enlace.» · «Evita poner nombres de personas en el nombre de la lista.» (R-M-2).

---

## 7. Privacidad y seguridad

| Qué | Regla |
|---|---|
| **A la IA** | Nada: ninguna función de Música llama a una IA, y ninguna herramienta de GRAVITY devuelve nombres ni enlaces de listas (7.3) |
| **A las bocinas** | Nada: sin `puente_casa.dart`, sin `UsoVoz.bocinas` (3.7) |
| **A Supabase** | Solo la fila de la lista (nombre, enlace, actividad, app, orden), por RLS «solo tú»; **nunca** historial, cuenta ni token (5.3) |
| **La cuenta maestra, el cuidador, Hogar y `anon`** | No leen ni escriben nada (la regla de `hab_*`, HM-01); el dueño y el coadministrador ven **solo lo propio** |
| **Bitácora** | Las tablas no escriben en la bitácora y el prefijo `hab_` las oculta |
| **Enlaces** | Solo `https` y de los 27 anfitriones; nada se abre sin un toque (RM4); se rechaza un enlace con usuario, puerto, coordenadas o ruta |
| **Notificaciones** | **No hay ninguna** de Música |
| **Capturas** | M1 a M4 sin FLAG_SECURE (los enlaces a listas no son sensibles); el botón dentro de pantallas reservadas hereda la protección de la pantalla |
| **Borrar y exportar** | *Mis datos de Hábitos* exporta y borra por tipo: `todo` y, con PM-08, el alcance `musica`; cada lista se quita sola con *Deshacer* |

### 7.1 D6 y D3: el límite en una línea

**Dinero y datos clínicos nunca a la IA ni a las bocinas (D3, D6). La música no es ni una cosa ni la otra, pero el módulo se comporta igual: no sale a la IA ni a las bocinas.** Cualquier cambio a eso es una decisión del dueño dentro de D6 y no se hace desde este módulo.

### 7.2 Tablets y laptop

- **Tablet pública de la casa (Hogar, D14):** **no muestra Música ni el botón**, **ni siquiera con nombre y PIN**. Las listas son personales y el módulo no las expone en un equipo compartido: es la regla del dueño de esta tarea («nunca desde allí datos personales»). El contexto Cocina de la tablet no cambia (`pantalla_modo_casa.dart:24-32`). Se agrega a `acceso_musica.dart` (patrón de `acceso_bicicleta.dart`, HM-10).
- **Tablet personal:** igual que el teléfono; cada tablet tiene su preferencia local de mostrar el botón.
- **Laptop:** M1 a M4 completas (aquí es donde más cómodo se organizan las listas); «Abrir» llama a la aplicación o al navegador predeterminado.
- **Lista de la casa:** decisión del dueño (3.8, pregunta 5). Si se aprueba, **sin cuentas personales** y solo la ve el rol Casa.

### 7.3 Filtro de D3 para el asistente

Cualquier carga que llegue al asistente en el servidor se rechaza si trae claves de Música (`enlace`, `lista_musica`, `musica`, `playlist`, `spotify`…). Es un pedido a `asistente` (12.2) y una prueba (CA-M-23), como se hizo con la bicicleta (B6).

---

## 8. Etapas de construcción y paquetes de trabajo

**Ningún paquete de M1 a M7 agrega una dependencia ni un permiso.**

| Etapa | Paquete | Agente | Entrega | Depende de |
|---|---|---|---|---|
| **M0** | Aprobar esta especificación; responder las preguntas 1, 2 y 3; registrar la decisión **D-M** (12.1) | arquitecto y dueño | Preguntas contestadas; decisión registrada | — |
| **M1** | **Dominio** | habitos | `paquetes/habitos_dominio/lib/src/musica/`: las diez actividades; mover `ListaMusica`, `ActividadMusica`, `AppMusica` y la lista de anfitriones desde `bici/enlaces.dart` con re-exportación; servicio derivado; limpieza del enlace; mapa contexto→actividad; lista sugerida; orden por actividad; copias; mensajes (CA-M-01 a 10) | M0 |
| **M2** | **Servidor** | backend | Migración con el check de diez actividades y, si no se veta, el alcance `musica`; pruebas SQL (CA-M-11 a 14); actualizar `supabase/README.md` | M0 (pregunta 3) |
| **M3** | **Plataforma** | plataforma | Contrato neutral `app/lib/nucleo/musica/` (PM-06); abridor sin nombre de bici; validadores de la cola con las diez actividades; `acceso_musica.dart` (no en tablet pública); rutas `musica`, roles; alcance de borrado `musica` en *Mis datos*; preferencia local de mostrar el botón (CA-M-16 a 22) | M1, M2 |
| **M4** | **Diseño** | diseno | Botón compartido, hoja «Música para…», fila de lista, estado vacío, cargando, sin conexión y error; maquetas M1 a M5 (CA-M-26) | Spec aprobada |
| **M5** | **App Hábitos V1** | habitos | Casos de uso y pantallas M1 a M4; fila Música en Hábitos; botón en bici (reemplaza el actual), gimnasio (E4 y E5), lector, oración y devocional, SOS y bloques de trabajo y traslado de Hoy; Ajustes de la bici apunta a Música (CA-M-15 a 20) | M1, M3, M4 |
| **M5b** | **Alimentación** | alimentacion | El botón en el menú del día y el platillo (HM-11) con el contrato neutral | M3, M4 |
| **M6** | **Asistente** | asistente | `habitos.abrir_musica` (`soloLocal`, solo navega; no abre enlaces), orden *«abre música»* y *«música para cocinar»*, el filtro de D3 de 7.3, `api/openapi.yaml` con las diez actividades (CA-M-23 a 25) | M2 |
| **M7** | **Calidad V1** | calidad | Revisión de cierre: RLS, sin historial, sin cuenta ni token, sin IA ni bocinas, sin paquetes ni permisos nuevos, tablet pública, accesibilidad; mediciones en el A52 y la tablet | M5 |
| — | **Compuerta del dueño** | dueño | Usa la V1 y responde las preguntas 5 a 8 | M7 |
| **M8** | **V1.1: enlace compartido** (**decisión del dueño, no aprobado**) | plataforma, habitos | Filtro de intención y canal nativo; alta con el enlace pegado; solo anfitriones permitidos (CA-M-27) | Aprobación (pregunta 6) |
| **M9** | **V1.1: lista de la casa** (**decisión del dueño, no aprobado**) | casa, backend | Se especifica aparte (3.8) | Aprobación (pregunta 5) |
| *V2* | Foco de audio, controles, Spotify, Bluetooth | — | **Se especificarán aparte y solo con la aprobación** de cada uno | Decisión del dueño |

**Orden sugerido.** M0; luego **M1, M2 y M4 en paralelo**; después M3 y M5 (M5 puede empezar con un repositorio en memoria); M5b y M6 cuando exista M3 y M2; M7 al final.

---

## 9. Criterios de aceptación

Dónde van las pruebas: **dominio** `paquetes/habitos_dominio/test/musica/` (`cd paquetes/habitos_dominio && dart test`); **app** `app/test/modulos/habitos/musica/` (`cd app && flutter analyze && flutter test`); **servidor** `supabase/tests/` con el siguiente número libre (la última integrada es la 138 y hay una 139 sin integrar de otra tarea; lo asigna el arquitecto); **manual** en el Galaxy A52, la laptop y la tablet, anotado en `docs/revisiones/`. Los nombres de archivo son propuestas. Cada criterio incluye un **caso malo**.

### 9.1 Reglas (M1)

| # | Criterio | Cómo se comprueba |
|---|---|---|
| CA-M-01 | **Actividades:** son exactamente diez ids (4.1), cada una con su texto; las cinco de hoy conservan su id. **Caso malo:** `spotify`, una cadena vacía o `Cocinar` (mayúscula) se rechazan | `actividades_test.dart` |
| CA-M-02 | **Enlaces:** se aceptan los 27 anfitriones y solo ellos (la misma lista que el servidor); se rechazan `http:`, `javascript:`, usuario, puerto, punto final, barra invertida, coordenadas y un enlace de Strava, Komoot, Google Maps u OpenStreetMap. **Caso malo:** agregar `m.youtube.com` falla | `enlaces_musica_test.dart` (ampliación de `enlaces_test.dart` de la bici) |
| CA-M-03 | **Limpieza (4.6):** `…?si=ABC&utm_source=x` queda sin esos dos; `…?list=PL1&v=2&t=30` queda igual; es idempotente; **nunca** cambia el anfitrión ni la ruta ni agrega parámetros; un enlace sin parámetros no cambia. **Caso malo:** quitar `list` o `v` falla la prueba | `limpieza_enlace_test.dart` |
| CA-M-04 | **Servicio derivado:** los 27 anfitriones dan los 8 servicios; `app` = `spotify` o `amazon_music` si corresponde y `otra` en los demás. **Caso malo:** un anfitrión no permitido no da servicio | `servicio_musica_test.dart` |
| CA-M-05 | **Sugerencia (4.3):** cada contexto de la tabla da su actividad; con dos listas gana la de menor `orden` y el empate lo decide el nombre; **sin lista de esa actividad no hay sugerida y no se cae en otra actividad**; un contexto sin fila (la pantalla Música) no sugiere nada. **Caso malo:** el resultado **no cambia** con la hora, con listas de otra actividad ni con un historial (no existe) | `sugerencia_test.dart` |
| CA-M-06 | **Orden por actividad (4.4):** la siguiente lista toma el siguiente número **de su actividad**; *Poner primero* recorre las demás sin repetir; la lista 21 de una actividad se rechaza con su mensaje; el total de 100 se respeta. **Caso malo:** dos listas de actividades distintas pueden tener el mismo `orden` sin conflicto | `orden_musica_test.dart` |
| CA-M-07 | **«Usar también en…»:** crea otra fila con id nuevo, mismo enlace y otra actividad; no cambia la original; con 100 listas dice «Llegaste al tope de listas.». **Caso malo:** copiar a la misma actividad no hace nada | `copiar_lista_test.dart` |
| CA-M-08 | **Tono:** ningún mensaje usa las palabras de `MensajesHabitos.prohibidas` ni `!`; «No se pudo abrir» no culpa | `mensajes_musica_test.dart` |
| CA-M-09 | **Sin historial:** abrir una lista **no llama** al repositorio, a la cola ni al servidor (cliente falso y repositorio falso sin una sola llamada); no existe ninguna clase, campo ni tabla `SesionMusica`, `ultima_vez`, `veces` ni `escuchado`. **Caso malo:** agregar `ultimaVez` a `ListaMusica` falla la prueba | `sin_historial_test.dart` |
| CA-M-10 | **SOS:** desde la pantalla SOS el botón sugiere la actividad `descansar` y abre; **no escribe** nada (ni registro, ni bloque, ni cola, ni bitácora) y no deja rastro de que se tocó; sin lista de esa actividad, **no** se ofrece otra. **Caso malo:** guardar «música desde SOS» en cualquier almacén falla la prueba | `sos_musica_test.dart` |

### 9.2 Servidor (M2)

| # | Criterio | Cómo se comprueba |
|---|---|---|
| CA-M-11 | **Check de actividad:** admite exactamente las diez; las filas anteriores (`bicicleta`, `fuerza`, `regenerativo`, `traslado`, `devocional`) siguen válidas; un valor nuevo fuera de la lista da 23514; la restricción de los 27 anfitriones y la de `https` **siguen** | `supabase/tests/NNN_hab_musica_actividades.sql` |
| CA-M-12 | **RLS sin cambios:** el dueño no lee lo de la pareja ni al revés; el coadministrador no lee lo del dueño; la cuenta maestra, el cuidador, Hogar y `anon` no leen ni escriben nada; una persona dada de baja pierde el acceso (re-ejecuta lo de la prueba 135) | `135_hab_musica_listas.sql` ampliada |
| CA-M-13 | **Sin historial, cuenta ni token en el servidor:** `hab_musica_listas` no tiene columnas con `ultima`, `veces`, `escuchad`, `cuenta`, `usuario`, `token`, `sesion`, `reproduc` ni similares (consulta al catálogo); no existe ninguna otra tabla `hab_musica_*`. **Caso malo:** agregar una columna `token` falla | `supabase/tests/NNN_hab_musica_sin_historial.sql` |
| CA-M-14 | **Borrado:** `hab_borrar_mis_datos('todo')` sigue borrando las listas; `bicicleta` y `entrenamiento` **no** las tocan (como hoy); con PM-08, `musica` borra solo las listas (no sobres, no modos, no `epoca_nube`); la baja a 90 días las incluye. **Caso malo:** `musica` no borra `hab_bici_*` | `supabase/tests/NNN_hab_musica_borrado.sql` (y la 132 intacta) |

### 9.3 App y plataforma (M3, M5 y M5b)

| # | Criterio | Cómo se comprueba |
|---|---|---|
| CA-M-15 | **Pantallas:** M1 a M4 muestran listas por actividad, agregar con validación del enlace (el mensaje de «solo listas de música»), quitar con *Deshacer*, estado vacío («Aún no tienes música para…»), sin conexión (lee lo local) y error; **sin red**, agregar y quitar se encolan con `habitos.musica_lista*` y suben con el mismo id al volver la señal | pruebas de widget y de cola |
| CA-M-16 | **Sin paquetes ni permisos nuevos:** el `pubspec.yaml` al cerrar M7 no agrega ninguna dependencia respecto a la de antes de M1, y el manifiesto no agrega ningún permiso (ni `BLUETOOTH*`, ni `BIND_NOTIFICATION_LISTENER_SERVICE`, ni `FOREGROUND_SERVICE*`, ni `READ_MEDIA_*`) ni ningún filtro de «compartir». **Caso malo:** agregar `audio_session` o `spotify_sdk` falla | `sin_paquetes_musica_test.dart` + revisión de calidad |
| CA-M-17 | **Un toque y nada solo:** el botón abre con `abrirHttps`; ningún temporizador, aviso, orden de voz, sugerencia ni arranque abre un enlace; un esquema distinto de `https` se rechaza **antes** de llamar al sistema; si falla, dice «No se pudo abrir» y no lanza. **Caso malo:** `abrirHttps('javascript:…')` no llama al sistema | `abrir_musica_test.dart` |
| CA-M-18 | **Desde cada módulo, en pocos toques:** bici Planear, gimnasio (E4 y E5), menú del día y platillo (Alimentación), lector, oración y devocional, y los bloques de trabajo y traslado ofrecen el botón con su actividad; con lista sugerida son **1 toque** (2 si se elige otra); sin lista, «Agregar música para…» lleva a M2 con la actividad preseleccionada. **Caso malo:** durante la lección de inglés en audio, el bloque de traslado **no** ofrece música | `boton_musica_modulos_test.dart` (pasos) |
| CA-M-19 | **El contexto no se pierde:** al abrir la app de música y volver, la pantalla de origen sigue donde estaba; el cronómetro de la bici y el descanso del gimnasio siguen contando (instantes). **Manual:** que Android conserve la pantalla y que la música siga sonando al volver | **Solo en el A52** |
| CA-M-20 | **Roles y equipos:** dueño, coadministrador y familiar ven Música; cuidador, Hogar y la cuenta maestra no; **la tablet pública no muestra Música ni el botón, ni con nombre y PIN**; la tablet personal se comporta como el teléfono; la laptop muestra M1 a M4. **Caso malo:** un cuidador que abre `/habitos/musica` es redirigido | `musica_por_rol_test.dart` (plataforma) |
| CA-M-21 | **Ajustes de la bici:** la tarjeta «Mis listas de música» **se retira por completo** (decisión del 11/dic/2026; antes solo apuntaba a Música); las listas ya creadas siguen; el borrado de la bici **sigue sin tocarlas** | `boton_musica_modulos_test.dart` (grupo «Bicicleta · Ajustes») y `pantallas_bicicleta_test.dart`; **actualizado el 11/dic/2026**, ver la nota al final |
| CA-M-22 | **Preferencia local:** apagar el botón en un módulo lo oculta **solo en ese equipo**; no sube a ningún lado | `preferencia_boton_test.dart` |

### 9.4 Asistente, privacidad y calidad (M6 y M7)

| # | Criterio | Cómo se comprueba |
|---|---|---|
| CA-M-23 | **Sin IA y filtro de D3:** ningún archivo de `musica` importa el cliente del asistente ni llama a `gravity-asistente`; un cliente HTTP falso no registra ninguna petición en una sesión completa de V1; el filtro del asistente rechaza las claves de 7.3 | `sin_ia_musica_test.dart` + prueba de la función del asistente |
| CA-M-24 | **Orden de GRAVITY:** `habitos.abrir_musica` es `soloLocal`, **navega** a M1 (con o sin `?actividad=`) y **no abre ningún enlace ni devuelve nombres ni enlaces de listas**; «abre música» y «música para cocinar» la activan | prueba del registro de herramientas |
| CA-M-25 | **Sin bocinas:** ningún archivo de `musica` importa `puente_casa.dart`; no existe `UsoVoz.bocinas` por esta causa; ningún texto de Música llega al filtro de las bocinas | prueba de código fuente |
| CA-M-26 | **Accesibilidad (10):** letra al 200 % en 360 dp y desde 900 dp sin desbordes; botones de 48 dp o más (64 dp en bici y gimnasio); cada fila anuncia nombre, servicio, actividad y botón; nada depende solo del color; reducir movimiento sin animaciones propias | `accesibilidad_musica_test.dart`; manual |
| CA-M-27 | **(V1.1, solo si se aprueba)** Un texto compartido que no es un enlace de un servicio permitido **no se guarda** y dice «Eso no parece una lista de música»; el enlace entra **limpio** (4.6); la app **no tiene** ningún otro filtro de intención. **Caso malo:** compartir `https://strava.example.test/x` no crea ninguna lista | `enlace_compartido_test.dart`; manual |

---

## 10. Pruebas: qué se automatiza y qué solo se prueba en el dispositivo

**Automatizable (V1):** CA-M-01 a 10 (dominio puro, con tablas de ejemplos); CA-M-11 a 14 (pruebas SQL, `supabase/tests/correr.sh`); CA-M-15 a 18, 20 a 25 (widgets y casos de uso con **abridor, cliente HTTP, almacén local y cola falsos**).

**Solo en dispositivo** (las hace el dueño o calidad y se anotan en `docs/revisiones/`):

| Qué | Dónde | Por qué no se automatiza |
|---|---|---|
| Que el enlace **abra la app de música correcta** (Spotify, Amazon Music, YouTube Music…) y que, si no está instalada, abra el navegador o diga «No se pudo abrir» | A52 | Depende de qué apps tiene el teléfono y de cómo maneja los enlaces |
| **Al volver a GRAVITY** la pantalla de origen sigue igual, y **la música sigue sonando**; el cronómetro y el descanso siguen contando | A52 | Es del sistema |
| Los **controles de medios de Android** (cortina, audífonos) pausan y saltan la lista abierta | A52 | Los pone la app de música |
| **Tablet pública**: nada de Música aunque se entre con nombre y PIN; **tablet personal** como el teléfono | Tablet | Depende del dispositivo |
| **Laptop**: «Abrir» llama a la app o al navegador | Windows | Depende del equipo |
| **Voz sobre música** (receta, descanso del gimnasio): anotar qué pasa hoy (R-M-7) | A52 | Del motor de voz |
| Legibilidad del botón en la bici y el gimnasio (al sol, con manos ocupadas) | A52 | No se mide con una prueba de contraste |

---

## 11. Riesgos

| # | Riesgo | Mitigación |
|---|---|---|
| R-M-1 | **Un enlace compartido trae un identificador de quien lo compartió** (parámetro de seguimiento) | Se limpian `si` y `utm_*` al guardar (4.6, CA-M-03); la lista es editable; **[no verificado]** que `si` identifique a alguien |
| R-M-2 | **El nombre de la lista revela algo personal** (una devoción, un hábito, una persona): el servidor no puede vigilar un texto libre de 60 caracteres y está en claro bajo RLS | Aviso al escribir el nombre (6.5); sin sugerencias de nombre con datos; la actividad `devocional` y el nombre no son de los dos tipos sensibles de D21; **el riesgo residual lo ve solo la persona** |
| R-M-3 | **Un enlace de una lista privada** (de quien tenga el enlace) queda en claro en Supabase | RLS «solo tú»; solo 27 anfitriones; riesgo aceptado como con las salidas de la bici (R-B-9). **Alternativa más estricta:** guardar las listas en el tipo local cifrado del dispositivo (como las rutas); pierde la laptop y la sincronía |
| R-M-4 | **No hay app de música instalada o el enlace abre el navegador** | «No se pudo abrir» + *Copiar el enlace*; nada se rompe (RM7) |
| R-M-5 | **El comportamiento de los enlaces en Android varía** (algunas apps los abren, otras el navegador) | Comprobación en el A52 (sección 10); se documenta en `docs/revisiones/` |
| R-M-6 | **La música tapa el tráfico o la voz** en la bici | La línea de escucha exterior de la bici aparece al abrir desde Planear; V2-a (3.3) la resolvería para la voz |
| R-M-7 | **La voz de GRAVITY y la música suenan a la vez** (receta en voz alta, descanso del gimnasio, lección de inglés) | **Hoy no hay manejo del foco de audio** (HM-14). Mitigación mínima de V1: no se ofrece música durante la lección de inglés en audio (CA-M-18); lo demás depende de V2-a |
| R-M-8 | **La tablet pública tiene iniciada una cuenta personal en la app de música** | GRAVITY no lo controla (3.8); Música **no se ofrece** en esa tablet (7.2); la cuenta de esa app es decisión del dueño |
| R-M-9 | **Los servicios cambian sus dominios** y un enlace válido deja de pasar | La lista de 27 se actualiza con otra migración y el mismo cambio en el dominio (`20261156…`, encabezado); un enlace viejo guardado sigue siendo una fila válida |
| R-M-10 | **El orden por actividad se vuelve confuso con muchas listas** | *Poner primero*; tope de 20 por actividad; la sugerida siempre es la primera |
| R-M-11 | **Duplicados por «usar también en…»** llegan a 100 | Mensaje sin culpa; alternativa `actividades` múltiples (pregunta 3) |
| R-M-12 | **Reescribir `hab_borrar_datos_de` y `hab_borrar_mis_datos` para el alcance `musica`** puede romper otro borrado | Pruebas 132 intactas + la nueva; si se veta PM-08, no se toca (5.2) |
| R-M-13 | **El botón en la tablet o en Alimentación se ve como una exigencia** | Es un botón, no un recordatorio; se puede apagar por módulo (M4, CA-M-22) |

---

## 12. Propuestas, pedidos y la decisión nueva

### 12.1 Propuestas de esta versión (y qué pasa si se vetan)

| # | Propuesta | Dónde | Si se veta |
|---|---|---|---|
| PM-01 | **Música vive dentro de Hábitos** (entrada, rutas y pantalla propias; hereda roles, RLS y tablets), no como `Modulo.musica` de primer nivel | 1.1, 6.1 | Un módulo de primer nivel obliga a la matriz de permisos, el router y el servidor (pregunta 1) |
| PM-02 | **Una sola migración: ampliar el check de `actividad` a diez ids**; sin tablas ni columnas nuevas; `devocional` conserva su id | 4.1, 5.2 | Sin la migración no caben cocinar, leer, trabajar ni descansar |
| PM-03 | **Sugerencia por contexto con una tabla fija**: la lista de menor `orden` de la actividad; sin lista no se cae en otra; sin hora, sin historial, sin IA | 4.3 | Una sugerencia por hora del día o por historial (exige guardar uso, PM-04) |
| PM-04 | **No se guarda historial, cuenta ni token**; se descarta `SesionMusica` del diseño | 5.3 | Un historial de uso (con su riesgo, R-M-2 y la regla de «no guardar conducta»), o un `ultima_vez` |
| PM-05 | **El servicio se deriva del enlace**; `app` se llena con `spotify`, `amazon_music` u `otra`; sin «app preferida» | 4.5 | Ampliar el check de `app` con seis valores más |
| PM-06 | **Un contrato neutral** `app/lib/nucleo/musica/` y un componente compartido, para que Alimentación, el lector y los demás no importen de Hábitos ni de «bici» | 6.3 | Cada módulo duplica su botón |
| PM-07 | **Limpiar al guardar** los parámetros `si` y `utm_*` del enlace | 4.6 | Guardar el enlace tal como se pega |
| PM-08 | **Alcance de borrado `musica`** en *Mis datos* (opcional) | 5.2 | Solo «Quitar» por lista y `todo` |
| PM-09 | **La tablet pública no muestra Música, ni con nombre y PIN**; la personal es como el teléfono | 7.2 | Mostrarla con PIN, como el gimnasio (contradice la regla del dueño de esta tarea) |
| PM-10 | **Orden de GRAVITY** `habitos.abrir_musica` solo **navega**; abrir el enlace lo hace siempre un toque | 6.2, M6 | Que la voz abra la lista (contradice RM4) |
| PM-11 | **Personalizadas = `otra`**, sin nombre de actividad propio | 4.1 | Una columna de nombre de actividad |
| PM-12 | **«Usar también en…» copia filas**; una lista tiene una actividad | 4.1, 4.4 | Columna `actividades` (pregunta 3) |

**Decisión nueva para `DECISIONES.md` (propuesta D-M).** *«Música: módulo propio dentro de Hábitos; primera versión sin paquetes ni permisos nuevos (listas por actividad como enlaces a servicios de música permitidos, abiertas con un toque desde cualquier módulo, con sugerencia fija por contexto); nunca se guarda historial de escucha, cuenta del servicio ni tokens; nada va a la IA ni a las bocinas, y la tablet pública no muestra listas personales; foco de audio, controles y «ahora suena», Spotify, Bluetooth, recibir enlaces compartidos y la lista de la casa quedan como decisiones del dueño, una por una; la música por las bocinas depende de D6.»* Cuando el dueño la apruebe, la registra el arquitecto.

### 12.2 Pedidos a otras áreas

| Área | Pedido | Sección |
|---|---|---|
| **backend** (M2) | Migración con el check de diez actividades y, si no se veta PM-08, el alcance `musica` en `hab_borrar_datos_de` y `hab_borrar_mis_datos`; **no** crear columnas ni tablas de historial, cuenta ni token; pruebas SQL de CA-M-11 a 14; entrada en `supabase/README.md`; número de migración y de prueba (los asigna el arquitecto) | 5.2, 9.2 |
| **plataforma** (M3) | Contrato neutral `app/lib/nucleo/musica/` (interfaz «lista sugerida por actividad» y «abrir»; implementación nula que oculta el botón); mover o generalizar `enlaces_externos.dart` y `proveedores_bicicleta.dart` (nombre neutral, mismo comportamiento); validadores de la cola con las diez actividades (`validacion_bici.dart`); `acceso_musica.dart` (no en la tablet pública) y rutas `musica`; alcance `musica` en `mis_datos.dart`; preferencia local de mostrar el botón. **Si el dueño aprueba V1.1:** filtro de intención y canal nativo (M8) | 3.1, 6.3, 7.2 |
| **diseno** (M4) | Botón compartido «Música» (cuatro estados, 64 dp en movimiento), hoja M3, fila de lista, estados vacío, cargando, sin conexión y error; maquetas M1 a M5 | 6 |
| **asistente** (M6) | `habitos.abrir_musica` (`soloLocal`, solo navegación), órdenes *«abre música»* y *«música para cocinar»*, filtro de D3 de 7.3, y `api/openapi.yaml` con las diez actividades (hoy dice cinco, HM-16) | 7.3 |
| **alimentacion** (M5b) | El botón en el menú del día y el platillo con el contrato neutral. **Aviso:** no hay hoy una pantalla de receta paso a paso (HM-11) | 4.3 |
| **calidad** (M7) | Revisión de cierre (sección 9.4 y 10) | 9, 10 |
| **casa** | Nada en la V1. Si el dueño aprueba una lista de la casa (3.8) o decide algo de música por las bocinas (D6), se especifican aparte con este documento como límite | 3.7, 3.8 |
| **arquitecto** | Registrar **D-M**; quitar `SesionMusica` de `diseno-app-habitos.md:1464` y actualizar `:1430-1439` con «V1 = etapa 1»; confirmar el nombre de este archivo (C-M9); asignar migración y prueba SQL; una fila en `docs/ROADMAP.md` 11.4 | 1.6, 12.1 |

---

## 13. Preguntas para el dueño

Solo las que de verdad cambian el diseño (ocho). Cada una trae mi recomendación. **Si no respondes, vale lo que dice el documento.** Las 1 a 3 conviene contestarlas antes de M5; las demás no bloquean.

| # | Pregunta | Por qué cambia el diseño | Recomendación |
|---|---|---|---|
| 1 | **¿Música es una sección dentro de Hábitos o un módulo de primer nivel** (como Finanzas o Alimentación, con su propio permiso por rol)? | Dentro de Hábitos hereda roles, RLS, tablets y el prefijo `hab_` sin tocar nada; de primer nivel obliga a cambiar la matriz de permisos, el router y el servidor, y a decidir qué pasa con la cuidadora y la cuenta maestra | **Dentro de Hábitos** (PM-01), con su propia entrada y pantalla. La palabra «módulo propio» se cumple en la app (entrada, rutas, pantallas); no hace falta un permiso aparte porque la música es personal |
| 2 | **¿Las diez actividades son las tuyas?** Bicicleta, gimnasio fuerza, gimnasio regenerativo, traslado, cocinar, leer, orar o devocional, trabajar, descansar y «otras». ¿Falta o sobra alguna? ¿**«Leer»** es la lectura de la Biblia o también libros? | Cambia el check del servidor (PM-02) y el mapa de contextos (4.3) | **Las diez de 4.1.** «Leer» sugiere desde el Lector (Biblia) y también se abre a mano para cualquier lectura. «Descansar» sirve para la calma del antojo (SOS) y para dormir. Las demás van en «Otras» |
| 3 | **¿Una lista para varias actividades?** Por ejemplo, «Tranquila» para cocinar y leer | Copiar filas no cambia el servidor; una columna `actividades` evita copias pero cambia el servidor, la cola y la base local | **Copiar** («Usar también en…», PM-12): cuesta una fila de 100 y ninguna migración extra. La columna solo si ves que copias mucho |
| 4 | **¿Quieres compartir listas con tu pareja?** (ella usa Amazon Music) | Hábitos es personal (D21, regla 109 de la Fase 3); compartir exige consentimiento y un mecanismo como el del modo pareja | **No en la V1.** Cada quien tiene las suyas; si quieren la misma, se pasan el enlace por un mensaje fuera de GRAVITY |
| 5 | **¿Quieres una lista de la casa** para la tablet de Cocina (sin cuentas personales)? | Pide una tabla propia de Casa (3.8); la tablet pública hoy no muestra nada de Música (7.2). Y con qué cuenta esté iniciada la app de música en esa tablet no lo controla GRAVITY | **No por ahora.** Si la quieres, que la tablet pública tenga una cuenta propia de la casa o ninguna, y se especifica aparte con `casa` |
| 6 | **¿Autorizas recibir un enlace compartido desde la app de música** (Compartir › GRAVITY)? | Sin paquete y sin permiso, pero agrega un filtro de «compartir» al manifiesto y un canal nativo (3.2) | **Sí, después de usar la V1 unas semanas** (V1.1). Solo acepta enlaces de los 27 servicios |
| 7 | **Bocinas de la casa (D6):** ¿algún día quieres que GRAVITY pida música a las bocinas? | Es una decisión dentro de D6 (propuesta) y del puente de casa; hoy GRAVITY **no** envía música a ningún lado (3.7) | **No decidir ahora.** Mientras tanto puedes oír música en las bocinas con el botón de transmitir de tu app de música, fuera de GRAVITY. Si algún día se hace: solo con una lista de la casa, nunca con las personales |
| 8 | **Versiones con paquetes o permisos** (foco de audio para que la música baje cuando GRAVITY habla, controles y «ahora suena», Spotify, Bluetooth): ¿cuándo quieres volver a hablar de ellas? | Cada una necesita aprobación de un paquete o permiso (3.3 a 3.6); dos de ellas (V2-b y V2-c) no las recomiendo | **Primero usa la V1 dos o tres semanas.** Si hay que escoger una, la única útil es **que la música baje cuando GRAVITY habla** (V2-a), que además sirve a la bici, al gimnasio y a la cocina, y se decide con el motor de voz. **No** al acceso a notificaciones ni a Spotify, y Bluetooth **no hace falta** |

---

## 14. Historial de versiones

Este archivo contiene **solo el módulo de música** de la Fase 8; la bicicleta está en `fase-8-habitos-bicicleta.md`, el gimnasio en `fase-8-habitos-gimnasio.md`, la voz en `fase-8-motor-de-voz.md`; el sueño y la IA opcional se especificarán aparte.

| Versión | Fecha | Cambio |
|---|---|---|
| **0.1** | 8/dic/2026 | Primera versión (agente `habitos`). Cumple la decisión del dueño del 25/nov/2026 (la música como módulo propio: cocinar, leer, bici, gimnasio, orar y quizá trabajar). Verificado contra `20261153`, `20261155` y `20261156`, `enlaces.dart`, el código de bicicleta y gimnasio, `pubspec.yaml`, el manifiesto, la tablet, las especificaciones de bicicleta, gimnasio y motor de voz, el diseño v1.18 y `DECISIONES.md` (16 hallazgos HM-01 a HM-16 y 10 conflictos C-M1 a C-M10). 12 propuestas PM-01 a PM-12, 27 criterios CA-M y 8 preguntas al dueño. **No se consultó pub.dev ni documentación de terceros hoy**: lo de paquetes (V2) cita las especificaciones anteriores con su fecha |


## Decisiones del dueño del 8/dic/2026

1. **Dentro de Hábitos** (con su entrada y pantalla), no módulo de primer nivel.
2. **Una lista para varias actividades «como una playlist de Spotify»:** una sola fila que puede servir a varias actividades (el arquitecto lo lee como la opción de la columna, no copiar filas: una columna `actividades` con varios ids en `hab_musica_listas`, con su migración y su check; la actividad de menor orden sigue siendo la sugerida). **Lectura del arquitecto, por confirmar con una pregunta abierta si el diseño del agente de backend la contradice.**
3. **Las diez actividades son las del dueño y «leer» incluye libros.**
4. **Recibir un enlace compartido desde la app de música:** V1.1, más adelante (no se construye ahora; el dueño lo aprueba cuando llegue).

### Nota del 11/dic/2026 · la bicicleta ya no tiene tarjeta de listas (decisión del dueño)

Se cumple C-M1 hasta el final: Ajustes › Bicicleta **ya no tiene** la tarjeta «Mis listas de música», ni siquiera como acceso («Mis listas de música ▸» de M5). Las listas se crean, ordenan y quitan **solo** en Música; la bicicleta solo pone el botón «Música» (actividad `bicicleta`) en Planear. `ServicioBicicleta` ya no crea ni borra listas. Las listas existentes no se tocan, y «Borrar bicicleta» sigue sin borrarlas. En la tablet pública (sin Música) queda el enlace de solo lectura «Abrir mi lista» de Planear para una lista que ya existía. Detalle y pruebas en la nota de `fase-8-habitos-bicicleta.md`.
