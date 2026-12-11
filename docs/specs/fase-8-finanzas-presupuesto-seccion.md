# Finanzas · sección «Presupuesto» (laptop): sobres de pagos grandes, grupos de compromisos, mes real, hoy e imprevistos

> Borrador v1 (11/dic/2026) para aprobación del dueño. **Solo especificación:** no hay código ni migraciones en esta tanda.
>
> **Cifras.** Todo número sale del diseño (`docs/modulos/finanzas/ESTRUCTURA_APP_PRESUPUESTO_SEMANAL.md`, secciones 4, 5.6 bis y 5.6 ter, montos ilustrativos del propio diseño) o se calcula con ellos y se marca «(derivado)». Lo que no sale del diseño se marca **«(inventado)»**. No hay datos reales ni cuentas, comercios o nombres de personas.
>
> **Base:** `docs/revisiones/fase-8-finanzas-pantallas-vs-diseno.md` (partes A y B), `docs/specs/fase-8-finanzas-presupuesto-edicion.md` (ya construida: editar, pausar y dar de baja; recortes; avisos 80/100) y la entrada de `docs/DECISIONES.md` «Presupuesto en la laptop, decisiones del dueño (12/dic/2026)».

## 1. Decisiones del dueño que esta especificación aterriza

| # | Decisión | Dónde se resuelve |
|---|---|---|
| 1 | Sección **«Presupuesto»** en el menú de la laptop, después de Semana, con los pasos en orden; el Asistente de arranque queda dentro como «Primera vez» | Sección 5 |
| 2 | **Sobres de pagos grandes** con las tablas del diseño 5.6 ter: `fin_gastos_previsibles` y `fin_sobres_prevision` | Secciones 3.2, 3.3, 4.2 y 8 |
| 3 | **Grupo** propio en el compromiso (vivienda y servicios, suscripciones, seguros, otro) | Secciones 3.1 y 4.1 |
| 4 | **Presupuesto del mes real** por calendario; la app conoce **hoy** y muestra plan del mes, de la semana y del día | Secciones 4.5, 4.6 y 5.3 |
| 5 | **50/30/20 y base cero: fuera de alcance** | Sección 2.2 |
| 6 | **Imprevistos**: partida propia dentro de las variables | Secciones 3.4 y 4.4 |

Ya construido y que esta especificación **no repite**: baja, pausa y edición de compromisos, ingresos y sobres; «Aplicar recortes» y «Deshacer»; avisos `partida_80` y `partida_100` (`fase-8-finanzas-presupuesto-edicion.md`). La sección «Presupuesto» los **reutiliza** (mismos diálogos y mismo servicio).

## 2. Alcance

### 2.1 Entra

1. Nueva sección `presupuesto` en `SeccionFinanzas` (ruta `/finanzas/presupuesto`), solo laptop (D4), con cuatro pestañas: **Hoy**, **Armar**, **Mes** y **Calendario** (13 semanas).
2. **Armar** reúne, en orden y con estado «Listo / Falta / Revisa»: Ingresos, Compromisos fijos (por grupo), Sobres de pagos grandes, Partidas variables (con semáforo 80/100 e Imprevistos), Deudas, Remanente y ahorro, y el resumen con **«Lo que falta»** y **«Activar semana»**.
3. **Sobres de pagos grandes** (5.6 ter): gasto previsible, aportación semanal, saldo apartado, «vence en X semanas», aviso «el sobre no alcanza», pagar desde el sobre sin restar dos veces. Pruebas P1 a P9.
4. **Grupo** del compromiso, con total por grupo.
5. **Mes real** por calendario y **plan de hoy** (día, semana, mes).
6. **Calendario de 13 semanas** como pestaña.
7. **Imprevistos** como sobre variable propio.
8. «Primera vez»: el Asistente de arranque existente, dentro de Armar. La entrada «Asistente de arranque» sale del menú; la ruta `/finanzas/arranque` redirige a `/finanzas/presupuesto?primera=1` para que no se rompan enlaces ni la orden de voz.

### 2.2 No entra (queda explícito)

- **Métodos 50/30/20 y base cero** (5.6): el método único sigue siendo «sobres por categoría» (`fin_semanas.metodo = 'sobres'`). No se agrega selector de método. (Decisión recomendada, sin respuesta expresa del dueño: ver pregunta 14.)
- **Presupuesto mensual capturable.** El mes se **calcula** (4.5); no se teclean montos mensuales.
- **Sugerencias por bien** (vehículo y casa, 5.6 quater): el gasto previsible tiene `bien_id` opcional para ligarlo a mano, pero la ficha del bien y sus partidas sugeridas son otra tanda.
- **Parcialidades, MSI o descuento por pago anticipado** de un gasto previsible: el aviso «no cabe» ofrece las opciones del diseño como **texto**; ninguna se automatiza ni se asume un descuento (regla de oro: no inventar).
- La pregunta «¿era previsible?» al **capturar** un gasto (5.6 ter, punto 4) y la sugerencia al capturar: solo se entrega la **sugerencia P7 dentro de Presupuesto** (4.4).
- Editar presupuesto en el teléfono (D4); la tablet de la casa; la vista temporal de Papá para el familiar (D24).
- Voz y IA: el dinero **nunca** va a la IA en la nube ni a las bocinas (D3, D6). La voz solo **navega** («abre presupuesto»), sin cifras.
- Cola sin conexión para configurar el presupuesto: igual que el resto de las pantallas de configuración, se edita con conexión (la lectura usa la copia local de Finanzas, regla 67 de la Fase 1; plataforma confirma).
- Borrados: no hay `DELETE`; todo se da de baja cerrando vigencia o con `activo = false` (igual que la edición ya construida).

