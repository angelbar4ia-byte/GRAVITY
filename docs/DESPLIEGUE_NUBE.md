# Aplicar la versión nueva a tu nube (migraciones 20261146 a 20261175 y la app)

> Guía para el dueño, 7/dic/2026. **Para instalar y actualizar el teléfono por Google Play (prueba interna), ver `docs/DESPLIEGUE_PLAY_STORE.md`**; las migraciones de Supabase se siguen aplicando a mano con esta guía, antes de instalar la versión que las necesite. La última migración es `20261175000000_alimentacion_lista_comercio_unidad.sql` (tienda y unidad opcionales en la lista de compras de comida; la anterior, `20261174`, fija el libro de la casa para Alimentación). **Hazla en una sola sesión, sin dejar la app vieja y la base nueva (o al revés) por horas.** Nada de esto se probó contra tu Supabase real: es lo que hay que comprobar al aplicar.

## Si ya aplicaste hasta la `20261158` (tu caso actual): el orden es el inverso

Las migraciones `20261159` a `20261175` se aplican **primero la base y después la app**, al revés de lo que dicen los pasos 1 y 2 de más abajo (esos eran para las llaves de la `20261154` y la `20261155`, que ya tienes).

- **Por qué la base primero:** según lo que leí en esas migraciones, son aditivas: columnas opcionales o con valor por omisión, tablas nuevas, restricciones que solo se amplían; no cambian llaves primarias ni borran columnas. La app que ya tienes sigue subiendo con ellas. Con la app vieja cambia lo pedido: el servidor rechaza una compra de tarjeta que supera lo disponible (error `FN001`), también rechaza una compra a meses nueva que no cabe en el límite y valida las bajas de MSI; la app vieja no sabe traducir esos errores y, si creaba una compra a meses en varios pasos, puede dejar una cuenta y una deuda huérfanas. Por eso conviene instalar la app nueva en el mismo rato.
- **Por qué no la app primero:** la app nueva crea las compras a meses con `fin_msi_crear` (`20261171`) y usa tablas y columnas de la conciliación y del presupuesto de comida. Si la instalas antes de aplicarlas, esas partes fallan hasta que lo hagas.
- **Pasos:** el 0 (respaldo) → el 2 (`db push`; el `--dry-run` debe listar **solo** `20261159` a `20261175`: si lista más o menos, detente) → el 3 (función Edge) → el 1 (compilar e instalar la app) → el 4 (prueba de humo).
- **Honestidad:** esto es mi lectura de las migraciones; no está probado contra tu Supabase real. Si el `--dry-run` o el `db push` te muestran algo distinto, detente y pégame el mensaje (sin claves).

## Por qué el orden importa

Desde la migración `20261154` y `20261155`, las tablas de gimnasio, bicicleta, música, objetivos, bloques, registros, marcas de la Biblia y revisiones tienen llave primaria `(persona_id, id)`. La app nueva sube con `on_conflict=persona_id,id`; la app vieja sube con `on_conflict=id`, que ya no tiene llave y Postgres rechaza (error 42P10). Por eso la app y la base tienen que cambiar juntas. **Lo que registres mientras tanto no se pierde:** se guarda primero en el equipo y la cola lo reenvía cuando la nube ya es compatible.

## 0. Antes de empezar (10 minutos)

1. En tu laptop, dentro del repositorio: `git fetch` y luego `git checkout claude/zen-pasteur-b0jblz` (si dice que no existe: `git checkout -b claude/zen-pasteur-b0jblz origin/claude/zen-pasteur-b0jblz`) y `git pull`. Un simple `git pull` en `main` dice «Already up to date» porque el trabajo está en esa rama.
2. **Respaldo** de tu base (por si hay que volver atrás). **`supabase db dump` necesita Docker Desktop**, que en Windows normalmente no tienes. Elige una:
   - **Recomendada, sin Docker:** instala solo las herramientas de línea de comandos de PostgreSQL (en el instalador de PostgreSQL para Windows marca *Command Line Tools* y desmarca el servidor) y ejecuta, con la cadena de conexión *Session pooler* de *Project Settings › Database* (la contraseña la escribes tú en tu terminal, **nunca en el chat**):
     ```
     pg_dump "<cadena de conexión>" --schema=public --no-owner -f respaldo-antes-1146.sql
     ```
   - **Con Docker Desktop instalado y abierto:** `supabase db dump --remote -f respaldo-antes-1146.sql` y `supabase db dump --remote --data-only -f respaldo-datos-antes-1146.sql`.
   - **Mínima, a mano:** en el panel (*Table Editor*) exporta a CSV las tablas con tus datos reales (las `fin_*` y las `hab_*`).
   **No subas esos archivos a git:** llevan tus datos. (Las migraciones solo cambian estructura y cada una corre en su transacción, pero conviene tener el respaldo antes de tocar llaves primarias.)
