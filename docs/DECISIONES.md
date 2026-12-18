# Decisiones de arquitectura (SEGUNDO CEREBRO)

Registro de las decisiones que cambian cómo se conectan las piezas del sistema. Cada una dice **qué** se decidió, **por qué** y **qué cambia**.

Estados: **confirmada** (aprobada por el dueño del proyecto), **propuesta** (falta su visto bueno), **pendiente** (falta decidir).

Cuando las decisiones confirmadas cambian el contrato, se reescribe `CONTRATO_CONEXION_APPS.md` (siguiente versión: 3.0). Mientras tanto, **este archivo manda sobre el contrato v2.0** donde se contradigan.

**Fuente única:** `GRAVITY/docs/DECISIONES.md` (D10).

| # | Decisión | Estado |
|---|---|---|
| D1 | Una sola app modular | Confirmada |
| D2 | Cuidados entra como módulo | Confirmada |
| D3 | GRAVITY sí usa dinero, por rol y sin IA en la nube | Confirmada (cuidados: propuesta) |
| D4 | Laptop Windows con el sistema completo; teléfono con lo mínimo | Confirmada |
| D5 | Roles y personas | Confirmada (actualizada 21/oct; detalles pendientes) |
| D6 | Bocinas Xiaomi como medio de voz de GRAVITY | Propuesta |
| D7 | Servidor: Supabase (plan gratis); Firebase solo para avisos y reparto de la app | Confirmada |
| D8 | Reglas para controlar la laptop | Propuesta |
| D9 | Puente de casa (Home Assistant), empezando en la laptop | Confirmada (equipo dedicado: pendiente) |
| D10 | Todo el código y los documentos en el repositorio GRAVITY | Confirmada y aplicada |
| D11 | Prioridad Finanzas → Hábitos; funcional primero, pulido después | Confirmada |
| D12 | Laptop con pantalla principal de GRAVITY tipo JARVIS; teléfono como app normal | Confirmada |
| D13 | Datos sensibles de Hábitos: cifrados en la nube o solo en el teléfono, a elegir | Confirmada |
| D14 | Tablets: personal (dueño y pareja) y pública de la casa | Confirmada (actualizada 21/oct; identidad al registrar: propuesta) |
| D15 | Pulsera smart band (reloj Wear OS a futuro) | Confirmada (detalles propuestos) |
| D16 | APIs documentadas con OpenAPI y Swagger UI | Confirmada (detalles propuestos) |
| D17 | Reglas técnicas del servidor (Fase 0) | Propuesta |
| D18 | Decisiones de la revisión de la Fase 0 | Confirmada (21/oct; coadministrador y Cuidados hasta la Fase 5) |
| D21 | Datos sensibles de Hábitos: llaves, frase de recuperación y modos | Confirmada (1/nov/2026; tablet personal como el teléfono) |
| D20 | Infraestructura de avisos genérica (FCM discreto, bandeja, preferencias) | Confirmada (31/oct/2026) |
| D19 | Finanzas por persona, cuentas compartidas, albaceas y cuenta maestra | Confirmada (21/oct; ampliada 23/oct; detalles propuestos) |
| D29 | Inglés: escalera, hora diaria, audio, ubicación, criterio de aprobar, aprobación por muestras, orden, ramas y corrección con IA | Confirmada (15 y 16/nov/2026); el borrado de dos ramas quedó sin ejecutar; **el curso no arranca hasta que la fase 6 esté integrada** |
| D30 | Finanzas: fugas silenciosas (hormiga, fantasma, vampiro, zombi) y deuda buena o mala | Parcial (18/nov/2026): confirmados comercio, revisión de uso, crédito automotriz, tarjeta con intereses y solo avisar; el resto, propuesta |

---

## D1. Una sola app modular — confirmada (20/oct/2026)

**Decisión.** SEGUNDO CEREBRO es **una sola app** con módulos:

| Módulo | Origen del diseño |
|---|---|
| Presupuesto y Alimentación | `FINANZAS/` (diseño v23) |
| Hábitos y Objetivos | `HABITOS/` (diseño v1.18) |
| Cuidados | App de cuidados existente (fase 3, rediseñable) — ver D2 |
| **GRAVITY** | `GRAVITY/` — capa central que une a los módulos (por diseñar) |

**Por qué.** Un asistente útil necesita ver el contexto, actuar y tener una sola memoria. Con apps separadas en Android, cada lectura o acción de GRAVITY sobre otra app requiere un puente nativo (Kotlin) en esa app; con el contrato v2.0, GRAVITY solo podía abrir pantallas por enlace.

**Reglas.**
- Cada módulo es dueño de sus datos: **un solo escritor por tipo de dato** (se mantiene la sección 1 del contrato v2.0).
- **GRAVITY no lee bases de datos.** Usa solo una lista cerrada de funciones ("herramientas") que cada módulo publica, p. ej. `habitos.resumen_hoy`, `presupuesto.agregar_a_lista`. Lo que no está en la lista no existe para GRAVITY. Toda escritura pide confirmación.
- Los módulos se activan por partes; la app funciona con cualquier combinación de módulos activos.
- **Familiares y cuidadores:** todos instalan la misma app y cada quien ve solo los módulos de su rol (D5); los permisos los aplica el servidor. Si hiciera falta, del mismo código se puede generar una versión aparte (p. ej. solo Hábitos).

**Qué cambia del contrato v2.0.**
- Las vías A (archivos JSON) y B (enlaces) **ya no se usan entre módulos del mismo usuario**: los datos se comparten dentro de la app. Se conservan para compartir con otras personas mientras no se decida otra cosa.
- La sección 9 (GRAVITY solo por enlaces) se reescribe con las herramientas de arriba.
- Los diseños de FINANZAS y HÁBITOS se conservan como especificación de su módulo.

---

## D2. Cuidados entra como módulo — confirmada (20/oct/2026)

**Decisión.** La app de cuidados deja de ser externa y se integra como módulo.

**Se mantiene del contrato v2.0.**
- Los datos clínicos de la persona bajo cuidado (diagnóstico, medicamentos, citas, comportamiento) **nunca van a la IA en la nube** y no se mezclan con Hábitos.
- Gastos de cuidado y necesidades de alimentación entran a Presupuesto **con confirmación** (sección 6).
- Acceso por rol y con consentimiento de quien representa a la persona; todo cambio queda en bitácora.

**Sincronización — propuesta.** Hay varios cuidadores en distintos teléfonos (D5), así que los datos de Cuidados **se sincronizan en la nube** (mismo servidor, D7), con reglas por rol. Siguen sin ir nunca a la IA en la nube.

---

## D3. GRAVITY y el dinero — confirmada (20/oct/2026)

**Decisión.** GRAVITY **sí** puede usar datos de dinero, **con restricción por rol** (D5) y **sin enviarlos nunca al modelo de IA en la nube**.

- El modelo en la nube solo entiende la pregunta y elige la herramienta. La herramienta de Presupuesto entrega su respuesta **directo a la pantalla o a la voz**, sin pasar por el modelo: el modelo nunca ve cifras, cuentas, precios ni comercios.
- Análisis con IA de los datos de dinero (p. ej. *"¿en qué puedo ahorrar?"*): solo con un modelo de IA **local en la laptop** (opción futura), nunca en la nube.
- **Nunca por bocinas** (D6).

**Cuidados — propuesta.** Misma regla que el dinero (solo dentro del dispositivo, solo roles autorizados). En bocinas, solo recordatorios **genéricos**, sin nombre del medicamento ni de la persona (p. ej. *"Hora del medicamento de las 8:00"*).

---

## D4. Laptop completa, teléfono mínimo — confirmada (20/oct/2026)

**Decisión.** La **laptop (Windows)** tiene el **sistema completo**: toda la planeación, la configuración y GRAVITY completo, que además **controla la computadora** (D8). El **teléfono** tiene **lo mínimo** para registrar y consultar el día. Mismo código Flutter: Windows recibe la versión completa y Android la reducida.

**Los datos viven en la nube (D7), no en la laptop.** La cuidadora y la familia los necesitan con la laptop apagada o fuera de casa, y la laptop se puede perder o descomponer. La laptop guarda **cada día una copia completa** de todo.

| Quién | En el teléfono (lo mínimo) | En la laptop |
|---|---|---|
| **Dueño** | Registrar gasto, marcar comidas y hábitos, plan del día, lista de compras, peso, sueño y ejercicio (Health Connect), recordatorios, GRAVITY por voz | **Todo lo demás:** presupuesto, estados de cuenta, menús y recetas, objetivos, reportes, configuración de Cuidados (medicamentos, citas, turnos), roles, GRAVITY completo, bocinas, copias de seguridad |
| **Pareja** | Lo suyo, más un resumen del presupuesto (solo lectura) | Solo si tiene su propia computadora |
| **Cuidadora y hermana** | **Todo su trabajo:** horario de medicamentos y marcar los que ya dieron, comidas de papá, bitácora, entrega de turno, gastos de cuidado | No la usan |
| **Familiares** | Sus hábitos y su plan del día | No la usan |

**Cambios urgentes desde el teléfono (Dueño).** Lo demás espera a la laptop.
- Suspender o agregar un medicamento, con nota para la cuidadora de turno (le llega un aviso al instante).
- Agregar algo a la lista de compras.
- Mover un recordatorio.

**Qué cambia en los diseños.** FINANZAS (v23) y HÁBITOS (v1.18) se pensaron como apps completas de teléfono: al actualizar sus .md se separa qué va en el teléfono y qué en la laptop.

---

## D5. Roles y personas — confirmada (20/oct/2026)

| Persona | Rol | Módulos | Dinero en GRAVITY | Cuidados |
|---|---|---|---|---|
| Usuario | **Dueño** | Todos | Sus finanzas, las compartidas y las de papá como albacea (D19) | Completo |
| Pareja | **Co-administrador** | Alimentación, su Hábitos, sus finanzas y las cuentas compartidas | Sus finanzas y las compartidas (D19) | Según consentimiento (Fase 5) |
| Otros familiares | **Familiar** | Su Hábitos y su parte de Alimentación | No | No |
| Papá (Alzheimer) | **Persona bajo cuidado** | No usa la app; sus datos viven en Cuidados | — | Titular de los datos |
| Cuidadora principal (por turnos; puede haber más) | **Cuidador** | Cuidados; GRAVITY solo para sus solicitudes y recordatorios; dispositivos de la casa | Solo los gastos de cuidado que registra | Su parte |
| Hermana (martes, después del turno de la cuidadora) | **Cuidador** (familiar) | Cuidados | Los gastos de cuidado que registra | Su parte |
| Esposo e hijos de la hermana | Sin cuenta | — | — | — |
| Cualquiera en casa (bocinas, D6) | **Casa** | Recetas, lista de compras, recordatorios generales | No | Solo recordatorios genéricos |

**Reglas.**
- Cada persona tiene **su propia cuenta**. Los roles se validan **en el servidor** (reglas de la base de datos), no solo en la pantalla.
- **Cuidadores:** los invita el Dueño y se pueden agregar más. Al darlos de baja pierden el acceso de inmediato; lo que registraron queda en la bitácora con su nombre.
- **Turnos:** Cuidados lleva el calendario de turnos. Los recordatorios de cuidados (medicamentos, comidas) llegan al teléfono de **quien está de turno**, y al cambiar de turno hay una **entrega de turno** (notas para quien sigue).
- **Comidas de papá:** el cuidador de turno ve el plan de comidas de papá (solo el de él, sin costos) y registra si comió, comió poco o rechazó; eso regresa a Alimentación (contrato v2.0, sección 6).
- La cuidadora **no ve nada de la familia** fuera de Cuidados (dinero, hábitos, menús de otros).
- Papá no tiene cuenta; los consentimientos sobre sus datos los da quien lo representa.
- La voz **no identifica de forma segura** a una persona: las bocinas siempre tienen el rol **Casa**.
- **Cada quien ve lo suyo** (21/oct/2026): el historial de GRAVITY y las finanzas personales son de cada persona, también para el dueño. Solo la **cuenta maestra** (D19) ve todo.
- **Cuidadora y GRAVITY** (21/oct/2026): GRAVITY le recuerda sus actividades y le hace solicitudes; ella las **confirma** (hecho, no se pudo, con nota). También usa los **dispositivos de la casa** (Fase 6). No conversa libremente con GRAVITY ni ve nada de la familia.

