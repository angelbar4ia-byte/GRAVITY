# Fase 8 · Estilo «Sport»

> **Estado (9/dic/2026): construido y aprobado por el dueño con capturas (9/dic/2026), sin cambiar el neón de día ni las cifras.** El dueño respondió las preguntas el mismo día (sección 9) y eligió la **Opción A**. El estilo `sport` está construido y probado (sección 11); **no se da por bueno ni se deja ofrecido hasta que el dueño apruebe las capturas** (criterio 9 de la sección 9). Nada se probó en aparato.
>
> **Versión 0.2.** Hasta la 0.1 fue solo especificación (propuesta). No se agregó ningún paquete ni ninguna fuente, y no se tocó `pubspec.yaml`. Escribe el agente `diseno`.
>
> **Origen.** El dueño decidió el 9/dic/2026 (1) retomar Bento, (2) construir «Elegir otro estilo» por módulo y (3) que quiere «el sport», sin más detalle. (1) y (2) ya están hechos; esto cubre (3).
>
> **Base:** `docs/DISENO_UX_UI.md` (secciones 4, 5, 18 y 20); `docs/DECISIONES.md` (D26, D27, D31); `docs/specs/fase-4-pulido.md` (4.1, el estilo F que se eliminó); y el código real de `app/lib/diseno/` (`personalidad_modulo.dart`, `estilos/`, `garantia_contraste.dart`, `proveedores.dart`).
>
> **Cómo se marca lo que se afirma.** **VERIFICADO**: lo leí hoy en el repositorio (con archivo). **PROPUESTO**: lo resuelvo yo; el dueño puede vetarlo. **[no verificado]**: no pude comprobarlo hoy (por ejemplo, las licencias de tipografías que no están en el proyecto: no se consultó ninguna fuente externa ni se descargó nada).

---

## 0. Resumen en una página

- «Sport» **ya existe** como **personalidad** de dos submódulos (Hábitos › Entrenamiento y Hábitos › Bici), no como estilo que se pueda elegir. Es un acento neón, densidad grande, números enormes y alto contraste, **sobre el estilo que tenga la persona** (Futurista, Glass o Bento).
- El estilo F **«Swagger»** era otra cosa y más grande: un estilo completo (letra condensada Anton, negro y blanco con neón, etiquetas tipo sticker). El dueño **no lo aprobó** (D26) y se eliminó (D27), con su código, pruebas y fuente. **No se reutiliza ese nombre ni se restaura ese código.**
- Se proponen **tres formas** de ofrecer «Sport» como estilo elegible (sección 4): **A**, estilo completo con las fuentes que ya están en el proyecto; **B**, lo mismo con una tipografía condensada nueva (requiere decisión del dueño); **C**, «Sport» solo como estilo de módulo, no global.
- **Recomendación: A** (id `sport`, global y por módulo), con la tipografía como **valor intercambiable**: si, al ver las capturas, el dueño extraña la letra condensada, se pasa a B cambiando solo las fuentes, sin rehacer pantallas. Nada se instala ni se descarga hasta que el dueño apruebe.
- **Decidido por el dueño el 9/dic/2026:** Opción A, nombre «Sport» (id `sport`), cero fuentes y cero paquetes nuevos, sin stickers, neón de día solo como relleno (sección 9). Está construido (sección 11) y espera la aprobación con capturas.

---

## 1. Qué existe hoy: la personalidad «Sport»

**VERIFICADO** en `app/lib/diseno/personalidad_modulo.dart` (`PersonalidadModulo.sport`) y en la sección 5 de `DISENO_UX_UI.md`:

| Rasgo | Valor hoy |
|---|---|
| Dónde se aplica | Hábitos › Entrenamiento y Hábitos › Bici (`Submodulo.entrenamiento`, `Submodulo.bici`) |
| Acento | Noche `#C6FF00` (neón); día `#356000` (verde oscuro) |
| Densidad | Grande (zonas táctiles holgadas) |
| Animación | 150 ms |
| Alto contraste | **Siempre** (excepción por función: se ve de reojo, en movimiento y al sol; DISENO_UX_UI 4 y 20) |
| Números | «Enormes»: los tamaños los fijan las pantallas de la bici y del gimnasio (cronómetro, tarjeta de Hoy) con la fuente de números **del estilo activo** |
| Tipografía propia | **Ninguna**: usa la del estilo global (Chakra Petch / Plus Jakarta Sans / Inter) |
| Formas, bordes, fondos | Los del estilo global, pasados por la variante de alto contraste (`valoresAltoContraste`): fondo y panel blanco o negro puro, bordes marcados, sin vidrio |

Dos consecuencias:

1. **Hoy «Sport» no es un estilo**: no aparece en Ajustes › Apariencia › Estilo, no cambia el aspecto de Finanzas ni de GRAVITY y no tiene versión «de día con neón» (de día, el neón sería ilegible: ver 5).
2. Con «Elegir otro estilo» (ya construido), un módulo puede tener Futurista, Glass o Bento, pero **no «Sport»**: hoy solo se le puede dar la personalidad Sport a la bici y al entrenamiento.

## 2. Qué fue «Swagger» (estilo F) y por qué no sirve de base

**VERIFICADO** en `docs/DISENO_UX_UI.md` (secciones 4 y 18) y `docs/specs/fase-4-pulido.md` (4.1, fila 4):

- Estilo completo y global: **letra grande y condensada (Anton)** en títulos y números, **negro y blanco con un neón**, **etiquetas tipo sticker**.
- Se ofrecía como base de la personalidad sport y «para quien la quiera global».
- El dueño no lo aprobó (D26, 6/nov/2026) y se **eliminó** por completo (D27, 7/nov/2026): código, pruebas, la fuente Anton y su licencia. La revisión de la Fase 4 confirma que no queda nada del estilo. «Swagger» sigue existiendo solo como **Swagger UI** (Ajustes › Desarrollador, D16), que es otra cosa.
- **No sabemos qué fue lo que no gustó** (la letra, los stickers, el negro y blanco, o todo). Eso condiciona todo lo demás: es la pregunta 2 de la sección 9.

### Qué comparten y en qué difieren

| | Personalidad Sport (hoy) | Estilo Swagger (eliminado) |
|---|---|---|
| Alcance | Dos submódulos | Toda la app (global) |
| Neón | Sí (acento) | Sí (color principal) |
| Letra condensada | No | Sí (Anton) |
| Stickers | No | Sí |
| Números enormes | Sí | Sí |
| Alto contraste | Siempre | No siempre; el contraste del neón se vigilaba aparte |
| Se elige en Ajustes | No | Sí |

## 3. Reglas que cualquier opción debe cumplir (no se negocian)

Salen de las secciones 4 y 20 de `DISENO_UX_UI.md` y de las reglas del proyecto; ninguna opción las relaja:

1. **Contraste:** texto a 4.5:1 como mínimo y semáforo legible; el estilo debe pasar `estiloCumpleContraste` de día y de noche (`garantia_contraste.dart`). Sin eso, **no se ofrece** a ningún módulo.
2. **Alto contraste:** la bici, el entrenamiento y Cuidados siguen en alto contraste (7:1 en texto) con cualquier estilo. «Sport» global no cambia eso.
3. **Zonas táctiles de 48 dp o más y nada depende solo del color.**
4. **Letra al doble (2.0) sin desbordes** en 360 dp y 900 dp, y los tres tamaños de dispositivo (teléfono, tablet, laptop).
5. **Sin efectos pesados en el teléfono** (sin esmerilado, sin sombras difuminadas grandes).
6. **Todo sale del tema:** ninguna pantalla usa colores fijos (`valores_diseno.dart`). Agregar el estilo no obliga a tocar pantallas.
7. **Sin paquetes nuevos.** Las fuentes, si hacen falta, se incluyen en el proyecto (`assets/fonts/`, con su licencia) y no se descargan al usar la app. **Ninguna se agrega sin aprobación del dueño.**
8. **Cuidados y la tablet pública** siguen sus propias reglas: Cuidados está desconectado (D32) y la tablet de la casa tiene su propio estilo y no ofrece «Elegir otro estilo».

