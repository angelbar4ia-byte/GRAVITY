# Fase 8 · Finanzas: conciliar el libro con el estado de cuenta (límite rectificable, movimientos pendientes de aparecer y alerta de «fuera del estado»)

> Borrador v0.1 (10/dic/2026) para aprobación del dueño. **Solo especificación: no hay código, no hay migraciones.** Nace de D36 (P-L7 ampliada): el límite disponible del estado de cuenta se puede rectificar a mano **y** rellenar desde el lector de PDF; se puede agregar un movimiento que aún no aparece en el estado de cuenta; y la app alerta si un movimiento registrado quedó fuera del estado de cuenta. Base: D3 y D6 (el dinero no sale a la IA en la nube ni a las bocinas), D4 (configuración y conciliación en la laptop), D5 y D19 (permisos por libro), D32 (Papá desconectado), D35 (tarjeta al límite), `fase-8-finanzas-limite-y-totales.md` (fórmula de disponible, sección 2.1 y 2.8), `fase-8-finanzas-importar-estado-cuenta.md` (lector de PDF, R13, R14, R19, F3), `fase-1-finanzas.md` (libro solo-agregar, ids estables, reglas 50 y 70) y `fase-2-finanzas.md` (estado de cuenta a mano, regla 12; catálogo de alertas y avisos, sección 4.3.1).
>
> **Todas las cifras, fechas y nombres de este documento son INVENTADOS** («Banco Ejemplo», terminación 0000). Ninguno sale de un estado de cuenta del dueño. La excepción de D35 (compartir estados reales con Claude) no autoriza copiar nada real aquí, ni en pruebas, ni en commits.
>
> **Actualización del 10/dic/2026 (cierre de las respuestas del dueño):** (a) el aviso llega a **todos los que escriben en el libro** de la tarjeta (P-C6, sección 7 y CE29); (b) los títulos del push son discretos y la frase fija solo se ve al abrir el aviso (sección 6.3); (c) una compra rechazada por el límite en el servidor pasa a «Por revisar» en la cola a las 24 horas (caso 18); (d) **las compras a meses (MSI) entran en esta función** (cambia P-C10): sección 13. De (d) **solo está escrita la especificación; no hay código ni migración de MSI todavía**.
>
> Esta función **amplía** la sección 9.2 de la especificación del lector («falta en el banco») y la sección 6.3 (aviso de límite distinto); no las reemplaza. No confundir con `fin_conciliaciones` (la conciliación de **saldo** de una cuenta con ajuste, Fase 1): aquí se concilian **movimientos** contra un estado de cuenta, y esta función **nunca** crea ajustes.

## 1. Qué se pide y qué NO cambia

**Se pide (D36):**

1. Que el «límite disponible» de un estado de cuenta (LDE) se pueda **rectificar a mano** y que el lector de PDF lo **rellene** cuando lo extraiga. Puede ser negativo (sobregiro).
2. Poder **agregar un movimiento que todavía no aparece** en el estado de cuenta actual (una compra reciente que el banco aún no refleja), con una marca clara de «pendiente de aparecer».
3. Una **alerta** cuando un movimiento registrado quedó **fuera** del estado de cuenta.

**No cambia:**

- El **disponible del libro** de D35 (límite − saldo confirmado − compras pendientes − MSI) sigue siendo **la única cifra que decide un bloqueo**. El LDE, rectificado o leído, es **referencia** (R13 del lector, caso u de la sección 2.3 de límite-y-totales). Nada de esta función desbloquea ni bloquea una compra.
- **Libro solo-agregar.** Nada se edita ni se borra: rectificar es **agregar** un registro más reciente; conciliar es **agregar** un vínculo; corregir un movimiento es anulación con contraasiento (con motivo de 3 caracteres visibles, regla 70).
- **Dinero en centavos**, enteros, con signo donde el dato lo admite; sin `double`.
- **Sin datos de más:** ni el PDF, ni su texto, ni descripciones de comercios, ni el nombre del archivo se guardan (R4, R5, R19 del lector).
- **Sin IA y sin voz con cifras (D3, D6):** todo se calcula en el dispositivo o en funciones del servidor que no leen texto; ninguna herramienta de GRAVITY lo expone; los avisos al teléfono **no llevan importes ni comercios**.

## 2. Vocabulario

| Término | Significado |
|---|---|
| **Corte `C`** | Fecha de corte de un estado de cuenta de una tarjeta. **Periodo** = (corte anterior, `C`]. Si no hay corte anterior capturado y el estado no trae «desde» (captura a mano), **el periodo es desconocido** y no se concilia (caso límite 1) |
| **LDE** | `limite_disponible_centavos` del registro vigente de ese corte (más reciente por `registrado_en`, regla 12 de la Fase 2). Entero con signo |
| **Movimiento comparable** | Movimiento **activo** (no anulado ni contraasiento) de la cuenta de la tarjeta, **confirmado**, de tipo: compra (`gasto` con origen la tarjeta), pago o transferencia **hacia** la tarjeta, o reembolso. **No comparables:** apertura o saldo inicial; anulaciones y su original; cargos del banco (intereses, comisiones, IVA: tienen su aviso de duplicado, R14); lo que nació de un estado de cuenta (`via = 'importacion'`, ya viene de él); movimientos pendientes de confirmar (5.0 ter). **Las compras a MSI no son un movimiento** (su origen es la cuenta propia del MSI): entran como **elemento propio** (sección 13), no por esta definición |
| **Línea del estado** | Una fila de B3 (fecha, importe con signo). Solo existe **en memoria** durante la conciliación con PDF (F3) |
| **Vínculo** | Registro solo-agregar que dice qué pasó con un movimiento frente a un corte (sección 5.1). Es lo único que se guarda de la conciliación |
| **Gracia `g`** | 3 días (igual a la tolerancia de compras). Un movimiento con fecha `> C − g` (es decir, los días `C−2`, `C−1` y `C`) puede publicarse legítimamente **después** del corte: no se espera en este estado |
| **Pendiente de aparecer** | Un movimiento comparable que **todavía no tiene por qué estar** en el estado de cuenta vigente (sección 4.2) |
| **Elemento MSI** | Una compra a meses (`Msi`) ligada a la tarjeta, comparada **como un todo** con su fila de la tabla de compras a meses del estado (B4); no es un movimiento (sección 13) |

## 3. Parte 1 · El límite disponible del estado de cuenta (LDE)

### 3.1 Dos vías, un solo dato

| Vía | Cuándo | Quién | Qué queda guardado |
|---|---|---|---|
| **Lector de PDF** (F1 del lector) | Al guardar el corte desde la vista previa | Quien escribe en el libro (R1 del lector) | `limite_disponible_centavos` con signo, `limite_disponible_origen = 'pdf'`, `via = 'pdf'` |
| **A mano** | Al capturar el estado (regla 9 de la Fase 2) **o después**, desde la ficha de la tarjeta › Estados de cuenta › **Rectificar límite disponible** | Quien escribe en el libro | `limite_disponible_origen = 'manual'` |

Ninguna vía es obligatoria: el campo es opcional («No viene en este estado», R10 del lector) y nunca se rellena con un cálculo propio.

### 3.2 Rectificar (solo agregar)

1. **Rectificar = agregar un registro nuevo del mismo corte** con todos los demás campos copiados del vigente, el LDE nuevo, `limite_disponible_origen = 'manual'` y `rectifica_a` apuntando al registro anterior. Pasa a ser el vigente (regla 12). El anterior **no se toca** y queda en el historial («Leído del PDF: $6,500.00 · Rectificado a mano: $6,050.00, 16/ene, por quien lo hizo»).
2. **Id estable:** UUID v5 de `estado-cuenta:<deudaId>:<fechaCorte>:<huella>`, donde la huella incluye el LDE (mismo valor dos veces = mismo id = no hace nada; otro valor = corrección). Reenviar desde la cola o repetir el clic no duplica.
3. **Validaciones:** entero en centavos, **con signo** (el sobregiro es legítimo); el campo acepta `-120.00` y `(120.00)`; texto basura, dos signos o `1.234,56` se rechazan (mismo analizador del lector). Un valor **mayor que el límite de crédito** (del PDF o de la ficha) es **advertencia**, no bloqueo (puede haber saldo a favor).
4. **Aviso de cuadre (no puerta).** Si el estado vigente trae los datos del PDF (límite de crédito y uso de la línea), el diálogo muestra «Según el estado: límite − uso = $X. Tú pones $Y» y pide marcar «Confirmo que es lo que dice mi estado de cuenta» cuando difieren. Es lo que permite corregir una lectura equivocada sin que la puerta C8 (que bloquea la **importación**, R9) se vuelva a aplicar a una rectificación humana.
5. **Efecto cero en el libro:** rectificar no cambia el límite de la ficha, no cambia el disponible de D35 y no cambia ningún bloqueo. Para cambiar el límite de la tarjeta sigue existiendo **solo** la ficha (D35, y solo en la laptop, D4).
6. **Dónde:** laptop. En el teléfono la rectificación no existe (D4); el LDE se ve como referencia.
7. **Libro de Papá (D32):** solo con el módulo conectado y pidiendo el motivo de 3 caracteres visibles, por coherencia con la regla 50 (pregunta P-C7).
8. **Necesita señal**, como la captura manual del estado de cuenta (no va por la cola sin conexión).

### 3.3 Cómo se usa el LDE (referencia)

- **Disponible estimado por el estado** (`LDE_aj`, nueva referencia de la ficha, sin efecto sobre bloqueos):

  `LDE_aj = LDE − Σ(compras y cargos del libro que no están en ese estado) + Σ(pagos y reembolsos del libro que no están en ese estado)`

  donde «no están en ese estado» = los movimientos comparables que **no tienen vínculo `conciliado` con ese corte** y cuya fecha es posterior al corte, o que están en espera o fuera. Cada movimiento cae en **exactamente uno** de dos grupos (ya está dentro del LDE, o se resta/suma aparte), así que nunca se cuenta dos veces. Se muestra en la ficha como «Según tu estado de cuenta, ajustado con lo que registraste después» y con el aviso de siempre: el libro manda.
- **Diferencia explicada.** En la vista de conciliación se muestra `Δ = LDE − (disponible del libro al corte)` y debajo cómo se explica: `Δ = Σ(libro que no sale en el estado) − Σ(estado que no está en el libro) ± diferencias de importe`. Si queda un residuo sin explicar, se dice «Quedan $X sin explicar (MSI, cargos del banco o pagos en tránsito)» y no se inventa una causa (hipótesis R-5 del lector, a verificar en F0).
- **Sobregiro:** un LDE negativo se muestra con signo como referencia («Según el estado, la tarjeta está $120.00 sobre el límite»); las pantallas de D35 siguen mostrando `máximo(0, disponible)`.