## 3. Modelo de datos

Convenciones de la Fase 0: dinero en **centavos** (`bigint`), semana en **lunes**, UUID, libro solo-agregar, `set search_path = ''` en funciones, sin secretos. Las tablas nuevas siguen a `fin_compromisos` en llaves, triggers, bitácora y publicación en tiempo real.

### 3.1 Grupo del compromiso (columna nueva en `fin_compromisos`)

| Aspecto | Propuesta |
|---|---|
| Nombre | `grupo` |
| Tipo | dominio nuevo `public.fin_grupo_compromiso` = `text` con `check (value in ('vivienda_servicios', 'suscripcion', 'seguro', 'otro'))` (igual estilo que `fin_prioridad` y `fin_frecuencia`; agregar un valor después es un `alter domain` sin reescribir la tabla) |
| Nulabilidad y omisión | `not null default 'otro'` |
| Compromisos que ya existen | Quedan en **`otro`** por la propia omisión. **No se adivina** por nombre ni por categoría al migrar (regla de oro). La app **sugiere** (no aplica sola) un grupo cuando la categoría sembrada coincide (por ejemplo la hoja «Streaming y suscripciones» sugiere `suscripcion`) y pide confirmación en un aviso en pantalla «Revisa N compromisos en Otro» |
| Quién lo cambia | Quien administra el libro (misma política `UPDATE` de `fin_compromisos`). El privilegio por columna se amplía con `grupo` en `insert` y `update`; no es columna fija |
| Relación con `tipo` | Ortogonal. `tipo` (`fija` / `reserva`) sigue diciendo cómo cuenta en la cascada; `grupo` solo clasifica para mostrar y sumar. Un seguro puede ser `fija` o `reserva` |
| Importar datos | La hoja «Compromisos» acepta una columna opcional «Grupo»; vacía = `otro` (agente que mantiene el importador; ver sección 14) |
| Por qué una columna y no la categoría | La categoría describe el gasto y puede cambiar por reportes; el grupo es una vista del presupuesto. Dos compromisos de la misma categoría pueden estar en grupos distintos y una categoría de nivel 1 no obliga a agrupar |

**Cómo se muestra el total por grupo** (paso 2 de Armar y, en lectura, Semana). Una fila por grupo, ordenada vivienda y servicios, suscripciones, seguros, otro; grupo vacío no se dibuja. Columnas:

| Columna | Qué es |
|---|---|
| **Cada semana** | Σ de los equivalentes semanales (sección 4 del diseño), cada uno redondeado como hoy en `armarPlanSemanal` |
| **Al mes (promedio)** | Σ del **equivalente mensual de cada compromiso** = `monto × pagos al año ÷ 12`, redondeado por compromiso (por ejemplo bimestral: ÷ 2). Se calcula del monto original, no de «semanal × 52 ÷ 12», para que un compromiso mensual no se vea un centavo menos |
| **En {mes}** | Lo que **cae de verdad** en el mes que se está viendo (ocurrencias con su día y regla de fin de semana, 4.5). Un bimestral puede dar $0.00 un mes y el doble el otro |

Ejemplo, **grupo «Vivienda y servicios» del ejemplo del diseño** (5.6 bis, punto 5): renta $1,846.15 + luz $103.85 + agua $69.23 + internet $92.31 + celular $80.77 = **$2,192.31 por semana**; al mes (promedio): 8,000 + 450 + 300 + 400 + 350 = **$9,500.00**. Con «semanal × 52 ÷ 12» daría $9,500.01: la diferencia de un centavo es redondeo y la prueba tolera un centavo (sección 10). Un compromiso **(inventado)** «Streaming» de $199.00 mensual en `suscripcion`: **$45.92 por semana** y **$199.00 al mes**.

Móvil de 360 dp con letra al 200 %: la tabla se vuelve lista de tarjetas (grupo, y debajo sus tres cifras con etiqueta), nunca columnas que recorten.

### 3.2 `fin_gastos_previsibles` (el gasto que llega, 5.6 ter punto 8)

Es la **definición** del gasto: qué es, cada cuánto vuelve y de dónde sale. Tabla de configuración, no del libro de movimientos.

