# Fase 8 · Finanzas: leer el estado de cuenta desde un PDF

> Borrador v0.1 (10/dic/2026) para aprobación del dueño. **Solo especificación: no hay código, no se instaló ni se aprobó ningún paquete.** Base: D3 (el dinero nunca va a la IA en la nube), D4 (la función vive solo en la laptop Windows), D5 y D19 (permisos por libro), D35 (tarjeta al límite y estados de cuenta), `fase-1-finanzas.md` (reglas 64 y 69: el archivo elegido es entrada hostil; convención 9: ids estables UUID v5), `fase-2-finanzas.md` (regla 9 «estado de cuenta capturado a mano», regla 14 «importar la ficha», MSI, P8, P10, P16) y `fase-8-finanzas-limite-y-totales.md` (bloqueo por límite).
>
> **Todas las cifras, fechas, nombres y terminaciones de este documento son INVENTADOS** («Banco Ejemplo», terminación 0000). Ninguno sale de un estado de cuenta real. Del PDF real del dueño solo se tomó la **forma** (qué bloques trae y qué cuadres cumple), que el dueño describió. La excepción de D35 (compartir estados reales con Claude «tal cual») vale solo para esa conversación: **no se transcribe nada real aquí, ni en pruebas, ni en commits**.

## 1. Qué se pide y de dónde se parte

**Hoy:** el estado de cuenta se captura a mano (Fase 2, regla 9): corte, fecha límite, saldo, mínimo, pago sin intereses, intereses, cargos, tasa y CAT. Es una hoja que la persona llena mirando el PDF del banco. `EstadoDeCuenta` ya existe en el dominio (con `limiteDisponible` opcional, solo referencia) y `fin_estados_cuenta` en el servidor (solo agregar; el registro más reciente de un corte es el vigente; **necesita señal**, no va por la cola sin conexión).

**Lo que quiere el dueño:** que la app lo **lea sola desde el PDF**, y que lo suba **solo desde su laptop (Windows)**. En el teléfono la función no existe (D4): abrir su ruta regresa al inicio del módulo, como las demás pantallas de configuración de Finanzas.

**Lo que NO cambia:** la cascada ingreso → presupuesto → deuda → remanente; el libro solo-agregar; el dinero en centavos; el bloqueo por límite de D35; el dinero fuera de la IA en la nube y de las bocinas (D3, D6); ningún dato real en el repositorio.

**Qué trae el PDF (forma, sin datos).** Un estado de cuenta de tarjeta de un emisor mexicano trae cinco bloques, que esta especificación nombra así:

| Bloque | Contenido |
|---|---|
| **B1. Resumen de pago y línea de crédito** | Fecha de corte, fecha límite de pago, periodo; **total a pagar** (= pago para no generar intereses); pago mínimo y pago mínimo más mensualidades sin intereses; **uso de la línea de crédito**: límite, compras, retiros y mensualidades del periodo, **compras a meses por su saldo restante**, pagos diferidos, intereses + comisiones + IVA y **límite disponible** (puede ser negativo: sobregiro) |
| **B2. Resumen de movimientos** | Saldo anterior, pagos, ajustes, compras, retiros, compras a meses (mensualidades), **subtotal**, comisiones (por ejemplo, por pago tardío), intereses ordinarios, IVA y **saldo total** |
| **B3. Lista de movimientos** | Fecha `dd/mm`, descripción, «n de m» si es mensualidad e importe |
| **B4. Saldo a meses** | Por compra: movimiento, monto total, tasa, mes «n de m», monto mensual, **saldo restante** |
| **B5. Información general** | CAT, saldo promedio diario, base de intereses, tasas ordinaria y moratoria, pago para saldar en 12 meses y pagando solo el mínimo |

Además trae **datos personales** (nombre, dirección, número de cuenta completo) que la app **nunca** lee ni guarda (regla R4).

## 2. Alcance por fases

| Fase | Qué entra | Qué NO entra |
|---|---|---|
| **F0. Prueba de piso** (antes de programar la F1) | Con PDFs **inventados** y, localmente, con el del dueño: confirmar que la librería elegida (sección 8) extrae la capa de texto con posiciones en la laptop; fijar los topes (sección 5); documentar la **ficha de plantilla** del emisor (qué frases fijas lo identifican y dónde está cada campo, **sin cifras ni datos**); confirmar los cuadres C1 a C8 contra el PDF real **sin copiar nada** | Cualquier pantalla |
| **F1. Los campos que hoy se capturan a mano** | Lector del emisor del dueño (**un lector, una plantilla**), puerta de cuadre (C1 a C3, C7 y C8; los cuadres que necesitan B3 o B4 llegan con su fase), vista previa, confirmación, guardado en `fin_estados_cuenta` con `via = 'pdf'`, reimportar sin duplicar, aviso de diferencia con el límite disponible, cargos del banco como gasto con confirmación | Compras a meses, movimientos, otros emisores, OCR |
| **F2. Compras a meses (MSI)** | Leer B4; cuadres C5 y C6; **sincronizar con los MSI de la app** (sección 9.1) | Movimientos |
| **F3. Movimientos y conciliación** | Leer B3; cuadre C4; comparar contra el libro: coincide, falta en la app, falta en el banco (sección 9.2) | Otros emisores |
| **F4. Otros emisores** | Un lector nuevo por emisor y por versión de plantilla, cada uno con su ficha y sus pruebas; opcionalmente OCR de PDFs escaneados (sección 8.6) | — |

Orden y dependencias: F0 → F1 → F2 → F3 → F4. Cada fase se cierra con sus pruebas antes de empezar la siguiente.

## 3. Reglas

**Dónde corre**

- **R1. Solo en la laptop (D4).** La ruta, el botón y el selector solo existen en Windows (pantalla de ancho de laptop). En Android y en la tablet no se registra la ruta; abrirla regresa al inicio de Finanzas. **Quién:** quien puede escribir en el libro de la tarjeta (`escribir`, como la captura manual de la regla 9). La cuenta maestra no (regla 55 de la Fase 1: no importa nada); la pareja no ve ni importa tarjetas del libro personal del dueño y al revés (D19). El libro de Papá solo si el módulo está conectado (D32) y con el motivo que ya exige (regla 50).
- **R2. Todo en el equipo (D3).** El PDF se lee, se interpreta y se cuadra en la laptop. **Ninguna llamada de red** durante la lectura, el cuadre ni la vista previa. Nada va a la nube, a la IA, a las bocinas ni a la tablet pública. La pantalla no es una herramienta de GRAVITY ni acepta voz.
- **R3. Después de que la persona confirma**, y solo entonces, se guardan los campos aceptados en el servidor (misma ruta de la captura manual, con señal). Antes de confirmar no se escribe nada en ningún lado: si algo falla o la app se cierra, no queda nada a medias (libro solo-agregar).

**Qué se guarda y qué no**

- **R4. Nunca se guarda el PDF.** Se lee en memoria (`file_picker` entrega los bytes o la ruta del original; no se copia a la carpeta de la app ni a temporales), se extrae el texto, se interpreta y se descarta. No se guarda tampoco el **texto extraído**, ni una imagen de página, ni el **nombre del archivo** (puede traer terminación o nombre: la bitácora de importaciones dice solo «Estado de cuenta (PDF)»), ni un **hash del PDF**.
- **R5. Lista blanca de campos.** El lector extrae **solo** los campos de la sección 6.1 por su etiqueta. **Del número de cuenta se conserva únicamente la terminación (últimos 4 dígitos).** El nombre del titular, el domicilio, el número completo de cuenta, el RFC, la CLABE y cualquier otro texto se **descartan en el lector**: el modelo `EstadoCuentaLeido` no tiene dónde ponerlos, así que no pueden filtrarse por descuido. Las excepciones son las descripciones de los movimientos (F3, regla R19) y el nombre de la plantilla, que no es dato personal.
- **R6. Cero texto en errores y registros.** Ningún mensaje de error, excepción, `print`, bitácora ni reporte lleva texto del PDF ni importes. Los errores son códigos cortos (`plantilla_no_reconocida`, `sin_texto`, `no_cuadra:C2`, `archivo_demasiado_grande`…) con un mensaje fijo en español.

**Qué se acepta**

- **R7. Un lector por emisor y plantilla, versionados.** Cada plantilla tiene un id `emisor/tarjeta@N` (por ejemplo `banco_ejemplo/tarjeta@1`). Si el banco cambia el formato, se agrega `@2` **sin borrar** `@1` (los estados antiguos se siguen pudiendo leer). El detector (sección 4.2) elige la plantilla; el registro del corte guarda `plantilla` para saber con qué se leyó.
- **R8. Si la plantilla no se reconoce, no se adivina.** No hay lector «genérico» ni «aproximado». La pantalla dice qué pasó y ofrece **Capturar a mano** (la hoja de la regla 9, **en blanco**: no se rellena con lecturas dudosas; pregunta P5).
- **R9. Puerta de cuadre (sección 7).** Los cuadres que aplican a la fase actual se cumplen **todos** o **no se importa**. Se comparan enteros en centavos, sin tolerancia (el banco calcula en pesos y centavos). Un cuadre cuyos datos no se pudieron leer **no cuenta como cumplido**: bloquea igual.
- **R10. Sin datos inventados.** Un campo opcional que el PDF no trae queda nulo y la pantalla dice «No viene en este estado»; nunca se rellena con un cálculo propio ni con un valor anterior. Los importes se leen como enteros por texto (`1,234.56` → `123456`) con un analizador estricto: nunca `double`; un formato ambiguo (`1.234,56`, dos signos, símbolos raros) se rechaza.

**Cómo se guarda**

- **R11. Reimportar el mismo corte no duplica.** El id del registro es un UUID v5 de la clave `estado-cuenta:<deudaId>:<fechaCorte>:<huella>`, donde `<huella>` es un resumen de los **campos aceptados** (no del PDF). Mismo corte con los mismos valores → mismo id → el servidor no hace nada (`ON CONFLICT (id) DO NOTHING`) y la pantalla dice «Este corte ya estaba guardado». Mismo corte con valores distintos (el banco corrigió, o antes se capturó a mano) → id nuevo → es una **corrección** que entra como registro más reciente (regla 12 de la Fase 2). Las capturas manuales siguen con su id actual. Los movimientos que se creen (R14) llevan ids derivados del estado de cuenta, así que reimportar tampoco los duplica. La clave se agrega a `ClavesId` y su prueba de formato.
- **R12. Vía.** Los registros nacen con `via = 'pdf'` y `plantilla = 'emisor/tarjeta@N'`. Para el bloqueo por límite (D35) todo lo que nace de aquí cuenta como **importación**: **no se bloquea**.

**Relación con el límite y los cargos (D35)**

- **R13. El «límite disponible» del PDF es referencia, no manda.** No cambia el límite de la tarjeta, no cambia el disponible que calcula el libro (límite − saldo − pendientes − MSI, D35) y **no desbloquea ni bloquea** compras. La app lo compara y, si difiere, **avisa** (sección 6.3). El límite solo se edita en la ficha de la tarjeta; si el límite del PDF difiere del de la ficha, la vista previa ofrece **Abrir la ficha** y nada más.
- **R14. Cargos del banco con confirmación.** Los intereses, las comisiones y el IVA del corte se registran como **gasto financiero** (desde la tarjeta hacia la cuenta de gasto financiero, fecha = fecha de corte, `via = 'importacion'`) **solo si la persona marca la casilla** de la vista previa y confirma. Sin casilla marcada no se crea ningún movimiento. Mismo criterio de la regla 9 y de P10.
- **R15. El pago no se registra desde aquí.** Los pagos del periodo se registran en la hoja de pago de siempre (con capital, intereses y cargos). F3 solo los **concilia**.

## 4. Cómo funciona

### 4.1 Flujo

```
Elegir PDF (selector, solo Windows)
  → entrada hostil: tamaño, tipo, cabecera, contraseña (sección 5)
  → extractor de texto (librería detrás de una interfaz, en un isolate con tiempo máximo)
  → DocumentoDeTexto: páginas → líneas → fragmentos con posición
  → detector de emisor y plantilla (sin reconocer → captura manual)
  → lector del emisor: EstadoCuentaLeido (solo la lista blanca)
  → puerta de cuadre (C1…C8) + validaciones de forma (V1…V3) + advertencias
  → vista previa (nada guardado todavía)
  → la persona confirma → guardar (campos aceptados) → [opcional] cargos como gasto
```

### 4.2 Piezas y dónde viven