## 4. Tres formas de ofrecer «Sport»

En las tres, «Sport» sería un **`Estilo`** más del catálogo (id propuesto: `sport`; nombre visible «Sport»), con versión de día y de noche, y tema por valores (colores, fuentes, formas), igual que Futurista, Glass y Bento. **No se usa el nombre «Swagger» y no se restaura su código.**

### Opción A · Estilo «Sport» completo, con las fuentes que ya están

**Qué es.** Un estilo global (y elegible por módulo) que lleva la personalidad Sport a toda la app: fondo negro / blanco puro, bordes marcados, acento neón, **números muy grandes** y sin adornos. La tipografía sale de lo que ya está incluido: **Chakra Petch** (títulos y cifras, hoy del Futurista; SIL OFL, ya con su licencia en `licenciasFuentes`) e **Inter** (lectura).

| | |
|---|---|
| **Ventajas** | Cero paquetes y **cero fuentes nuevas**: no hay decisión de licencias. Es la más rápida y la más fácil de probar. Nace en alto contraste, así que el contraste es el más holgado de todas. Cambiar de estilo a «Sport» no pide reaprender nada: se ve como la bici, en toda la app. |
| **Riesgos de contraste** | **Bajo** si se respeta la regla del neón (5.1): el neón es **relleno** con texto negro encima, y **nunca texto sobre claro**. Cuidar el semáforo y los estados vacíos. |
| **Riesgos de diseño** | Sin letra condensada, puede parecerse tipográficamente al Futurista (Chakra Petch). Quizá no sea «el sport» que el dueño imagina. Un neón en toda la app, de noche, puede cansar la vista en sesiones largas (por eso la elección por módulo). |
| **Fuentes y licencias** | Ninguna nueva. Chakra Petch e Inter ya están en `app/assets/fonts/` con su OFL. |
| **Trabajo** | Un archivo de estilo (valores de día y noche) + pruebas de contraste, de combinaciones con las personalidades, de matriz (360 y 900 dp, letra 2.0) y capturas. Sin tocar pantallas. |

### Opción B · Estilo «Sport» completo, con letra condensada nueva

**Qué es.** Lo mismo que A, pero con una **tipografía condensada y de actitud** para títulos y cifras grandes (y Inter para lectura), que es lo que daba «carácter deportivo» a Swagger.

| | |
|---|---|
| **Ventajas** | Es la más parecida a la idea original de «sport» (números grandes y angostos que caben más grandes en pantallas chicas). La más reconocible. |
| **Riesgos de contraste** | Los mismos que A. Además, una letra condensada **con peso bajo y tamaño chico** pierde legibilidad: por regla, **solo en títulos y cifras grandes (24 sp o más), nunca en párrafos ni en etiquetas pequeñas**. |
| **Riesgos de diseño** | Con letra al doble (2.0) una letra condensada ocupa menos ancho (ayuda), pero el neón y el peso aumentan el ruido visual. Es el estilo del que ya se retiró una versión: conviene mostrar capturas antes de construir todo. |
| **Fuentes y licencias** | **Decisión pendiente del dueño; no se descargó ni se agregó nada.** Candidatas de licencia libre **[no verificado hoy: confirmar la versión y el archivo de licencia al incluirlas]**: **Barlow Condensed**, **Oswald**, **Saira Extra Condensed** y **Big Shoulders Display** (en general SIL OFL 1.1, como las que ya usa el proyecto). **Anton**, la de Swagger, también era OFL según la especificación de la Fase 4 (`fase-4-pulido.md`, «verificar la versión y el archivo de licencia al incluirlas»); se podría volver a usar, pero **no se recomienda** reponerla sin que el dueño sepa que es la que ya vio. Mi candidata para empezar: **Barlow Condensed** (legible a tamaños medianos y con varios pesos). |
| **Trabajo** | Lo de A + incluir 2 o 3 pesos de la fuente (solo latín con acentos, ñ, ¿ ¡ y `$`), su OFL en `licenciasFuentes`, la sección `fonts:` de `pubspec.yaml` y pruebas de que la fuente está incluida con su licencia (como las de Inter y Plus Jakarta Sans). |

