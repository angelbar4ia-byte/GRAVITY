# api/ — APIs de GRAVITY con OpenAPI y Swagger UI (D16)

La especificación de las APIs del sistema y su consola local. Se consulta en la laptop, en **Ajustes › Desarrollador** (solo rol Dueño). **No se publica en internet.**

| Archivo | Qué es |
|---|---|
| `openapi.yaml` | La especificación (OpenAPI 3.1). Es la fuente: todo lo demás se genera de aquí. |
| `redocly.yaml` | Reglas de validación (los ejemplos deben cumplir su esquema). |
| `generar_dart.mjs` | Genera `app/lib/modulos/ajustes/desarrollador/operaciones.g.dart` y `swagger/especificacion.js`. |
| `copiar_swagger.mjs` | Copia los archivos de `swagger-ui-dist` a `swagger/swagger-ui/`. |
| `swagger/index.html` | Swagger UI local con el estilo Futurista de noche (`gravity.css`). |
| `swagger/swagger-ui/` | `swagger-ui-dist` 5.33.1 (Apache-2.0, con `LICENSE` y `NOTICE`). No se edita a mano. |

## Grupos

1. **Herramientas de GRAVITY** (D1, D3): `GET /herramientas`, `POST /herramientas/{nombre}` y una operación por herramienta registrada (Fases 0 y 1: navegación; "registrar gasto" solo abre la hoja de registro).
2. **Base de datos**: Supabase/PostgREST (`/rest/v1/...`), según `supabase/migrations/20261020000000_base.sql`. Cada consulta pasa por RLS.
3. **Base de datos · Finanzas** (Fase 1, D19): las 21 tablas `fin_*`, las vistas `fin_v_saldos` y `fin_v_gasto_semana`, y las funciones `fin_puede`, `fin_puede_hogar`, `fin_es_miembro`, `es_cuenta_maestra`, `cuenta_maestra`, `asignar_cuenta_maestra`, `fin_registrar_consulta_maestra`, `fin_crear_libro_representado` y `fin_lunes`, según `supabase/migrations/20261021000000_finanzas_mvp1.sql` y las salvaguardas de `20261023000000_finanzas_salvaguardas.sql` (consulta registrada de la cuenta maestra con vigencia de 30 minutos, bitácora reservada al servidor, libro de Papá con `en_nombre_de` y `motivo`, membresías de los compartidos, `finanzas.maestra_asignada`). Esa migración no agrega ninguna función llamable desde la API: sus ayudantes y triggers no tienen operación. Las respuestas del dueño del 23/oct (`20261024000000_finanzas_respuestas_dueno.sql`) agregan `fin_libros.visibilidad` (`privada` por omisión | `publica`, solo compartidos), la salida de un compartido (`PATCH` a la propia fila de `fin_libro_miembros` con `hasta` = ahora; el servidor archiva el libro si quedan menos de 2), `crear_invitacion(..., p_es_maestra)` e `invitaciones.es_maestra`, la cuenta maestra de solo lectura total sin libro propio, las cuentas de gasto e ingreso archivables con saldo y las RPC `fin_solo_lectura` y `fin_puede_salir` (las demás funciones de esa migración son de triggers y no tienen operación). La migración `20261026000000_finanzas_endurecimiento_1b.sql` (N1 a N5) agrega la RPC `fin_nombrar_albacea` (solo el dueño), el tope de la bitácora (código `54000`: 4 KB por entrada y 500 entradas por persona en 24 horas), el motivo de al menos 3 caracteres visibles (`23514`), `finanzas.salida_libro_representado` para toda salida del libro de Papá y la acción de bitácora `finanzas.albacea_nombrado`; el resto son funciones de triggers sin operación. Solo dueño y coadministrador (cada quien su libro); los libros solo-agregar no tienen PATCH ni DELETE; lo que pone el servidor (`recibido_en`, `libro_*` de los movimientos, columnas generadas) va como `readOnly`; los errores `23503`, `23505`, `23514`, `22023`, `55000` y `42501` están en la descripción del grupo. Ejemplos inventados: el hogar de Ana y Alex de `supabase/seed.sql`, con "Papá (ejemplo)". **Fase 8, bloque 6** (versión 0.7.0 de la especificación, migraciones `20261146` a `20261151`): fugas silenciosas y deuda buena o mala (6 tablas solo agregar con sus vistas y las RPC `fin_patron_crear`, `fin_fuga_responder`, `fin_fuga_clasificar`, `fin_patron_cancelar`, `fin_deuda_declarar`, `fin_fuga_parametros_cambiar`, `fin_deuda_semaforo_registrar` y `fin_fugas_lunes`), reparto de ingresos con confirmación y su cambio con control de versión (`fin_dispersiones`, `fin_dispersion_lineas`, `fin_dispersion_descartes` y las RPC `fin_guardar_propuesta`, `fin_confirmar_dispersion`, `fin_cambiar_dispersion`, `fin_deshacer_dispersion`, `fin_corregir_tipo_ingreso`, `fin_dispersion_parametros_cambiar`, `fin_ingresos_por_repartir`, `fin_dispersion_puede_ver`, `fin_repartos_anulados_con_movimientos`, `fin_deshacer_reparto_anulado` y `fin_dejar_reparto_anulado`), Realtime (`fin_realtime_puede_suscribir`; el canal privado `finanzas:libro:<uuid>`, evento `cambio`, cuerpo `{"v":1}` sin datos, está en `webhooks` como `FinRealtimeCambio` porque no es una operación HTTP; `fin_realtime_instalar_politica` no es llamable desde la API y no tiene operación), «pagos al corte» sin dato (`fin_estados_cuenta.pagos_al_corte_centavos` admite nulo) y las acciones de bitácora `finanzas.dispersion_anulada`, `finanzas.dispersion_parametros`, `finanzas.dispersion_cambiada` y `finanzas.dispersion_anulada_deshecha`. Las tablas nuevas solo se leen (toda escritura es por RPC); el error `40001` «El reparto cambió, vuelve a cargar.» responde 409.
4. **Base de datos · Hábitos** (Fase 3, D13) y **Base de datos · Hábitos · Entrenamiento** (Fase 8, bloque 7 · Mi gimnasio, versión 0.8.0 de la especificación): las tablas `hab_*` de Hábitos y, en su propio grupo, las seis tablas en claro `hab_ent_perfil`, `hab_ent_plan_dias`, `hab_ent_inventario`, `hab_ent_bandas`, `hab_ent_sesiones` y `hab_ent_series` (migración `20261152000000_habitos_gimnasio.sql`, `docs/specs/fase-8-habitos-gimnasio.md`). Cada tabla tiene `GET`, `POST` (con upsert desde la cola: `Prefer: resolution=merge-duplicates` y `on_conflict`), `PATCH` y `DELETE`, solo para dueño, coadministrador y familiar y solo lo propio (RLS); todas son `x-solo-local` y `x-fase: 8`. Los dos `jsonb` (`plan` de una sesión y `confirmado` de un aparato) tienen forma fija (`23514`); el tope por persona responde `54000` (500); **las molestias no existen en el servidor** y el motivo de cambio de una serie no admite «molestia». `habBorrarMisDatos` suma el alcance `entrenamiento`. La orden `habitos.abrir_entrenamiento` (Fase 8) solo navega: no lee series, cargas ni molestias y no está en el catálogo del asistente en la nube. **Bicicleta** (Fase 8, versión 0.9.0 de la especificación; **Base de datos · Hábitos · Bicicleta**): las cinco tablas `hab_bici_perfil`, `hab_bici_bicicletas`, `hab_bici_mantenimientos`, `hab_bici_salidas` y `hab_musica_listas` (migración `20261153000000_habitos_bicicleta.sql`, `docs/specs/fase-8-habitos-bicicleta.md`), con `GET`, `POST` (upsert desde la cola), `PATCH` y `DELETE`, solo lo propio, `x-solo-local` y `x-fase: 8`. Los dos `jsonb` (`preparacion` del perfil, `intervalos` de una bicicleta) tienen forma fija (`23514`); el tope por persona responde `54000` (500; salidas 1 500, mantenimientos 2 000, bicicletas 20, listas de música 100, perfil 1); **rutas, coordenadas, enlaces de ruta y contacto de emergencia no existen en el servidor**. `habBorrarMisDatos` suma el alcance `bicicleta` (las cuatro `hab_bici_*`, **sin** la música, que solo borra `todo`) y su error «El alcance es sensibles, diario, entrenamiento, bicicleta o todo.». La orden `habitos.abrir_bicicleta` solo navega a `/habitos/bicicleta` y no está en el catálogo del asistente en la nube. **Llaves por persona** (migraciones `20261154` y `20261155`): `hab_objetivos`, `hab_bloques`, `hab_registros`, `hab_marcas_biblia`, `hab_revisiones` y las siete tablas de gimnasio, bicicleta y música tienen llave primaria `(persona_id, id)`; la cola sube con `on_conflict=persona_id,id` (`persona_id,semana` en `hab_revisiones`; `on_conflict=id` da 42P10) y subir el `id` de otra persona ya no da 42501: crea la fila propia. Los planes de lectura, las pausas y las lecturas siguen con `on_conflict=id`. **Modo pareja o equipo de la bicicleta** (Fase 8, versión 0.10.0 de la especificación; mismo grupo, migración `20261157000000_habitos_bici_pareja.sql`, `supabase/README.md` «Modo pareja o equipo de la bicicleta»): la **única excepción** a que lo de Hábitos es de una sola persona (regla 109 de la Fase 3) es la **salida planeada** de la bici (`fecha`, `inicio`, `duracion_prevista_min` de 30 a 720), compartida solo entre dos personas del mismo hogar que **las dos** aceptaron. Se documentan la tabla `hab_pareja_consentimientos` (solo `GET` de la propia fila; nadie escribe directo, 42501), la tabla `hab_bici_salida_compartida` (`GET` propio y de la pareja con `?persona_id=eq.<pareja>&fecha=gte.<hoy>`, lista vacía sin vínculo; `POST` con `Prefer: resolution=merge-duplicates` y **`on_conflict=persona_id,fecha`**, mandando solo `fecha`, `inicio`, `duracion_prevista_min` y `modificado_en`, porque `persona_id`, `hogar_id`, `pareja_persona_id` y `actualizado_en` dan 42501 y `on_conflict=fecha` da 42P10; `PATCH` y `DELETE` siempre con `?fecha=eq.…`; sin vínculo el `POST` da 55000; retención de 30 días y tope de 400) y las seis RPC `hab_pareja_candidatas`, `hab_pareja_estado`, `hab_pareja_conceder`, `hab_pareja_revocar`, `hab_pareja_rechazar` y `hab_pareja_actual` (`POST /rest/v1/rpc/…`, solo `authenticated`; las tres de lectura —candidatas, estado, actual— están en `_rpcDeLectura` de la prueba). No existe ninguna columna de ruta, lugar, distancia, desnivel, bicicleta ni contacto; `hab_pareja_de`, `hab_pareja_cerrar` y el trigger no tienen operación. **Música para varias actividades** (migración `20261158000000_habitos_musica_actividades.sql`): `hab_musica_listas.actividades` (de 1 a 10 de los diez ids `bicicleta`, `fuerza`, `regenerativo`, `traslado`, `devocional`, `cocinar`, `leer`, `trabajar`, `descansar` y `otra`, sin repetir) y `actividad` (la principal) nunca se contradicen (`actividad = actividades[1]`; una sola de las dos se completa y si chocan, 23514); la lista sugerida de una actividad es `?actividades=cs.{cocinar}&order=orden.asc,nombre.asc`; la cola sigue con `on_conflict=persona_id,id`. `habBorrarMisDatos` suma el alcance `musica` (solo `hab_musica_listas`), su error pasa a «El alcance es sensibles, diario, entrenamiento, bicicleta, musica o todo.», `bicicleta` borra las cinco tablas `hab_bici_*` (con lo compartido con la pareja) sin tocar el consentimiento ni la música, y `todo` borra además los consentimientos.
5. **Base de datos · Cuidados** (Fase 5): las 10 tablas `cui_*` y las funciones `cui_perfil`, `cui_puede`, `cui_quien_en_turno`, `cui_generar_tomas`, `cui_marcar_toma`, `cui_crear_cambio_urgente`, `cui_atender_cambio_urgente`, `cui_confirmar_gasto`, `cui_cambiar_consentimiento`, `cui_autorizar_resumen`, `cui_resumen_mensual` y `cui_resumen_papa`, según las migraciones `20261113` a `20261116` y `supabase/README.md` ("Cuidados (Fase 5)"). Datos clínicos (D3): todo `x-solo-local`.
6. **Funciones del servidor**: avisos (Fase 2) e intermediario de la IA (Fase 6). Propuestas.
7. **Puente de casa**: Home Assistant en la red local (Fase 6). Propuestas.

