# Revisión de calidad — Fase 8, bloque 8 (Hábitos · Bicicleta), cierre B7 de la V1

Revisor: agente `calidad` · Fecha: 7/dic/2026 · Árbol: `e3381fe` (rama `claude/zen-pasteur-b0jblz`), limpio al empezar.
Alcance: `docs/specs/fase-8-habitos-bicicleta.md` (secciones 4, 5, 6, 7, 8 fila B7, 9 criterios CA-B-01 a CA-B-34, 10, 11 y 15 a 18), el dominio `paquetes/habitos_dominio/lib/src/bici/`, las migraciones `20261153`, `20261154` y `20261155` y las pruebas SQL 128 a 137, `app/lib/nucleo/bici/`, `app/lib/nucleo/cola/contrato_bici.dart`, `app/lib/modulos/habitos/bicicleta/`, `app/lib/app/bicicleta/`, `app/lib/diseno/bici/`, el manifiesto de Android, y el filtro `supabase/functions/gravity-asistente/filtro_d3_privado.ts`. Lo de Papá y Cuidados quedó fuera, como pidió el dueño.
Método: leí el código y lo contrasté con la especificación; recalculé valores con un script aparte que no lee el dominio; busqué una cadena marcada por todo lo persistido y enviado; probé la base con una persona atacante; monté las nueve pantallas reales (no las maquetas) con letra al 200 %; y, donde encontré un defecto, escribí la prueba que lo demuestra. No toqué código de otros agentes.

## 1. Veredicto

**No se puede dar por cerrada la V1 de la bicicleta en lo técnico todavía, pero está cerca.** No hay hallazgos bloqueantes: ninguna ruta, coordenada, contacto ni domicilio sale del equipo por ninguna vía que probé; el servidor aísla bien a cada persona; no hay paquetes ni permisos nuevos; la IA en la nube no sabe que existe la bici; el dominio da las mismas cifras que recalculé a mano; las nueve pantallas reales cumplen la accesibilidad al 200 %; y «Mover C al martes» no rompe el plan del gimnasio en ninguna de sus cinco variantes. Quedan **1 hallazgo alto, 7 medios y 7 bajos** (sección 3), casi todos pequeños y locales.

Lo que más pesa:

1. **El objetivo «Bicicleta» rompe la racha global de Hábitos (B7-A1, alto).** Se crea como `meta` con frecuencia `total` en el área `salud`, y para el resto de Hábitos eso es «programado todos los días»: seis de cada siete días el área salud queda «no cumplida». Medido con los servicios reales: una racha de 23 días pasa a **0**. Contradice CA-B-11 («una semana sin salida no produce racha rota») y el tono sin culpa. El objetivo «Entrenamiento» del gimnasio hace lo mismo desde antes (B7-A2) y la revisión G6 no lo vio.
2. **Sin señal, «Salí» no deja la marca del bloque de la agenda (B7-M3) y una salida deshecha resucita al abrir Bicicleta (B7-M8).** La cola guarda lo principal, pero esos dos huecos dejan a Hábitos mostrando algo distinto de lo que la persona hizo.
3. **Dos pantallas enseñan datos de ubicación sin `FLAG_SECURE` (B7-M4)** y **un enlace de ruta se cuela como «lista de música» y sube a Supabase (B7-M5)**: ninguna es una fuga a la IA ni a otra persona, pero rompen la letra de la decisión D-B.
4. El aviso de la salida sin agenda ignora la hora que eligió la persona (B7-M7) y «Borrar mis datos › bicicleta» deja en el servidor el patrón de fechas del objetivo (B7-M6).

Además queda el trabajo **manual**: la revisión del texto de seguridad y de los intervalos de mantenimiento por una persona competente (CA-B-01, sección 5) y las mediciones en el Galaxy A52 y la tablet (sección 8). **Nada probado en aparato ni contra un Supabase real.**

## 2. Pruebas y mediciones corridas

| Comando o medición | Resultado |
|---|---|
| `bash supabase/tests/correr.sh` | **Todo pasa: 88 archivos, 5749 afirmaciones** (128 a 137 son de la bicicleta y las llaves por persona) |
| `node --experimental-strip-types --test supabase/functions/gravity-asistente/*_test.ts` | **58 pasan, 0 fallan** (incluye el filtro D3 privado) |
| `cd paquetes/habitos_dominio && dart test --exclude-tags hallazgo` | **490 pasan** (440 de base + 50 nuevas de esta revisión); con la etiqueta, 10 más **fallan a propósito** (B7-M5) |
| `cd app && flutter test --exclude-tags hallazgo` (suite completa, una sola vez) | **5158 pasan, 48 omitidas, 0 fallan** |
| Mis 7 archivos nuevos de la app, de nuevo al final | **39 pasan sin la etiqueta**; con la etiqueta `hallazgo`, **12 fallan a propósito** (A1, A2, M1, M3, M4 ×2, M7 ×2, M8 ×2, B1, B2) |
| `flutter analyze` de mis archivos | Sin avisos |
| Sonda SQL propia de atacante (`app/test/revision_calidad/correr_sonda_servidor.sh`) | **39 afirmaciones, todas pasan** (sección 6) |
| Recálculo independiente (`paquetes/habitos_dominio/test/bici/recalculo_bici.py`, Python, sin leer el dominio) | Coincide con el dominio en todo (sección 4) |
| Comparación contra `7beb8fa` de `pubspec.yaml`, `pubspec.lock` y el manifiesto | `pubspec.yaml` y `pubspec.lock`: **sin cambios**. Manifiesto: **solo** seis bloques `<intent>` dentro de `<queries>` (`https`, `tel` con `VIEW` y `DIAL`, `sms` con `VIEW` y `SENDTO`, `geo`); la lista de `uses-permission` es idéntica (INTERNET, USE_BIOMETRIC, POST_NOTIFICATIONS, RECEIVE_BOOT_COMPLETED, VIBRATE, CAMERA, RECORD_AUDIO); sin ubicación, `FOREGROUND_SERVICE*`, `WAKE_LOCK`, SMS, llamadas ni contactos; `allowBackup="false"` sigue |
| 693 textos escritos en el código de la bici (app, diseño, núcleo y dominio) | 0 raíces clínicas, de garantía o de culpa; 0 signos de exclamación |