### Opción C · «Sport» solo como estilo de módulo, no global

**Qué es.** El mismo estilo de A o de B, pero **solo se ofrece en «Elegir otro estilo»** para módulos y submódulos (por ejemplo Hábitos, el gimnasio, la bici); **no aparece en el selector global** de Ajustes › Apariencia › Estilo.

| | |
|---|---|
| **Ventajas** | Acota el riesgo: el neón y la letra grande no se instalan en Finanzas ni en GRAVITY, donde se lee con calma. Coincide con el uso real de hoy (la bici y el entrenamiento). Evita el cansancio de un neón en toda la app. |
| **Riesgos de contraste** | Los de A o B, pero acotados a los módulos donde se elija. |
| **Riesgos de diseño** | Si el dueño quería «el sport» **para toda la app**, esta opción no se lo da. Agrega una regla («estilo solo de módulo») que hoy no existe: un campo nuevo en el estilo y el selector global que lo filtra. |
| **Fuentes y licencias** | Las de A (nada nuevo) o las de B (decisión pendiente). |
| **Trabajo** | Lo de A o B + el filtro del selector global y su prueba. |

### Comparación

| | A | B | C |
|---|---|---|---|
| Fuente nueva (decisión del dueño) | No | **Sí** | No (con A) / Sí (con B) |
| Cercanía a «sport» / Swagger | Media | **Alta** | Media / Alta |
| Riesgo de contraste | **Bajo** | Bajo-medio (letra condensada pequeña) | Bajo |
| Alcance | Toda la app | Toda la app | Solo módulos |
| Reversibilidad | Alta | Alta (solo cambian las fuentes) | Alta |
| Esfuerzo | **Menor** | Medio | Menor + un filtro |

## 5. Contraste y legibilidad: reglas propias del estilo Sport

**5.1 El neón nunca es texto sobre claro.** Números verificados hoy (WCAG): neón `#C6FF00` sobre negro, 17.7:1; negro sobre neón, 17.7:1; **neón sobre blanco, 1.19:1 (ilegible)**; verde oscuro `#356000` sobre blanco, 7.43:1. Por eso:

- **De noche:** el neón puede ser texto o relleno sobre negro.
- **De día:** el neón solo es **relleno** (botón, barra de avance, marca) con **texto negro** encima (`sobreAcento`); el texto de acento de día es el **verde oscuro** `#356000` (o negro). Nada de neón como letra sobre fondo claro.
- Nada depende solo del color: el estado se dice con texto y forma además de color.

**5.2 Números enormes con tamaño máximo.** Las cifras grandes (cronómetro, velocidad, series) escalan con la letra del sistema; a letra 2.0 en 360 dp **no deben desbordar**: se achican o pasan a otra línea antes de cortarse (regla ya probada para la bici y el gimnasio).

**5.3 Letra condensada (solo B y C con B):** solo 24 sp o más; etiquetas y párrafos en la fuente de lectura (Inter).

**5.4 Etiquetas «sticker» (solo si el dueño las pide, pregunta 4):** son un **adorno**: deben llevar el texto con contraste de 4.5:1 sobre su propio fondo, no tapar contenido ni quitar zonas táctiles, y apagarse con alto contraste global y en Cuidados (`decoracion: false`).