**Respondido por el dueño (7/nov/2026)** — detalles en `docs/specs/fase-5-cuidados.md`.
- **Hermana:** ve el **registro mensual del costo del cuidado** y los **gastos de la casa**, excepto los que corresponden a la pareja y al dueño. El **albacea** autoriza los datos que ella ve.
- **Consentimientos:** Papá, la pareja y el dueño. El albacea firma también por Papá.
- **Papá y las bocinas:** Papá vive en la casa de las bocinas; los recordatorios en voz alta son genéricos (D6).
- **Dueño:** cubre los domingos todo el día y la tarde de sábados y lunes. **Pareja:** ve turnos y resumen de Papá sin bitácora clínica hasta su consentimiento.
- **Voz de la hermana:** sin PIN; si la voz no da seguridad, la app pide de nuevo su identidad.

**Confirmado (7/nov/2026).** La voz **no** identifica de forma segura: la frase activa el modo y la app pide de nuevo la identidad (regla de arriba).

---

## D6. Bocinas Xiaomi como medio de voz de GRAVITY — propuesta

**Equipos.** Dos **Xiaomi Smart Speaker (IR Control)**, modelo L05G: traen **Google Assistant** y **Chromecast integrado** ([Xiaomi](https://www.mi.com/global/product/xiaomi-smart-speaker-ir-control/)). No está confirmado si recibirán Gemini para Home.

**Límite de Google.** Google no deja que otras apps reciban lo que se le dice libremente a sus bocinas: las acciones conversacionales de terceros se cerraron en 2023 y lo nuevo ([Gemini built in](https://9to5google.com/2026/05/21/gemini-built-in-will-bring-google-home-ai-to-more-third-party-speakers-this-year/)) es para fabricantes. Por estas bocinas GRAVITY **no tiene conversación libre**; se usa así:

| Dirección | Cómo | Ejemplos |
|---|---|---|
| **Pedirle a GRAVITY** | **Frases fijas**: rutina de Google Home con comando de voz propio → activa una escena virtual del puente de casa (D9) → GRAVITY ejecuta la herramienta | *"Hey Google, siguiente paso"*, *"paso anterior"*, *"repite el paso"*, *"qué cocino hoy"*, *"lee la lista de compras"*, *"qué toca hoy"* |
| **GRAVITY habla** | GRAVITY genera la voz y el puente de casa la envía a la bocina por Chromecast | Recordatorios, receta paso a paso, recomendaciones, respuesta a las frases fijas |
| **Control infrarrojo** (tele, aire) | Ya funciona con Xiaomi Home + Google Home | Que GRAVITY lo use: a verificar |

**Reglas.**
- Las frases fijas **no llevan datos libres**: *"agrega leche a la lista"* no se puede por la bocina; eso va por teléfono o laptop.
- Rol **Casa** (D5): **nada de dinero ni datos clínicos**; recordatorios de cuidados solo genéricos (D3). Lo que se dice a la bocina pasa por Google.
- Cada frase se asigna a una bocina concreta (p. ej. las de recetas a la de la cocina) para que GRAVITY responda donde la escucharon.
- Conversación libre por voz en casa: teléfono, laptop o, a futuro, un micrófono propio de GRAVITY (satélite de voz conectado al puente de casa).

**Otras vías.** Bocina Bluetooth conectada al teléfono o la laptop: disponible siempre. Alexa: solo si algún día se compra un Echo (skill propia con [API de recordatorios](https://developer.amazon.com/en-US/docs/alexa/smapi/alexa-reminders-overview.html)).

---

## D7. Servidor: Supabase (plan gratis) — confirmada (20/oct/2026)

*Historial: el mismo día se confirmó Firebase Blaze y luego se reemplazó por Supabase, al fijar como condiciones el costo cero y la laptop como centro del sistema (D4).*

**Decisión.** **Supabase en su plan gratis** es el servidor: base de datos compartida, cuentas, roles, archivos pequeños y una función de servidor que guarda la clave de la IA.

**Por qué.**
- **Funciona nativo en Windows** ([supabase_flutter](https://pub.dev/packages/supabase_flutter)). El SDK de Firebase para Windows es *"for development only"* ([FlutterFire](https://github.com/firebase/flutterfire)), y **Blaze no cambia eso**.
- **Costo cero sin tarjeta:** al llegar a un límite se restringe, no cobra.
- **Base de datos relacional (Postgres):** mejor para cuentas y reportes de dinero.
- Incluye funciones de servidor y 1 GB de archivos. Firebase gratis (Spark) no tiene funciones de servidor y, desde febrero de 2026, tampoco archivos ([FAQ de Firebase](https://firebase.google.com/docs/storage/faqs-storage-changes-announced-sept-2024?hl=es)).

**Arquitectura.**
- **Teléfono:** guarda los registros en el propio teléfono y los envía cuando hay señal; guarda una copia del plan del día.
- **Laptop:** app de Windows conectada directo a la base de datos.
- **Roles (D5):** reglas por registro de la base de datos (RLS), aplicadas en el servidor.
- **Herramientas de GRAVITY:** corren en el dispositivo con los permisos de quien la usa; las reglas por registro garantizan el rol. La regla de D3 (el dinero no pasa por la IA en la nube) se aplica en las herramientas. La función de servidor solo guarda la clave de la IA y envía avisos.
- **Recordatorios programados** (medicamentos, hábitos): notificaciones del propio teléfono, programadas a partir de los horarios y turnos sincronizados; funcionan sin internet.

**Límites del plan gratis y cómo se cubren** ([resumen de límites 2026](https://uibakery.io/blog/supabase-pricing)).

| Límite | Cómo se cubre |
|---|---|
| 500 MB de base de datos | Alcanza para años de registros de texto |
| 1 GB de archivos | Fotos comprimidas; las viejas se mueven a la laptop |
| Se pausa tras 7 días sin uso | Con uso diario no ocurre; si ocurre, los datos se conservan y se reactiva a mano |
| Sin copias de seguridad automáticas | La laptop hace una copia completa diaria, y otra cifrada fuera de la laptop (p. ej. disco externo) |
| Sin modo sin conexión incluido | El teléfono solo registra: cola local de registros. Si hiciera falta más: [PowerSync](https://docs.powersync.com/integration-guides/supabase-+-powersync) |

**Configuración.**
- **Un solo proyecto** para todo el sistema (reemplaza la vía D del contrato v2.0). Región: la de EE. UU. más cercana a México; se elige al crear y no se cambia sin migrar.
- La clave de la IA vive en los **secretos de la función de servidor**, nunca en las apps.
- **Desarrollo con Supabase local** en la laptop; los datos reales de la familia solo en el proyecto real.

**Papel de Firebase — confirmado.** No es la base de datos, pero se usa para lo que da **gratis sin Blaze**:
- **Avisos al instante (Firebase Cloud Messaging):** p. ej. a la cuidadora de turno cuando cambia un medicamento (cambios urgentes, D4), o al Dueño si un medicamento no se marcó a tiempo. Los envía la función de servidor de Supabase.
- **Reporte de fallas (Crashlytics)** en los teléfonos.
- **Reparto de la app (App Distribution)** a los teléfonos de la familia y las cuidadoras, sin publicarla en Google Play.

**Plan B: Firebase Blaze.** No se construye en paralelo (sería doble trabajo en datos, reglas y funciones). El acceso a datos de cada módulo va en una **capa separada** para que un cambio sea posible, aunque no automático (hay que migrar datos, reglas y funciones). Se considera solo si los límites del plan gratis no alcanzan o las pausas causan problemas. El costo no sería el motivo: con este uso (unas 6 personas, cientos de registros al día) Firestore quedaría muy por debajo de su cuota gratis diaria (50,000 lecturas y 20,000 escrituras), así que Blaze probablemente también costaría $0.

---

## D8. Control de la laptop — propuesta

- **Lista cerrada de acciones** (p. ej. abrir programas y archivos, buscar archivos, leer y redactar correos, abrir pantallas de los módulos). Lo que no está en la lista no se puede hacer.
- **Confirmación** antes de enviar, borrar, mover, instalar o pagar. GRAVITY **nunca** opera banca en línea ni compras.
- Lo que GRAVITY **lee** (correos, páginas web, archivos) es información, **nunca órdenes**: si un correo dice "borra tal carpeta", no se ejecuta.
- Bitácora de todas las acciones.

**Pendiente.** La lista concreta de acciones: qué programas, qué correo (Gmail u Outlook), calendario, etc.

---

## D9. Puente de casa — confirmada (20/oct/2026; fase 1 en la laptop)

**Por qué.** Chromecast solo funciona **dentro de la red de la casa**: el servidor en la nube no puede hablarle directo a las bocinas, y la laptop no está siempre encendida.

**Propuesta.** Un equipo pequeño **siempre encendido** en la red de casa con **Home Assistant**:
- Expone las frases fijas de GRAVITY a Google Home y envía la voz de GRAVITY a las bocinas (D6).
- Ejecuta las herramientas de GRAVITY con una **cuenta propia de rol Casa** (D5), así que nunca alcanza dinero ni datos clínicos.
- A futuro: satélites de voz, luces, control infrarrojo y otros aparatos de la casa.
- Conexión con Google: suscripción de Home Assistant Cloud (lo más simple) o configuración manual con un túnel seguro (gratis, más trabajo). **Nunca se abren puertos del router.**

**Fase 1 (elegida): la laptop como puente.** Home Assistant en una máquina virtual de Windows.
- Las bocinas solo responden con la laptop **encendida, sin suspender y en el Wi-Fi de casa**.
- La máquina virtual usa red en **modo puente** (bridge) para que encuentre las bocinas en la red de casa.
- Todo lo de esta fase se configura de modo que pase tal cual al equipo dedicado.

**Fase 2:** equipo dedicado siempre encendido.

**Pendiente.** Qué equipo usar en la fase 2 (Raspberry Pi, Home Assistant Green o mini PC) y qué conexión con Google (Home Assistant Cloud o túnel seguro).

---

## D10. Todo el código y los documentos en el repositorio GRAVITY — confirmada y aplicada (20/oct/2026)

*Aplicada al dar la orden de inicio: el dueño había propuesto GRAVITY como lugar del código. Desde ahora `GRAVITY/docs/` es la fuente única de decisiones, roadmap y diseño; las copias de SEGUNDO-CEREBRO quedan como historial.*

**Decisión propuesta.** El repositorio **GRAVITY** se vuelve el repositorio único de la app: código **y** documentos. Encaja con la idea de GRAVITY como "la app general", y el repositorio está prácticamente vacío (README, CLAUDE.md y una copia del contrato). El README de FINANZAS ya preveía juntar los repositorios.

**Condición.** Todo lo necesario para construir vive **en el mismo repositorio que el código**; si no, cada sesión de Claude Code tendría que manejar cuatro repositorios y los punteros de submódulos.

```
GRAVITY/
  app/          Flutter: Windows (completa) y Android (mínima)
  modulos/      presupuesto, alimentacion, habitos, cuidados, asistente
  supabase/     tablas, reglas por rol, funciones de servidor
  casa/         configuración de Home Assistant (D9)
  data/         datos semilla (data/personal/ ignorada por git)
  docs/
    DECISIONES.md
    CONTRATO (v3.0: reglas internas entre módulos)
    modulos/    diseño de cada módulo (desde FINANZAS y HABITOS; Cuidados y GRAVITY nuevos)
```

- Un `CLAUDE.md` general y uno por módulo; una sesión puede trabajar en un solo módulo sin perder el contexto común.
- **FINANZAS y HABITOS:** sus diseños se copian a `GRAVITY/docs/modulos/` y los repositorios quedan como historial (archivados, solo lectura). No se borra nada.
- **SEGUNDO-CEREBRO:** deja de ser la fuente; queda con un README que apunta a GRAVITY, o se archiva.

**Nombre:** la app se llama **GRAVITY**; "Segundo Cerebro" es el nombre del proyecto.

---

## D11. Prioridad y forma de construir — confirmada (20/oct/2026)

- **Orden:** Finanzas (MVP 1 y 2) → Hábitos (MVP) → Pulido 1 → Cuidados → GRAVITY asistente → Alimentación → ampliaciones. Confirmado el 20/oct/2026.
- **Inicio:** la construcción empieza cuando el dueño del proyecto dé la orden.
- **Funcional primero, pulido después:** cada módulo se construye primero funcional y luego se pule con el diseño UX/UI y lo aprendido al usarlo.
- Detalle por fases en `ROADMAP.md`.

---

## D12. Pantallas: GRAVITY tipo JARVIS en la laptop, app normal en el teléfono — confirmada (20/oct/2026)

- **Laptop:** la pantalla principal es GRAVITY tipo JARVIS. Desde ahí se abren los módulos.
- **Teléfono:** app normal, sin pantalla tipo JARVIS; GRAVITY es una función más (botón de micrófono).
- **Diseño UX/UI común:** se define en paralelo en `DISENO_UX_UI.md`.
- **Estilo configurable** (20/oct/2026): varios estilos (futurista, minimalista, claro, arquitectónico, glass, swagger), claro/oscuro automático por hora y personalidad por módulo y submódulo, sin perder una base común. **Voces configurables** por persona. Detalle en `DISENO_UX_UI.md`.
- **Estilo por defecto: Futurista** (20/oct/2026), con versión de día y de noche. La vista en planta de la tablet se descartó. **Núcleo:** anillos que giran; más opciones después.

---

## D13. Datos sensibles de Hábitos: dos modos — confirmada (20/oct/2026)

**Decisión.** El diario de oración y los hábitos sensibles (p. ej. cigarrillo) se pueden guardar de **dos formas**, a elegir en Ajustes por tipo de dato:

| Modo | Cómo funciona | Se ve en la laptop |
|---|---|---|
| **Cifrado en la nube** | Se cifra en el teléfono antes de subirlo a Supabase; la llave solo la tiene el usuario. Ni el servidor ni otros roles pueden leerlo | Sí |
| **Solo en el teléfono** | No sale del dispositivo; entra en la copia de seguridad local del teléfono | No |

- Ninguno de los dos modos se envía a la IA (D3 y diseño de HÁBITOS, sección 10).
- El valor por defecto se fija en la especificación de la Fase 3.
- Si se pierde la llave del modo cifrado, esos datos no se pueden recuperar: la especificación debe incluir cómo respaldar la llave.

---

## D14. Tablets: personal y pública de la casa — confirmada (20/oct/2026; actualizada 21/oct; detalles propuestos)

**Decisión.** Además de la laptop y los teléfonos, hay una **tablet Android portátil**, compartida en la casa, que **se lleva a donde se use**. Es la misma app, con diseño para tablet.

**Propuesto**
- **Modo Casa** en reposo: usa la cuenta de rol **Casa** (D5), sin dinero ni datos clínicos. Muestra GRAVITY, lo de hoy en la casa, la cocina, el turno de cuidados con recordatorios genéricos y los avisos.
- **Contextos** según dónde se use (confirmado, ampliables): para empezar General, Cocina, Gimnasio y Cuidados; se pueden agregar más. Cambian los gadgets, el tamaño de letra y la personalidad.
- **Orientación:** horizontal y vertical (confirmado).
- **Cambio de usuario:** cada persona entra con PIN o huella y ve sus pantallas según su rol; tras 2 minutos sin uso (editable) regresa al modo Casa. La cuidadora y la hermana pueden trabajar su turno desde ahí.
- **Micrófono propio de GRAVITY en casa:** botón "Mantén para hablar" y la palabra *"Gravity"* solo mientras carga, para cuidar la batería. Permite la conversación libre que las bocinas Xiaomi no permiten (D6).
- **Vista en planta:** descartada (20/oct/2026).

**Dos tipos de tablet (21/oct/2026).** Se elige al registrar el dispositivo en Ajustes › Dispositivos:

| Tipo | En reposo | Quién entra | Qué ve |
|---|---|---|---|
| **Personal** (del dueño y la pareja) | Pantalla de bloqueo con los perfiles permitidos; **no** tiene modo Casa | Solo las personas permitidas, con su **PIN** | Sus pantallas según su rol, dinero incluido; tras 2 min sin uso vuelve al bloqueo |
| **Pública de la casa** | Modo Casa (cuenta de rol Casa), sin dinero ni datos clínicos | Cualquiera ve lo de la casa; para **registrar** pide identidad | Lo de la casa; con PIN, las pantallas de la persona; tras 2 min vuelve al modo Casa |

**Identidad para registrar en la tablet pública — propuesta del arquitecto.**
- **Leer** lo de la casa (recetas, menú, lista de compras, recordatorios genéricos): sin identidad.
- **Registrar algo de la casa** (tachar la lista de compras, marcar un recordatorio genérico como hecho, agregar a la lista): **eliges tu nombre** sin PIN; queda en la bitácora como *"Ana, desde la tablet de la casa"*.
- **Registrar algo personal** (un gasto, un hábito, algo de Cuidados o de papá): **nombre + PIN**; la sesión dura solo esa acción o 2 minutos.
- Nunca se muestran saldos ni datos clínicos en el modo Casa; para verlos, la persona entra con su PIN.
- Solo **PIN** en las dos tablets (la huella queda para el teléfono personal).

**Respuestas del dueño (23/oct/2026).**
- La cuenta del equipo de las tablets es la cuenta de rol Casa y su **nombre visible es "Hogar"** (el rol sigue llamándose `casa` en el código).
- **Bandeja de salida:** un gasto registrado en la tablet pública, con nombre y PIN, y sin señal, **queda en la bandeja de salida y se sube solo cuando hay señal**, sin pedir el PIN otra vez. *(Propuesta técnica: la bandeja guarda el permiso de esa persona cifrado con la llave del dispositivo solo mientras haya algo por subir, lo borra al terminar y caduca a los 7 días; calidad lo revisa.)* *(23/oct/2026, 2.ª ronda: el dueño acepta probarla; si la revisión de calidad ve un riesgo que no se pueda aceptar, se pasa a un permiso de subida acotado que dé backend.)*

**Pendiente.** Qué contextos se agregan; confirmar la propuesta de identidad.

---

## D15. Smartwatch — confirmada (20/oct/2026; detalles propuestos)

**Decisión.** El sistema contempla un dispositivo de muñeca para pantallas de un vistazo. **Hoy es una pulsera smart band**, probablemente de la serie 4 (falta confirmar marca y modelo).

**Propuesto, en dos niveles**
1. **Notificaciones con acciones** (*Hecho*, *Posponer*, *Ya se dio*): salen de las notificaciones del teléfono, funcionan con casi cualquier reloj enlazado y casi no cuestan desarrollo. Disponibles desde que existan las alertas (Fases 2 y 3).
2. **App propia del reloj** (anillos del día, bici en vivo, SOS antojo, medicamento de la cuidadora, serie y descanso): solo si el reloj es **Wear OS**; va en las ampliaciones.

**Reglas.** Sin montos de dinero en el reloj (solo el semáforo); una pregunta y como máximo dos botones por pantalla; los datos del reloj (pasos, ritmo cardiaco, sueño) entran por Health Connect cuando el reloj los comparte.

**Con la pulsera actual:** solo el nivel 1, con texto y vibración (probablemente sin botones). El nivel 2 queda para cuando haya un reloj Wear OS.

**Pendiente.** Marca y modelo exactos de la pulsera; si la cuidadora usa pulsera o reloj.

---

## D16. APIs documentadas con OpenAPI y Swagger UI — confirmada (20/oct/2026; detalles propuestos)

**Decisión.** "Swagger" entra de dos formas: como **estilo** (F, con actitud; `DISENO_UX_UI.md`, sección 4) y como **herramienta**: las APIs del sistema se describen en **OpenAPI** y se consultan y prueban con **Swagger UI**.

**Propuesto**
- **Qué se documenta:** las herramientas de GRAVITY (D1), la base de datos (Supabase, D7), las funciones del servidor (clave de la IA y avisos) y el puente de casa (D9).
- **Dónde:** en la laptop, en Ajustes › Desarrollador, solo con rol Dueño. La especificación **no se publica en internet**.
- **Cada operación indica** su rol, si pide confirmación y si nunca pasa por la IA (D3).
- **Desde la Fase 0:** la especificación crece con cada fase y forma parte de la documentación que leen las sesiones de Claude Code.

---

## D17. Reglas técnicas del servidor (Fase 0) — propuesta

Propuestas por el agente backend al construir el esquema base; no cambian ninguna decisión confirmada.

- **Alcance en los permisos:** la matriz rol × módulo × acción lleva un `alcance` (total, propio o restringido). `puede()` solo da permiso con alcance total; "lo propio" y "su turno" se resuelven aparte, sin dar acceso de más.
- **Personas separadas de las cuentas:** si se borra una cuenta, la persona queda (sin cuenta) para que la bitácora conserve quién hizo qué.
- **Los hogares no se borran:** la bitácora los referencia.
- **Bitácora inmutable** incluso para la cuenta de servicio: sin UPDATE ni DELETE.
- **Un solo dueño activo por hogar;** transferir la propiedad requerirá una función específica.
- **Respaldo:** copia local y copia externa, ambas cifradas (AES-256); retención de 30 días con un mínimo de 7 copias.
- **Bitácora:** las acciones `insertar`, `actualizar` y `borrar` quedan reservadas a los triggers, y toda acción va en minúsculas (`^[a-z][a-z0-9_.]*$`).

**Fase 1 (21–22/oct/2026), con D19:**
- **Libro personal automático:** el servidor crea el libro personal (con sus cuentas Ajustes, Apertura y Por clasificar y sus parámetros) al dar un rol con Finanzas; el libro de papá solo lo crea el dueño con `fin_crear_libro_representado`.
- **Movimientos entre libros:** cada movimiento guarda el libro de cada lado y se ve desde los dos; solo `transferencia` y `pago_deuda` (y su anulación) cruzan de libro.
- **Cuenta maestra:** solo puede ser una cuenta de rol dueño o coadministrador (nunca familiar, cuidador ni Casa).
- **Idempotencia:** el mismo `id` con el mismo contenido no hace nada; con otro contenido es un duplicado (23505).
- **Cierre de semana:** exige antes el cierre de la versión siguiente; en una semana cerrada una ocurrencia puede cambiar su estado y su movimiento (un ingreso que llega tarde), no su fecha ni su monto.
- **Suplente del albacea:** escribe solo si no hay albacea vigente.
- **Alcances:** solo `total`, `propio` y `restringido`; lo particular de cada rol (p. ej. la bandeja de la cuidadora en GRAVITY) se resuelve por rol, no con alcances nuevos.

**Fase 1b (28–31/oct/2026), criterios provisionales** (en revisión del dueño):
- **Tope de la bitácora:** lo que la app escribe directo se limita a 500 entradas por persona cada 24 h y 4 KB por entrada; no limita a los triggers, a las funciones del servidor ni al vaciado normal de la cola.
- **Motivo válido:** al menos 3 caracteres visibles (sin contar espacios, tabuladores, saltos de línea ni caracteres invisibles); se valida con triggers, no con CHECK, para poder restaurar copias viejas.
- **Libro de papá:** toda salida hacia cualquier otro libro avisa al suplente; el dueño del hogar puede **nombrar** albacea o suplente cuando el cargo está vacío (solo con `fin_nombrar_albacea`, no reemplaza a uno vigente) y **ve siempre su portada** (libro y quiénes lo llevan, sin cuentas ni movimientos).
- **Administrador de un compartido:** si deja de ser adulto con Finanzas, el cargo pasa al miembro vigente más antiguo; con menos de 2 miembros, el libro queda privado.
- **Bandeja de salida (D14):** probada con el permiso actual por decisión del dueño; calidad recomienda acotarla antes de la Fase 5.

---

## D18. Decisiones de la revisión de la Fase 0 — confirmada (21/oct/2026)

Tomadas por el arquitecto con el criterio **más seguro** para cerrar los hallazgos de calidad (20/oct) y respondidas por el dueño (21/oct).

| Tema | Queda así |
|---|---|
| Huella en las tablets | **Solo PIN** en las dos tablets; la huella queda para el bloqueo del teléfono personal |
| Tablets (D14) | Dos tipos: **personal** (dueño y pareja, con PIN, sin modo Casa) y **pública de la casa** (modo Casa con cuenta de rol Casa; pide identidad para registrar). La sesión de cada persona se guarda cifrada con su PIN |
| Cuidadora y GRAVITY | **Restringido:** recibe solicitudes y recordatorios de GRAVITY y los confirma; usa los dispositivos de la casa (Fase 6). Sin Finanzas (solo registrará gastos de cuidado en la Fase 5) |
| Coadministrador (pareja) y Cuidados | Sin acceso hasta definir el consentimiento (Fase 5) |
| Historial de GRAVITY | **Cada quien solo lo suyo**, también el dueño; la **cuenta maestra** (D19) ve todo |
| PIN fallido | Espera de 30 s que se duplica hasta 15 min |
| Bloqueo del teléfono | Al abrir y tras 1 minuto en segundo plano |
| Confirmación de correo en Supabase | **Activa** (confirmado 23/oct) |
| PIN y montos ocultos (confirmado 23/oct) | El correo y la contraseña se piden **una vez por dispositivo**; la sesión sigue abierta. Tras unos minutos sin uso (2 por omisión, editable en Ajustes › Privacidad) **los montos se ocultan solos**; para volver a verlos se pide el **PIN** (o la huella en el teléfono). **PIN de 6 dígitos para quien ve dinero** (dueño y coadministradores, incluida la cuenta maestra); se rechazan los PIN triviales. En las tablets el PIN además elige a la persona, y **al entrar con su PIN la persona ve sus montos de una vez**, sin pedirlo otra vez |
| Captura de montos *(propuesta del arquitecto, sin confirmar)* | La coma decimal se lee como punto decimal ("12,5" = $12.50), no como separador de miles |
| Mediciones en el Galaxy A52 y la laptop | Sí, cuando sea posible; no es prioridad |
| Propiedades de los archivos `.xlsx` | Quitado el autor de `data/*.xlsx`; **el historial de git se conserva** |

---

## D19. Finanzas por persona, cuentas compartidas, albaceas y cuenta maestra — confirmada (21/oct/2026; detalles propuestos)

**Decisión del dueño.** Finanzas maneja las **finanzas propias de cada persona** y **cuentas compartidas** para hacer pagos, con **uno o dos albaceas**. Cada quien ve lo suyo y hay una **cuenta maestra** que ve todo.

- **Libros.** Cada persona adulta con Finanzas tiene su **libro** (cuentas, ingresos, compromisos, deudas, sobres y su presupuesto semanal). Hay además **libros compartidos** (por ejemplo, "Gastos de la casa") con sus miembros. Papá tiene su libro, que llevan sus albaceas.
- **Quién ve qué:** cada persona ve su libro y los compartidos de los que es miembro. La pareja ve **su presupuesto y las cuentas compartidas**, no las finanzas personales del dueño (y al revés).
- **Cuentas compartidas:** cualquier miembro registra pagos e ingresos en ellas; las aportaciones desde un libro personal son transferencias entre libros (se ven en los dos).
- **Albaceas (1 o 2, el segundo es suplente):** llevan el libro de papá y actúan **en su nombre** con motivo y bitácora (salvaguardas de la decisión 28 de FINANZAS). Ingresos de papá: **pensión los días 1 y 11** de cada mes (si cae en fin de semana o festivo, el siguiente día hábil) y **apoyo gubernamental 60+ cada bimestre**. Montos y fechas los captura el dueño; no se inventan.
- **Cuenta maestra — propuesta.** Una sola por hogar, la asigna el dueño. **Solo lee** todo (libros, historial de GRAVITY) y no escribe en lo ajeno; cada consulta a lo de otra persona queda en la bitácora y cada persona ve en Ajustes › Privacidad que la cuenta maestra existe. Se recomienda que sea una **cuenta aparte** del dueño, usada solo en la laptop.
- **D3 sigue igual:** nada de esto va a la IA en la nube ni a las bocinas.

**Qué cambia.** Los libros personales, los compartidos, los albaceas del libro de papá y la cuenta maestra entran al **MVP 1** (Fase 1). Las confirmaciones entre miembros, las deudas internas, la aportación proporcional y la auditoría siguen en la Fase 8. El dueño y la pareja pasan de "total" y "leer todo" a **alcance propio** en Finanzas y GRAVITY.

**Respuestas del dueño del 23/oct/2026 (revisión de calidad de la Fase 1).**

- **Cuenta maestra con login propio.** El dueño usa **su cuenta normal** para lo suyo y entra a la maestra con **un login distinto**. Como cada persona tiene un solo login, la maestra es **otra persona con su propia cuenta**, que crea el dueño (rol coadministrador con la marca de maestra). **No se prohíbe** que el dueño sea también la maestra con su propia persona.
- **La maestra es solo lectura total:** no registra nada, ni propio; lo suyo lo registra el dueño con su cuenta normal. No tiene (+) ni órdenes que abran una hoja de registro. *(Confirmado el 23/oct/2026; más adelante se verá si también puede editar.)*
- **Consulta registrada:** para leer el libro de otra persona, la maestra debe tener una consulta registrada (dura 30 min y la app la renueva sola mientras el libro está abierto; la persona no nota nada). Sirve para que cada consulta quede en la bitácora y los demás puedan ver quién miró y cuándo. Solo cambia el valor de la vigencia si el dueño lo pide.
- **Libros compartidos:**
  - **Quien lo crea es el administrador:** agrega y saca miembros, decide si es **pública o privada** y lo cierra.
  - **Cualquier miembro puede salirse** cuando quiera. **Si al salir queda menos de 2 miembros, el presupuesto NO se archiva: pasa a privado** (decidido el 23/oct/2026) y sigue activo para quien se queda, que queda como administrador. El que se sale pierde el acceso, y lo que registró queda en el historial. Archivar es solo una decisión explícita del administrador; el último miembro no puede salirse (archiva o cierra el libro).
  - **Si se sale el administrador,** el cargo pasa al miembro más antiguo (confirmado el 23/oct/2026). Si solo eran 2, el que queda es el administrador y el presupuesto pasa a privado.
  - **Ejemplo revisado y confirmado por el dueño (23/oct/2026):** Ana crea "Gastos de la casa" con Alex y es pública. Si Alex se sale, queda solo Ana, el presupuesto pasa a privado y sigue activo; Alex pierde el acceso y lo que registró queda en el historial; lo que aportó no se devuelve solo y, si hay saldo, la app avisa antes de salir sin bloquear. Si se sale Ana y solo eran 2, Alex queda como administrador y privado; con 3 o más, el cargo pasa al más antiguo. El último miembro no puede salirse: el administrador archiva o cierra el libro.
  - **Agregar miembros:** cualquier adulto con Finanzas puede ver quiénes son los adultos con Finanzas del hogar (solo nombres, nunca la cuenta maestra) para poder invitarlos a un compartido que administra.
  - **Privada** (por omisión): la ven y escriben sus miembros; la lee también la maestra. **Pública:** además la **leen** (no escriben) los adultos con Finanzas del hogar.
  - **El dueño no entra a un compartido privado del que no es miembro;** solo la maestra.
- **Libro de papá:** todo movimiento va **en nombre de papá y con motivo**; las salidas hacia un libro personal avisan al suplente.
- **Configuración del hogar** (categorías, días inhábiles, importar): la hacen el **dueño y la pareja**.
- **Cuentas de gasto:** se archivan al cerrar la cuenta o archivar su categoría (las de activos y pasivos siguen pidiendo saldo cero para cerrarse).
- **"La caja":** es la **Caja Popular Mexicana**, el crédito automotriz del dueño. Es la única deuda cuyo pago pasa al siguiente día hábil (se configura en la app; no se guarda en el repositorio).
- **Gastos y cuentas:** un gasto sale de una **cuenta existente**; si no hay ninguna, la hoja ofrece **"Crear cuenta nueva"**. La **categoría es opcional** (queda "Por clasificar"; el árbol de categorías viene precargado).
- **Importar datos:** con **selector de archivos**.
- **Orden de voz o escrita:** hay que decir **"registrar gasto"**; la palabra "gasto" suelta ya no abre nada.
- **Pendiente de explicar al dueño:** cómo cambia un ingreso y cómo afecta uno nuevo (vigencias); hasta que responda, la app sigue permitiendo editar una vigencia.
- **Segunda ronda del 23/oct/2026:** el chip "Cuenta nueva" de la hoja de gasto se ve **siempre**; la hora al salirse de un libro la pone el teléfono (no se pide función de servidor); la pantalla "Tengo una invitación" se construye en la siguiente ronda.

---

## D20. Infraestructura de avisos genérica — confirmada (31/oct/2026)

Propuesta de la especificación de la Fase 2 (`docs/specs/fase-2-finanzas.md`, P13), **aprobada por el dueño el 31/oct/2026** junto con las propuestas por defecto de la sección 9 de esa especificación (3 y 1 días antes a las 9:00, sin molestar de 22:00 a 07:00, críticas en silencio de noche, tope de 3 avisos no críticos al día, crítica = lo que cuesta dinero) y con que los estados de cuenta, aportaciones y retiros de ahorro pidan señal.

- Tablas `avisos`, `avisos_entregas`, `avisos_preferencias` y `avisos_sistema` **sin prefijo `fin_`**, porque Hábitos y Cuidados las reutilizarán; lo específico de Finanzas sí lleva `fin_`.
- **Por Firebase solo viaja `{v, id}`** (identificador opaco, mensaje de datos de prioridad alta). El dispositivo lee su aviso en Supabase y arma el texto; sin señal o sin sesión muestra "Tienes un aviso de GRAVITY".
- **Texto discreto:** títulos de un catálogo cerrado de máximo 40 caracteres, sin dígitos, sin "$" y sin nombres; cuerpo vacío. La pulsera (nivel 1) recibe el mismo título corto. Nada de dinero ni datos clínicos en avisos (D3).
- Los avisos se borran a los 90 días. La laptop no recibe push con la app cerrada. La tablet pública nunca recibe avisos personales.

**Respuestas del dueño (1/nov/2026, cierre de la Fase 2):** los miembros de un libro compartido **sí pueden** emitirse avisos críticos entre sí (con los límites de la migración 20261104: 5 por día y libro); para el teléfono sin señal **bastan los recordatorios locales que hay**. Lo demás que depende del dueño (Firebase, Vault, builds, pulsera, ficha) queda para la siguiente ronda.

---

## D21. Datos sensibles de Hábitos: llaves, frase de recuperación y modos — confirmada (1/nov/2026)

Desarrolla D13 con la especificación de la Fase 3 (`docs/specs/fase-3-habitos.md`, P1 a P3). Se construye con las propuestas por defecto mientras el dueño responde.

- **Dos tipos sensibles:** `habitos_sensibles` y `diario_oracion` (peticiones, devocionales escritos, notas del lector y respuestas de la revisión). Valor por defecto de ambos: **solo teléfono**; nada sale hasta que la persona active la nube.
- **Nube cifrada:** AES-256-GCM en el teléfono, un sobre por día y tipo con ids opacos y subida en lote (el servidor no ve la hora de cada registro). La llave maestra queda envuelta con PBKDF2 de 600 000 vueltas.
- **Recuperación:** frase de 12 palabras en papel, confirmada con 3 palabras al azar; verificación cada 90 días; añadir la laptop con la frase; si se pierde la frase y todos los equipos, "Reiniciar la nube" (se pierde lo cifrado). En modo solo teléfono hay respaldo local cifrado.
- **Tablets (respuesta del dueño, 1/nov/2026):** la **tablet personal funciona como el teléfono** (puede tener la llave y lo sensible, con PIN, FLAG_SECURE y almacén seguro); la **tablet pública de la casa no** recibe la llave ni muestra nada de Hábitos en modo Casa.
- **Privacidad:** Hábitos es personal; la cuenta maestra no lo ve; las tablas `hab_*` no escriben en la bitácora y el prefijo `habitos.*` queda reservado al servidor y oculto al dueño y a la maestra. Recordatorios locales discretos, sin acciones que escriban desde la pantalla bloqueada.

**Respuestas del dueño a la Fase 3 (1/nov/2026):** datos sensibles **solo en el teléfono por ahora**; **frase de 12 palabras** aprobada; la **fecha de inicio** de los planes de cigarrillo y azúcar la fija **cada miembro** cuando quiera; el arquitecto y el agente de hábitos **proponen** el SOS y los versículos de ánimo (el dueño los revisa); la **copia diaria de la laptop incluye las tablas en claro** de toda la familia, con aviso a la pareja; los **datos de una persona dada de baja se conservan sin acceso y se borran a los 90 días**.

---

## D22. Apariencia, PIN y alimentación urgente — confirmada (6/nov/2026)

Respuestas del dueño a la especificación de la Fase 4 (`docs/specs/fase-4-pulido.md`, sección 14):
- **Estilos:** por ahora Swagger y Glass; los demás después. Cada uno se aprueba al terminarlo. El estilo es por persona y la tablet de la casa tiene el suyo. Se edita en Configuración.
- **Claro y oscuro:** cambian solos según el amanecer y el atardecer.
- **Capturas en Windows:** bloqueadas por omisión, editable en Configuración.
- **PIN:** 600 000 vueltas de cifrado, y desbloqueo por huella con los controles del teléfono.
- **Alimentación:** entra en esta fase en versión mínima (menú de la semana y lista de compras).

## D23. Alimentación: dos menús por hogar y perfil clínico de Papá — confirmada (6/nov/2026)

- Dos menús por hogar: **menú de Papá** (perfil: adulto de 80 años con Alzheimer, alta en proteínas y aminoácidos, textura blanda) y **menú de la pareja y del dueño**.
- Cuatro tiempos de comida, como en el Excel. Suplementos en ambos menús.
- Ven el menú de Papá: dueño, pareja, cuidadora y familiar (familiar en solo lectura). Ven el menú de la pareja y del dueño: solo ellos.
- Marcan "comprado": el dueño y la pareja.
- El perfil de Papá es dato clínico (D3): no sale a la IA ni a las bocinas.
- **Ajuste (6/nov/2026):** el familiar también **edita** el menú de Papá (no el de la pareja y del dueño). La cuidadora lo ve en solo lectura.

## D24. Vista temporal de Finanzas de Papá para el familiar — confirmada (6/nov/2026)

- El familiar **no** ve Finanzas de Papá de forma permanente. Puede **pedir** la vista; el dueño **autoriza por 30 minutos** o rechaza.
- Durante la vista: **sin captura de pantalla, sin copiar, sin seleccionar y sin exportar**.
- Cada solicitud y autorización va a la bitácora sin montos ni cuentas. El aviso al dueño usa el catálogo discreto (D20).
- Excepción a D5 solo para esta vista temporal. Detalle en `docs/specs/fase-4-vista-temporal.md`.

## D25. Finanzas: decisiones de la Fase 4 — confirmada (6/nov/2026)

- **Hoy sin datos:** "Sin datos todavía" cuando el presupuesto no tiene plan ni movimientos.
- **Extras:** se aparta el **20 %** por omisión (editable).
- **Sobres por bolsa:** se prioriza **arrastrando** las bolsas de ahorro para darles prioridad, y el sobrante va a la primera bolsa de la lista.
- **Recordatorios "días antes":** **más de uno** por vencimiento (se mantienen los días configurados en Ajustes › Notificaciones).
- **Sin señal:** el aviso no se reenvía solo; pasa al siguiente cálculo (abrir el libro, guardar o Reintentar). Confirmado.

## D26. Estilo Bento en lugar de Swagger — confirmada (6/nov/2026)

- El dueño no aprobó el estilo **Swagger**. Se retira de las opciones de la app; el código se conserva sin usarse hasta que se decida.
- El nuevo estilo es **Bento**: tarjetas en cuadrícula, esquinas redondeadas, fondo suave, un color de acento y letras limpias. Se propone así; el dueño lo aprueba al verlo, como cualquier estilo.
- Glass sigue pendiente de construir hasta que Bento se apruebe.

## D27. Eliminar Swagger, seguir con Glass, Bento en pausa — confirmada (7/nov/2026)

- El estilo **Swagger** se **elimina** del proyecto (código, pruebas y fuentes que solo él usaba).
- Se construye ahora el estilo **Glass** (día y noche), con la misma regla de contraste y letra grande.
- El estilo **Bento** queda **en pausa**: no aparece en las opciones de la app hasta que el dueño decida retomarlo. Su código se conserva.
- **Glass aprobado por el dueño (7/nov/2026).** Plataforma aplica el fondo degradado a toda la app.


## D28. Alimentación: despensas por persona, menú del día para Casa, plan familiar y votación — confirmada (7/nov/2026)

Cambia lo que ve Casa en D23. Se implementa en la fase donde se construya Alimentación completa (ver Estado de implementación).

- **Qué ve cada cuenta:**
  - **Casa:** solo el **menú de Papá** (del día) y el **plan familiar** (de la pareja y la familia).
  - **Cuidador:** solo el **menú de Papá**.
  - **Familiar:** su parte del plan familiar y la despensa de Papá (para armar el menú de una visita).
- **Inventario por persona:** cada persona tiene su inventario de ingredientes. El inventario de **Papá** se separa del de la **pareja** y del de **tu cuenta**. Se actualiza al registrar compras.
- **Compartir sobrantes:** la pareja y el dueño comparten lo que **sobra** de su inventario planeado por semana. No comparten lo que ya tienen planeado.
- **Plan familiar como cuentas:** el plan para familia, pareja y Papá funciona como cuentas (cada plan con su inventario y sus compras).
- **Menú familiar por votación:** una persona propone un menú. Otra da su propuesta. Ambas se envían a votación. El menú ganador evalúa los ingredientes faltantes.
- **Ingredientes faltantes:** quien propone puede pedir la compra de uno o varios ingredientes faltantes. La compra sale del presupuesto del plan, y para Papá, del albacea (D19).
- **Visitas:** el familiar elige ingredientes de la despensa de Papá y puede traer los que falten.
- **Calendario:** la familia se reúne los martes, pero puede juntarse otro día, por lo general los fines de semana.
- **Suplementos de Papá:** visibles para **todos** los que ven el menú de Papá, igual que los medicamentos en Cuidados. Cada toma se **confirma** (dado o no dado) de forma discreta, para que quien lo dio lo marque de verdad. Si nadie confirma la toma, se **solicita el recurso** (reposición del suplemento). **Casa solo ve las tomas; no las confirma.**

### Estado de implementación
- La matriz actual (migración 20261109 y espejo de la app) aún **no** refleja D28: Casa tiene sin acceso a Alimentación y el familiar edita el menú de Papá.
- Pendiente: menú familiar y votación, inventario por persona, compras con albacea y permisos de Casa y cuidador.
- **Confirmado (7/nov/2026): se construye en la Fase 7 (Alimentación).**

---

## D29. Inglés: escalera, hora diaria, audio, ubicación, criterio de aprobar, aprobación por muestras, orden, ramas y corrección con IA — confirmada (15 y 16/nov/2026)

Fuente: `docs/specs/fase-8-ingles-plan.md` (plan de ejecución, sección 4) y la revisión `docs/revisiones/fase-8-ingles.md`. Afecta al bloque 5 de la Fase 8 (Hábitos, inglés). **Sustituye** el calendario de 28 semanas de `docs/contenido/ingles/niveles-y-avance.md`; lo demás de ese documento sigue vigente.

**Confirmadas por el dueño:**
- **Escalera de 13 escalones (D-ING-1, 16/nov/2026).** Cada escalón dura 8 semanas y 40 horas (una hora diaria de lunes a viernes). A1 tiene 2 escalones, A2 tiene 3, B1 tiene 4 y B2 tiene 4. La etiqueta del marco europeo se gana al pasar la puerta de la etapa, una prueba con formato de examen oficial (A2 Key, B1 Preliminary, B2 First), a las 200, 360 y 520 horas acumuladas, que coinciden con las horas guiadas que estima Cambridge (180 a 200, 350 a 400 y 500 a 600). Se mantiene la regla de subir solo si se cumple todo, con **dos oportunidades** por puerta: si no se aprueba ninguna, se baja un escalón. Los exámenes oficiales no piden horas; las horas marcan el ritmo y quien demuestre el nivel antes (90 % en cada habilidad) avanza. Investigación en el anexo E del plan.
- **La hora diaria se llena con práctica (D-ING-2, 15/nov/2026).** Se mantienen los 60 minutos de lunes a viernes y los bloques aprobados (principal de 35 minutos y traslado de 25), y cada bloque trae un mínimo de contenido que una herramienta comprueba. Mientras la app no tenga audio, solo cuenta el bloque principal (35 minutos) y el requisito del 90 % se calcula sobre eso.
- **Audio (D-ING-3, 16/nov/2026).** Las tres vías: voz del dispositivo, modelo de voz descargable y audio pregrabado, detrás de una misma interfaz, y el dueño elige de oído en una prueba en su teléfono. Además se empieza el **motor de voz de GRAVITY**, un solo componente de voz para el curso, el asistente y, si D6 se confirma, las bocinas. Lo que se pueda verificar solo con red (tamaño y licencia de cada voz) queda como pendiente de la especificación.
- **El dueño aprueba plantillas y muestras (D-ING-4, 15/nov/2026).** Aprueba las plantillas y una muestra (por ejemplo, la primera semana completa). El resto pasa por un validador, la resolución a ciegas por otro agente y un muestreo de calidad. Puede vetar cualquier pieza cuando quiera.
- **Ubicación única de 12 preguntas por nivel (D-ING-5, 16/nov/2026).** Se aplica una sola vez, dentro de la app: 6 de gramática y vocabulario, 3 de lectura y 3 de escucha con audio por nivel. Se alcanza un nivel con 10 de 12 y todos los anteriores. Los errores se corrigen con evidencia: hacia arriba, una puerta anticipada en la semana 2 de un escalón (90 % en cada habilidad, sin gastar oportunidades); hacia abajo, dos mini pruebas seguidas por debajo de 50 % bajan un escalón sin penalización.
- **Aprobar escritura y habla (D-ING-6, 16/nov/2026).** Promedio ponderado de 80 % de la rúbrica y el criterio «gramática del tema» en 3 o más de 4. Las pruebas objetivas llevan 10 preguntas o más por habilidad.

- **Orden de producción (D-ING-7, 16/nov/2026).** El curso arranca por **A2.1** y la ubicación; luego A2.2, A2.3 y B1.1 a B1.4; luego A1 y B2. Tras la ubicación real, sube al frente el escalón donde caiga cada persona. Exámenes: A2 Key, B1 Preliminary, TOEIC, B2 First, TOEFL (este orden de exámenes lo ajustó el arquitecto para que coincida con empezar en A2.1; el dueño no lo eligió).
- **Corrección con IA y arranque del curso (D-ING-9 y D-ING-10, 16/nov/2026).** La escritura y el habla de las puertas las corrige una **IA, opcional por función**, y **el curso no empieza hasta que la fase 6 del plan de inglés (pareja y corrección con IA) esté completamente integrada**. No hay etiqueta provisional, porque nadie empieza antes. Se mantienen D3 (nada de dinero ni datos clínicos a la IA en la nube), D21 (Hábitos es personal) y que la clave del proveedor nunca va dentro de la app. Depende de pendientes del dueño que ya figuran en el roadmap: la clave de Gemini, el despliegue de la función del asistente y el proyecto de Google Cloud.
- **Sin IA activa (D-ING-11, 16/nov/2026).** Si la persona no activa la corrección con IA, la escritura y el habla de la puerta van a la revisión de la pareja y a la IA, o esperan a que la IA se active; lectura y escucha, que corrige el programa, siguen. No se califica a sí misma.
- **Asistencia, sin conexión, dictado, pruebas por unidad (D-ING-12 a 14, 16/nov/2026).** Solo se pueden faltar 10 minutos por día y 3 días completos; pasado eso no se completa el curso y se repite (leído como: el escalón). Estudiar sin conexión debe funcionar completo. El dictado funciona en modo local. Texto, transcripción y voz se quedan en el dispositivo. El examen del viernes es de repaso y el escalón lleva pruebas por unidad que cuentan para subir.
- **IA para texto y conversación (D-ING-15, 16/nov/2026).** El texto escrito lo corrige una IA en la nube, sin tiempo real, con permiso en cada envío y el filtro de D3. El habla es una conversación con la IA para corregir y ayudar a hablar con claridad; se empieza por texto (el teléfono transcribe, solo el texto va a la IA y ella responde en voz alta) y el envío de audio se decide después. Prioridad: eficiente y barato. Esto matiza D-ING-13: texto y transcripción pueden salir con permiso; la grabación de voz se queda en el dispositivo.
- **Confirmación de lecturas (D-ING-16, 17/nov/2026).** Repetir el curso es repetir el escalón. Un día con más de 10 minutos faltantes cuenta como día faltado entero. Los 3 días faltados valen por escalón y reemplazan a los 3 días de gracia por trimestre. Cada escalón lleva 4 pruebas por unidad (propuesta completa de `fase-8-habitos-ampliaciones.md` 0.6, P5-31), no la reducida.
- **Ramas (D-ING-8, 16/nov/2026).** Se aprueba borrar `claude/integracion-ingles-main` (GRAVITY) y `claude/ubicacion-ingles` (Hábitos). **Sin ejecutar:** el servidor rechazó el borrado desde la sesión (403); lo termina el dueño desde GitHub. Llevar el trabajo a `main` por pull request se hace solo cuando el dueño lo pida.

**Qué cambia:** se puede redactar contenido de curso con la matriz de 13 escalones (paquete P1.3). La herramienta de validación (`herramientas/ingles`) ya existe. El motor de voz tiene paquete propio (P3.0).

---

## D30. Finanzas: fugas silenciosas y deuda buena o mala — parcial (18/nov/2026)

Fuente: `docs/specs/fase-8-fugas-y-deudas.md` (v0.2) y `docs/revisiones/finanzas-fugas-y-deudas.md`. Bloque 6 de la Fase 8 (a confirmar su lugar en el roadmap).

**Confirmadas por el dueño (18/nov/2026):**
- **Comercio y cargo automático.** Se agrega el campo opcional «Comercio» y la casilla «es un cargo automático» al registrar un gasto, sin pasar de 10 segundos (pregunta 1 de la sección 12).
- **Revisión de uso.** Revisión mensual de hasta 7 preguntas «¿Lo usaste?»; dos «No lo usé» seguidas bastan para marcar un cobro como zombi (pregunta 2).
- **Crédito automotriz** = herramienta de trabajo (propósito `genera_ingreso`). **Tarjeta con intereses** = deuda mala (pregunta 3; lectura mía de «Es herramienta de trabajo, sí es deuda mala», por confirmar).
- **Deuda mala: solo avisa y sugiere.** No bloquea un MSI nuevo (pregunta 4).
- **Definiciones.** El dueño aportó las de BBVA y Condusef (hormiga, vampiro, fantasma, zombi) con su solución principal. Una diferencia con la propuesta del agente: el **vampiro** incluye costos fijos del hogar que se inflan (fugas de agua o gas, aparatos que consumen luz de más) además de los intereses por pagar solo el mínimo. La especificación 0.2 lo incorpora. Fuente no verificada por mí: es el resumen que el dueño pegó.

**Siguen como propuesta (sin confirmar):** reglas locales sin IA, una fuga principal por cobro con la prioridad fantasma, zombi, vampiro, hormiga, y todos los umbrales marcados **[Propuesta]**. Pregunta 5 (esperar la conciliación en PDF o empezar con lo capturado): sin respuesta clara; se asume empezar con lo capturado.

**Actualización (20/nov/2026).** El dueño confirmó H-04: una hormiga mide su hábito con todas las compras chicas pero su total y su conteo mostrados excluyen el gasto que ya sostiene otra fuga (un gasto, una sola fuga). Con la construcción del bloque 6 (ver `docs/ROADMAP.md`, 11.4) las reglas locales sin IA quedan implementadas; los umbrales siguen marcados **[Propuesta]** y son editables por libro. Pregunta 5 (conciliación en PDF): se empezó con lo capturado.

---

## D31. Mi gimnasio, bicicleta, música y modo pareja de la bici — confirmada (23/nov a 8/dic/2026)

Fuentes: `docs/specs/fase-8-habitos-gimnasio.md`, `fase-8-habitos-bicicleta.md`, `fase-8-musica.md` y las revisiones `docs/revisiones/fase-8-gimnasio.md` y `fase-8-bicicleta.md`.

**Confirmadas por el dueño:**
- **Gimnasio propio sin IA** (reglas y contenido fijo, inventario con Marcy, banco, caminadora y bandas), semana por omisión reordenada (A lunes, C martes, B miércoles, bici el sábado, R1 el viernes), molestias **solo en el dispositivo** (tercer tipo local `salud_local`, extiende D21), pantalla encendida por canal nativo (también en tablets Android), «Hecho» sin series no cuenta para el objetivo, el foco no sube al servidor (se sube `carga`), la tablet pública no ve el historial.
- **Bicicleta V1 sin paquetes ni permisos de ubicación** (decisión D-B: rutas, enlaces de ruta, contacto de emergencia y domicilio solo en el dispositivo, cuarto tipo local `ubicacion_local`), meta mensual en lugar de racha, el gimnasio y la bici no cuentan para la racha global, «Borrar bicicleta» borra también el objetivo, los registros y los bloques de la agenda de la bici (la música no se toca). **Mapa, GPS, Spotify, Bluetooth y Health Connect con ruta: no aprobados** (V2).
- **Llaves primarias por persona** `(persona_id, id)` en las tablas de Hábitos con ids calculables (migraciones `20261154` y `20261155`); la app sube con `on_conflict=persona_id,id`.
- **Música:** módulo propio dentro de Hábitos (no de primer nivel), listas solo de servicios de música permitidos (27 anfitriones exactos, servidor y app, migración `20261156`), sin historial de escucha, cuenta ni token; una lista puede servir a varias actividades «como una playlist de Spotify»; recibir un enlace compartido desde la app de música queda para más adelante.
- **Excepción a la regla 109 de la Fase 3 y a D21 (8/dic/2026): modo pareja o equipo de la bici.** Si el dueño sale con su pareja, la **salida planeada (día, hora y duración prevista)** se comparte con **consentimiento de las dos personas, revocable**; si sale solo, se queda para él. **Nunca** ruta, ubicación, distancia, bicicleta ni contacto. Revocar cierra el vínculo para las dos y borra lo compartido de ambas. «Borrar bicicleta» borra lo compartido pero no el consentimiento (solo «Borrar todo»). La baja de una persona o un cambio de rol suspenden el vínculo (el rol de cuidador ya no se usa). Servidor: migración `20261157`.
- **Papá/Cuidados (7/dic/2026):** todo lo de Papá queda pendiente y fuera del trabajo actual; no se borra nada.

**Siguen sin aprobar:** paquetes de V2 de la bici (GPS, mapa, Spotify, Bluetooth, Health Connect con ruta), foco de audio y controles de música, y la lista de música de la casa. La revisión del contenido de ejercicio, seguridad y mantenimiento por profesionales sigue pendiente (`docs/revisiones/contenido-para-profesionales.md`).

---

## D32. Papá y Cuidados desconectados de la app — confirmada (9/dic/2026)

El papá del dueño falleció (7/dic/2026). El dueño decidió **dejar todo lo de Papá pendiente y fuera del trabajo** (7/dic) y **desconectarlo de la app** (9/dic). **No se borra nada:** código, tablas, migraciones, permisos del servidor, pruebas y especificaciones se conservan.

**Cómo:** un interruptor **local por equipo**, «Módulo de Papá y Cuidados» (Ajustes, solo lo ve el dueño), **desconectado por omisión** (`app/lib/nucleo/papa/modo_papa.dart`). Apagado: Cuidados sin entrada ni rutas (la cuenta cuidadora ve «Esta cuenta no está activa por ahora»); Alimentación sin menú, compras, perfil clínico ni solicitudes de Papá (el menú por omisión pasa al del dueño y la pareja; el familiar pierde Alimentación mientras tanto); Finanzas sin el libro de Papá, sus cuentas, albaceas ni la fila «Papá» de la aportación a la casa; sin recordatorios ni push de Cuidados ni de Papá; GRAVITY no reconoce herramientas ni órdenes de Cuidados; la tablet de la casa sin «Algo de Cuidados» ni PIN de la cuidadora. Los datos quedan en el servidor y reactivar el interruptor los devuelve.

**Pendiente menor:** «Personalidad por módulo» y «Personas y roles» siguen nombrando Cuidados; el control de la laptop conserva «cuidados» en su lista cerrada; la documentación generada de la API sigue describiendo las funciones de Papá; el interruptor no está sincronizado por el servidor (reactivar en el teléfono de la cuidadora exige hacerlo desde un equipo con el dueño). Especificaciones relacionadas en pausa: `docs/specs/fase-8-cuidados-ejercicio-en-cama.md`.

---

## D33. Bento retomado y «Elegir otro estilo» por módulo — confirmada (9/dic/2026)

- **Bento vuelve a ofrecerse** (revierte la pausa de D27): aparece en Ajustes › Apariencia junto a Futurista y Glass, con vista previa de día y de noche. Cumple la misma regla de contraste y letra grande; no esmerila en ningún equipo.
- **Elegir otro estilo por módulo:** cada módulo y submódulo tiene tres opciones: Automática, Igual al estilo global y Elegir otro estilo (se guarda por persona, sin datos sensibles). El estilo elegido no lleva el acento de la personalidad, y se conservan las excepciones por función (la bici y el entrenamiento, alto contraste; Cuidados, claro y sin decoración, mientras esté conectado). Si un estilo no llega al contraste en un módulo, ese módulo cae a alto contraste. La tablet de la casa no ve esta pantalla.
- **«El sport» queda por definir:** el dueño pidió «el sport» sin más detalle. La especificación `docs/specs/fase-8-estilo-sport.md` propone tres formas y recomienda la A (estilo `sport` con las fuentes que ya hay); trae 9 preguntas para el dueño. **No se construye hasta que las responda.** El estilo Swagger sigue eliminado (D27).
- **Sin aprobar:** una fuente condensada nueva (Barlow Condensed, licencia sin verificar).
- **No verificado:** nada se probó en el Galaxy A52, la tablet ni la laptop.

---

## D34. Estilo Sport (opción A) construido y aprobado (9/dic/2026)

- **Decidido por el dueño:** estilo `sport` con las fuentes que ya están (Chakra Petch e Inter), sin fuentes ni paquetes nuevos; nombre «Sport» (no «Swagger», que sigue eliminado, D27); sin etiquetas sticker, sin esmerilado ni sombras pesadas; las pestañas de módulos de la laptop suben de 40 a 48 dp.
- **Construido:** `app/lib/diseno/estilos/sport.dart`, ofrecido en Ajustes › Apariencia y en «Elegir otro estilo» por módulo. Pasa las pruebas de contraste con todas las personalidades; la bici, el entrenamiento y Cuidados conservan alto contraste.
- **Desviaciones respecto a lo pedido (por decidir):** de día el neón no se dibuja como relleno (el acento de día es el verde oscuro `#356000`; hacerlo exigiría un valor nuevo del tema); el borde de día es gris medio de 2 dp, no negro; los tamaños de las cifras los fijan las pantallas.
- **Aprobado por el dueño (9/dic/2026) viendo las capturas (puerta de la Fase 4), SIN los otros dos cambios:** el neón de día no se dibuja como relleno (el acento de día sigue siendo el verde oscuro) y los tamaños de las cifras no cambian. Con esto los estilos quedan cerrados: Futurista, Glass, Bento y Sport, con elección por módulo.
- **Pendiente:** prueba en aparato. Nada se probó en el Galaxy A52, la tablet ni la laptop.

---

## D35. Tarjeta al límite, totales de deuda, presupuesto simple de alimentación y estados de cuenta — confirmada (10/dic/2026)

- **Tarjeta al límite:** una compra con tarjeta que excede lo disponible (límite menos saldo, contando las compras a MSI que ocupan límite) **se bloquea sin excepciones**; un abono sube lo disponible y entonces sí se puede comprar. El límite solo se edita en la ficha de la tarjeta. Sin límite definido no se bloquea. No se bloquean los cargos del banco, la apertura, las anulaciones ni lo importado de un estado de cuenta.
- **Deudas:** arriba, el total general y cuánto debe cada persona (tú, tu pareja y los libros compartidos); cada deuda muestra su total de deuda, de quién es y a quién se le debe. Respeta los permisos por libro (D19) y la desconexión de Papá (D32).
- **Alimentación sin receta:** presupuesto simple con un **monto semanal del hogar** y una **lista de compras con precios** que resta de ese monto. Cada persona con acceso a Alimentación puede agregar un producto, pero es gasto del hogar. Los precios los escribe el usuario; la lista con precios nunca va a la IA en la nube ni a las bocinas (D3, D6). Especificación en `docs/specs/fase-8-alimentacion-presupuesto-simple.md`.
- **Estados de cuenta (excepción del dueño a D3, solo para esta conversación):** el dueño decidió compartir sus estados de cuenta reales «tal cual» con Claude para mejorar la lectura automática del importador. **La app no cambia:** el dinero sigue sin enviarse a la IA en la nube. Claude no escribe esos datos en el repositorio, en documentos, en pruebas ni en mensajes de commit; las pruebas usan datos inventados con la misma forma. El dueño puede revocar la excepción cuando quiera.
- **Pendiente:** hacer cumplir el bloqueo también en el servidor sin romper la cola sin conexión (propuesta del agente de Finanzas, decisión del dueño); registrar el gasto de la lista de compras en Finanzas (propuesta, decisión del dueño).

---

## D36. Límite de tarjeta en el servidor, conciliación con el estado de cuenta, lector de PDF y presupuesto de Alimentación (10/dic/2026)

Decididas por el dueño al cerrar la tarjeta al límite (D35) y la lectura de estados de cuenta.

- **Límite de tarjeta (P-L5, P-L6):** la regla se hace cumplir también en el servidor (disparador `BEFORE INSERT`), no solo en la app. Una compra encolada cuyo abono subió después se reintenta como falta de dependencia y, tras los intentos máximos, pasa a «Por revisar». El límite se edita solo en la laptop (D4).
- **D19 sin cambios (P-T1):** el total de deudas de la pareja no se ve si su libro es personal.
- **Límite disponible del estado de cuenta (P-L7), decisión ampliada del dueño:** **ambas vías.** Se puede (a) rectificar a mano y (b) rellenarlo cuando el lector de PDF lo extraiga. Además:
  - se puede **agregar un movimiento que todavía no aparece en el estado de cuenta actual**;
  - la app **alerta si algún movimiento registrado quedó fuera del estado de cuenta** (conciliación libro contra estado de cuenta).
  - Esto es una función nueva de Finanzas: se especifica antes de construirla.
- **Lector de PDF (P1 a P4, P5):** se prueba primero `pdfrx_engine` y, si falla, `syncfusion_flutter_pdf` como plan B; Modo de desarrollador de Windows en la laptop; se acepta el tamaño extra en el APK si es pequeño. La casilla de «registrar intereses, comisiones e IVA como gasto financiero» va **sin marcar**; si el PDF no cuadra o no se reconoce, la captura manual sale **en blanco**. P6 a P11 siguen con la recomendación con la que se escribió la especificación, pendientes de confirmar.
- **Alimentación, presupuesto simple (preguntas 1 y 2 y 3):** al cerrar la compra se **ofrece** un solo movimiento de Alimentación en el libro compartido de la casa, con confirmación. La lista resta **todo lo anotado** del monto semanal y muestra aparte lo ya gastado. Lo no comprado se conserva y pasa a la semana de hoy. Preguntas 4 a 9 siguen con la propuesta de la especificación, pendientes de confirmar.
- **Conciliación con el estado de cuenta (10/dic/2026, P-C1 a P-C3):** una compra ya hecha que el banco autorizó pero que la regla de límite bloquea **no tiene excepción** (se registra un abono primero). Las tolerancias del emparejamiento quedan como propuso la especificación: gracia de 3 días antes del corte, ±3 días en compras y ±5 en pagos, 45 días de espera máxima y 20 % para «posible con diferencia». Las alertas llegan **al teléfono para ambos casos** (movimiento registrado que quedó fuera del estado y línea cobrada por el banco que no se capturó), siempre con frase fija sin cifras, comercios ni nombre de tarjeta. P-C4 a P-C10 siguen con la recomendación de la especificación, pendientes de confirmar.

### D36 (continuación, 10/dic/2026): respuestas del dueño a las preguntas faltantes

- **Conciliación (P-C4 a P-C8):**
  - El aviso de «movimiento fuera del estado» llega a **todos los que escriben en el libro** (no solo a quien lo registró; esto cambia la recomendación de la especificación).
  - Se acepta el tope de «no parece confiable» (6 o más comparables y más de la mitad fuera: no se avisa).
  - La conciliación a mano sin PDF es «todos sin revisar» con «Todo lo demás sí sale», y se permite rectificar un límite disponible que no cuadra con una confirmación explícita.
  - P-C7, P-C9 y P-C10 siguen con la recomendación escrita, pendientes de confirmar.
- **Cola sin conexión:** una compra rechazada por el límite (`FN001`) pasa a «Por revisar» a las **24 horas** (límite propio para este caso).
- **Servidor del límite:** se endurece `via='importacion'` con un vínculo real entre movimiento e importación, y se permite que el lector de PDF marque sus estados con otra vía, **en la misma tanda que el lector de PDF** (migración).
- **Alimentación, presupuesto simple (preguntas 4 a 9):** el familiar ve solo el indicador «Cabe / Ya casi / Se pasó» y los precios de los renglones; la cuenta maestra lee en solo lectura. La tablet de la casa no agrega productos en esta tanda y el umbral de «Ya casi» es 10 % editable. **La lista del menú por ingrediente también resta del monto semanal** cuando exista menú (cambia la propuesta de la especificación; hay que evitar contar doble).
- **Lector de PDF (P6 a P11):** **se aprueba el OCR local de Windows** para PDFs escaneados (cambia la recomendación, que era captura manual). Se aprueban las columnas nuevas informativas con cada corte (pago mínimo con mensualidades, IVA y límite de crédito) y la terminación de la tarjeta en su ficha. El orden de los otros bancos lo define el dueño después.
- **Conciliación, cierre (10/dic/2026):** los títulos del push son discretos («Revisa tu tarjeta», «Revisa los cobros de tu tarjeta») y la frase fija completa se ve al abrir el aviso en Finanzas. **Las compras a meses (MSI) entran ya en la función de conciliación** (cambia P-C10, que las dejaba fuera). La creación de un MSI nuevo contra una tarjeta **también se revisa en el servidor** (migración; cambia la recomendación de dejarlo para después). P-C7 (motivo al rectificar en el libro de Papá) y P-C9 (ningún mensaje por voz) siguen como recomendó la especificación.
- **Servidor de la conciliación (10/dic/2026):** se conserva la **nota corta** de los vínculos (1 a 120 caracteres, solo con «revisado» o «error mío», fuera de la bitácora y de los avisos) y la columna **`plantilla`** del estado de cuenta. **El servidor no genera avisos del libro de Papá mientras Papá esté desconectado** (cambia lo que dejó el agente: hay que dar al servidor una bandera de desconexión, migración pendiente). Los tres puntos de MSI de la especificación (P-C11 un corte más de espera para un MSI nuevo, P-C12 «Dar de baja el MSI» con contraasiento y motivo, P-C13 un MSI con otro saldo restante solo en «Revisar» sin aviso al teléfono) se aprueban.
- **Cierre del servidor de la conciliación (10/dic/2026):** crear un MSI contra una tarjeta sube por la cola con reintento de 24 h (opción A), sin dejar cuenta ni deuda huérfanas. La bandera de Papá del servidor cubre todos los avisos del libro de Papá, no solo la conciliación. Los vínculos de MSI guardan `msi_id` (llave real) en lugar de `objeto_tipo`/`objeto_id`. Pendiente de aclarar con el dueño: qué hacer con la baja de un MSI que ya tiene pagos vivos (ver abajo la diferencia entre «dar de baja» y «liquidar antes de tiempo»).
- **MSI y lector de PDF (10/dic/2026):** «Dar de baja un MSI» es para errores de captura y se rechaza mientras tenga pagos vivos: primero se anulan los pagos con su contraasiento. Pagar un MSI antes de tiempo es otra operación (liquidación anticipada: un pago por el saldo restante, el MSI queda saldado) y se construye como función aparte después del lector de PDF. El lector de PDF se construye con PDFs inventados que reproducen las frases fijas del banco; el dueño lo prueba en su laptop con su estado real y reporta qué no reconoce, sin pasar cifras. Alimentación empieza por las tablas del servidor.
- **Presupuesto de comida simple, servidor (10/dic/2026):** en el monto del hogar restan los menús por ingrediente de la casa, del dueño y de la pareja (el de Papá nunca); en el monto de una persona solo resta lo suyo. El monto semanal se puede reemplazar y también quitar. No hay poda de lo comprado por ahora. Si en Finanzas se anula un movimiento que ligaba productos comprados, esos productos se desligan y vuelven a ofrecerse para cerrar la compra con otro movimiento.
- **Decisiones del dueño tras el PR #5 (11/dic/2026):** (1) el reintento de `AL001` y `AL010` en el cierre de compra de comida dura **15 minutos** y luego pasa a «Por revisar»; (2) **libro de la casa para Alimentación:** se combinan los tres caminos: se usa solo si el hogar tiene **un único libro compartido**; si hay varios, **se pregunta al cerrar la primera compra** y queda guardado; y se puede **cambiar después en Ajustes de Finanzas**. Aclaración: la categoría «Alimentación» es una cuenta de tipo `de_gasto` que vive dentro de un libro; lo que se elige es el libro; (3) la tarjeta antigua «Mis listas de música» de la bicicleta **se retira**: todo pasa por el módulo Música; (4) `hab_borrar_mis_datos(null)` se corrige en la próxima migración (alcance nulo = «alcance no válido»).
- **Más decisiones del dueño (11/dic/2026):** el aviso «Se guardó en cola» de los MSI se queda como ventana con «Entendido»; el tamaño del APK con PDFium **se mide primero** antes de decidir si se excluye de Android; **monto por persona y umbral «Ya casi» editable se construyen ya** en el presupuesto de comida (el servidor ya los admite); no se pide una lista de prueba de humo aparte (basta la guía de despliegue).
- **Libro de la casa de Alimentación (11/dic/2026):** dueño y pareja fijan o cambian el libro de la casa con `ali_fijar_libro_casa` (migración `20261174`), en cualquier momento; el cierre de compra usa y guarda el único libro compartido activo si no hay uno elegido; nadie más puede (42501). Además se aprobó el botón «Licencias» en Ajustes › Acerca y la corrección del desborde a 360 dp de la pantalla principal.
- **Presupuesto de comida siempre visible (11/dic/2026):** por queja del dueño en el teléfono, la tarjeta del presupuesto sale siempre arriba en Alimentación (con o sin menú o recetas, también si el menú carga o falla) y hay un botón «Agregar a la lista» en la tarjeta. Los precios de lo comprado en la lista simple quedan en un historial por producto (calculado de `ali_lista_simple`, sin tabla nueva), pantalla «Precios de lo que compras». Reemplaza la decisión anterior de que la lista simple no alimentaba el historial. Pendientes preguntados al dueño: tienda/comercio y unidad opcional (requieren migración).
- **Tienda y unidad en la lista de compras (11/dic/2026):** campos opcionales «Tienda» y «Unidad» (kg, g, l, ml, pieza, paquete, caja, botella, lata, docena) en «Agregar a la lista» y «Marcar comprado», con comparación entre tiendas y «por kilo» (kg con g) o «por litro» (l con ml). Migración `20261175`, API 0.17.0. La tienda no pasa a Finanzas, avisos, bitácora ni IA (D3, D6).
- **Registro de movimientos por voz (11/dic/2026):** el dueño autoriza la prueba de piso en el A52 del dictado sin conexión (Android 13+ y español de México local; sin eso no hay micrófono; plan B solo con su aprobación: `sherpa_onnx` y un paquete de micrófono). «Registrar por voz» es la primera opción del (+) de Finanzas, **con la hoja mejorada** (no se sustituye lo manual). El «para quién» va en la nota por ahora. Aviso amarillo: un toque; dos solo en monto atípico, duplicado y desde $100,000. Siempre se confirma; sin IA en la nube. Especificación: `docs/specs/fase-8-finanzas-registro-por-voz.md`.
- **Registro por voz, respuestas del dueño (11/dic/2026):** (a) pago fijo: se ofrece vincular solo si coincide la categoría **y** el monto es parecido, siempre con confirmación; (b) semana cerrada: la app **pide confirmar la fecha de pago** (fecha dictada u hoy) antes de guardar, sin elegir por omisión; (c) aviso del oído cercano **por persona**; (d) libro que no existe: pregunta en texto «¿Quieres crear ese libro?» y, con confirmación, crea un libro personal (solo dueño y pareja). **Dirección anunciada por el dueño:** que por voz se pueda hacer todo en GRAVITY (nuevas rutas, agregar canciones, nuevas listas de música, etc.). Eso sigue sujeto a D3, D6 y D8 (la voz no autoriza: toda escritura se confirma) y se especifica aparte, módulo por módulo; no se construye en esta tanda.
- **Prueba de piso del dictado (V0):** el APK de **depuración** del CI se compila con `GRAVITY_PRUEBA_DICTADO=true` para que el dueño pruebe en el A52 (guía `docs/PRUEBA_PISO_DICTADO.md`); los APK y .aab firmados nunca la llevan: el micrófono sigue apagado ahí hasta que el dueño apruebe V0.
- **Respuestas del dueño (11/dic/2026, Alimentación y voz):** (a) la «tienda más barata» se decide por el **último precio**, y la pantalla **muestra más de una tienda** por producto por si en alguna fue una oferta temporal; (b) se agregan las unidades **manojo, bolsa y rollo** (migración `20261176`); (c) **depósitos, retiros y transferencias se podrán registrar por voz** (antes quedaban fuera): se especifica como ampliación del registro por voz, con confirmación y sin saltar el límite de tarjeta; (d) **la voz total** (música, bicicleta y gimnasio, lista de compras y un marco común) se especifica entera, empezando por el marco común (confirmaciones, roles, privacidad). Android del dueño: **14** (cumple la puerta de Android 13 o mayor).
- **Voz de Finanzas y límite de tarjeta, cierre (11/dic/2026):** decir «guardar», «guarda», «guardar todo», «listo» o «confirmar» NO guarda: lleva el foco al botón y el guardado exige un toque (decisión del dueño: «que guarde con confirmación y con botón»). Retiros y transferencias desde tarjeta de crédito se revisan contra el límite en dominio y servidor (migración `20261177`, FN001); el dueño decidió **no permitir la disposición de efectivo con tarjeta de crédito**, así que el libro la sigue rechazando (`fin_a_validar`, 22023) y el límite queda como segunda capa. Voz de depósitos, retiros, transferencias y pagos de tarjeta: un traspaso por frase, confirmación de un toque, «depósito» ambiguo se pregunta, entre personas solo propone. Migración `20261178`: caracteres invisibles en la tienda de la lista de compras. API 0.19.0. CI: secretos solo por paso, acciones fijadas por SHA, jobs con secretos solo en `main`; `RECORD_AUDIO` solo en el manifiesto de depuración hasta que el dueño apruebe la prueba de piso (al aprobarla hay que volver a declararlo en `src/main`).
- **Propuesta de transferencia sin señal (11/dic/2026):** decisión del dueño: se guarda en la cola sin conexión (`finanzas.transferencia.proponer`, id y fecha fijados al encolar, reintento con el mismo `p_id`; 23505, 42501 y 22023 son rechazo definitivo) y se mantiene **un traspaso por frase**. Migración `20261179` (idempotencia por id, reenvío tardío y concurrencia). El cliente llamaba a la firma vieja de `fin_proponer_transferencia`: corregido con la cuenta de origen propia (la voz la pregunta con botones si hay varias). Expiración propuesta de 7 días en la cola, pendiente de confirmar por el dueño.
- **Confirmaciones del dueño (11/dic/2026):** la voz pregunta «¿De qué cuenta sale?» con botones cuando hay varias cuentas propias; la propuesta de transferencia en cola expira a los 7 días y pasa a «Por revisar»; el rechazo definitivo en segundo plano se avisa con «Por revisar», sin notificación aparte.
- **Presupuesto en la laptop, decisiones del dueño (12/dic/2026):** falta una sección «Presupuesto» (auditoría `docs/revisiones/fase-8-finanzas-pantallas-vs-diseno.md`). Se construye primero la parte C (avisos de partida 80/100 y botón para aplicar recortes) y la edición y baja de compromisos, ingresos y sobres. Sobres de pagos grandes: **tablas nuevas del diseño** (`fin_gastos_previsibles`, `fin_sobres_prevision`). Suscripciones y servicios: **campo propio** de grupo en el compromiso. Presupuesto del mes: **mes real por calendario**; la app conoce la fecha de hoy y muestra el plan del mes, la semana y el día en curso. Métodos 50/30/20 y base cero: no por ahora (recomendado, sin respuesta expresa). Capturas de pantalla en la laptop: se queda el interruptor de Ajustes › Privacidad (sin modo temporal). Revisión de calidad `docs/revisiones/fase-8-traspasos-cola-ci.md`: la propuesta sin señal debe durar 7 días (T-A1) y «deshacer» dicho solo lleva el foco al botón (T-A4).
- **Sección «Presupuesto», respuestas del dueño (12/dic/2026)** a `docs/specs/fase-8-finanzas-presupuesto-seccion.md`: una semana que cruza dos meses se **reparte por días**; el sobrante de un sobre **pasa al ciclo siguiente**; las reservas existentes se **convierten una por una con confirmación**; **Imprevistos al 5 %** del ingreso semanal (la spec decía 2 %), con la categoría creada con confirmación y sin proponer recortarla; avisos de pagos grandes **4 y 1 semanas antes, a todos los que escriben en el libro**; grupos de compromiso **cinco** (vivienda, servicios, suscripciones, seguros, otro); el saldo apartado se **calcula** del libro y de las semanas cerradas (no se guarda) y la ocurrencia del sobre es solo el vencimiento. **Cambio sobre D4:** en el **teléfono** se podrán **crear conceptos de pago y de presupuesto y editar montos** (ya no es solo lectura); falta que el arquitecto proponga cómo queda D4 y qué se puede editar desde el teléfono. Sin respuesta expresa, se toman las recomendaciones de la spec en las preguntas 9 a 14 (saldo, P7 ±20 %, voz «abre presupuesto», vincular el pago desde el sobre, columna «disponible real» y sin selector de método).
- **Presupuesto en el teléfono, alcance (12/dic/2026, etapa 6):** el dueño aceptó la recomendación. En el teléfono se pueden **crear y editar compromisos y montos de partidas**; la **baja definitiva** y los **sobres de pagos grandes** (crear, ajustar, pagar, convertir reservas) siguen **solo en la laptop**. Es la excepción a D4 que el dueño pidió el 12/dic/2026; el permiso es el mismo del libro (escribir/administrar), sin saltarse las reglas del servidor.
- **Presupuesto en el teléfono, ajustes (12/dic/2026):** pausar y reanudar compromisos quedan **solo en la laptop** (no entran al teléfono). La partida **Imprevistos sí se puede editar en el teléfono** (monto), como cualquier otra partida; la activación con el 5 % y la creación de su categoría siguen siendo de la laptop.
- **Idioma del dictado (14/dic/2026):** el teléfono del dueño solo trae «Español (EE. UU.)» sin conexión. La puerta estricta de «Registrar por voz» acepta, en este orden, `es_MX`, `es_US` y `es_419` (nunca `es_ES`), siempre con `onDevice: true`; el dictado del asistente de GRAVITY elige el primero de esos que el teléfono liste. La compuerta de la prueba de piso (V0) no cambia: el micrófono de las versiones firmadas sigue apagado hasta que el dueño la apruebe.