**No se pudo comprobar:** nada en un aparato (A52, tablet); nada contra un Supabase real ni un PostgREST real (los servidores son simulados); TalkBack; la lectura al sol; el comportamiento real de `url_launcher` con `tel:` y `sms:`; los avisos con la app cerrada. La lista está en la sección 8.

## 3. Hallazgos

### Bloqueantes

Ninguno. La privacidad (D3, D6, D13, D21 y D-B), los permisos y el aislamiento entre personas se sostienen.

### Altos

#### B7-A1. El objetivo «Bicicleta» deja la racha global de Hábitos en cero

**Qué pasa.** `ServicioBicicleta._objetivoNuevo` (`servicio_bicicleta.dart:610-622`) y `guardarMeta` (`:1192-1222`) crean el objetivo con `tipo: meta`, `area: 'salud'` y `frecuencia: Frecuencia.total`. `ObjetivoHab.programadoEn` (`modelos.dart:49-59`) solo distingue `diasSemana`: para `total` devuelve `true` **todos los días**. `ServicioProgreso.constancia` y `cumplimientoPorArea` (`servicio_progreso.dart:34-45` y `:66-80`) recorren cada objetivo activo, sin excluir el de la bici, y `evaluarDiaGlobal` en modo `porArea` (por omisión) exige que **cada área** tenga algo cumplido ese día. La pantalla «Hoy» ya esconde este objetivo (`hoy.dart:86`, `habitos.dart:161`), pero la racha no. Con una salida por sábado, el área `salud` queda «no cumplida» los otros seis días y la gracia semanal (una) no alcanza.

**Efecto.** El dueño registra su primera salida y su racha global desaparece. Es lo opuesto a lo que dice 4.11 y CA-B-11 («una semana sin salida no produce racha rota»).

**Cómo reproducirlo.** `cd app && flutter test test/revision_calidad/b7_bici_objetivo_test.dart`: «B7-A1» falla con «la racha global pasó de 23 a 0».

**Hallazgo hermano (B7-A2).** El objetivo «Entrenamiento» del gimnasio (`nPorSemana`, área `salud`) hace lo mismo: cumplir 3 de 3 por semana también baja la racha de 23 a 0 (misma prueba, «B7-A2»). Ya estaba en producción antes de la bici; G6 no lo detectó porque su objetivo se prueba solo.

**Corrección propuesta (agente `habitos`).** Lo más corto y coherente con lo que ya hace «Hoy»: que `ServicioProgreso` (y `ServicioHabitos._racha`) excluya los objetivos de la bici y del entrenamiento, igual que `excluirObjetivoIds`, o más general: que un objetivo con `Frecuencia.total` o `nPorSemana` no cuente como «programado» en la racha **diaria** (su racha es semanal o mensual). Con la bici además habría que decidir qué se muestra en su lugar: el avance del mes (`avanceMensual`) que ya calcula el dominio.

### Medios

#### B7-M1. La barra del objetivo cuenta toda la vida y la tarjeta dice «esta semana»

`ServicioHabitos.avances` (`servicio_habitos.dart:223-226`) suma el `valor` de **todos** los registros `hecho` de un objetivo `total` contra la meta (3). Tras tres salidas en noviembre, el 7/dic la barra marca 100 % aunque en diciembre lleva 1 de 3, y la tarjeta de Objetivos (`objetivos.dart:68`) dice «100 % esta semana». Ya estaba anotado como «efecto conocido» en 18; la prueba lo mide. **Reproducir:** «B7-M1». **Corrección:** calcular el avance de la bici con `avanceMensual` del dominio y cambiar el texto de esa tarjeta («este mes»).

#### B7-M3. Sin señal, «Salí» no deja en la cola la marca del bloque de la agenda

`guardarSalida` toma el bloque con `_bloque(ag.bloques, 'salida')` (`servicio_bicicleta.dart:728`). Sin señal `_leerAgenda` devuelve cero bloques, `bloque` queda `null`, y `_registrarDia` (`:678-712`) solo escribe el registro del **bloque** si trae `bloqueId`. Resultado: en la cola quedan la salida, el objetivo y el registro del objetivo, pero **no** el registro del bloque; además la salida sube con `bloque_id = null`. Al volver la señal, la agenda de Hábitos sigue mostrando «Salida en bicicleta» pendiente, y una persona que ya marcó «Salí» lo ve sin hacer. El id del bloque es calculable (`idBloqueBici`, v5; lo recalculé aparte: `2fb0fc19-6ff6-5844-b559-9d2888e52547` para `uid-ana`).
**Reproducir:** `flutter test test/revision_calidad/b7_bici_sin_red_test.dart` → «B7-M3» falla. Las otras tres de ese archivo pasan: nada lanza sin red, el id v5 es estable entre dos equipos y objetivo y registro quedan en la cola.
**Corrección:** guardar en `CopiaLocalBici` el id del bloque cuando `ponerEnMiAgenda` lo crea (o usar el v5 si ese marcador existe) y encolar el registro del bloque también sin señal; el 23503 (si el bloque aún no llegó) ya se reintenta.

#### B7-M4. Dos pantallas enseñan ubicación sin `FLAG_SECURE` ni modo privado

