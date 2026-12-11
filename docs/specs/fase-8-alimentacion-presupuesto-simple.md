# Fase 8 · Alimentación: presupuesto de comida simple (monto semanal y lista con precios)

> v0.1, 10/dic/2026. Agente: alimentacion. Origen: decisión del dueño del 10/dic/2026. Base: D3, D5, D6, D14, D19, D23, D28 y D32; especificaciones `fase-7-alimentacion.md` (v1.2) y `fase-8-alimentacion-ampliaciones.md`. **Borrador para aprobar.** Lo que dice «Propuesta» no está decidido; las preguntas del dueño están en la sección 11.

## 0. La decisión del dueño (10/dic/2026)

Si no hay receta, se puede llevar un **presupuesto de alimentación simple**:

1. Un **monto semanal de alimentación del hogar**.
2. Una **lista de compras con precios**. La lista **resta** del monto semanal y se ve **cuánto queda**.
3. Cada persona del hogar **con acceso a Alimentación** puede agregar un producto, pero **al final es gasto del hogar**, no de la persona.
4. Semana en lunes; dinero en centavos; los precios los **escribe el usuario** (no se inventan ni se consultan en la red).
5. Papá y Cuidados están desconectados (D32): no se muestra nada de Papá mientras `modoPapaConectadoProvider` sea falso.
6. El dinero y la lista con precios **nunca** van a la IA en la nube ni a las bocinas (D3, D6).

## 1. Alcance

**Entra:** monto semanal del hogar; lista de productos con nombre, cantidad, precio, quién lo agregó y estado comprado; cuánto queda; aviso amable si la lista pasa del monto; manejo de la semana nueva; resumen por semana.

**No entra (queda como está):**
- La **lista por ingrediente** que sale del menú (`ali_compras`, por cuenta y pasillo) sigue su camino. Esta lista es **otra**: sin catálogo de ingredientes, sin menú, sin receta, sin despensa.
- Los **precios base supuestos** y el **historial de precios** del catálogo (Fase 7) no se tocan; la lista simple no los usa ni los alimenta.
  > **REEMPLAZADO por orden del dueño (11/dic/2026), sección 18:** los **precios base supuestos** y el historial por **ingrediente** del catálogo (Fase 7) siguen sin tocarse, pero lo que se compra en la lista simple **sí** deja su precio en un historial comparable **por producto**. Esa historia vive aparte (se calcula de la propia lista) y no se mezcla con el de Fase 7.
- Nada de Papá: la lista es **del hogar**. Las compras de Papá siguen su flujo con el albacea (D19, D28) y quedan ocultas mientras el interruptor esté apagado.
- Sin IA, sin bocinas con dinero, sin red para consultar precios, sin lector de código en esta tanda.

## 2. Dónde vive en la pantalla

Debe funcionar **sin receta y sin menú**. Hoy, con sesión real y sin menú, Alimentación dice «Sin menú todavía»; el presupuesto simple no depende de eso.

- **Entrada principal (Propuesta):** la raíz de Alimentación muestra arriba una tarjeta **«Presupuesto de comida»** («Quedan $1,219.12 de $1,500.00 esta semana») y debajo lo de siempre (menú). Si no hay menú, la tarjeta y la lista **son** la pantalla; el vacío del menú pasa a ser un renglón secundario.
- **Ruta nueva** relativa a `/alimentacion`: `presupuesto` (la lista completa). El botón de la tarjeta la abre. La ruta existente `compras` (lista del menú) no cambia.
- **Pantalla «Presupuesto de comida»:**
  1. Encabezado de la semana (lunes a domingo, con «Anterior» y «Siguiente»; por omisión, la semana de hoy).
  2. **Resumen:** monto, ya gastado, por comprar y **cuánto queda** (texto, no solo color). Quien no ve cifras (sección 5) ve solo el indicador.
  3. **Lista** (pendientes primero y comprados abajo, en el orden en que se agregaron). Cada renglón: nombre, cantidad, precio unitario, total del renglón, quién lo agregó y, si viene de una semana anterior, «De la semana pasada».
  4. **Botón (+) «Agregar a la lista»:** hoja de captura con nombre, cantidad y precio, pensada para menos de 10 segundos. El precio es opcional («lo pongo después»).
  5. **Marcar comprado:** toque sobre el renglón; deja corregir el precio y la cantidad reales (el ticket manda) antes de confirmar. «Deshacer» a la vista.
- **Teléfono (D4):** «Agregar algo a la lista de compras» ya es una acción mínima del teléfono; esta lista la usa. **Laptop:** además fija el monto y ve las semanas anteriores.
- **Semáforo sin culpa:** colores del tema más texto e icono; nunca rojo de alarma (sección 6).

## 3. Modelo

Todo en centavos (`int`); cantidades en **milésimas** (`int`; 1 unidad = 1000) para no usar `double`.

**Monto semanal (`MontoSemanal`)**: `(semana lunes, centavos > 0)`. Se **hereda**: la semana usa el último monto fijado en esa semana o antes. Fijarlo en una semana no cambia las anteriores. Sin ningún monto fijado: «Sin monto todavía» (la lista funciona y suma, pero no hay «cuánto queda»).

**Producto (`ItemLista`)**

| Campo | Regla |
|---|---|
| `id` | UUID generado en el dispositivo (cola sin conexión idempotente) |
| `nombre` | 1 a 80 caracteres visibles; se recortan espacios y se juntan los repetidos |
| `cantidadMilesimas` | 1 a 9,999,999 (0.001 a 9,999.999) |
| `precioUnitarioCentavos` | `null` (sin precio todavía) o 1 a 10,000,000 ($0.01 a $100,000.00). **Nunca se inventa**: sin precio no suma |
| `semana` | lunes de la semana en que se agregó (o la futura elegida) |
| `agregadoPorId`, `agregadoEn` | quién y cuándo; **solo atribución**, no da propiedad del gasto |
| `comprado`, `compradoEn`, `compradoPorId` | los tres a la vez o ninguno |
| `movimientoId` | `null` mientras no exista decisión sobre Finanzas (sección 4); si algún día se registra, la compra ya no se regresa |
| `comercio`, `unidad` | **Opcionales (sección 19, 11/dic/2026):** tienda (1 a 60 caracteres) y unidad (una de diez). `null` en lo anterior |

**Cálculos** (regla de redondeo R1 de Finanzas: al centavo más cercano, medios lejos de cero)
- **Total de un renglón** = `R1(precioUnitario × cantidadMilesimas / 1000)`. El total de la lista es la **suma de los renglones ya redondeados** (como un ticket).
- **Gastado** = suma de los renglones comprados en la semana. **Por comprar** = suma de los pendientes de la semana con precio. **Comprometido** = gastado + por comprar.
- **Restante** = monto − comprometido (puede ser negativo). **Sobregiro** = lo que falta para llegar a cero cuando el restante es negativo, si no, 0.
- **Sin precio:** los renglones sin precio no suman; el resumen los cuenta (`sinPrecio`) y avisa «Faltan N precios; lo que queda puede ser menos».
- **Estado:** `sinMonto`; `pasado` si restante < 0; `cerca` si 0 ≤ restante ≤ 10 % del monto **[Propuesta: umbral editable]**; si no, `dentro`.
- **Quién agregó:** por persona, cuántos productos y cuánto suman (informativo). **No se reparte el gasto**: nadie «debe» nada por lo que agregó.
- **Semana de un renglón** (a qué semana cuenta): comprado → la semana de `compradoEn`; pendiente → la semana de hoy si se agregó en una semana anterior (arrastre), o su propia semana si es de hoy o futura.

## 4. Al marcar comprado: ¿se registra el gasto en Finanzas? (Propuesta; decisión del dueño)

**Hoy no se conecta nada.** Marcar comprado solo cambia el estado del renglón, guarda quién y cuándo, y mueve el dinero de «por comprar» a «gastado» dentro de esta lista. La app **no escribe movimientos**.

**Propuesta, para que el dueño elija:**

| Opción | Qué hace | Lo bueno | Lo malo |
|---|---|---|---|
| **A. Nunca** | La lista es autónoma; el gasto real se registra en Finanzas a mano, como siempre | Cero riesgo de duplicar | Se captura dos veces |
| **B. Ofrecer al cerrar la compra (recomendada)** | Un botón «Registrar la compra en Finanzas» suma todo lo comprado y aún no registrado en **un solo movimiento** de gasto, categoría **Alimentación**, en el **libro compartido de la casa** (`ali_ajustes.libro_casa_id`), con nota «Compra de la lista (N productos)». Pide confirmación y la cuenta de pago; si no hay libro de la casa elegido, avisa y no hace nada | Una sola captura por salida al súper; es gasto del hogar, no de la persona; usa lo que ya existe | Hay que elegir cuenta de pago; falta que el dueño fije el libro de la casa |
| **C. Automática** | Cada renglón comprado crea su movimiento | Cero pasos | Veinte movimientos por visita; errores del ticket se vuelven contraasientos |

- La categoría «Alimentación» ya existe en el sistema (`ali7_cuenta_gasto_por_omision`). El movimiento sale por una función del servidor (como `ali_marcar_comprada`), no por inserción directa del cliente.
- **Dinero que salió de la bolsa de una persona:** si alguien paga con su tarjeta personal un gasto del hogar, el libro correcto es el de la casa y su aportación es una transferencia entre libros (D19). Eso se resuelve con la cuenta de pago elegida, no con esta lista.
- **Detalle del libro solo-agregar:** un renglón con `movimientoId` ya no se «regresa» a pendiente; se corrige en Finanzas con anulación (misma regla que `ali_compras`).
- El dominio ya sabe calcular el **lote por registrar** (comprados, con precio, sin movimiento) para B, pero no hay nada conectado.

## 5. Quién ve qué (D5, D14, D23, D28, D32)

«Acceso a Alimentación» es el que hoy da la matriz. Con el módulo de Papá y Cuidados **desconectado** (por omisión), el **familiar no ve Alimentación** (`moduloOcultoSinPapa`); con Papá conectado, el familiar entra como en la Fase 7.

| Cuenta | Ve la lista (nombres y precios) | Ve monto, gastado y restante | Fija el monto | Agrega | Edita o borra | Marca comprado y lo regresa |
|---|---|---|---|---|---|---|
| **Dueño** | Sí | Sí | Sí | Sí | Cualquier pendiente | Sí |
| **Pareja** (coadministrador) | Sí | Sí | Sí | Sí | Cualquier pendiente | Sí |
| **Cuenta maestra** | Sí, solo lectura (D19) | Sí, solo lectura | No | No | No | No |
| **Familiar** (solo con Papá conectado) | Sí (los precios, como en la Fase 7, 5a.5) | **No**: solo el indicador «Cabe / Ya casi / Se pasó» sin cifras | No | Sí | Solo los **suyos** pendientes | No (pide a dueño o pareja) |
| **Cuidadora** | No (D5) | No | No | No | No | No |
| **Casa** (tablet pública, «Hogar») | **No** (D28: Casa solo ve el menú del día de Papá y el plan familiar; sin dinero en modo Casa, D5 y D14) | No | No | No | No | No |

- **Tablet pública:** en modo Casa **no aparece** nada del presupuesto. Quien entra con **nombre y PIN** ve lo de su rol. Con Papá desconectado no hay entrada de Cuidados ni de Papá.
- **Cuidadora y Casa según D28:** no se amplía lo que ven. Si el dueño quiere que alguien agregue un producto desde la tablet de la casa (sin precio, eligiendo su nombre, D14), es una **decisión nueva** (pregunta 5), no algo que esta especificación habilite.
- **Voz y bocinas (D6) y GRAVITY (D3):** el dominio ofrece solo una proyección **sin dinero** (nombre y cantidad de los pendientes). Ningún precio, monto ni restante sale a las bocinas ni al proveedor de IA; si algún día GRAVITY agrega un producto por orden, el modelo ve solo el nombre y la cantidad, y el precio se escribe en pantalla.
- **Lo que no se muestra con Papá apagado:** ningún texto, cuenta, compra ni solicitud de Papá aparece en la pantalla, el resumen, el aviso ni los ejemplos de la lista.

