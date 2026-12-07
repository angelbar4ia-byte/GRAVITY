/// Los objetivos que crean «Bicicleta» y «Entrenamiento» (Fase 8): se ven en su
/// propia tarjeta, no como un hábito diario más.
///
/// - **«Bicicleta»**: meta mensual de salidas (`meta` + `Frecuencia.total`),
///   sin racha semanal (CA-B-11).
/// - **«Entrenamiento»**: N sesiones por semana (`Frecuencia.nPorSemana`).
///
/// Para el resto de Hábitos esas frecuencias significan «programado todos los
/// días», así que si contaran para la **racha diaria global** (y para el
/// cumplimiento por área) seis de cada siete días el área `salud` quedaría «no
/// cumplida» y una racha de 23 días pasaría a 0 (revisión B7-A1 y B7-A2).
/// Decisión del dueño (7/dic/2026): **no cuentan** para la racha diaria global,
/// igual que «Hoy» ya los esconde de la lista.
///
/// Se reconocen por lo que son (título, tipo y frecuencia) y no por su id,
/// porque quien calcula la racha no conoce a la persona.
library;

import 'package:habitos_dominio/habitos_dominio.dart';

import '../datos/modelos.dart';

/// Título del objetivo del gimnasio (`ServicioGimnasio`).
const tituloObjetivoEntrenamiento = 'Entrenamiento';

/// ¿Es el objetivo «Bicicleta» (meta mensual de salidas)?
bool esObjetivoBicicleta(ObjetivoHab o) =>
    o.titulo == ObjetivoBici.titulo &&
    o.tipo == ObjetivoBici.tipo &&
    o.frecuencia == Frecuencia.total;

/// ¿Es el objetivo «Entrenamiento» del gimnasio (N sesiones por semana)?
bool esObjetivoEntrenamiento(ObjetivoHab o) =>
    o.titulo == tituloObjetivoEntrenamiento &&
    o.area == 'salud' &&
    o.frecuencia == Frecuencia.nPorSemana;

/// ¿Cuenta este objetivo para la racha diaria global y para el cumplimiento por
/// área? `false` para «Bicicleta» y «Entrenamiento».
bool cuentaParaRachaDiaria(ObjetivoHab o) =>
    !esObjetivoBicicleta(o) && !esObjetivoEntrenamiento(o);