La protección se decide por ruta: `DestinoBici.llevaUbicacion` (`acceso_bicicleta.dart:73`) es verdadero solo para `rutas` y `seguridad`, y `esPantallaSensible` (`pantalla_segura.dart:53`) solo las cubre a ellas. Pero **Planear (B2)** muestra el nombre de la ruta elegida (`planear.dart:423`) y la lista de rutas al elegir (`:172`), y **Ajustes (B9)** muestra y deja editar los enlaces de mapa y de clima (`ajustes.dart:183-184`), que son ubicación local y pueden llevar coordenadas. Ambas se pueden capturar, grabar y salen en la vista de «recientes».
**Reproducir:** `flutter test test/revision_calidad/b7_bici_privacidad_test.dart` → «B7-M4» ×2 (muestran la marca y `esPantallaSensible` da falso).
**Corrección:** marcar `planear` y `ajustes` como pantallas con ubicación (o, si el dueño prefiere dejar Planear capturable, no mostrar el nombre de la ruta y ocultar el enlace en B9 con el modo privado). Es una decisión de 7 de la especificación («rutas, contacto y resumen con mapa»): pido que el arquitecto la confirme.

#### B7-M5. Un enlace de ruta se cuela como «lista de música» y sube a Supabase

Una lista de música es un enlace `https` que el servidor guarda en claro (`hab_musica_listas.enlace`, solo exige `https://` y 10 a 300 caracteres). La app intenta evitar que un enlace de ruta llegue allí con `enlaceLlevaUbicacion` (`enlaces.dart:88-102`), pero esa función solo reconoce un par `lat,lon` con coma y tres decimales o más. Probé diez formatos reales y **ninguno** se rechaza: Google Maps con `!3d…!4d…`, OpenStreetMap con `#map=16/lat/lon`, `?lat=…&lon=…`, Strava, Komoot, Wikiloc, RideWithGPS, Garmin Connect, el enlace corto `maps.app.goo.gl` y un `.gpx`. El servidor tampoco puede impedirlo (la sonda confirma que acepta un enlace de Google Maps con coordenadas). La función del asistente en la nube ya conoce esa lista de anfitriones para limpiar el texto (`contexto.ts`); la bici no la usa.
**Reproducir:** `cd paquetes/habitos_dominio && dart test test/bici/revision_b7_test.dart` → 10 pruebas «B7-M5» fallan; la de control (lista de Spotify y el par `lat,lon`) pasa.
**Corrección:** que `ListaMusica.validar` rechace esos anfitriones y extensiones y los patrones `!3d…!4d…`, `/lat/lon` y `lat=…&lon=…` (con un mensaje que diga «pega aquí solo listas de música») y que la lista de anfitriones sea una sola para la app y el servidor.

#### B7-M6. «Borrar mis datos › bicicleta» deja en el servidor el patrón de fechas

`hab_borrar_datos_de(…, 'bicicleta')` (`20261155…sql`) borra las cuatro `hab_bici_*`, pero deja el objetivo «Bicicleta», sus registros por fecha (`hecho` u `omitido`/`imprevisto`, uno por sábado) y los dos bloques de la agenda. Esos registros son exactamente el «patrón de salidas» que R-B-9 reconoce como riesgo y que la persona acaba de pedir borrar. Lo cumple la letra de CA-B-20, no su espíritu. **Reproducir:** la sonda SQL («B7-9», que lo afirma a propósito: dos registros siguen después de borrar `bicicleta`; con `todo` sí se van).
**Corrección:** que la app, al borrar `bicicleta`, borre también el objetivo (cascada a registros y bloques ligados, `on delete cascade`) y el bloque «Preparar la bici» por sus ids v5; o que `hab_borrar_mis_datos('bicicleta')` reciba esos ids.

#### B7-M7. El aviso de la salida, sin agenda, ignora la hora que eligió la persona

Si la persona cambia la hora de salida antes de «Poner en mi agenda», la hora se guarda solo en `CopiaLocalBici` (`servicio_bicicleta.dart:970-979`) y **no** se reprograman los avisos. El respaldo de los avisos arma sus horas con `fila.aPerfil().reglas` (`recordatorios_bici.dart:117`), y el perfil del servidor no guarda la hora de salida, así que siempre usa las 8:00. Con salida a las 6:00 el aviso sale a las 7:15: **después** de la hora de salida.
**Reproducir:** `flutter test test/revision_calidad/b7_bici_avisos_test.dart` → «B7-M7» y «B7-M7b» fallan; las de control pasan (sábado 7:15, viernes 19:30, sin perfil no hay avisos).
**Corrección:** pasar `local.horaSalidaMin()` a `FuenteDeRecordatoriosBici` y llamar `_reprogramar()` en `cambiarHoraSalida` también cuando no hay bloque. Con la salida en la agenda no pasa (los bloques recuerdan a su propia hora).

#### B7-M8. Una salida o un mantenimiento deshechos sin señal reaparecen al abrir Bicicleta

`fusionarDelServidor` (`repositorio_bici.dart:604-634`) agrega lo que trae el servidor y no está en el equipo. Si la persona deshace una salida ya subida mientras no hay señal, el borrado queda en la cola, pero al abrir Bicicleta (`bajadaBiciProvider`) se baja el servidor —que aún la tiene— y la salida vuelve al equipo: suma sus kilómetros al odómetro y, cuando la cola borra por fin en el servidor, la copia local ya no se va. Lo mismo con mantenimientos y bicicletas.
**Reproducir:** `flutter test test/revision_calidad/b7_bici_bajada_test.dart` → «B7-M8» y «B7-M8b» fallan; «último cambio gana» y la de control pasan.
**Corrección:** que la fusión omita los ids con un borrado pendiente en la cola (`habitos.bici_*_borrar`) o que procese la cola antes de bajar.

### Bajos