| Pieza | Dónde | Notas |
|---|---|---|
| `DocumentoDeTexto` (páginas, líneas, fragmentos con x/y), normalizador de texto (minúsculas, sin acentos, espacios y NBSP colapsados), analizador de importes, de fechas (`dd/mm`, `dd-MMM-aaaa` con meses en español, año deducido del corte) y de porcentajes (→ puntos base) | `paquetes/finanzas_dominio` (Dart puro) | Se prueba con textos armados a mano, **sin PDF ni librería** |
| `EstadoCuentaLeido` (lista blanca), `CuadreEstadoCuenta` (C1 a C8), validaciones, advertencias, `ReporteDeForma` | `paquetes/finanzas_dominio` | |
| `LectorEstadoCuenta` (interfaz) y un lector por plantilla; `RegistroDeLectores` | `paquetes/finanzas_dominio` | Cada lector: `id`, `emisor`, `version`, `reconoce(doc)`, `leer(doc)` |
| `ExtractorDeTextoPdf` (interfaz: bytes → `DocumentoDeTexto`) y su adaptador a la librería elegida; topes; isolate | `app/lib/modulos/finanzas/importacion_pdf/` | **Único** archivo que importa la librería de PDF; cambiarla (plan B) no toca nada más |
| Pantalla de vista previa, casos de uso (guardar estado, crear cargos), repositorio | `app/lib/modulos/finanzas/…` | Solo Windows |

**Detector de plantilla (R7, R8).** Cada lector declara **frases ancla**: etiquetas fijas del formato del banco (nunca datos personales) y el nombre de la institución. Se reconoce la plantilla **solo si aparecen todas las obligatorias** (comparando texto normalizado); si hay dos lectores que reconocen, o ninguno, o falta una sola, el resultado es `plantilla_no_reconocida`. Las frases ancla viven en el código del lector y en su ficha de plantilla (F0); no son datos de la persona (pregunta P7).

**Lectura por geometría, no por orden.** El texto de un PDF no sale en el orden en que se lee (las columnas se mezclan). El lector arma líneas por la coordenada vertical con una tolerancia y busca el valor **a la derecha de su etiqueta o en la línea de abajo, en la misma columna**. Un valor que no esté donde la ficha dice es `campo_no_encontrado`, no una suposición.

**Un PDF = una cuenta.** Un PDF con más de una cuenta, otra moneda distinta de pesos mexicanos o más de una plantilla no se importa (se explica). Las tarjetas adicionales no se verificaron (sección 11).

**Terminación y tarjeta.** El lector entrega la terminación de 4 dígitos. La app busca la tarjeta (deuda de clase `tarjeta`) de un libro donde la persona pueda escribir, con el mismo `acreedor` (emisor) y la misma terminación. `fin_deudas` hoy **no tiene** la terminación: hasta que exista (pedido a backend, sección 12), la vista previa propone la tarjeta por el emisor y pide **elegirla**. Al elegirla ofrece «Recordar la terminación en la ficha» (solo cuando la columna exista). Sin tarjeta elegida no se guarda nada.

**Año de `dd/mm`.** Los movimientos traen día y mes sin año. El año sale de la fecha de corte: el del corte, salvo que el mes sea posterior al del corte (periodo que cruza el fin de año), que usa el anterior. Una fecha fuera del periodo es `fecha_fuera_de_periodo`.

## 5. El PDF es entrada hostil (como la regla 69 de la Fase 1)

Un PDF puede venir de un correo o una descarga, aunque el dueño crea que es de su banco. La función nunca confía en lo que el archivo dice de sí mismo y rechaza con un código corto (R6) lo que pase de estos **topes**, pensados para el estado de cuenta de una tarjeta (decenas o cientos de KB y unas pocas páginas). **Son propuestas; la F0 los confirma con el PDF real** (sin copiar nada) y los fija en constantes documentadas:

| Tope | Valor propuesto | Cómo se aplica |
|---|---|---|
| Tipo | Solo `.pdf`; los primeros 1024 bytes deben contener `%PDF-` | Antes de dárselo a la librería |
| Tamaño del archivo | 5 MiB | Por el tamaño que entrega el selector, **antes** de leer; si no se sabe, leyendo por pedazos y cortando al pasar el tope |
| Páginas | 30 | Se pide el conteo a la librería y se rechaza antes de extraer |
| Texto | 60,000 caracteres por página y 400,000 en total; 20,000 fragmentos por página; 6,000 líneas en total; 1,000 caracteres por fragmento | La extracción corta al pasar el tope |
| Tiempo | 20 s de extracción (en un **isolate**); 5 s de lectura y cuadre | La pantalla ofrece **Cancelar** y no se congela. Ver el límite en R-3 de la sección 11 |
| Contraseña | La persona la escribe en un diálogo, **solo en memoria**, 3 intentos; nunca se guarda, se registra ni se muestra | Un PDF protegido sin contraseña correcta se rechaza |
| Filas y movimientos | 50 filas de saldo a meses; 2,000 movimientos | F2 y F3 |

**Nada se ejecuta ni se sigue.** Solo se usa la **API de texto** de la librería: no se renderizan páginas (sin mapas de bits), no se abren enlaces, anotaciones, formularios, archivos adjuntos ni acciones; no se ejecuta JavaScript. Como defensa extra, si en los bytes **sin comprimir** aparecen marcas de elementos activos (`/JavaScript`, `/JS`, `/Launch`, `/EmbeddedFile`, `/XFA`, `/RichMedia`), el archivo se rechaza («Este PDF trae elementos activos y no se abre»). Es una red de seguridad limitada: no ve dentro de objetos comprimidos (desde el 11/dic/2026 sí ve los nombres escritos con `#xx`, ver 16.9). **Sin red:** el módulo de lectura no importa nada de red (una prueba de arquitectura lo revisa).

**Qué pasa si falla.** Cualquier error sale como código corto, sin traza ni ruta; lo leído se descarta; no queda nada guardado (R3).

## 6. Qué se lee, qué se guarda y qué se muestra

### 6.1 Lista blanca de campos (`EstadoCuentaLeido`)

Importes en centavos (`int`); tasas en puntos base; fechas como `Fecha`. «Fase» es cuándo se lee; «Se guarda» es lo que llega al servidor.

| Campo | Bloque | Fase | Se guarda |
|---|---|---|---|
| Emisor y plantilla (`id@versión`) | — | F1 | `plantilla` (columna nueva) |
| Terminación (4 dígitos) | B1/B2 | F1 | Solo en la ficha de la tarjeta, si la persona lo pide |
| Periodo (desde) y **fecha de corte** | B1 | F1 | `fecha_corte` (existe); desde, no |
| **Fecha límite de pago** | B1 | F1 | `fecha_limite_pago` (existe) |
| **Total a pagar** (= pago para no generar intereses) | B1 | F1 | `pago_sin_intereses_centavos` (existe) |
| **Pago mínimo** y **mínimo más mensualidades** | B1 | F1 | `pago_minimo_centavos` (existe; el del banco **sin** mensualidades, porque en la app las mensualidades son sus propias deudas MSI) y `pago_minimo_con_msi_centavos` (columna nueva, informativa) |
| Saldo anterior, pagos, ajustes, compras, retiros, mensualidades, subtotal | B2 | F1 | No (solo vista previa y cuadre) |
| **Comisiones**, **intereses ordinarios**, **IVA**, **saldo total** | B2 | F1 | `cargos_centavos` = comisiones + IVA, `intereses_centavos` = intereses ordinarios, `iva_centavos` (informativa, nueva), `saldo_al_corte_centavos` = saldo total |
| Límite de crédito, límite disponible (con signo), saldo restante de compras a meses, pagos diferidos, saldo utilizado | B1 | F1 | `limite_disponible_centavos` (la columna que `EstadoDeCuenta.limiteDisponible` ya espera) y `limite_credito_centavos` (nueva, referencia); el resto, no |
| CAT, tasa ordinaria, tasa moratoria | B5 | F1 | `cat_pb` y `tasa_declarada_pb` (existen); la moratoria, no |
| Saldo promedio diario, base de intereses, pago para saldar en 12 meses, pagando solo el mínimo | B5 | F1 (mostrar) | No: solo vista previa (las fugas y el simulador de deudas los pueden pedir después, con decisión aparte) |
| Filas de saldo a meses | B4 | F2 | Ver 9.1 |
| Movimientos | B3 | F3 | Ver 9.2 (solo lo que la persona confirme como movimiento) |

Lo que no está en la tabla **no se lee**.

### 6.2 Vista previa (laptop)

Una sola hoja ancha, con el texto de la voz de la casa (sin culpa, sin rojo agresivo; el estado nunca depende solo del color):

1. **Encabezado:** «Estado de cuenta de {emisor}, terminación {0000}, corte {fecha}» y la plantilla leída (`banco_ejemplo/tarjeta@1`). Selector **Tarjeta** (si hay más de una candidata o falta la terminación en la ficha).
2. **Campos leídos**, agrupados por bloque, con los importes en el modo de montos de la app: **ocultos al abrir**; *Mostrar* pide el PIN o la huella como siempre (regla 66 de la Fase 1). Se necesitan a la vista para confirmar, y eso es decisión de quien mira.
3. **Cuadre:** una fila por cuadre (C1 a C8) con «Cuadra» o «No cuadra», el nombre en palabras («El total a pagar es capital + intereses + comisiones + IVA») y, si no cuadra, qué dos cifras se compararon.
4. **Avisos** (6.3).
5. **Casillas y botones:** «Registrar intereses, comisiones e IVA como gasto financiero ($X)» (sin marcar por omisión; P4), **Guardar este corte** (apagado mientras algún cuadre no cumpla o no haya tarjeta), **Capturar a mano** y **Cancelar**.
6. Si el corte ya estaba guardado con los mismos valores: «Este corte ya estaba guardado» y no hay botón de guardar.

Si la plantilla no se reconoce o no cuadra: se explica en una frase («No reconozco este formato de estado de cuenta» / «Las cifras de este PDF no cuadran entre sí: C2») y se ofrece **Capturar a mano**. Un `ReporteDeForma` (qué frases ancla se encontraron, cuántas líneas se leyeron por bloque y qué cuadres fallaron, **sin ningún importe ni texto**) se puede copiar para pedir soporte de un lector nuevo sin filtrar datos.

### 6.3 Avisos (no bloquean)

| Aviso | Cuándo | Qué hace |
|---|---|---|
| **Límite disponible distinto** | El disponible del PDF difiere del que calcula el libro **a la fecha de corte** (límite de la ficha − saldo del libro al corte − MSI pendiente al corte) | Muestra las dos cifras y la diferencia, con la causa probable («compras sin capturar, pagos pendientes o MSI»). **No cambia nada** (R13). El cálculo «al corte» se arma con movimientos de fecha ≤ corte; si el dominio no tiene esa función, se agrega ahí |
| **Límite de la ficha distinto** | El límite del PDF difiere de `limite_centavos` | «Abrir la ficha» (única forma de editarlo) |
| **Sobregiro** | Límite disponible < 0 | Se muestra tal cual (con signo) como referencia; la app sigue mostrando máximo(0, disponible) en sus pantallas (D35) |
| **Tasa distinta** | La tasa ordinaria del PDF difiere de la de la deuda | Ya existe (regla 9): avisa y pide confirmar; no la cambia sola |
| **Fecha límite distinta** | La fecha límite del PDF no coincide con la que calcula el calendario de la deuda | Informa; no mueve el calendario |
| **Posible duplicado de cargos** | El libro ya tiene un gasto financiero de la tarjeta con el mismo importe cerca del corte | Avisa antes de la casilla de cargos |
| **Los MSI ocupan límite** | C7 y C8 cuadran con el saldo restante de meses dentro del utilizado | Informa «En este emisor, los MSI ocupan límite (se ve en tu estado de cuenta)». Es **evidencia** para P8; no cambia la bandera de la tarjeta |
| **Plausibilidad** | Mínimo mayor que el total a pagar, tasa o CAT fuera de rango razonable, fecha límite lejana | Advertencia, **no** puerta |

## 7. Puerta de aceptación: los cuadres

Notación: `ant` saldo anterior, `pag` pagos, `aju` ajustes, `com` compras, `ret` retiros, `mens` mensualidades de compras a meses (resumen B2), `sub` subtotal, `cms` comisiones, `int` intereses ordinarios, `iva` IVA, `sal` saldo total, `tot` total a pagar, `lim` límite, `disp` límite disponible, `util` saldo utilizado, `rest` suma de saldos restantes de meses (B1, «compras a meses»), `cargos = int + cms + iva`.

| # | Cuadre | Necesita | Fase |
|---|---|---|---|
| **C1** | `tot = sub + int + cms + iva` («capital» = `sub`) | B1, B2 | F1 |
| **C2** | `sal = sub + cms + int + iva` | B2 | F1 |
| **C3** | `sub = ant − pag − aju + com + ret + mens` | B2 | F1 |
| **C4** | Σ importes de los movimientos listados (con el signo de la plantilla: pagos y ajustes restan) = `sub − ant` | B2, B3 | F3 |
| **C5** | Σ «monto mensual» de la tabla de meses = `mens` | B2, B4 | F2 |
| **C6** | Σ «saldo restante» de la tabla de meses = `rest` del bloque de línea de crédito | B1, B4 | F2 |
| **C7** | `util = saldo del periodo + rest + cargos` | B1, B2 | F1 |
| **C8** | `disp = lim − util` (puede ser negativo) | B1 | F1 |