**5.5 Cómo se prueba (igual que Futurista, Glass y Bento):**

- Contraste de **todos** los textos y del semáforo sobre cada superficie, de día y de noche (`fallosDeContraste`), y de la combinación con **todas** las personalidades (`PersonalidadModulo.todas`), sin que actúe la red de seguridad.
- Modo alto global a 7:1; bici y Cuidados a 7:1 con este estilo.
- Matriz: 360 dp y 900 dp, letra 2.0, sin desbordes; guías de accesibilidad de Flutter (zona táctil, etiquetas, contraste del texto); teléfono, tablet y laptop.
- El estilo no esmerila ni usa sombras pesadas (como Bento).
- Capturas de ejemplo (datos inventados) para que el dueño las apruebe **antes** de dar el estilo por bueno (puerta de aprobación de la Fase 4).

## 6. Cómo encaja en lo que ya existe

- **Catálogo:** se agrega a `estilosIncluidos` (A y B) o solo a la lista de estilos que se pueden dar a un módulo (C). `estilosParaModulosProvider` ya filtra por contraste: un estilo que no cumple **no se ofrece**.
- **Elegir otro estilo:** funciona sin cambios con «Sport» (ya guarda `otro:<id>` por persona).
- **Bici y entrenamiento:** si el módulo tiene «Sport» como estilo, la personalidad Sport sigue aplicando sus excepciones (alto contraste). Elegir otro estilo no las quita.
- **Quien tuviera guardado un estilo que ya no existe** vuelve al Futurista; esto ya funciona y no cambia.
- **Documentación:** al aprobarse, `DISENO_UX_UI.md` (secciones 4, 5 y 18) pasa de «F · Swagger» a «Sport» y `DECISIONES.md` registra la decisión. Eso lo hace el arquitecto; **esta especificación no edita esos archivos**.

## 7. Qué no se hace

- No se restaura `swagger.dart` ni se reutiliza el nombre «Swagger» para el estilo.
- No se agrega ninguna fuente, paquete ni recurso hasta que el dueño apruebe.
- No se cambia la personalidad Sport actual de la bici y el entrenamiento hasta decidir.
- No se toca la tablet pública (tiene su propio estilo).

## 8. Recomendación

**Opción A**, con el id `sport`, ofrecida **globalmente y por módulo**, con la tipografía como valor intercambiable:

1. Es la única que **no necesita ninguna decisión de licencia ni de fuentes**, así que puede construirse y mostrarse en cuanto el dueño la apruebe.
2. Cumple el contraste con holgura (nace en alto contraste) y reutiliza lo que ya está probado para la bici y el gimnasio.
3. **Reduce el riesgo de repetir lo que pasó con Swagger:** se muestran capturas primero; si lo que se extraña es la letra condensada, se pasa a **B** cambiando solo las fuentes del estilo (los valores `fuenteTitulos` y `fuenteNumeros`), sin tocar pantallas. Si lo que preocupa es el neón en toda la app, se limita a módulos (**C**) con un filtro pequeño.

## 9. Preguntas para el dueño (respondidas el 9/dic/2026)

Respuestas del dueño: **Opción A** (estilo completo, con las fuentes que ya están: Chakra Petch para títulos y cifras e Inter para lectura; **cero fuentes y cero paquetes nuevos**); nombre **«Sport»** (id `sport`; no se llama Swagger y no se restaura nada de lo eliminado en D27); **de día el neón es solo relleno con texto negro encima** y el texto de acento es el verde oscuro `#356000` o negro; **de noche** el neón puede ser texto o relleno sobre negro (regla 5.1); **sin etiquetas sticker**; **sin esmerilado ni sombras pesadas**; **aprobación del dueño al ver capturas**.

