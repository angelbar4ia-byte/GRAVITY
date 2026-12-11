# Auditoría: pantallas de Finanzas contra el diseño del presupuesto (¿falta un menú «Presupuesto»?)

Fecha: 11/dic/2026. Rama `claude/zen-pasteur-b0jblz`. **Solo lectura** (Grep y Read): no se corrió Flutter ni ninguna prueba, no se tocó código. Todo lo que dice «existe» está comprobado leyendo el archivo citado; lo que no pude comprobar se marca así.

Fuentes: `docs/modulos/finanzas/ESTRUCTURA_APP_PRESUPUESTO_SEMANAL.md` (5.1, 5.2, 5.6, 5.6 bis, 5.6 ter, 6), `docs/specs/fase-1-finanzas.md`, `docs/specs/fase-2-finanzas.md`, `docs/ROADMAP.md`, y el código en `app/lib/modulos/finanzas/pantallas/laptop`, `.../telefono`, `.../fase2`, `paquetes/finanzas_dominio/lib/src`.

## 1. Respuesta corta

- **Sí hay una forma de armar el presupuesto, pero está repartida y no se llama «Presupuesto».** El menú lateral de la laptop (`marco_laptop.dart`, enum `SeccionFinanzas`) tiene: Tablero, Semana, Movimientos, Cuentas, Ingresos, Gastos y categorías, Compromisos y deudas, Deudas, Fugas, Simulador, Tarjetas, Ahorro y fondo, Objetivos e inversión, Reportes, Transferencias, Aportación a la casa, Vencimientos, **Asistente de arranque**, Importar datos y Ajustes de Finanzas. No existe ninguna entrada «Presupuesto» (la palabra solo aparece como orden de voz «abre presupuesto», que abre el Tablero).
- **El dueño tiene razón en lo que siente, con matices.** Lo que más se parece a «armar el presupuesto» es el *Asistente de arranque* (5 pasos, `arranque.dart`), que está **al final del menú** y se llama «arranque», como si fuera de una sola vez. Después del arranque, el presupuesto se mantiene saltando entre Ingresos, Compromisos y deudas, Ajustes y Semana, y **varias cosas no se pueden editar ni dar de baja desde ninguna pantalla** (ver 3).
- **Lo que de verdad falta** no es solo un menú: (a) editar y dar de baja compromisos e ingresos, (b) la vista mensual como presupuesto (hoy solo es un prorrateo dentro de Semana), (c) los **sobres de previsión de 5.6 ter** (no existen ni en dominio ni en pantalla), (d) el calendario de compromisos de 13 semanas, (e) la partida de Imprevistos. Una pantalla «Presupuesto» que junte los pasos sería un buen **orden**, pero sin (a) a (e) seguiría incompleta.

## 2. Cómo arma hoy su presupuesto (de principio a fin, solo con pantallas)

Todo esto exige rol que administre el libro (`puedeAdministrar`); son pantallas solo de laptop (`_soloLaptop` en `finanzas.dart`).

1. **Cuentas** (Cuentas › Nueva cuenta; o el paso 1 del arranque).
2. **Categorías**: *Importar datos* (hoja Categorías) o *Gastos y categorías › Nueva categoría*. Sin categorías no se puede crear ningún compromiso ni sobre (el campo categoría es obligatorio).
3. **Ingresos › Nuevo ingreso** (forma, día(s) de pago, neto, certeza, regla de fin de semana).
4. **Compromisos y deudas › Nuevo compromiso / Nuevo sobre / Nueva deuda**.
5. **Ajustes de Finanzas › Presupuesto del libro**: meta de remanente (20 %), ahorro mínimo con deuda, tope de arrastre, cierre automático y umbrales de semáforo.
6. **Semana › Activar semana** (o el paso final del arranque) y revisar la cascada.
7. Ahorro y reservas con fecha: **Ahorro y fondo › Nueva bolsa** (Fase 2).

