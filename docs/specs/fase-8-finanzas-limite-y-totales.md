# Fase 8 · Finanzas: tarjeta al límite y totales de deudas

> Borrador v1.1 (10/dic/2026) para aprobación del dueño: construido y probado en dominio y app; el servidor aún no cumple la regla (sección 2.5). Incorpora lo aprendido de un estado de cuenta real (sección 2.8; ninguna cifra real está en este documento). Nace de sus dos decisiones del 10/dic/2026. Base: D3 y D6 (el dinero nunca sale a la IA ni a las bocinas), D5 y D19 (cada persona ve solo lo de su rol y sus libros), D32 (Papá desconectado), `fase-1-finanzas.md` (libro solo-agregar, cola sin conexión, ids estables), `fase-2-finanzas.md` (deudas, tarjetas, MSI, regla 7 y P8) y `fase-8-finanzas-movimientos-y-pagos.md` (hoja de pago).
>
> Todas las cifras de este documento son **inventadas**, para ilustrar. Ninguna sale de un estado de cuenta real.

## 1. Decisiones del dueño (10/dic/2026)

1. **Tarjeta al límite.** Una compra con tarjeta de crédito que exceda lo disponible (límite − saldo adeudado, contando las compras a MSI que ocupan límite según P8) **se bloquea sin excepciones: no se registra**. Cuando hay un abono (pago a la tarjeta) sube lo disponible y entonces sí se puede comprar. **El límite solo se edita en la ficha de la tarjeta**, nunca desde el flujo de la compra. Sin límite definido en la tarjeta: no se bloquea (y la app lo dice). No son compras y no se bloquean: los cargos del banco (intereses, comisiones, anualidad), la apertura o saldo inicial, las anulaciones y contraasientos, y lo importado de un estado de cuenta (historia).
2. **Deudas.** Arriba, el **total de todas las deudas** y **cuánto debe cada persona** (tú, tu pareja y los libros compartidos). En **cada deuda**: su total (saldo), de quién es (titular o libro) y a quién se le debe (acreedor). Se respetan los permisos por rol y por libro (D19): nadie ve la deuda de un libro al que no pertenece y el total no la incluye para quien no puede verla. Papá está desconectado (D32): no se muestra nada de Papá mientras `modoPapaConectadoProvider` sea falso.

## 2. Parte A · Tarjeta al límite

### 2.1 Definiciones

- **Tarjeta de crédito** = cuenta de tipo `tarjeta` (pasivo) de un libro. Su **límite** es `fin_cuentas.limite_centavos` (`Cuenta.limiteCentavos`). Sin límite (nulo o cero) = «sin límite definido».
- **Saldo adeudado (S):** el saldo de la cuenta, **solo movimientos confirmados**.
- **Compras pendientes (P):** compras de la tarjeta aún pendientes de confirmar (5.0 ter). **Cuentan como ocupadas.** Un abono pendiente **no** libera nada hasta confirmarse.
- **MSI pendiente (M):** suma del saldo de las cuentas de los MSI activos ligados a la tarjeta (`Msi.tarjetaDeudaId` → su deuda → su cuenta). Cuenta solo si la tarjeta deja que los MSI ocupen límite (P8; hoy siempre, ver 2.7).
- **Disponible = límite − S − P − M.** Puede ser negativo (la tarjeta ya rebasó el límite por cargos del banco o por anular un abono); a la persona se le muestra **máximo(0, disponible)** y, si se rebasó, el aviso «Tu tarjeta está N sobre el límite» (N = −disponible).
- **Misma fórmula que usa el emisor para el uso del límite** (hallazgo de un estado de cuenta real): saldo + **saldo restante** de las compras a MSI (lo que falta por pagar, no la mensualidad) + intereses, comisiones e IVA ya cobrados. En el libro los cargos del banco son gasto sobre la cuenta de la tarjeta, así que ya están dentro de S; el saldo de la cuenta de cada MSI es su saldo restante, así que M lo cuenta bien. Cada mensualidad pagada baja M.
- **Compra con tarjeta** = movimiento `gasto` cuyo origen es una tarjeta, **salvo** que sea cargo del banco (destino en una cuenta de gasto financiero, o categoría de comisiones, intereses, cargos financieros o anualidad) o que venga de una importación (`via = importacion`). Compra a MSI nueva (regla A9) también cuenta.
- **No son compras** (nunca se bloquean): apertura o saldo inicial, anulaciones y contraasientos, reembolsos, pagos de deuda, transferencias, cargos del banco e importaciones.