- **B7-B1. La copia local sobrevive a «Borrar mis datos».** `habitos.copia.<persona>` conserva `bici_crono`, `bici_marcas`, `bici_clima`, `bici_revision`, `bici_hora_min` y `bici_emergencias` tras borrar `todo` (`copia_local_bici.dart`, `mis_datos.dart:311-330`). No es ubicación, pero es del dueño y tiene fecha. Prueba «B7-B1». **Corrección:** `CopiaLocalBici.borrarBici()` dentro de `alBorrarBicicleta`.
- **B7-B2. `aMapaServidor()` devuelve una función.** En `repositorio_bici.dart:83` y `:147` los nombres `duracionPrevistaMin` y `odometroM` se resuelven al **método del dominio** del mismo nombre, no al campo (en `aPerfil` y `aRegistro` ya se arregló con `this.`). Hoy nadie lo usa en producción (solo pruebas), pero cualquier exportación futura subiría una función en lugar de un entero. Prueba «B7-B2». **Corrección:** `this.odometroM` y `this.duracionPrevistaMin`.
- **B7-B3. La lista de claves del filtro D3 es solo en español y corta.** `esClaveDeLaBici` rechaza `ruta`, `lat`, `telefono`, `salida`…, pero no `km`, `kms`, `kilometros`, `recorrido`, `trazado`, `mapa`, `gpx`, `tel`, `celular`, `movil`, ni sus equivalentes `route`, `latitude`, `longitude`, `phone`, `contact`, `address` (lo comprobé con un script aparte). `redactar` limpia el par decimal con punto, `geo:`, grados, y los enlaces de mapas, pero no coordenadas con coma decimal, ni teléfonos, ni direcciones escritas. La app nunca manda esas claves (guardia de la app) y lo que la persona escribe en la conversación no se filtra más allá de lo que documenta el README; es solo la segunda puerta. **Corrección:** agregar las claves y probar con `asistente_test.ts`.
- **B7-B4. Cinco campos de texto libre llegan al servidor en claro.** `hab_bici_bicicletas.nombre` (40), `hab_bici_mantenimientos.nota` (120), los puntos propios de la preparación (60 × 10), `hab_musica_listas.nombre` (60) y el `id` de un punto del catálogo (cualquier ficha de hasta 40 letras). La sonda confirma que el servidor acepta «Taller de Don Beto en Calle Reforma 123». La pantalla lo desaconseja pero no lo impide. Es el riesgo R-7 de la especificación, aceptado; lo dejo anotado con prueba.
- **B7-B5. «Al día» en una tarea de seguridad.** Frenos y llantas muestran «Al día» (o «Toca») con un intervalo sin fuente (300 km o 8 semanas); la lista previa a la salida ya incluye «Probé los frenos». Ver sección 5.
- **B7-B6. «Pasar mi revisión a más tarde» solo vive en la copia local.** No escribe el estado `pospuesto` que dice 4.7 ni mueve el aviso de las 14:15 (que 4.7 manda dejar «como siempre»). Es conforme a la letra, pero la persona recibe «Revisión semanal» a las 14:15 justo después de pasarla a las 15:30.
- **B7-B7. CA-B-10 sin consumidor.** `ultimaSesionDePiernas` está probada en el dominio y ningún caso de uso de la app la llama (no hay hoy una regla de cansancio acumulado que aplicarle). Solo la pregunta «¿Cómo amaneciste?» está conectada.

## 4. Corrección del dominio (recalculada a mano)

Script independiente (`paquetes/habitos_dominio/test/bici/recalculo_bici.py`, Python, solo con las fórmulas de la especificación) contra el dominio; coinciden todas las cifras. Las pruebas están en `paquetes/habitos_dominio/test/bici/revision_b7_test.dart`; las de la semana real, en `app/test/revision_calidad/b7_bici_gimnasio_integracion_test.dart`.

| Valor | Especificación | Mi cálculo | Dominio |
|---|---|---|---|
| C jueves 19:15 → ruta sábado 8:00 | 36 h 45 min, avisa | 2205 min, faltan 615 | igual |
| Semana por omisión: C martes 19:15 → ruta | 84 h 45 min, cumple | 5085 min | igual (también en el plan real del gimnasio: 5085 min, sin avisos) |
| C viernes 19:15 → ruta | 12 h 45 min, avisa | 765 min, faltan 2055 | igual |
| C viernes 20:00 / miércoles 19:15 / jueves 9:00 | 12 h / 60 h 45 min / 47 h 0 min | 720 / 3645 / 2820 min | avisa / cumple / cumple |
| Ruta → C martes siguiente | 83 h 15 min | 4995 min | cumple |
| Revisión 14:30: salida de 4 h / 5 h / 5 h 30 min | cabe (sobran 60) / cabe justo / no cabe (faltan 30) | regreso 12:00, 13:00, 13:30; listo 13:30, 14:30, 15:00 | igual; duración máxima que cabe 300 min; sin mover la revisión |
| Ofrecer «pasar la revisión» | después de las 13:15 | 795 min | a las 13:15 en punto no; 13:16 sí |
| Odómetro: 350 + 62 + 58 | 470 km | 470 | igual |
| Lectura 480 km el 12/dic + salida 60 km | 540 km | 540 | igual; omitidas, sin bici, sin distancia, otra bici, la del mismo día de la lectura y las anteriores no suman |
| Duración prevista, promedio de 4 a 15 min (mitad arriba) | — | 235-250-260-245 → 255; 200-210-230-240 → 225 | igual |
| Progresión, promedio previo 240 min, tope 20 % | estricto | 288 no; 289 sí; 276 no; 300 sí (+25) | igual |
| Mantenimiento, en el límite exacto | toca con el intervalo | lubricar 150 km o 28 días; limpiar 400 km o 84; frenos 300 km o 56; general 2000 km o 182 | igual (con un km o un día menos, «al día») |
| Meta mensual: 3 hechas + 1 parcial + 1 omitida | 4 | 4 | igual |
| Preparación del viernes: C 19:15-20:00 / sin hueco / hueco de 14 min | 20:00 / sábado 7:15 / sábado | — | igual |
| Hora de dormir 0:30 | no rompe el límite | — | igual (usa `dormirNormalizadoMin`) |

