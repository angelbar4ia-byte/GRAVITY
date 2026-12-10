# Contenido que debe ver un profesional antes de darlo por bueno

> Hoja para imprimir o compartir, 8/dic/2026. El contenido de ejercicios (gimnasio) y de seguridad y mantenimiento (bicicleta) lo redactó una IA y la app lo marca **«Contenido en revisión»** hasta que alguien competente lo revise. **La app no diagnostica ni receta nada:** esto es para que un entrenador o fisioterapeuta, un mecánico de bicicletas y alguien de seguridad vial digan si el texto es sensato. Nada de aquí lleva datos personales.
>
> Origen: `docs/revisiones/fase-8-gimnasio.md` (sección 5) y `docs/revisiones/fase-8-bicicleta.md` (sección 5). Cuando un profesional responda, se anota abajo y se cambia el contenido de `borrador` a `revisado` (un cambio pequeño en el catálogo).

## A. Gimnasio: para un entrenador o fisioterapeuta

**Contexto en una línea:** rutina de fuerza para un principiante con estación de poleas (pila de unos 68 kg), banco inclinado, caminadora y bandas de resistencia; tres sesiones por semana (A empuje, B tirón, C pierna y core) más sesiones regenerativas; 3 series (2 las dos primeras semanas) de 8 a 15 repeticiones, descanso de 45 a 75 s, plancha de 30 a 45 s, calentamiento de 5 a 8 min. **¿Le parecen sensatas esas cifras para un principiante?**

| # | Qué revisar | Por qué lo marcamos | Su respuesta |
|---|---|---|---|
| 1 | **Fondos en banco** (con las piernas estiradas o flexionadas) | Se discute por la carga en el hombro, se hace sobre un banco inclinado (no uno plano y fijo) y hoy la app ofrece primero la variante más difícil a un principiante. La pista «bajar más de lo que tu hombro cómodamente permite» es vaga. ¿Se conserva, se empieza con rodillas flexionadas o se cambia? | |
| 2 | **Bandas ancladas en una puerta o en la estación** (press, jalón, extensión de tríceps, face pull) | El único texto de seguridad es «Revisa la banda… Asegura bien el ancla». ¿Qué ancla es segura y de qué lado abre la puerta? ¿Son aceptables dos bandas juntas como progresión? | |
| 3 | **Sentadilla con banda pisada y sobre los hombros** | Si la banda se suelta, sube hacia la cara y el cuello. ¿Se conserva? | |
| 4 | **«Sentadilla sin banco, con apoyo en una pared o ancla»** | «Ancla» es ambiguo; agarrarse de un ancla de puerta puede ser peligroso. Propuesta: dejar solo «pared». | |
| 5 | **Subidas al banco, puente apoyado y sentadilla al banco** sobre el banco inclinado | Se desconoce su altura y estabilidad. Hoy un aviso pide comprobar la capacidad del banco. ¿Basta? | |
| 6 | **Paso de carga = una placa completa** | En ejercicios chicos (elevación lateral, curl, tríceps) una placa puede ser un salto grande, y la regla de subir incluye esfuerzo 4 («duro»). ¿Conviene un paso menor o exigir esfuerzo 3? | |
| 7 | **Descanso de 45 s** en la versión corta y para ejercicios de pierna | ¿Es corto para un principiante? | |
| 8 | **Aviso de dolor fuerte** | Hoy dice «consulta a un médico o a un entrenador». Para dolor fuerte, súbito o con otro síntoma, ¿debe decir solo «a un médico»? | |
| 9 | **Molestia leve en el hombro** | En el catálogo actual todas las variantes de empuje cargan el hombro, así que no hay alternativa «sin esa zona»: salen todas «con precaución». ¿Qué ofrecería usted? | |

## B. Bicicleta: para un mecánico y para alguien de seguridad vial

**Contexto:** salida larga los sábados (unas 4 horas, mixta de calle y terreno), con lista de preparación, textos de seguridad y recordatorios de mantenimiento por kilómetros.

| # | Quién | Qué revisar | Por qué lo marcamos | Su respuesta |
|---|---|---|---|---|
| 1 | Seguridad vial | **Lluvia.** Texto actual: «Con lluvia el piso resbala y se ve menos. Con lluvia fuerte, mejor no salgas: considera dejarlo para otro día.» | La versión anterior sugería «salir en calle por un rato corto»; se quitó por poder leerse como luz verde. ¿Está bien así? | |
| 2 | Mecánico | **Intervalos de mantenimiento:** lubricar cadena cada 150 km o 4 semanas; limpiar la transmisión 400 km o 12; **frenos y llantas 300 km o 8**; revisión general 2000 km o 26 | Son puntos de partida editables, sin fuente. Para frenos y llantas la app ya dice «Revísalo antes de salir» (nunca «Al día»); falta saber cuándo cambiar pastillas y llantas por desgaste. | |
| 3 | Seguridad vial | **Lista de preparación:** «Llantas en buen estado» (vago) y «Audífonos en escucha exterior o a volumen bajo» | Muchas guías de seguridad vial desaconsejan audífonos en calle. ¿Se quita, se avisa o se deja? | |
| 4 | Entrenador | **«Si te sientes bien, adelante»** al comparar la salida con las anteriores (+20 % es el umbral) | ¿Prefiere «tú decides» y otro umbral? | |
| 5 | Entrenador | **«Lleva agua y algo fácil de comer, y bebe con regularidad desde el inicio»** (sin cifras) | ¿Es adecuado como consejo general sin sustituir indicaciones personales? | |
| 6 | Seguridad vial | **«Buen día para salir»** (solo con la casilla «Despejado» que marca la persona) | Debe leerse como cortesía, no como recomendación de clima. | |
| 7 | Dueño | **Número de emergencias:** 911 por omisión («confírmalo para tu país») | Confirmar que es el correcto. | |

## C. Qué hacer con sus respuestas

1. Anote cada respuesta en la columna y la fecha. No hace falta que usen términos técnicos.
2. Pásenos las que cambian texto o reglas; el cambio es pequeño (catálogo del gimnasio en `paquetes/habitos_dominio/lib/src/gimnasio/` y de la bici en `…/src/bici/`) y las pruebas de contenido lo vigilan.
3. Cuando todo esté revisado, el contenido pasa de `borrador` a `revisado` y la app deja de mostrar «Contenido en revisión».