Presupuesto **mensual**: Semana › selector Semana/Catorcena/Quincena/**Mes** (`semana.dart`, `_VistaPeriodo`): prorratea el plan semanal × 52 ÷ 12 y muestra «El mes por semanas» con promedio semanal. También *Gastos y categorías* alterna «Esta semana / Este mes», y Reportes da gasto por categoría y mes. **No hay un presupuesto mensual que se capture o se edite**: es el semanal convertido (así lo manda 5.6 bis, punto 2).

## 3. Concepto por concepto

Leyenda: **Pantalla** = existe y se puede usar sin código; **Parcial** = existe pero le falta algo concreto; **Solo dominio** = hay lógica probada en `finanzas_dominio` y ninguna pantalla; **No existe** = ni dominio ni pantalla (confirmado con búsquedas, ver notas).

| Concepto del diseño | Estado | Dónde está (archivo) | Menú que lo abre | Qué falta |
|---|---|---|---|---|
| Ingresos por persona, neto, certeza (segura/probable/incierta) y vigencias | **Parcial** | `laptop/ingresos.dart`, `dialogos_config.dart` (`DialogoIngreso`, `DialogoCambiarNeto`) | Ingresos | Solo se puede **crear** y **cambiar el neto**. No hay editar calendario/día de pago, cambiar certeza, ni desactivar/dar de baja (la ficha muestra «inactivo» si ya lo está, pero ninguna acción lo pone). |
| Seguridad del ingreso (incierto no cuenta; se muestra como potencial) | **Pantalla** | `ingresos.dart` («Potencial (inciertos, no cuentan)»), `semana.dart` («Ingreso potencial») | Ingresos, Semana | — |
| Día de pago y forma (semanal, catorcenal, quincenal, mensual con 1 o 2 días, cada N meses) | **Pantalla** | `dialogos_config.dart` `EditorCalendario` | Ingresos, Compromisos | Solo al crear (ver fila 1). |
| Periodo de visualización por miembro (5.1) | **No existe** como dato (sin coincidencias de `periodo_visualizacion`); el selector de Semana es temporal por pantalla | `semana.dart` | Semana | Guardar la preferencia por persona (menor). |
| Compromisos con frecuencia semanal/quincenal/mensual/bimestral/anual | **Parcial** | `compromisos.dart`, `dialogos_config.dart` `DialogoCompromiso` | Compromisos y deudas | Solo **crear**. Las filas no tienen `alTocar`; `DialogoCompromiso` no recibe un compromiso existente: **no se puede corregir un monto, pausar ni eliminar**. Un error al capturar obliga a tocar la base. (Los sobres sí se editan: `DialogoSobre(sobre: s)`.) |
| Regla de fin de semana / festivo por compromiso | **Pantalla** | `EditorCalendario` (siguiente día hábil, anterior, en su fecha; por omisión «en su fecha») y `Ajustes › Días inhábiles` | Compromisos (al crear), Ajustes | Igual: no editable después. |
| Calendario de compromisos de 13 semanas (ocurrencias, 5.6 bis punto 4 y 5.6 ter punto 7) | **Parcial** | Ocurrencias solo como tabla (`fin_ocurrencias`, contrato del servidor) y la vista de flujo de `semana.dart` (`_Flujo`: entradas/salidas por semana, alerta). `fase2/vista_vencimientos.dart` es de **8 semanas y solo deudas, cortes de tarjeta y MSI** (comprobado: no lee compromisos ni ingresos) | Semana (flujo), Vencimientos | Un calendario de **compromisos** (renta, servicios, reservas) por semana, a 13 semanas. No verifiqué el horizonte exacto del flujo en pantalla. |
| Suscripciones y servicios | **Parcial, solo como categoría** | No hay tipo ni etiqueta. «Streaming y suscripciones» es una categoría hoja de Entretenimiento (`datos/demostracion.dart`, línea 189; diseño 5.2, línea 789); luz, agua, internet son compromisos corrientes | Compromisos, Gastos y categorías | No hay vista «mis suscripciones y servicios» con total mensual, ni marcarlos. Se resuelve sin tabla nueva agrupando por categoría (ver 5) o con un campo `grupo`. |
| Sobres virtuales para pagos grandes (5.6 ter: refrendo, predial, agua, seguro; aportación = monto ÷ semanas que faltan; «apartado» y «disponible real»; avisos «no alcanza») | **No existe** | Búsquedas sin resultados de `SobrePrevision`, `GastoPrevisible`, «apartado», «disponible real». Lo que hay llamado «previsión» es otra cosa: seguro/pensión **con valor capturado a mano** (`patrimonio/vista_patrimonio.dart`) | — | Todo: modelo, dominio con las pruebas P1 a P9 de 5.6 ter, pantalla, aportación como partida del presupuesto desde el primer día. Hoy lo más cercano es un compromiso tipo **Reserva** (monto de cada pago ÷ frecuencia = equivalente semanal, por ejemplo anual ÷ 52) o una bolsa de ahorro tipo «reserva» (Fase 2). Ninguno calcula el primer ciclo más alto ni muestra el avance. |
| Partidas variables con tope (sobres semanales) | **Pantalla** | `compromisos.dart` («Sobres semanales»), `DialogoSobre` (monto, prioridad, piso mínimo, arrastre, protegido); `arranque.dart` paso 5 «Sobres hasta el techo» con «Sugerir hasta el techo» | Compromisos y deudas, Asistente de arranque | No hay baja/desactivar un sobre desde la UI (el modelo tiene `activo`, el diálogo lo conserva pero no lo cambia). Un sobre va ligado a categoría **de nivel 1** (`soloNivel1: true`): no hay «tope por subcategoría». |
| Alertas al 80 % y 100 % de una partida | **Parcial** | Semáforo ámbar/rojo en pantalla: `semana.dart` (columna Semáforo), `tablero.dart`; umbrales editables en `ajustes.dart`. Catálogo `partida80`/`partida100` en `paquetes/finanzas_dominio/lib/src/alertas.dart` y texto en `nucleo/avisos/catalogo_avisos.dart` | Semana, Tablero, Ajustes | **El aviso no se emite**: `avisos_app.dart` `avisosPorEmitir` solo emite `flujoNegativo` y `abonoBajoMinimo` (leído completo). Ver 6. |
| Partidas protegidas | **Pantalla** | Casilla «Protegido» en compromiso y sobre; `Semana` muestra «Protegida»; categorías `Proteger/Quitar protección` | Compromisos, Gastos y categorías | — |
| Cascada ingreso → presupuesto → deuda → remanente (5.6 bis) | **Pantalla** | `semana.dart` (`GadgetCascada`, techo, meta, déficit), `tablero.dart`, `arranque.dart` (resumen) | Semana, Tablero, Asistente de arranque | — |
| Remanente, destino (abono extra / ahorro), grupo prioritario de deudas | **Pantalla** | `compromisos.dart` («Orden del abono extra», casilla de grupo con subir/bajar), `revision_semanal.dart` (aplicar y cerrar) | Compromisos y deudas, Semana › Revisión semanal | — |
| Deudas con abono, mínimo, tasa | **Pantalla (parcial)** | `DialogoDeuda` (solo nueva), `fase2/dialogos_fase2.dart` `DialogoTasa`, estados de cuenta | Compromisos y deudas, Deudas | Editar abono o calendario de una deuda existente: no lo encontré (sí tasa y estados de cuenta). |
| Ahorro y reservas con fecha | **Pantalla** | `fase2/vista_ahorro.dart` (`DialogoBolsa`: fondo, reserva, meta con fecha o libre; 8 métodos) | Ahorro y fondo | Se llama ahorro, no previsión; no aparece dentro del presupuesto de la semana como sobre. |
| Presupuesto mensual vs semanal | **Parcial** | `semana.dart` `_VistaPeriodo` (semana, catorcena, quincena, mes; «El mes por semanas») | Semana › selector de periodo | Ver 2. No hay vista mensual de **partidas** (solo de la cascada y del gasto), ni comparación semanal contra mensual lado a lado. |
| Recortes propuestos / «sobre por categoría» | **Parcial** | `revision_semanal.dart` `_siguiente`: si el presupuesto pasa del techo, **lista** recortes en lo no protegido y el faltante (`v.recortesSiguiente`) | Semana › Revisión semanal | Solo texto: no hay botón «aplicar recorte» que cambie los montos de los sobres (el diseño dice que la app propone y el usuario decide, así que basta un botón que abra el sobre). Aparece solo al revisar la semana, no al armar. |
| Métodos de presupuesto (por categorías, 50/30/20, base cero, por objetivo; 5.6) | **No existe** | Sin coincidencias de «50/30/20», «base cero» ni enum de método. El método real es **sobres por categoría** | — | Está en el diseño pero **no** en la tabla de alcance de la Fase 1 (spec 2.1 solo dice «plan con la cascada»); decidir si se quiere. |
| Imprevistos (partida, 2 % del ingreso; 5.6 ter punto 4) | **No existe** | Sin coincidencias de «imprevisto» en `finanzas` ni en el dominio | — | Partida y regla de vuelta al remanente. |

## 4. ¿Falta de verdad un menú «Presupuesto»? Sí, pero como centro de mando, no como pantalla suelta

**Conclusión:** sí falta. La razón no es que el motor no exista (el motor y la cascada están completos y probados), sino que:

1. El flujo de armado está **partido en 5 pantallas** (Ingresos, Gastos y categorías, Compromisos, Ajustes, Ahorro) y un asistente **escondido y de una sola vez** al final del menú.
2. No hay un lugar que diga **«qué falta para que cuadre»** (por ejemplo: «sin ingresos», «el presupuesto pasa del techo por $X», «sin sobres», «sin meta»).
3. Hay huecos de **mantenimiento** (editar/baja) que hacen que cualquier error se vuelva un problema.
4. 5.6 ter (sobres de previsión) no está construido y es justo lo que el dueño pide («sobres de pagos grandes»).

### Propuesta concreta

**Nueva sección `presupuesto` en `SeccionFinanzas`**, justo después de Semana (ruta `/finanzas/presupuesto`, solo laptop, visible a quien administra; los demás la ven de lectura). El teléfono no la lleva (D4); su Semana ya resume. El *Asistente de arranque* no se borra: se vuelve «Primera vez» dentro de esta pantalla.

Una sola pantalla con un selector **Semanal | Mensual** arriba (el mensual es el semanal × 52 ÷ 12, tal como el diseño) y una **cascada fija** a la derecha que se recalcula al cambiar cualquier cosa. Los pasos, **en este orden** (lista numerada con casilla de «listo / falta / revisa»):

| Paso | Qué muestra y permite | Origen de datos |
|---|---|---|
| 1. Ingresos | Cada ingreso con su equivalente semanal y mensual, certeza, próximas fechas. **Editar, cambiar neto, pausar, dar de baja.** | `ingresos.dart` + nuevas acciones |
| 2. Compromisos fijos | Tabla agrupada: **Vivienda y servicios** (renta, luz, agua, internet, celular), **Suscripciones** y **Seguros**; total semanal y mensual por grupo. **Editar, pausar, eliminar.** | `compromisos` + grupo (ver Datos) |
| 3. Sobres de pagos grandes (previsión 5.6 ter) | Refrendo, predial, agua, seguro: monto, vencimiento, aportación semanal, avance, «vence en X semanas», aviso «el sobre no alcanza». Primer ciclo marcado como tal. | **Nuevo** (dominio + tablas) |
| 4. Partidas variables | Sobres semanales con tope, semáforo 80/100 %, prioridad, protegida, piso. «Sugerir hasta el techo». Opción de **desactivar**. Imprevistos como primera partida sugerida. | `sobres` + `arranque` |
| 5. Deudas | Abonos planeados, mínimo, orden del abono extra. | `deudas` |
| 6. Remanente y ahorro | Meta de 20 %, ahorro mínimo con deuda, techo, remanente → deuda o ahorro, recortes propuestos con botón «Abrir sobre». | `ajustes` + `revision_semanal` |
| Resumen | Cascada plan, «lo que falta», **Activar semana**. | `arranque` (resumen) |

Más: calendario de compromisos a **13 semanas** como pestaña («Calendario») del mismo menú.

### Datos

- **Sin migración** (tamaño menor): la etiqueta Suscripciones/Servicios sale de la **categoría** del compromiso (hoja «Streaming y suscripciones» y las de Vivienda/servicios del árbol sembrado).
- **Con migración** (recomendado para 5.6 ter): `fin_gastos_previsibles` (concepto, monto estimado, fecha de vencimiento, ciclo, categoría, `bien_id` opcional) y `fin_sobres_prevision` (gasto, saldo apartado, aportación semanal, estado), ambas con `libro_id` y RLS igual que `fin_compromisos`; la aportación genera una ocurrencia de origen «reserva» (como indica 5.6 ter punto 8). Opcional: `fin_compromisos.grupo` (`vivienda|servicio|suscripcion|seguro|otro`) si no se quiere depender de la categoría.
- **Dominio** (`finanzas_dominio`): `aportacionPrevision(...)`, función de calendario a 13 semanas y la partida de imprevistos.

### Pruebas

- **Dominio (con los números del diseño, tolerancia de un centavo):** 5.6 ter P1 a P9 — cuatro gastos, semana 1 sin apartado: **$500.50** (semanas 1 a 8); paga el agua en la semana 8: **$418.00**; todos en régimen: **$190.00** por semana y **$9,880** al año; vencimiento en sábado pasa al siguiente día hábil; sube el seguro $600 a 10 semanas: aviso con la nueva aportación; pagar desde el sobre no resta dos veces. Más el caso de 5.6 bis del ejemplo ($7,384.62 / $5,472.31 / $392.31 / $1,520.00).
- **Pantalla (widget):** la sección aparece en el menú solo con permiso; editar un compromiso cambia el equivalente semanal y la cascada; dar de baja lo saca del plan **desde esa semana** (lo ya gastado no se reescribe, 5.6 bis punto 8); el selector Mensual muestra el mismo plan × 52 ÷ 12; «lo que falta» se llena con un libro vacío; letra al 200 % sin desborde (regla 67 de la Fase 1).
- **Contrato/SQL:** RLS de las tablas nuevas y que nada de dinero viaje a la IA (D3).

### Tamaño

| Parte | Tamaño |
|---|---|
| A. Sección «Presupuesto» (orden de pasos, selector semanal/mensual, «lo que falta», agrupar por categoría) **+ editar/baja** de compromisos, ingresos y sobres | **Medio** |
| B. Sobres de previsión 5.6 ter completos (dominio, tablas, RLS, pantalla, calendario de 13 semanas, aviso «no alcanza») + Imprevistos | **Grande** |
| C. Emitir los avisos de partida 80 %/100 % y botón «aplicar recorte» | **Chico** |

Orden recomendado: C y la mitad de A («editar/baja») primero, porque quitan lo que hoy bloquea al dueño; luego A completa; B al final y con decisión del dueño sobre el modelo.

## 5. Preguntas para el dueño (no las decidí)

1. ¿Los sobres de previsión (refrendo, predial, agua, seguro) se quieren como **compromisos «reserva» mejorados** o como las tablas nuevas de 5.6 ter? Lo primero es más chico y menos exacto.
2. ¿Suscripciones y servicios: basta agruparlos **por categoría**, o quiere un campo propio (grupo) al crear el compromiso?
3. ¿Quiere los métodos 50/30/20 y base cero del diseño, o se queda con sobres por categoría?

## 6. Lo que pediste averiguar además

### 6.1 Protección contra capturas de pantalla

**Android (teléfono).** Sí hay `FLAG_SECURE` real: `android/app/src/main/kotlin/mx/segundocerebro/gravity/MainActivity.kt` (`establecerPantallaSegura`, líneas 79 a 85) por el canal `mx.segundocerebro.gravity/pantalla_segura`, llamado desde `ProtectorDePantallaAndroid` (`nucleo/seguridad/pantalla_segura.dart`). Se enciende solo mientras hay una pantalla sensible a la vista (`esPantallaSensible`, `app/pantalla_segura.dart`): **toda ruta bajo `/finanzas`** (si el rol ve dinero), «Hoy», la bandeja de avisos, pendientes, Cuidados, Alimentación, la sección reservada de Hábitos, molestias del gimnasio y ubicación de la bicicleta. **No hay forma de apagarlo en el teléfono** (la opción de Privacidad solo aparece en laptop). No lo probé en un teléfono real; el roadmap dice que falta probar `FLAG_SECURE` en dispositivo.

**Windows (laptop).** Sí hay protección: `nucleo/seguridad/protector_windows.dart` usa `SetWindowDisplayAffinity` con `WDA_EXCLUDEFROMCAPTURE` (y `WDA_MONITOR` de respaldo en Windows viejo), conectado en `app/arranque.dart` (líneas 417 a 423). Está **activa por omisión** y se aplica a **todas las pantallas de Finanzas** (la ruta completa, no pantallas sueltas), más Hoy, avisos, pendientes y los otros módulos de la lista de arriba. Es de **toda la ventana**: no hay excepciones por pantalla dentro de Finanzas.

**¿Puede el dueño hacer recortes o capturas en la laptop? Sí, con un paso:** *Ajustes › Privacidad › «Bloquear capturas de pantalla»* (`modulos/ajustes/privacidad/pantalla_privacidad.dart`, interruptor `privacidad-capturas`, solo en laptop). Apagado, ninguna pantalla se protege (también quedaría sin protección la vista temporal de Papá, porque el apagado es global: `habilitado: () => ref.read(capturasBloqueadasProvider)`). Se guarda en el almacén seguro del equipo.

**Qué lo impide con el bloqueo activo:** cada ruta `/finanzas/*` (Tablero, Semana, Ingresos, Compromisos, Categorías, Ajustes de Finanzas, Importar, Conciliación, Fase 2 y el resto de la lista del enum) y también Hoy. Las pantallas de Ajustes **fuera** de Finanzas (Privacidad, Notificaciones) **no** están protegidas, por eso el interruptor se puede usar y fotografiar sin problema.

**Lo que no pude comprobar:** que el bloqueo funcione en una Windows real. El roadmap lo reconoce como pendiente (W1 y «protector de capturas sin probar en Windows real»). Tampoco sé en qué versión de Windows está la laptop del dueño.

**Hueco de uso:** no existe un «modo captura segura» (apagado temporal que se vuelve a activar solo, o captura con montos ocultos). `BotonMontos` oculta cifras en pantalla pero, con el bloqueo activo, la captura sale negra de todos modos. Propuesta chica: al apagar, que se rearme solo en N minutos o al salir de la pantalla de Finanzas, y avisar «las capturas incluyen dinero».

### 6.2 Cosas marcadas como hechas en `ROADMAP.md` que no están (o no del todo) en pantalla

1. **Fase 2, «alertas y avisos (D20: catálogo cerrado…)»** y la API (`operaciones.g.dart`, descripción de `fin_emitir_aviso`, que dice que la app emite `protegido_riesgo`, `partida_100`, `partida_80`…): el catálogo y los textos existen, pero **la app solo emite `flujo_negativo` y `abono_bajo_minimo`** (`paquetes/finanzas_dominio/lib/src/avisos_app.dart`, `avisosPorEmitir`; `casos_uso/emisor_avisos.dart`). Una partida al 80 % o al 100 % **no genera aviso**; solo cambia el color en la pantalla. La documentación de la API describe más de lo que el código hace. Sin ejecutar nada: lo concluyo por lectura y búsqueda (no hay otro uso de `partida80`/`partida100` fuera del catálogo).
2. **Fase 1, «propuestas de recorte»** (spec 2.1 y roadmap): existen como **lista de texto** en la Revisión semanal; no hay acción que aplique el recorte.
3. **Roadmap, fila Fase 8, bloque 3 («bienes y previsión»)** y la línea 172 del roadmap («bienes y previsión» en lo que falta): lo construido es *Capturar bien* y *Capturar previsión* (seguro, pensión, otro, con valor a mano). **No es la previsión de 5.6 ter** (sobres de refrendo, predial, agua, seguro). Los specs de la Fase 1 y 2 dicen «Previsión (sobres 5.6 ter): Fase 8+» y no consta que se haya hecho; el nombre repetido puede hacer creer que sí.
4. **Fase 1, «Flujo: calendario de 4 a 8 semanas» y «Horizonte de 13 semanas» de ocurrencias** (spec, tabla de datos): el flujo existe en Semana; el calendario de **compromisos** a 13 semanas no tiene pantalla (Vencimientos son 8 semanas y solo deudas/tarjetas/MSI).
5. **Fase 1, «Compromisos y deudas» como pantalla de configuración**: el spec dice «Nuevo compromiso» como acción, y eso hay; pero no hay edición ni baja (ver fila de compromisos).
6. **Cerrados «en lo técnico»** con pendientes que ya reconoce el roadmap y que no son nuevos: medición en el Galaxy A52, `flutter build` de Windows/Android, `FLAG_SECURE` y el protector de Windows en dispositivo real. No los revisé.

No encontré en esta auditoría pantallas del diseño de Finanzas que estén en el menú y vacías o rotas; tampoco ejecuté nada para comprobar que abran.

## 7. Limitaciones de esta auditoría

- Solo lectura con Grep/Read; ninguna prueba, `flutter analyze` ni ejecución. Sin verificar en conjunto.
- «No existe» se basa en búsquedas de texto en `app/lib` y `paquetes/finanzas_dominio/lib` con varios términos (en español); un nombre distinto podría haberse escapado.
- No revisé la versión de tablet ni las pantallas de teléfono más allá de su lista de rutas (`pantallas_telefono.dart`, `fase2_telefono.dart`): el teléfono tiene Semana, Movimientos, Deudas, Fugas, Ahorro, Vencimientos y Reportes, y ninguna pantalla de configuración del presupuesto (decisión D4).
- No abrí el servidor (SQL/RLS) ni confirmé qué parte de `fin_ocurrencias` se usa de verdad en la app.