### 2.2 Regla

Antes de guardar una compra con tarjeta, la app (y el servidor, sección 2.5) calcula el disponible **con todo lo que conoce en ese momento, incluida la cola sin conexión del dispositivo**:

- Si `monto ≤ disponible`: se registra y el disponible baja en `monto`.
- Si `monto > disponible`: **no se registra** (no entra ni al libro ni a la cola) y la persona ve:

> «Esta compra supera lo disponible de la tarjeta. Registra un abono primero.»

(el texto exacto del dueño, **sin cifras**, así que es seguro para el error, los registros y la voz). Debajo, en gris y aparte, las cifras: «Disponible: $X.» y, si la tarjeta está sobregirada, «Tu tarjeta está $N sobre el límite.» Con los montos ocultos, las cifras salen `••••`. Con un botón **«Registrar pago»** que abre la hoja de pago de esa tarjeta. Sin rojo agresivo, sin culpa, sin botón «registrar de todos modos» y sin forma de cambiar el límite desde ahí. La fecha económica del gasto **no cambia la regla**: una compra con fecha de ayer se evalúa con el disponible de hoy. 
En la hoja de gasto (teléfono) y en el diálogo de movimiento (laptop) el aviso sale **mientras se teclea** y deja Guardar apagado; el mismo aviso, como mensaje emergente con «Registrar pago», sale si la compra llega por otro camino (recibo, gasto de cuidado, importación de la ficha). Para saber si un gasto es cargo del banco antes de guardar, la pantalla usa la misma regla que el servicio (`excesoDeGasto`, por categoría de cargos).

El orden de las comprobaciones es: permiso del libro, reglas del libro, **límite**.

### 2.3 Casos borde (resueltos)

| # | Caso | Resolución |
|---|---|---|
| a | Compra **exactamente igual** al disponible | Pasa; el disponible queda en cero |
| b | Un centavo más | Se bloquea |
| c | Disponible cero o negativo (sobregiro) | Toda compra se bloquea, hasta de un centavo; la cifra dice `$0.00` (nunca una cifra negativa) y, si hay sobregiro, «Tu tarjeta está $N sobre el límite». Un abono que apenas la regresa al límite deja el disponible en cero: todavía no se compra; el abono que sobra, sí |
| d | Ticket con varias líneas sobre la misma tarjeta | Se evalúa la **suma**; todo o nada (ninguna línea se registra si la suma excede) |
| e | Un abono sube el disponible | El abono (`pagoDeuda` o transferencia hacia la tarjeta) cuenta en cuanto está en el libro local, aunque siga en la cola |
| f | Reembolso de una compra | Baja el saldo: sube el disponible; no se bloquea |
| g | «Deshacer» una compra (anulación) | Baja el saldo: sube el disponible |
| h | Anular un abono | Sube el saldo: baja el disponible, puede quedar en cero o negativo; **la anulación nunca se bloquea** |
| i | Cargo del banco (comisión, interés, anualidad) que rebasa el límite | Se registra; el disponible pasa a cero y las compras se bloquean hasta abonar |
| j | Importación de un estado de cuenta o saldo inicial por encima del límite | Se registra (es historia); las compras quedan bloqueadas hasta abonar |
| k | MSI que ocupa límite | Su saldo pendiente resta del disponible; cada mensualidad pagada lo libera |
| l | MSI sin tarjeta ligada, inactivo, o con la bandera P8 en «no ocupa» | No resta |
| m | Tarjeta **sin límite** definido | No se bloquea. La hoja de gasto dice: «Esta tarjeta no tiene límite definido: no se puede revisar lo disponible. El límite se pone en la ficha de la tarjeta, en Deudas (en la laptop).» y la ficha de la tarjeta lo muestra con el botón **Definir límite** (solo laptop, D4) |
| n | Bajar el límite por debajo del saldo | Se permite (es la ficha); el disponible queda en cero y las compras se bloquean; lo ya registrado no cambia |
| o | Tarjeta creada desde la hoja de gasto («+ Cuenta») | Nace **sin límite** (la hoja no pide ni edita límite); se define después en su ficha |
| p | Libro archivado o sin permiso | Ya se rechaza por permisos antes de llegar al límite |
| q | Libro de Papá | La misma regla si el módulo está conectado; desconectado no se muestra (D32) |
| r | Compra pendiente de confirmar | Cuenta como ocupada (P) |
| t | Cargo del banco que deja la tarjeta en sobregiro | Se registra; la ficha muestra 0 disponible y «Tu tarjeta está N sobre el límite»; las compras esperan a los abonos (caso i) |
| u | Hay un estado de cuenta capturado con su «límite disponible» | La ficha lo muestra como **referencia** («Según tu estado de cuenta (corte …)») y **nunca** sustituye el cálculo del libro ni decide un bloqueo. Hoy ese dato no tiene columna en el servidor (2.8) |
| s | Compra por voz | La orden «registrar gasto» solo abre la hoja (nunca registra sola); la regla es la de la hoja. El mensaje con cifras **no se lee en voz alta** (D3, D6) |