## Extensiones obligatorias en cada operación

| Extensión | Valores | Significado |
|---|---|---|
| `x-roles` | lista de `dueno`, `coadministrador`, `familiar`, `cuidador`, `casa` | Quién la puede usar (D5). La verdad está en el servidor (RLS). |
| `x-escribe` | `true`, `false` o `segun-herramienta` | Si escribe datos: pide confirmación antes de enviarse. |
| `x-solo-local` | `true`, `false` o `segun-herramienta` | Si su resultado nunca pasa por la IA en la nube (D3). |
| `x-fase` | entero | Fase del roadmap en que se construye. |

El generador falla si falta alguna o si un rol no existe.

## Comandos (desde `api/`, con Node 20 o superior)

```bash
npm install          # una vez: swagger-ui-dist y yaml (versiones fijas)
npm run validar      # npx --yes @redocly/cli@2.59.0 lint openapi.yaml
npm run generar      # regenera operaciones.g.dart y swagger/especificacion.js
npm run verificar    # comprueba que lo generado esté al día (sale con 1 si no)
npm run swagger      # copia swagger-ui-dist a swagger/swagger-ui/ (al cambiar su versión)
```

Desde la raíz del repositorio, la validación equivale a:

```bash
npx --yes @redocly/cli@2.59.0 lint api/openapi.yaml --config api/redocly.yaml
```