## 6. Si la lista pasa del monto (sin culpa)

- **Nunca se bloquea** agregar, editar ni marcar comprado. Es una guía, no un tope.
- **Al agregar:** la hoja muestra, antes de confirmar, cómo quedaría («Con esto la lista pasa $80.88 del monto de la semana») con dos botones del mismo peso: **«Agregar de todos modos»** y **«Revisar la lista»**. No hay «Cancelar» alarmante ni pantallas rojas.
- **Tono:** hechos y opciones. Sí: «La lista pasa $80.88 del monto de esta semana. Puedes quitar algo, subir el monto o dejarlo así.» No: «Te pasaste», «gastaste de más», «cuidado», signos de exclamación.
- **Color:** el estado `pasado` usa el ámbar del módulo (no rojo) más un icono y el texto; el contraste cumple la regla de letra grande.
- **Aviso:** solo dentro de la pantalla; **sin push** y sin avisos de sistema (D20: nada de dinero en avisos).
- **Sin monto:** no hay estado de «pasado»; la tarjeta invita a fijar un monto, sin insistir.

## 7. Semana nueva (Propuesta: se conserva lo no comprado)

- **Lo comprado se queda** en la semana en que se compró: ahí cuenta como gastado y forma el historial.
- **Lo pendiente se conserva y pasa a la semana de hoy** («De la semana pasada»): quien hacía la lista no la rehace. Cuenta en la semana nueva y **solo ahí** (no se cuenta dos veces). Una semana pasada solo muestra lo comprado en ella.
- **Quitar de la lista** es borrar un pendiente (no es libro de movimientos); lo hace quien lo agregó o dueño o pareja.
- **El monto se hereda** (sección 3): no se vuelve a escribir cada lunes; se cambia cuando cambie.
- **Alternativa (si el dueño prefiere reiniciar):** al cambiar de semana, los pendientes se archivan y la lista arranca vacía. Se descarta como propuesta porque obliga a rehacer lo que no se pudo comprar. Pregunta 3.
- **Compra hecha el domingo tarde o el lunes temprano:** la semana la decide la fecha **local** del dispositivo en `compradoEn`.

## 8. Qué necesita el servidor (para backend; sin migraciones en esta tanda)

La verdad de los permisos es el servidor (RLS). Todo es del **hogar** (`hogar_id`); la persona solo queda como atribución.

**Tablas nuevas (propuesta de nombres)**

```
ali_presupuesto_semanal(hogar_id uuid, semana date check (extract(isodow from semana) = 1),
    monto_centavos bigint check (monto_centavos > 0), actualizado_por uuid, actualizado_en timestamptz,
    primary key (hogar_id, semana))
ali_lista_simple(id uuid primary key,                     -- generado en el dispositivo
    hogar_id uuid, semana date check (extract(isodow from semana) = 1),
    nombre text check (char_length(btrim(nombre)) between 1 and 80),
    cantidad_milesimas integer check (cantidad_milesimas between 1 and 9999999),
    precio_unitario_centavos bigint null check (precio_unitario_centavos between 1 and 10000000),
    agregado_por uuid default persona_actual(), agregado_en timestamptz default now(),
    comprado boolean default false, comprado_en timestamptz, comprado_por uuid,
    movimiento_id uuid null references fin_movimientos,    -- solo si se aprueba la opción B de la sección 4
    unique (hogar_id, id),
    check (comprado = (comprado_en is not null and comprado_por is not null)))
```

- **El monto va en su propia tabla** para que RLS pueda ocultárselo al familiar sin ocultar la lista (RLS no oculta columnas).
- **Lectura:** `ali_presupuesto_semanal`: dueño, pareja y maestra. `ali_lista_simple`: dueño, pareja, maestra y familiar (con Papá conectado). Cuidadora y Casa: nada. Extender `ali_puede7` con los objetos `presupuesto_simple` y `lista_simple`, sin tocar `permisos_rol` (que no distingue partes, ver Fase 4, sección 6).
- **Escritura por funciones** (security definer, con `persona_actual()` y sin aceptar `agregado_por` del cliente): `ali_fijar_monto_semanal(semana, centavos)` (dueño y pareja); `ali_agregar_item_simple(id, nombre, cantidad, precio?)` (dueño, pareja, familiar; idempotente por `id`); `ali_editar_item_simple(...)` (dueño y pareja cualquiera pendiente; familiar solo los suyos); `ali_borrar_item_simple(id)` (misma regla, solo pendientes); `ali_marcar_item_simple(id, precio?, cantidad?)` y `ali_regresar_item_simple(id)` (dueño y pareja; no regresa si hay `movimiento_id`). Sin escritura directa a las tablas.
- **Indicador sin cifras para el familiar:** `ali_estado_presupuesto_simple(hogar_id, semana)` devuelve solo `'sin_monto' | 'dentro' | 'cerca' | 'pasado'` (mismo espíritu que `ali_hay_presupuesto`: nunca el monto ni el restante). El cálculo debe coincidir con `alimentacion_dominio` (misma regla de redondeo y el mismo umbral).
- **Ownership del hogar:** si una persona sale del hogar, sus renglones quedan con su `agregado_por` (las personas se conservan, D17). Nadie hereda el gasto.
- **Cuota de filas** como las demás tablas `ali_*` (propuesta: 20,000 por hogar para `ali_lista_simple`, 600 para el monto). Sin bitácora de montos en avisos ni push (D20).
- **Cola sin conexión (plataforma):** el teléfono agrega productos sin señal; la cola los sube idempotentes por `id`. Marcar comprado sin señal también se encola.
- **Realtime:** opcional; no hace falta para esta tanda.
- **Casa y Papá:** sin políticas para `casa` ni `cuidador`. Nada que ver con el libro ni las solicitudes de Papá.

## 9. Qué ya está en el código (esta tanda)

`paquetes/alimentacion_dominio` (Dart puro, sin paquetes nuevos): cálculo de totales, restante, sobregiro y estado; monto heredado; semana de cada renglón con arrastre; resumen por semana y por persona; simulación de «agregar» para el aviso; permisos por cuenta; proyección sin dinero para voz; lote por registrar (inactivo). Pruebas con `dart test`. **No se tocó la app, ni pantallas, ni Flutter.**

## 10. Criterios de aceptación

Datos de ejemplo inventados. Semana del 7 al 13 de diciembre de 2026 (lunes 2026-12-07), monto de **$1,500.00 = 150000 centavos**.

1. **Total de renglón:** 2 × $28.50 = **5700**; 0.750 kg × $32.00 = **2400**; 1.250 kg × $89.90 = 11237.5, que sube a **11238** (medio centavo, lejos de cero); 0.333 × $10.00 = **333**.
2. **Restante de la lista de ejemplo** (leche 5700, jitomate 2400, pollo 11238, tortillas 2400, arroz 6350 y pan **sin precio**): comprometido **28088**, restante **121912**, `sinPrecio` 1, estado `dentro`.
3. **Marcar comprado:** leche comprada a $30.00 (6000): gastado **6000**, por comprar **22388**, comprometido **28388**, restante **121612**.
4. **Sobregiro:** con monto **20000** y la lista del criterio 2: restante **−8088**, sobregiro **8088**, estado `pasado`. Agregar y comprar siguen permitidos.
5. **Umbrales:** restante 15000 de 150000 → `cerca`; 15001 → `dentro`; 0 → `cerca`; −1 → `pasado`.
6. **Sin monto:** restante nulo, estado `sinMonto`, y los totales de la lista se calculan igual.
7. **Monto heredado:** $1,500.00 fijado en la semana del 7/dic: la del 14/dic usa 150000; si el 14/dic se fija $1,600.00 (160000), la del 7/dic sigue en 150000 y la del 28/dic usa 160000. Una semana anterior a toda fijación no tiene monto.
8. **Arrastre:** un pendiente agregado el 9/dic aparece el 14/dic (hoy 15/dic) como «de la semana pasada», cuenta en la semana del 14/dic y **no** en la del 7/dic.
9. **Compra tardía:** un renglón agregado el 9/dic y comprado el 14/dic cuenta como gastado en la semana del 14/dic y no en la del 7/dic.
10. **Frontera de semana:** comprado el domingo 13/dic a las 23:59 cuenta en la semana del 7/dic; el lunes 14/dic a las 00:00, en la del 14/dic.
11. **Quién agregó:** el resumen por persona suma lo mismo que el comprometido (**28088** en el criterio 2) y cuenta el producto sin precio como producto, no como dinero. Quien agregó no es dueño del gasto: no hay saldo entre personas.
12. **Aviso al agregar:** con restante 121912, agregar un renglón de 130000 deja restante **−8088** y avisa que pasa; con restante −8088, agregar uno de 5700 avisa que **ya estaba pasado** y que ahora pasa **13788**. El aviso nunca impide agregar.
13. **Validación:** nombre vacío o de más de 80 caracteres, cantidad 0 o mayor que 9,999.999, precio 0 o mayor que $100,000.00 y una semana que no es lunes se rechazan con un mensaje en español.
14. **Regresar a pendiente:** un comprado sin movimiento vuelve a pendiente y su costo regresa a «por comprar»; con movimiento, se rechaza.
15. **Permisos:** la tabla de la sección 5 se cumple celda por celda, incluido que el familiar sin Papá conectado no ve nada y que cuidadora y Casa nunca ven ni agregan.
16. **Voz sin dinero:** la proyección para voz trae solo nombre y cantidad de los pendientes; ni el texto ni el tipo incluyen precios, montos o restante.
17. **Lote por registrar (inactivo):** con leche comprada a 6000 y tortillas compradas a 2400 sin movimiento, el lote es **8400** y 2 productos; un comprado sin precio no entra y se cuenta aparte.
18. **Resumen por semanas:** la semana del 7/dic y la del 14/dic se calculan por separado y la suma de lo gastado de ambas es la de todas las compras hechas en ellas.
19. **Pantalla (siguiente tanda):** funciona sin menú ni receta; 360 dp y letra 2.0 sin desbordes; el estado se entiende sin color; el servicio rechaza lo que la interfaz oculta; la tablet pública no muestra nada del presupuesto; ninguna cadena menciona a Papá con el interruptor apagado.
20. **Servidor (siguiente tanda):** las funciones de la sección 8 rechazan al familiar para fijar monto y marcar comprado, a la cuidadora y a Casa para todo, y a quien no agregó el renglón para editarlo (si es familiar); el indicador del familiar no revela cifras.

## 11. Preguntas para el dueño

| # | Pregunta | Propuesta |
|---|---|---|
| 1 | **Finanzas al marcar comprado (sección 4):** ¿nunca, ofrecer al cerrar la compra, o automático? | **B**: ofrecer al cerrar la compra, un solo movimiento de Alimentación en el libro compartido de la casa, con confirmación |
| 2 | ¿La lista resta **lo planeado** (todo lo de la lista) o **solo lo comprado**? | Resta **todo** y muestra aparte lo ya gastado; así ves cuánto queda si compras todo lo que anotaste |
| 3 | **Semana nueva:** ¿se conserva lo no comprado o se reinicia? | Se **conserva** y pasa a la semana de hoy |
| 4 | **Familiar** (cuando Papá se reconecte): ¿ve el monto y el restante, o solo «Cabe / Ya casi / Se pasó»? | Solo el indicador; los precios de los renglones sí |
| 5 | **Tablet de la casa:** ¿puede alguien agregar un producto (sin precio, eligiendo su nombre, D14)? Hoy D28 dice que no | No en esta tanda; se decide aparte |
| 6 | ¿El **umbral de «ya casi»** es 10 % del monto? | **Decidido (11/dic/2026):** 10 % por omisión y **editable** (0 % a 50 %), junto con el monto (sección 16) |
| 7 | ¿La lista del **menú** (por ingrediente, con precios base) también debe restar del mismo monto cuando exista menú? | No en esta tanda; mostrarla aparte, sin restar, para no contar doble |
| 8 | ¿Basta con **un monto** para todo el hogar o quieres uno por persona? | **Decidido (11/dic/2026):** el del hogar sigue y además cada persona (dueño y pareja) puede tener el suyo (sección 16) |
| 9 | ¿La **cuenta maestra** ve esta lista? | Sí, solo lectura, como el resto de Alimentación (D19) |