### 2.4 Compra a MSI (regla A9)

Una compra a MSI **nueva** ligada a una tarjeta es una compra con ella: su **pendiente** (el total menos las mensualidades que ya se pagaron) debe caber en el disponible, o no se crea (mismo mensaje y botón).

- Con **0 mensualidades pagadas** se trata como compra nueva y se revisa.
- Con **una o más pagadas** es una compra en curso que se registra como historia: no se bloquea.
- La importación de la ficha no se bloquea.
- Sin tarjeta ligada, el MSI no ocupa el límite de ninguna tarjeta y no se revisa: el formulario dice «Elige la tarjeta para que cuente en su límite».

### 2.5 Cumplimiento en el servidor sin romper la cola sin conexión (PROPUESTA, la hace backend si el dueño aprueba)

**Por qué no basta el cliente:** otro dispositivo, otra persona con la misma tarjeta o un cliente alterado pueden saltarse la app. D5 dice que los permisos viven en el servidor; esta regla también.

**Propuesta: disparador `BEFORE INSERT` en `fin_movimientos`**, sin cambiar cómo sube la cola (que sigue haciendo `INSERT … ON CONFLICT (id) DO NOTHING`):

1. **Cuándo actúa:** `tipo = 'gasto'`, `cuenta_origen` de tipo `tarjeta` con `limite_centavos > 0`, destino que **no** sea cuenta de gasto financiero, `via <> 'importacion'`, y `anula_a is null`. Todo lo demás pasa sin tocar.
2. **Idempotencia primero:** si ya existe una fila con ese `id`, el disparador **devuelve NEW sin evaluar** (deja que `ON CONFLICT DO NOTHING` la descarte). Si no, un reenvío de una compra que sí subió se reevaluaría contra su propio monto y fallaría. Criterio B7.
3. **Serializar por tarjeta:** `pg_advisory_xact_lock` sobre el id de la cuenta, para que dos compras simultáneas de dos dispositivos no pasen las dos.
4. **Cálculo:** `disponible = limite − saldo(confirmado) − compras pendientes − saldo de los MSI activos ligados` con lo que hay en la base **en ese instante** (orden de llegada, sin relojes del dispositivo). `security definer` con `search_path` fijo, para que lo calcule igual para cualquier miembro del libro.
5. **Rechazo:** `RAISE EXCEPTION 'limite_tarjeta_excedido' USING ERRCODE = 'FN001'` **sin cifras en el mensaje** (los registros del servidor no deben llevar dinero). La app recalcula el disponible con su copia.
6. **Cómo lo trata la cola (cambio de plataforma, no mío):** el enviador mapea `FN001` a `FaltaDependenciaEnvio`: **se reintenta** con la espera creciente y no detiene al resto de la ronda; pasados `intentosMaximosPorDependencia`, queda en **«Por revisar»** (estado `rechazado`) con el motivo «Esta compra superó lo disponible de la tarjeta cuando se subió. Registra un abono y reintenta, o descártala.» Así una compra nunca se pierde en silencio y un abono que aún no subió (de este u otro dispositivo) tiene tiempo de llegar.
7. **Orden de subida:** la cola ya sube cada nivel en **orden de creación**. Eso basta para el caso normal: abono → compra suben en ese orden. Si un reintento invierte el orden, el punto 6 lo cubre.
8. **Conflicto de dos dispositivos** (los dos vieron $1,000 disponibles y cada uno compró $800): **gana el primero en llegar**; el segundo queda en «Por revisar» como en el punto 6. Es el único caso donde algo que la app aceptó se rechaza después, y es inevitable sin conexión; por eso nunca se descarta solo.
9. **`via = 'importacion'`** hoy lo puede poner cualquiera con permiso de escribir. Para que «sin excepciones» valga en el servidor, backend debería aceptar `importacion` solo si el movimiento pertenece a un lote de `fin_importaciones`. Queda como endurecimiento a decidir.
10. **Pruebas SQL propuestas** (`supabase/tests/`): igual al disponible pasa; un centavo más falla; abono previo habilita; reenvío del mismo `id` no falla; cargo del banco, apertura, anulación e importación pasan por encima del límite; MSI ligado resta; tarjeta sin límite pasa; dos inserciones concurrentes sobre una tarjeta (solo pasa una); el mensaje de error no lleva cifras.