## 4. Parte 2 · Movimientos que todavía no aparecen en el estado

### 4.1 Cómo se agrega

Un movimiento «que el banco aún no refleja» **es un movimiento normal del libro**: ya cuenta en el disponible de D35 desde que se registra (si no, se podría gastar dos veces el mismo límite). Lo que cambia es su **estado de conciliación**.

- **Camino normal (teléfono y laptop):** registrar el gasto como siempre (menos de 10 s, sin pasos extra). Si su fecha es posterior al corte del estado vigente, **ya es «pendiente de aparecer» sin marcar nada** (estado derivado, `posterior_al_corte`).
- **Camino desde la conciliación (laptop):** en la vista de conciliación de un corte, el botón **«Agregar un movimiento que aún no sale en este estado»** abre el diálogo de movimiento ya con la tarjeta elegida y una fecha **anterior o igual al corte** permitida (una compra del 12/ene que el banco publicará después del corte del 14/ene). Al guardar se crean, en el mismo lote, el movimiento y un vínculo `en_espera` con `como = 'marcado_por_persona'`.
- Pasa por **todas** las reglas de siempre: permiso del libro, reglas del libro, **límite de D35** (sin excepción: si excede lo disponible se bloquea con el mensaje de D35 y «Registrar pago»; pregunta P-C1) y, en el servidor, el disparador de D36.
- **No se pide descripción nueva:** comercio (D30), categoría e importe son los del movimiento.

### 4.2 Estados de un movimiento comparable frente a un corte

```
registrado ─► [fecha > C − g] ─► en_espera ─┐  (posterior al corte, en gracia o marcado a mano)
        │                                   ├─► conciliado   (apareció)
        └─► [fecha ≤ C − g] ─► se compara ──┤
                                            └─► fuera ─► resuelto (ya apareció / error mío / anulado / revisado)
```

| Estado | Cuándo | ¿Alerta? |
|---|---|---|
| `en_espera` (pendiente de aparecer) | Fecha > `C − g`, o marcado a mano, y **aún no hay un estado posterior que lo cubra** (o hay, pero su gracia no ha vencido) | **No** |
| `conciliado` | Emparejado con una línea del estado (auto o a mano), o marcado «sí sale» en la lista manual, o nacido del estado de cuenta | No |
| `fuera` | Fecha ≤ `C − g` y **sin** pareja en el estado de ese corte; o estaba en espera y el estado siguiente (corte `C2`) ya lo cubre en su periodo y tampoco lo trae | **Sí** (sección 6) |
| `resuelto` | La persona lo cerró: *ya apareció*, *error mío* (anulado), *revisado, está bien* (con una línea de explicación opcional) | No |

**Cuándo deja de ser «pendiente de aparecer»:**

1. **Aparece** en el siguiente estado (auto en F3, o a mano) → `conciliado` (con el corte donde salió).
2. **Llega el siguiente estado** y no está → `fuera` contra ese corte (alerta).
3. **Si el siguiente estado no se ha cargado**, la espera termina a los **45 días de la fecha del movimiento** (tope; evita pendientes eternos): pasa a «por revisar» en la app **sin aviso al teléfono** (el aviso lo da la conciliación pendiente del estado, que ya existe en el catálogo de la Fase 2).
4. **Se anula** el movimiento → sale de lo comparable (nunca alerta).

### 4.3 La fórmula de disponible, con un ejemplo

Tarjeta con límite $20,000.00 (2,000,000). Estado con corte 14/ene/2027 y LDE $6,500.00 (650,000). Después del corte el libro tiene: compra del 16/ene $400.00, compra del 18/ene $250.50 y un abono del 17/ene de $1,000.00.

- **Disponible de D35 (libro):** ya incluye las tres cosas (se registraron). Es el que bloquea.
- **LDE ajustado:** 650,000 − 40,000 − 25,050 + 100,000 = **684,950** ($6,849.50). Es solo referencia.
- Si el estado siguiente (corte 14/feb) trae la compra del 16/ene, esa compra pasa a `conciliado`, deja de restarse aparte y ya está dentro del LDE nuevo: no se cuenta dos veces.

## 5. Parte 3 · Emparejar el libro contra el estado

### 5.1 Qué se guarda (propuesta para backend, sin migración en este bloque)

Tabla **solo-agregar** `fin_vinculos_estado_cuenta` (nombre propuesto), con las mismas políticas de lectura y escritura por libro que `fin_movimientos` y sin actualizar ni borrar (disparador):

| Columna | Notas |
|---|---|
| `id` uuid | Lo genera el cliente (reenvío idempotente con `ON CONFLICT (id) DO NOTHING`) |
| `hogar_id`, `libro_id`, `deuda_id` | La tarjeta. Mismas llaves foráneas por libro que `fin_estados_cuenta` |
| `fecha_corte` date | **El corte, no el id del registro**: una rectificación (registro más reciente del mismo corte) no deja vínculos huérfanos |
| `movimiento_id` uuid | Del libro (misma regla de libro) |
| `resultado` text | `conciliado`, `en_espera`, `fuera`, `resuelto` |
| `como` text | `exacto`, `tolerancia`, `debil`, `manual`, `desde_estado_cuenta`, `marcado_por_persona`, `ya_aparecio`, `error_anulado`, `revisado_ok` |
| `nota` text null | Solo con `revisado_ok`/`error_anulado`; tope 120 caracteres; no se manda a ningún aviso |
| `registrado_por`, `registrado_en`, `recibido_en` | Como el resto del libro |

El **vínculo vigente** de un movimiento frente a un corte es el más reciente (`registrado_en`, luego `id`). **No hay** columnas de descripción, comercio, importe de la línea, número de fila, texto ni nombre de archivo (R19 del lector): el importe y la fecha ya están en el movimiento del libro.

Además (de la sección 2.8 de límite-y-totales y de P10 del lector): `fin_estados_cuenta.limite_disponible_centavos bigint null` (sin check: puede ser negativo), `limite_disponible_origen text null check in ('manual','pdf')`, `rectifica_a uuid null` y la ampliación de `via` a `('manual','pdf')`.

### 5.2 El emparejamiento (función pura del dominio, sin red ni IA)

Entradas: movimientos comparables del periodo (con su importe con signo de efecto sobre la tarjeta, fecha y **comercio solo para desempatar**) y líneas del estado (fecha, importe con signo, texto **solo en memoria**). Reglas, en este orden:

1. **Uno a uno.** Una línea empareja con **un** movimiento y viceversa.
2. **Pasada 1, exacta:** mismo importe en centavos y misma dirección, y `|fecha libro − fecha línea| ≤ t` con `t = 3` días para compras y reembolsos y `t = 5` para pagos (los pagos se aplican con retraso). Si hay varios candidatos, gana la **fecha más cercana**; si empatan, el comercio más parecido (comparación sin acentos ni mayúsculas, solo como desempate, **nunca obligatoria**: las descripciones del banco son crípticas); si siguen empatados, el de menor `id` (determinista).
3. **Pasada 2, débil:** mismo importe, fecha **dentro del periodo** pero fuera de `t`. Cuenta como `conciliado` con `como = 'debil'` y se lista en «Revisar» (**no alerta**).
4. **Pasada 3, posible con diferencia:** movimiento sin pareja con una línea sin pareja, misma dirección, `|fecha| ≤ t`, importes distintos con diferencia ≤ **20 %** del importe del libro y comercio parecido (propinas, redondeos, moneda extranjera aproximada). **No se empareja sola**: se muestra «¿Es esta?» con las dos cifras y la persona confirma (→ `manual`) o la rechaza. Mientras no se decida, el movimiento queda `en_espera`, no `fuera`.
5. **Lo que sobra:** líneas sin movimiento → **«falta en la app»** (sección 9.2 del lector: ofrece Registrar gasto, `via = 'importacion'`, sin bloqueo); movimientos sin línea → `fuera` si `fecha ≤ C − g`, `en_espera` si no.
6. **Posible duplicado:** si hay dos movimientos del libro con el mismo importe y fecha cercana y **una** sola línea, el que sobra se marca `fuera` con la pista «¿Lo registraste dos veces?» y el botón **Anular** (contraasiento).
7. **Sin reloj del dispositivo:** nada depende de la hora local salvo las ventanas del aviso (sección 6.2).

### 5.3 Dos caminos, el mismo resultado

| Camino | Qué necesita | Cómo se concilia |
|---|---|---|
| **Con PDF** (F3 del lector) | Líneas de B3 y el cuadre C4 cumplido | Auto con la sección 5.2; la persona revisa, confirma y se guardan los vínculos junto con el estado (R3 del lector: nada se guarda antes de confirmar) |
| **A mano, sin PDF** (disponible desde la primera entrega) | Solo el estado capturado a mano y el periodo conocido | Lista de los movimientos comparables del periodo, todos **«sin revisar»**. La persona marca los que **no salen** en su estado y pulsa **«Todo lo demás sí sale»** (evita tener que marcar 40 renglones). Lo marcado → `fuera` o `en_espera` (según la gracia); lo demás → `conciliado` con `como = 'manual'` |

Sin líneas del estado **no hay emparejamiento automático**: una captura a mano sin lista nunca produce alertas por sí sola; solo la lista manual de arriba las produce. Es deliberado: sin datos, no se acusa.

## 6. La alerta «movimiento fuera del estado de cuenta»

### 6.1 Qué cuenta como «fuera» y qué no

Alerta **solo** por movimientos (y, desde la sección 13, por compras a meses) con resultado `fuera` y **no resueltos** (sección 4.2). Nunca por: `en_espera`, coincidencias débiles, «posibles con diferencia» sin decidir, movimientos no comparables (sección 2), ni por **líneas que faltan en la app** (eso es otra cosa: «el banco cobró algo que no capturaste»; se muestra en la vista de conciliación y no manda aviso al teléfono en esta versión, pregunta P-C3).

### 6.2 Cuándo avisa (después del corte, antes de la fecha límite)

Sea `C` el corte y `L` la fecha límite de pago de ese estado.

| Momento | Qué pasa |
|---|---|
| Antes de que se concilie el corte `C` (o mientras `hoy ≤ C`) | Nada: no hay con qué comparar |
| Al guardar la conciliación (`hoy > C`) con `hoy < L` | Se crean los vínculos `fuera`. La función del servidor (`avisos_generar_conciliacion_ec`, cada hora, como `avisos_generar_vencimientos`) crea **un** aviso por tarjeta y corte, clave `fuera_ec:<deuda>:<C>:1` |
| `L − 3 días` | **Un** recordatorio (`…:2`) **solo si** aún queda algo `fuera` sin resolver |
| `hoy ≥ L` | **Ningún aviso más** al teléfono. En la app queda la insignia «N por revisar» en la ficha de la tarjeta hasta resolverse |
| Se concilia **después** de `L` | Sin aviso al teléfono; solo la insignia en la app |

