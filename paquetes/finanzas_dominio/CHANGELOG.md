## Sin publicar (Fase 8: sección «Presupuesto», etapa 1 de dominio)

- `grupos_compromiso.dart`: `GrupoCompromiso` (cinco grupos: vivienda, servicios,
  suscripciones, seguros, otro; `Compromiso.grupo`, por omisión «otro»),
  `totalesPorGrupo` (cada semana, al mes promedio, en el mes real).
- `prevision.dart`: `GastoPrevisible`, `SobrePrevision`, semanas restantes,
  saldo apartado calculado, aportación (techo; el último ciclo absorbe el
  residuo), estado derivado y aviso «no alcanza», proyección de aportaciones,
  pago desde el sobre sin restar dos veces, ciclo siguiente con sobrante,
  imprevisto grande (P1 a P6 y P8).
- `imprevistos.dart`: Imprevistos al **5 %** (`Sobre.rol`, fuera de los
  recortes), promedio real de 8 semanas y sugerencia P7 (±20 %).
- `presupuesto_mes.dart`: mes real por calendario, semana que cruza dos meses
  repartida por días, ritmo del día y `planDeHoy` con `hoy` inyectado.
- `calendario_compromisos.dart`: calendario de 13 semanas.
- `conversion_reserva.dart`: conversión propuesta (sin ejecutar) de una reserva.
- `avisos_prevision.dart` y `TipoAlerta.sobreNoAlcanza` / `sobreVence`: frase
  fija sin cifras, 4 y 1 semanas antes, destinatarios = quienes escriben.
- `PartidaPlan.esImprevistos`: `proponerRecortes` y `recortesAplicables` no
  tocan Imprevistos.

## Sin publicar (Fase 8: lector de estados de cuenta en PDF, F0 y F1)

- `lib/src/estado_cuenta_pdf/`: `DocumentoDeTexto` (páginas, líneas y fragmentos
  con posición; topes de texto), normalizador de texto, analizadores estrictos
  de importe (centavos), fecha (`dd/mm` con el año del corte y `dd-MMM-aaaa` en
  español) y porcentaje (puntos base), `EstadoCuentaLeido` (lista blanca: solo
  la terminación de la cuenta), puerta de cuadre C1, C2, C3, C7 y C8, validaciones
  V1 a V3, advertencias, `ReporteDeForma`, `LectorEstadoCuenta` con lectura por
  geometría, el lector ficticio `banco_ejemplo/tarjeta@1` y `RegistroDeLectores`
  con el detector por frases ancla. Dart puro, sin librería de PDF. Ver
  `docs/specs/fase-8-finanzas-importar-estado-cuenta.md`, sección 15.

## Sin publicar (Fase 1)

- Libros de D19: `Libro`, `permisoEnLibro` (el suplente escribe solo sin albacea
  vigente, D17), `vistaDelLibro` y `DatosFinanzas`.
- **Cuadre por libro con aportaciones:** `Balance.aportacionesRecibidas` y
  `aportacionesEntregadas` (`LibroMovimientos.aportaciones`);
  `patrimonio = inicial + resultado + ajustes + recibidas - entregadas`. Una
  aportación entre libros no pasa por el resultado; su anulación se descuenta de
  su mismo lado.
- Solo `transferencia` y `pago_deuda` (y su anulación) cruzan de un libro a otro.
- `CalendarioConfig`: la regla de día inhábil es opcional y su valor por
  omisión depende del origen (ingreso: siguiente día hábil; compromiso y deuda:
  en su fecha). `Compromiso.reglaInhabil` y `Deuda.reglaInhabil`.
- Formas `cada_meses` (intervalo 2, bimestral) y varios días fijos al mes
  ({1, 11}) con siguiente día hábil.
- Grupo de deudas prioritarias (`DeudaPlan.grupoPrioritario`, `ordenGrupo`).
- `SemanaGuardada.reaperturas` y `versionDelSiguienteCierre` (`reaperturas + 1`);
  `fotoDelPlan` acepta `idPara` para ids estables.

## 0.1.0

- Primera versión (adelanto de la Fase 1): fecha y semana en lunes, equivalentes
  semanales, calendario de días hábiles, flujo con peor caso, libro de
  movimientos solo-agregar y motor del presupuesto semanal en cascada.