**Compra ya encolada y orden de subida (revisado).** Hoy el servidor no revisa el límite, así que no hay rechazo posible. Con el disparador de arriba hay dos riesgos reales, y no se pueden **garantizar** solo desde el cliente:

1. *Una compra que ya estaba en la cola se rechaza porque su abono subió después.* La cola sube por nivel y por orden de creación, así que abono → compra suben en ese orden; pero un reintento por falta de dependencia (23503) o dos dispositivos pueden invertirlo. Propuesta (backend + plataforma): el rechazo `FN001` **se reintenta** (punto 6) y solo después de `intentosMaximosPorDependencia` pasa a «Por revisar». No se propone evaluar «a la fecha de la compra» con `registrado_en` del dispositivo: un cliente alterado podría poner una fecha vieja y saltarse la regla.
2. *Una compra bloqueada se pierde.* En el cliente no se pierde: una compra bloqueada **no entra a la cola**, la hoja o el diálogo siguen abiertos con lo tecleado (se abona sin cerrarlos), y los caminos sin pantalla muestran el aviso con «Registrar pago». Lo único que puede rechazar el servidor es algo que la app ya aceptó (conflicto de dos dispositivos) y por eso nunca se descarta solo (punto 8).

Del lado del cliente (hecho y probado): un movimiento que ya está en el libro local, o ya en la cola, **no se vuelve a evaluar contra sí mismo** (el reenvío con la misma id y el mismo contenido es idempotente); la regla solo mira movimientos nuevos.

### 2.6 Cola sin conexión (cómo se cumple en el cliente)

- La evaluación local usa **todo lo local**, incluida la cola: una compra encolada que consume disponible hace que la siguiente se bloquee aunque la primera aún no haya subido.
- Una compra **encolada antes** de un abono no se reevalúa: ya cabía cuando se hizo y el abono solo sube el disponible. Sube primero (orden de creación).
- Una compra que **depende de un abono encolado** se permite (el abono ya cuenta localmente); sube después del abono.
- Una compra **bloqueada** nunca entra a la cola: no existe una compra «pendiente de aprobación».
- Quien está sin señal y sabe que ya pagó en el banco registra primero el abono (también funciona sin señal) y luego la compra.

### 2.7 Lo que se decidió y lo que falta

- **P8, bandera por tarjeta «los MSI ocupan límite»:** el dominio ya recibe el parámetro (`msiOcupanLimite`, por omisión verdadero); la app aún no lo guarda por tarjeta porque `fin_deudas` no tiene la columna. Mientras tanto, siempre ocupan. **Pendiente de backend** si el dueño quiere la casilla.
- **Misma tarjeta física en dos libros** (por ejemplo, una en el libro del dueño y la misma en el de la pareja): cada cuenta evalúa **solo su libro**; la app no puede ver la compra del otro (D19). Para que dos personas compartan el mismo disponible, la tarjeta debe vivir en un **libro compartido** (que es lo que D19 ya prevé para pagos conjuntos).
- **Cargo del banco** se reconoce por la cuenta de gasto financiero o por la categoría (nombre con comisión, interés, cargos financieros o anualidad, el mismo criterio de fugas silenciosas). Si el dueño prefiere un interruptor explícito «es un cargo del banco» en la hoja, se agrega después.

### 2.8 Lo aprendido de un estado de cuenta real (D35)

El dueño compartió un estado de cuenta real de un emisor mexicano para afinar la regla. Nada de él está en el repositorio; las pruebas usan cifras inventadas con la misma forma. Qué cambió:

- **a) Uso del límite = saldo del periodo + saldo restante de los MSI + intereses, comisiones e IVA cobrados.** Es la fórmula de 2.1; el dominio tiene pruebas con un MSI cuyo saldo restante (no la mensualidad) ocupa el límite, y con intereses, comisión e IVA como cargos del banco sobre la tarjeta.
- **b) El disponible puede ser negativo (sobregiro).** La pantalla muestra 0 y avisa «Tu tarjeta está N sobre el límite»; toda compra nueva se bloquea hasta que los abonos lo levanten (casos c y t).
- **c) El límite disponible del estado de cuenta es una referencia.** `EstadoDeCuenta.limiteDisponible` (opcional, puede ser negativo) y `DisponibleTarjeta.limiteDisponibleDelEstado` existen en el dominio y la ficha lo muestra cuando hay uno; la app lo **lee** si la columna existe, pero no hay pantalla ni escritura para capturarlo, porque la tabla no tiene la columna. **Propuesta para backend (sin migración en este bloque):** `fin_estados_cuenta.limite_disponible_centavos bigint null` (sin check: puede ser negativo), y que el lector de estados de cuenta (spec `fase-8-finanzas-importar-estado-cuenta.md`) la llene. Entonces se agrega el campo en el diálogo de estado de cuenta y en `filaEstadoDeCuenta`.
- Puede haber diferencias legítimas entre el libro y el emisor (cargos que el banco aún no publica, pagos en tránsito, redondeos): por eso el libro manda y el dato del banco solo se enseña al lado.

## 3. Parte B · Totales de deudas

### 3.1 Qué se muestra

Arriba de la pantalla **Deudas** (laptop y teléfono, la misma vista):

1. **Tarjeta «Cuánto debes en total»:** la suma de los saldos de todas las deudas activas de los libros que la persona puede **leer**, y **debajo, cuánto debe cada quien**: una fila por persona (sus libros personales, por titular, «Tú» para quien mira) y una fila por **libro compartido** (siempre se muestra, aunque sea una sola fila); las filas suman exactamente el total.
2. En **cada deuda**: el **saldo total**, **de quién es** («Tú», el nombre de la persona o «Libro compartido: Gastos de la casa») y **a quién se le debe** (el acreedor; si no está capturado dice «Acreedor sin capturar» y no se inventa).
3. En cada **tarjeta de crédito**: «Disponible para comprar» (con la regla de 2.1), y **Definir límite** o **Cambiar límite** para quien administra el libro. Sin límite: «Sin límite definido: no se revisa lo disponible».

### 3.2 Reglas

- Total = Σ saldos (solo los positivos) de las **deudas activas** de los libros legibles. Una deuda cuyo saldo no se conoce (sin cuenta) **no se suma** y se cuenta aparte («N deudas sin saldo conocido»): no se inventa un dato. Un saldo negativo (pagó de más) cuenta como cero.
- **Sin doble conteo:** el saldo de una tarjeta no incluye sus MSI (cada MSI es su propia deuda), así que cada peso se suma una vez.
- **Permisos (D19).** La pareja no suma ni ve el libro personal del dueño, ni al revés; el libro compartido lo ven y suman sus miembros; quien solo **lee** un compartido público lo ve y lo suma con la marca «solo lectura»; la **cuenta maestra** suma solo los libros con consulta registrada **vigente** (los demás se mencionan sin cifras). Ver el total de la pareja **no** es posible con D19 tal como está: si el dueño lo quiere, es un cambio de D19 que no se hizo (pregunta P-T1).
- **Papá (D32).** Mientras el interruptor esté apagado no aparece ni suma. El cálculo recorre los **libros visibles** del contexto (que ya excluyen a Papá), nunca la lista completa de deudas.
- **D3 y D6.** Todo se calcula en el dispositivo; el total y el desglose **no** van a la IA, a las bocinas ni a la tablet pública. Los montos respetan el modo oculto.
- Texto de la tarjeta sin culpa: «Cuánto debes en total», sin rojo; el rojo/ámbar del límite sigue siendo el semáforo de la regla 7 de la Fase 2 (con texto, nunca solo color).

## 4. Criterios de aceptación

Las pruebas del dominio van en `paquetes/finanzas_dominio/test/` (`dart test`); las de la app, en `app/test/modulos/finanzas/` (`flutter test`).

### Tarjeta al límite