1. **¿Qué quieres decir con «el sport»?** (a) El aspecto de la bici y el entrenamiento (neón, números enormes, alto contraste) disponible para toda la app; (b) algo más cercano a lo que fue Swagger; (c) otra cosa. — **Contestada en la práctica por la Opción A:** el aspecto de la bici y el entrenamiento, ofrecido como estilo; sin la letra condensada ni los stickers de Swagger. El dueño puede corregirlo al ver las capturas.
2. **¿Qué fue lo que no te gustó de Swagger?** — **Sin respuesta explícita.** Se descartan la letra condensada y los stickers (por las respuestas 4 y 5); se conservan el negro y blanco y el neón. Se revisa con las capturas.
3. **¿Quieres «Sport» en toda la app o solo en algunos módulos?** — **Respondida: Opción A, global y por módulo** (aparece en Ajustes › Apariencia y en «Elegir otro estilo»).
4. **¿Etiquetas tipo sticker, sí o no?** — **Respondida: no.**
5. **Letra:** ¿aprobamos una fuente condensada nueva? — **Respondida: no.** Se usa la que ya hay (Chakra Petch e Inter). Barlow Condensed **no se agregó**.
6. **Neón de día:** ¿relleno con letra negra y texto de acento en verde oscuro, o «Sport» siempre de noche? — **Respondida: la regla del neón de día** (relleno con texto negro; texto de acento verde oscuro `#356000` o negro). Ver la nota de la sección 11 sobre cómo quedó en la construcción.
7. **Nombre:** — **Respondida: «Sport»** (id `sport`).
8. **Cuándo:** — **Respondida: ahora** (construido el 9/dic/2026).
9. **Aprobación:** ¿lo apruebas viendo capturas antes de dejarlo ofrecido a todos? — **Respondida: sí.** Pendiente: el dueño revisa las capturas (sección 11).

## 10. Criterios de aceptación (cumplidos en la construcción; falta la aprobación del dueño con capturas)

1. El estilo `sport` (o el nombre elegido) aparece en Ajustes › Apariencia, con **vista previa de día y de noche**, y se elige sin reiniciar.
2. Pasa `estiloCumpleContraste` de día y de noche, con todas las personalidades, y el modo alto global a 7:1.
3. La bici, el entrenamiento y Cuidados conservan su alto contraste con este estilo.
4. Sin desbordes con letra al doble a 360 dp y 900 dp, y en los tres tamaños de dispositivo; zonas táctiles de 48 dp o más.
5. Sin esmerilado ni sombras pesadas en el teléfono.
6. Ninguna pantalla usa colores fijos; no se tocó ninguna pantalla para agregar el estilo.
7. Si hay fuente nueva: incluida en `assets/fonts/`, con su OFL en `licenciasFuentes`, aprobada antes por el dueño y con prueba de que está incluida. Si no, no se agrega nada.
8. `flutter analyze` sin errores y las pruebas de `app/test/diseno` en verde.

## 11. Estado de la construcción (9/dic/2026)

**Construido, falta aprobación con capturas.**

**Qué se hizo**
- `app/lib/diseno/estilos/sport.dart`: valores de día y de noche (`sportDia`, `sportNoche`, `estiloSport`), agregado a `estilosIncluidos` después de Bento. Aparece solo en Ajustes › Apariencia (con vista previa de día y de noche) y en «Elegir otro estilo» de cada módulo; no se tocó ninguna pantalla para ofrecerlo.
- Noche: fondo `#000000`, panel `#0B0B0B`, borde `#8A8A8A`, acento neón `#C6FF00` con texto negro encima. Día: fondo y panel `#FFFFFF`, borde `#6B6B6B`, acento verde oscuro `#356000` con texto blanco encima. Bordes de 2 dp, esquinas de 6/8/14 dp, sin marcas de esquina, sin cuadrícula, sin vidrio ni sombras, animación de 150 ms, núcleo de anillos.
- Letra: Chakra Petch en títulos y cifras, Inter en lectura (ya incluidas, con su OFL).
- Pestañas de módulos y botón «Modo privado» de la pantalla principal de la laptop: de 40 dp a 48 dp de alto (la densidad compacta los dejaba en 40 dp).

