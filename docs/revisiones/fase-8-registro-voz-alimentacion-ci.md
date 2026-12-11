# Revisión de calidad: registro por voz, Alimentación (tienda, unidad, historial) y CI/firma

- Revisor: agente calidad
- Fecha: 11/dic/2026
- Árbol: rama `claude/zen-pasteur-b0jblz`, HEAD 756bdf8, más archivos sin seguir de otros agentes (migración 20261176, `unidad_tienda.dart` con 13 unidades).
- Alcance: todo lo entregado desde 11b454c (voz V1/V2, Alimentación, CI y firma, canal `gravity/plataforma`, `DESPLIEGUE_NUBE.md`).
- Método: lectura adversarial del código y de la fuente de `speech_to_text 7.5.0`, pruebas nuevas (no se tocó código ajeno), suites existentes. Nada se probó en aparato ni contra Supabase real. El código de `finanzas/voz` lo edita otro agente: se revisó tal como estaba en 756bdf8 y puede haber cambiado.

## 1. Veredicto

Sin bloqueantes de privacidad ni de dinero: la compuerta del micrófono, los roles, D35 en lotes, el libro solo-agregar y el Deshacer aguantaron. Hay **dos hallazgos altos** (uno de voz continua, uno de CI con secretos) que conviene corregir antes de dar la voz por buena en el piso, y varios medios/bajos. Los defectos de voz están fijados con pruebas marcadas `hallazgo` (excluidas de CI) o fijadas en paquetes.

## 2. Pruebas y mediciones corridas

| Qué | Resultado |
|---|---|
| `dart test` paquetes/finanzas_dominio (antes de mis pruebas) | todo en verde (+996) |
| `dart test` paquetes/alimentacion_dominio (antes) | todo en verde (+138) |
| `bash supabase/tests/correr.sh` | TODO PASA, 112 archivos, 8267 afirmaciones (incluye 161 y la migración 176 sin seguir) |
| NUEVA `paquetes/finanzas_dominio/test/revision_voz_calidad_test.dart` | 14 pruebas, todas pasan (incluye V-M1 y V-M2 fijados) |
| NUEVA `paquetes/alimentacion_dominio/test/revision_tienda_unidad_test.dart` | 17 pruebas, todas pasan (A-B1 fijado) |
| NUEVA `app/test/revision_calidad/v8_voz_guardado_servicio_test.dart` | 8 pasan; 1 `hallazgo` falla a propósito (V-B2) |
| NUEVA `app/test/revision_calidad/v8_reconocedor_estado_test.dart` | control pasa; 1 `hallazgo` falla a propósito (V-A1) |
| NUEVA `app/test/revision_calidad/v8_voz_pantalla_test.dart` | 5 pasan (S8 montos ocultos x2, Casa inactiva, tablet pública sin micro, micrófono apagado por omisión); 3 `hallazgo` fallan a propósito (V-A2, V-M1 pantalla, V-M3) |
| `flutter test --exclude-tags hallazgo` sobre los 3 archivos de app | All tests passed (14) |
| `flutter analyze test/revision_calidad` | 1 info: `pipelineOwner` deprecado en `v8_voz_pantalla_test.dart:102` (sin errores) |
| Suite completa de la app | no corrió (no termina en este entorno) |

## 3. Hallazgos

### Bloqueantes
Ninguno.

### Altos

**V-A1. La escucha continua pierde frases (no verificado en aparato; sale de la fuente del plugin).**
- Qué pasa: tras un resultado final, la sesión se rearma al instante (`_escucharUnaVez` onDone). En el plugin 7.5.0 el estado nativo `listening` sigue en true hasta que vence `pauseFor` (3 s) y emite `notListening` y `done`. Mientras tanto `listen()` devuelve `false` en silencio (no hay micrófono), y el `done` tardío cierra el flujo NUEVO sin eventos (`hubo=false`; tras 5 rearmes termina en `desconocido`).
- Efecto: en el modo «tres frases seguidas» de V0 se pierden frases o se corta la sesión sin causa visible.
- Reproducir: `flutter test test/revision_calidad/v8_reconocedor_estado_test.dart --tags hallazgo` (esperado 2 escuchas, hubo 1; el fake modela la semántica del plugin).
- Corrección propuesta: `stop()`/`cancel()` antes de rearmar o esperar `done`; atar los eventos de estado a una generación de flujo; comprobar `isListening` tras `listen`.

**C-A1. Todos los secretos quedan expuestos a todos los pasos del job `android-play`.** `.github/workflows/construir.yml`: el `env` está a nivel de job (SUPABASE_URL, SUPABASE_ANON_KEY, KS_B64, KS_PASS, KEY_ALIAS, KEY_PASS), así que lo ve cada paso, incluidas acciones de terceros fijadas por etiqueta y no por SHA. Corrección: `env` por paso solo donde se usa; fijar acciones por SHA. Además `workflow_dispatch` desde cualquier rama llega a `android-play`/`release-apk` con secretos: usar un Environment protegido con restricción de rama.