Se respetan las horas silenciosas, el tope diario de tres avisos no críticos y la exclusión de `tablet_publica` (reglas 5 y 6 y la Edge Function de la sección 4.3.1 de la Fase 2). Nivel **importante**, nunca crítico, **un solo aviso por tarjeta y corte** aunque haya varios movimientos.

### 6.3 Qué dice (voz de la casa, sin culpa, sin cifras)

- **Aviso al teléfono (decisión del dueño, 10/dic/2026):** el **título del push es discreto** y sale del catálogo cerrado (regla 42: máximo 40 caracteres, sin cifras ni comercios): «Revisa tu tarjeta» para movimientos fuera del estado y «Revisa los cobros de tu tarjeta» para la línea que el banco cobró y no está capturada. **La frase fija completa** («Revisa tu tarjeta: hay movimientos que registraste y no salen en el estado de cuenta.», 85 caracteres, no cabe en el título) **solo se ve al abrir el aviso dentro de Finanzas**. **Sin importes, sin comercios y sin el nombre de la tarjeta**, ni en el título ni en la frase; al tocarlo abre Finanzas (en el teléfono, la lista en solo lectura con **Anular**; en la laptop, la conciliación completa).
- **En la app:** «2 movimientos de tu libro no salen en tu estado de cuenta (corte 14/ene)». La lista muestra cada uno con sus cifras en el modo de montos de la app (**ocultas al abrir**, PIN o huella para mostrar, regla 66 de la Fase 1). Nunca solo color: cada fila lleva texto («Sin pareja en el estado», «Puede salir en el próximo»).

### 6.4 Cómo se resuelve (todo con confirmación, nada automático salvo «apareció»)

| Salida | Qué hace | Qué queda |
|---|---|---|
| **Ya apareció** | Lo empareja con una línea (si hay PDF) o lo marca visto en un estado posterior | Vínculo `conciliado` (`ya_aparecio`) |
| **Todavía no aparece, es reciente** | Lo regresa a espera hasta el estado siguiente (**una sola vez** por corte) | Vínculo `en_espera` (`marcado_por_persona`) |
| **Fue un error mío** | Abre la anulación con contraasiento, con motivo sugerido («Registrado de más», «El banco no lo cobró») que la persona puede cambiar; si el importe era otro, ofrece anular y crear el correcto ya con los datos | Contraasiento (libro) + vínculo `resuelto` (`error_anulado`) |
| **No es de esta tarjeta** | Abre la reclasificación de siempre | Movimiento nuevo (libro) + vínculo `resuelto` |
| **Revisado, está bien** | Lo cierra con una nota opcional (≤ 120 caracteres) | Vínculo `resuelto` (`revisado_ok`) |

Resolver **no borra** la alerta del historial: el movimiento sigue visible con su último vínculo. Un movimiento que sale `conciliado` en un estado posterior **cierra solo** su alerta.

### 6.5 Cómo se evitan los falsos positivos molestos

1. **Gracia** de 3 días antes del corte y **tolerancia** de fecha (3 días compras, 5 pagos).
2. **Pasadas débil y con diferencia** que **no** alertan (propinas, redondeos, fechas lejanas).
3. **Solo estados confiables:** no hay alerta si el estado leído con PDF no cumple C4 (la lista no es confiable) ni si el periodo es desconocido.
4. **Sin vista parcial:** si hay **seis o más** comparables y **más de la mitad** quedan `fuera`, no se manda ningún aviso: la vista dice «Esta conciliación no parece confiable: revisa el periodo y el formato del estado» (casi siempre es el periodo equivocado o una plantilla mal leída, no 20 errores del dueño).
5. **Una alerta por tarjeta y corte**, un recordatorio y silencio desde `L`.
6. **Retroactivos sin ruido:** un movimiento registrado **después** de conciliar el corte que lo cubre (fecha en el periodo, `registrado_en` posterior) no alerta: aparece como «Registrado después de conciliar» y ofrece **Volver a conciliar ese corte** (a mano, porque las líneas del PDF no se guardan).
7. **Pagos de otro libro y transferencias:** solo se comparan los que tocan la cuenta de **esa** tarjeta en **ese** libro.
8. **Re-evaluación:** si el estado se corrige (registro más reciente del mismo corte) o se importa de nuevo, se recalcula y lo que ahora sí empareja **cierra** su alerta; nunca se duplican vínculos con el mismo resultado.
9. **Importación de un estado nuevo** no cambia el límite ni desbloquea nada (R13).

## 7. Permisos (D19) y privacidad (D3, D6)

| Quién | Qué ve y qué puede |
|---|---|
| Quien **escribe** en el libro de la tarjeta | Todo: rectificar, agregar pendientes, conciliar, resolver. Recibe el aviso de la tarjeta **igual que todos los que escriben** en ese libro, haya o no registrado él el movimiento (P-C6, decidida el 10/dic/2026; antes solo recibía el de lo que registró) |
| Otro miembro con **solo lectura** del libro (incluye el lector de un compartido público) | Ve la lista y la insignia, **sin** acciones y **sin** aviso al teléfono |
| **Pareja** en un libro **personal** del dueño (y viceversa) | **Nada** (D19): ni lista, ni insignia, ni aviso; la política por libro lo impide en el servidor |
| **Cuenta maestra** | No concilia ni rectifica (regla 55 de la Fase 1); ve solo con consulta vigente, y sin acciones |
| **Familiar y cuidador** | Sin acceso a la función |
| **Libro de Papá** | Solo con el módulo conectado (D32), con motivo de 3 caracteres visibles en cada anulación o rectificación |

- **A quién llega el aviso (P-C6).** A **todas las personas que escriben en el libro de la tarjeta**: en un compartido, todos sus miembros vigentes; en un libro personal, solo su titular; en el libro de Papá, el albacea (o el suplente solo si no hay albacea vigente, D17). **No** lo reciben el lector de un compartido público, la pareja en un libro personal, la cuenta maestra, el familiar, el cuidador ni la tablet pública, ni nadie en un libro archivado. Cada destinatario recibe **su propio** aviso (la clave `fuera_ec:<deuda>:<corte>:<n>` es única por persona y clave), con **su propio** tope diario y sus horas silenciosas. **La alerta es del libro, no de la persona:** si cualquiera de los que escriben resuelve el movimiento, nadie más recibe el recordatorio (`:2`); quien pierde el acceso deja de recibir avisos y lo que ya escribió se queda (caso 23). En el dominio, la regla es `destinatariosDeAvisoDeConciliacion` y el destino del catálogo es `DestinoAlerta.quienesEscribenEnElLibro`.
- **Todo en el dispositivo:** el emparejamiento corre en la laptop. El servidor solo ve vínculos (ids, resultado) y calcula la ventana del aviso; **no lee** importes ni texto de comercios para avisar.
- **Nada a la IA ni a las bocinas:** ninguna herramienta de GRAVITY expone la lista, el LDE ni el `LDE_aj`; la pantalla no acepta voz; la tablet pública no la muestra. El aviso al teléfono es la frase fija de 6.3.
- **Sin rastros:** ni el PDF, ni su texto, ni las descripciones, ni el nombre del archivo se guardan (R4 a R6 y R19 del lector); los errores son códigos cortos sin cifras.

## 8. Casos límite (resueltos)

| # | Caso | Resolución |
|---|---|---|
| 1 | Primer estado capturado a mano, sin «desde» ni corte anterior | Periodo desconocido: no se concilia; la vista lo explica y ofrece capturar el estado anterior o la lista manual con un «desde» que **la persona** pone |
| 2 | Movimiento justo en `C − 3` días | **No** está en gracia: se compara y, si no aparece, es `fuera` |
| 3 | Movimiento en `C − 2` días, sin pareja | `en_espera`; se vuelve a evaluar con el estado siguiente |
| 4 | Movimiento posterior al corte | `en_espera` (derivado), sin marca |
| 5 | Dos compras iguales el mismo día, una línea | Una empareja, la otra `fuera` con «¿Lo registraste dos veces?» |
| 6 | Dos líneas iguales, un movimiento | Empareja una; la otra es «falta en la app» |
| 7 | Propina o redondeo (importe 15 % distinto) | «¿Es esta?»; no alerta mientras no se decida |
| 8 | Compra anulada con contraasiento | Fuera de lo comparable; si ya estaba `fuera`, la alerta se cierra |
| 9 | Compra con fecha económica antigua (retroactiva) | Se compara con el estado de **su** periodo; si ese corte ya se conciliaba antes de registrarlo, regla 6 de 6.5 |
| 10 | Compra a MSI | **Cambia (decisión del dueño, 10/dic/2026):** entra en esta función como elemento propio; ver sección 13 y los casos 25 a 38 |
| 11 | Cargo del banco capturado a mano y luego importado | Lo cubre el aviso «posible duplicado» (R14); no entra a la lista de «fuera» |
| 12 | Pago hecho hoy que el banco aplica en 4 días | Dentro de `t = 5`: empareja |
| 13 | Reembolso | Se empareja con la línea de signo contrario; misma tolerancia que una compra |
| 14 | Movimiento marcado `en_espera` a mano que el siguiente estado trae con 4 días de diferencia | Pasada débil: `conciliado` (`debil`) y «Revisar» |
| 15 | Rectificar el LDE después de conciliar | Los vínculos van por corte: siguen válidos; `LDE_aj` y `Δ` se recalculan |
| 16 | LDE negativo | Se guarda y se muestra con signo; D35 muestra `máximo(0, disponible)` |
| 17 | Agregar un pendiente que excede lo disponible de D35 | Se bloquea con el mensaje de D35; el abono primero (P-C1) |
| 18 | Movimiento encolado sin conexión que se rechaza con `FN001` en el servidor (D36) | La cola lo reintenta y, **a las 24 horas aproximadamente** (límite propio de `FN001`: 57 intentos con la espera por omisión, ver 10), queda en «Por revisar»; **su vínculo no se sube** (depende del movimiento por llave foránea y se descarta con él): nunca queda un vínculo sin movimiento |
| 19 | Conciliación sin señal | No se permite (como la captura del estado); el diálogo lo dice y no guarda nada |
| 20 | Dos dispositivos concilian el mismo movimiento | Gana el vínculo más reciente; no hay conflicto porque solo se agrega |
| 21 | Estado importado dos veces | Mismos ids de vínculo derivables del movimiento y el corte: no se duplican (misma idea que R11 del lector) |
| 22 | Tarjeta sin límite definido | La conciliación funciona igual; solo `LDE_aj` y `Δ` se muestran cuando hay LDE |
| 23 | Persona que pierde acceso al libro | Deja de recibir avisos; los vínculos que ya escribió se quedan (solo agregar) |
| 24 | Estado con varias cuentas, otra moneda o tarjetas adicionales | No se importa (EC12 del lector); sin líneas no hay conciliación |

