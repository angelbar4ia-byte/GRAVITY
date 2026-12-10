# Revisión de calidad: Fase 8, presupuesto de comida simple, compras a meses, límite y conciliación, lector de PDF

Rama `claude/zen-pasteur-b0jblz`, HEAD `b10deba`, alcance `ac900c5..HEAD` (10 commits). Revisión de solo lectura: no se tocó código, migraciones ni pruebas. Las mutaciones se hicieron en copias del directorio de trabajo temporal.

## 1. Resultados de los comandos

| Comando | Resultado |
|---|---|
| `bash supabase/tests/correr.sh` | TODO PASA, 107 archivos, 7731 afirmaciones, salida 0 |
| `cd app && flutter analyze` | No issues found |
| `flutter test test/modulos/finanzas test/modulos/alimentacion test/nucleo test/revision_calidad --exclude-tags hallazgo` | 3092 pruebas pasan, salida 0 |
| CI de GitHub (Construir app) para `b10deba` | pruebas, android y windows en verde (el gancho de PDFium sí descargó y compiló en CI). Los commits `b82c705`, `13f6fae`, `fb88d3b` fallaron y se corrigieron después. |

La CI no ejecuta las pruebas SQL ni los scripts `concurrencia_*.sh`.

## 2. Veredicto corto

No encontré ningún BLOQUEANTE. Es seguro aplicar las migraciones `20261159` a `20261172` y instalar, con los hallazgos MEDIO anotados abajo (ninguno pierde dinero ni expone datos a la IA o a las bocinas). Lo que no pude verificar está en la sección 6.

## 3. Hallazgos

### BLOQUEANTE

Ninguno.

### ALTO

Ninguno.

### MEDIO

**M-1. El endurecimiento de `via = 'importacion'` prometido en D36 no se hizo, y salta el límite de tarjeta del servidor.**
- Dónde: `supabase/migrations/20261159000000_finanzas_limite_tarjeta.sql:90` (el disparador omite `via = 'importacion'`); `20261163000000_finanzas_msi_limite_tarjeta.sql:119` y `:200` (omite `via <> 'manual'` o `pagadas_al_crear > 0`); el UPDATE sobre `via`, `pagadas_al_crear`, `monto_total_centavos`, `activo` de `fin_msi` se concede en esa misma migración.
- Camino: cualquier persona con escritura en el libro (por ejemplo la pareja, desde un cliente modificado o una llamada directa a la API) inserta un gasto con `via = 'importacion'` sobre una tarjeta al límite, o crea la compra a meses como 'manual' y después hace UPDATE de `monto_total_centavos`. El servidor no lo rechaza. D36 dijo que se endurecería "en el mismo lote que el lector de PDF"; el lector ya existe y el endurecimiento no.
- Gravedad: MEDIO porque exige una persona con escritura legítima en ese libro y el límite es una ayuda, no una frontera de seguridad; el README del servidor lo admite.
- Arreglo mínimo (agente backend): migración que ligue el movimiento importado con un `fin_vinculos_estado_cuenta` real, o restrinja quién puede escribir `via = 'importacion'`, y vuelva a validar el límite en UPDATE de `fin_msi`. Mientras tanto, dejar la limitación escrita en `docs/DESPLIEGUE_NUBE.md`.

**M-2. La bandera de Papá desconectado solo calla 2 de los avisos; D36 dice que cubre todos los de su libro.**
- Dónde: la bandera solo se lee en `20261166000000_finanzas_conciliacion_avisos_papa_msi.sql:70` y en `20261168...:40`. `avisos_generar_vencimientos` (`20261102000000_avisos.sql:733-800`) une `fin_libros l ... l.activo` sin mirar el tipo ni la bandera, y `fin_avisos_destinatarios` (`:314-360`) devuelve a los albaceas del libro representado sin consultar la bandera. Tampoco la leen los avisos de cuidados (`20261124`) ni de alimentación (`20261128`).
- Camino: la dueña desconecta a Papá; su libro representado con una deuda activa sigue generando `pago_proximo`, `pago_vencido` y `limite_tarjeta` para la albacea. No lee datos de Papá que ella no pueda ver ya, pero contradice "Papá desconectado no genera nada" (D32/D36). El README (líneas ~471 y 1152) y el despliegue ("solo cubre los avisos de conciliación") lo admiten.
- Arreglo mínimo (agente backend): una condición `l.tipo <> 'representado' or flag` en cada generador, o un solo filtro dentro de `fin_avisos_destinatarios`, más una prueba por generador.