`moverCAlMartes` de extremo a extremo (cinco variantes del plan: C jueves con 5, 4 y 3 días y C viernes con 5 y 3): antes avisa; después C queda el martes, lo que había el martes ocupa el día de C, el resto del plan no cambia, sigue habiendo una sola C y tres sesiones de fuerza, el gimnasio genera sesión cada día, **ningún par de sesiones viola las 48 h** (A lunes y B miércoles a 19:15 quedan a 48 h exactas) y el aviso de la bici desaparece. Repetirlo no hace nada. **Sin defecto.**

Los ids v5 también los recalculé aparte (`salida|uid-ana|2026-11-28|1` → `744df6c4-d5f7-56d5-b04a-f14630ccebf5`, el mantenimiento, el bloque y el objetivo): coinciden con la app.

**La forma de `preparacion`.** El dominio devuelve `{catalogo, propios}` y el servidor exige lista. **No hay ningún camino que suba el mapa crudo:** la única función que escribe el perfil es `RepositorioBici.guardarPerfil`, que convierte con `preparacionAFilaServidor`; además `validarFilaBici` exige lista y falla antes de encolar, y la sonda confirma que el servidor rechaza un mapa con `23514`. Corrección pendiente de fondo (que `aJson()` devuelva ya la lista) sigue siendo recomendable.

## 5. Contenido (todo `borrador`, redactado por una IA)

Revisé los 693 textos escritos en el código de la bici y los 7 textos de seguridad, el catálogo de preparación (18 puntos) y el de mantenimiento (4 tareas). **Sin hallazgos** de diagnóstico, tratamiento, medicamento, dosis ni nombre de enfermedad o lesión (prueba por raíces, no por palabras enteras); ninguna cifra de agua, comida ni calorías; ningún signo de exclamación; ningún texto culpa («Hoy no salió la ruta. Cuando quieras, la retomamos.»); «si te sientes mal» no nombra síntomas y manda a emergencias o a un médico; el texto de la hora de regreso dice con palabras que **nadie vigila** la salida; el número de emergencias es un valor editable con 911 por omisión y la pantalla dice «confírmalo para tu país» (ningún texto lo fija). Todo el contenido de seguridad y de mantenimiento sigue marcado `borrador`, con origen «Propuesta sin fuente», y la pantalla dice «Contenido en revisión» y «Confirma los intervalos con el manual de tu bici o con tu taller».

**Que lo revise un profesional (CA-B-01; no son diagnósticos, solo lo que me llamó la atención y por qué):**

1. **Lluvia (`climaLluvia`):** «Considera dejarlo para otro día o **salir en calle por un rato corto**.» Con lluvia el piso resbala y se ve menos (lo dice el mismo texto); sugerir salir en calle puede leerse como una luz verde. Que lo revise una persona de seguridad vial; mi sugerencia es quitar esa mitad.
2. **«Si te sientes bien, adelante» (`progresionNota`):** la nota compara números y termina invitando a seguir. Que un profesional del ejercicio diga si prefiere «tú decides».
3. **Intervalos de mantenimiento** (lubricar 150 km o 4 semanas; limpiar transmisión 400 km o 12; frenos y llantas 300 km o 8; revisión general 2000 km o 26): son plausibles según la práctica habitual y están bien marcados como punto de partida, pero **que los revise un mecánico**. El de **frenos y llantas** es de seguridad: un «Al día» cada 300 km o 8 semanas puede dar tranquilidad que el estado real de los frenos no respalda; además faltan criterios de desgaste (por ejemplo, cuándo cambiar pastillas o llantas).
4. **Lista de preparación:** «Llantas en buen estado» (con id `presion_llantas`) es vago, y «Audífonos en escucha exterior o a volumen bajo» da por buena una práctica que muchas guías de seguridad vial desaconsejan en calle. Que lo revise una persona de seguridad vial.
5. **«Lleva agua y algo fácil de comer, y bebe con regularidad desde el inicio»:** sin cifras, correcto; que un profesional confirme que el imperativo no sustituye su consejo para quien tiene condiciones propias.
6. **Mensajes suaves de bienestar** («Un domingo tranquilo ayuda a recuperar», «Buen día para salir»): hedged («ayuda a»), pero «Buen día para salir» se muestra solo con la casilla «Despejado» que marca la persona, sin ningún dato real del clima; que se lea como una frase de cortesía y no como una recomendación.
7. **Teléfono de emergencias:** 911 es correcto para México, pero la especificación lo marca `[confirmar]`; el dueño debe confirmarlo.

## 6. Privacidad, servidor y plataforma: lo verificado