| Columna | Tipo | Restricciones y notas |
|---|---|---|
| `id` | `uuid` | PK, `gen_random_uuid()` |
| `hogar_id` | `uuid` | `not null`, `references hogares (id)` |
| `libro_id` | `uuid` | `not null`; `foreign key (hogar_id, libro_id) references fin_libros (hogar_id, id)`; `unique (libro_id, id)` (para que las tablas hijas apunten con `libro_id`) |
| `nombre` | `text` | `not null`, `char_length(btrim(nombre)) between 1 and 80`; **sin caracteres invisibles** (misma validación que se aplicó a la tienda de la lista de compras, migración `20261178`) |
| `cuenta_gasto_id` | `uuid` | `not null`; `foreign key (hogar_id, cuenta_gasto_id) references fin_cuentas (hogar_id, id)`; el trigger exige cuenta `de_gasto` (la regla de `fin_cuenta_de_gasto_validar`; backend decide si la reutiliza o escribe una gemela) |
| `categoria_id` | `uuid` | `null`; `foreign key (hogar_id, categoria_id) references fin_categorias (hogar_id, id)` |
| `monto_estimado_centavos` | `bigint` | `not null`, `check (monto_estimado_centavos between 1 and 99999999999)` (tope **(inventado)**, backend lo confirma; evita desbordes de los cálculos) |
| `ciclo_meses` | `smallint` | `null` = pago único; si no, `check (ciclo_meses in (2, 3, 6, 12))` (bimestral, trimestral, semestral, anual; lo mensual es un compromiso, no un previsible) |
| `primer_vencimiento` | `date` | `not null`; ancla calendario del primer ciclo (de ella se derivan los siguientes sin acumular el corrimiento de febrero) |
| `regla_inhabil` | `fin_regla_inhabil` | `not null default 'siguiente_dia_habil'` (5.6 ter: «se mueve al siguiente día hábil») |
| `prioridad` | `fin_prioridad` | `not null default 'necesario'` |
| `protegida` | `boolean` | `not null default false` |
| `sobrante_a` | `text` | `not null default 'siguiente_ciclo' check (sobrante_a in ('siguiente_ciclo', 'remanente'))` (5.6 ter: «a elección»; ver pregunta 2) |
| `bien_id` | `uuid` | `null`; `foreign key (libro_id, bien_id) references fin_bienes (libro_id, id)` (la tabla `fin_bienes` ya existe, migración `20261136`) |
| `activo` | `boolean` | `not null default true` |
| `creado_por` | `uuid` | `not null default persona_actual() references personas (id)`; lo pone el servidor |
| `creado_en` | `timestamptz` | `not null default now()` |

Índices y restricciones: `fin_gastos_previsibles_libro_idx (libro_id) where activo`; `unique (libro_id, lower(btrim(nombre))) where activo` (evita duplicados al capturar dos veces); `fin_gastos_previsibles_bien_idx (libro_id, bien_id) where bien_id is not null`.

### 3.3 `fin_sobres_prevision` (el sobre de un ciclo)

Un **sobre** es el apartado virtual de **un ciclo** de un gasto. Cuando se paga, el sobre se cierra y nace el del siguiente ciclo. Así el historial de cuánto costó cada ciclo no se pierde y nada se edita hacia atrás.

| Columna | Tipo | Restricciones y notas |
|---|---|---|
| `id` | `uuid` | PK |
| `hogar_id`, `libro_id` | `uuid` | como arriba; `unique (libro_id, id)` |
| `gasto_id` | `uuid` | `not null`; `foreign key (libro_id, gasto_id) references fin_gastos_previsibles (libro_id, id)` |
| `ciclo` | `smallint` | `not null check (ciclo >= 1)`; `unique (gasto_id, ciclo)` |
| `vencimiento` | `date` | `not null`; fecha **nominal** de este ciclo (la fecha ajustada a día hábil se calcula, porque el calendario de días inhábiles cambia) |
| `objetivo_centavos` | `bigint` | `not null check (objetivo_centavos between 1 and 99999999999)`; lo que se quiere tener al vencer. Se copia del monto estimado al nacer y se puede ajustar mientras el sobre esté abierto |
| `apartado_inicial_centavos` | `bigint` | `not null default 0 check (apartado_inicial_centavos >= 0)`; lo que la persona declara que **ya tiene** al crear el sobre o lo que sobró del ciclo anterior; `constraint ... check (apartado_inicial_centavos <= objetivo_centavos)` |
| `cuenta_destino_id` | `uuid` | `null`; `foreign key (hogar_id, cuenta_destino_id) references fin_cuentas (hogar_id, id)`; dónde está el dinero (solo para mostrar «saldo / apartado / disponible real»; no mueve nada) |
| `estado` | `text` | `not null default 'apartando' check (estado in ('apartando', 'pagado', 'cancelado'))`. **«Cubierto» y «No alcanza» no se guardan:** son cálculos (sección 4.2) |
| `pago_movimiento_id` | `uuid` | `null`; `foreign key (hogar_id, pago_movimiento_id) references fin_movimientos (hogar_id, id)`; `unique (pago_movimiento_id)` (un pago liquida un solo sobre); `check ((estado = 'pagado') = (pago_movimiento_id is not null))` |
| `pagado_el` | `date` | `null`; fecha del movimiento al vincular; `check ((estado = 'pagado') = (pagado_el is not null))` |
| `creado_en` | `timestamptz` | `not null default now()` |

Índices: `unique (gasto_id) where estado = 'apartando'` (un solo sobre abierto por gasto); `fin_sobres_prevision_libro_idx (libro_id, vencimiento) where estado = 'apartando'`.

**Lo que NO se guarda (decisión propuesta, difiere en una línea de 5.6 ter punto 8):** el **saldo apartado** y la **aportación semanal**. El diseño los lista como campos de `SobrePrevision`, pero el propio diseño dice (5.6 bis, punto 11) que «los saldos no se guardan como campos editables: se calculan». Se calculan en dominio a partir de `apartado_inicial_centavos` y de las **partidas de las semanas cerradas** (sección 4.2). Lo que sí queda guardado y no se reescribe es la **foto de cada semana** (`fin_partidas_semana.asignado` de su partida de reserva). Ver pregunta 8.