## 9. Criterios de aceptación (cifras inventadas)

Pruebas del dominio en `paquetes/finanzas_dominio/test/` (`dart test`); de la app en `app/test/modulos/finanzas/conciliacion_estado/` (`flutter test`); del servidor en `supabase/tests/`.

**Escenario de referencia (inventado):** tarjeta «Banco Ejemplo», terminación 0000, límite $20,000.00. Estado con periodo 15/dic/2026 a **14/ene/2027** (cruza el fin de año), límite de pago 03/feb/2027, LDE $6,500.00. Compras del libro: L1 20/dic $350.00 · L2 28/dic $1,200.50 · L3 02/ene $900.00 · L4 05/ene $400.00 · L5 06/ene $75.00 · L6 07/ene $500.00 («Fonda Ejemplo») · L7 12/ene $199.99. Líneas del estado: 20/dic 350.00 · 28/dic 1,200.50 · 02/ene 900.00 · 08/ene 75.00 · 07/ene 575.00 · 10/ene 130.00.

| # | Criterio | Prueba |
|---|---|---|
| **CE1** | **LDE manual y de PDF:** se guarda con signo en centavos (`-12000` válido), con `limite_disponible_origen` `manual` o `pdf`; texto basura, dos signos o `1.234,56` se rechazan; mayor que el límite de crédito solo advierte | dominio + app |
| **CE2** | **Rectificar solo agrega:** de 650,000 (PDF) a 605,000 (manual) quedan dos registros, el nuevo con `rectifica_a` y vigente; el anterior intacto; repetir el mismo valor no crea otro (mismo id) | dominio + SQL |
| **CE3** | **Rectificar no mueve nada del libro:** el límite de la ficha, el disponible de D35 y cualquier bloqueo son idénticos antes y después | app |
| **CE4** | **Confirmación de cuadre:** si límite − uso ≠ LDE, el diálogo muestra las dos cifras y no deja guardar sin marcar la confirmación; si no hay datos del PDF, no lo pide | widget |
| **CE5** | **Fórmula de 4.3:** `LDE_aj = 684,950`; con LDE rectificado a 605,000 → `639,950`; con LDE `-12,000` y una compra posterior de 40,000 → `-52,000` («$520.00 sobre el límite según el estado») mientras D35 muestra `$0.00` | dominio |
| **CE6** | **Sin doble conteo:** la compra de 40,000 pasa a `conciliado` con el estado siguiente y `LDE_aj` deja de restarla aparte | dominio |
| **CE7** | **Emparejamiento del escenario:** L1, L2, L3 `exacto`; L5 `tolerancia` (2 días); L6 con la línea 575.00 es «posible con diferencia» (75.00 = 15 %), no alerta; **L4 `fuera`**; **L7 `en_espera`** (12/ene = C − 2); la línea 130.00 es «falta en la app» | `emparejar_estado_cuenta_test.dart` |
| **CE8** | **Diferencia explicada:** con disponible del libro al corte de $6,105.01, `Δ = 650,000 − 610,501 = 39,499` y se explica exacto: 40,000 (L4) + 19,999 (L7) − 13,000 (línea 130.00) − 7,500 (diferencia de L6) = 39,499; residuo 0 | dominio |
| **CE9** | **Fronteras de fecha:** un movimiento del 11/ene (`C − 3`) sin pareja es `fuera`; del 12/ene, `en_espera`; con pareja a 3 días de diferencia empareja; a 4 días (importe exacto) es `debil` y no alerta; un pago con 5 días empareja | dominio |
| **CE10** | **Uno a uno y duplicado:** dos compras de $100.00 el 05/ene y una línea → una `conciliado`, otra `fuera` con la pista de duplicado y el botón Anular; dos líneas y un movimiento → una «falta en la app» | dominio |
| **CE11** | **Desempate:** con dos candidatos del mismo importe gana la fecha más cercana; con empate, el comercio parecido; con empate, el menor `id`; el resultado es siempre el mismo | dominio |
| **CE12** | **No comparables:** apertura, anulación y su original, cargos del banco, `via = 'importacion'` y pendientes de confirmar nunca salen `fuera` (los MSI **ya no** están en esta lista: tienen sus criterios CE30 a CE42) | dominio |
| **CE13** | **Agregar pendiente desde la conciliación:** con fecha 12/ene (≤ corte) crea movimiento y vínculo `en_espera` en el mismo lote; pasa por permiso, reglas y límite de D35; si excede lo disponible no crea ni lo uno ni lo otro | app |
| **CE14** | **Camino normal:** registrar una compra con fecha posterior al corte no pide ningún paso extra y aparece como «Pendiente de aparecer» (derivado, sin vínculo) | app |
| **CE15** | **Fin de la espera:** aparece en el siguiente estado → `conciliado`; llega el siguiente estado sin ella → `fuera`; sin siguiente estado, a los 45 días «por revisar» sin aviso al teléfono; anulada → no alerta | dominio |
| **CE16** | **Lista manual:** sin PDF, la persona marca los que no salen y «Todo lo demás sí sale» crea `conciliado` (`manual`) para el resto; una captura a mano sin lista no genera ninguna alerta | app |
| **CE17** | **Cuándo avisa:** conciliado el 16/ene (L = 03/feb) con L4 `fuera` → un aviso; el 31/ene (L − 3) un recordatorio si sigue abierta; **ninguno** el 03/feb ni después; conciliado el 05/feb → sin aviso al teléfono, solo insignia; sin conciliación → nada | SQL (`avisos_generar_conciliacion_ec`) |
| **CE18** | **Un aviso por tarjeta, corte y persona:** con tres movimientos `fuera`, un solo aviso por destinatario (ver CE29); la clave `fuera_ec:<deuda>:<corte>:n` impide repetirlo; horas silenciosas y tope diario se respetan | SQL |
| **CE19** | **Texto sin cifras:** el **título del push** es el del catálogo («Revisa tu tarjeta» o «Revisa los cobros de tu tarjeta»: máximo 40 caracteres, sin dígitos) y la frase de 6.3 solo se ve al abrir el aviso en Finanzas; ni el aviso, ni los registros del servidor, ni los errores llevan importes, comercios ni el nombre de la tarjeta | SQL + app (recorrido de textos) |
| **CE20** | **Resolver:** *ya apareció*, *todavía no* (una vez), *error mío* (anulación con motivo ≥ 3 caracteres visibles; con motivo de 2 se rechaza), *no es de esta tarjeta* y *revisado* dejan el vínculo correcto, no borran nada del libro y cierran la alerta | app |
| **CE21** | **Falsos positivos:** con 6 comparables y 4 `fuera` no hay aviso y la vista dice que no parece confiable; con C4 no cumplido o periodo desconocido no hay alerta; un retroactivo no alerta y ofrece volver a conciliar | dominio + app |
| **CE22** | **Re-evaluación:** corregir el estado o reimportarlo cierra las alertas que ahora empatan y no duplica vínculos | dominio + app |
| **CE23** | **Permisos (D19):** la pareja no ve nada del libro personal del dueño y viceversa; el lector de un compartido ve sin acciones ni aviso; la cuenta maestra, el familiar y el cuidador no concilian; el libro de Papá solo con el módulo conectado y con motivo | SQL (RLS) + app |
| **CE24** | **Solo agregar:** nadie puede editar ni borrar un vínculo ni un estado de cuenta (ni el dueño); reenviar el mismo `id` no falla ni duplica | SQL |
| **CE25** | **Privacidad (D3, D6):** la función no hace llamadas de red durante el emparejamiento; ninguna herramienta de GRAVITY ni la voz la exponen; el PDF, su texto, descripciones y nombre de archivo no quedan en disco, cola, bitácora ni vínculos (la tabla no tiene columnas para ello) | app + revisión + SQL |
| **CE26** | **Laptop solamente:** rectificar, conciliar y agregar desde la conciliación no existen en el teléfono; el aviso abre la lista en solo lectura con **Anular**; sin señal, el diálogo lo dice | widget por plataforma |
| **CE27** | **Pantallas:** laptop (900 dp, letra al 150 %) y teléfono (360 dp, letra al 200 %) sin desbordes; cada estado con texto además de color; montos ocultos al abrir | widget |
| **CE28** | **D36 en el servidor:** un movimiento pendiente que el disparador rechaza con `FN001` se reintenta y **a las ~24 horas** (intento 57 con la espera por omisión, 24 h 12 min 35 s después del primero; el 56 llega a las 23 h 42 min 35 s) queda en «Por revisar», y su vínculo no se sube; reenviar el movimiento aceptado y su vínculo es idempotente | SQL + app (cola) |
| **CE29** | **A quién llega (P-C6):** en un compartido con `ana` y `alex` (escriben) y `lola` (lectora de un compartido público), un corte con un movimiento `fuera` genera un aviso para `ana` y otro para `alex`, **ninguno** para `lola`, aunque el movimiento lo registrara solo `ana`; si `ana` lo resuelve, `alex` no recibe el recordatorio (`:2`); en el libro personal de `ana` solo recibe ella (su pareja nada, D19); en un libro archivado, nadie; en el de Papá, el albacea, y el suplente solo sin albacea vigente; quien deja de ser miembro deja de recibir; cada persona tiene su propio tope diario de tres avisos | dominio (`destinatariosDeAvisoDeConciliacion`) + app (`destinatariosDeAvisos`) + SQL |

## 10. Quién construye qué y en qué orden