## 12. Trabajo por agente (siguientes tandas)

- **alimentacion:** servicio y repositorio (en memoria primero), tarjeta y pantalla `presupuesto`, hoja de captura, integración con `modoPapaConectadoProvider` y con la matriz de permisos; pruebas de pantalla y de 360 dp con letra 2.0.
- **backend:** tablas, RLS por `ali_puede7`, funciones y prueba SQL de la sección 8 (no se escriben aquí).
- **plataforma:** tipo de cola sin conexión para agregar y marcar; ruta `presupuesto`.
- **finanzas:** solo si el dueño elige la opción B: la función del servidor que registra el lote en el libro de la casa.
- **calidad:** revisión al cierre (D3, D6, D28, D32; ningún precio en voz ni en IA).

## 13. Lo que se construyó en la app y lo que queda por decidir (agente alimentacion)

Esta sección anota dónde la construcción se apartó de la especificación o la completó con una suposición. Nada de esto está decidido: cada punto lleva una recomendación para el dueño.

### 13.1 Lo construido (app, sin servidor real)

- `app/lib/modulos/alimentacion/datos/presupuesto_simple.dart`: interfaz `RepositorioPresupuestoSimple` (una función por cada RPC de la sección 8), versión en memoria y versión «sin servidor» honesta (dice que todavía no está activo; nunca inventa datos ni pierde lo escrito).
- `casos_uso/`: `ServicioPresupuestoSimple` (reglas de la sección 3 y los permisos del dominio), captura en pesos sin `double`, y el menú por ingrediente que resta del monto (solo la lista de la casa, tú y tu pareja; el menú de Papá nunca se consulta).
- `estado/proveedores_presupuesto.dart`: proveedores Riverpod. `repositorioPresupuestoServidorProvider` queda en `null` a propósito: ahí conecta plataforma el repositorio de Supabase y la cola sin conexión.
- `pantallas/`: tarjeta en la raíz de Alimentación, pantalla `/alimentacion/presupuesto`, hojas de producto, de «marcar comprado», del monto y del cierre de la compra.
- La app ahora depende del paquete `alimentacion_dominio` por ruta (`pubspec.yaml`); no se agregó ningún paquete de terceros ni permiso.

### 13.2 Puntos donde la especificación y las decisiones no coinciden del todo

1. **Menú por ingrediente (sección 11, pregunta 7).** La especificación recomendaba no restarlo; D36 y la tarea del arquitecto dicen que sí resta. Se implementó que **sí resta** y se nota en la tarjeta («Del menú de la semana»). Las fórmulas de la sección 3 no lo incluyen: conviene añadir una línea que diga que el menú suma a «ya gastado» y a «por comprar» antes de comparar con el monto. Recomendación: dejarlo así.
2. **Monto por persona.** *Construido el 11/dic/2026 (sección 16).*
3. **Umbral «ya casi».** *Construido el 11/dic/2026 como campo editable al fijar el monto (sección 16).*
4. **Quitar el monto.** El servidor rechaza quitar el de una semana pasada. En la app solo se ofrece «Quitar monto» cuando esa semana (de hoy o futura) tiene un monto propio; un monto heredado se reemplaza, no se quita. Recomendación: dejarlo.
5. **Cierre de la compra.** Se ofrece en la pantalla, nunca solo, y se limita a la semana que se está mirando. La app genera el identificador del movimiento en el teléfono, escribe un solo gasto de Alimentación en el libro de la casa y luego lo vincula; si el vínculo falla, se reintenta el vínculo y **nunca** se registra otro gasto. El libro de la casa (`libro_casa_id`) se resuelve ahora con los tres caminos de la sección 16.
6. **Montos ocultos por omisión.** La app entera empieza con los montos ocultos (mecanismo global de privacidad). Aquí aplica igual: sin tocar «mostrar montos» se ve el indicador, no las cifras, y el lector de pantalla dice «monto oculto». Recomendación: mantenerlo.
7. **Familiar.** Ve el indicador y los renglones con su precio (sección 5), no el monto, el restante, quién agregó ni el cierre; tampoco ve el aviso «pasa del monto» en cifras. Edita y quita solo lo que él agregó. Mientras Papá/Cuidados esté desconectado, la tarjeta y la pantalla no existen para el familiar.
8. **Tablet pública y cuenta Casa.** Ni tarjeta ni pantalla ni botón de agregar, tampoco cuando alguien entra a la tablet solo para una acción. Coincide con la sección 11, pregunta 5.
9. **Semana pasada.** No se agrega a una semana que ya pasó (el botón de agregar se oculta); la lista de una semana pasada solo muestra lo que se compró en ella. La lista de la semana de hoy muestra, marcado «De la semana pasada», lo no comprado que se arrastró.
10. **Aproximación del menú en memoria.** En la versión en memoria, el menú comprado cuenta con el precio vigente por la cantidad planeada, no con el monto real que guarda el servidor, y no arrastra pendientes del menú entre semanas. El servidor manda; al conectar el repositorio real esta diferencia desaparece.

### 13.3 Un defecto encontrado y corregido durante las pruebas

La vista de una semana se guardaba mientras la app seguía abierta; al cambiar de semana con el reloj adelantado, la semana anterior mostraba todavía lo no comprado como «por comprar». Ahora la vista se descarta al salir de la pantalla y se recalcula con la fecha del momento. Queda sin cubrir el caso de dejar la pantalla abierta durante el cambio de lunes: se recalcula al salir y volver, o al cambiar algo.

## 14. Conexión al servidor y a la cola sin conexión (agente plataforma)

### 14.1 Lo construido

- **Repositorio real.** `app/lib/app/alimentacion/repositorio_presupuesto_servidor.dart` implementa `RepositorioPresupuestoSimple` con las RPC de las migraciones 20261168 a 20261170. Vive en la capa de la app (no en el módulo) para respetar la guardia D3 de Alimentación. Las lecturas van a las tablas `ali_lista_simple` y `ali_presupuesto_semanal` (solo SELECT por RLS) y a `ali_resumen_presupuesto_simple` y `ali_estado_presupuesto_simple`; todo lo que escribe va por la cola.
- **Cola.** `app/lib/nucleo/cola/contrato_alimentacion.dart` define nueve tipos `alimentacion.presupuesto.*` (fijar y quitar monto; agregar, editar, borrar, marcar y regresar producto; vincular lote; **registrar lote**, ver 14.4). La carga de cada registro **es** el cuerpo de la llamada a la función, con los nombres exactos de parámetros. Los ids se generan en el teléfono: el id del producto es también el id de su registro, así que guardarlo dos veces o reenviarlo tras una respuesta perdida no duplica (las funciones devuelven `ya_estaba`). Todo va en el nivel 0 (se conserva el orden en que se hizo); solo el vínculo de reparación (`vincular_lote`) va en el nivel 6, después de `fin_movimientos` (nivel 5).
- **Errores.** El texto del servidor se usa solo para reconocer el caso y nunca se muestra: cada código (`42501`, `22023`, `23505`, `54000`, `PGRST202`) y cada mensaje conocido se traduce a un motivo en español sin cifras. Un rechazo permanente pasa a «Por revisar» con lo escrito intacto (se puede reintentar o descartar). Las fallas pasajeras (sin señal, 5xx, token vencido) se reintentan con la espera creciente de la cola.
- **Lectura sin señal.** Copia local cifrada en el almacén seguro (`alimentacion.copia.<persona>`, la borra la limpieza de plataforma al salir, en una baja y al quitar a la persona de la tablet). Lo pendiente de la cola se pone encima al leer, así que lo recién agregado se ve y suma al instante. Sin señal y sin copia, la app lo dice; no muestra una lista vacía.
- **Conexión.** `repositorioPresupuestoServidorProvider` devuelve el repositorio solo con sesión real de Supabase, con hogar y con una cuenta que la matriz de permisos deja ver la lista (dueño, pareja, cuenta maestra; el familiar solo con Papá conectado). Con la cuenta Casa, el cuidador, la demostración o sin hogar queda en `null` y se conserva el comportamiento honesto «sin servidor».
- **Cerrar la compra.** Esta sección se escribió con el cierre en dos pasos (gasto por la cola de Finanzas y vínculo aparte). **Ya no es así:** desde la migración `20261172` es un solo registro de la cola, ver 14.4.
- **Pruebas** (todas con servidor HTTP simulado que toma las firmas de las migraciones y responde `PGRST202` si el nombre de una función o de un parámetro no coincide): contrato contra las migraciones, cola, repositorio de punta a punta, proveedor y D3/D6.

### 14.2 Huecos del servidor (sin migraciones; recomendaciones para backend)

1. **(Resuelto con `20261172`; ver 14.2 bis y 14.4.)** ~~No hay una función que registre el gasto y ligue el lote en una sola transacción~~ (como `fin_msi_crear` en MSI). Eran dos pasos: la app escribe el gasto en `fin_movimientos` por la cola de Finanzas y después llama `ali_vincular_lote_simple`. Si otro dispositivo cambia un precio entre los dos pasos, la suma ya no coincide, el vínculo se rechaza y queda un gasto sin ligar (la app avisa, no registra otro gasto y permite reintentar). *Recomendación:* `ali_registrar_lote_simple(p_hogar_id, p_movimiento_id, p_cuenta_origen_id, p_ids, p_nota, p_fecha)` atómica e idempotente por `p_movimiento_id`.
2. **Orden entre registros del mismo producto.** Tras un fallo de red, el alta espera su reintento y un marcar o editar del mismo producto puede llegar antes y recibir `P0002`. La app lo trata como dependencia y lo reintenta hasta 24 horas (unos 57 intentos) antes de pasarlo a «Por revisar». *Recomendación:* que las funciones de edición toleren un producto ausente de forma idempotente, o una función por lote que reciba el alta y sus cambios.
3. **«Hoy» del servidor y fechas.** El resumen usa «hoy» de México y la app usa la fecha del dispositivo; cerca de la medianoche del lunes pueden no coincidir. Además `p_agregado_en` y `p_comprado_en` admiten hasta 90 días atrás: un teléfono sin señal más de 90 días pasa esos cambios a «Por revisar». *Recomendación:* aceptar `p_hoy` opcional en el resumen y documentar el tope en la interfaz.
4. **El resumen no devuelve los nombres del menú ni el umbral por separado.** La app lee `ali_compras` y `ali_ingredientes` directo para el aviso «ya está en el menú» y, sin resumen guardado en la copia, no puede restar el menú. *Recomendación:* añadir `nombres_menu` (solo texto) al resumen.
5. **Un vínculo cuyo gasto fue rechazado para siempre** sigue reintentando 24 horas, porque «movimiento inexistente» (`P0002`) se trata como dependencia. *Recomendación:* que la app descarte el vínculo cuando el gasto de la cola pasa a «Por revisar». **Ya no ocurre en el flujo normal:** el cierre no crea un gasto aparte; solo la reparación (`vincular_lote`) conserva esa espera.
6. **Lecturas.** Una vista hace unas siete peticiones (dos tablas, resumen o estado, personas, menú). *Recomendación:* una función de lectura agregada si el tiempo de apertura (Fase 4) lo pide.

### 14.2 bis Hueco 1 resuelto en el servidor (agente backend, migración `20261172`)