**Dónde vive la aportación en el plan.** Se agrega el origen `'prevision'` a `fin_partidas_semana` (con `tipo = 'reserva'`, `origen_id` = id del sobre): es un compromiso del presupuesto (egreso tipo 1) **desde el primer día, aun con deuda** (5.6 ter punto 2). Se agrega el origen `'prevision'` a `fin_ocurrencias` **solo para el vencimiento** (una fila por sobre, en su fecha ajustada, `monto_esperado = objetivo`), no para cada aportación semanal: son 52 filas por sobre y por año sin información nueva. **Esto difiere de 5.6 ter punto 8** («la aportación genera una Ocurrencia de origen reserva»); ver pregunta 8.

### 3.4 Imprevistos (columna nueva en `fin_sobres`)

La partida «Imprevistos» es un **sobre variable normal** con un rol: no hay tabla nueva.

| Aspecto | Propuesta |
|---|---|
| Columna | `fin_sobres.rol text not null default 'normal' check (rol in ('normal', 'imprevistos'))` |
| Un solo sobre de imprevistos por libro | `create unique index fin_sobres_imprevistos_uno on fin_sobres (libro_id) where rol = 'imprevistos' and activo` |
| Arrastre | `modo_arrastre = 'al_remanente'` obligatorio para el rol (5.6 ter punto 4: lo no gastado **vuelve al remanente**; con deuda, a deuda). Un `check ((rol = 'normal') or (modo_arrastre = 'al_remanente'))` |
| Categoría | Nivel 1 «Imprevistos» (la ligadura de un sobre es a nivel 1). **No existe hoy** en el árbol sembrado; la app la **crea con confirmación** al activar Imprevistos (no se siembra en la migración, para no tocar hogares existentes) |
| Monto inicial | **2 % del ingreso semanal** (5.6 ter punto 4), redondeado al centavo, y editable. A las 8 semanas con datos, la app **propone** el promedio real de las últimas 8 semanas (no lo aplica sola) |
| Recortes | Se **excluye** de `recortesAplicables` y de «Sugerir hasta el techo» (es el colchón; recortarlo contradice su razón de ser). Sigue siendo editable a mano |
| Grants | `rol` entra a `insert` y `update` de `fin_sobres` (quien administra) |

Ejemplo con el ingreso del diseño: 2 % de $7,384.62 = **$147.69 por semana** (derivado). Ver efecto en el techo en 4.4.

## 4. Reglas de cálculo y ejemplos

Todas viven en `paquetes/finanzas_dominio` (Dart puro, centavos, sin reloj propio: reciben **`hoy`** como parámetro). Redondeo: medio hacia arriba al centavo salvo donde se indica «techo».

### 4.1 Grupos

Ver 3.1. La suma de los grupos más los sobres variables, las reservas y los sobres de previsión es el presupuesto de la cascada; la agrupación **no cambia ningún total** (prueba: la suma por grupo es igual al total de compromisos del plan).

### 4.2 Sobres de pagos grandes (5.6 ter)

**Semanas restantes** `n` de un sobre abierto, en la semana de `hoy`: número de lunes desde el lunes de `hoy` hasta el lunes de su **vencimiento ajustado** (siguiente día hábil por defecto; festivos del calendario del hogar), contando ambas semanas. Mínimo 1. El pago llega en la semana `n`; las aportaciones son las semanas 1 a `n` (por eso $1,560 que vencen en la semana 12 dan $130.00 por semana: 12 aportaciones).

**Saldo apartado** `A` = `apartado_inicial_centavos` + Σ `asignado` de las partidas `'prevision'` de este sobre en semanas **cerradas**. La semana en curso suma al cerrarse (el dinero se aparta cuando la semana se vive, no antes). Una semana pasada que nunca se activó **no suma**: el sobre no inventa un ahorro que no se planeó, y la aportación siguiente sube para compensar.

**Aportación semanal** del sobre = `techo_a_centavo((objetivo − A) ÷ n)`; en la última semana (`n = 1`) es lo que falta (`objetivo − A`), nunca más que eso. Con `A >= objetivo` es 0 y el sobre está «cubierto».

**Después de pagar** (ciclo siguiente): `objetivo = monto_estimado`, `apartado_inicial` = 0 o el sobrante (según `sobrante_a`), vencimiento = `primer_vencimiento` + `ciclo × ciclo_meses` meses, y la aportación es el mismo cociente sobre sus semanas. Con un ciclo de 52 semanas es `monto ÷ 52` (régimen); si el calendario da 53, es `monto ÷ 53`, un poco menos, y el total del ciclo sigue siendo el objetivo exacto (prueba, riesgo 4).

**Estado derivado**

| Estado | Condición |
|---|---|
| Cubierto | `A >= objetivo` |
| Apartando | Hay aportación y es **igual o menor** a la partida de la semana en curso ya activada |
| **No alcanza** | La aportación necesaria **supera** la partida de la semana en curso (el monto subió, la fecha se acercó o se omitió una semana), o el pago llegó y `A < objetivo` |
| Vencido sin pagar | El vencimiento ajustado ya pasó y el sobre sigue `apartando` (se avisa en «Lo que falta») |