| Entrega | Agente | Depende de |
|---|---|---|
| **E1. Rectificar el LDE a mano** y `LDE_aj` en la ficha | **backend:** columnas de 5.1 en `fin_estados_cuenta` y la ampliación de `via`; **finanzas:** dominio (`rectificarLimiteDisponible`, `disponibleAjustadoPorEstado`), diálogo en la laptop | Nada del lector. Puede salir primero |
| **E2. Pendientes de aparecer y lista manual** | **backend:** `fin_vinculos_estado_cuenta` con RLS por libro, disparador solo-agregar y pruebas SQL; **finanzas:** `emparejar_estado_cuenta.dart` (estados de 4.2, gracia, 45 días), vista de conciliación, «Agregar un movimiento que aún no sale» | E1; el disparador de límite de D36 (el pendiente pasa por él) |
| **E3. Alerta** | **backend:** `avisos_generar_conciliacion_ec` (cron horario, claves, ventana `C`–`L`), tipo de aviso `movimiento_fuera_de_estado` (importante); **plataforma:** abrir la lista desde el aviso (sin cifras en la carga) y mapeo de la cola para vínculos; **finanzas:** insignia y lista de «por revisar» | E2 y el catálogo de alertas de la Fase 2 |
| **E4. Relleno desde el PDF y emparejamiento automático** | **finanzas:** con F1 del lector, `limite_disponible_centavos` se rellena en la vista previa (R13: solo referencia); con F3, emparejamiento automático, «posible con diferencia» y «falta en la app» | **F1 y F3 del lector de PDF**, C4 cumplido y la librería aprobada (D36: `pdfrx_engine`, plan B Syncfusion) |
| **E5. Compras a meses (MSI) en la conciliación** (cambia P-C10; **solo especificación**, sección 13) | **finanzas:** dominio del elemento MSI (emparejamiento por monto total y meses, un corte extra de espera, término MSI de la diferencia explicada y de `LDE_aj`), filas de MSI en la lista manual y la vista, «Dar de baja el MSI»; **backend:** vínculo con `objeto_tipo`/`objeto_id`, conteo de MSI en `avisos_generar_conciliacion_ec` y **revisión en el servidor de un MSI nuevo contra la tarjeta** (D36, `FN001`, migración); **plataforma:** nivel de subida del vínculo de MSI y prueba de las 24 h de `FN001` para la ficha del MSI; **diseno:** fila de MSI | E2 y E3 construidas; el camino manual **no** necesita el lector de PDF; el emparejamiento automático con B4 necesita F2 del lector |
| **Diseño** | **diseno:** maqueta de la vista de conciliación (lista, tres resultados, «¿Es esta?», diferencia explicada), del diálogo de rectificar y del aviso, con texto además de color (y la fila de compra a meses, 13.9) | — |
| **Calidad** | **calidad:** revisión de D3/D6, D19, solo-agregar, ausencia de datos en disco y falsos positivos | Cada entrega |
| **Arquitecto** | Registrar la decisión, actualizar `fase-8-finanzas-importar-estado-cuenta.md` (9.2 y 6.3), `fase-8-finanzas-limite-y-totales.md` (P-L7, 2.8) y el catálogo de la Fase 2; la clave de id en `ClavesId` | Aprobación del dueño |

**Dependencias con el lector de PDF.** E1 a E3 **no** necesitan lector: funcionan con captura a mano y la lista manual. El lector aporta (a) el LDE sin teclear (F1) y (b) las líneas para emparejar solo (F3); cuando llegan, **no cambian** las reglas de arriba, solo quitan trabajo manual. Un PDF que no se reconoce o no cuadra deja la captura manual **en blanco** (D36) y la conciliación manual sigue disponible.

**Dependencias con el disparador de servidor de D36 (límite).** (1) El pendiente agregado es una compra: pasa por el disparador y su excepción `FN001`; el vínculo se sube después del movimiento y se descarta con él (casos 18 y CE28). **La cola lo reintenta y a las 24 horas aproximadamente lo pasa a «Por revisar»** (decisión del dueño): es un límite propio de `FN001` (`plazoLimiteTarjetaExcedido` en `cola_sin_conexion.dart`), convertido en intentos con la espera creciente de la cola (5 s, ×2, tope de 30 min): las esperas 1 a 9 suman 2,555 s y las siguientes son de 1,800 s, así que el intento 56 llega a las 23 h 42 min 35 s y **el 57 a las 24 h 12 min 35 s**; no cambia el límite de las demás dependencias (23503: 100 intentos). Es una aproximación: la cuenta avanza **mientras la app está abierta** (el temporizador de la cola corre cada 30 s) y la cuenta de intentos incluye los fallos de red anteriores del mismo registro. (2) La idempotencia por `id` (criterio B7 de límite-y-totales) se aplica igual a los vínculos. (3) Los vínculos **no** pasan por el disparador del límite: no son compras. (4) Nada de esta función cambia el cálculo de disponible del servidor.

## 11. Preguntas para el dueño

| # | Pregunta | Recomendación con la que se escribió |
|---|---|---|
| **P-C1** | Una compra que **ya hiciste** y que el banco autorizó, pero que la app bloquea por límite al agregarla como pendiente: ¿sin excepción (registra un abono primero, como D35) o una salida especial? | **Sin excepción** (coherente con D35 y P-L1); el LDE y la diferencia explicada te dicen qué abono falta registrar |
| **P-C2** | Tolerancias: gracia de 3 días antes del corte, ±3 días en compras y ±5 en pagos, 45 días de espera máxima, 20 % para «posible con diferencia». ¿Te sirven o las cambiamos? | Esos valores; se guardan como constantes documentadas y se ajustan con tu experiencia real |
| **P-C3** | ¿La alerta llega al **teléfono** (sin cifras) o solo se ve en la laptop? ¿Quieres también un aviso por las líneas que **faltan en la app**? | Teléfono con un aviso y un recordatorio, sin cifras; **no** avisar las líneas que faltan en la app (se ven al conciliar) |
| **P-C4** | Conciliación a mano sin PDF: ¿todos «sin revisar» y tú marcas los que no salen, con «Todo lo demás sí sale»? | Sí |
| **P-C5** | Si hay 6 o más comparables y más de la mitad salen `fuera`, no avisamos y decimos que la conciliación no parece confiable. ¿Aceptas ese tope? | Sí |
| **P-C6** | En un libro compartido, ¿el aviso va solo a quien registró el movimiento o a todos los que escriben? | ~~Solo a quien lo registró~~ → **DECIDIDA (10/dic/2026): a todos los que escriben en el libro** (sección 7, CE29) |
| **P-C7** | En el libro de Papá (cuando esté conectado), ¿rectificar el límite disponible pide motivo como los demás movimientos? | Sí, 3 caracteres visibles |
| **P-C8** | ¿Permitimos rectificar un LDE que no cuadra con límite − uso, con una confirmación explícita? | Sí: la rectificación humana manda sobre una lectura equivocada, solo como referencia |
| **P-C9** | ¿Algún mensaje por voz? | **Ninguno** por ahora (D3 y D6); si luego lo quieres, solo una frase fija sin cifras |
| **P-C10** | MSI y tarjetas adicionales quedan fuera de esta función (los MSI van con F2 del lector). ¿De acuerdo? | ~~Sí~~ → **DECIDIDA (10/dic/2026): los MSI entran ya** (sección 13); las tarjetas adicionales siguen fuera (EC12 del lector) |
| **P-C11** | (Nueva, por los MSI.) Una compra a meses del periodo actual que el banco aún no lista en su tabla de compras a meses, ¿se espera **un corte más** antes de alertar? (hipótesis R-M1: el banco puede listarla un corte después) | Sí, un corte más; una compra de un periodo **anterior** que no sale sí alerta |
| **P-C12** | (Nueva.) «Fue un error mío» en una compra a meses: hoy **no existe** cómo darla de baja. ¿Agregamos «Dar de baja el MSI» (desactivarlo y anular la apertura de su cuenta con contraasiento y motivo de 3 caracteres visibles)? | Sí, solo para quien administra el libro, con confirmación |
| **P-C13** | (Nueva.) Una compra a meses que sale en el estado pero con **otro saldo restante** (la app va un mes atrás), ¿solo se muestra en «Revisar», sin aviso al teléfono? | Sí: no alerta; la corrige la persona con un ajuste confirmado (F2) |

## 12. Fuera de alcance

Conciliar el **saldo** de una cuenta (ya existe, Fase 1); crear ajustes automáticos; leer más de un emisor (F4 del lector); OCR; **pagos diferidos** (F2 del lector; los **MSI ya no están fuera**, sección 13); tarjetas adicionales; conciliar cuentas que no sean tarjeta de crédito; usar la IA o la voz con estas cifras; cambiar el límite desde esta pantalla; cambiar la regla de bloqueo de D35; tocar `data/personal/`.

## 13. Compras a meses (MSI) en la conciliación (cambia P-C10; solo especificación)

> **Estado:** decidido por el dueño el 10/dic/2026 («las compras a meses entran ya en la función de conciliación»). **No hay código ni migración de MSI todavía**: esta sección es lo que se construirá en la entrega **E5**. Las entregas E1 a E3 ya construidas **no** cambian: hoy `movimientosComparables` deja fuera a los MSI y así se queda hasta E5. Todas las cifras son **inventadas** (Banco Ejemplo, terminación 0000); la excepción de D35 no autoriza copiar nada real.

### 13.1 Qué cambia y qué NO

**Cambia:** una compra a meses ligada a la tarjeta (`Msi.tarjetaDeudaId`) se concilia con el estado de cuenta como cualquier movimiento: puede quedar `conciliado`, `en_espera`, `fuera` o `resuelto`; puede generar la alerta de «fuera del estado»; su fila del estado que no está en la app cuenta como «falta en la app»; entra en la lista manual, en la diferencia explicada, en `LDE_aj` y en el tope de «no parece confiable».

**No cambia:**

- El **disponible de D35** sigue siendo la única cifra que bloquea; los MSI ya ocupaban límite por su **saldo restante** (`fase-8-finanzas-limite-y-totales.md`, 2.1 y 2.4) y eso no se toca. La bandera P8 («los MSI ocupan límite») **no** afecta a esta función: se compara si el MSI **sale** en el estado, no si ocupa límite.
- **Solo agregar.** Nada se corrige solo: una diferencia de saldo restante se resuelve con un ajuste con motivo y confirmación (regla 16 de la Fase 1, F2 del lector); un MSI nunca se crea, ajusta ni da de baja sin confirmación.
- **Los avisos al teléfono** son los mismos (`movimiento_fuera_de_estado` y `linea_sin_capturar`), con los mismos títulos discretos y la misma frase fija sin cifras, comercios ni nombre de tarjeta (los MSI cuentan como «movimientos» de esa frase). Un solo aviso por tarjeta, corte y persona aunque haya MSI **y** movimientos.
- **Sin datos de más:** el comercio y la descripción de una fila de B4 solo viven en memoria durante la conciliación (R19 del lector); lo único que se guarda es el vínculo (ids y resultado). Un MSI que la persona **confirma crear** («Crear este MSI», F2) guarda su comercio (≤ 80) y descripción (≤ 120) como dato del libro.
- **Permisos (D19):** los de la sección 7. Conciliar un MSI exige escribir en el libro; «Dar de baja el MSI» exige **administrarlo** (igual que crearlo).