**Privacidad (D3, D6, D13, D21, D-B).**
- **Prueba de punta a punta nueva** (`b7_bici_privacidad_test.dart`): una cadena marcada por cada dato (nombre, enlace con coordenadas, nota y vínculo de la ruta; nombre, teléfono y plantilla del contacto; enlaces de mapa y de clima) entra por el servicio real, con el registro del día y el objetivo pasando por la cola (sin señal), y se busca en **la base local completa, la cola, el almacén seguro, todas las peticiones y filas del servidor simulado, los avisos locales y los registros de `debugPrint`**. Resultado: **0 apariciones**; ninguna clave habla de rutas. Lo único que sale al sistema son los dos enlaces `tel:` y `sms:` con un toque, y ninguno lleva el enlace de la ruta.
- `ubicacion_local` es un tipo **solo local** de una lista (`TipoSensible.soloLocal`): sin modo, sin nube, sin subida diferida (`enNube` lo excluye), cifrado con la llave local, solo en teléfono y tablet personal (`equipoAdmiteUbicacion`), y fuera del respaldo de Android (`allowBackup="false"`). La guarda del enviador rechaza cualquier carga con un sobre solo local. «Borrar mis datos › bicicleta» lo borra y deja la música; `todo` borra todo (probado con la cola y el almacén reales).
- La IA en la nube no menciona la bici (`catalogo.json` y la función), `habitos.abrir_bicicleta` es `soloLocal` y solo navega, y `habitos.resumen_hoy` lleva solo un conteo. El filtro `filtro_d3_privado.ts` está conectado: `responder` lo llama antes de todo (`asistente.ts:83`); rechaza claves a cualquier profundidad, con mayúsculas, plurales y sufijos (ver B7-B3 para lo que le falta).
- Sin `print`; los dos `debugPrint` de la bici escriben solo el tipo del error.

**Servidor (RLS), con ojos de atacante** (`b7_sonda_servidor.sql`, 39 afirmaciones). Alex (pareja) con el **mismo id** que Ana crea **su** fila sin chocar ni revelar nada (el hallazgo G6-M1 está bien corregido); no puede modificar ni borrar por id lo ajeno, ni mandar `persona_id` (`42501`), ni apuntar a la bicicleta, al bloque ni al mantenimiento de otra persona (`23503`); el perfil no admite la bicicleta activa de otro. El jsonb rechaza clave extra, forma de mapa, once puntos propios y caracteres de control en `preparacion`, y claves extra, tareas fuera del catálogo, 0 km y arreglos en `intervalos` (`23514`). Un upsert más viejo no pisa lo nuevo; `on_conflict=id` da `42P10`. `hab_borrar_datos_de`, `hab_cuota_filas` y los validadores **no** son ejecutables por `authenticated` ni `anon`. Diana (cuidadora), Casa, Marta (cuenta maestra) y `anon` no leen ni escriben nada; Elena (otro hogar) solo ve lo suyo; la llave de servicio solo lee. El alcance `bicicleta` **no** borra la música y `todo` sí. Lo que el servidor no puede impedir (texto libre, enlaces de mapa) está en B7-M5 y B7-B4.

**Cola y sin señal.** La salida y el registro no lanzan sin red; los registros, el objetivo y la salida se encolan; el id v5 es estable entre equipos; un `42P10` o un `23505` pasan a «requiere atención» sin perder el dato (pruebas de G5/B3; la revisión no encontró una vía que los pierda). Lo que sí falla: B7-M3 y B7-M8.

**Roles y equipos.** Dueño, coadministrador y familiar abren las nueve pantallas; cuidadora, Casa y cuenta maestra no ven nada (`bici_por_rol_test`); la laptop no tiene rutas ni contacto (la pantalla dice «Tus rutas y tu contacto están solo en tu teléfono»); la tablet pública solo ve la entrada; la tablet personal usa su propio almacén con el PIN.

**Accesibilidad (CA-B-30).** Nueve pantallas reales × teléfono de 360 dp y laptop de 1000 dp × letra al 200 %, más Hoy y Preparación el viernes (22 pruebas), con una ventana de 800 y otra de 4200 dp para que el árbol de semántica traiga toda la pantalla: sin desbordes, objetivos táctiles de 48 dp (`androidTapTargetGuideline`), todo tocable con etiqueta y contraste de texto 4.5:1 (guías oficiales). **Pasan todas.** Falta la lectura al sol y TalkBack real.

**Sin paquetes ni permisos nuevos (CA-B-26):** confirmado contra `7beb8fa` (sección 2).

**Interacciones entre módulos.** El objetivo «Bicicleta» sí sale en Objetivos con barra acumulada (B7-M1) y rompe la racha (B7-A1); `hab_registros.motivo_omision` recibe `imprevisto` para clima y seguridad (permitido por la restricción) y `otro` para el resto, y el motivo real queda en `hab_bici_salidas.motivo`; el modo foco no muestra nota de progresión y no oculta los textos de seguridad (pruebas de G5/B5); la revisión pasada a más tarde nunca mueve la revisión sola (B7-B6); los avisos `hab_bici_prepara` (viernes 19:30) y `hab_bici_salida` (sábado 7:15) tienen títulos genéricos de 40 caracteres o menos, sin dígitos ni cuerpo, solo en teléfono y tablet personal, y no se duplican con los bloques (B7-M7 es el caso de la hora propia); la música compartida sobrevive al borrado de la bici (probado en el servidor y en la app).

## 7. Criterios de aceptación CA-B-01 a CA-B-34

Leyenda: **Sí** = cubierto por pruebas que pasan; **Sí (B7)** = además lo comprobé yo; **Parcial** = falta algo; **Manual** = solo en aparato o con una persona.