**Pagar desde el sobre** (P4). Se registra un gasto normal (el libro no cambia de reglas) y se **vincula** al sobre con `fin_prevision_vincular_pago`. Efecto en el plan: el gasto devengado de la partida de reserva de esa semana es `asignado + (pagado − saldo apartado)` (la misma fórmula `gastoDevengado` de hoy, con `esperado = saldo apartado`). Si se pagó exactamente lo apartado, la diferencia es 0 y **no se resta dos veces** del presupuesto de la semana; si se pagó más, la diferencia cae en el sobregasto de la semana y se absorbe por la regla de 5.6 bis (remanente, luego abono planeado; nunca gastos protegidos); si se pagó menos, la diferencia sigue `sobrante_a`. En la **vista de flujo** el pago aparece completo en la semana en que ocurrió. El gasto **no** se cuenta además contra los sobres variables de su categoría.

**Aviso «el sobre no alcanza»** (P6). Cuando se edita el monto o la fecha de un sobre abierto, o al abrir la sección, si el estado derivado es «No alcanza», se muestra la **nueva aportación**, la diferencia y las opciones del diseño en texto: mover la fecha de pago si el trámite lo permite, parcialidades o MSI si el proveedor los ofrece, recortar una categoría (abre el recorte existente), o cubrir con el remanente. Ninguna se aplica sola (la app propone, el usuario confirma). Lo que se edita rige **desde la semana siguiente** si la actual está activada (misma regla que ya usan compromisos y sobres: su plan es una foto).

**Cuenta de previsión, «disponible real».** Para cada cuenta usada como `cuenta_destino_id`: *saldo* (del libro), *apartado* (Σ `A` de sus sobres abiertos) y *disponible real* = saldo − apartado. Se muestra en el paso 3 de Armar; la columna en la pantalla Cuentas queda como propuesta posterior (pregunta 13).

**Ejemplo (derivado del diseño, 5.6 ter punto 2).** Semana 1, nada apartado (los cuatro gastos son **ilustrativos** del diseño):

| Gasto | Monto | Vence en la semana | Aportación semanal, primer ciclo | Después |
|---|---|---|---|---|
| Predial | $1,560 | 12 | $130.00 (156,000 ÷ 12) | $30.00 |
| Agua potable | $780 | 8 | $97.50 (78,000 ÷ 8) | $15.00 |
| Refrendo | $1,300 | 20 | $65.00 (130,000 ÷ 20) | $25.00 |
| Seguro | $6,240 | 30 | $208.00 (624,000 ÷ 30) | $120.00 |

Totales por semana: 1 a 8 = **$500.50**; 9 a 12 = **$418.00**; 13 a 20 = $318.00; 21 a 30 = $278.00; 31 en adelante = **$190.00**, es decir **$9,880 al año**. Todas las divisiones son exactas en centavos.

**Combinado con la cascada del diseño (ejemplo derivado e ilustrativo).** Si en el ejemplo de 5.6 bis se quita la reserva de $30.00 («placas y predial») y se agregan los cuatro sobres: presupuesto = 5,472.31 − 30.00 + 500.50 = **$5,942.81** las semanas 1 a 8, y 5,472.31 − 30.00 + 190.00 = **$5,632.31** en régimen. El techo del ejemplo es $5,515.39, así que **en ambos casos el presupuesto pasa del techo** (por $427.42 y $116.92), y el remanente del régimen queda en **$1,360.00** (18.42 %) en lugar de $1,520.00. Ese es justo el caso en que «Lo que falta» propone recortes. El primer año cuesta más y la app lo dice así.

### 4.3 Vencimiento ajustado (P5)

Se usa `ajustarADiaHabil` con la `regla_inhabil` del gasto. **Ejemplo (fechas inventadas, montos del diseño):** semana 1 = lunes 4/ene/2027; el predial de $1,560 vence el sábado 27/mar/2027 (semana 12 por su fecha) y pasa al lunes 29/mar (semana 13): la aportación es 156,000 ÷ 13 = **$120.00**, no $130.00. Un cambio en el calendario de días inhábiles recalcula sin tocar la tabla.

### 4.4 Imprevistos (clase C)

- **Monto inicial** = `redondear(ingreso_semanal × 2 %)`.
- **Absorción** (5.6 ter punto 4 y 5.6 bis 6): primero la partida Imprevistos, luego el remanente, luego el abono planeado, al final el déficit. El mecanismo ya existe en el cierre; Imprevistos entra como un sobre variable más.
- **Lo no gastado** al cierre vuelve al remanente (`modo_arrastre = 'al_remanente'`) y, con deuda, el remanente se propone como abono extra (P9).
- **Imprevisto grande** (P8): un gasto de la categoría Imprevistos cuyo monto es **mayor que 4 veces** la partida (4 es el valor por defecto del diseño, editable en Ajustes de Finanzas). **Sin deuda** con costo, la app **propone** tomar el monto del fondo de emergencia con el diálogo existente de «Retiro de emergencia» (que pide motivo) y recalcula la reposición con la función ya construida de `ahorro.dart`. **Con deuda** no hay fondo de emergencia todavía (5.6 ter), así que se absorbe por la cascada. Nunca mueve dinero sola (5.6 bis, regla 6).
- **Sugerencia de volverlo previsible** (P7): si un gasto **no programado** (sin compromiso ni sobre de previsión ligado) se repite en el **mismo mes del año siguiente**, misma categoría y monto parecido (±20 % **(inventado)**, pregunta 10), la app sugiere crear un gasto previsible con esos datos. Se muestra como una tarjeta en el paso 3 de Armar; descartarla se recuerda por libro en el almacén local de preferencias (no es un dato financiero).