El hueco 1 de 14.2 (gasto y vínculo en dos pasos, con un gasto sin ligar si otro equipo cambia un precio en medio) **quedó resuelto en el servidor**; plataforma ya lo usa (14.4).

- **Función:** `ali_registrar_lote_simple(p_hogar_id, p_movimiento_id, p_cuenta_origen_id, p_ids, p_nota default null, p_fecha default null, p_monto_esperado default null) -> {movimiento_id, productos, monto_centavos, ya_estaba}`. Es la firma recomendada, con **un parámetro añadido al final** (`p_monto_esperado`: el total que la persona confirmó en pantalla; si ya no coincide, se rechaza con `AL001`).
- **Una transacción, `SECURITY INVOKER`** (patrón de `fin_msi_crear`): inserta el gasto de la categoría del sistema «Alimentación» en el libro compartido de la casa, con la RLS y los disparadores de quien llama (incluido el límite de tarjeta `FN001`), y llama a `ali_vincular_lote_simple` (sin cambios) en la misma transacción. O quedan gasto y vínculo, o nada. El importe lo calcula el servidor (suma de los totales del lote); la app ya no genera ni manda el importe como dato de confianza.
- **Idempotente por `p_movimiento_id`:** repetir devuelve el mismo resultado con `ya_estaba = true`, también si dos llamadas llegan a la vez (candado por id). Un gasto que ya exista con ese id y sea el de esta compra (flujo viejo: gasto hecho, vínculo pendiente) solo se liga, sin duplicarse; uno anulado, de otra cuenta o de otro importe da `AL006`.
- **Errores de código estable** (clave en `message`, frase sin datos en `hint`; la app los traduce): `AL001` `lote_monto_cambio` (un precio cambió), `AL002` `lote_sin_precio`, `AL003` `lote_no_comprado`, `AL004` `lote_ya_ligado`, `AL005` `lote_renglon_inexistente`, `AL006` `lote_movimiento_otro`, `AL007` `lote_libro_casa_sin_elegir`, `AL008` `lote_cuenta_invalida`, `AL009` `lote_categoria_faltante`, `AL010` `lote_cambio_en_curso`; además `42501`, `22023`, `FN001` y `55000` tal cual.
- **Si otro equipo cambia un precio en medio:** el vínculo se rechaza, se deshace también el gasto y la app recibe el motivo (`AL001`); reintenta con el total nuevo y **el mismo id de movimiento** (no se «gastó»). Ya no queda un gasto sin ligar. Probado con una sesión que cambia el precio con su transacción abierta mientras llega el cierre (`concurrencia_registrar_lote.sh`, escenario C).
- **Quién:** dueño y pareja que escriben en el libro de la casa; Casa, cuidadora, familiar, maestra, otro hogar, `anon` y `service_role` no (`42501`).
- **Lo que cambia para plataforma:** el cierre pasa de dos registros de cola (gasto de Finanzas, nivel 5; vínculo, nivel 6) a **uno solo** de Alimentación con la carga igual a los parámetros de la función. `ali_vincular_lote_simple` se conserva para reparar un gasto ya existente. Para asistente: documentar la operación en `api/openapi.yaml` (API 0.14.0) con los errores `AL001` a `AL010`.
- **Pruebas:** `supabase/tests/156_alimentacion_registrar_lote_simple.sql` (128 afirmaciones) y `supabase/tests/concurrencia_registrar_lote.sh`. Detalle en `supabase/README.md`.
- **Lo que no se resolvió:** el hueco 2 (orden entre registros del mismo producto) y los demás de 14.2 siguen como están.

### 14.3 Decisiones para el dueño

- **Rechazo inmediato sin interrumpir.** Agregar, editar, marcar o borrar que el servidor rechaza no lanza error en pantalla: queda en «Por revisar» y el aviso global lo muestra. Solo el cierre de la compra avisa en el momento. Recomendación: dejarlo así.
- **Cerrar la compra necesita señal** (hay que leer el libro y las cuentas del servidor). Si la señal se pierde justo al enviar, el cierre queda guardado en la cola con su id y sube solo al volver (un gasto, un vínculo, sin duplicar). Recomendación: dejarlo.
- **Cuánto se reintenta un precio que cambió (`AL001`) o un lote que cambió en medio (`AL010`):** la app lo reintenta con el mismo id **15 minutos aproximadamente** (`plazoLoteCambiado`, propuesta de plataforma) y luego lo pasa a «Por revisar». Con el total ya confirmado no tiene sentido esperar horas. El límite de la tarjeta (`FN001`) conserva las 24 horas de siempre. Si prefieres otro plazo, se cambia en una constante.
- **Copia local con dinero** en el almacén seguro, por persona. Recomendación: mantenerla (D7) y borrarla con la limpieza (ya lo hace).

### 14.4 El cierre de la compra con `ali_registrar_lote_simple` (agente plataforma)

Lo que cambió en la app (la sección 14.1 describía el cierre en dos pasos; esto la reemplaza en ese punto):

- **Un solo tipo de cola**, `alimentacion.presupuesto.registrar_lote` (nivel 0, personal: nunca con el origen «tablet de la casa»). Su carga **es** el cuerpo de la función: `{p_hogar_id, p_movimiento_id, p_cuenta_origen_id, p_ids, p_nota, p_fecha, p_monto_esperado}`. **Ya no se escribe el gasto por la cola de Finanzas** (`finanzas.movimiento`) en este flujo ni se encola un vínculo aparte. `ali_vincular_lote_simple` (`vincular_lote`, nivel 6) se conserva en el contrato y en el repositorio **solo para reparar un gasto que ya existe**; el servicio ya no lo llama.
- **Id del movimiento del teléfono.** El servicio genera el UUID y el registro de la cola usa **ese mismo id**: guardarlo dos veces, o reenviarlo tras una respuesta perdida, no duplica (el servidor responde `ya_estaba`). Un nuevo intento después de un rechazo permanente usa un id nuevo; el rechazado queda en «Por revisar» para reintentar o descartar.
- **`p_monto_esperado` SIEMPRE.** La hoja de confirmación pasa al servicio el lote que mostró (`confirmado`). Si el lote actual ya no tiene los mismos productos y el mismo total, **no se manda nada** y se pide revisar; si coincide, se manda ese total como `p_monto_esperado`. El enviador rechaza (sin llamar al servidor) una carga sin él (`ContratoRpc.exigidosPorLaApp`), aunque el servidor lo deje opcional. `p_fecha` es el día del teléfono; `p_nota`, la nota de siempre.
- **Antes de encolar,** el repositorio comprueba que el libro de la casa esté elegido, que la cuenta sea de las que ofrece el libro y que **no haya cambios sin subir de esos productos** (alta, edición, marcar): si los hay, intenta subirlos y, si no suben, no cierra. Sin eso el servidor vería el producto sin comprar (`AL003`) o inexistente (`AL005`) por culpa de la propia cola.
- **Errores** (el texto del servidor nunca se muestra; todos los motivos son en español, sin códigos, cifras ni dinero):

| Código | Qué hace la app |
|---|---|
| `AL001` un precio cambió | se reintenta con el mismo id unos 15 min; si persiste, «Por revisar» con motivo legible |
| `AL010` el lote cambió en medio | igual que `AL001` |
| `FN001` límite de la tarjeta | política de 24 h ya existente (57 intentos); luego «Por revisar» |
| `AL002` sin precio, `AL003` ya no comprado, `AL004` ya ligado, `AL005` producto inexistente, `AL006` movimiento con otro contenido, `AL007` libro sin elegir, `AL008` cuenta inválida, `AL009` sin categoría | rechazo permanente: «Por revisar» al primer intento, con lo escrito intacto |
| `42501` sin permiso (incluye no escribir en el libro de la casa), `22023` datos o fecha, `55000` cuenta no activa, `23503` cuenta que no existe | rechazo permanente |

- **Qué ve la persona.** Un rechazo permanente se avisa **en el momento** en la hoja de cierre, con su motivo, y no deja gasto ni vínculo; la lista sigue ofreciendo el cierre. Si el cierre queda pendiente (sin señal, o `AL001`/`AL010`/`FN001` reintentándose), la pantalla dice que quedó guardado y que, si algo cambió en la lista, aparecerá en «Por revisar». Mientras está pendiente, la lista ya ve los productos como ligados (no se ofrece otro cierre).
- **Pruebas.** Contrato: nombres, orden, tipos y valores por omisión de `ali_registrar_lote_simple` contra el `.sql`, que `AL001` a `AL010` siguen en la migración cada uno con su clave, y que `FN001`, `55000`, `42501` y `22023` siguen en el servidor. Cola: una sola llamada con los parámetros exactos y sin tocar `fin_movimientos`, nivel 0 tras marcar, idempotencia, respuesta perdida, cada código de la tabla, la carga sin `p_monto_esperado`, tablet de la casa. Servicio y repositorio: total confirmado, lote cambiado, cambios sin subir, rechazo inmediato, señal perdida al enviar. D3/D6: ningún importe llega a voz, IA, `print` ni `debugPrint`, ni al texto de «Por revisar», con el servidor devolviendo cifras en sus mensajes. El servidor simulado (`servidor_presupuesto_simulado.dart`) implementa `ali_registrar_lote_simple` con las mismas reglas y claves que la migración.
- **Lo que no se verificó:** nada de esto corrió contra un Supabase real (solo el servidor HTTP simulado). El orden de un cierre tras un marcar que está en espera por red lo cubre la comprobación previa del repositorio, no una prueba de dos sesiones.

## 15. Elegir el libro de la casa desde Ajustes de Finanzas (agente finanzas, 11/dic/2026)