La **forma exacta** de «saldo del periodo» en C7 y la lista de qué renglones entran en C4 (¿los ajustes? ¿las comisiones?) **dependen de la plantilla**: cada lector las fija en su ficha y la prueba usa un PDF inventado con esa forma (F0). No se asumen: si el real no cumple la fórmula tal como está escrita, se corrige **la especificación de esa plantilla**, no el cuadre a la fuerza.

**Validaciones de forma** (también puerta): **V1** `periodo desde ≤ corte < fecha límite de pago` y las fechas existen; **V2** los importes son enteros y los que no admiten signo (compras, pagos, comisiones, intereses, IVA, mínimo) no son negativos; **V3** la terminación son exactamente 4 dígitos y hay una sola cuenta y una sola moneda.

## 8. Librerías para leer el texto del PDF (sin instalar nada)

**Estado de aprobación: hoy NINGÚN paquete de PDF está aprobado.** Esta sección es una comparación para que el dueño decida; la aprobación de paquetes es suya y no se añade nada a `pubspec.yaml`. Consultas hechas el 10/dic/2026 en pub.dev (sin instalar); lo que no pude comprobar va marcado **no verificado**. Regla del proyecto: versión **exacta** con más de dos semanas de publicada (varias de estas se publicaron hace pocos días: la versión se fija al aprobar). Todas las lecturas van detrás de `ExtractorDeTextoPdf` (4.2): cambiar de librería toca un solo archivo.

### 8.1 Candidatas

| Candidata | Licencia | ¿Lee la capa de texto? | ¿Hace falta OCR? | Tamaño | Mantenimiento | Riesgo |
|---|---|---|---|---|---|---|
| **`pdfrx_engine`** (Dart, sin widgets; usa PDFium) y, si se prefiere, `pdfrx` completo | MIT (la licencia de `pdfrx` está en pub.dev; la de PDFium **no verificada** aquí: se sabe de PDFium con licencias Apache-2.0/BSD, comprobar el aviso de terceros) | **Sí**: `PdfPage.loadText` figura en su página; el detalle de posiciones por fragmento **no verificado** | No para PDFs digitales | Trae PDFium compilado: **no verificado** (del orden de varios MB) | Muy activo (versiones cada pocos días; `pdfrx` 3.0.0 salió hace unas 3 semanas con cambios incompatibles); 3.0.1 en adelante pide Dart 3.14 y Flutter 3.50, y **el proyecto declara `sdk: ^3.13.5`**: usar la línea 2.x (última vista: 2.13.1, **sus requisitos no verificados**) o subir el SDK con decisión aparte | PDFium es código nativo: un PDF malformado **puede tirar la app** (no es una excepción de Dart). Se baja un binario de PDFium al compilar (cadena de suministro y compilar sin red; el origen **no verificado**). En Windows pide **Modo de desarrollador** para compilar. Como es un plugin, entraría también en el APK de Android: **tamaño no verificado** (pregunta P3). Contraseñas: no vi un parámetro documentado |
| **`syncfusion_flutter_pdf`** | **Comercial**: exige licencia de Syncfusion o su **Community License** gratuita (condiciones **no verificadas**: pub.dev la lista como «desconocida»); no es código abierto; pide registrar una clave de licencia en la app, cosa que choca con «sin secretos en el APK» | **Sí**: `PdfTextExtractor` (`extractText`, `findText` con límites por coincidencia) | No para PDFs digitales | Pequeño, Dart puro (no verificado) | Muy activo (35.2.17 hace pocos días) | Licencia y clave; **memoria segura** (un PDF malo es una excepción de Dart, no un cierre nativo): su mayor ventaja. Cobertura de fuentes y cifrado **no verificada** |
| **Lector propio en Dart** (sin paquetes; ya se usa `ZLibDecoder` de `dart:io` en `lector_xlsx.dart`) | Propia | Sí, **si** se implementa: flujos Flate, tabla de referencias y flujos de objetos, fuentes con ToUnicode y, si el PDF está cifrado (los bancos suelen cifrar con clave vacía), RC4/AES (con `pointycastle`, ya aprobado) | No | El menor | Lo mantiene el proyecto | **Esfuerzo alto y casos raros** (fuentes CID, CFF, cifrado); cada banco nuevo puede romperlo. Solo si las otras fallan |
| `pdf` (dart_pdf) | Apache-2.0 | **No**: genera PDFs; leer exige `pdf_crypto`, sin extracción de texto | — | — | Activo | No sirve para leer. Se descarta incluso para las pruebas (sección 10: se genera un PDF mínimo a mano) |
| `pdf_text` | MIT | Android e iOS solamente; sin Windows | — | — | Última versión hace unos 5 años | Descartada |
| `pdfx`, `printing`, `pdf_render` | **no verificada** | Solo dibujan páginas (**no verificado**) | Sí, para texto de imágenes | — | — | Descartadas para leer texto |
| `pdftotext` (Poppler) y `mutool` | GPL y AGPL **no verificadas** | Sí | No | Binario aparte | — | Habría que **instalar y ejecutar un programa externo** (`Process.run`): contra «no ejecutar nada» y con licencias de copyleft. Descartadas |
| `google_mlkit_text_recognition` 0.17.1 (ya aprobado) | **no verificada** | Es OCR de imágenes | Es OCR | — | — | **Solo Android e iOS**; la función es de Windows (D4). No aplica |

### 8.2 Recomendación

1. **Principal: `pdfrx_engine`** (o `pdfrx` en su línea compatible), con versión exacta, por ser MIT, de código abierto y usar PDFium, que es el que mejor lee PDFs reales de bancos. **Condición de aprobación: la F0** (extraer el texto con posiciones de un PDF inventado y del real, en la laptop del dueño) y fijar la versión que compile con el SDK del proyecto.
2. **Plan B: `syncfusion_flutter_pdf`**, si la F0 muestra que PDFium es inestable, el SDK no se puede subir o el tamaño en Android es inaceptable, **y** el dueño acepta la licencia comunitaria (y la clave). Su ventaja técnica es la memoria segura y que es Dart puro.
3. **Plan C: lector propio** (solo para F4 o si B tampoco sirve).

### 8.3 Si el PDF es una imagen (sin capa de texto)

Se detecta cuando el texto extraído es casi nulo (menos de 200 caracteres en total) o no aparece ninguna frase ancla. Entonces:

1. **No se adivina nada** y no hay OCR en la nube (D3).
2. El mensaje dice: «Este PDF parece una imagen, no trae texto. Descarga el PDF original desde la banca en línea (no una foto ni un escaneo) o captura el estado a mano», y ofrece **Capturar a mano**.
3. **OCR local, opcional y solo en F4:** el motor de Windows (`Windows.Media.Ocr`) corre sin red, pero necesita el paquete de idioma español instalado y **no lo comprobé** (la documentación de Microsoft dice que el idioma debe estar instalado y que estas APIs son para aplicaciones de escritorio con identidad de paquete: puede no servir para un ejecutable sin empaquetar; **no verificado**). Habría que dibujar la página como imagen (con la propia librería de PDF o con `Windows.Data.Pdf`, que dibuja pero **no expone texto**; no verificado) y un canal nativo en C++ (agente plataforma). **Ventaja:** la puerta de cuadre (sección 7) atrapa los errores de lectura del OCR, porque un dígito mal leído casi nunca cuadra. Requiere aprobación aparte.
4. Mientras no se apruebe el OCR, un PDF imagen siempre termina en captura manual.

## 9. Fases 2 y 3 a fondo

### 9.1 F2: compras a meses

Cada fila de B4 es `{descripción, monto total, tasa, n, m, monto mensual, saldo restante}` y se compara con los MSI de la app **de esa tarjeta** (`Msi.tarjetaDeudaId`):

- **Cómo se empareja:** por `monto total` y `m` (mensualidades); si hay más de uno igual, por descripción parecida y fecha aproximada; si sigue ambiguo, **pregunta** a la persona.
- **Resultados por fila:** *coincide* (mismas pagadas y mismo pendiente); *difiere* (el banco va en otra mensualidad o con otro saldo restante: se muestra la diferencia; **el libro no se toca solo**, se corrige con un ajuste con motivo y confirmación como en la conciliación, regla 16 de la Fase 1); *no está en la app* (ofrece **Crear este MSI**: comercio y descripción salen del texto, con tope de 80 y 120 caracteres, y **la fecha de compra no viene en B4**, así que se estima desde `n` y el corte y se marca «estimada» o se pide); *está en la app y no en el banco* (se avisa: pudo liquidarse o adelantarse; no se desactiva solo).
- **Crear o ajustar un MSI nunca es automático.** Todo pasa por confirmación en la vista previa. Un MSI creado así es historia (con mensualidades ya pagadas): no se bloquea por límite (regla A9 de D35 y su sección 2.4).
- **Pagos diferidos** (B1) **no son MSI** (regla 11 de la Fase 2): se muestran pero no se crean MSI de ellos; qué hacer con ellos es una decisión del dueño (P8).
- **Evidencia para P8:** si C7 y C8 cuadran con `rest` dentro de lo utilizado, se informa que ese emisor cuenta los MSI en el límite (6.3).

### 9.2 F3: movimientos y conciliación con el libro

- **Qué se compara:** cada fila de B3 contra los movimientos de la **cuenta de esa tarjeta** con fecha dentro del periodo. Una fila empareja con **un** movimiento (y viceversa): primero por importe exacto y fecha (±3 días), luego por importe exacto y fecha más lejana dentro del periodo; las mensualidades «n de m» se emparejan con la ocurrencia del MSI.
- **Tres resultados:** *coincide*, *falta en la app* (el banco cobró algo no capturado) y *falta en el banco* (capturado y aún no cobrado, o capturado de más). **Nada se borra ni se edita** (libro solo-agregar): una diferencia se resuelve con un movimiento nuevo o una anulación con motivo (≥ 3 caracteres visibles, regla 70), siempre con confirmación.
- **«Falta en la app»** ofrece **Registrar gasto** con fecha, importe y comercio (el campo «Comercio» de D30; la descripción se recorta a su tope), `via = 'importacion'` (no se bloquea por límite, D35) e id derivado del estado de cuenta y de la fila (reimportar no duplica). En el libro de Papá pide el motivo de siempre.
- **Cargos del banco** (intereses, comisiones, IVA) se tratan como en R14, no como filas de movimientos.
- **R19. Descripciones.** El texto de un movimiento es dato personal del libro (RLS), no se guarda aparte ni se manda a ningún aviso. Solo se conserva el que la persona **confirma** como movimiento; el resto se descarta al cerrar la vista.
- **Para las fugas:** los cobros que el banco hizo y nunca se capturaron alimentan la detección de cobros fantasma o zombi (D30, pregunta 5, hallazgo F-7). Esa conexión se decide aparte: aquí solo se deja el dato disponible en la conciliación.

## 10. Pruebas: PDFs inventados

**Regla:** ninguna prueba abre un PDF real ni `data/personal/`. Las pruebas usan **PDFs inventados con la misma forma**, que la propia prueba **genera en memoria**.

**Cómo generarlos sin paquetes:** un ayudante de pruebas (`app/test/modulos/finanzas/importacion_pdf/generador_pdf.dart`, unas decenas de líneas) escribe un PDF 1.4 mínimo: cabecera, objetos de catálogo, páginas y fuente Helvetica estándar (no se incrusta), un flujo de contenido por página con `BT /F1 9 Tf x y Td (texto) Tj ET` por cada fragmento, tabla de referencias con los desplazamientos calculados y `trailer`. Opciones: flujos sin comprimir o comprimidos con `ZLibEncoder` de `dart:io` (sin dependencias). El mismo ayudante arma las variantes: **PDF sin texto** (una imagen o un rectángulo y nada más), **truncado**, **cabecera falsa**, **«bomba» de descompresión** (un flujo diminuto que se expande al pasar el tope), **muchas páginas**, **árbol de páginas circular o muy profundo**, **elementos activos** (`/JavaScript`, `/Launch`), **protegido con contraseña** (solo si la librería lo permite; si no, queda como prueba de la capa de interfaz). No se versionan binarios; se ignora `*.pdf` en git y una prueba revisa que no haya ninguno versionado (se pide al arquitecto la línea en `.gitignore`).

**Dos niveles de prueba, para que casi todo corra en cualquier máquina:**

1. **Lectores y cuadre (Dart puro, `dart test`)**: reciben un `DocumentoDeTexto` armado a mano (líneas con posiciones), **sin PDF y sin librería**. Aquí viven casi todos los criterios.
2. **Adaptador de la librería (`flutter test`, etiqueta `pdfium`)**: genera los PDFs inventados y comprueba que el texto y las posiciones llegan al `DocumentoDeTexto`. Como la librería nativa se baja al compilar, esta etiqueta se **omite** donde no esté (por ejemplo, el entorno de pruebas sin red) y se corre en la laptop del dueño.