La prueba de Flutter `app/test/modulos/ajustes/desarrollador/operaciones_generadas_test.dart` falla si `operaciones.g.dart` o `especificacion.js` no corresponden a `openapi.yaml` (huella FNV-1a), si una herramienta registrada en `app/lib/nucleo/herramientas/` no está documentada con los mismos roles, `escribe`, `soloLocal` y fase, si falta una tabla o vista `fin_*` de la migración de Finanzas o una de sus funciones, o si algo de Finanzas no es `x-solo-local` (D3), si una función `fin_*` que las migraciones conceden a `authenticated` o una acción `finanzas.*` que escriben no está documentada, o si una operación de la base de datos que solo lee (una RPC con `x-escribe: false`) no está en la lista `_rpcDeLectura` de esa misma prueba (agrégala ahí al documentar una RPC de lectura nueva). Además vigila, para el modo pareja y la música, que las columnas que la app manda y las que pone el servidor coincidan con los privilegios de la migración, que ninguna columna sea de ruta, lugar, distancia, desnivel, bicicleta ni contacto, que las seis RPC `hab_pareja_*` sean las únicas concedidas a `authenticated`, que las diez actividades sean las mismas en la migración y en la especificación y que el texto de error y lo que borra cada alcance de `habBorrarMisDatos` coincidan con la función.

