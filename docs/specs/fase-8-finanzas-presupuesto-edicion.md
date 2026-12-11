# Finanzas · editar y dar de baja el presupuesto, aplicar recortes y avisos de partida

Decisión del dueño (11/dic/2026), a partir de `docs/revisiones/fase-8-finanzas-pantallas-vs-diseno.md`
(partes A, la mitad de «editar y dar de baja», y C). Solo laptop (D4); lo administra quien
`puedeAdministrar` el libro (RLS: `fin_puede(libro_id, 'administrar')`).

## 1. Respuesta corta sobre la base de datos

**No hace falta migración ni RPC nueva.** Se comprobó en `20261021000000_finanzas_mvp1.sql`:

- `fin_compromisos`, `fin_ingresos`, `fin_vigencias_ingreso` y `fin_sobres` tienen políticas de
  `UPDATE` para quien administra y el privilegio `update` por columna sobre `hasta`, `activo`,
  `monto_*`, calendario, categoría y prioridad. Las columnas fijas (`id`, `hogar_id`, `libro_id`,
  `ingreso_id`) las protege el disparador `fin_columnas_fijas`.
- No existe `DELETE` sobre esas tablas y no se necesita: **la baja cierra la vigencia**
  (`hasta` en compromisos y vigencias de ingreso; `activo = false` en sobres, que no tienen fecha de
  fin). El historial, los movimientos y las fotos de las semanas ya activadas no se tocan.
- `fin_compromisos_hasta` exige `hasta >= desde`: si el compromiso nunca llegó a regir, se cierra en su
  propio `desde` y queda inactivo (`compromisoDadoDeBaja`, `Ingreso.conBaja`).

## 2. Lo construido

Dominio (`paquetes/finanzas_dominio/lib/src/edicion_presupuesto.dart`, `configuracion.dart`, `avisos_app.dart`):

- `ultimoDiaDeBaja(semana, semanaActivada)`: con la semana de hoy **activada** rige desde la siguiente
  (su plan es una foto); sin activar, desde esta.
- `estadoDeCompromiso` / `estadoDeIngreso` → vigente, termina pronto, pausado, de baja.
- `compromisoPausado/Reanudado/DadoDeBaja`, `Ingreso.conBaja`, `conVigenciaCorregida`, `reanudar`,
  `Compromiso.copiar`, `Sobre.copiar`.
- `recortesAplicables(propuesta, sobres)`: solo sobres activos y no protegidos; nunca por debajo del
  piso mínimo; lo demás queda «a mano».
- `tipoAvisoDePartida` y `avisosPorEmitir`: `partida_80` (umbral ámbar de los ajustes, 80 % por
  omisión) y `partida_100`, uno por partida y semana (el más alto), solo sobres semanales.

Servicio (`ServicioFinanzas`): `editarCompromiso`, `pausar/reanudar/darDeBajaCompromiso`,
`editarIngreso`, `corregirIngreso`, `pausar/reanudar/darDeBajaIngreso`, `activarSobre`,
`aplicarRecortes` (todo o nada, revisa que el sobre no haya cambiado) y `deshacerRecortes`.
Los errores del servidor se traducen a español sin códigos (`42501` → «No tienes permiso…»).

Pantallas (laptop): filas de compromisos y sobres tocables; diálogos con **Pausar / Reanudar / Dar de
baja** (la baja pide una confirmación); ficha de ingreso con **Editar** (nombre, tipo, certeza y
corrección del neto y del calendario; un cambio real de sueldo sigue siendo «Cambiar neto»);
Revisión semanal con **Aplicar los recortes a los sobres** (una confirmación) y **Deshacer** por botón.

## 3. Avisos de partida: privacidad

El aviso `partida_80` / `partida_100` lleva la **frase fija del catálogo** («Una categoría se acerca a
su límite» / «Revisa una categoría»): sin cifras ni nombre de categoría. Objeto `libro`; clave
`partida_80:<libro>-<partida>:<lunes>` (solo ids y fecha). Nada de dinero va a la IA ni a la
notificación (D3, D20).

## 4. Criterios de aceptación y pruebas

| Criterio | Prueba |
|---|---|
| El 80 % y el 100 % emiten su aviso, solo el más alto, sin cifras en la clave | `paquetes/finanzas_dominio/test/avisos_app_test.dart` |
| Baja, pausa, reanudación, recortes y piso mínimo | `paquetes/finanzas_dominio/test/edicion_presupuesto_test.dart` |
| El servicio edita, pausa, da de baja, no toca el libro, rechaza en español y respeta el rol | `app/test/modulos/finanzas/presupuesto_edicion_test.dart` (grupo «servicio») |
| Filas tocables, confirmación de la baja, edición, botones de 48 dp, Aplicar y Deshacer | mismo archivo (grupo «laptop») |

## 5. Propuesta (no implementada) para una versión posterior

Hoy `aplicarRecortes` guarda sobre por sobre desde la app y, si uno falla, devuelve los anteriores. Si
se quiere atomicidad en el servidor, la propuesta exacta es:

- **RPC** `public.fin_aplicar_recortes(p_libro uuid, p_cambios jsonb) returns integer` (`security
  invoker`, `set search_path = ''`), donde `p_cambios` es `[{"sobre_id": uuid, "monto_anterior": int,
  "monto_nuevo": int}]`.
- Exige `fin_puede(p_libro, 'administrar')` (42501 si no); cada sobre debe ser del libro, estar activo,
  no protegido, con `monto_semanal_centavos = monto_anterior` (si no, 40001 «cambió») y
  `piso_minimo_centavos <= monto_nuevo < monto_anterior` (22023 si no). Todo en una transacción;
  devuelve cuántos sobres cambió. No escribe en el libro de movimientos.
- **RLS:** igual que `fin_sobres_editar`; `revoke all … from public, anon; grant execute … to authenticated`.
- **Pruebas SQL:** (1) quien solo lee recibe 42501; (2) todo o nada si uno viola el piso; (3) un
  monto anterior desfasado da 40001 y no cambia nada; (4) un sobre protegido o de otro libro da 22023;
  (5) el libro de movimientos queda igual.

## 6. Fuera de alcance

Los sobres de previsión (5.6 ter), el calendario de 13 semanas, la partida de Imprevistos y la sección
«Presupuesto» como centro de mando (partes A completa y B del informe) esperan decisión del dueño.