### 10.1 El estado de cuenta ficticio «Banco Ejemplo, tarjeta, plantilla @1» (cifras inventadas, en pesos)

Periodo del 15/dic/2026 al **14/ene/2027** (cruza el fin de año, para probar el año de `dd/mm`); fecha límite 03/feb/2027; terminación 0000; límite $30,000.00.

| Resumen (B2) | Importe |
|---|---|
| Saldo anterior | 8,000.00 |
| Pagos | 3,000.00 |
| Ajustes (bonificación) | 100.00 |
| Compras | 2,500.00 |
| Retiros | 0.00 |
| Compras a meses (mensualidades) | 1,000.00 |
| **Subtotal** (8,000 − 3,000 − 100 + 2,500 + 0 + 1,000) | **8,400.00** |
| Comisiones (pago tardío) | 300.00 |
| Intereses ordinarios | 200.00 |
| IVA | 80.00 |
| **Saldo total** (8,400 + 300 + 200 + 80) | **8,980.00** |

| B1 | Importe |
|---|---|
| Total a pagar (= pago para no generar intereses) | 8,980.00 |
| Pago mínimo / mínimo más mensualidades | 450.00 / 1,450.00 |
| Compras a meses (saldo restante) | 6,600.00 |
| Intereses + comisiones + IVA | 580.00 |
| Saldo utilizado (8,400 + 6,600 + 580) | 15,580.00 |
| **Límite disponible** (30,000 − 15,580) | **14,420.00** |

| B4 (saldo a meses) | Monto total | Tasa | Mes | Mensual | Saldo restante |
|---|---|---|---|---|---|
| Compra ficticia A | 7,200.00 | 0 % | 3 de 12 | 600.00 | 5,400.00 |
| Compra ficticia B | 2,000.00 | 0 % | 2 de 5 | 400.00 | 1,200.00 |
| **Suma** | | | | **1,000.00** | **6,600.00** |

| B3 (movimientos) | Importe |
|---|---|
| 20/12 Pago recibido | −3,000.00 |
| 22/12 Bonificación | −100.00 |
| 28/12 Compra ficticia 1 | 1,200.50 |
| 02/01 Compra ficticia 2 | 900.00 |
| 05/01 Compra ficticia 3 | 399.50 |
| Mensualidad 3 de 12 | 600.00 |
| Mensualidad 2 de 5 | 400.00 |
| **Suma** (= subtotal − saldo anterior = 8,400 − 8,000) | **400.00** |

Información general ficticia (B5): CAT 78.4 %, tasa ordinaria 52.00 %, moratoria 78.00 %, saldo promedio diario 7,900.00, pago para saldar en 12 meses 850.00, pagando solo el mínimo 38 meses. Estos valores no cumplen ningún cuadre (no hay) y no están relacionados con ninguna tarjeta real.

**Variantes que se derivan de este documento** (cada una cambia un solo dato): un renglón de la tabla de meses con importe distinto (rompe C5 y C6); un movimiento de más (rompe C4); un IVA distinto (rompe C1 y C2 a la vez); límite disponible con otro importe (rompe C8); disponible **negativo** (utilizado mayor que el límite); fecha límite anterior al corte (rompe V1); terminación de 3 dígitos (rompe V3); una etiqueta ancla renombrada (plantilla no reconocida); la misma plantilla con las columnas en otro orden de lectura (el lector debe seguir leyendo por geometría).

## 11. Riesgos, lo no verificado y límites

**Riesgos**

- **R-1. El PDF real manda.** El formato se describió; no se vio en esta especificación. Los cuadres y la forma de B1 a B5 se confirman en F0. Si el real no cumple una fórmula, se corrige la ficha de plantilla.
- **R-2. Cambios del banco.** Un rediseño rompe el reconocimiento: el efecto es **seguro** (captura manual), no silencioso. Costo: mantener un lector por versión.
- **R-3. Un PDF malformado puede tirar la app o atorarla.** PDFium es nativo: un fallo no es una excepción. El isolate y el tope de tiempo protegen a la **pantalla** (puede cancelar), pero **no detienen un cálculo nativo atorado**. Mitigaciones: los topes de la sección 5 antes de llamar a la librería, nada escrito antes de confirmar (un cierre no deja datos a medias) y la opción de un **proceso hijo** de lectura (P6). El plan B en Dart puro elimina esta clase de fallo.
- **R-4. Cadena de suministro.** Cualquier librería de PDF es código que procesa archivos no confiables. Versión exacta, licencia comprobada y revisión del dueño.
- **R-5. Conciliar el saldo del banco con el libro.** El banco mezcla las mensualidades MSI dentro del saldo y el libro las lleva en cuentas aparte. La comparación del límite (6.3) está pensada para que los totales coincidan (utilizado del banco ≈ saldo de la tarjeta + MSI pendiente del libro), pero es una **hipótesis por verificar** en F0 con casos reales; por eso el aviso solo informa.
- **R-6. Montos en pantalla.** Para verificar, la persona tiene que ver las cifras; la pantalla las oculta al abrir y las muestra con PIN o huella (regla 66). Está pensado para uso en casa.
- **R-7. Doble camino.** `fase-8-reportes-imagen-voz.md` dice que las páginas de estados de cuenta se fotografían en el teléfono para conciliar. Con la decisión del dueño (solo laptop, solo PDF), **ese camino no se usa para estados de cuenta**; hay que actualizar esa especificación al aprobar esta (propuesta al arquitecto).

**No verificado (a comprobar en F0 o al aprobar paquetes)**

- Que la librería principal extrae posiciones por fragmento y no solo texto corrido; sus requisitos de SDK en la línea compatible; su tamaño en Windows y en el APK; dónde baja PDFium y si compila sin red; su aviso de licencias de terceros.
- Si los PDFs del emisor vienen **cifrados** con clave vacía y si la librería los abre; si se necesita contraseña.
- Cómo imprime el emisor las **tarjetas adicionales**, los estados de varias cuentas y las **otras monedas**.
- La licencia exacta y la clave de Syncfusion (plan B), las condiciones de la Community License y que la clave no choque con «sin secretos en el APK».
- `Windows.Media.Ocr` y `Windows.Data.Pdf` (F4, sección 8.3).
- Que los topes de la sección 5 alcancen para un estado de uso intenso.
- Que `file_picker` en Windows entregue el archivo original sin copiarlo a una carpeta temporal.

## 12. Trabajo por agente

| Agente | Entrega |
|---|---|
| **finanzas** | F0 (ficha de plantilla sin datos y topes); dominio: `DocumentoDeTexto`, analizadores de importe, fecha y porcentaje, `EstadoCuentaLeido`, lectores y registro, cuadre, avisos, `ReporteDeForma`; app: extractor y topes, pantalla de vista previa, casos de uso (guardar estado, crear cargos, F2 y F3), ruta solo en Windows; clave en `ClavesId`; pruebas de la sección 14 |
| **backend** | Migración: en `fin_estados_cuenta`, columnas `via` con valor `pdf`, `plantilla`, `pago_minimo_con_msi_centavos`, `iva_centavos`, `limite_credito_centavos`, `limite_disponible_centavos` (la que el dominio ya espera); en `fin_deudas`, `terminacion` (4 dígitos, nulo); aceptar el id derivado sin romper «solo agregar»; la bitácora de importación sin nombre de archivo; pruebas SQL (RLS: la pareja no ve el estado del libro del dueño) |
| **plataforma** | Ruta solo en Windows y no registrada en Android; si el dueño lo aprueba: proceso hijo de lectura (P6) y, en F4, el canal nativo de OCR; `Modo de desarrollador` y compilación con la librería nativa; no se tocan permisos del teléfono |
| **diseno** | Maqueta de la vista previa (campos, cuadre con texto además de color, avisos, estados vacío, cargando, error y «no reconozco este formato») |
| **calidad** | Revisión de cierre de cada fase (D3, D19, R4, R5, R6 y topes); prueba de que no queda ningún PDF ni texto en disco |
| **arquitecto** | Línea `*.pdf` en `.gitignore`; actualizar `fase-8-reportes-imagen-voz.md` (R-7) y `fase-2-finanzas.md` (regla 9: «a mano o leído de PDF»); control de cambios y aprobación del paquete |

## 13. Preguntas para el dueño

| # | Pregunta | Recomendación con la que se escribió |
|---|---|---|
| **P1** | ¿Apruebas que la F0 pruebe **`pdfrx_engine`** (versión exacta por fijar) y, si falla, `syncfusion_flutter_pdf` (con su licencia comunitaria) como plan B? | **Sí** a las dos, en ese orden; el plan C (lector propio) solo si hace falta |
| **P2** | ¿Aceptas el compromiso de **Modo de desarrollador** de Windows para compilar con PDFium y que se baje un binario al compilar? | Sí, en tu laptop; se documenta |
| **P3** | La librería también entraría en el **APK de Android** (misma base de código). ¿Aceptas ese tamaño extra aunque la función no exista en el teléfono? | Sí si la F0 muestra un aumento pequeño; si no, plan B (Dart puro) |
| **P4** | En la vista previa, la casilla «registrar intereses, comisiones e IVA como gasto financiero», ¿sin marcar o marcada? | **Sin marcar** (dijiste «solo con confirmación»); si prefieres marcada, se cambia el valor por omisión sin tocar nada más |
| **P5** | Si el PDF no cuadra o no se reconoce, ¿la captura manual sale **en blanco**, o con lo que se alcanzó a leer como borrador? | **En blanco** (un número mal leído puede sesgar al capturar) |
| **P6** | ¿Quieres leer el PDF en un **proceso aparte** de la app (más seguro contra PDFs que tumban la librería, más trabajo de plataforma)? | **No al inicio**; lo reconsideramos si la F0 muestra fallos |
| **P7** | Las **frases fijas** que identifican al banco (etiquetas del formato, nunca datos tuyos) vivirán en el código del lector y en su ficha. ¿Está bien? | Sí: no contienen datos personales; el resto del texto no se copia |
| **P8** | Los **pagos diferidos** del bloque de línea de crédito (que no son MSI), ¿los mostramos solamente o los convertimos en deuda con costo (Fase 2, regla 11)? | **Solo mostrar** en F2; decidirlo cuando veas uno real |
| **P9** | ¿En qué **orden** quieres los otros emisores de F4 (y me pasas un PDF de cada uno, bajo la excepción de D35)? | Por cuánto debes en cada uno; un lector por emisor |
| **P10** | ¿Aceptas guardar con el corte el **pago mínimo con mensualidades**, el **IVA** y el **límite de crédito** como columnas nuevas (informativas), y la **terminación** en la ficha de la tarjeta? | **Sí**: sin la terminación la app te pregunta la tarjeta cada mes |
| **P11** | ¿Aprobamos el **OCR local de Windows** para PDFs escaneados en F4, o un escaneo siempre termina en captura manual? | **Captura manual** por ahora; el OCR se decide con la F4 |

## 14. Criterios de aceptación

Las pruebas del dominio van en `paquetes/finanzas_dominio/test/` (`dart test`); las de la app, en `app/test/modulos/finanzas/importacion_pdf/` (`flutter test`).