| # | Criterio | Prueba |
|---|---|---|
| A1 | Disponible exacto en centavos: límite $30,000.00, saldo $12,500.75 y MSI pendiente $5,000.25 → disponible **$12,499.00** (1,249,900) | `limite_tarjeta_test.dart` |
| A2 | Compra **igual** al disponible pasa; **un centavo más** se bloquea y no queda en el libro ni en la cola | `limite_tarjeta_test.dart` (dominio), `limite_tarjeta_servicio_test.dart` y `contrato_servidor_test.dart` (app) |
| A3 | Disponible cero o negativo: toda compra se bloquea; la cifra dice `$0.00`; con sobregiro, «Tu tarjeta está $N sobre el límite»; el abono que sobra la habilita | dominio + `limite_tarjeta_servicio_test.dart` (A3b) + `limite_tarjeta_pantallas_test.dart` |
| A4 | Un abono habilita: con disponible $100.00, una compra de $150.00 se bloquea; tras un abono de $60.00 pasa | app |
| A5 | El mensaje es exactamente «Esta compra supera lo disponible de la tarjeta. Registra un abono primero.» (sin cifras); «Disponible: $X.» y el sobregiro van aparte y se ocultan con los montos ocultos | dominio + app + widget |
| A6 | MSI que ocupa límite resta; mensualidad pagada libera; MSI sin tarjeta, inactivo o con la bandera apagada no resta | dominio |
| A7 | Compra a MSI nueva (0 pagadas) ligada a la tarjeta se bloquea si su pendiente excede el disponible; con pagadas, importada o sin tarjeta, no | app |
| A8 | Tarjeta sin límite: no se bloquea; la hoja y la ficha lo dicen | dominio + widget |
| A9 | No son compra y no se bloquean: cargo del banco (cuenta de gasto financiero y categoría de cargos), apertura, anulación y contraasiento, reembolso, pago, transferencia e importación | dominio + app |
| A10 | Deshacer una compra libera; anular un abono baja el disponible y **no se bloquea** | app |
| A11 | Ticket de varias líneas: se evalúa la suma; si excede, ninguna línea se registra | app |
| A12 | Compra pendiente cuenta como ocupada; abono pendiente no libera | dominio |
| A13 | La fecha del gasto (ayer, mañana) no cambia la regla | app |
| A14 | Cola: una compra encolada ocupa disponible para la siguiente; una compra encolada **antes** de un abono no se reevalúa; una compra que depende de un abono **encolado** se permite; la cola conserva el orden de creación | app |
| A15 | Varias personas con la misma tarjeta (libro compartido): ambas ven el mismo disponible; tras la compra de una, la otra ve el disponible reducido; en cuentas de libros distintos cada una evalúa lo suyo | app |
| A16 | El límite solo cambia desde la ficha (`cambiarLimite`, solo quien administra, monto mayor que cero); la hoja de gasto, el diálogo de movimiento y el aviso no lo ofrecen; la tarjeta creada en la hoja nace sin límite | app |
| A17 | La hoja de gasto (teléfono) y el diálogo de movimiento (laptop) muestran el aviso con «Registrar pago» (abre la hoja de pago de esa tarjeta), sin color de peligro, y no dejan guardar; tras el abono se puede guardar | `limite_tarjeta_pantallas_test.dart` |
| A18 | Importación de la ficha con saldo por encima del límite se registra | app |
| A19 | La orden de voz no registra sola; el error con cifras no pasa por voz | revisión + prueba existente de la orden |
| A21 | Un MSI ocupa su **saldo restante**, no su mensualidad; intereses, comisión e IVA cobrados cuentan como cargos del banco y se registran aunque rebasen el límite | dominio |
| A22 | Reenviar una compra que ya estaba en el libro o en la cola no se rechaza ni se duplica | `limite_tarjeta_servicio_test.dart` (A3c) + `contrato_servidor_test.dart` |
| A23 | La ficha muestra «Disponible para comprar», «Tu tarjeta está N sobre el límite» y, si hay estado de cuenta con el dato, su límite disponible como referencia que no cambia el cálculo | dominio + `limite_tarjeta_pantallas_test.dart` |
| A24 | Un gasto con categoría de cargos del banco no se bloquea ni se avisa en pantalla (misma regla que el servicio) | dominio (`excesoDeGasto`) |
| A20 | Servidor: propuesta de la sección 2.5 aprobada o rechazada por el dueño (no hay migración en este bloque) | revisión de la especificación |

### Totales de deudas