3. Revisa qué migraciones ya tiene tu nube y cuáles faltan:
   ```
   supabase migration list --remote
   ```
   Las pendientes esperadas son de `20261146000000` a `20261175000000` (Finanzas: fugas, dispersión, Realtime, cambiar reparto, pagos al corte, ingreso anulado; Hábitos: gimnasio, bicicleta, llaves por persona 1 y 2, solo servicios de música, modo pareja de la bici y música para varias actividades; la `20261159000000_finanzas_limite_tarjeta.sql`: tarjeta al límite en el servidor y límite disponible del estado de cuenta; y, al final, cuatro de la conciliación con el estado de cuenta: `20261160000000_finanzas_estados_cuenta_columnas.sql`, `20261161000000_finanzas_conciliacion_estado_cuenta.sql`, `20261162000000_finanzas_conciliacion_avisos.sql` `20261163000000_finanzas_msi_limite_tarjeta.sql`; y cuatro más: `20261164000000_hogar_conexion_papa.sql`, `20261165000000_finanzas_vinculos_msi.sql`, `20261166000000_finanzas_conciliacion_avisos_papa_msi.sql` y `20261167000000_finanzas_msi_dar_de_baja.sql`; las tres del presupuesto de comida simple de Alimentación: `20261168000000_alimentacion_presupuesto_simple_tablas.sql`, `20261169000000_alimentacion_presupuesto_simple_funciones.sql` y `20261170000000_alimentacion_presupuesto_simple_quitar_y_desligar.sql`: quitar el monto semanal y desligar de la lista los productos cuyo movimiento se anula en Finanzas); y, en este orden, `20261171000000_finanzas_msi_crear_atomico.sql` (crear una compra a meses en una sola transacción: sin cuenta ni deuda huérfanas si el límite de la tarjeta rechaza), `20261172000000_alimentacion_registrar_lote_simple.sql` (cerrar la compra de comida en una transacción), `20261173000000_correcciones_revision_fase8.sql` (correcciones de la revisión de calidad), `20261174000000_alimentacion_fijar_libro_casa.sql` (la pareja fija el libro de la casa) y la última, `20261175000000_alimentacion_lista_comercio_unidad.sql` (tienda y unidad opcionales en la lista de compras de comida).

## 1. Construir e instalar la app nueva (ANTES de aplicar las migraciones; si ya aplicaste hasta la `20261158`, hazlo DESPUÉS, ver arriba)

Compila e instala en el teléfono y en la laptop, pero **todavía no apliques las migraciones**:

- **Teléfono (Galaxy A52):**
  ```
  cd app
  flutter build apk --release --target-platform android-arm64 ^
    --dart-define=SUPABASE_URL=https://mbrscjdozqeucwzcncux.supabase.co ^
    --dart-define=SUPABASE_ANON_KEY=<tu clave publicable> ^
    --dart-define=GRAVITY_DISPOSITIVO=telefono
  flutter install -d R58RA28F1SV
  ```
  (En PowerShell usa el acento grave `` ` `` en lugar de `^`.) La clave publicable (anon) va en tu terminal; **no la pegues en el chat ni en el repositorio**. Es la primera vez que Gradle compila `flutter_tts`, `sherpa_onnx` y `audioplayers` y el Kotlin de las pantallas encendida y segura: **si falla, copia el mensaje del error** (no la clave) para corregirlo.
- **Laptop (Windows):** necesita `nuget.exe` en el PATH y conexión en la primera compilación (por `flutter_tts`):
  ```
  flutter build windows --release --dart-define=SUPABASE_URL=https://mbrscjdozqeucwzcncux.supabase.co --dart-define=SUPABASE_ANON_KEY=<tu clave publicable> --dart-define=GRAVITY_DISPOSITIVO=laptop
  ```
- **Antes de seguir:** abre la app nueva en el teléfono y comprueba que entra, que ves Finanzas y Hábitos y que no se cierra. Si falla aquí, no apliques nada.

## 2. Aplicar las migraciones (en los siguientes minutos; si ya aplicaste hasta la `20261158`, empiezas aquí)

```
supabase db push --dry-run     # debe listar solo 20261146 … 20261175 (si ya aplicaste hasta la 20261158: solo 20261159 … 20261175); si lista más o menos, detente
supabase db push               # sin --include-seed
```

**Antes de aplicar nada, mira la línea `Target:` o `Selected project:` y comprueba que dice `mbrscjdozqeucwzcncux`** (el proyecto que usa la app). Si la CLI te muestra una lista de proyectos, elige ese con las flechas y no el que aparece marcado por omisión. La opción `--linked` está obsoleta; usa `--remote`: `supabase db push --remote --dry-run` y luego `supabase db push --remote`. Si ya enlazaste el proyecto con `supabase link --project-ref mbrscjdozqeucwzcncux`, no vuelve a preguntar. Cada migración corre en su transacción: si una falla, esa se revierte y las anteriores quedan aplicadas; **copia el mensaje** y no sigas.

Después, en el editor SQL del panel, como dueño:

```sql
select public.fin_realtime_instalar_politica();   -- debe devolver «instalada»
```

(Si dice que Realtime no está activado, actívalo en *Database › Replication* y vuelve a ejecutar.)

## 3. Funciones Edge (solo si cambiaron)

La función del asistente cambió (filtro D3 de la bici y de la ubicación, `filtro_d3_privado.ts`); redespliégala:

```
supabase functions deploy gravity-asistente
```

`enviar-avisos` no cambió en esta tanda.

## 4. Prueba de humo (10 minutos, con las dos apps abiertas)

1. **Finanzas:** registra un gasto pequeño en el teléfono; debe verse en la laptop sin refrescar (Realtime) o al arrastrar para refrescar.
2. **Hábitos:** marca un hábito en el teléfono; abre la laptop y comprueba que está. Anota la revisión semanal de esta semana: no debe dar error de duplicado.
3. **Gimnasio:** abre *Entrenamiento*, captura un dato del inventario (por ejemplo una banda), inicia y termina una sesión corta con una serie. Mira en el panel de Supabase (*Table editor*) que existe la fila en `hab_ent_sesiones` y que **no hay ninguna columna ni fila de molestias**.
4. **Sin señal:** activa el modo avión, termina otra sesión de gimnasio, apaga el modo avión y comprueba que sube sola, una vez.
5. **Bicicleta:** abre *Bicicleta* y crea tu bicicleta; revisa que en el servidor no hay rutas, coordenadas ni contacto.
6. **Tarjeta al límite (`20261159`):** con una tarjeta de crédito que tenga límite, intenta una compra un centavo mayor que lo disponible: la app debe avisarte («Esta compra supera lo disponible de la tarjeta. Registra un abono primero.») y no registrar nada. Con una tarjeta **sin límite** capturado, la compra entra. Si desde la app llegara a subir una compra que el servidor rechaza (la compra se hizo sin señal y el abono nunca subió), debe quedar en la cola como pendiente o «Por revisar», **no perderse**: si en cambio la ves desaparecer o con un error genérico, anota qué pantalla era (la app tiene que traducir el código `FN001` del servidor).
7. **MSI contra el límite (`20261163`):** crea una compra a meses sin intereses nueva, ligada a una tarjeta con límite, por **más** de lo disponible (por ejemplo un centavo más): la app debe avisarte con el mismo mensaje de arriba y no guardar el MSI ni su cuenta. Con una compra a meses que **cabe** (o con una tarjeta sin límite), el MSI entra. Un MSI que ya traías (de una ficha importada o en curso) debe seguir entrando igual aunque la tarjeta esté llena. Si ves un error genérico al guardar un MSI, anota que fue ahí: la app tiene que traducir el código `FN001` también para MSI y mandar si el MSI es nuevo o en curso.
8. **Conciliación con el estado de cuenta (`20261160` a `20261162`):** si ya vas a probar la conciliación, con dos personas que escriben en un libro compartido, la que concilia un corte y deja un movimiento «fuera del estado» debe provocar el aviso «Revisa tu tarjeta» **en las dos**, y nunca en quien solo lee. Si no vas a probarla, estas migraciones solo agregan columnas vacías y tablas vacías: no cambian nada de lo que ya usas.
9. **Papá y la conciliación (`20261164` a `20261167`):** con Papá desconectado (es lo normal al empezar), en el panel (*Table editor*) la tabla `hogar_conexion_papa` puede estar vacía: eso significa «desconectado» y no habrá avisos de conciliación del libro de Papá en tu teléfono. **Solo tú, como dueño del hogar**, puedes ponerla en `conectado = true` (desde la app cuando plataforma sincronice el interruptor; mientras tanto, a mano en el panel). Para dar de baja un MSI que ya no existe, la app debe usar la operación nueva con un motivo; la baja deja la apertura y su contraasiento en el libro, no borra nada, y rechaza un MSI que aún tenga pagos sin anular.
10. **Presupuesto de comida simple (`20261168`, `20261169` y `20261170`):** en el panel (*Table editor*) deben existir las tablas `ali_presupuesto_semanal` y `ali_lista_simple`, **vacías**, con RLS activada (candado verde). Nada de lo que ya usas cambia. Cuando la app nueva lo ofrezca: fija un monto semanal de prueba, agrega dos productos con precio (uno desde el teléfono sin señal: debe subir una sola vez al volver la señal), marca uno comprado y comprueba que «cuánto queda» baja con **todo lo anotado** y no solo con lo comprado. Con Papá desconectado (lo normal), la cuenta de la familiar **no** ve la lista; con la cuenta de la tablet de la casa («Hogar») y con la cuidadora no debe aparecer nada del presupuesto. Quita el monto de esta semana: debe volver al monto anterior o a «sin monto», y una semana pasada no se deja quitar. Anula en Finanzas el gasto de una compra ya cerrada: sus productos deben seguir comprados pero **sin** movimiento, para cerrarla otra vez con otro. **Nada de esto va a la IA ni a las bocinas.**
11. **Compra a meses en una sola transacción (`20261171`):** nada cambia a la vista. Cuando la app nueva la use, crea una compra a meses con una tarjeta casi al límite desde dos aparatos a la vez: una debe entrar completa y la otra avisar que la tarjeta no alcanza, **sin** dejar una cuenta o deuda «MSI …» suelta en *Cuentas* o *Deudas*.
12. Si algo da error 400/42P10, anota qué pantalla era.

## Si algo sale mal

- **Falla una migración:** no sigas; guarda el mensaje. Las ya aplicadas quedan. El respaldo del paso 0 permite reconstruir.
- **La app nueva da errores al subir después de aplicar:** casi seguro es la app vieja en otro dispositivo (tablet, laptop) que aún sube con `on_conflict=id`. Actualízala.
- **No hay «deshacer» automático** de una migración. Para volver atrás habría que restaurar el respaldo en un proyecto aparte y revisar qué cambió; avísame antes de intentarlo.

## Notas de esta versión

- **Papá y Cuidados quedan desconectados** (D32): al abrir la app nueva no verás Cuidados, ni lo de Papá en Alimentación y Finanzas. Es un interruptor local en *Ajustes › Módulo de Papá y Cuidados* (apagado). No borra nada.
- **Modo pareja de la bici:** apagado hasta que tú y tu pareja lo activen (cada quien en su cuenta); nunca se comparte ruta ni ubicación.
- **Música:** nueva entrada y botones por módulo; solo se aceptan enlaces de servicios de música.
- **Tarjeta al límite en el servidor (`20261159`, D35 y D36):** la regla de «no comprar por encima de lo disponible» ahora también la hace cumplir el servidor, no solo la app. Cuenta lo disponible como límite − saldo adeudado − compras pendientes − lo que falta por pagar de los MSI activos de esa tarjeta, y deja pasar siempre abonos, apertura, anulaciones, cargos del banco (intereses, comisiones, anualidad, IVA) y lo importado de un estado de cuenta. Una tarjeta **sin límite** definido no bloquea. Si el servidor la rechaza, responde con el código `FN001` y el mensaje `limite_tarjeta_excedido` (sin cifras). **Aplícala junto con la app nueva** (la que ya sabe reintentar `FN001`); con la app vieja, una compra que el servidor rechace quedaría como error en la cola. Si tu tarjeta ya está por encima del límite por cargos del banco, no podrás comprar con ella hasta abonar.
- **Límite disponible del estado de cuenta (`20261159`):** columna nueva y opcional `limite_disponible_centavos` en los estados de cuenta (puede ser negativa). Solo es una referencia que la app muestra al lado; nunca decide un bloqueo. Los estados que ya capturaste quedan sin ese dato.
- **MSI nuevo contra el límite (`20261163`, D36):** crear una compra a meses sin intereses ligada a una tarjeta con límite también se revisa en el servidor, con el mismo disponible y las mismas excepciones que las compras (tarjeta sin límite, MSI inactivo, importado o en curso pasan). Un MSI nuevo que no cabe se rechaza con el código `FN001` (sin cifras). **Aplícala junto con la app que ya manda si el MSI es nuevo o en curso (`via` y `pagadas_al_crear`)**: con una app anterior, todo MSI que llegue sin esos datos se trata como nuevo y, si la tarjeta está cerca del límite, se rechazaría. Quien administra un libro puede marcar un MSI como importado: es una guía contra errores y dispositivos viejos, no un candado contra una persona con permiso.
- **Conciliación con el estado de cuenta (`20261160` a `20261162`, D36):** columnas nuevas y opcionales en los estados de cuenta (origen del límite disponible, rectificación, límite de crédito, pago mínimo con mensualidades, IVA, plantilla del lector de PDF), la terminación de 4 dígitos en la ficha de la tarjeta y dos tablas nuevas (vínculos y resumen por corte, **sin importes ni comercios**) para saber qué movimiento salió o no en el estado. Nada de eso cambia lo que ya usas. Los avisos «Revisa tu tarjeta» y «Revisa los cobros de tu tarjeta» (sin cifras ni nombres) llegan a **todas** las personas que escriben en ese libro, nunca a quien solo lee. Si el cron de avisos está activo en tu proyecto (`pg_cron`), se programa solo cada hora; si no, no se generan avisos de la conciliación hasta activarlo.
- **Avisos de conciliación de Papá apagados en el servidor (`20261164` y `20261166`, D32):** aunque tu app tenga el interruptor local apagado, antes el servidor no lo sabía y podía mandar avisos del libro de Papá. Ahora hay una bandera por hogar (`hogar_conexion_papa`), apagada por omisión, que solo el dueño puede encender; mientras esté apagada el servidor no genera esos avisos y cancela los pendientes (los ya enviados no se tocan). Al encenderla, vuelven en la siguiente corrida horaria. La `20261173` amplía esto: con Papá desconectado el servidor no genera **ningún** aviso de su libro, de Cuidados ni de Alimentación de Papá (vencimientos, tomas, cambios urgentes, compras y reposiciones), y no avisa a la albacea. Los datos se guardan igual; solo se calla el aviso. Lo cancelado al apagar no revive al reconectar.
- **MSI y conciliación (`20261165` a `20261167`, P-C11, P-C12, P-C13):** un MSI comprado dentro del periodo del estado de cuenta espera un corte más antes de marcarse como «fuera»; un MSI con otro saldo restante solo aparece en «Revisar», sin aviso al teléfono; y dar de baja un MSI se hace con contraasiento y motivo, solo por quien administra ese libro. La app nueva ya usa estas operaciones (diálogo «Dar de baja el MSI» y aviso de cola).
- **Tienda y unidad en la lista de compras de comida (`20261175`, decisión del dueño del 11/dic/2026):** dos columnas opcionales nuevas en `ali_lista_simple`, `comercio` (la tienda, de 1 a 60 caracteres) y `unidad` (kg, g, l, ml, pieza, paquete, caja, botella, lata o docena), y tres funciones que crecen con parámetros opcionales al final (`ali_agregar_item_simple`, `ali_editar_item_simple`, `ali_marcar_item_simple`; la firma anterior de cada una se quita). **Orden: la base primero y después la app**: la app vieja sigue funcionando con la base nueva (no manda los campos nuevos y todo queda como antes; lo ya guardado queda sin tienda ni unidad); la app nueva que los manda no funciona contra la base vieja (la función no los conoce). Quién ve y quién escribe no cambia; la tienda y la unidad no van a Finanzas, a avisos, a la IA ni a las bocinas. No se probó contra tu Supabase real.
- **Presupuesto de comida simple (`20261168` a `20261170`, D35 y D36):** dos tablas nuevas y vacías (`ali_presupuesto_semanal`: el monto semanal del hogar o de una persona; `ali_lista_simple`: la lista de compras con precios) y diez operaciones de servidor (la décima, `ali_quitar_monto_semanal`, quita el monto de hoy o de una semana futura; no de una pasada). Nadie escribe directo en las tablas: todo pasa por las operaciones, que revisan tu rol. **Quién ve qué:** tú y tu pareja, todo; la cuenta maestra lee sin escribir; el familiar (solo cuando Papá se reconecte) ve la lista con precios y un indicador «Cabe / Ya casi / Se pasó», **nunca el monto**; la cuidadora y la tablet de la casa, nada. La lista resta **todo lo anotado** del monto, y el menú por ingrediente también (se cuenta una sola vez). El servidor **no registra el gasto en Finanzas**: la app lo ofrecerá al cerrar la compra, con tu confirmación, y el servidor solo valida y liga ese movimiento con los productos. No hay datos que borrar ni migrar. **Si anulas en Finanzas el movimiento de una compra, sus productos se sueltan solos** (siguen comprados, sin movimiento) y se pueden cerrar con otro; el movimiento y su anulación se conservan. La app nueva ya usa estas operaciones (presupuesto semanal, lista y cierre de compra).
- **Requisitos nuevos para compilar la app:** el lector de estados de cuenta en PDF usa `pdfrx_engine`, que al compilar descarga PDFium desde GitHub (con huella verificada) y compila una biblioteca de C. La primera vez, o después de `flutter clean`, hace falta red a GitHub y herramientas de C (Visual Studio con C++ en Windows; el NDK en Android). En Windows hay que activar el Modo de desarrollador. El APK crece por PDFium: aún no se ha medido cuánto.
- **Correcciones de la revisión de calidad (`20261173`):** (1) una compra marcada como importada de un PDF ya no se salta el límite de la tarjeta si no existe el estado de cuenta `via='pdf'` de esa tarjeta y ese corte; la app actual guarda ese estado antes que los movimientos, así que su flujo no cambia. (2) Una compra a meses ya no puede cambiar `via`, `pagadas_al_crear` ni `monto_total_centavos` después de creada, y ligarla a otra tarjeta o reactivarla se revisa como nueva. (3) `hab_borrar_mis_datos` con alcance vacío da error «alcance no válido» en lugar de no hacer nada. **Límite conocido:** el servidor no distingue un estado `pdf` fabricado de uno leído de un PDF real; cerrarlo exige una función de importación reservada, que queda como trabajo futuro. No toca filas históricas.
- **Cierre de compra de comida en una sola transacción (`20261172`):** función nueva `ali_registrar_lote_simple`. Registra el gasto de Alimentación en el libro de la casa y liga los productos comprados **juntos**: si un precio cambió, un producto ya estaba ligado o el límite de la tarjeta no alcanza, no queda nada a medias. Es idempotente y la app manda siempre el total que confirmaste. Solo agrega una función; no cambia tablas ni datos existentes.
- **Compra a meses en una sola transacción (`20261171`):** una operación nueva de servidor (`fin_msi_crear`) crea la cuenta, la deuda, la ficha y la apertura de una compra a meses **juntas**: si el límite de la tarjeta la rechaza, no queda nada a medias. Usa tus mismos permisos (quien administra el libro) y no cambia lo que ya existe. La app nueva ya la usa al crear una compra a meses.