**M-3. Falta el aviso de licencia de PDFium y del contenedor de pdfrx en la pantalla de licencias.**
- Dónde: `app/lib/diseno/licencias.dart:10-14` registra solo las licencias OFL de las cinco fuentes. La app ahora incluye PDFium (Apache-2.0 con avisos de terceros BSD/MIT) y el envoltorio de pdfrx (MIT). La especificación `fase-8-finanzas-importar-estado-cuenta.md` 16.6 lo deja como pendiente.
- Camino: se distribuye un APK y un .exe con código nativo de terceros sin el texto de licencia visible. Es un incumplimiento de licencia, no un fallo de seguridad.
- Arreglo mínimo (agente plataforma o diseño): registrar los textos con `LicenseRegistry.addLicense` y una prueba que verifique que aparecen.

**M-4. El PDF es entrada hostil que pasa por código nativo (PDFium).**
- Dónde: `app/lib/modulos/finanzas/importacion_pdf/extractor_pdfrx.dart:80` (tiempo máximo de 20 s en Dart), `:102` (`on Error` general), `:144` (`loadText()` carga todo el texto de la página antes de aplicar los topes), `topes_pdf.dart:62` (escaneo de elementos activos).
- Lo que sí está bien: todo en memoria con nombre fijo `memoria`, sin contraseña, rechaza cifrados, tope 5 MiB y 30 páginas, cabecera `%PDF-`, no dibuja páginas, no escribe disco (hay prueba).
- Lo que queda: (1) el tiempo máximo no puede detener código nativo; un PDF que cuelgue a PDFium congela el hilo (riesgo R-3 ya documentado); (2) los topes de caracteres se aplican después de `loadText()`, así que la memoria se gasta antes; (3) el escaneo de `/JavaScript /JS /Launch /EmbeddedFile /XFA /RichMedia` no ve objetos comprimidos (`ObjStm`) y puede rechazar por error estados reales que lleven `/EmbeddedFile` (no verificado con PDF bancario real); (4) PDFium queda fijado en `chromium/8125` y no recibirá correcciones de seguridad sin subir `pdfrx_engine` a mano.
- Cadena de suministro (bien): el gancho de `pdfium_dart 0.4.3` (leído en `~/.pub-cache/hosted/pub.dev/pdfium_dart-0.4.3/hook/build.dart`) fija la versión en código, descarga de `github.com/bblanchon/pdfium-binaries` y verifica SHA-256 por archivo; si no coincide o falla la descarga, el build entero falla (no queda un binario sin verificar). `pdfrx_engine` está fijado exacto en `app/pubspec.yaml`.
- Arreglo mínimo (agente finanzas): política escrita de revisión de la versión de PDFium (por ejemplo, cada trimestre); decidir si el APK debe llevar PDFium aunque la función es solo de laptop (D-3); medir el consumo de memoria con un PDF de 30 páginas densas.

**M-5. Hueco de pruebas: la política de INSERT de `hogar_conexion_papa` no tiene prueba que falle.**
- Evidencia (mutación m4 en copia): hacer que la política de INSERT acepte a cualquier miembro del hogar no rompe ninguna prueba; `supabase/tests/150_*` pasó 71/71. Las pruebas de ataque solo cubren UPDATE, otro hogar y anon.
- Camino realista: una regresión permitiría que la pareja o la familiar creen la fila (cuando aún no existe) y reconecten a Papá sin el dueño.
- Arreglo mínimo (agente calidad o backend): prueba de INSERT sin fila previa hecho por una persona que no es dueña, esperando rechazo por RLS.