| CA | Estado | Evidencia o falta |
|---|---|---|
| B-01 | Sí (B7) / **Manual** | Prueba por raíces sobre 693 textos y el catálogo; falta la revisión por un profesional y un mecánico (sección 5) |
| B-02 | Sí (B7) | Bloques del sábado y de la preparación recalculados, incluido el conflicto y el hueco de 14 min |
| B-03 | Sí (B7) | Cuatro regresos recalculados; nunca mueve la revisión |
| B-04 | Sí (B7) | Cuatro intervalos más tres de contraste; ligera y por esfuerzo; `moverCAlMartes` de extremo a extremo (5 variantes) |
| B-05 | Sí (B7) | 470 y 540 km; omitidas y sin bici no suman |
| B-06 | Sí (B7) | Cuatro tareas en el límite exacto; sin registro no es «vencida» |
| B-07 | Sí (B7) | +20 % estricto (288 no, 289 sí); sin cuatro, sin nota; foco; 0 min |
| B-08 | Sí (B7) | Dominio y 693 textos de la app; la omisión no produce ruptura |
| B-09 | Sí | `clima_test`; el enlace de clima no se persiste (prueba de punta a punta) |
| B-10 | **Parcial** | `ultimaSesionDePiernas` probada pero sin consumidor en la app (B7-B7); «Cansado» propone ruta más corta y no bloquea |
| B-11 | **Parcial** | Sin racha semanal **propia**, pero el objetivo rompe la racha global (**B7-A1**) y su barra suma toda la vida (**B7-M1**) |
| B-12 | Sí | `modo_foco_bici_test`; textos de seguridad siguen |
| B-13 | Sí | `preparacion_test` |
| B-14 | **Parcial** | Esquemas permitidos y rechazados: Sí. Un enlace de ruta se cuela como música (**B7-M5**). «Un cliente HTTP falso no registra ninguna petición» se cubre con la guardia estática y con mi prueba de punta a punta (solo salen las de la cola) |
| B-15 | Sí | `hoy_bici_test`; la tablet pública sin ruta ni contacto |
| B-16 | Sí (B7) | SQL 128 y mi sonda: dueño, pareja, familiar, cuidadora, Casa, maestra, otro hogar y `anon` |
| B-17 | Sí | SQL 129 |
| B-18 | Sí | SQL 130; la salida no enlaza con ninguna ruta |
| B-19 | Sí | SQL 131 |
| B-20 | **Parcial** | SQL 132: borra las cuatro tablas y deja la música, pero deja el patrón de fechas (**B7-M6**) |
| B-21 | Sí | SQL 133 |
| B-22 | Sí (B7) | SQL 134 y mi sonda: el upsert más viejo no pisa |
| B-23 | Sí | SQL 135; la música compartida |
| B-24 | **Parcial** | Cola, id estable, 42P10 y 23505: Sí (B7). Faltan la marca del bloque sin señal (**B7-M3**) y la salida deshecha que resucita (**B7-M8**) |
| B-25 | **Parcial** | Prueba de punta a punta: 0 apariciones (B7). FLAG_SECURE en B6 y B8 sí; **B2 y B9 no** (**B7-M4**). FLAG_SECURE real: **Manual** |
| B-26 | Sí (B7) | Sin cambios en `pubspec`; solo `<queries>` |
| B-27 | Sí (B7) | 58 pruebas de la función; guardias de la app; el filtro está conectado (B7-B3 para lo que le falta) |
| B-28 | Sí | `bici_por_rol_test` |
| B-29 | Sí / **Manual** | Matriz de equipos probada; la tablet real es manual |
| B-30 | **Sí (B7)** / **Manual** | Nueve pantallas reales × dos anchos al 200 %; la lectura al sol es manual |
| B-31 | **Parcial** / **Manual** | Títulos discretos y de ≤ 40 caracteres: Sí. El respaldo de los avisos ignora la hora propia (**B7-M7**). Que lleguen con la app cerrada: **Manual** |
| B-32 | Sí | `ordenes_bicicleta_test`; el resumen solo lleva el conteo |
| B-33 | Sí / **Manual** | `contacto_test`; el manifiesto no declara `SEND_SMS`, `READ_CONTACTS` ni `CALL_PHONE`; `tel:` y `sms:` en el A52 son manuales |
| B-34 | Sí | Pocos toques: *Salí* 1, registrar 3, mantenimiento 2, llamar 1 (`pantallas_bicicleta_test`) |

Los criterios de la V2 (CA-B-40 en adelante) no aplican: no hay GPS, mapa, GPX ni Health Connect, y no los hay en el código ni en el manifiesto.

## 8. Lo que solo se prueba en aparato (A52, tablet): lista breve y accionable

1. **Avisos con la app cerrada.** Viernes 19:30 («Prepara tu bici para mañana») y sábado 7:15 («Hora de tu salida en bici»), con la app deslizada fuera de recientes, ahorro de batería, y tras reiniciar el teléfono. Probar dos veces: **sin** salida en la agenda (respaldo propio; con una hora de salida distinta de las 8:00, B7-M7) y **con** los bloques (título «Tu siguiente actividad empieza pronto»). Con el permiso de notificaciones negado, la app debe seguir funcionando.
2. **`tel:` y `sms:` en Android 11 o más.** *Llamar* abre el marcador con el número limpio; *Avisar mi hora de regreso* abre la aplicación de mensajes (Google Mensajes y Samsung Mensajes) con el texto **ya escrito**, incluido el acento y los dos puntos del texto, y **no envía nada**. Con un teléfono sin app de mensajes, dice «No se pudo abrir». Los enlaces `https` de música, clima y mapa abren la app correcta o el navegador.
3. **FLAG_SECURE.** B6 (Rutas) y B8 (Seguridad): captura negra o rechazada, grabación de pantalla y vista de «recientes» en blanco, y que **se libere** al salir. Comprobar también que **B2 (Planear) y B9 (Ajustes) sí se pueden capturar** hoy (B7-M4) y repetirlo cuando se corrija.
4. **Lector de pantalla (TalkBack) y Narrador.** «Casco, marcado» / «Casco, pendiente»; el cronómetro anuncia el tiempo al tocarlo; *Salí*, *Deshacer*, *Llamar* y los botones de esfuerzo con su etiqueta; el orden del foco en Hoy y en Planear; «Contenido en revisión» anunciado. Con la letra del sistema al 200 % y el tamaño de pantalla grande.
5. **Lectura al sol y con guantes.** Tarjeta de Hoy y cronómetro con el tema de alto contraste: números legibles, *Salí*, *Empezar* y *Terminar* con guantes sin tocar de más.
6. **Cronómetro con la pantalla apagada.** *Empezar*, apagar la pantalla 30 minutos, abrir: el tiempo cuenta por instantes (sobrevive a cerrar la app y a reiniciar); *Terminar* abre la hoja de registro.
7. **Modo avión: registrar y subir una sola vez.** Con el viernes ya puesto en la agenda: modo avión, sábado: *Salí* (y deshacer y volver a marcar), anotar una lectura, marcar un mantenimiento; volver la señal y comprobar en Supabase que **cada fila sube una sola vez**, que la salida lleva `bloque_id` (hoy no, B7-M3), que lo deshecho **no** reaparece (B7-M8) y que Hábitos no muestra la salida pendiente. Repetir con Wi-Fi sin internet.
8. **Tablet personal y pública.** Personal: pide el PIN pasados 10 minutos; rutas y contacto solo del equipo. Pública con nombre y PIN: solo la tarjeta de Hoy, sin ruta ni contacto, sin recordatorios de la bici; la cuenta Casa no ve nada.
9. **Respaldo y borrado.** `adb shell bmgr` o una restauración de prueba: las rutas y el contacto **no** vuelven tras reinstalar. «Borrar mis datos › bicicleta» y `todo`: comprobar en Supabase qué queda (B7-M6) y que la lista de música se queda con `bicicleta`.
10. **Tamaño real del mensaje.** Un contacto con una plantilla de mensaje de 200 caracteres con acentos: confirmar que el enlace `sms:` completo cabe y abre.