| # | Criterio | Prueba |
|---|---|---|
| **EC1** | **Solo laptop:** en Android y en la tablet no existe el botón ni la ruta, y abrirla regresa al inicio de Finanzas; en Windows existe en Deudas › tarjeta › Estados de cuenta | widget por plataforma |
| **EC2** | **Permisos:** quien no puede escribir en el libro de la tarjeta (pareja en el libro del dueño, cuenta maestra, familiar, cuidador) no ve la función; el libro de Papá solo con el módulo conectado | app |
| **EC3** | **Ficticio completo:** el estado de la sección 10.1 se lee en F1 y produce exactamente: corte 14/01/2027, límite de pago 03/02/2027, total a pagar 898,000, mínimo 45,000, mínimo con MSI 145,000, saldo 898,000, intereses 20,000, cargos (comisiones + IVA) 38,000, IVA 8,000, límite 3,000,000, disponible 1,442,000, CAT 7,840 pb, tasa ordinaria 5,200 pb | `lector_banco_ejemplo_test.dart` |
| **EC4** | **Cuadres C1, C2, C3, C7 y C8** cumplen con el ficticio; C5 y C6 con F2; C4 con F3. Cada variante de la sección 10.1 rompe exactamente los cuadres que dice y **bloquea el guardado** | `cuadre_estado_cuenta_test.dart` |
| **EC5** | **Un cuadre no evaluable bloquea:** si falta un dato necesario (por ejemplo, el saldo anterior), el cuadre no cuenta como cumplido y no se importa | dominio |
| **EC6** | **Disponible negativo (sobregiro):** se lee con signo, C8 cuadra y se guarda con signo; las pantallas de la app siguen mostrando máximo(0, disponible) (D35) | dominio + widget |
| **EC7** | **Importes en centavos enteros:** `1,234.56` → 123456; `$0.00`; negativo con signo antes o después; `1.234,56`, dos signos o texto basura se rechazan; ninguna ruta usa `double` | `analizador_importes_test.dart` |
| **EC8** | **Fechas:** `dd/mm` toma el año del corte y, si cruza el fin de año, el anterior (20/12 → 2026, 05/01 → 2027); fuera del periodo se rechaza; meses en español abreviados y con acentos o mayúsculas distintas se leen igual | `analizador_fechas_test.dart` |
| **EC9** | **Plantilla no reconocida:** una frase ancla renombrada, una ausente, dos lectores que reconocen o ninguno → `plantilla_no_reconocida` y **solo** la captura manual (en blanco, P5); no hay lector genérico | dominio + widget |
| **EC10** | **Versionado:** un lector `@2` y uno `@1` conviven; el estado de `@1` sigue leyéndose; el registro guarda `plantilla` | dominio |
| **EC11** | **Lectura por geometría:** el mismo estado con las líneas en otro orden de lectura y con espacios, NBSP o tildes distintas se lee igual | dominio |
| **EC12** | **Una cuenta, una moneda:** un PDF con dos cuentas, otra moneda o dos plantillas no se importa y se explica | dominio |
| **EC13** | **Lista blanca:** `EstadoCuentaLeido` no tiene campos para nombre, domicilio, cuenta completa ni RFC; una prueba de reflexión sobre la clase y otra de texto con un nombre, una dirección y un número de cuenta inventados verifican que **no aparecen** en nada que se guarde, se muestre en errores o se registre; solo la terminación de 4 dígitos sobrevive | dominio + app |
| **EC14** | **Nunca se guarda el PDF ni su texto:** después de importar, ni el directorio temporal, ni el de la app, ni la base local, ni la cola, ni la bitácora contienen los bytes ni el texto del PDF ni su nombre; la bitácora de importación dice solo «Estado de cuenta (PDF)» | app |
| **EC15** | **Sin red (D3, R2):** la lectura, el cuadre y la vista previa corren con una red que falla ante cualquier conexión; el módulo de lectura no importa paquetes de red ni de servidor (prueba de arquitectura); la pantalla no registra herramientas de GRAVITY ni acepta voz | app + revisión |
| **EC16** | **Entrada hostil, tamaño y tipo:** archivo de más de 5 MiB, de otro tipo, sin `%PDF-` en los primeros 1024 bytes, vacío o truncado → error corto, sin traza ni ruta | `topes_pdf_test.dart` |
| **EC17** | **Entrada hostil, estructura:** muchas páginas (> 30), árbol circular o muy profundo, «bomba» de descompresión, texto de más de los topes y elementos activos se rechazan sin reservar memoria de más y sin tardar más de los tiempos de la sección 5 | adaptador (etiqueta `pdfium`) |
| **EC18** | **Tiempo:** una lectura que pasa de 20 s se cancela desde la pantalla y la pantalla sigue respondiendo | app |
| **EC19** | **Contraseña:** un PDF protegido pide contraseña en un diálogo, admite 3 intentos, no la guarda ni la muestra ni la registra | app (si la librería lo permite) |
| **EC20** | **Sin texto:** un PDF imagen o con menos de 200 caracteres dice «parece una imagen», no adivina y ofrece captura manual; no se llama a ningún OCR | app |
| **EC21** | **Errores sin datos (R6):** los mensajes y excepciones de todos los casos anteriores no contienen importes ni texto del PDF | recorrido de todos los errores |
| **EC22** | **Vista previa:** muestra los campos, una fila por cuadre con texto («Cuadra» o «No cuadra»), los avisos y los botones; **Guardar** apagado mientras haya un cuadre fallido o no haya tarjeta; los montos abren ocultos y piden PIN o huella | widget |
| **EC23** | **Letra al 200 %** en 900 dp (laptop): la vista previa no se desborda y **Guardar** queda a la vista | widget |
| **EC24** | **Nada antes de confirmar:** si la app se cierra o falla antes de **Guardar**, no hay ninguna fila ni movimiento nuevo; guardar necesita señal (como la captura manual) y sin ella lo dice | app |
| **EC25** | **Reimportar:** el mismo estado dos veces no crea un segundo registro («Este corte ya estaba guardado»); el mismo corte con valores distintos agrega una corrección que pasa a ser la vigente; un corte capturado a mano y luego importado queda con el importado como vigente; el id es UUID v5 de `estado-cuenta:<deuda>:<corte>:<huella>` | dominio + app + SQL |
| **EC26** | **Tarjeta:** el emisor y la terminación proponen la tarjeta; sin terminación en la ficha se pide elegirla; sin tarjeta no se guarda; «Recordar la terminación» solo aparece si la columna existe | app |
| **EC27** | **Límite disponible, referencia (R13):** si el del PDF difiere del del libro al corte, se muestra el aviso con las dos cifras y **ni el límite ni el bloqueo cambian**; la importación no ofrece editar el límite; si el límite del PDF difiere del de la ficha solo ofrece «Abrir la ficha» | app |
| **EC28** | **Bloqueo (D35):** lo creado desde un estado de cuenta (`via = 'importacion'`) no se bloquea aunque rebase el límite; las compras siguientes sí se bloquean hasta abonar | app |
| **EC29** | **Cargos del banco (R14):** sin marcar la casilla no se crea ningún movimiento; marcada y confirmada, se crean intereses, comisiones e IVA como gasto financiero desde la tarjeta con fecha de corte e ids derivados; reimportar no los duplica; el aviso de posible duplicado aparece si ya se capturaron | app |
| **EC30** | **Tasa distinta:** si la tasa del PDF difiere de la de la deuda, avisa y pide confirmar; no la cambia sola | app |
| **EC31** | **MSI ocupan límite:** si C7 y C8 cuadran con el saldo restante dentro del utilizado, se informa como evidencia de P8 y **no** cambia la bandera de la tarjeta | dominio + app |
| **EC32** | **F2, MSI:** el ficticio empareja A y B con MSI de la app por monto total y meses; una diferencia de mensualidad o de saldo se muestra y **no modifica el libro solo**; «no está en la app» ofrece crear el MSI con la fecha de compra marcada «estimada»; «en la app y no en el banco» solo avisa; los pagos diferidos no crean MSI | `sincronizar_msi_test.dart` |
| **EC33** | **F3, conciliación:** los siete movimientos del ficticio se emparejan con un libro armado a propósito; se prueban coincide, falta en la app (con **Registrar gasto**, `via = 'importacion'`, id derivado, sin bloqueo) y falta en el banco; una fila empareja con un solo movimiento y viceversa; **nada se edita ni se borra** | `conciliacion_pdf_test.dart` |
| **EC34** | **Descripciones (R19):** el texto de un movimiento no confirmado no se guarda ni se manda a avisos | app |
| **EC35** | **Generador de PDFs:** el generador de pruebas produce PDFs que el adaptador lee (con y sin compresión) y las variantes de la sección 10; **ningún PDF** queda versionado y ninguna prueba abre `data/personal/` ni un PDF real | adaptador + prueba de repositorio |
| **EC36** | **Reporte de forma:** el `ReporteDeForma` de un caso fallido lista frases ancla halladas, líneas por bloque y cuadres fallidos y **no contiene** ningún importe ni texto | dominio |
| **EC37** | **Aprobación y fecha:** ningún paquete de PDF aparece en `pubspec.yaml` hasta que el dueño apruebe uno (versión exacta, ≥ 2 semanas, licencia comprobada); el adaptador es el único archivo que lo importa | revisión + prueba de arquitectura |

## 15. Avance F0/F1: dominio puro (10/dic/2026)

> Lo construido en `paquetes/finanzas_dominio` (Dart puro, sin paquetes nuevos, sin Flutter, sin PDF). **Todas las pruebas usan textos y posiciones armados a mano con cifras inventadas** (la plantilla ficticia de la sección 10.1). El estado real del dueño no está en el repositorio y no se reprodujo. Lo que depende del PDF real o de la librería (extractor, topes de tiempo, contraseña, OCR) **no está hecho ni verificado**.

### 15.1 Qué hay

| Pieza (en `lib/src/estado_cuenta_pdf/`) | Qué hace |
|---|---|
| `documento_de_texto.dart` | `FragmentoDeTexto` (texto, `x`, `y`, ancho), `LineaDeTexto`, `PaginaDeTexto`, `DocumentoDeTexto`. Arma las líneas por la coordenada vertical (tolerancia 3 pt) y ordena por `x`: **el orden de entrada no importa**. `y` crece **hacia abajo**; el extractor convierte desde el sistema del PDF. `TopesDeTexto` con los topes de la sección 5 (30 páginas, 60,000 y 400,000 caracteres, 20,000 fragmentos por página, 6,000 líneas, 1,000 por fragmento, mínimo de 200 caracteres para tener texto) |
| `normalizar_texto.dart` | `normalizarTexto` (minúsculas, sin acentos ni eñe, NBSP y espacios colapsados, sin ancho cero) y `normalizarEtiqueta` (además sin `:` final) |
| `analizadores.dart` | `analizarImporte` (centavos; `$`, signo antes, entre `$` e importe o después; miles con coma; **exactamente dos decimales**; rechaza `1.234,56`, dos signos, paréntesis, `+`, texto extra; máximo 13 cifras enteras), `analizarPorcentaje` (puntos base, hasta dos decimales), `analizarMeses`, `analizarFechaDiaMes` (año deducido del corte; rechaza fuera del periodo), `analizarFechaConMes` (`dd-MMM-aaaa`, mes en español abreviado, `sept`, nombre completo; separadores `-`, `/`, espacio), `terminacionDeCuenta` (**solo los últimos 4 dígitos**) |
| `estado_cuenta_leido.dart` | `EstadoCuentaLeido`: la lista blanca de la sección 6.1 (31 campos en `CampoEstadoCuenta`). **Sus únicos campos de texto son `plantilla`, `emisor` y `terminacion`**; todo lo demás es `int` o `Fecha`. Cada campo es nulo si el PDF no lo trae. El límite disponible conserva su signo. Incluye lo que se guarda (`cargosParaGuardar` = comisiones + IVA, etc.) y `huellaCanonica` (texto de los campos aceptados, sin terminación ni plantilla, para el UUID v5 de R11) |
| `cuadre_estado_cuenta.dart` | `cuadrarEstadoCuenta`: **C1, C2, C3, C7 y C8** sin tolerancia; veredicto `cumple`, `noCumple` o `noEvaluable` (este último **bloquea**, R9). `FormaDeCuadre` fija el «saldo del periodo» de C7 por plantilla. C4 a C6 existen como ids y salen `noEvaluable` hasta F2/F3 |
| `validaciones_estado_cuenta.dart` | V1, V2, V3 (también puerta) y las advertencias que no bloquean: sobregiro, los MSI ocupan límite (evidencia de P8), mínimo mayor que el total, tasa y CAT fuera de rango, fecha límite lejana, cargos de B1 distintos de los de B2, moneda no declarada. `ParametrosDePlausibilidad` con los umbrales |
| `lector.dart` | `LectorEstadoCuenta` (interfaz: `id`, `emisor`, `version`, `reconoce`, `leer`), `FichaDePlantilla` y `LectorPorFicha` (el motor de lectura por geometría). Errores de documento como excepción corta; campos que faltan como `ProblemaDeLectura` |
| `lector_banco_ejemplo.dart` | La ficha y el lector de `banco_ejemplo/tarjeta@1` (ficticia, sección 10.1) |
| `registro_de_lectores.dart` | `RegistroDeLectores` (ids únicos; `detectar`: exactamente uno o `plantilla_no_reconocida`) y `analizar(doc)`: el flujo de la sección 4.1 hasta la vista previa, con `AnalisisDeEstadoCuenta` (`puedeGuardar`, `bloqueos`, cuadres, validaciones, advertencias, reporte). **No guarda nada** |
| `reporte_de_forma.dart` | `ReporteDeForma`: páginas, líneas, frases ancla halladas por lector, líneas por bloque, fallas y campos opcionales ausentes; solo tokens fijos y conteos |
| `errores.dart` | `ErrorEstadoCuenta` (código fijo + detalle fijo, mensaje fijo en español; **nunca** texto del PDF) |

Pruebas nuevas (160; el paquete pasó de 633 a 793): `normalizar_texto_test`, `analizador_importes_test` (EC7), `analizador_fechas_test` (EC8), `documento_de_texto_test` (líneas y topes), `estado_cuenta_leido_test` (EC13, incluida una prueba de **reflexión** sobre la clase), `lector_banco_ejemplo_test` (EC3, EC6, EC11, EC12, EC13 y EC21 en texto), `cuadre_estado_cuenta_test` (EC4, EC5, EC6, EC31 y V1 a V3), `registro_de_lectores_test` (EC9, EC10, EC20), `reporte_de_forma_test` (EC36), `arquitectura_estado_cuenta_test` (EC15 y EC37 en lo que toca al dominio: ningún `import` fuera del paquete, nada impreso, nada de `double` en dinero ni tasas, ningún PDF versionado). Ayuda: `test/ayuda_estado_cuenta.dart` (arma el estado ficticio con posiciones y sus variantes).