### 13.2 Por qué es un «elemento» y no un movimiento

Una compra a meses es una **ficha** (`fin_msi`: total, meses, fecha de compra, tarjeta) más una **cuenta propia** (su saldo es lo que falta pagar) más una **deuda** con sus ocurrencias (cada mensualidad). No es un `gasto` desde la tarjeta, así que la definición de movimiento comparable (sección 2) no la alcanza y **no se debe forzar**. Se compara **la ficha entera** con su fila de la tabla de compras a meses del estado (B4); la línea «Mensualidad n de m» de la lista de movimientos (B3) **corrobora** la misma compra y no es un elemento aparte (una sola «falta en la app» por MSI, aunque salga en B4 y en B3).

**Qué compara cada lado (por cada MSI de la tarjeta):**

| Del libro (app) | Del estado (B4, con PDF) |
|---|---|
| `montoTotal`, `mensualidades` (m), `fechaCompra`, mensualidades pagadas y **saldo restante** (saldo de su cuenta al corte, sale del libro) | Fila `{monto total, m, mes n, mensual, saldo restante}` y la línea «Mensualidad n de m» |

**Comparable en un corte `C`** (periodo `(C_ant, C]`): MSI **activo**, ligado a **esta** tarjeta, con `fechaCompra ≤ C` y con saldo restante mayor que cero **o** liquidado dentro del periodo. No comparables: MSI sin tarjeta ligada o ligado a **otra**, desactivado (`activo = false`) y liquidado antes del periodo. Periodo desconocido (sin `C_ant`): no se concilia (caso 1), igual que los movimientos.

### 13.3 Estados y fronteras (misma máquina que 4.2, con **un corte más** de espera)

El banco puede tardar un corte en listar una compra a meses nueva (hipótesis **R-M1**, a verificar con un estado real en F0 del lector; por eso es el parámetro `esperaMsiEnCortes = 1`, ajustable, P-C11). Reglas, en este orden:

1. `fechaCompra > C_ant` (la compra cae **en el periodo de este estado o después**) y **no sale** en B4 → `en_espera` (sin marcar nada). Cubre también la **gracia** de 3 días antes del corte. Si **sí sale**, `conciliado`.
2. `fechaCompra ≤ C_ant` (compra de un periodo **anterior**) y **no sale** → `fuera` (**alerta**): ya debió salir y el MSI sigue activo en la app.
3. Un MSI `en_espera` cuyo **estado siguiente** (corte `C2`) tampoco lo trae → `fuera` contra `C2`. Si el siguiente estado no se ha cargado, la espera termina a los **45 días del corte `C`** del periodo de la compra: «por revisar» en la app, **sin aviso al teléfono** (igual que 4.2, punto 3).
4. **Emparejado con otro saldo restante:** `conciliado` con `como = 'difiere'` (sale en el estado, **no alerta**, P-C13); se lista en «Revisar» con las dos cifras y la diferencia, y **no modifica el libro**.
5. Se **desactiva** el MSI (baja) o se **liquida** antes del periodo → deja de ser comparable y, si estaba `fuera`, su alerta se cierra.

### 13.4 El emparejamiento (reglas de F2 del lector, sin cambiarlas)

Se **reutiliza** la sección 9.1 del lector; esta función no inventa otra: **uno a uno**; por **monto total y número de meses exactos**; si hay más de uno igual, desempata la fecha aproximada y la descripción parecida (en memoria, **nunca obligatoria**); si sigue ambiguo, **pregunta** a la persona y **nunca elige al azar**: mientras no se decida, los candidatos quedan `en_espera`, no `fuera`. La mensualidad se compara **exacta en centavos** con la cuota que dicta R1 (la última absorbe la diferencia: $1,000.00 a 3 meses = $333.33, $333.33 y $333.34); una diferencia de un centavo es `difiere`, no alerta.

- **Lo que sobra del estado** (fila de B4 o línea «n de m» sin MSI en la app) → **«falta en la app»** (cuenta en `lineas_sin_capturar` y en el aviso `linea_sin_capturar`) y ofrece **Crear este MSI** (F2: historia, con mensualidades pagadas, **no se bloquea** por límite, regla A9). Si hay un MSI **igual sin tarjeta ligada**, la pista dice «Tienes un MSI igual sin tarjeta: ligalo en su ficha»; no se liga solo.
- **Sin PDF (camino manual, 5.3):** cada MSI comparable aparece en la lista «sin revisar» con su comercio, «mes n de m» (con su cuota) y los montos ocultos al abrir; «Todo lo demás sí sale» lo concilia (`manual`) igual que a los movimientos.

### 13.5 Qué se guarda (propuesta para backend, sin migración en este bloque)

`fin_vinculos_estado_cuenta` (5.1) deja de depender solo de un movimiento:

| Columna | Cambio propuesto |
|---|---|
| `objeto_tipo` text | `movimiento` (por omisión, lo que hay hoy) o `msi`; check |
| `objeto_id` uuid | El `movimiento_id` de hoy, o el `fin_msi.id`. La columna `movimiento_id` se conserva como alias de lectura mientras se migra (backend decide cómo; la app lee con tolerancia) |
| Integridad | Un disparador valida que el objeto es del **mismo libro** (no hay llave foránea única para dos tablas). Mismos permisos, solo agregar y `ON CONFLICT (id) DO NOTHING` |
| `como` | Se agrega `difiere` a los valores permitidos (valor exacto: `ComoVinculo.clave` en `finanzas_dominio`) |
| `id` | UUID v5 derivable de `(deuda, corte, objeto_tipo, objeto_id, resultado, como, previo)`: reimportar el estado no duplica (caso 21) |

`fin_cortes_conciliados.comparables` y `lineas_sin_capturar` **cuentan MSI** (solo cambia su significado; sin cifras de dinero). Orden de subida de la cola: el vínculo de un MSI sube **después** de la ficha del MSI (como el del movimiento, caso 18); si la ficha se rechaza, su vínculo **se descarta con ella**.

### 13.6 La diferencia explicada y `LDE_aj` con MSI

- **`Δ` con MSI.** El uso de la línea del banco incluye el **saldo restante** de sus compras a meses (R-5 del lector) y el disponible del libro resta `M` (MSI pendiente). El término nuevo de la diferencia es `Δ_MSI = Σ(saldo restante en el libro al corte) − Σ(saldo restante en B4)` y se explica por MSI: `+` restante de un MSI que el libro tiene y el estado no (`fuera` o `en_espera`), `−` restante de una fila que el estado tiene y el libro no («falta en la app»), `±` la diferencia de los `difiere`. Lo que no se explique sigue diciéndose «Quedan $X sin explicar» (nunca se inventa una causa). Sin PDF no hay B4: el término no se calcula y el residuo lo dice.
- **`LDE_aj` con MSI.** Un MSI que **no está en el estado** (posterior al corte, o `en_espera`) resta su **saldo restante** aparte, como una compra; uno `conciliado` ya está dentro del LDE y **no se resta dos veces**. Las **mensualidades pagadas** después del corte **no** cambian `LDE_aj` en esta versión (hipótesis **R-M2**: cómo trata el banco la mensualidad frente al pago de la tarjeta se verifica con un estado real en F0; mientras, lo que no cuadre queda como residuo).
- El **disponible de D35** y todo bloqueo **no cambian** (13.1).

### 13.7 La alerta, el tope y los avisos con MSI

- Un MSI `fuera` cuenta en el **mismo** aviso `fuera_ec:<deuda>:<corte>:<n>`: un aviso por tarjeta, corte y persona (sección 7), con las mismas ventanas (6.2) y la misma frase fija.
- **«No parece confiable» (6.5, punto 4):** los MSI **cuentan como comparables** (cada MSI es uno). Con seis o más comparables y más de la mitad `fuera`, no se avisa.
- **Resolver (6.4) para un MSI:** *ya apareció* (se empareja con su fila o se marca visto en un estado posterior), *todavía no, es reciente* (una sola vez por corte), *revisado, está bien* (nota ≤ 120) y **«Fue un error mío» → «Dar de baja el MSI»** (pregunta P-C12: desactivar el MSI y anular la apertura de su cuenta con contraasiento y motivo de 3 caracteres visibles, con confirmación; **hoy ese flujo no existe** y se especifica con la entrega E5). *«No es de esta tarjeta»* **no** se ofrece para MSI en esta entrega: se corrige en la ficha del MSI.
- La pista de un MSI `fuera`: «¿Ya lo liquidaste?» con **Registrar el pago** (abre la hoja de pago de siempre, con confirmación; no se liquida solo).

### 13.8 Revisión de un MSI nuevo en el servidor (D36, cierre)

La creación de un MSI **nuevo** contra una tarjeta también se revisa en el servidor (decisión del dueño; cambia la recomendación de dejarlo para después), con la **misma excepción** `FN001` y los mismos casos que el disparador de compras: se rechaza si su **pendiente** excede lo disponible. Reglas que el backend debe cumplir:

1. **Cuándo actúa:** un `fin_msi` nuevo con `tarjeta_deuda_id`, sin mensualidades pagadas (la cuenta del MSI abre con saldo igual al total: compra **nueva**, regla A9) y que **no** venga de una importación. Con pagadas, desde la ficha importada o desde «Crear este MSI» (F2) es **historia** y pasa.
2. **Contar el pendiente una sola vez:** al ejecutarse el `BEFORE INSERT` de `fin_msi` el MSI **aún no está ligado**, así que `M` no lo incluye; el pendiente se suma **una** vez (si no, se rechazaría una compra que cabe justo).
3. **Idempotencia:** reenviar el mismo `id` no falla ni vuelve a evaluar contra su propio monto (criterio B7 de límite-y-totales).
4. **Cola:** `FN001` en la ficha del MSI se reintenta y a las **24 horas** aproximadamente pasa a «Por revisar» (mismo límite propio que el de un movimiento); su vínculo y la cuenta/deuda que dependan de ella siguen la regla de dependencias de la cola. El mensaje no lleva cifras.
5. **Pruebas SQL:** igual al disponible pasa; un centavo más falla; abono previo habilita; con pagadas pasa; importación pasa; tarjeta sin límite pasa; sin tarjeta ligada pasa; dos MSI concurrentes (solo pasa uno).

### 13.9 Casos límite de los MSI (continúan la numeración de la sección 8)