## 9. Preguntas para el dueño

1. **B7-A1/A2:** ¿quieres que la bici y el entrenamiento **no cuenten** para la racha global (lo recomiendo, igual que ya no salen en la lista de Hoy) o prefieres que cuenten con otra regla (por ejemplo, el avance del mes)?
2. **B7-M4:** ¿Planear y Ajustes de la bici deben bloquear las capturas (FLAG_SECURE) como Rutas y Seguridad, o basta con no mostrar el nombre de la ruta y el enlace?
3. **B7-M6:** al borrar `bicicleta`, ¿quieres que también se vayan el objetivo, los registros por fecha y los bloques de la agenda?
4. **B7-M5:** ¿restringimos las listas de música a anfitriones conocidos (Spotify, Amazon Music) o seguimos con una lista negra de enlaces de mapas?
5. **Sección 5:** ¿se lo llevas a un mecánico (intervalos, frenos y llantas) y a una persona de seguridad vial (lluvia, audífonos)? Los puntos 1, 3 y 4 son los que más cambian el contenido.
6. ¿El número de emergencias es 911 (se marca `[confirmar]`)?

## 10. Archivos nuevos de esta revisión (todos en las carpetas de calidad y de pruebas del dominio; sin commit)

- `docs/revisiones/fase-8-bicicleta.md` (este informe).
- `app/test/revision_calidad/b7_bici_privacidad_test.dart`: cadena marcada por todo lo persistido y enviado, «Borrar mis datos» con la cola y el almacén reales, B7-B1 y B7-M4 (etiquetadas).
- `app/test/revision_calidad/b7_bici_objetivo_test.dart`: B7-A1, B7-A2 y B7-M1 (todo el archivo etiquetado `hallazgo`).
- `app/test/revision_calidad/b7_bici_sin_red_test.dart`: sin señal (3 de control) y B7-M3 (etiquetada); ids v5 recalculados aparte.
- `app/test/revision_calidad/b7_bici_bajada_test.dart`: bajada del servidor; B7-M8, B7-M8b y B7-B2 (etiquetadas).
- `app/test/revision_calidad/b7_bici_avisos_test.dart`: avisos de la bici; B7-M7 y B7-M7b (etiquetadas).
- `app/test/revision_calidad/b7_bici_gimnasio_integracion_test.dart`: «Mover C al martes» de extremo a extremo (7 pruebas).
- `app/test/revision_calidad/b7_bici_accesibilidad_test.dart`: nueve pantallas reales × dos anchos al 200 %, con las guías oficiales (22 pruebas).
- `app/test/revision_calidad/b7_sonda_servidor.sql` y `correr_sonda_servidor.sh`: sonda de atacante contra la base de pruebas, sin tocar `supabase/` (39 afirmaciones).
- `paquetes/habitos_dominio/test/bici/revision_b7_test.dart` y `recalculo_bici.py`: recálculo independiente, contenido por raíces y B7-M5 (60 pruebas, 10 etiquetadas).

Comandos:
`cd app && flutter test test/revision_calidad/b7_bici_accesibilidad_test.dart test/revision_calidad/b7_bici_avisos_test.dart test/revision_calidad/b7_bici_bajada_test.dart test/revision_calidad/b7_bici_gimnasio_integracion_test.dart test/revision_calidad/b7_bici_objetivo_test.dart test/revision_calidad/b7_bici_privacidad_test.dart test/revision_calidad/b7_bici_sin_red_test.dart` (con `--exclude-tags hallazgo` para saltar las que fallan hasta que se corrijan);
`cd paquetes/habitos_dominio && dart test test/bici/revision_b7_test.dart` (idem);
`bash app/test/revision_calidad/correr_sonda_servidor.sh`.

Nota: `paquetes/habitos_dominio` no tiene `dart_test.yaml`, así que `dart test` avisa que la etiqueta `hallazgo` no está declarada; funciona igual con `--exclude-tags`. En la app la etiqueta ya está declarada en `app/dart_test.yaml`. Hasta que se corrijan los hallazgos, `flutter test` y `dart test` **sin** `--exclude-tags hallazgo` fallan a propósito (12 y 10 pruebas).