### 15.2 Ficha de plantilla `banco_ejemplo/tarjeta@1` (sin cifras ni datos)

Es la ficha **ficticia**. La del banco real del dueño se escribe igual (misma estructura) cuando él pruebe con su estado y reporte, con el `ReporteDeForma`, qué no se reconoce; no se escribe antes porque las frases fijas del banco real no se conocen y no se inventan (R-1).

- **Id y versión:** `banco_ejemplo/tarjeta@1`; emisor `banco_ejemplo`.
- **Frases ancla obligatorias** (se buscan como texto normalizado contenido en alguna línea): el nombre de la institución («Banco Ejemplo»), el título del producto («Estado de cuenta de tarjeta de crédito») y los encabezados de B1 («Resumen de pago y línea de crédito»), B2 («Resumen de movimientos») y B5 («Información general»). **Opcionales** (solo cuentan líneas): B3 («Movimientos del periodo») y B4 («Detalle de compras a meses»).
- **Orden y bloques:** una sola columna de bloques apilados (B1, B2, B3, B4, B5), cada encabezado en su propia línea, aunque pasen a otra página. Un bloque va desde su encabezado hasta el siguiente. Lo anterior a B1 es la `cabecera` (cuenta y moneda).
- **Cabecera:** `Número de cuenta` con el número a su derecha (solo se conservan los últimos 4 dígitos; si el texto trae dos terminaciones distintas en todo el documento: `varias_cuentas`); `Moneda` (se admiten «Pesos mexicanos», «Pesos», «MXN», «Moneda nacional»; otra: `moneda_no_admitida`; ausente: se asume pesos con advertencia).
- **B1:** las fechas van en una **rejilla con la etiqueta arriba y el valor justo debajo, en la misma columna**: `Periodo` (formato «dd-MMM-aaaa al dd-MMM-aaaa»; se toma el inicio), `Fecha de corte`, `Fecha límite de pago`. Los importes van **a la derecha de su etiqueta**, con o sin un `$` suelto antes: `Total a pagar`, `Pago mínimo`, `Pago mínimo más mensualidades sin intereses` (opcional), `Límite de crédito`, `Saldo restante de compras a meses`, `Pagos diferidos` (opcional), `Intereses, comisiones e IVA` (opcional), `Saldo utilizado`, `Límite disponible` (con signo).
- **B2** (todos obligatorios, importe a la derecha): `Saldo anterior`, `Pagos`, `Ajustes`, `Compras`, `Retiros`, `Mensualidades de compras a meses`, `Subtotal`, `Comisiones`, `Intereses ordinarios`, `IVA`, `Saldo total`. Se imprimen **sin signo** y los pagos y ajustes se restan en C3.
- **B5** (todo opcional): `CAT`, `Tasa de interés ordinaria`, `Tasa de interés moratoria` (porcentaje), `Saldo promedio diario`, `Base para el cálculo de intereses`, `Pago para saldar en 12 meses` (importe), `Meses para saldar pagando solo el mínimo` (entero).
- **Forma de C7:** «saldo del periodo» = **subtotal** de B2.
- **Cómo se busca un valor:** primero a la derecha de la etiqueta en la misma línea (se prueban 1, 2 y 3 fragmentos seguidos, para un `$` suelto) y, si no, en la línea inmediatamente inferior (a no más de 40 pt) cuyo fragmento caiga en la columna de la etiqueta (± 10 pt). El número de cuenta toma el resto de la línea. Si nada se interpreta con el analizador estricto: `campo_no_encontrado`.

### 15.3 Puntos de extensión (no construidos)

- **F2 (B4):** agregar a `EstadoCuentaLeido` las filas de saldo a meses y la rama de **C5 y C6** en `cuadrarEstadoCuenta` (ya existen sus ids). La ficha declara el bloque `b4` (hoy solo se cuentan sus líneas).
- **F3 (B3):** agregar los movimientos y **C4**; `analizarFechaDiaMes(texto, corte:, desde:)` ya deduce el año y rechaza fuera del periodo (EC8).
- **F4:** otro emisor es otra `FichaDePlantilla` (y su lector `LectorPorFicha`) agregada a `RegistroDeLectores`, con su ficha y sus pruebas. Un `@2` del mismo emisor **no borra** el `@1`. El OCR local de Windows (aprobado por el dueño) produce un `DocumentoDeTexto` igual que el extractor: **el dominio no cambia**.
- **App:** el extractor entrega un `DocumentoDeTexto` con `DocumentoDeTexto.desdeFragmentos` (que aplica los topes de texto). La app hace la huella (hash de `huellaCanonica`), el UUID v5 en `ClavesId`, los avisos que necesitan el libro («límite disponible distinto», «límite de la ficha distinto», «tasa distinta», «fecha límite distinta», «posible duplicado de cargos») y los casos de uso. Los topes de archivo, tiempo, contraseña y elementos activos son del extractor.
- **Backend:** no falta nada nuevo para F1. La migración `20261160000000_finanzas_estados_cuenta_columnas.sql` ya trae `via = 'pdf'`, `plantilla`, las columnas informativas y `fin_deudas.terminacion`.

### 15.4 Criterios de la sección 14 y su estado

| Estado | Criterios |
|---|---|
| **Cubiertos en el dominio** | EC3, EC4 (C1, C2, C3, C7, C8 y las variantes que les tocan), EC5, EC6 (la parte de dominio), EC7, EC8, EC9, EC10, EC11, EC12, EC13 (la parte de dominio), EC20 (la parte de dominio: `sin_texto`), EC21 (la parte de dominio), EC31 (la parte de dominio), EC36, y de EC15 y EC37 lo que toca al dominio |
| **Pendientes (necesitan la app o la librería)** | EC1, EC2, EC14, EC15 (red en la app), EC16 a EC19, EC22 a EC30, EC32 a EC35, EC37 (el adaptador) |
| **Pendientes por su fase** | EC4 en C4, C5 y C6 (F2 y F3), EC32, EC33 |

### 15.5 Contradicciones y decisiones que necesito del dueño

| # | Qué pasó | Recomendación |
|---|---|---|
| **A1** | **La variante «IVA distinto» no rompe solo C1 y C2.** La sección 7 define `cargos = int + cms + iva` con los datos de B2 y C7 usa `cargos`; un IVA distinto en B2 (con total, saldo y utilizado sin cambiar) rompe también C7. La sección 10.1 y EC4 dicen «C1 y C2 a la vez». Implementé C7 **como está escrito** y la prueba afirma `C1`, `C2` y `C7` | **Corregir el texto de la sección 10.1 y EC4** («rompe C1, C2 y C7»). La alternativa (que C7 use la línea «Intereses, comisiones e IVA» de B1) quitaría independencia a C7; hoy esa línea solo genera la advertencia «cargos de B1 distintos» |
| **A2** | **Signo de pagos y ajustes en B2.** Supuse que se imprimen sin signo y se restan (sección 10.1) y V2 rechaza `pagos` o `compras` negativos. Si el banco real los imprime con signo, V2 los bloquearía | Confirmarlo con el estado real en la prueba del dueño. Si difiere, se agrega un `signo` por campo en la ficha (cambio local a esa plantilla) |
| **A3** | **Negativos entre paréntesis o con «CR».** El analizador estricto solo acepta `-`, `−` (U+2212) y el signo al final. Un importe `(1,234.56)` se rechaza como `importe_invalido` | Mantener la rigidez (R10) y agregar el formato **solo** si el estado real lo usa, con prueba |
| **A4** | **Umbrales de plausibilidad** (advertencias, no puertas): tasa ordinaria > 200 %, CAT > 400 %, fecha límite a más de 60 días del corte. Son míos | Ajustarlos con tus estados; están en `ParametrosDePlausibilidad` |
| **A5** | **Moneda no declarada:** si el PDF no trae una línea de moneda, asumo pesos y lo aviso sin bloquear. Una moneda declarada distinta de pesos sí bloquea | Confirmar si tu estado imprime la moneda; si no, queda la advertencia |
| **A6** | **Dos plantillas del mismo emisor:** el detector usa «contiene» sobre texto normalizado, así que una plantilla `@2` cuyas frases ancla incluyan todas las de `@1` haría que **ambas** reconocieran el PDF y entonces no se reconocería ninguna (R8). Regla para quien escriba una ficha nueva: **al menos una frase obligatoria propia que la otra plantilla no contenga** (una prueba lo ejercita) | Dejarlo así y anotarlo en la ficha de cada plantilla |
| **A7** | **«PDF imagen» y «ninguna frase ancla».** La sección 8.3 manda el mensaje «parece una imagen» cuando el texto es < 200 caracteres **o** cuando no aparece ninguna frase ancla. El dominio solo devuelve `sin_texto` en el primer caso; con texto suficiente y ninguna ancla devuelve `plantilla_no_reconocida` | Dejarlo: la pantalla puede decidir con el `ReporteDeForma` si todas las anclas salieron «no» y usar el mensaje de imagen |
| **A8** | **Registro por omisión.** `RegistroDeLectores.predeterminado()` contiene hoy solo el lector ficticio. Cuando exista el lector del banco real, el ficticio debería quedar solo para pruebas y desarrollo | Sacarlo del registro de la versión que usa el dueño al agregar el real |
| **A9** | **Etiqueta de la terminación.** Leo la terminación de «Número de cuenta». En el estado real puede llamarse de otra forma (por ejemplo, «Número de tarjeta») o venir enmascarada | Se resuelve en la ficha real (la ficha admite varias etiquetas por campo); un número enmascarado ya se lee bien |

### 15.6 Qué no se verificó

- Nada contra un PDF real ni contra la librería de PDF: el dominio solo ve `DocumentoDeTexto`. **Que `pdfrx_engine` entregue fragmentos con posiciones fiables es justo la prueba de piso (F0) que sigue abierta**, así como que las coordenadas lleguen con `y` hacia abajo y con ancho por fragmento (si la librería no da el ancho, se estima con 5 pt por carácter, que puede fallar en la prueba de columnas).
- La tolerancia vertical (3 pt), la de columna (10 pt) y el salto máximo (40 pt) son valores razonables, **no calibrados con un estado real**.
- Los topes de la sección 5 están implementados para el texto; los de archivo, tiempo, contraseña y elementos activos son del extractor y no existen todavía.
- Estado de las pruebas en la fecha de este avance: `dart analyze` sin hallazgos nuevos (quedan 2 anteriores a este trabajo, en `reportes.dart` y `alertas.dart`) y `dart test` en verde (793 pruebas).

## 16. Avance F0/F1: la parte de la app, solo laptop (10/dic/2026)

> Lo construido en `app/lib/modulos/finanzas/importacion_pdf/` (carpeta nueva), su ruta, la dependencia y sus pruebas en `app/test/modulos/finanzas/importacion_pdf/`. **Todas las pruebas usan PDFs inventados generados en la propia prueba** («Banco Ejemplo», terminación 0000); no hay ningún PDF ni cifra real en el repositorio (lo vigila una prueba de arquitectura). El dominio (`paquetes/finanzas_dominio`) **no se tocó**. No hay migraciones.

### 16.1 Librería elegida: `pdfrx_engine 0.9.3` (plan B no necesario)

- **Versión fijada sin `^`:** `pdfrx_engine: 0.9.3` en `app/pubspec.yaml` (publicada el 17/nov/2026, más de dos semanas; requiere Dart `^3.13.0`, el SDK del proyecto es `^3.13.5`). Las versiones 0.9.4 en adelante piden Dart `^3.14` y **no** se usaron.
- Trae `pdfium_dart 0.4.3` (un *build hook* de Dart que **descarga PDFium compilado de `github.com/bblanchon/pdfium-binaries` al compilar**, para cada destino, y compila una pequeña biblioteca de C con `native_toolchain_c`), más `archive`, `image`, `posix` y `rxdart`. `flutter pub get` resolvió, `flutter analyze` pasó, y el hook corrió en este entorno (Linux x64) de modo que `flutter test` usa PDFium de verdad.
- **El adaptador es el único archivo que importa la librería:** `extractor_pdfrx.dart` (clase `ExtractorPdfrx`, interfaz `ExtractorDeTextoPdf` en `extractor_texto_pdf.dart`). Pasarse a `syncfusion_flutter_pdf` (plan B) es escribir otro adaptador con la misma interfaz y cambiar una línea en `proveedores_importacion_pdf.dart`; una prueba de arquitectura vigila que ningún otro archivo (de `lib` ni de `test`) importe `pdfrx`.
- **Qué usa de la librería:** `PdfDocument.openData` con un nombre de origen fijo (`'memoria'`, para que la librería no calcule nada con el contenido ni el nombre), `isEncrypted`, `pages`, `rotation`, `height` y `loadText()` (texto y caja de cada carácter). No renderiza páginas, no abre enlaces, no ejecuta nada.
- **Contraseña:** el adaptador pasa un proveedor de contraseña que siempre devuelve `null`: un PDF con contraseña se rechaza (`con_contrasena`). EC19 (diálogo de contraseña con 3 intentos) **no se construyó**: el dueño aprobó rechazarlo con un mensaje (pendiente de pedirlo si hace falta).