### Medios

**V-A2. El micrófono no se detiene al pasar a segundo plano.** `didChangeAppLifecycleState` solo maneja `resumed`; con `paused/inactive` sigue escuchando hasta el temporizador de silencio de 60 s. Prueba `hallazgo` en `v8_voz_pantalla_test.dart`. Corrección: cancelar la escucha en `paused/inactive`.

**V-M1. Números de 18+ dígitos.** `decir` no tiene try/catch ni límite de dígitos. 20+ dígitos lanzan `FormatException` no atrapada con los dígitos en el mensaje (solo se imprime en depuración; en release la frase se pierde sin aviso). De 18 a 19 dígitos desbordan int64: `184467440737095516` da 84 centavos y `4611686018427387909` da 500 centavos con confianza «segura», rompiendo el tope exclusivo de $1,000,000. Pruebas: dominio fijado y pantalla `hallazgo`. Corrección: limitar a `\d{1,9}` antes de convertir y atrapar en `decir`.

**V-M2. «mil millones» da $1,000.** «mil millones» → $1,000, «cien mil millones» → $100,000, «dos mil millones» → $2,000, todos «seguros» y guardables (aunque se emite el aviso `montoSobreTope`). Corrección: rechazar cuando aparezca «millón/millones» en cualquier combinación. Prueba fijada en dominio.

**V-M3. Se salta la confirmación de fecha en semana cerrada** (archivos que edita el otro agente). Tras `registrarEnEstaSemana` y luego `editar` a otra fecha cerrada, `fechasPorConfirmar()` queda vacío porque `pasadasAHoy` viene de `fechasDichas` e ignora la nueva fecha; la nota quedaría con «Fecha dicha» obsoleta. Prueba `hallazgo` en la pantalla. Se reporta, no se corrige.

**C-M1. Etiqueta de release que choca al repetir una corrida.** `v${VER}+${RUN}` con `--target $GITHUB_SHA`: re-ejecutar la misma corrida repite el número y `gh release create` falla. Usar `run_attempt` o comprobar existencia.

**C-M2. `release-apk` puede publicar un APK en modo demostración** si faltan los secretos de Supabase (no hay verificación previa). Añadir un paso que falle si faltan.

**C-M3. `bool.fromEnvironment('GRAVITY_PRUEBA_DICTADO')` no está protegida con `kDebugMode`.** Verificado: el CI de release no pasa el define, así que los APK firmados llevan el micrófono apagado. Pero una compilación manual con el define habría abierto la compuerta. Recomendado `&& kDebugMode`.

### Bajos

- **V-B2.** `armarGasto` no valida `pagoPor`/`realizadoPor` contra los miembros del libro: se aceptó el id de Papá en el libro personal del dueño (defensa en profundidad). Prueba `hallazgo`.
- **A-B1. Lista negra de invisibles incompleta para la tienda.** Pasan U+2066 a 2069, U+00AD, U+3164, U+115F, U+180E y U+FE0F, tanto en el CHECK/normalizador del servidor (migración 20261175) como en el regex del cliente; un nombre solo de invisibles es válido. Fijado en el dominio; la sonda SQL contra el servidor no se escribió (ver 6). Corrección: ampliar la clase de caracteres o usar lista blanca de letras, dígitos y signos.
- **A-B2.** `claveDeNombre` convierte ñ a n y solo trata acentos precompuestos (NFD no se normaliza): la misma tienda con otra codificación daría dos claves.
- **D-B1. Guías de despliegue.**
  - La guía de Play dice que la última migración es 20261174 (hay 175 y está por llegar 176).
  - Ambas guías advierten que desinstalar borra datos locales pero solo mencionan vaciar la cola; omiten lo que nunca se sincroniza (`salud_local`, `ubicacion_local`, molestias, rutas de bici, contacto de emergencia), que se pierde para siempre.
  - `PRUEBA_PISO_DICTADO.md` dice instalar el APK de depuración «encima o junto» a la app, pero el applicationId es el mismo: no pueden convivir, y encima de una firmada exige desinstalar.
- **D-B2.** La especificación `fase-8-finanzas-registro-por-voz.md` 7.2 dice «micrófono sí» para la tablet pública; DECISIONES (11/dic) y el código dicen que no. Corregir la especificación.
- **D-B3.** `RECORD_AUDIO` está declarado en el manifiesto aunque el micrófono de release esté apagado: tenerlo en cuenta en la declaración de seguridad de datos de Play.

## 4. Controles que aguantaron

