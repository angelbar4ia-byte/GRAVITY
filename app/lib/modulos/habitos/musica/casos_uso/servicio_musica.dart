/// Casos de uso de **Música** en Hábitos (Fase 8, M5; spec
/// `fase-8-musica.md` 4.7, 6.2 y 9.3): validar el enlace que se pega, guardar,
/// quitar con «Deshacer», poner primero y abrir una lista con **un toque**.
///
/// Es una capa fina sobre el puerto neutral ([RepositorioMusica]) y el abridor
/// ([AbridorDeMusica]); no tiene reloj, red ni estado propio.
///
/// **Sin historial (PM-04, CA-M-09):** [abrir] solo llama al abridor. Este
/// servicio **no** guarda qué lista se abrió, cuándo ni desde dónde; no hay
/// método que lo haga. Tampoco usa IA ni las bocinas.
library;

import 'package:habitos_dominio/habitos_dominio.dart'
    show anfitrionCrudoDeEnlace, esEnlaceDeMusica;

import '../../../../diseno/musica/tipos_musica.dart';
import '../../../../nucleo/musica/abridor_musica.dart';
import '../../../../nucleo/musica/contrato_musica.dart';
import '../../../../nucleo/musica/enlaces_musica.dart';
import '../../../../nucleo/musica/validacion_musica.dart';
import '../vistas_musica.dart';

/// El mensaje para quien pega [texto] como enlace de una lista, o `null` si el
/// enlace sirve (o si aún no escribió nada: eso lo dice el formulario).
///
/// Usa **las mismas reglas del servidor** ([validarFilaMusica]): `https`, de 10 a
/// 300 caracteres, sin espacios, sin coordenadas y de uno de los 27 anfitriones
/// de música. Un enlace de ruta o de mapa dice «Pega aquí solo listas de
/// música…». Antes de validar se quitan los parámetros de seguimiento, como al
/// guardar.
String? mensajeDelEnlaceDeMusica(String texto) {
  final t = limpiarEnlaceDeMusica(texto.trim());
  if (t.isEmpty) return null;
  try {
    validarFilaMusica({
      'id': '00000000-0000-4000-8000-000000000000',
      'nombre': 'x',
      'actividad': 'otra',
      'actividades': const ['otra'],
      'app': 'otra',
      'enlace': t,
      'orden': 1,
      'modificado_en': '2026-01-01T00:00:00Z',
    });
    return null;
  } on FilaMusicaInvalida catch (e) {
    if (e.campo != 'enlace') return null;
    var motivo = e.motivo;
    // Un `http://` de un sitio que no es de música es, ante todo, otro sitio:
    // se le dice cuáles servicios sirven en vez de pedirle solo el `https`.
    if (motivo == 'forma' && t.startsWith('http://')) {
      final h = anfitrionCrudoDeEnlace('https://${t.substring(7)}');
      if (h == null || !esEnlaceDeMusica('https://$h')) motivo = 'servicio';
    }
    return MusicaInvalida('enlace', motivo: motivo).mensaje;
  }
}

/// El mensaje de cualquier fallo al guardar o cambiar una lista: el de
/// [ErrorDeMusica] si lo es y, si no, uno genérico sin culpa ni detalles.
String mensajeDeErrorDeMusica(Object error) => error is ErrorDeMusica
    ? error.mensaje
    : 'No se pudo guardar. Puedes intentarlo otra vez.';

/// Lo que se le dice a la persona al copiar el enlace.
const textoEnlaceCopiado = 'Enlace copiado.';

class ServicioMusica {
  const ServicioMusica({required this.repositorio, required this.abridor});

  final RepositorioMusica repositorio;
  final AbridorDeMusica abridor;

  /// `false` donde no hay música (tablet pública, cuidador…): no se consulta
  /// nada.
  bool get disponible => repositorio.disponible;

  /// Ver [mensajeDelEnlaceDeMusica].
  String? mensajeDelEnlace(String texto) => mensajeDelEnlaceDeMusica(texto);

  /// El servicio del enlace («Spotify»), o `null`.
  String? servicioDelEnlace(String texto) =>
      servicioDeEnlace(limpiarEnlaceDeMusica(texto.trim()))?.nombre;

  /// Agrega (sin [id]) o cambia (con [id]) una lista con lo que escribió la
  /// persona. La primera actividad es la principal. Lanza [ErrorDeMusica] **antes**
  /// de guardar si algo no cumple.
  Future<ListaDeMusica> guardar(DatosListaMusica datos, {String? id}) =>
      repositorio.guardar(
        id: id,
        nombre: datos.nombre,
        enlace: datos.enlace,
        actividades: actividadesDeVistas(datos.actividades),
      );

  /// Quita la lista del equipo (y encola el borrado). Para el «Deshacer» se
  /// conserva [lista] y se llama a [deshacerQuitar].
  Future<void> quitar(ListaDeMusica lista) => repositorio.quitar(lista.id);

  /// El «Deshacer» de quitar: la misma lista (id y orden), de vuelta.
  Future<ListaDeMusica> deshacerQuitar(ListaDeMusica lista) =>
      repositorio.restaurar(lista);

  /// «Poner primero» en el grupo de [actividad].
  Future<void> ponerPrimero(String id, ActividadMusicaVista actividad) {
    final a = actividadDeVista(actividad);
    if (a == null) return Future.error(const MusicaListaNoExiste());
    return repositorio.ponerPrimero(id, actividad: a);
  }

  /// Abre [lista] en la app de música: **un toque, nada más**. No guarda que se
  /// abrió. Nunca lanza.
  Future<ResultadoDeAbrirMusica> abrir(ListaDeMusica lista) =>
      abridor.abrir(lista);
}