| # | Caso | Resolución |
|---|---|---|
| 25 | MSI con fecha de compra **posterior al corte** | `en_espera` derivado, sin marca; ya ocupa límite (D35); resta de `LDE_aj` |
| 26 | MSI del periodo actual que el banco aún no lista | `en_espera` un corte más (R-M1); sin alerta; si el siguiente estado lo trae, `conciliado`; si no, `fuera` |
| 27 | MSI de un periodo **anterior**, activo en la app y sin fila en B4 | `fuera` con la pista «¿Ya lo liquidaste?»; nunca se desactiva ni se liquida solo |
| 28 | Sale en B4 pero con otro saldo restante (la app va un mes atrás) | `conciliado` + `difiere`, sin alerta; en «Revisar» y explicado en `Δ`; el libro no se toca |
| 29 | Dos MSI de igual total y meses, una sola fila de B4 | Se **pregunta** cuál; mientras tanto ambos `en_espera` (no `fuera`); al elegir, el otro pasa a `fuera` con «¿Lo registraste dos veces?» |
| 30 | Fila de B4 que la app no tiene | «Falta en la app» (cuenta para `linea_sin_capturar`); ofrece **Crear este MSI** como historia, sin bloqueo por límite |
| 31 | MSI sin tarjeta ligada, o ligado a otra tarjeta | No se concilia aquí; si coincide con una fila, la pista pide ligarlo en su ficha |
| 32 | MSI liquidado dentro del periodo; liquidado antes del periodo | Dentro: se compara en ese corte. Antes: no comparable; si el banco aún lo lista, sale `difiere` con la pista «Lo liquidaste y el banco aún lo muestra» |
| 33 | MSI desactivado después de estar `fuera` | Sale de lo comparable y su alerta se cierra (como anular un movimiento, caso 8) |
| 34 | Estado con «Mensualidad n de m» pero sin tabla B4 | La línea se empareja por cuota y m con el MSI; sin pareja, una sola «falta en la app» por MSI |
| 35 | Compra a MSI que el servidor rechaza con `FN001` | No se crea; la cola reintenta ~24 h y la pasa a «Por revisar»; su vínculo no se sube (caso 18) |
| 36 | MSI en el libro de Papá | Mismas reglas, con motivo de 3 caracteres visibles en la baja o el ajuste; con el módulo desconectado (D32) no se ve ni avisa |
| 37 | Estado capturado a mano **sin** lista de MSI | Camino manual (13.4): sin lista no hay alertas por sí solas (como los movimientos) |
| 38 | Redondeo | La cuota se compara exacta con R1; $1,000.00 a 3 meses: la 3.ª es $333.34; una diferencia de un centavo es `difiere`, sin alerta |

### 13.10 Criterios de aceptación de los MSI (cifras inventadas)

**Escenario de referencia de MSI (inventado)**, sobre el de la sección 9 (corte `C` = 14/ene/2027, `C_ant` = 14/dic/2026, límite de pago 03/feb/2027). **Estado (B4):** compra A: total 720,000, 12 meses, mes 3, mensual 60,000, restante 540,000; compra B: total 200,000, 5 meses, mes 2, mensual 40,000, restante 120,000; compra F: total 480,000, 6 meses, mes 4, mensual 80,000, restante 160,000. **Libro (MSI ligados a la tarjeta):** A: 720,000, 12 meses, comprada el 15/oct/2026, 3 pagadas, restante 540,000; B: 200,000, 5 meses, 20/nov/2026, **1** pagada, restante 160,000; C: 300,000, 6 meses, **13/ene/2027** (`C − 1`), 0 pagadas, restante 300,000; D: 120,000, 3 meses, 10/nov/2026, 1 pagada, restante 80,000.

| # | Criterio | Prueba |
|---|---|---|
| **CE30** | **Emparejamiento del escenario MSI:** A `conciliado` (exacto, mismo restante); B `conciliado` + `difiere` por 40,000 (sin alerta, en «Revisar»); C `en_espera` (fecha > `C_ant`); **D `fuera`** (10/nov ≤ `C_ant`, activo y sin fila); F «falta en la app» | `emparejar_msi_test.dart` |
| **CE31** | **Fronteras:** compra del 14/dic/2026 (= `C_ant`) sin fila → `fuera`; del 15/dic (primer día del periodo) → `en_espera`; con el estado siguiente (corte 14/feb/2027) sin fila → `fuera`; sin estado siguiente, a los **45 días del corte** (28/feb/2027) pasa a «por revisar» **sin aviso al teléfono** | dominio |
| **CE32** | **Δ con MSI:** libro `M` = 540,000 + 160,000 + 300,000 + 80,000 = **1,080,000**; B4 = 540,000 + 120,000 + 160,000 = **820,000**; `Δ_MSI` = **260,000** y se explica exacto: 40,000 (B `difiere`) + 300,000 (C `en_espera`) + 80,000 (D `fuera`) − 160,000 (F «falta en la app») = 260,000; residuo 0 | dominio |
| **CE33** | **`LDE_aj` con MSI:** LDE 650,000; C (300,000, no está en el estado) y un MSI G comprado el 20/ene/2027 por 240,000 a 4 meses (0 pagadas) restan aparte → 650,000 − 300,000 − 240,000 = **110,000**; cuando C pasa a `conciliado` (lo trae el estado siguiente) deja de restarse aparte, y con el mismo LDE quedaría 650,000 − 240,000 = **410,000** mientras G siga fuera; una mensualidad de A pagada el 20/ene no cambia `LDE_aj` | dominio |
| **CE34** | **Uno a uno y ambigüedad:** dos MSI de 240,000 a 6 meses y una sola fila de B4 → se pregunta cuál; ambos `en_espera` sin alerta; al elegir, el otro `fuera` con «¿Lo registraste dos veces?»; nunca se elige al azar; el resultado es siempre el mismo | dominio |
| **CE35** | **Redondeo:** $1,000.00 a 3 meses → 33,333 / 33,333 / 33,334; la mensualidad 3 del banco por 33,334 coincide; por 33,333 es `difiere` (1 centavo) y no alerta | dominio |
| **CE36** | **Lista manual con MSI:** sin PDF, la lista trae L1 a L7 **y** A, B, C, D; la persona marca L4, L7, C y D como «no salen» y «Todo lo demás sí sale» deja A y B `conciliado` (`manual`); resultado: L4 y D `fuera`, L7 y C `en_espera`; una captura a mano sin lista no genera alertas | app |
| **CE37** | **Un aviso, dos tipos:** con L4 y D `fuera` hay **un** aviso `fuera_ec` por destinatario (no dos); con la línea de 130.00 y F sin capturar, **un** `falta_ec`; recordatorio el 31/ene; ninguno desde el 03/feb; sin cifras, comercios ni nombre de tarjeta | dominio + SQL |
| **CE38** | **Tope de confiabilidad:** 3 movimientos y 3 MSI son 6 comparables; con 4 `fuera` no se avisa y la vista dice que no parece confiable; con 3 movimientos y 2 MSI (5) no aplica el tope | dominio |
| **CE39** | **Resolver un MSI:** *ya apareció*, *todavía no* (una sola vez por corte), *revisado* y *dar de baja* (con motivo de 3 caracteres visibles; con 2 se rechaza) dejan el vínculo correcto; la baja desactiva el MSI y anula su apertura con contraasiento, **no borra nada**; «no es de esta tarjeta» no se ofrece | app |
| **CE40** | **Servidor (D36):** tarjeta con límite 2,000,000, saldo 1,500,000 y `M` 100,000 → disponible **400,000**; un MSI nuevo (0 pagadas) por 400,000 **pasa** (cuenta una sola vez), por 400,001 se rechaza con `FN001`; con un abono previo de 100,000 pasa; con una pagada, importado o sin tarjeta pasa; reenviar el mismo `id` no falla; el mensaje no lleva cifras | SQL |
| **CE41** | **Cola:** la ficha de un MSI rechazada con `FN001` se reintenta y a las ~24 h (intento 57) queda en «Por revisar» con su motivo; su vínculo no se sube; una cuenta del MSI que falla por 23503 sigue con el límite de las demás dependencias | app (cola, reloj simulado) |
| **CE42** | **Sin regresiones y sin datos de más:** CE7 y CE8 (sin MSI) dan exactamente lo mismo; sin MSI ligados, nada cambia; ni el PDF, ni el texto de B4, ni comercios ni descripciones quedan en disco, cola ni vínculos; permisos y pantallas de CE23, CE26 y CE27 (fila «Compra a meses · mes n de m» con texto además de color, 360 dp a 200 % y 900 dp a 150 %, montos ocultos al abrir) | dominio + app + revisión |

### 13.11 Quién construye qué (E5)

| Agente | Trabajo |
|---|---|
| **finanzas** | **Dominio:** `emparejar_msi.dart` (elemento MSI, 13.3 y 13.4, reutilizando el emparejador de F2 sin duplicarlo); ampliar `situacionesDeLaTarjeta`, `confiabilidadDelCorte` (MSI cuenta), `explicarDiferencia` (término MSI), `disponibleAjustadoPorEstado` (MSI fuera resta aparte), `conciliarListaManual` (filas de MSI) y `ComoVinculo` (`difiere`); parámetro `esperaMsiEnCortes`. **App:** filas de MSI en la vista y la lista manual, «Dar de baja el MSI» (si P-C12 se aprueba), «Registrar el pago» desde la pista, lectura tolerante de `objeto_tipo`/`objeto_id`. **Pruebas:** CE30 a CE39, CE41 y CE42 |
| **backend** | Migración del vínculo (13.5), `avisos_generar_conciliacion_ec` contando MSI, **revisión de un MSI nuevo contra la tarjeta** (13.8), pruebas SQL (CE37, CE40 y RLS: la pareja no ve nada del libro personal) |
| **plataforma** | Nivel de subida del vínculo de MSI después de `finanzas.msi`; confirmar con prueba que `FN001` en la ficha del MSI usa el límite de 24 h (CE41). El catálogo de avisos **no cambia** |
| **diseno** | La fila de «Compra a meses» (comercio, «mes n de m», cuota, estado con texto además de color) y la diferencia explicada con el término MSI |
| **calidad** | Revisión de D3/D6, D19, solo-agregar, ausencia de datos en disco, falsos positivos con MSI |
| **arquitecto** | Registrar la decisión y actualizar `fase-8-finanzas-importar-estado-cuenta.md` (9.1 y 9.2: ya no dicen que la conciliación deja fuera a los MSI), `fase-8-finanzas-limite-y-totales.md` (2.4: revisión en el servidor) y `ClavesId` (vínculo de MSI) |

**Orden:** E5 va después de E3 (ya construidas). El **camino manual** no necesita el lector de PDF; el emparejamiento automático con B4 llega con F2 del lector. Hasta que el backend entregue 13.5 y 13.8, **nada de lo de esta sección se escribe en el servidor**.

### 13.12 Riesgos y lo no verificado