- Compuerta estricta: apagada por omisión, solo Android, SDK 33 o más, `locales()` con 2 s de espera que debe listar es_MX, `onDevice:true` en cada escucha, errores de red mapeados a «sin modelo local» con cierre definitivo y sin reintento con red.
- Roles: la cuenta maestra no escribe, `cuidador` y `casa` tampoco (rechazo en el servicio, no solo en la pantalla); la tablet pública no tiene micrófono aunque V0 esté abierta; la ruta de voz se cierra a los 2 minutos en modo Casa.
- D35: el límite de tarjeta bloquea un lote completo de forma atómica, incluido el efectivo del mismo lote, y el mensaje de error no lleva montos.
- Libro solo-agregar: doble guardado con los mismos ids no duplica; Deshacer crea un contraasiento por movimiento con motivo; un segundo Deshacer falla sin duplicar.
- S8: con montos ocultos no se dibuja ni se lee (también en semántica) la tarjeta, la burbuja, el monto en letra ni el parcial.
- D32/D5: ninguna de 10 frases sobre Papá toca su cuenta ni ofrece botones «papá»; no se revelan cuentas ni libros de otras personas; el nombre de un «libro nuevo» no se filtra por `toString`.
- Números: 999,999.99 se acepta, 1,000,000 y «un millón» se rechazan; «dos cincuenta», «cuatro cincuenta», «tres veinte» y «1.500» nunca se adivinan (centavos nulos con dos o más alternativas).
- Alimentación: kg y g (y l y ml) comparan por kilo y por litro exacto en centavos; kg/l/pieza/docena/sin unidad no se mezclan; manojo, bolsa y rollo no se convierten; el orden de llegada no cambia el resultado; una sola tienda o un empate no inventa «la más barata»; lo comprado es inmutable; la tienda no sale en `pendientesSinDinero`, ni en la nota enviada a Finanzas ('Compra de la lista (N productos)'), ni en la bitácora (prueba SQL 161).
- Canal nativo `gravity/plataforma`: solo atiende `sdkInt` (`Build.VERSION.SDK_INT`), todo lo demás `notImplemented`. Superficie mínima y de solo lectura. Sin hallazgos.
- CI: sin disparo por `pull_request` (no hay riesgo de forks), `permissions: contents: read` global y `contents: write` solo en `release-apk`, `persist-credentials:false`, `umask 077` y borrado de `key.properties` y del jks con `if: always()`, el APK de depuración es el único con el define del dictado. `build.gradle.kts` usa firma de depuración si no hay `key.properties` (sin `applicationIdSuffix`: misma identidad que release).

## 5. Coherencia de DESPLIEGUE_NUBE.md

La lista 20261159 a 20261175 está completa y en orden, y el ensayo en seco espera 20261159…20261175. La app nueva no depende de ninguna migración no listada, **pero** la migración sin seguir `20261176_alimentacion_unidades_manojo_bolsa_rollo.sql` (13 unidades) todavía no está en `DESPLIEGUE_NUBE.md` ni en la guía de Play, y el cliente ya ofrece manojo, bolsa y rollo: si se despliega la app sin 176 esas unidades fallarían en el servidor. Al integrarla hay que listarla.

## 6. No verificado

- Nada en aparato (A52): TalkBack real, micrófono, reconocimiento local es_MX, comportamiento real de `speech_to_text` (V-A1 sale de leer la fuente y de un fake).
- Nada contra Supabase real; solo SQL local con Postgres.
- Matriz 360 dp / letra 2.0 / cuatro estilos / día y noche: existe prueba aguas arriba (`pantalla_voz_matriz_test.dart`), no la repetí.
- Contenido de `shared_preferences` y portapapeles; cola sin conexión de la pantalla de voz y vínculo al pago fijo más allá de las pruebas aguas arriba y la lectura del código.
- Sonda SQL contra el servidor para A-B1: no se escribió; A-B1 se probó en el dominio y se deduce del CHECK leído.
- Pasos de Play Console y de Obtainium (análisis de la etiqueta `v1.0.0+N`): las guías no se contrastaron con Play Console ni con Obtainium; tómense como no verificadas.
- Suite completa de la app y `flutter analyze` completo.

## 7. Decisiones para el dueño

1. ¿Corregir V-A1 y V-A2 antes de la prueba de piso de V0? (recomendado: sí).
2. Proteger los secretos: Environment con aprobación y restricción de rama, y `env` por paso (C-A1).
3. Protección `kDebugMode` para el dictado de prueba (C-M3).
4. Rechazar cualquier frase con «millón/millones» y limitar dígitos (V-M1 y V-M2).
5. Aceptar o no el riesgo de A-B1 (bajo) o ampliar la lista negra de la tienda.
6. Advertencia de desinstalación: añadir los datos solo locales y corregir «encima o junto».
7. Corregir la especificación 7.2 (micrófono de la tablet pública) y actualizar las guías con la migración 20261176.
8. V-M3 y V-B2 pasan al agente de finanzas.