**M-6. La guía de despliegue dice cosas que ya no son ciertas.**
- Dónde: `docs/DESPLIEGUE_NUBE.md:113`, `:114`, `:116` afirman "La app todavía debe usar / no usa estas operaciones" para `20261165` a `20261167`, `20261168` a `20261170` y `20261171`, pero la app ya las usa. También dice que con la app vieja solo cambia el FN001 en compras con tarjeta; en realidad la app vieja también recibe las validaciones de MSI (`via` por defecto 'manual', `pagadas_al_crear` en 0) y puede dejar cuenta y deuda huérfanas si el límite la rechaza (lo que `fin_msi_crear` corrige solo cuando la app nueva lo usa). No menciona los requisitos nuevos de compilación (red hacia GitHub al compilar por primera vez o tras `flutter clean`, cadena de herramientas de C, tamaño del APK).
- Lo que sí está correcto: la lista `20261146` a `20261172`, los 14 nombres de archivo citados (verificados uno por uno, no falta ninguno), el orden "base primero, app después" y la versión de API 0.14.0 (coincide en `api/openapi.yaml`, `api/swagger/especificacion.js`, `operaciones.g.dart` y su prueba).
- Arreglo mínimo (agente arquitecto): actualizar esas frases y añadir el requisito de compilación.

### BAJO

- **B-1.** `mensajeDeFormatoNoReconocido` (`app/lib/modulos/finanzas/importacion_pdf/lector_de_pdf.dart:132-135`) pide "copia el reporte de forma", pero la pantalla lo muestra como texto no seleccionable (`pantalla_importar_estado_cuenta_pdf.dart:331`). D3 prohíbe el portapapeles para dinero; el reporte no lleva cifras, así que se puede permitir copiar solo ese reporte, o cambiar el mensaje. Agente finanzas.
- **B-2.** `fin_c_rectifica` (`20261160000000`) responde distinto (23514 frente a 23503) según el id exista en otro libro o no exista: un oráculo de existencia de ids entre libros. Necesita escritura en un libro y un UUID; casi sin valor. Agente backend.
- **B-3.** Un familiar con Papá conectado puede deducir el monto semanal sumando o quitando productos con precio propios y mirando el indicador "Cabe / Ya casi / Se pasó". Es la consecuencia aceptada en D36; se anota solo por trazabilidad.
- **B-4.** El resumen de pruebas en `supabase/README.md` conserva cifras viejas del historial (por ejemplo "104 archivos, 7419"); la cifra actual es 107 archivos y 7731 afirmaciones. Agente arquitecto.
- **B-5.** La prueba de la pantalla del PDF solo usa 900 dp y letra 2.0; no revisa 48 dp, ni los cuatro estilos, ni 360 dp, ni `textContrastGuideline`. Las pantallas de presupuesto y los diálogos de MSI sí cubren 48 dp y los cuatro estilos (la de presupuesto a 360 dp con 2.0). Agente finanzas o calidad.

## 4. Mutaciones (pruebas que deben fallar si la regla se rompe)

SQL, en copia, solo con las pruebas del tema:

| Mutación | Resultado |
|---|---|
| m1 quitar la suma exacta en `ali_vincular_lote_simple` | detectada (153 y 156) |
| m2 quitar AL001 (`p_monto_esperado`) | detectada (156) |
| m3 la baja de MSI ya no rechaza pagos vivos | detectada (152) |
| m4 INSERT de la bandera de Papá abierto a todo el hogar | **sobrevivió** (ver M-5) |
| m5 familiar sin bandera de Papá | detectada |
| m6 el menú de Papá cuenta en el modo hogar | detectada |
| m7 el generador de avisos ignora la bandera | detectada |

