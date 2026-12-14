/// Lógica pura del módulo Finanzas de GRAVITY (Dart sin Flutter).
///
/// Base: diseño de FINANZAS v23 (`docs/modulos/finanzas/`) y la
/// especificación de la Fase 1 (`docs/specs/fase-1-finanzas.md`).
///
/// - Dinero en **centavos** (`int`) con redondeo explícito ([dividirRedondeando]).
/// - Semana de **lunes a domingo** ([Semana]).
/// - Equivalentes semanales por frecuencia ([Equivalente]).
/// - Calendario de días hábiles y fechas de pago ([ajustarADiaHabil]).
/// - Vista de flujo con peor caso ([proyectarFlujo]).
/// - Libro de movimientos **solo-agregar** con anulación por contraasiento
///   ([LibroMovimientos]).
/// - Motor del presupuesto semanal y la cascada ([armarPlanSemanal],
///   [cerrarSemana]) con el grupo de deudas prioritarias.
/// - Libros personales, compartidos y representado (D19) con su permiso
///   ([permisoEnLibro]) y su vista ([vistaDelLibro]).
/// - Dispersión de ingresos con confirmación ([proponerDispersion],
///   [ingresosDelLibro], [corregirTipoDeIngreso]; Fase 8, F8-6.4).
/// - Fugas silenciosas ([analizarFugas]) y deuda buena o mala
///   ([evaluarDeuda]) con todos sus umbrales en [ParametrosFugas] (Fase 8,
///   bloque 6; solo reglas locales, D3).
/// - Tarjeta al límite ([excesoDeCompras]): una compra con tarjeta que
///   exceda lo disponible no se registra; y totales de deudas por persona y
///   libro ([totalesDeDeudas]) sobre los libros que la persona puede leer.
/// - Conciliar el libro con el estado de cuenta (Fase 8): límite disponible
///   rectificable ([rectificarLimiteDisponible]), movimientos pendientes de
///   aparecer y emparejamiento ([emparejarEstadoDeCuenta],
///   [situacionesDeLaTarjeta], [avisosDeConciliacion]); sin IA ni voz con
///   cifras (D3, D6).
/// - Lector de estados de cuenta en PDF (Fase 8, F0 y F1; Dart puro, sin
///   librería de PDF): [DocumentoDeTexto], analizadores de importe, fecha y
///   porcentaje, [EstadoCuentaLeido] (lista blanca), puerta de cuadre
///   ([cuadrarEstadoCuenta]) y [RegistroDeLectores] con la plantilla ficticia
///   «Banco Ejemplo». Nada de esto guarda el PDF ni su texto (R4 a R6).
/// - Registro de movimientos por voz (Fase 8, V1; `lib/src/voz/`): números
///   hablados, fechas, segmentador, extractor, resolutor con diccionario del
///   hogar, revisión del lote y conversación. Reglas locales: sin IA, sin red,
///   sin audio; nada retiene ni imprime la frase dictada ([InterpreteDeVoz]).
/// - Sección «Presupuesto» (Fase 8): grupos del compromiso
///   ([totalesPorGrupo]), sobres de pagos grandes ([evaluarSobre],
///   [proyectarAportaciones], [efectoDelPagoDeSobre]), Imprevistos al 5 %
///   ([montoInicialDeImprevistos]), presupuesto del mes real
///   ([presupuestoDelMes], [repartirSemanaPorMes]), plan de hoy
///   ([planDeHoy]), calendario de 13 semanas ([calendarioDeSemanas]), avisos
///   `sobre_no_alcanza` y `sobre_vence` ([avisosDePrevision]) y la conversión
///   propuesta de una reserva ([proponerConversion]).
/// - Configuración por libro ([Ingreso], [Compromiso], [Sobre], [Deuda]),
///   categorías e importador de la plantilla ([planearImportacionCategorias])
///   y seguimiento de la semana ([vistaSemana]).
library;

export 'src/ahorro.dart';
export 'src/ahorro_datos.dart';
export 'src/alertas.dart';
export 'src/avisos_app.dart';
export 'src/avisos_prevision.dart';
export 'src/calendario.dart';
export 'src/calendario_compromisos.dart';
export 'src/categorias.dart';
export 'src/cierre_ahorro.dart';
export 'src/conciliacion_datos.dart';
export 'src/conciliacion_estado.dart';
export 'src/configuracion.dart';
export 'src/conversion_reserva.dart';
export 'src/datos_finanzas.dart';
export 'src/deuda_calidad.dart';
export 'src/deudas_detalle.dart';
export 'src/dispersion.dart';
export 'src/dinero.dart';
export 'src/edicion_presupuesto.dart';
export 'src/emparejar_estado_cuenta.dart';
export 'src/estado_cuenta_pdf/analizadores.dart';
export 'src/estado_cuenta_pdf/cuadre_estado_cuenta.dart';
export 'src/estado_cuenta_pdf/documento_de_texto.dart';
export 'src/estado_cuenta_pdf/errores.dart';
export 'src/estado_cuenta_pdf/estado_cuenta_leido.dart';
export 'src/estado_cuenta_pdf/lector.dart';
export 'src/estado_cuenta_pdf/lector_banco_ejemplo.dart';
export 'src/estado_cuenta_pdf/normalizar_texto.dart';
export 'src/estado_cuenta_pdf/registro_de_lectores.dart';
export 'src/estado_cuenta_pdf/reporte_de_forma.dart';
export 'src/estado_cuenta_pdf/validaciones_estado_cuenta.dart';
export 'src/estrategias_deuda.dart';
export 'src/fecha.dart';
export 'src/flujo.dart';
export 'src/frecuencia.dart';
export 'src/fugas.dart';
export 'src/grupos_compromiso.dart';
export 'src/imprevistos.dart';
export 'src/indicadores.dart';
export 'src/libro.dart';
export 'src/libros.dart';
export 'src/limite_disponible_estado.dart';
export 'src/limite_tarjeta.dart';
export 'src/motivo.dart';
export 'src/parametros_fugas.dart';
export 'src/plan_guardado.dart';
export 'src/presupuesto.dart';
export 'src/presupuesto_mes.dart';
export 'src/prevision.dart';
export 'src/proyeccion_deuda.dart';
export 'src/reportes.dart';
export 'src/resumen_cuidado.dart';
export 'src/semana.dart';
export 'src/seguimiento.dart';
export 'src/tarjetas.dart';
export 'src/totales_deuda.dart';
export 'src/totales_por_tipo.dart';
export 'src/voz/alias.dart';
export 'src/voz/contexto_de_voz.dart';
export 'src/voz/conversacion.dart';
export 'src/voz/errores_voz.dart';
export 'src/voz/extractor.dart';
export 'src/voz/fechas_habladas.dart';
export 'src/voz/frases_fijas.dart';
export 'src/voz/interprete.dart';
export 'src/voz/lexico.dart';
export 'src/voz/modelos_voz.dart';
export 'src/voz/numeros_hablados.dart';
export 'src/voz/preguntas.dart';
export 'src/voz/resolutor.dart';
export 'src/voz/revision_de_lote.dart';
export 'src/voz/segmentador.dart';
export 'src/voz/tokens_voz.dart';
export 'src/voz/traspasos_voz.dart';