**Notas de diseño (para que el dueño las vea con las capturas)**
- **Neón de día:** el sistema tiene **un solo acento**, que las pantallas usan como texto, icono, línea y relleno a la vez. Por eso de día el acento es el verde oscuro (nunca neón como letra) y **de día no se dibuja el neón como relleno**. Si el dueño quiere el neón de relleno de día (botón principal, barra de avance), hace falta un valor nuevo del tema (un «relleno de acento» distinto del acento de texto) y que el tema y los componentes lo usen, con borde negro para que se vea sobre blanco; es un cambio mayor que no se hizo sin su decisión.
- **Borde de día `#6B6B6B`:** no es el más oscuro posible a propósito. La pista de las barras sale de mezclar el borde con el panel y debe quedar a 3:1 de los acentos de todas las personalidades (naranja, terracota y ámbar de día); con un borde más oscuro, la pista queda demasiado oscura y esos acentos no se distinguen de ella. El borde se ve a 5.3:1 sobre blanco y grueso (2 dp).
- **«Números muy grandes»:** los tamaños de las cifras grandes los fijan las pantallas (bici, gimnasio, Hoy); el estilo aporta la tipografía (Chakra Petch también en cifras) y el borde grueso. No se agregó un multiplicador de tamaño de cifras en el tema porque cambiaría todas las pantallas a la vez y no se podría probar sin tocarlas; queda como propuesta si el dueño quiere cifras más grandes.

**Pruebas** (en `app/test/diseno/`): `sport_test.dart` (catálogo, valores, regla del neón, contraste de todos los textos y del semáforo sobre cada superficie con todas las personalidades y sin la red de seguridad, alto contraste global a 7:1, bici/entrenamiento/Cuidados a 7:1, sin esmerilado, Ajustes y «Elegir otro estilo», id desconocido vuelve a Futurista, cifras grandes con letra 2.0) y `estilos_dispositivos_test.dart` (los cuatro estilos en teléfono, tablet y laptop, letra 1.0 y 2.0, guías de accesibilidad con 48 dp también en la laptop). Además, las pruebas que ya recorren `estilosIncluidos` (contraste, alto contraste global, matriz de estilos de 360 y 900 dp, bici, gimnasio, pareja, música, Finanzas) ahora incluyen Sport. Capturas: `capturas_matriz_test.dart` (`CAPTURAS_DIR=<ruta> flutter test test/diseno/capturas_matriz_test.dart`), con datos inventados.

**No verificado:** nada se probó en el Galaxy A52, la tablet ni la laptop; el contraste y los tamaños se verificaron con pruebas, no a la luz del sol ni en movimiento.

**Pendiente del dueño:** revisar las capturas (laptop, teléfono y tablet; día y noche) y decidir si le gusta; decidir si quiere el neón de relleno de día y cifras más grandes (notas de arriba). El arquitecto actualiza `DECISIONES.md` y `DISENO_UX_UI.md` (secciones 4, 5 y 18) al aprobarse.

---

## Control de cambios

| Versión | Fecha | Cambio |
|---|---|---|
| 0.1 | 9/dic/2026 | Borrador: qué existe (personalidad Sport) frente a lo que fue Swagger; tres opciones (A estilo completo con fuentes existentes, B con letra condensada, C solo por módulo); reglas de contraste del neón; recomendación (A) y 9 preguntas para el dueño. Sin código |
| 0.2 | 9/dic/2026 | El dueño respondió las 9 preguntas (Opción A, nombre «Sport», sin fuentes ni paquetes nuevos, sin stickers, regla del neón de día, aprobación con capturas). Construido; estado «construido, falta aprobación con capturas». Se agrega la sección 11 |