**Ejemplo (derivado).** Partida: $147.69; el umbral de «grande» es 4 × 147.69 = $590.76; un imprevisto de $590.76 **no** es grande y uno de $590.77 sí. Con el plan de 5.6 bis, agregar Imprevistos de $147.69 lleva el presupuesto a 5,472.31 + 147.69 = **$5,620.00**, que pasa del techo ($5,515.39) por **$104.61** y deja el remanente en **$1,372.31** (18.58 %); si la semana no hay imprevistos, el sobrante de $147.69 vuelve y el remanente real es **$1,520.00** (20.58 %), el del diseño.

### 4.5 Presupuesto del mes real

El mes es el **mes calendario**. La semana sigue siendo la unidad del plan (D1, sección 4 del diseño); el mes **suma** lo que cae dentro de él con estas reglas:

| Línea | Regla |
|---|---|
| **Ingreso del mes** | Σ de las ocurrencias de ingresos **seguros y probables** con fecha **ajustada** (día de pago más la regla de fin de semana o festivo) dentro del mes. Los inciertos van aparte como «potencial» (5.1) |
| **Compromisos fijos** | Σ de las ocurrencias de compromisos de `tipo = 'fija'` con fecha ajustada dentro del mes, por su monto esperado |
| **Reservas y sobres de previsión** | Devengado: Σ por semana de su aportación (o de su equivalente semanal si la semana no está activada) × días de esa semana dentro del mes ÷ 7. El **pago** del vencimiento no se cuenta aquí (ya salió del sobre) y se ve en el calendario |
| **Variables** | Σ por semana del monto semanal de cada sobre × días de la semana dentro del mes ÷ 7 |
| **Deuda** | Σ de las ocurrencias de abonos (incluye mensualidades de MSI) con fecha ajustada dentro del mes |
| **Remanente del mes** | ingreso − presupuesto − deuda, y su porcentaje del ingreso **del mes**. Sin ingreso en el mes, no se calcula el porcentaje (se dice «sin ingreso en este mes») |
| **Gasto real del mes** | Siempre por la fecha de los movimientos (5.6 bis punto 2), sin prorrateos |

**Semana que cruza dos meses.** Se reparte **por días**: la parte del mes anterior es `redondear(monto × días ÷ 7)` y el mes siguiente recibe **el resto**, de modo que **las dos partes suman exactamente el monto de la semana** (nunca se pierde ni se inventa un centavo). La Semana en sí no se parte: sigue siendo una foto de lunes a domingo con una nota «Esta semana cruza de mes: 6 días en octubre, 1 en noviembre». Ejemplo con el sobre de Alimentación del diseño ($1,500.00 por semana; la semana del lunes 26/oct al domingo 1/nov/2026): octubre 1,500 × 6 ÷ 7 = **$1,285.71**; noviembre **$214.29**; suman $1,500.00. Con los variables del diseño ($3,250.00): octubre $2,785.71 y noviembre $464.29.

**Ejemplo de ingreso real contra el promedio.** Ingresos del diseño (Ana $9,000 quincenal los días 15 y último; Alex $14,000 mensual el último día) con la regla «fin de semana pasa al lunes» y el calendario de 2026 (derivado):

| Mes | Pagos que caen | Ingreso del mes | Promedio mensual del diseño |
|---|---|---|---|
| Octubre 2026 | Ana 15/oct. (el pago del 31/oct. pasa al 2/nov.) | **$9,000.00** | $32,000.00 |
| Noviembre 2026 | Ana: lun 2 (del 31/oct.), lun 16 (del dom 15) y lun 30; Alex: lun 2 y lun 30 | **$55,000.00** (3 × 9,000 + 2 × 14,000) | $32,000.00 |
| Diciembre 2026 | Ana: 15 y 31; Alex: 31 | **$32,000.00** | $32,000.00 |

Por eso el mes real y «semana × 52 ÷ 12» **no son lo mismo**, y la pantalla muestra ambos con nombres distintos: «Este mes (calendario real)» y «Promedio mensual (referencia)». El selector «Mes» de la pantalla Semana se **renombra «Mes (promedio)»** para no confundirse.

### 4.6 Hoy: plan del día, de la semana y del mes

`hoy` es la **fecha local del dispositivo** (sin hora), tomada de **un proveedor único** (`Reloj`) que las pruebas sustituyen; se refresca al reanudar la app y a la medianoche. La semana de hoy es la del lunes anterior o igual a hoy.

| Vista | Qué muestra |
|---|---|
| **Día** | (1) Lo que **cae hoy**: pagos de ingreso esperados, compromisos y abonos con fecha ajustada igual a hoy, y vencimientos de sobres de pagos grandes; (2) **ritmo sugerido** por sobre variable = `restante ÷ días que quedan de la semana contando hoy` (redondeo hacia abajo al centavo); es una guía, **no un límite**: el diseño no asigna presupuesto por día. Ejemplo (diseño, pantalla de 5.6 bis punto 10): Alimentación gastado $620 de $1,500 → restante $880; si hoy es jueves quedan 4 días (jue, vie, sáb, dom) → **$220.00**; Transporte $510 de $700 → $190 ÷ 4 = **$47.50** (el día de la semana es **inventado**) |
| **Semana** | La foto de la semana de hoy (cascada, partidas con semáforo, avisos de flujo) y su nota si cruza de mes. Si la semana no está activada: «Esta semana no está activada» con el botón **Activar semana** (solo para quien administra) |
| **Mes** | El resumen del mes de hoy (4.5) con la barra «día X de Y» |