## Al cambiar la especificación

1. Edita `openapi.yaml` (sube `info.version` si cambia el contrato).
2. `npm run validar` y `npm run generar` (con `dart` en el PATH, por ejemplo el de Flutter, para que el Dart generado quede formateado).
3. `cd ../app && flutter test test/modulos/ajustes/desarrollador`.

Para agregar una herramienta: agrégala al catálogo de su fase en `app/lib/nucleo/herramientas/catalogo.dart`, documéntala aquí como `POST /herramientas/<modulo>.<accion>` con sus extensiones y regenera. El registro la rechaza al arrancar (`ArgumentError`) si:

- declara un rol que la matriz de permisos (`app/lib/nucleo/permisos/permisos.dart`) no deja abrir el módulo (navegación), escribir en él (si `escribe`) o leerlo (D5);
- es de Finanzas o Cuidados y no es `soloLocal` (D3), **también las de navegación**;
- se la declara a la cuidadora y no es de su bandeja de solicitudes (D18; se resuelve por rol, D17);
- escribe o administra lo ajeno en un módulo donde el rol no tiene alcance total (D19: en Finanzas nadie escribe en el libro de otro). Además, a la cuenta maestra nunca se le ofrece una que escriba o administre lo ajeno y, si no es la dueña (login propio), es de **solo lectura total** (D19, 23/oct): ninguna herramienta que escriba ni que abra una hoja de registro, tampoco para lo propio; si el dueño es además la maestra, conserva las suyas para lo propio.

La orden de gasto exige el verbo (D19, 23/oct): solo "registrar gasto" y sus variantes con ese verbo; la palabra "gasto" suelta no abre nada.

## Abrir Swagger UI

- **Doble clic** en `swagger/index.html`: usa `swagger/especificacion.js` (el navegador no deja leer `../openapi.yaml` desde `file://`).
- **Servida por http** (lee `openapi.yaml` en vivo):
  ```bash
  npx --yes http-server@14.1.1 . -p 8080 -a 127.0.0.1
  # y abre http://127.0.0.1:8080/swagger/
  ```
- **Desde la app**: Ajustes › Desarrollador › *Abrir en Swagger UI*. La ruta se indica al compilar:
  ```bash
  flutter run -d windows --dart-define=RUTA_SWAGGER=C:\ruta\gravity\api\swagger\index.html
  ```
  Sin `RUTA_SWAGGER`, la app busca `api/swagger/index.html` junto a su directorio de trabajo y, si no la encuentra, explica cómo abrirla.

**Seguridad de la consola:** toda llamada que no sea de lectura pide confirmación antes de salir; la sesión no se guarda (`persistAuthorization: false`); la especificación nunca se envía al validador público de swagger.io (`validatorUrl: null`); y la telemetría de instalación de `swagger-ui-dist` (Scarf) está desactivada en `package.json`. Las llaves de Supabase y Home Assistant se pegan en *Authorize* solo durante la sesión; nunca se escriben en estos archivos.