- **R-M1.** Que el banco tarde **un** corte en listar una compra a meses es una hipótesis (P-C11). Si el real la lista de inmediato, el parámetro baja a 0; si tarda más, sube.
- **R-M2.** Cómo el banco refleja la mensualidad frente al pago de la tarjeta (y por lo tanto si una mensualidad pagada mueve `LDE_aj`) se verifica con un estado real en F0 del lector; por eso hoy **no** la mueve y el residuo lo dice.
- **R-M3.** La app lleva las mensualidades como pagos desde otra cuenta hacia la cuenta del MSI, mientras el banco las cobra a la tarjeta (R-5 del lector). Esta función compara **la ficha con el estado**, no las mensualidades como movimientos, justo para no depender de ese detalle.
- **R-M4.** Hoy no hay cómo dar de baja un MSI creado por error (P-C12): hasta E5 la salida «error mío» no existe para MSI.

## Decisiones del dueño (10/dic/2026)

- **P-C1:** sin excepción; se registra un abono primero.
- **P-C2:** las tolerancias quedan como están escritas.
- **P-C3:** la alerta llega al **teléfono para ambos casos**, incluida la línea que el banco cobró y que no capturaste, siempre con frase fija sin cifras (esto cambia la recomendación original, que no avisaba las líneas que faltan en la app).
- **P-C4 a P-C10:** siguen con la recomendación escrita, pendientes de confirmar. *(Superado por las respuestas de más abajo.)*


### Respuestas posteriores del dueño (10/dic/2026)

- **P-C4, P-C5 y P-C8:** aceptadas como estaban escritas (lista manual con «Todo lo demás sí sale»; tope de «no parece confiable»; se puede rectificar un límite disponible que no cuadra con una confirmación explícita).
- **P-C6 (cambia la recomendación):** el aviso llega a **todos los que escriben en el libro de la tarjeta**, no solo a quien registró el movimiento (sección 7, CE29).
- **Cierre de la conciliación:** los títulos del push son discretos («Revisa tu tarjeta» y «Revisa los cobros de tu tarjeta») y la frase fija completa se ve al abrir el aviso en Finanzas (6.3).
- **Cola sin conexión:** una compra rechazada por el límite (`FN001`) pasa a «Por revisar» a las **24 horas aproximadamente**, con límite propio (caso 18, sección 10).
- **P-C10 (cambia la recomendación):** **las compras a meses (MSI) entran ya** en la conciliación (sección 13); la creación de un MSI nuevo contra una tarjeta también se revisa en el servidor (13.8).
- **Siguen pendientes de confirmar:** P-C7 (motivo al rectificar en el libro de Papá), P-C9 (ningún mensaje por voz) y, nuevas por los MSI, **P-C11** (un corte más de espera para una compra a meses nueva), **P-C12** («Dar de baja el MSI») y **P-C13** («difiere» solo en «Revisar»).


## Estado de construcción de E1 a E3 y peticiones (agente finanzas, 10/dic/2026)

**Hecho y probado (dominio + app, repositorio en memoria y de Supabase tras la misma interfaz):**

- **E1.** `rectificarLimiteDisponible` agrega un `EstadoDeCuenta` nuevo con `rectifica_a`, origen `manual` e id estable; no cambia el límite de la ficha ni el disponible de D35. `LDE_aj` se ve en la ficha de la tarjeta con signo. El importe acepta negativos (`importeConSigno`). Si el estado trae límite y uso y `límite − uso` no cuadra con lo escrito, pide confirmar (P-C8). Capturar el estado de cuenta también deja poner el límite disponible (opcional, origen `manual`).
- **E2.** Vínculos `en_espera / conciliado / fuera / resuelto` (solo agregar), lista «sin revisar» a mano con «Todo lo demás sí sale», «Agregar un movimiento que aún no sale» (pasa por el límite de D35 sin excepción; si no cabe no se crea ni el movimiento ni el vínculo, P-C1), diferencia Δ explicada con residuo, aviso de «no parece confiable» (≥6 comparables y más de la mitad fuera).
- **E3.** Dominio completo: emparejamiento uno a uno en tres pasadas con las tolerancias de la spec (gracia 3 días, ±3 compras, ±5 pagos, 45 días, 20 %), `explicarDiferencia`, `avisosDeConciliacion` para los dos casos de P-C3 (`fuera_ec` y `falta_ec`, con aviso `:1`, recordatorio `:2` y silencio desde `L`), frases fijas sin cifras, comercios ni nombre de tarjeta. En la app: resolver la alerta (ya apareció, todavía no —una vez por corte—, error mío con anulación y contraasiento, revisado y está bien) y el detalle del aviso con la frase fija.
- **Pendiente de la parte de pantalla de E3:** la salida «no es de esta tarjeta» (reclasificar a otra cuenta) está en el servicio (`resolver` con `noEsDeEstaTarjeta` y `cuentaNuevaId`) pero **sin diálogo** todavía; y la vista que empareja con las líneas del PDF espera al lector (E4: `emparejar` y `guardarConciliacionConLineas` ya existen y están probados con líneas inventadas).
- La conciliación de la vista trabaja siempre con el **último corte** capturado de la tarjeta.

**Peticiones para backend (no se escribió ninguna migración):**

1. Tabla `fin_vinculos_estado_cuenta` (solo agregar, RLS por libro como `fin_estados_cuenta`, sin UPDATE ni DELETE): `id uuid pk`, `hogar_id`, `libro_id`, `deuda_id`, `fecha_corte date`, `movimiento_id uuid`, `resultado` en (`conciliado`,`en_espera`,`fuera`,`resuelto`), `como` en (`manual`,`marcado_por_persona`,`emparejado`,`posible_confirmado`,`ya_aparecio`,`todavia_no`,`error_anulado`,`revisado_ok`,`sin_pareja`; el valor exacto de cada uno es `ComoVinculo.clave` en `finanzas_dominio`), `nota text null` (máx. 120), `registrado_por`, `registrado_en`, `recibido_en default now()`. Sin importes ni comercios.
2. Tabla `fin_cortes_conciliados` (solo agregar, RLS por libro): `id`, `hogar_id`, `libro_id`, `deuda_id`, `fecha_corte`, `via` en (`manual`,`pdf`), `comparables int`, `lineas_sin_capturar int`, `registrado_por`, `registrado_en`, `recibido_en`. Es el resumen que alimenta «no parece confiable» y `falta_ec`; sin cifras de dinero.
3. `fin_estados_cuenta`: columnas `limite_disponible_centavos bigint null` (con signo, puede ser negativo), `limite_disponible_origen` en (`manual`,`pdf`), `rectifica_a uuid null` (referencia a otro registro del mismo corte), `limite_credito_centavos bigint null`; ampliar `via` a (`manual`,`pdf`). La app ya escribe esas columnas solo cuando traen valor, y lee las dos tablas nuevas con tolerancia (si no existen, se cargan vacías).
4. Catálogo de avisos del servidor: tipos `movimiento_fuera_de_estado` y `linea_sin_capturar` (importantes, **destino: todas las personas que escriben en el libro de la tarjeta**, P-C6 del 10/dic/2026; el servidor calcula los destinatarios con la membresía y el permiso de escritura del libro, nunca los elige el cliente; ya no «quien registró»), y la función `avisos_generar_conciliacion_ec` con las claves `fuera_ec:<deuda>:<corte>:<n>` y `falta_ec:<deuda>:<corte>:<n>` (n = 1 aviso, 2 recordatorio a `L−3`; sin aviso desde `L`; un aviso por tarjeta y corte; con la regla de «no parece confiable»). El texto de la notificación no lleva cifras ni nombres.
5. La cola sin conexión: el vínculo de un movimiento en cola no se sube hasta que suba el movimiento (el servicio ya lo hace así).

**Peticiones para plataforma (`app/lib/nucleo/avisos`, fuera de las carpetas de finanzas) — ya aplicadas el 10/dic/2026 por indicación del dueño (ver la actualización al final):** añadir al catálogo cerrado `titulosDeAviso`/`severidadDeAviso` los tipos `movimiento_fuera_de_estado` y `linea_sin_capturar` con títulos de máximo 40 caracteres y sin dígitos (propuesta: «Revisa tu tarjeta» y «Revisa los cobros de tu tarjeta»); la frase fija completa se ve al abrir el aviso, porque la frase de la spec (85 caracteres) no cabe en el título del push (regla 42). Abrir Finanzas > Deudas desde el aviso ya funciona con el botón «Abrir en Finanzas» del detalle.

### Actualización del 10/dic/2026 (ajustes por decisiones del dueño; agente finanzas)

**Hecho y probado:**

1. **P-C6, todos los que escriben.** Dominio: `DestinoAlerta.quienesEscribenEnElLibro` (los dos tipos de conciliación dejan de ser `quienRegistro`) y `destinatariosDeAvisoDeConciliacion(libro, hoy:, sinEscritura:, sinRolFinanzas:)`, que reutiliza `permisoEnLibro` (miembros vigentes que escriben; sin lectores, sin la pareja de un libro personal, sin libro archivado; suplente solo sin albacea). Servicio: `ServicioConciliacionEstado.destinatariosDeAvisos(deudaId)`. La prueba que fijaba `DestinoAlerta.quienRegistro` («P-C6») se cambió a `quienesEscribenEnElLibro`, con la explicación en el propio archivo; no se relajó ninguna otra.
2. **Títulos discretos del push.** `app/lib/nucleo/avisos/catalogo_avisos.dart`: `movimiento_fuera_de_estado` («Revisa tu tarjeta») y `linea_sin_capturar` («Revisa los cobros de tu tarjeta»), importantes, canal «Finanzas · Avisos»; 17 y 31 caracteres, sin dígitos. La frase fija completa se ve solo al abrir el aviso (`detalle_aviso.dart`, ya existía). La prueba de conteo del catálogo pasa de 35 a 37 tipos.
3. **Cola sin conexión.** `FN001` tiene límite propio de 24 h (`plazoLimiteTarjetaExcedido`, `PoliticaReintentos.intentosParaAcumular`, `FaltaDependenciaEnvio.plazoMaximo`): **57 intentos** con la política por omisión; no cambia `intentosMaximosPorDependencia` (23503). Pruebas con reloj simulado. Las dos pruebas que fijaban que `FN001` usaba `intentosMaximosPorDependencia` se reemplazaron (la regla cambió por decisión del dueño).
4. **MSI:** solo la sección 13 de esta especificación; sin código ni migración.

**Peticiones nuevas:** backend, 13.5 y 13.8 (vínculo con `objeto_tipo`/`objeto_id`, conteo de MSI en el aviso y revisión de un MSI nuevo contra la tarjeta); plataforma, nivel de subida del vínculo de MSI (13.11).
