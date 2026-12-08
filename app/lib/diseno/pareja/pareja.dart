/// Componentes de diseño del **modo pareja o equipo de la bici** (decisión
/// D31, 8/dic/2026).
///
/// Reciben **datos ya calculados** (tipos simples de `tipos_pareja.dart`) y
/// leen todo del tema: nunca colores fijos. Cada uno cubre los estilos del
/// sistema (Futurista, Glass y Bento en pausa), claro y oscuro, letra grande y
/// los estados de pantalla. No importan el dominio de Hábitos ni la plataforma:
/// quien arma la pantalla convierte `ModoPareja` a estos tipos.
///
/// Solo se comparte la **salida planeada** (día, hora y duración prevista),
/// con el consentimiento de las dos personas y revocable. Nunca ruta,
/// ubicación, distancia, bicicleta ni contacto: ningún tipo de aquí tiene un
/// campo para eso.
library;

export 'aviso_activar_pareja.dart';
export 'maquetas_pareja.dart';
export 'piezas_pareja.dart';
export 'salida_pareja.dart';
export 'tarjeta_modo_pareja.dart';
export 'textos_pareja.dart';
export 'tipos_pareja.dart';