> Cierra el pendiente de la sección 13.2, punto 5 («falta que alguien defina quién fija el libro de la casa»), con la decisión del dueño del 11/dic/2026 (`docs/DECISIONES.md`, «Decisiones del dueño tras el PR #5», punto 2): se combinan los tres caminos. **(a)** Con **un único libro compartido** en el hogar, se usa ese. **(b)** Con **varios**, Alimentación **pregunta al cerrar la primera compra** y lo elegido queda guardado. **(c)** Se puede **cambiar después en Ajustes de Finanzas**. La categoría «Alimentación» es una cuenta de tipo `de_gasto` dentro de un libro; lo que se elige es **el libro compartido**.

> **Nota (sección 17):** lo que sigue es la descripción original. Hoy la tarjeta usa el servicio de Alimentación (sin lector propio), el dueño **y la pareja** cambian el libro con `ali_fijar_libro_casa`, y el texto de solo lectura es «Solo lectura: lo cambian el dueño y la pareja» (la cuenta maestra sigue en solo lectura). Los huecos 1 de 15.3 y 15.2.1 quedaron resueltos.

### 15.1 Lo que se construyó (solo la parte (c), en la carpeta de Finanzas)

- **Pantalla:** Finanzas › Ajustes › tarjeta «Libro de la casa para la comida» (`app/lib/modulos/finanzas/pantallas/laptop/libro_casa_alimentacion.dart`). Muestra el libro elegido (o «Todavía no hay un libro elegido»), la lista de libros compartidos vigentes donde la persona escribe (nombre y quiénes lo llevan; ni saldos ni montos) y, ya elegido, «Sin elegir» (Alimentación vuelve a preguntar al cerrar la compra). **Solo el dueño cambia**; la pareja y la cuenta maestra lo ven con «Solo lectura: lo cambia el dueño». No se dibuja para el familiar, la cuidadora ni Casa. Al abrir Ajustes se vuelve a leer lo del servidor.
- **Dato:** `app/lib/modulos/finanzas/datos/libro_casa_alimentacion.dart` (interfaz `RepositorioLibroCasaAlimentacion`: `libroElegidoId()` y `elegir(String?)`; versión Supabase y versión en memoria) y `estado/proveedores_libro_casa.dart` (`repositorioLibroCasaAlimentacionProvider` y `libroCasaAlimentacionProvider`, un `AsyncNotifier<String?>` con `fijar(String?)` y `refrescar()`).
- **Contra el servidor:** **no existe una función del servidor para esto**. La fila es `ali_ajustes (hogar_id, libro_casa_id)`, y el dueño la escribe directo con un `upsert` por `hogar_id` (privilegio por columna ya concedido a `authenticated`; la política de fila exige `ali_puede7(hogar_id, 'ajustes', null, 'escribir')`, que solo cumple el dueño; el disparador `ali_ajustes_validar` rechaza con `22023` un libro que no sea compartido, activo y del mismo hogar). Solo se manda `hogar_id` y `libro_casa_id`; `actualizado_por` y `actualizado_en` los pone el disparador `ali7_propio`. No se escribió ninguna migración.
- **Pruebas:** `app/test/modulos/finanzas/libro_casa_alimentacion_test.dart` (repositorio contra una fuente simulada: una fila por hogar, no lee otro hogar, sin señal; tarjeta: el dueño elige, quita la elección, rechazo del servidor, pareja y maestra en solo lectura, libro elegido que ya no se ve).

### 15.2 Coordinación con Alimentación (lo que hay que hacer de su lado)

1. **Un solo lugar de lectura.** Alimentación ya lee `ali_ajustes.libro_casa_id` en `RepositorioPresupuestoServidor.libroDeLaCasa()`. Como Finanzas **no importa** archivos de Alimentación (ni al revés), hoy hay **dos lectores de la misma fila**. *Recomendación:* que Alimentación use `libroCasaAlimentacionProvider` / `RepositorioLibroCasaAlimentacion` (de Finanzas, solo ids) para **leer y para escribir** cuando el dueño elige al cerrar la primera compra, de modo que las dos pantallas muestren siempre lo mismo. Si prefiere conservar su propio lector, basta con que, al elegir, **también** llame a `ref.read(libroCasaAlimentacionProvider.notifier).refrescar()`.
2. **La regla (a) y (b) es de Alimentación.** La app de Finanzas **no** aplica «si hay un único libro compartido se usa ese»: eso lo decide Alimentación al cerrar la compra (si no hay fila, y hay exactamente un libro compartido donde escribe quien cierra, lo usa y **guarda la elección** con `ali_ajustes`; si hay varios, pregunta). La tarjeta de Ajustes solo muestra y cambia lo guardado, y su texto explicativo ya cuenta las tres reglas; si Alimentación todavía no las implementa, hay que quitar esa frase o construirlas.
3. **Cambiar el libro no mueve gastos ya registrados.** Lo ya ligado queda donde está; el cambio vale para los cierres siguientes. Un cierre **ya encolado** con una cuenta del libro anterior puede salir con `AL008` (la cuenta no es del libro de la casa): se va a «Por revisar» y se reintenta con una cuenta del libro nuevo (comportamiento de la sección 14.4, sin cambios).

### 15.3 Huecos del servidor y recomendación (para backend; **sin migraciones en esta tanda**)

| # | Hueco | Recomendación |
|---|---|---|
| 1 | **Escribir la tabla directo no deja bitácora ni valida quién es «el dueño de la casa».** La política usa `ali_puede7(..., 'ajustes', ..., 'escribir')` (cuenta `dueno`); la cuenta maestra con el rol de dueño cae en `maestra`, que no escribe. Está bien, pero es un contrato implícito entre la política y la app. | Una función `ali_fijar_libro_casa(p_hogar_id uuid, p_libro uuid)` `SECURITY INVOKER` que haga el mismo `upsert`, con un error de código estable (`AL011 libro_casa_invalido`, sin cifras) y que devuelva `{libro_casa_id}`. La app cambiaría **una línea** (`fuente.rpc` en lugar de `fuente.guardar`). No es urgente. |
| 2 | **El servidor no impide cambiar el libro con cierres en vuelo.** Un cierre que otro aparato tiene en cola con cuentas del libro anterior falla con `AL008` y pasa a «Por revisar» (seguro, pero ruidoso). | Dejarlo así: es un cambio raro, de un solo dueño. Si molesta, `ali_registrar_lote_simple` podría aceptar la cuenta de **cualquier** libro compartido donde la persona escriba y registrar el gasto **en el libro de esa cuenta**; **no se recomienda** (rompe «un solo libro de la casa»). |
| 3 | **Quitar la elección (`libro_casa_id = null`) deja los cierres encolados sin libro.** Dan `AL007` y van a «Por revisar». | Aceptable: «Sin elegir» es una acción deliberada del dueño y la tarjeta lo avisa («Alimentación te preguntará el libro al cerrar la próxima compra»). |
| 4 | **Un libro compartido privado donde la pareja no es miembro** se puede elegir, y la pareja no podría cerrar compras (`42501`). La tarjeta lista los libros con los miembros para que el dueño lo vea, pero el servidor no lo impide. | Mantenerlo (decisión del dueño sobre libros privados, D19). Si se quiere, que `ali_ajustes_validar` exija que **todos los adultos con Alimentación** escriban en el libro, o que la tarjeta avise «tu pareja no escribe en este libro». |

### 15.4 Qué no se verificó

- Nada corrió contra un Supabase real: el `upsert` por `hogar_id` con privilegios por columna (`insert (hogar_id, libro_casa_id)`, `update (hogar_id, libro_casa_id)`) se leyó en la migración `20261126` y se probó solo contra una fuente simulada. **Falta una prueba SQL** que cubra: el dueño inserta y actualiza la fila; la pareja, el familiar y Casa reciben `42501`; un libro personal o de otro hogar da `22023`.
- La regla de «un único libro compartido» (15.2, punto 2) no es de esta tanda.

## 16. Monto por persona, umbral «Ya casi» editable y libro de la casa del cierre (agente alimentacion, 11/dic/2026)

> Decisiones del dueño del 11/dic/2026 (`docs/DECISIONES.md`). No se escribieron migraciones ni se agregaron paquetes o permisos.

### 16.1 Monto semanal por persona

- **Modelo (`alimentacion_dominio`):** `MontoSemanal` lleva `personaId` (nulo = hogar) y `umbralCercaPuntosBase`. `montoSemanalVigente`, `montoVigente`, `umbralVigente`, `resumenDeSemana` y `resumenesPorSemana` aceptan `personaId`: con él solo cuentan los renglones que **esa persona agregó** y su propio monto; una persona sin monto propio **no hereda** el del hogar. El monto del hogar sigue existiendo y cuenta toda la lista.
- **Quién (espejo de `ali_puede_simple` y `ali8s_validar_lectura`):** dueño y pareja fijan, quitan y ven **solo el suyo** («Mío»); la cuenta maestra **lee** el de cada persona que tiene uno (solo lectura); el familiar con Papá conectado solo pregunta el indicador **del hogar** (sin cifras ni selector); Casa/tablet y cuidadora no ven nada. El menú de Papá nunca entra (lo decide el servidor al sumar `ali_compras`).
- **Pantalla:** si hay más de un monto que ver, un selector («Del hogar», «Mío» o el nombre de la persona) con objetivos de 48 dp. La vista de una persona dice que cuenta solo lo que esa persona agregó y no ofrece el cierre de la compra ni «Quién agregó» (el gasto es del hogar).
- **Servidor:** `ali_fijar_monto_semanal(..., p_persona_id, p_umbral_cerca_pb)`, `ali_quitar_monto_semanal(..., p_persona_id)` y las dos lecturas con `p_persona_id` (contrato en `contrato_alimentacion.dart`, verificado contra las migraciones). La copia local guarda cada resumen aparte (`aaaa-mm-dd` y `aaaa-mm-dd@persona`); lo pendiente de la cola se pone encima, también por ámbito.
- **Aproximación:** en la versión en memoria el menú por ingrediente **no** se suma a la vista de una persona (el servidor sí suma su lista de compras del menú).

### 16.2 Umbral «Ya casi» editable

- Campo «Aviso «Ya casi» (% del monto)» en la hoja del monto: de 0 % a 50 %, hasta dos decimales, leído **sin `double`** a puntos base (10 % = 1000). Vacío conserva el anterior (el servidor lo hereda por ámbito; 10 % la primera vez). Viaja junto con el monto. La pantalla dice «Ya casi aparece cuando queda el X % del monto o menos». Fuera de rango se explica en español y no guarda nada.
- El indicador del familiar sigue siendo solo «Cabe / Ya casi / Se pasó».

### 16.3 Libro de la casa del cierre de compra

La categoría «Alimentación» es una cuenta `de_gasto` dentro de un libro; **se elige el libro** (un libro compartido y activo).

1. **Un único libro compartido:** se usa solo y se **guarda** al confirmar el primer cierre. La hoja lo dice. (Desde la `20261174` el servidor también lo usa y lo guarda él mismo; ver la sección 17.)
2. **Varios:** la hoja pregunta con una lista («Libro de la casa»), carga las cuentas de pago de ese libro y, al confirmar, guarda la elección y registra el gasto en él.
3. **Cambiarlo después:** `ServicioLibroCasa.cambiar(libroId)`, reutilizable por Ajustes de Finanzas.
4. **Nombres reutilizables** (exportados por `app/lib/modulos/alimentacion/alimentacion.dart`): `servicioLibroCasaProvider` (`ServicioLibroCasa`: `situacion()`, `usarParaLaCompra({libroId})`, `cambiar(libroId)`), `libroCasaProvider` (`SituacionLibroCasa`; tras `cambiar` hacer `ref.invalidate(libroCasaProvider)`), `EstadoLibroCasa`, `LibroCasaAlimentacion`. El repositorio del servidor vive en `app/lib/app/alimentacion/repositorio_libro_casa_servidor.dart`.
5. ~~**Quién puede guardarlo: solo el dueño** (política de `ali_ajustes`). La pareja y la cuenta maestra ven un aviso («Solo el dueño deja guardado el libro de la casa…») y no se envía nada.~~ **Reemplazado por la sección 17:** el dueño y la pareja lo guardan con `ali_fijar_libro_casa`; ya no hay aviso de que la pareja no puede.

### 16.4 Huecos del servidor (para backend; sin migraciones en esta tanda)

| # | Hueco | Recomendación |
|---|---|---|
| 1 | ~~La pareja no puede guardar `libro_casa_id`~~ **Resuelto con la migración `20261174` (`ali_fijar_libro_casa`, dueño y pareja); la app ya la usa (sección 17).** | — |
| 2 | ~~Con **un único** libro compartido, el servidor exige el libro guardado antes del cierre.~~ **Resuelto con la `20261174`:** el cierre usa y guarda el único libro compartido activo; con cero o varios y ninguno guardado, `AL007`. | — |
| 3 | La elección del libro **no pasa por la cola**: sin señal no se guarda y se avisa. | **Sigue abierto a propósito (sección 17.3):** no se creó un tipo de cola; hace falta conexión para elegir el libro. |
| 4 | Fase 7: `ali_marcar_comprada` (compras de la casa) también se beneficia del libro guardado. | Sin cambio. |

**Coordinación con Finanzas (sección 15.2):** ~~hoy hay dos lectores de `ali_ajustes`~~ **Resuelto:** la tarjeta de Ajustes de Finanzas ya usa `servicioLibroCasaProvider`/`libroCasaProvider` de Alimentación (no hay otro lector) y, al cambiar el libro, invalida `libroCasaProvider`.

### 16.5 Qué no se verificó

Nada corrió contra un Supabase real; la escritura directa de `ali_ajustes` y las lecturas por persona se probaron contra el servidor simulado, cuyas reglas se tomaron de las migraciones. No se probaron lector de pantalla ni dispositivos reales.

## 17. La pareja también fija el libro de la casa y el cierre usa el único libro compartido (agente alimentacion, 11/dic/2026)

> Decisión del dueño (10/dic/2026), con la migración ya verificada `20261174000000_alimentacion_fijar_libro_casa.sql` (`supabase/README.md`, sección de la `20261174`; prueba `supabase/tests/160_alimentacion_fijar_libro_casa.sql`). No se agregaron paquetes ni permisos. **Cierra el hueco de la pareja** de las secciones 15.3 (1) y 16.4 (1 y 2).

### 17.1 Qué cambió en el servidor y qué usa la app

- **`ali_fijar_libro_casa(p_hogar_id, p_libro_id) -> {libro_casa_id, ya_estaba}`:** el dueño y la pareja la llaman en cualquier momento (fijar o cambiar). `42501` a cualquier otro rol (familiar con o sin Papá, Casa, cuidadora, cuenta maestra); `22023` si el libro no es compartido, activo y del hogar. Idempotente (`ya_estaba`). La escritura directa de `ali_ajustes` sigue siendo solo del dueño y **la app ya no la usa**.
- **`ali_registrar_lote_simple`** (misma firma): con `libro_casa_id` nulo usa y guarda el **único** libro compartido activo del hogar; con cero o varios y ninguno guardado responde **`AL007`** (ahora: «no hay libro guardado y no hay un único compartido»). Quien cierra debe escribir en ese libro (`42501` si no).
- **En la app:** `RepositorioLibroCasaServidor.elegir` llama a la función (`fuente.rpc(funcionFijarLibroCasa, …)`); `ServicioLibroCasa.cambiar` / `usarParaLaCompra` la usan para el dueño **y la pareja** (`PermisosPresupuestoSimple.puedeElegirLibroDeLaCasa` ahora es dueño o pareja; la cuenta maestra no). Mensajes en español, sin texto del servidor: `42501` → «Solo el dueño o la pareja eligen el libro de la casa.»; `22023` → «Ese libro no es un libro compartido activo del hogar.»; sin señal → «Sin conexión: elegir el libro de la casa necesita señal…». Se quitó el aviso de que la pareja no puede guardar el libro.
- **Contrato:** `funcionFijarLibroCasa` y `parametrosFijarLibroCasa` en `app/lib/nucleo/cola/contrato_alimentacion.dart`; la prueba de contrato lee la migración `20261174` (firma, `jsonb`, `SECURITY DEFINER`, concesión solo a `authenticated`, `42501` y `22023`, `AL007`) y comprueba que la app no escribe `ali_ajustes` directo. `ali_libro_casa_unico` es un auxiliar del servidor que la app **no** llama.

### 17.2 `AL007` al cerrar una compra

Si el servidor responde `AL007`, el cierre queda en «Por revisar» con el motivo («Falta elegir el libro compartido de las compras de la casa. Elígelo y cierra la compra otra vez.»), y el repositorio lanza `ErrorLibroCasaPorElegir` (lleva el `movimientoId`, la cuenta pedida y los libros compartidos). La hoja «Registrar la compra en Finanzas» muestra el aviso «Falta elegir el libro de la casa…» y el **selector de libros compartidos**; al confirmar guarda la elección con la función y **reintenta el cierre con el mismo `p_movimiento_id`** (se reactiva el mismo registro de la cola; no se duplica). Si la persona eligió otra cuenta de pago (por ejemplo, de otro libro), el intento anterior se descarta y el cierre lleva un movimiento nuevo. Funciona igual para el dueño y para la pareja. Con la regla del servidor, el camino normal sigue siendo: libro guardado, o el único compartido (se guarda solo), o la pregunta con varios antes de enviar nada; `AL007` es la red de seguridad cuando la vista de la app y la del servidor no coinciden.

### 17.3 Sin conexión (hueco documentado, sin tipo nuevo de cola)

Elegir o cambiar el libro **necesita señal**: no hay un tipo de cola para `ali_fijar_libro_casa`. Sin conexión se avisa («Sin conexión: elegir el libro de la casa necesita señal. Inténtalo de nuevo cuando vuelva.»), no se guarda nada y el cierre rechazado por `AL007` sigue en «Por revisar» (nada queda pendiente de subir). Con señal se elige y el cierre se reintenta. Es lo mismo que pasaba con la escritura directa. **Hueco:** una elección hecha sin señal se pierde (hay que repetirla); la función es idempotente, así que encolarla sería seguro si el dueño lo pide (tipo de cola `alimentacion.presupuesto.fijar_libro_casa`, nivel 0, antes del cierre).

### 17.4 Ajustes de Finanzas

La tarjeta «Libro de la casa para la comida» sigue siendo la de `app/lib/modulos/finanzas/pantallas/laptop/libro_casa_alimentacion.dart` y usa el servicio de Alimentación; no hay otro lector del libro. El dueño **y la pareja** eligen; la cuenta maestra lo ve («Solo lectura: lo cambian el dueño y la pareja»). Al cambiar se invalida `libroCasaProvider`.

### 17.5 Pruebas

`paquetes/alimentacion_dominio/test/permisos_test.dart` (dueño y pareja sí; maestra, familiar con y sin Papá, cuidadora y Casa no); `app/test/nucleo/cola/contrato_presupuesto_test.dart` (contrato de la `20261174`); `app/test/nucleo/cola/repositorio_presupuesto_servidor_test.dart` (servidor simulado con las reglas de la migración: dueño y pareja guardan, cambian y repiten; familiar, Casa, cuidadora y maestra reciben `42501` traducido; `22023`; `AL007` con selector y mismo movimiento; otra cuenta, nuevo movimiento; sin señal); `app/test/modulos/alimentacion/presupuesto_persona_libro_test.dart` y `presupuesto_pantalla_test.dart` (servicio y hoja, incluido el selector tras `AL007` a 360 dp con letra 2.0 en Futurista, Glass, Bento y Sport, de día y de noche); `app/test/modulos/finanzas/libro_casa_alimentacion_test.dart` (la pareja cambia; la maestra no; se invalida `libroCasaProvider`).

### 17.6 Qué no se verificó

Nada corrió contra un Supabase real (solo el servidor HTTP simulado, con las reglas leídas de la migración). Lo que la prueba SQL `160` cubre en el servidor no se repite aquí. Falta una prueba en dispositivo real y con lector de pantalla del selector tras `AL007`.

### 17.7 Pregunta pendiente para el dueño (de backend)

¿La pareja puede **cambiar** un libro que ya eligió el dueño, o solo elegirlo cuando está vacío? Hoy puede cambiarlo (la app lo permite porque el servidor lo permite); si debe ser solo-si-está-vacío es un cambio de una línea en `ali_fijar_libro_casa` y la app tendría que mostrar el libro como solo lectura para la pareja cuando ya hay uno guardado.

## 18. El presupuesto siempre a la vista y el precio de lo comprado queda para comparar (agente alimentacion, 11/dic/2026)

> Queja del dueño (11/dic/2026), con la app nueva y las migraciones aplicadas hasta la `20261173`/`74`: (1) no veía el presupuesto de comida ni cómo crear la lista de compras; (2) quiere que el precio de lo que compra en la lista simple **quede para comparar después**. **Sin migración, sin paquetes y sin permisos nuevos.** Reemplaza lo que decían la sección 1 («no alimenta el historial») y la sección 2 («si no hay menú, la tarjeta y la lista son la pantalla») donde el código no lo cumplía.

### 18.1 Por qué no se veía (causa)

`PantallaMenuSemana` solo pintaba `TarjetaPresupuestoComida` como encabezado del cuerpo del menú. Si la cuenta no tenía ningún menú, se mostraba solo «No tienes menús para ver»; y con sesión real, si los platillos o el menú **cargaban** o **fallaban**, el estado de carga o de error ocupaba toda la pantalla. En esos tres casos el presupuesto desaparecía, contra la decisión de que sirva **sin recetas ni menús**. Las pruebas montaban la tarjeta sola, por eso no lo detectaron.

### 18.2 Cómo se llega ahora (teléfono, tablet y laptop; mismo código)

- **Raíz de Alimentación (`/alimentacion`):** la tarjeta «Presupuesto de comida» sale **siempre** arriba para quien puede verla, también con el menú cargando, con error de menú o platillos, o sin ningún menú (el vacío del menú pasa a renglón secundario: «Sin menú todavía. El presupuesto de comida funciona sin menú ni recetas.»).
- **Tarjeta:** «Abrir la lista» (a `/alimentacion/presupuesto`), **«Agregar a la lista»** (abre la hoja de nombre, cantidad y precio opcional, sin pasar por la lista; solo para quien puede agregar) y «Fijar monto» (si no hay monto y se puede fijar).
- **Barra de la raíz:** icono «Presupuesto de comida» (canasta) a un toque, junto a los de menú; no sale a quien no ve el presupuesto.
- **Pantalla del presupuesto:** «Agregar a la lista» sigue abajo; tocar un renglón pendiente abre «Marcar comprado» con el **precio y la cantidad reales del ticket**; «Deshacer» a la vista. Nueva acción en la barra: **«Precios de lo que compras»**.
- **Quién lo ve (sin cambios, sección 5):** dueño y pareja con cifras y agregan; cuenta maestra con cifras y solo lectura (sin «Agregar a la lista»); familiar solo con Papá conectado (D32), solo el indicador «Cabe / Ya casi / Se pasó» y puede agregar; cuidadora, tablet de la casa y familiar con Papá desconectado: ni tarjeta, ni icono, ni ruta (la pantalla dice «Esta lista no está disponible para tu cuenta»).

### 18.3 Historial de precios por producto (decisión)

- **Forma elegida (la más simple y segura):** **no se guarda una segunda copia.** El historial se **calcula** de los renglones **comprados con precio** de `ali_lista_simple`, que ya existen en el servidor con su RLS de la sección 5. Quien ve la lista ve el historial; nadie ve más de lo que ya veía; ningún precio sale de la app ni llega a la voz o a la IA (D3, D6). Regresar una compra a pendiente o corregir su precio **corrige el historial solo** (no hay copia que se desfase). Corresponde a «solo-agregar» en espíritu: nada se reescribe, solo se lee.
- **Por qué no usar `ali_precios_historial` (Fase 7):** esa tabla exige un `ingrediente_id` del catálogo (llave foránea) y una compra del menú; la lista simple no tiene catálogo. Forzarlo obligaría a inventar ingredientes o a una migración con riesgo de mezclar dos listas y de contar doble. **Queda sin tocar.**
- **Agrupar:** por **nombre normalizado** (`claveDeNombre`: sin mayúsculas, acentos ni espacios de sobra). «Leche», «leche » y «LÉCHE» son el mismo producto. No se agrupan sinónimos («jitomate» y «tomate rojo») ni se adivina la unidad.
- **Qué se guarda por compra:** fecha (`comprado_en`), precio **unitario** tal como se escribió, cantidad y quién compró. ~~**Tienda/comercio: no existe** en la lista simple, por lo que no se muestra ni se inventa (pregunta 18-A).~~ **Reemplazado por la sección 19:** la tienda y la unidad ya existen (opcionales) y se comparan.
- **Dominio:** `historialPorProducto(items)` → `HistorialProducto` (`ultimoCentavos`, `anterior`, `cambioCentavos`, `minimoCentavos`, `maximoCentavos`, `promedioCentavos` con R1, compras de la más reciente a la más antigua). Ignora pendientes y renglones sin precio.
- **App:** `ServicioPresupuestoSimple.historialDeProductos()` (exige `puedeVerLista`); `historialProductosProvider`; pantalla `PantallaPreciosProductos` en `/alimentacion/presupuesto/precios` («Precios de lo que compras»): por producto, «Última: $X · Subió/Bajó $Y» y, al abrirlo, más barato, promedio, más caro y cada compra con fecha. Con los montos ocultos no sale una cifra. ~~La pantalla avisa que el precio es por unidad escrita y que la lista no guarda unidad ni tienda.~~ **Reemplazado por la sección 19:** la pantalla compara por tienda y «por kilo» o «por litro» cuando hay tienda o unidad, y se ve como antes cuando no las hay.
- **Límites que se dicen:** compara el precio unitario capturado; ~~si el mismo nombre se compró «por kilo» y «por pieza», la comparación es del usuario~~ (con unidad, la sección 19 separa lo comparable de lo que no). No hay alerta de alza ni gráfica en esta tanda.

### 18.4 Pruebas

`paquetes/alimentacion_dominio/test/historial_producto_test.dart` (agrupa por nombre normalizado; ignora pendientes y sin precio; último, cambio, mínimo, máximo y promedio R1; orden; regresar a pendiente lo saca). `app/test/modulos/alimentacion/presupuesto_entrada_test.dart`: sin menú (dueño, pareja, maestra, familiar con Papá; cuidadora, Casa y familiar sin Papá no ven nada), menú que falla o que carga, agregar desde la tarjeta, comprar con precio real y verlo en «Precios», comparación, montos ocultos, acceso por rol a los precios y 360 dp con letra 2.0 en los cuatro estilos, de día y de noche.

### 18.5 Qué no se verificó

Nada se probó en aparato (teléfono, tablet o laptop) ni contra un Supabase real. El enrutado (`context.go` a `presupuesto` y `presupuesto/precios`) no tiene prueba con `GoRouter` real; sí la tienen las pantallas y la visibilidad por rol. La causa en el teléfono del dueño se **dedujo del código**; si ve algo distinto (por ejemplo, una versión instalada anterior a esta tanda), hay que confirmar con la app nueva.

### 18.6 Preguntas para el dueño

- **18-A. Tienda o comercio — RESUELTA el 11/dic/2026: sí (sección 19).** ¿quieres guardar **dónde** compraste cada producto? Hoy la lista no lo guarda. Hacerlo es una migración pequeña (columna opcional `comercio` de hasta 60 caracteres en `ali_lista_simple`, con la misma RLS, y un campo opcional en «Marcar comprado»); la propongo para la siguiente tanda **solo si la pides**, porque el precio por comercio es lo que más sirve para comparar.
- **18-B. Unidad — RESUELTA el 11/dic/2026: sí (sección 19).** ¿agregamos una unidad opcional (kg, pieza, litro) para comparar «por kilo»? Mismo costo que 18-A.

## 19. Tienda y unidad opcionales: comparar entre tiendas y «por kilo» (agente alimentacion, 11/dic/2026)

> **Decisión del dueño (11/dic/2026)** sobre las preguntas 18-A y 18-B: la lista de compras simple guarda, sin obligación, **dónde** se compró (tienda) y **en qué unidad** está el precio. Servidor ya hecho y verificado: migración `20261175000000_alimentacion_lista_comercio_unidad.sql` (`supabase/README.md`; prueba `161_…`), API 0.17.0. **Sin paquetes ni permisos nuevos; sin migración nueva.** Datos de prueba inventados.

### 19.1 Qué reemplaza esta sección

| Dónde | Decía | Ahora |
|---|---|---|
| Sección 18.3, «Qué se guarda por compra» | La tienda no existe en la lista simple | Existe (opcional) y se muestra solo si la persona la anotó; nunca se inventa |
| Sección 18.3, pantalla de precios | «La lista no guarda la unidad ni la tienda: compara con tu criterio» | La pantalla compara por tienda y por kilo/litro cuando hay datos; el aviso ahora explica cómo activarlo |
| Sección 18.3, «Límites» | Mezclar «por kilo» y «por pieza» era cosa del usuario | Con unidad, cada una se compara solo con lo que sí es comparable |
| Sección 18.6, 18-A y 18-B | Preguntas abiertas | Resueltas: sí |
| Secciones 1 y 17 (historial «solo por nombre») | Producto = nombre normalizado | **Sigue igual** (el producto sigue agrupándose por nombre); lo nuevo es que dentro de cada producto se parte en grupos comparables |

Lo demás de las secciones 17 y 18 no cambia (roles, cierre de compra, libro de la casa, montos).

### 19.2 Reglas de los campos (las mismas del servidor)

- **Tienda (`comercio`):** opcional; 1 a 60 caracteres tras recortar y juntar espacios (un tabulador o salto entre palabras cuenta como espacio); sin caracteres de control ni invisibles (ceros de ancho, marcas de dirección, `U+FEFF`). **Texto vacío o solo espacios no es nulo**: la app manda `null` (o no manda el parámetro) cuando la persona no escribió nada, **nunca `''`**; si lo manda, el servidor responde `22023`. El dominio rechaza lo inválido con el mismo mensaje antes de encolar nada.
- **Unidad (`unidad`):** opcional; conjunto cerrado de diez *(reemplazado por trece en la sección 20)*: `kg`, `g`, `l`, `ml`, `pieza`, `paquete`, `caja`, `botella`, `lata`, `docena` (en la app: «Kilo (kg)», «Gramo (g)», «Litro (l)», «Mililitro (ml)», «Pieza», «Paquete», «Caja», «Botella», «Lata», «Docena»; la primera opción del selector es «Sin unidad»). Significa «unidad del precio y de la cantidad» (2.5 kg a $38/kg).
- **Conservar, cambiar, quitar:** `null` conserva lo que había; un valor lo reemplaza; para vaciar un campo ya guardado la app manda `p_quitar_comercio` / `p_quitar_unidad = true` (la hoja lo hace sola cuando la persona deja vacío un campo que tenía). Poner y quitar el mismo campo a la vez es `22023` (el dominio lo rechaza antes de encolar).
- **Un comprado no cambia de tienda ni de unidad** (como no cambia de precio): se regresa a pendiente primero (regresar las conserva). Volver a marcar con **los mismos** datos es idempotente (`ya_estaba`); con otra tienda u otra unidad el servidor da `22023 «El producto ya está comprado»`.
- **Mayúsculas:** el servidor distingue «Bodega» de «bodega». La app lo resuelve de dos maneras: (1) **al capturar**, si lo escrito es la misma tienda que una ya usada (sin importar mayúsculas, acentos ni espacios) se manda con **la escritura ya usada** (`tiendaCanonica`), así una tienda no se parte en dos; (2) **al comparar**, la clave es `claveDeTienda` (sin mayúsculas, acentos ni espacios de sobra), de modo que aun lo ya guardado como «Bodega» y «bodega» se junta.

### 19.3 Dominio (`paquetes/alimentacion_dominio`)

- `UnidadCompra` (diez valores; **trece desde la sección 20**): `codigo`, `nombre`, `singular`, `plural`, `familia` (`masa`, `volumen`, `otra`) y `factorABase`; `UnidadCompra.deCodigo` (minúsculas, recortada; lo desconocido es `null`); `etiquetaCantidad` («2.5 kg», «1 pieza», «3 piezas»).
- `validarComercio`, `tiendaOpcional`, `claveDeTienda`, `tiendaCanonica`, `tiendasUsadas(items)` (las tiendas ya usadas, la de uso más reciente primero, sin repetir) y `maxComercio = 60`.
- `ItemLista` lleva `comercio` y `unidad`; `editar` y `marcarComprado` aceptan `comercio`, `unidad`, `quitarComercio` y `quitarUnidad`.
- **Comparación (`historial_producto.dart`):** `CompraDeProducto` lleva `comercio` y `unidad`; `HistorialProducto.grupos` parte las compras de un producto en `GrupoDePrecios`:
  - **«Por kilo»:** `kg` y `g` juntos (1 kg = 1000 g). **«Por litro»:** `l` y `ml` juntos (1 l = 1000 ml). El precio comparable de una compra en `g` o `ml` es `precio × 1000` por kilo o litro: exacto en centavos, sin decimales.
  - **Misma unidad:** `pieza`, `paquete`, `caja`, `botella`, `lata` y `docena` **no se convierten entre sí ni a otra cosa** (nunca se divide una docena entre 12): cada una es su propio grupo.
  - **Sin unidad:** las compras sin unidad forman su grupo («precio como lo escribiste», como hasta hoy) y **no se mezclan** con las que sí la tienen.
  - Dentro de cada grupo: último precio, cambio contra la compra anterior, mínimo, máximo y promedio (R1) **comparables**; y `tiendas`: una fila por tienda (`PrecioEnTienda`) con mínimo, máximo, promedio, último y número de compras, de la más barata a la más cara por promedio (empate: último precio más bajo, luego nombre).
  - **`tiendaMasBarata`** solo existe si hay **al menos dos tiendas** con datos y no promedian lo mismo; `diferenciaEntreTiendasCentavos` es lo que la más cara promedia de más. Las compras del grupo sin tienda **no entran** a la comparación (se cuentan: `sinTienda`). No se inventa nada: una tienda sola nunca es «la más barata», una compra sin precio nunca entra.
  - `HistorialProducto.tieneTiendaOUnidad` dice si hay que mostrar por grupos; si es `false` la pantalla se ve **exactamente como en la sección 18**.
- «Más barata» se decidía por el **promedio** de la tienda. **Reemplazado en la sección 20: ahora es por el último precio comparable.**

### 19.4 App

- **Campos opcionales** (`CamposTiendaUnidad`, `pantallas/campos_tienda_unidad.dart`): «Tienda (opcional)» con **sugerencias** (hasta cinco chips de las tiendas ya usadas, filtradas por lo que se escribe, sin repetir «Bodega» y «bodega»; tocar una la pone) y «Unidad (opcional)» con selector de las diez *(trece desde la sección 20)*. Salen en **«Agregar a la lista»** / «Editar producto» y, sobre todo, en **«Marcar comprado»**, junto a la cantidad y el precio reales del ticket, ya puestas con lo planeado si el producto lo traía. Dejarlas vacías es lo normal y no estorba.
- **Servicio y repositorios:** `ServicioPresupuestoSimple.agregar/editar/marcarComprado` aceptan `comercio` y `unidad` (y `quitar*` en editar y marcar); `tiendasUsadas()` para las sugerencias (exige poder ver la lista). El repositorio del servidor manda `p_comercio` y `p_unidad` solo cuando hay valor, y `p_quitar_*` solo cuando se vacía; el repositorio en memoria aplica las mismas reglas del dominio. Lee `comercio` y `unidad` de `ali_lista_simple`; una unidad desconocida se ignora sin tirar el renglón.
- **Lista del presupuesto:** un renglón con unidad muestra «2.5 kg × $38.00 = $95.00» y, con tienda, una línea «Tienda: Bodega»; sin ellas, igual que antes.
- **«Precios de lo que compras»:** si el producto no tiene tienda ni unidad, **se ve como hoy**. Si las tiene: el subtítulo dice «Última: $40.00 por kilo en Mercado · Bajó $1.00»; al abrirlo hay un bloque por grupo comparable («Por kilo», «Por litro», «Por pieza (no se convierte a otras unidades)», «Sin unidad (precio como lo escribiste)») con más barato / promedio / más caro, «Por tienda» (la más barata marcada y cuánto ahorra frente a la más cara), el aviso «N compras sin tienda no entran a la comparación» y cada compra con su fecha, precio por unidad, cantidad con unidad, tienda y, si se pesó en gramos o mililitros, su equivalente («= $40.00 por kilo»). Con los montos ocultos no se ve una cifra; la tienda sí, porque no es dinero.
- **Cola sin conexión:** `p_comercio`, `p_unidad`, `p_quitar_comercio` y `p_quitar_unidad` son parámetros **opcionales** del contrato de `agregar`, `editar` y `marcar`; los cuerpos ya encolados (sin ellos) **siguen valiendo** y pueden convivir en la misma cola con los nuevos. Lo encolado se ve al instante en la lista (con su tienda y unidad) aunque no haya señal. Los `22023` nuevos se traducen a un motivo en español **sin lo escrito ni el texto del servidor** (tienda inválida, unidad fuera del conjunto, poner y quitar a la vez); «ya está comprado» conserva su motivo.
- **Emulador del servidor de las pruebas** (`app/test/nucleo/cola/servidor_presupuesto_simulado.dart`, el que atiende `ali_*_item_simple`; `postgrest_simulado.dart` es el genérico y no simula estas funciones): replica las reglas de la `20261175` (normalización y límite de la tienda, control e invisibles, unidad cerrada y en minúsculas, vacío = `22023`, poner y quitar a la vez = `22023`, conservar con `null`, quitar con `p_quitar_*`, comprado inmutable con idempotencia exacta, «Bodega» ≠ «bodega»). Las firmas salen de la propia migración (`firmas_presupuesto.dart` ahora lee también la `20261175`).

### 19.5 Quién ve y quién escribe (sin cambios; sección 5)

La tienda y la unidad **no tienen permisos propios**: las ve y las escribe quien ya podía ver o escribir la lista (el servidor lo hace cumplir con la misma RLS y las mismas funciones). Dueño y pareja: ven, agregan, editan, marcan y comparan. Cuenta maestra: ve (renglones y precios por tienda) y no escribe. Familiar con Papá conectado: ve la lista y los precios por tienda, agrega con tienda y unidad y edita los suyos; **no marca**. Cuidadora, tablet de la casa y familiar con Papá desconectado: **ni los campos, ni las tiendas, ni los precios** (la pantalla dice «Esta lista no está disponible para tu cuenta»).

### 19.6 Privacidad (D3, D6)

- **Tienda, unidad y precios nunca van** a la IA, a la voz, a la bitácora ni a los avisos: ningún archivo de voz, asistente, herramientas o puente a las bocinas importa el presupuesto (la guardia estática lo sigue comprobando), y la proyección sin dinero de la voz (`pendientesSinDinero`) no trae tienda ni unidad (con prueba).
- **No pasan al movimiento de Finanzas:** el cierre de la compra (`ali_registrar_lote_simple`, sin cambios) no las manda ni las recibe; con prueba de que ni el gasto ni la llamada de cierre contienen el nombre de la tienda. «Por revisar» describe un cambio solo por el nombre del producto, sin tienda, unidad ni precio.
- La tienda es un dato de comercio: **no sale de la app** y no se copia a ningún mensaje de error (los motivos son frases fijas).

### 19.7 Pruebas (resultados reales en el reporte de la tanda)

- **Dominio** (`paquetes/alimentacion_dominio/test/tienda_unidad_test.dart`): reglas de la tienda (60/61, vacía, solo espacios, control e invisibles, claves, canónica, tiendas usadas), las diez unidades, conservar/cambiar/quitar, poner y quitar a la vez, comprado inmutable, regresar conserva, voz sin tienda, y la comparación (sin datos igual que antes; kg↔g y l↔ml; docena y pieza aparte; sin unidad aparte; tiendas, promedio R1, empate, una sola tienda, compras sin tienda).
- **Cola con cuerpos viejos y nuevos** (`app/test/nucleo/cola/cola_tienda_unidad_test.dart`) y **de punta a punta** (`repositorio_tienda_unidad_test.dart`): contra las firmas de la migración, nunca `''`, la tienda reutilizada, editar/quitar, marcar con tienda y unidad, sin señal, cuerpo viejo ya encolado, `22023`, comprado inmutable e idempotente, rol por rol, y que la tienda no llega a Finanzas ni a «Por revisar».
- **Widgets** (`app/test/modulos/alimentacion/presupuesto_tienda_unidad_test.dart`): marcar, agregar y editar con los campos; sugerencias; precios con comparación; rol por rol; **360 dp con letra 2.0 en Futurista, Glass, Bento y Sport, de día y de noche**, sin desbordes.
- `test/nucleo/cola/contrato_presupuesto_test.dart` ahora lee también la `20261175` (9 parámetros de `ali_agregar_item_simple`, los `p_quitar_*` y las columnas); `test/modulos/ajustes/desarrollador` comprueba la huella de `operaciones.g.dart`.

### 19.8 Qué no se verificó y decisiones para el dueño

- **No se verificó** contra un Supabase real ni en aparato (teléfono, tablet, laptop): solo contra el emulador, que replica la migración leyendo sus firmas y sus mensajes. La migración **no está aplicada a ninguna nube**. No se probó el teclado real con las sugerencias ni el selector con lector de pantalla.
- **Decisión 19-A (RESUELTA el 11/dic/2026: por último precio; sección 20):** «la tienda más barata» se calculaba por **promedio** de la tienda dentro del grupo comparable. Alternativa: por **último precio** (lo que costaría hoy). ¿Cuál prefieres?
- **Decisión 19-B:** las sugerencias salen de **todas** las tiendas ya usadas (hasta cinco). Si la lista crece, se puede limitar a las de los últimos 90 días.
- **Decisión 19-C:** al marcar comprado, la unidad y la tienda **planeadas** salen puestas; se pueden cambiar o quitar con un toque. Si prefieres que el ticket siempre empiece vacío, es un cambio de dos líneas.
- **Pregunta abierta de backend (no implementada):** poner la tienda en la nota del gasto de Finanzas sacaría un dato de comercio hacia el libro (D3): hoy **no**.

## 20. Trece unidades y «la más barata» por último precio, con todas las tiendas a la vista (agente alimentacion, 11/dic/2026)

> **Decisiones del dueño (11/dic/2026):** (a) la unidad pasa de diez a **trece**: se suman `manojo`, `bolsa` y `rollo`; (b) la tienda más barata de un producto se decide por el **último precio comparable** (ya no por promedio) y la pantalla muestra **todas** las tiendas con compras comparables. Servidor ya hecho y verificado: migración `20261176000000_alimentacion_unidades_manojo_bolsa_rollo.sql` (CHECK de la tabla y `ali8s_normalizar_unidad`), API 0.18.0, `operaciones.g.dart` regenerado. **Sin paquetes, permisos ni migraciones nuevas.** Datos de prueba inventados.

### 20.1 Qué reemplaza esta sección

| Dónde | Decía | Ahora |
|---|---|---|
| 19.2, 19.3 y 19.4 (conjunto de unidades) | Diez: kg, g, l, ml, pieza, paquete, caja, botella, lata, docena | **Trece:** se suman `manojo`, `bolsa`, `rollo` (en la app: «Manojo», «Bolsa», «Rollo») |
| 19.3 (comparación) | Más barata por **promedio** de la tienda (desempate: último precio) | Más barata por **último precio comparable** de cada tienda |
| 19.4 (pantalla de precios) | Una línea por tienda con «promedio … · última …» | **Un bloque por tienda**, todas, de menor a mayor último precio: último precio y fecha, y mínimo y máximo vistos |
| 19.8, decisión 19-A | Pregunta abierta (promedio o último) | Resuelta: último |

### 20.2 Unidades

- Mensaje fijo del servidor para unidad inválida (código `22023`, sin cambio): «La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.» La app lo traduce a un motivo en español que lista las trece; nunca muestra lo escrito ni el texto del servidor.
- Normalización igual a la del servidor: minúsculas y sin espacios alrededor (`' MANOJO '` es `manojo`); «manojos», «bolsas», «Rollo!» y cualquier otra variante fuera del conjunto es inválida (`UnidadCompra.deCodigo` da `null`; el servidor da `22023`).
- **Sin conversión nueva:** `manojo`, `bolsa` y `rollo` no se convierten entre sí ni a otra unidad: cada una es su propio grupo, como `pieza` o `caja` (`FamiliaUnidad.otra`, `factorABase` 1). Solo `kg`↔`g` y `l`↔`ml` siguen convirtiéndose.
- Cantidad: «1 manojo», «2.5 manojos», «1 bolsa», «3 rollos».

### 20.3 La más barata es por último precio

- Para cada tienda de un grupo comparable, su **último precio comparable** es el de su compra más reciente en ese grupo. `GrupoDePrecios.tiendas` ordena de **menor a mayor último precio** (empate: menor promedio; luego por nombre) y trae **todas** las tiendas con al menos una compra comparable de ese grupo (la misma tienda con otra mayúscula es una sola). No se muestran ni se inventan tiendas sin compras comparables; las compras sin tienda no entran (se cuentan).
- `PrecioEnTienda` expone `ultimoCentavos`, `ultimaFecha`, `minimoCentavos`, `maximoCentavos`, `promedioCentavos` y las compras. El mínimo y el máximo sirven para notar una **oferta temporal**: una tienda que hoy cuesta \$8.00 pero se vio a \$3.00 lo muestra con «Visto de \$3.00 a \$8.00».
- `tiendaMasBarata` es la de menor último precio; `null` si hay menos de dos tiendas **o si las dos de menor precio empatan** (no hay una única más barata; **criterio de esta tanda, ver 20.6**). `diferenciaEntreTiendasCentavos` es el último precio de la más cara menos el de la más barata.
- La línea del producto cerrado («Última: … por kilo en Tienda») no cambia.

### 20.4 Pantalla «Precios de lo que compras»

- Cada tienda es un bloque de tres líneas: «**Tienda** (la más barata)», «Último \$39.00 por kilo · 05/12/2026» y «Visto de \$39.00 a \$42.00 por kilo · 2 compras» (o «1 compra»). El texto baja de renglón con letra grande.
- Debajo: «Por su último precio, comprar en X cuesta \$N por kilo menos que en la tienda más cara. Revisa el mínimo y el máximo: una oferta de un día puede no repetirse.» Si las dos más baratas empatan: «Las dos tiendas más baratas costaron lo mismo la última vez: no hay una sola más barata.»
- **Accesibilidad:** cada tienda se lee como **un solo elemento** («Sol. Último \$8.00 por manojo · 08/12/2026. Visto de \$3.00 a \$8.00 por manojo · 2 compras.»); con los montos ocultos no se ve ni se lee una cifra (se lee «monto oculto»; la tienda sí, porque no es dinero). La cabecera de cada producto y los campos de tienda y unidad miden 48 dp o más.
- Sin tienda ni unidad la pantalla se ve exactamente como en la sección 18.

### 20.5 Pruebas

- Dominio (`paquetes/alimentacion_dominio/test/tienda_unidad_test.dart`): trece unidades, último contra promedio (la tienda con promedio más alto pero último más bajo gana), oferta vieja que no corona, varias tiendas ordenadas con empate, `manojo`/`bolsa`/`rollo` aparte, etiquetas y `deCodigo`.
- Cola (`cola_tienda_unidad_test.dart`): las trece valen; el conjunto del CHECK de la migración `20261176` es el del dominio; normalización de mayúsculas y espacios; «manojos», «bolsas» y «Rollo!» dan `22023`; el emulador da el mismo mensaje fijo que la migración (leída del archivo). El emulador (`servidor_presupuesto_simulado.dart`) acepta las trece y usa el mensaje nuevo.
- Widgets (`presupuesto_tienda_unidad_test.dart`): el selector ofrece las trece y guarda «Manojo»; precios con tres tiendas en orden, fechas, mínimo y máximo, y con la más barata por último precio; semántica de cada tienda; montos ocultos; **360 dp con letra 2.0 en Futurista, Glass, Bento y Sport, de día y de noche**, con un producto de tres tiendas (una de nombre larguísimo), sin desbordes y con objetivos de 48 dp.
- `test/modulos/ajustes/desarrollador` comprueba la huella de `operaciones.g.dart`.

### 20.6 Qué no se verificó y preguntas para el dueño

- **No se verificó** contra un Supabase real ni en aparato; la migración `20261176` no está aplicada a ninguna nube. No se probó el selector con lector de pantalla real.
- **Pregunta 20-A (criterio propio de esta tanda):** si dos tiendas empatan en el último precio más bajo, la app **no** corona ninguna (antes se desempataba por promedio y luego por nombre). ¿Prefieres que se marquen ambas como «las más baratas» o que se desempate?
- **Pregunta 20-B:** con «último precio», una tienda que compraste hace meses puede aparecer como la más barata aunque hoy haya cambiado. ¿Quieres un aviso cuando su última compra tenga más de, digamos, 60 días? Hoy se muestra la fecha de cada tienda para que se note.