### 16.2 Prueba de piso (F0) y topes

`extractor_pdfrx_test.dart` (etiqueta `pdfium`) genera PDFs inventados con `generador_pdf.dart` (PDF 1.4 hecho a mano: Helvetica, con y sin compresión Flate, cifrado RC4 con contraseña o con clave vacía, JavaScript, Launch, archivo incrustado, árbol de páginas circular, «bomba» de descompresión, sin texto, páginas giradas, truncado) y verifica contra la librería real:

- que **cada fragmento llega con posición** (`x`, `y` hacia abajo y ancho), con y sin compresión, y que el estado ficticio completo hecho PDF pasa por el lector del dominio y **`puedeGuardar` es verdadero** (también con el orden de las líneas barajado);
- los topes: archivo de más de 5 MiB, vacío, sin `%PDF-` en los primeros 1024 bytes, truncado, más de 30 páginas (31 rechaza, 30 acepta), árbol circular, bomba de descompresión de 32 MiB, páginas giradas, tiempo de extracción de 20 s y cancelación desde la pantalla;
- contraseña, cifrado (incluida clave vacía: **se rechaza por omisión**, con la constante `aceptarCifradoConClaveVacia` en `ConfiguracionDelExtractor` para cambiarlo) y elementos activos (`/JavaScript`, `/JS`, `/Launch`, `/EmbeddedFile`, `/XFA`, `/RichMedia`), que se buscan en los bytes **antes** de abrir y no se ejecutan;
- que la extracción **no deja archivos nuevos** en el directorio temporal.

**Resultado en Linux x64 (este entorno): 16 de 16 en verde**, con PDFium real. La prueba **no se omite en silencio**: solo se salta si se pone `GRAVITY_OMITIR_PDFIUM=1`, e imprime un aviso. **No se pudo correr en Windows** (no hay Windows aquí): hay que correrla en la laptop del dueño: `cd app && flutter test --tags pdfium test/modulos/finanzas/importacion_pdf/extractor_pdfrx_test.dart`.

Cómo se arman los fragmentos (`armado_de_fragmentos.dart`, Dart puro, probado sin PDF): PDFium da **la caja ajustada al dibujo de cada carácter** (una «a» mide menos que una «T»), no la caja de la línea. Por eso los umbrales son múltiplos de una altura de referencia de la página (percentil 85 de la altura de letras y dígitos): hueco mayor que 1.2 alturas = otra columna; mayor que 0.4 = un espacio; cambio de altura mayor que 1.0 = otra línea. La `y` de un fragmento es la mediana del centro vertical de sus letras y dígitos, convertida de «hacia arriba» a «hacia abajo» restando de la altura de la página. El ancho sale de las cajas; si no hay, el dominio lo estima (5 pt por carácter).

| Tope | Valor | Dónde |
|---|---|---|
| Archivo | 5 MiB (se mira antes de leer y mientras se lee por pedazos) | `TopesDePdf.bytes` |
| Cabecera | `%PDF-` en los primeros 1024 bytes | `TopesDePdf.bytesDeCabecera` |
| Extracción | 20 s (apertura y texto de todas las páginas) | `TopesDePdf.tiempoDeExtraccion` |
| Páginas y texto | 30 páginas y los topes de caracteres del dominio | `TopesDeTexto` (dominio) |
| Lectura y cuadre | 5 s de referencia (es síncrono y tarda milisegundos) | `TopesDePdf.tiempoDeLectura` |

### 16.3 Piezas de la app

| Archivo (en `importacion_pdf/`) | Qué hace |
|---|---|
| `errores_pdf.dart`, `topes_pdf.dart` | Códigos y mensajes fijos en español del archivo y la librería (nunca texto, importes, nombre ni ruta); topes y revisión de bytes |
| `armado_de_fragmentos.dart`, `extractor_texto_pdf.dart`, `extractor_pdfrx.dart` | Convierte las cajas de la librería en `DocumentoDeTexto`; interfaz del extractor; **el único adaptador** |
| `lector_de_pdf.dart` | Del archivo al `AnalisisDeEstadoCuenta`; **nunca lanza** por un PDF raro: devuelve leído, no reconocido, imagen, fallido o cancelado |
| `claves_id_pdf.dart` | Huella (SHA-256 de `huellaCanonica`) y UUID v5 de `estado-cuenta:<deuda>:<corte>:<huella>` y de los cargos del banco |
| `servicio_estado_cuenta_pdf.dart` | Tarjetas candidatas (solo donde se puede escribir), avisos de la vista previa (6.3) y **guardar**: `via = 'pdf'`, `limite_disponible_origen = 'pdf'`, reimportar no duplica, una corrección entra como la más reciente, cargos del banco solo con la casilla |
| `vista_previa_pdf.dart`, `pantalla_importar_estado_cuenta_pdf.dart` | La pantalla: inicial, leyendo (con **Cancelar**), error, «parece una imagen», «no reconozco este formato» y la vista previa |
| `ruta_importar_estado_cuenta_pdf.dart`, `proveedores_importacion_pdf.dart` | La ruta `/finanzas/importar-estado-cuenta`, el botón de entrada y los proveedores (extractor, selector de archivos, servicio) que las pruebas reemplazan |

**Ruta y botón (solo laptop).** `GoRoute` con `exigeAccion(Accion.escribir)` y `redirect` que, si el dispositivo no es laptop, regresa a `/finanzas` (el mismo patrón de las demás secciones `_soloLaptop`; en la tablet además pasa por su pantalla de entrada). El botón «Importar estado de cuenta (PDF)…» está en Finanzas › Importar (`importar.dart`, un cambio de 4 líneas) y **no se dibuja** si `importacionPdfDisponibleProvider` es falso (solo `TipoDispositivo.laptop`, es decir Windows). La ruta está registrada en `rutasFinanzas()` para todas las plataformas porque ese es el único lugar donde se arman las rutas; en Android **existe en el código pero es inalcanzable** (redirige) y el botón no se dibuja. No se agregó ningún permiso de Android.

**Vista previa.** Encabezado «Estado de cuenta de {emisor}, terminación {0000}, corte {fecha}» y plantilla; campos por bloque con «No viene en este estado» donde falta; **una fila por cuadre con texto** («Cuadra», «No cuadra», «No se pudo comprobar») además del icono y el color, con las dos cifras; advertencias del dominio; selector de tarjeta; avisos (límite disponible distinto, límite de la ficha distinto con «Abrir la ficha», sobregiro, tasa distinta que **pide confirmar**, fecha límite distinta, posible duplicado de cargos); casilla de cargos **sin marcar** y, si se marca, una **confirmación** con las cifras; motivo obligatorio solo en el libro de Papá; barra fija abajo con **Descartar** y **Guardar**. El límite disponible **negativo** se muestra con su signo y sin recortar (las cifras se parten en renglones, no se cortan con puntos). Los montos **abren ocultos**. Si el PDF no cuadra o no se reconoce, **Guardar queda apagado** y «Capturar a mano (en blanco)» abre el diálogo ya existente `DialogoEstadoDeCuenta` **sin pasarle nada de lo leído** (decisión del dueño). «No reconozco este formato» muestra el reporte de forma (solo tokens y conteos) **para leerlo en pantalla**: no se copia (Finanzas no usa el portapapeles ni texto seleccionable, D3) y el aviso ya no pide copiarlo (revisión B-1, 11/dic/2026).

### 16.4 Criterios de la sección 14: estado tras esta tanda

| Estado | Criterios |
|---|---|
| **Cubiertos con pruebas de la app** | EC1 (ruta y botón por dispositivo; **la ubicación «Deudas › tarjeta › Estados de cuenta» del criterio no se hizo**, ver 16.6), EC2 (en lo que toca a la cuenta maestra y a quien no escribe), EC9 (captura en blanco), EC13 (nada de los datos inventados en pantalla), EC15 (prueba de arquitectura: sin red, sin `dart:io`, sin imprimir; la «red que falla» no se hizo), EC16, EC17 (adaptador, etiqueta `pdfium`), EC18, EC20, EC21 (mensajes fijos sin cifras), EC22, EC23, EC24, EC25, EC27 (avisos con las dos cifras; no edita el límite), EC29, EC30, EC35, EC37 |
| **Cubiertos solo en parte** | EC14 (el extractor no deja archivos en el temporal y el módulo no escribe: lo vigilan la prueba del adaptador y la de arquitectura; **no se probó** la base local, la cola ni la bitácora), EC26 (la tarjeta se propone por el emisor; **no hay terminación en la ficha**, ver 16.5), EC28 (los cargos entran con `via = importacion`; la prueba de bloqueo por límite es de la parte de Finanzas) |
| **No construidos** | EC19 (contraseña con diálogo), EC31 (la parte de la app: la evidencia de P8 solo llega como advertencia del dominio), EC32 a EC34 (F2 y F3) |

### 16.5 Lo que falta en el modelo de la app o del servidor (recomendación)

No escribí migraciones ni toqué el modelo de datos de Finanzas (no son mis carpetas). Con lo que hay, **se guarda todo lo que el modelo actual admite** y esto queda fuera:

1. **`EstadoDeCuenta` y `filaEstadoDeCuenta` no tienen `plantilla`, `pago_minimo_con_msi` ni `iva`** (la migración `20261160000000_finanzas_estados_cuenta_columnas.sql` ya trae las columnas). Hoy el corte se guarda sin ellos. *Recomendación:* agregar los tres campos opcionales al modelo, a la fila y al repositorio de Supabase; el servicio ya tiene los valores a mano.
2. **`Deuda` no tiene `terminacion`** (la columna `fin_deudas.terminacion` existe). Por eso la tarjeta se propone solo por el emisor y, si hay duda, la persona elige; no se ofrece «Recordar la terminación» (EC26). *Recomendación:* agregar `terminacion` a `Deuda` y a su fila; la pantalla ya lista las tarjetas con su libro.
3. **Las claves de id** (`ClavesIdPdf`) viven en esta carpeta porque `ClavesId` no es mía. *Recomendación:* moverlas a `ClavesId` y que la prueba de SQL de EC25 use las mismas.
4. **El borrador no se guarda en el teléfono** (a propósito, R3): si la app se cierra antes de **Guardar** no queda nada.

### 16.6 Decisiones que necesito del dueño

| # | Decisión | Recomendación |
|---|---|---|
| **D-1** | **PDF cifrado con clave vacía.** Algunos bancos cifran el estado con una clave vacía; PDFium los abre sin pedir contraseña. Hoy se **rechazan** (lo pedido: «cifrado se rechaza») | Dejarlo así hasta ver si el banco del dueño lo hace; abrirlos es cambiar una constante (`aceptarCifradoConClaveVacia`) y ya hay una prueba que lo cubre |
| **D-2** | **Dónde está la entrada.** Está en Finanzas › Importar, que solo ve quien administra el hogar. Quien escribe en su propio libro pero no administra (por ejemplo la pareja en el suyo) **no ve el botón** aunque la ruta sí la deja entrar. EC1 pide «Deudas › tarjeta › Estados de cuenta» | Agregar el botón en la ficha de la deuda (carpeta de Finanzas, junto a «Estado de cuenta») y dejar el de Importar como segundo acceso |
| **D-3** | **PDFium dentro de la app de Android.** El hook de `pdfium_dart` baja PDFium para **todos** los destinos, así que el APK crecerá (unos MB por arquitectura) aunque la función no se use en el teléfono | Si el tamaño del APK importa, mover la función a un paquete solo de escritorio o excluirla del destino Android en la tanda de integración; la prueba de CI de Android dirá cuánto pesa |
| **D-4** | **Ruta registrada en todas las plataformas.** La ruta se arma en `rutasFinanzas()`, que no sabe de plataformas; en Android redirige. Si se prefiere **no registrarla** en Android, hay que pasarle a `rutasFinanzas()` el tipo de dispositivo (cambio del módulo de Finanzas y de la plataforma) | Dejar el redireccionamiento (es lo mismo que hacen Arranque, Importar y Ajustes) |

### 16.7 Qué no se verificó