| # | Criterio | Prueba |
|---|---|---|
| T1 | Total = Σ saldos positivos de deudas activas de los libros legibles; las filas por persona y libro suman el total | `totales_deuda_test.dart` |
| T2 | Deuda sin saldo conocido no se suma y se cuenta aparte; saldo negativo cuenta cero; deuda inactiva no cuenta | dominio |
| T3 | Sin doble conteo: tarjeta y MSI ligado suman cada uno su saldo una vez | dominio |
| T4 | La pareja no ve ni suma el libro personal del dueño y viceversa; el compartido suma para ambos | `totales_deudas_pantallas_test.dart` |
| T5 | El lector de un compartido público lo suma con la marca «solo lectura» | **sin prueba de pantalla** (pendiente de calidad) |
| T6 | Cuenta maestra: solo libros con consulta vigente; los demás se nombran sin cifras | `totales_deudas_pantallas_test.dart` (a nivel de `librosParaTotales`; sin libro abierto no se pinta la tarjeta) |
| T7 | Papá desconectado: no aparece ni suma; conectado: aparece como libro representado | `totales_deudas_pantallas_test.dart` |
| T8 | Cada deuda muestra saldo total, titular o libro y acreedor (o «Acreedor sin capturar») | `totales_deudas_pantallas_test.dart` |
| T9 | Los montos se ocultan con el modo oculto | `totales_deudas_pantallas_test.dart` |
| T10 | Laptop (900 dp, letra 1.5) y teléfono (360 dp, letra 2.0): sin desbordes | `totales_deudas_pantallas_test.dart` |
| T11 | Todo es local: ninguna herramienta de GRAVITY ni la IA lee el total | revisión |

## 5. Preguntas para el dueño

| # | Pregunta | Propuesta con la que se construyó |
|---|---|---|
| P-L1 | Una compra que **ya ocurrió** en la vida real y que la app bloquea por falta de abono: la regla no deja registrarla. ¿Basta con «registra el abono primero» (que sube el disponible) o quieres otra salida? | La regla tal cual, sin excepciones |
| P-L2 | MSI con 0 pagadas y fecha de compra pasada: ¿es compra nueva (se revisa) o historia? | Con 0 pagadas se revisa; con una o más pagadas es historia |
| P-L3 | ¿Cómo se marca un cargo del banco: por la categoría (como fugas) o con un interruptor en la hoja? | Por la cuenta de gasto financiero o la categoría |
| P-L4 | ¿La casilla «los MSI ocupan límite» (P8) por tarjeta? | Siempre ocupan; la casilla pide una columna nueva (backend) |
| P-L5 | ¿Apruebas el cumplimiento en el servidor de la sección 2.5 (disparador, reintento en cola y «Por revisar»)? | Pendiente de tu aprobación; sin ella la regla solo vive en la app |
| P-L6 | En el teléfono la ficha no edita el límite (D4: configuración en la laptop). ¿Basta, o quieres «Definir límite» también en el teléfono? | Solo laptop; la hoja de gasto lo dice |
| P-L7 | El «límite disponible» del estado de cuenta: ¿lo capturamos a mano (columna nueva) o solo cuando el lector de PDF lo extraiga? | Solo referencia; sin captura hasta que haya columna |
| P-T1 | ¿Quieres ver cuánto debe tu pareja aunque su libro sea personal? Con D19 no se ve | Solo se ve lo que D19 permite: lo propio, los compartidos y lo que lee la cuenta maestra |

## 6. Trabajo por agente

| Agente | Entrega |
|---|---|
| **finanzas** (hecho en este bloque) | `limite_tarjeta.dart` y `totales_deuda.dart` en el dominio con pruebas; la regla en `ServicioFinanzas` y en los dos repositorios (todo movimiento nuevo pasa por ella); `ServicioDeudasAhorro.cambiarLimite`; aviso con «Registrar pago»; tarjeta de totales y datos de cada deuda; pruebas |
| **backend** | Si el dueño aprueba P-L5: migración con el disparador de la sección 2.5 y sus pruebas SQL; columna de P8 si se aprueba P-L4; columna `limite_disponible_centavos` de 2.8 si se aprueba P-L7 |
| **plataforma** | Mapear `FN001` en el enviador de la cola a reintento por dependencia y a «Por revisar» con el motivo de 2.5 punto 6 |
| **calidad** | Revisión de cierre de este bloque |