Navegar con ◀ y ▶ cambia de mes o de semana; **Hoy** regresa. Una semana cerrada se ve igual pero sin acciones de edición.

### 4.7 Calendario de 13 semanas

Una fila por semana, desde la de hoy: **entra** (ingresos seguros y probables), **sale** (compromisos fijos, abonos, **pagos de sobres de previsión** en su semana), **neto** y, si ya existe, el saldo proyectado del flujo (`flujoPorSemana` y la alerta de flujo se **reutilizan**). Cada fila se despliega a sus renglones con fecha; un pago que se movió por la regla de fin de semana lo dice («del sáb 31/oct al lun 2/nov»). Los sobres de pagos grandes muestran «vence en X semanas». Las fechas salen de las **definiciones** (calendario de pago de cada ingreso, compromiso, deuda y vencimiento); `fin_ocurrencias` solo aporta el estado «cumplida / omitida» donde ya exista (backend confirma qué parte está poblada hoy). Cada renglón se identifica con **texto e icono**, no solo con color.

## 5. Pantallas y navegación (laptop)

### 5.1 Menú y ruta

`SeccionFinanzas.presupuesto('presupuesto', 'Presupuesto', Icons.account_balance_wallet_outlined)` entre `semana` y `movimientos`. La entrada `arranque` sale del menú. Quien solo **lee** el libro ve la sección completa **en lectura** (sin botones de editar ni «Activar semana»); quien no lee el libro no la ve (el menú ya depende de lo que `fin_puede(libro, 'leer')` permite). Opera sobre el **libro activo** del selector de libros; cambiar de libro recarga.

### 5.2 Armar

Encabezado: libro, «Primera vez» (abre el Asistente de arranque dentro de la pestaña; al terminar vuelve al paso en que se quedó) y una **cascada fija a la derecha** (ingreso − presupuesto − deuda = remanente, techo y meta) que se recalcula al cambiar cualquier paso. Con ancho menor o letra grande la cascada pasa **arriba, plegable**, nunca tapa los pasos.

Lista numerada; cada paso tiene un chip con **icono y texto** («Listo», «Falta», «Revisa»), su total y un botón principal:

| Paso | Muestra | Acciones (quien administra) | Estado |
|---|---|---|---|
| 1. Ingresos | Cada ingreso con equivalente semanal, **ingreso del mes** (4.5), certeza y próximas fechas | Los diálogos ya construidos: nuevo, editar, cambiar neto, pausar, dar de baja | Listo: hay al menos un ingreso seguro o probable. Falta: ninguno. Revisa: solo inciertos, o vigencia que termina pronto |
| 2. Compromisos fijos | **Por grupo** (3.1) con sus tres cifras; dentro, cada compromiso | Nuevo compromiso (con selector de grupo), editar, pausar, dar de baja; cambiar de grupo; aviso «Revisa N compromisos en Otro» | Listo: hay al menos uno. Revisa: sin ninguno (¿ni renta ni servicios?), o con compromisos «Otro» sin revisar |
| 3. Sobres de pagos grandes | Resumen («Aportas $X por semana; en régimen $Y; $Z al año»), tarjetas por sobre: monto, vence (ajustado) y semanas, aportación, barra de avance, estado, cuenta destino; tarjeta de sugerencia P7 | Nuevo gasto previsible, editar monto o fecha, **Pagar desde el sobre**, dar de baja, convertir un compromiso `reserva` en sobre (guiado, uno por uno) | Opcional: nunca «Falta». Revisa: algún sobre «No alcanza», vencido sin pagar o con vencimiento a 4 semanas o menos |
| 4. Partidas variables | Sobres semanales con tope, semáforo 80/100 (umbral de los ajustes), prioridad, protegida, piso; **Imprevistos** marcado y primero | Los diálogos de sobre ya construidos; «Sugerir hasta el techo» (sin tocar Imprevistos); activar Imprevistos (crea la categoría con confirmación) | Listo: hay al menos un sobre. Revisa: rojo en la semana, o Imprevistos sin activar (sugerencia, no obliga) |
| 5. Deudas | Abonos planeados, mínimos, orden del abono extra | Abre las pantallas de deudas ya construidas | Revisa: un abono por debajo del mínimo exigible. Un libro sin deudas está «Listo» |
| 6. Remanente y ahorro | Meta (20 %), ahorro mínimo con deuda, techo, remanente → deuda o ahorro, recortes propuestos | **Aplicar recortes** y **Deshacer** (ya construidos); abrir un sobre desde un recorte | Revisa: remanente por debajo de la meta, o presupuesto sobre el techo («pasa del techo por $X») |
| Resumen | La cascada del plan al estilo del ejemplo de 5.6 bis, **«Lo que falta»** y **Activar semana** | Activar semana (confirmación; igual que hoy) | — |

**«Lo que falta»** es una lista de filas con texto y un botón que **lleva al paso**: sin ingresos; sin compromisos; sin sobres variables; presupuesto sobre el techo (con el monto); sobre de pagos grandes que no alcanza o venció; compromisos en «Otro»; semana sin activar. Con un libro vacío dice, en orden, «Agrega al menos un ingreso» y el resto. Nada inventa datos ni los rellena.

### 5.3 Hoy, Mes y Calendario