- **Compilación nativa de Windows y de Android.** En este entorno solo corren `flutter analyze` y `flutter test` en Linux. **No se compiló** `flutter build windows` ni `flutter build apk`. Riesgos concretos: el hook de `pdfium_dart` necesita red hacia GitHub al compilar (en CI y en la laptop) y un compilador de C (en Windows, Visual Studio con «Desarrollo para el escritorio con C++», que Flutter ya exige; en Android, el NDK); Windows necesita el **Modo de desarrollador** activado para los enlaces simbólicos de los plugins; el tamaño del APK (D-3); y el aviso de licencia de PDFium (BSD) en la pantalla de licencias.
- **El selector de archivos en Windows** (`file_picker`): se asume que `lengthSync()` y `readAsByteStream()` funcionan sobre el archivo elegido; si el plugin copia el PDF a una carpeta temporal, **esa copia no la borra esta función** (EC14 pide que no quede nada). Hay que mirar la carpeta temporal en la laptop después de importar.
- **Un estado de cuenta real.** Los umbrales de `armado_de_fragmentos.dart` (1.2, 0.4 y 1.0 alturas) están calibrados con la fuente Helvetica de los PDFs inventados y con las cajas que PDFium da; **no se probaron con la fuente ni la maquetación de un banco real**. La plantilla ficticia es la única registrada.
- **Un PDF que PDFium se tarde en abrir de verdad.** El tope de 20 s protege a la pantalla (el usuario puede cancelar y la lectura se abandona), pero una llamada nativa bloqueada **no se puede detener** desde Dart; la librería corre en su propio aislado y no se creó otro proceso (decisión: sin proceso hijo al inicio).
- Pruebas ejecutadas: ver el reporte de la tanda.

### 16.8 Acceso desde la ficha de la tarjeta (11/dic/2026)

El segundo acceso de EC1 quedó hecho: el botón «Leer estado de cuenta en PDF» aparece en la ficha de la deuda de clase tarjeta, junto a «Estado de cuenta», solo en la laptop y solo para quien puede escribir en ese libro. Abre el lector con esa tarjeta ya propuesta. El de Finanzas › Importar se conserva. Esto reemplaza lo que dicen las secciones 16.4 y 16.6 (D-2) sobre que la ubicación de EC1 no estaba hecha.

### 16.9 Revisión M-4 y B-1/B-5: lo que se corrigió y lo que no (agente finanzas, 11/dic/2026)

La revisión de calidad (`docs/revisiones/fase-8-finanzas-alimentacion-pdf.md`, M-4) señaló cuatro riesgos de tratar el PDF como entrada hostil. Esto es lo que se hizo y lo que queda.

**Corregido (con pruebas con PDFs inventados, sin PDFs reales):**

1. **El escaneo de elementos activos (`topes_pdf.dart`) ahora lee los bytes nombre por nombre, como PDF** (ISO 32000-1, 7.3.5), en una sola pasada de tiempo lineal. Antes buscaba la cadena `/JS` y daba por terminado el nombre en cualquier byte que no fuera letra o dígito. Tres consecuencias:
   - **Menos falsos rechazos.** Los bytes de un flujo comprimido (por ejemplo, un logotipo) parecen aleatorios; con la regla vieja un archivo tenía del orden de 1 % de probabilidad por cada 200 KB de traer `/JS` por azar y se rechazaba con «trae elementos activos». Con el final de nombre exacto (un nombre termina en espacio en blanco o delimitador; un byte alto sigue el nombre) es unas doce veces menor.
   - **Menos evasiones.** Los nombres escritos con `#xx` (`/J#53` es `/JS`; `/Java#53cript`) ahora se ven; antes pasaban.
   - **`/EmbeddedFiles` (el árbol de nombres del catálogo) sigue sin contar:** el nombre completo es distinto.
2. **Un archivo adjunto (`/EmbeddedFile`) tiene su propio código** (`con_archivo_adjunto`, «Este PDF trae un archivo adjunto y no se abre…») distinto de `con_elementos_activos`. Así, si el estado real del dueño se rechaza, el mensaje dice **cuál** de las dos cosas fue, sin ver el archivo. Un adjunto no ejecuta nada y este lector nunca lo abre (solo usa la API de texto), pero **se sigue rechazando por omisión** (sección 5, decisión del dueño): aceptarlo es **una sola constante**, `TopesDePdf.aceptarArchivosAdjuntos`, que sigue rechazando `/JavaScript`, `/JS`, `/Launch`, `/XFA` y `/RichMedia`. Hay prueba de las dos posturas.
3. **B-1:** el aviso «No reconozco este formato» ya no pide «copiar» el reporte de forma; dice que se lea en pantalla. Prueba incluida (sin `SelectableText`, sin la palabra «copia»).
4. **B-5:** la pantalla se prueba a 360 dp con letra 2.0, con 48 dp en los botones, en los cuatro estilos de día y de noche y con las guías de contraste y de zonas táctiles de Flutter, en cada estado (inicial, leyendo, vista previa con sobregiro, no cuadra, formato no reconocido, parece una imagen, contraseña y archivo adjunto).

**No corregible desde la app (y por qué), con recomendación:**

| # | Riesgo | Por qué no se corrige aquí | Recomendación |
|---|---|---|---|
| M-4.1 | `loadText()` carga **todo** el texto de la página en memoria **antes** de que se apliquen los topes de caracteres (el tope por página y el total se comprueban **después**, antes de armar fragmentos: ahí sí protegen). | `pdfrx_engine 0.9.3` solo ofrece `loadText()` completo (`PdfPage.loadText`); no expone el conteo de caracteres ni una lectura parcial. Lo que sí lo acota: archivo de 5 MiB, 30 páginas y los 20 s de tiempo máximo. Medirlo y acotarlo de verdad pide `FPDFText_CountChars` de `pdfium_dart`, que **no es una dependencia directa** (agregarla es un paquete nuevo: decisión del dueño). | Medir la memoria con un PDF inventado de 30 páginas densas (≈ 60 000 caracteres por página) en la laptop del dueño antes de darlo por bueno. Si pasa de unos cientos de MB, o bien (a) declarar `pdfium_dart` como dependencia directa y consultar el conteo antes de `loadText()` (un cambio en `extractor_pdfrx.dart`, el único archivo que toca la librería), o bien (b) bajar el tope de archivo a 2 MiB (un estado de cuenta real pesa decenas o cientos de KB). |
| M-4.2 | El escaneo **no ve dentro de objetos comprimidos** (`/Type /ObjStm`) ni dentro de flujos con filtros: un `/JS` guardado dentro de un objeto comprimido pasa. | Ver dentro exige descomprimir (Flate) con un tope, y el módulo tiene prohibido `dart:io` (prueba de arquitectura, R3) y no hay paquete de compresión como dependencia directa. Un adjunto **no** puede esconderse así: su diccionario es un flujo, y los flujos nunca van dentro de un objeto comprimido, por eso `/EmbeddedFile` siempre se ve. | Dejarlo como está y escrito: es una red limitada; la defensa de fondo es **no ejecutar nada** (solo texto, sin dibujar, sin enlaces, sin formularios). Si se quiere cerrar, `package:archive` (ya llega por `pdfrx_engine`) permitiría inflar con tope de 8 MiB; es una dependencia directa nueva y se decide aparte. |
| M-4.3 | Un **estado real puede traer `/EmbeddedFile`** (por ejemplo, el XML de una factura o un certificado) y hoy se rechazaría. | Es una decisión de política del dueño (sección 5), no un error. No se verificó con ningún PDF bancario real. | **Decisión D-5 (nueva):** esperar a que el estado real del dueño se rechace. Si el código que sale es `con_archivo_adjunto`, cambiar `TopesDePdf.aceptarArchivosAdjuntos` a `true` (una línea, con prueba) es seguro: el adjunto nunca se abre. Si sale `con_elementos_activos`, hay un programa en el PDF y **no** se acepta. |
| M-4.4 | **PDFium queda fijado** (`chromium/8125`, por `pdfium_dart 0.4.3`) y no recibe correcciones de seguridad sin subir `pdfrx_engine` a mano. | Es una decisión de mantenimiento, no de código. | **Política escrita (propuesta):** cada trimestre, y siempre que se publique una alerta de PDFium, revisar si hay una versión nueva de `pdfrx_engine` (misma regla de la Fase 0: versión fijada exacta, con más de dos semanas de publicada, con la CI de Android y Windows en verde), correr `flutter test --tags pdfium` en la laptop y anotar la fecha de la última revisión en esta sección. **Última revisión: ninguna todavía** (versión fijada el 10/dic/2026: `pdfrx_engine 0.9.3`; no se consultó si hay una nueva). |
| M-4.5 | **R-3:** el tiempo máximo (20 s) protege la pantalla, no detiene PDFium si se atora. | Un código nativo no se puede interrumpir desde Dart; lanzar otro proceso está descartado (sin proceso hijo, sección 16.7). | Dejarlo como está; si el dueño nota la laptop atorada con un PDF, cerrar la app y reportar el código (no el archivo). |

**Qué no se verificó:** ningún PDF real de un banco (ni se compartió ninguno con el repositorio); ni la tasa real de falsos rechazos (solo la estimada por la probabilidad de los bytes aleatorios y por una prueba con bytes pseudoaleatorios de generador fijo); ni la memoria ni el tiempo de PDFium con un PDF muy denso o hostil; ni Windows (la etiqueta `pdfium` solo corrió en Linux x64).


### 16.10 Avisos de licencia de PDFium y de pdfrx (hallazgo M-3, 11/dic/2026)

Hecho (agente diseno): la pantalla de licencias de la app (`LicensePage`, alimentada por `LicenseRegistry`) ahora muestra, además de las cinco fuentes (SIL OFL 1.1), estos avisos de PDFium con **texto real, sin modificar**, guardados en `app/assets/licencias/` y declarados en `app/pubspec.yaml`; el registro está en `app/lib/diseno/licencias.dart` (`licenciasNativas`):

| Aviso | Archivo | De dónde sale el texto |
|---|---|---|
| `PDFium` (BSD de 3 cláusulas del proyecto + Apache-2.0) | `PDFium.txt` | `pdfium.txt` de las licencias de compilación de `pdfium-binaries` |
| `pdfium-binaries` (MIT) | `pdfium-binaries-MIT.txt` | `pdfium-binaries.txt`, misma fuente |

Prueba: `app/test/diseno/licencias_test.dart` (los textos existen, están en el `pubspec` y en el registro, no se duplican al registrar dos veces, y la pantalla se ve sin desbordes, con contraste y zonas táctiles de 48 dp a 360 dp con letra 2.0 en los cuatro estilos, de día y de noche, tanto la lista como el texto de PDFium y de pdfrx_engine).

**Actualización (11/dic/2026, plataforma):** se comprobó con `flutter build bundle` que Flutter ya agrega solo el `LICENSE` de `pdfrx_engine` y de `pdfium_dart` al `NOTICES` de la compilación, así que salían **duplicados**; se quitaron de `licenciasNativas`, se borraron sus dos `.txt` y sus líneas del `pubspec.yaml`, y una prueba (`licencias_test.dart`) comprueba que los dos paquetes siguen trayendo su `LICENSE` MIT. PDFium y pdfium-binaries **no** vienen en el `NOTICES`, y esos dos siguen registrados a mano. Los puntos 3 y 4 de abajo quedan resueltos: el punto 3 por esa comprobación, y el 4 porque ya existe Ajustes › Acerca de › «Licencias» (`/ajustes/acerca`, visible para todo rol con Ajustes).

**Lo que falta (no se inventó):**
1. Los paquetes `pdfrx_engine` y `pdfium_dart` **no traen** el texto de PDFium ni el de las bibliotecas de terceros que van dentro del binario. Ese texto viene solo en el archivo `pdfium-*.tgz` que el hook descarga de `bblanchon/pdfium-binaries` (versión `chromium/8125`), y el entorno de desarrollo solo conserva la `libpdfium.so`, no la carpeta `licenses/` del archivo. Los textos de `PDFium.txt` y `pdfium-binaries-MIT.txt` se tomaron de una compilación de `pdfium-binaries` de otra versión (la copia que trae `pypdfium2 5.13.0`); el texto de PDFium es el mismo proyecto y licencia, pero **no es el archivo exacto de `chromium/8125`**.
2. **Pendiente:** al compilar con red, tomar de ese archivo la carpeta `licenses/` (abseil, freetype, ICU, libjpeg-turbo, libpng, zlib, lcms, openjpeg, libtiff, agg23, fast_float, simdutf, llvm-libc u otras que traiga) y sumarlas a `app/assets/licencias/` y a `licenciasNativas`. Hasta entonces el aviso de terceros de PDFium está incompleto.
3. Flutter ya agrega por su cuenta el `LICENSE` de cada paquete de pub al compilar la app (`NOTICES`); no se pudo comprobar aquí (`flutter build bundle` pide el SDK de Android), por lo que `pdfrx_engine` y `pdfium_dart` pueden aparecer repetidos en la pantalla. Es solo cosmético.
4. **Falta una entrada en la interfaz:** hoy ninguna pantalla de Ajustes abre `showLicensePage`; el registro está completo pero la persona no tiene dónde verlo. Se pide a plataforma/ajustes un botón «Licencias» en Ajustes › Acerca de.