Dart, en copia (`mutdart`):

| Mutación | Resultado |
|---|---|
| D1 apagar el escaneo de elementos activos | detectada (1 falla) |
| D3 quitar el filtro de permiso de escritura por libro en el servicio del PDF | detectada |
| D5 quitar el prefijo personal `alimentacion.presupuesto.` de la cola | detectada (43 fallas) |
| D7 cargos del banco con `via manual` en lugar de `importacion` | detectada |
| D2, D4, D6 (tope de tamaño, señal obligatoria, confirmación de tasa) | preparadas, no ejecutadas |

## 5. Lo que revisé y está bien

- Privacidad: sin `print` ni `debugPrint` de dinero en el código nuevo (y hay pruebas estáticas, `presupuesto_d3_d6_test.dart`); la copia local del presupuesto vive en almacenamiento seguro bajo `alimentacion.copia.<persona>` y se limpia al salir, dar de baja o cambiar la tablet; las colas de presupuesto son personales (tablet y Casa excluidas); los mensajes de error del servidor que llegan a "requiere atención" son genéricos y sin cifras (FN001 no lleva montos); el reporte de forma del PDF solo lleva fichas y cuentas; los bytes del PDF no se retienen en la pantalla.
- Permisos: todas las funciones nuevas fijan `search_path`, revocan EXECUTE a public, anon y service_role, y lo conceden solo a authenticated donde corresponde; las tablas nuevas tienen RLS por libro u hogar; el presupuesto simple escribe solo por RPC; la tablet de la casa y la cuidadora no ven nada del presupuesto; la bandera de Papá sin fila equivale a desconectado y no tiene DELETE.
- Dinero: centavos enteros en todo (sin `double` en el dominio ni en la captura); libro solo-agregar (baja de MSI con contraasiento y motivo); idempotencia por ids derivados (UUID v5 de la huella SHA-256 de los campos aceptados) en el PDF, bloqueo consultivo por tarjeta en el límite y por movimiento en el cierre de compra; `ali_registrar_lote_simple` es atómico (gasto y vínculo en una transacción) y exige `p_monto_esperado`; `fin_msi_crear` es atómico.
- Licencia y suministro: PDFium se descarga con versión y SHA-256 fijos (ver M-4).

## 6. No verificado

- Nada se probó contra un Supabase real (solo el arnés local de `correr.sh`).
- No usé ningún PDF real de un banco: la tasa de falsos rechazos por elementos activos y el parser contra formatos reales quedan sin comprobar.
- No compilé `flutter build apk --release` ni Windows en este entorno; la etiqueta de pruebas `pdfium` no se ejecutó en Windows (solo vi la CI de GitHub en verde).
- Los scripts `supabase/tests/concurrencia_*.sh` no se ejecutaron; la carrera real de dos aparatos en el límite y en el cierre de compra queda cubierta solo por bloqueos consultivos leídos en el código.
- Mutaciones Dart D2, D4 y D6 no ejecutadas.
- Contraste y letra 2.0 a 360 dp: confirmé solo lo que cubren las pruebas automáticas, no a ojo en un teléfono.
- Consumo de memoria y tiempo de PDFium con un PDF hostil o muy grande.
- No revisé el contenido de `fin_personas_que_escriben` más allá de lo que ejercen las pruebas SQL.

## 7. Veredicto

Sí es seguro aplicar `20261159` a `20261172` y luego instalar la app nueva, en el orden de la guía (base primero, app después). No hay nada que pierda dinero, exponga cifras a la IA o a las bocinas, ni deje al servidor aceptar datos fuera de rol. Antes de decir "listo" conviene, en este orden: M-3 (licencia, rápido), M-6 (corregir la guía), M-5 (una prueba), y programar M-1 y M-2 como el siguiente lote de backend, porque son promesas de D36 que quedaron a medias.