- **Hoy:** tres tarjetas (Día, Semana, Mes) de 4.6, con enlaces a Semana y a la pestaña Mes. Es la pestaña inicial cuando ya hay una semana activada; si no, abre en Armar.
- **Mes:** el selector de mes, la cascada del mes (4.5) con dos columnas («Este mes» y «Promedio mensual»), las líneas por grupo y por sobre, y la nota de semanas que cruzan de mes.
- **Calendario:** 4.7.

### 5.4 Estados vacío, cargando y error

| Situación | Qué se ve |
|---|---|
| Libro sin datos | Cada paso dice qué falta y ofrece su botón principal; «Lo que falta» lo resume. Sin ingresos, el cálculo del mes y la cascada muestran «Agrega un ingreso para ver tu plan» en lugar de ceros engañosos |
| Cargando | Esqueletos por paso (no una rueda a pantalla completa); un paso que tarda no bloquea a los demás |
| Error | Mensaje en español, sin códigos, con **Reintentar** (sin reintentos automáticos, regla 67 de la Fase 1). Los errores del servidor se traducen como hoy (`42501` → «No tienes permiso…»; `22023`, `23505`, `55000`, `40001`) |
| Sin conexión | Se muestra la copia local en lectura con la nota «Sin conexión»; los botones de editar se desactivan con su razón |
| Sin permiso | Lectura completa; botones ausentes y la nota «Solo lectura» (no botones deshabilitados sin explicación) |
| Semana cerrada | Se ve, no se edita («La semana está cerrada…», `55000`) |

### 5.5 Teléfono

La sección **no existe** en el teléfono (D4: «la laptop tiene todo lo demás: presupuesto…»). Propuesta chica (etapa 6, pregunta 6): una tarjeta **«Hoy»** en la pantalla Semana del teléfono, solo lectura, con lo que cae hoy y el ritmo por sobre, y para la **pareja** el «resumen del presupuesto (solo lectura)» que D4 ya le da. Sin edición, sin avisos con cifras.

## 6. Roles, permisos y privacidad

| Quién | Qué puede en la sección |
|---|---|
| Quien **administra** el libro (el dueño en el suyo; en libros compartidos, según D19) | Todo: crear, editar, dar de baja, pagar desde el sobre, activar semana (`fin_puede(libro_id, 'administrar')`) |
| Quien **escribe** en el libro | Ver todo; **vincular un pago a un sobre** (lo registra quien captura el gasto) por la RPC; nada más |
| Quien solo **lee** | Ver todo en lectura |
| Albaceas y libro de Papá (D19, D32) | Los permisos del libro; con Papá **desconectado** el servidor no genera avisos de su libro |
| Cuidadora, hermana, familiares, tablet de la casa, vista temporal de Papá (D24) | No ven la sección |
| Pareja con libro personal | No ve el libro (D19); del compartido, lo que su rol permita |

Servidor (RLS, D5): `fin_gastos_previsibles` y `fin_sobres_prevision` con **leer** = `fin_puede(libro_id, 'leer')`, **agregar y editar** = `'administrar'`; sin política de `DELETE`. La vinculación del pago es la única escritura de quien solo escribe y pasa por una RPC `security definer` con comprobación explícita (sección 8.3).

**Privacidad (D3, D6, D20).** El dinero de esta sección **nunca** va a la IA en la nube ni a las bocinas. Los avisos nuevos son de **catálogo cerrado**, sin dígitos, sin «$» y sin nombres de gasto ni cuenta; objeto `libro`; clave con solo ids y fecha. Propuestas de catálogo (máximo 40 caracteres de título; el texto largo es la frase fija que se ve al abrir el aviso):

| Tipo | Título del push | Frase fija en la app | Clave |
|---|---|---|---|
| `sobre_no_alcanza` | «Revisa tus pagos grandes» | «Un pago grande necesita más ahorro cada semana.» | `sobre_no_alcanza:<libro>-<sobre>:<lunes>` |
| `sobre_vence` | «Se acerca un pago grande» | «Un pago grande vence pronto. Revisa si el sobre alcanza.» | `sobre_vence:<libro>-<sobre>:<fecha del aviso>` |

Destinatarios: quienes **administran** el libro. Anticipación del vencimiento: **4 semanas y 1 semana** antes **(inventado, pregunta 5)**, dentro del tope de D20 (3 avisos no críticos al día; sin molestar de 22:00 a 07:00). Ninguno es crítico. La captura de pantalla sigue bloqueada en toda `/finanzas/*` mientras el interruptor de Ajustes › Privacidad esté activo; la sección no agrega excepciones. Los botones «ocultar montos» (`BotonMontos`) cubren las cifras nuevas.

## 7. Accesibilidad

- Todo objetivo táctil o de clic de **48 dp** o más (pasos, chips, botones de tarjeta, flechas de mes).
- **360 dp con letra al 200 %** (regla 67 de la Fase 1): sin desbordes; las tablas de grupo y de calendario pasan a tarjetas apiladas; los botones de diálogo se apilan con *Guardar* arriba de *Cancelar*.
- Los **cuatro estilos** (Futurista, Glass, Bento y Sport): contraste verificado con las pruebas de tema existentes; el semáforo y los estados llevan **icono y texto**, nunca solo color; el esmerilado no se usa bajo cifras.
- Orden de foco = orden de los pasos; las etiquetas de lector de pantalla dicen «Paso 3 de 6, Sobres de pagos grandes, Revisa»; las barras de avance exponen «apartado X de Y» como texto semántico.
- Fechas escritas completas («lunes 2 de noviembre») y moneda en pesos; ninguna decisión depende solo de un gráfico.
