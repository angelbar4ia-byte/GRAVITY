/// Maquetas del módulo **Música**: cada pantalla armada **solo con los
/// componentes de diseño** y datos de ejemplo inventados. El agente de Hábitos
/// las usa como guía de composición y las pruebas las miden (estilos, claro y
/// oscuro, letra al doble, 48 dp). No hay lógica: los toques no hacen nada.
///
/// El botón «Música» grande (bici y gimnasio, en movimiento) usa la
/// personalidad **Sport**; las demás, la calma de Hábitos. Los nombres de las
/// listas, los servicios y las actividades son inventados.
library;

import 'package:flutter/material.dart';

import '../../nucleo/contratos/roles.dart';
import '../personalidad_modulo.dart';
import '../tema_modulo.dart';
import '../valores_diseno.dart';
import 'boton_musica.dart';
import 'formulario_lista.dart';
import 'hoja_musica_para.dart';
import 'pantalla_musica.dart';
import 'textos_musica.dart';
import 'tipos_musica.dart';

/// Las pantallas de Música (M1 a M5 de la especificación).
enum PantallaMaquetaMusica {
  m1Musica('M1 · Música', false),
  m1NoSePudoAbrir('M1 · Música: no se pudo abrir', false),
  m1Vacia('M1 · Música sin listas', false),
  m1Estados('M1 · Música: cargando, sin conexión y error', false),
  m2Agregar('M2 · Agregar una lista', false),
  m2Editar('M2 · Editar una lista, con avisos', false),
  m2Guardando('M2 · Guardando sin conexión', false),
  m3MusicaPara('M3 · Música para cocinar', false),
  m3Estados('M3 · Música para…, sin listas y en estados', false),
  m5Compacto('M5 · Botón «Música» compacto', false),
  m5Grande('M5 · Botón «Música» grande (bici y gimnasio)', true),
  m5Estados('M5 · Botón «Música»: sin lista y otros estados', false);

  const PantallaMaquetaMusica(this.titulo, this.sport);

  final String titulo;

  /// Usa la personalidad Sport (pantallas en movimiento).
  final bool sport;
}

/// Una pantalla de maqueta con su personalidad y datos de ejemplo.
class MaquetaMusica extends StatelessWidget {
  const MaquetaMusica({super.key, required this.pantalla});

  final PantallaMaquetaMusica pantalla;

  @override
  Widget build(BuildContext context) {
    final cuerpo = switch (pantalla) {
      PantallaMaquetaMusica.m1Musica => const _M1Musica(),
      PantallaMaquetaMusica.m1NoSePudoAbrir => const _M1NoSePudoAbrir(),
      PantallaMaquetaMusica.m1Vacia => const _M1Vacia(),
      PantallaMaquetaMusica.m1Estados => const _M1Estados(),
      PantallaMaquetaMusica.m2Agregar => const _M2Agregar(),
      PantallaMaquetaMusica.m2Editar => const _M2Editar(),
      PantallaMaquetaMusica.m2Guardando => const _M2Guardando(),
      PantallaMaquetaMusica.m3MusicaPara => const _M3MusicaPara(),
      PantallaMaquetaMusica.m3Estados => const _M3Estados(),
      PantallaMaquetaMusica.m5Compacto => const _M5Compacto(),
      PantallaMaquetaMusica.m5Grande => const _M5Grande(),
      PantallaMaquetaMusica.m5Estados => const _M5Estados(),
    };
    return TemaModulo(
      modulo: Modulo.habitos,
      submodulo: pantalla.sport ? Submodulo.bici : null,
      child: Builder(
        builder: (context) {
          final v = ValoresDiseno.de(context);
          return ColoredBox(
            color: v.fondo,
            child: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(pantalla.titulo, style: v.titulo(tamano: 22)),
                    ),
                    SizedBox(height: v.espacio * 2),
                    cuerpo,
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// --- Datos de ejemplo (inventados) -------------------------------------------

const _rodada = ListaMusicaVista(
  id: 'lista-rodada',
  nombre: 'Rodada larga',
  servicioTexto: 'Spotify',
  actividades: [ActividadMusicaVista.bicicleta],
);
const _pesas = ListaMusicaVista(
  id: 'lista-pesas',
  nombre: 'Pesas',
  servicioTexto: 'YouTube Music',
  actividades: [ActividadMusicaVista.fuerza],
);
const _cocinaTranquila = ListaMusicaVista(
  id: 'lista-cocina',
  nombre: 'Cocina tranquila',
  servicioTexto: 'Amazon Music',
  actividades: [ActividadMusicaVista.cocinar, ActividadMusicaVista.leer],
);
const _domingo = ListaMusicaVista(
  id: 'lista-domingo',
  nombre: 'Domingo',
  servicioTexto: 'Amazon Music',
  actividades: [ActividadMusicaVista.cocinar],
);
const _paraOrar = ListaMusicaVista(
  id: 'lista-orar',
  nombre: 'Para orar',
  servicioTexto: 'Spotify',
  actividades: [ActividadMusicaVista.devocional],
);
const _calma = ListaMusicaVista(
  id: 'lista-calma',
  nombre: 'Calma',
  servicioTexto: 'Spotify',
  actividades: [
    ActividadMusicaVista.descansar,
    ActividadMusicaVista.devocional,
  ],
);

const _grupos = [
  GrupoMusicaVista(
    actividad: ActividadMusicaVista.bicicleta,
    listas: [_rodada],
  ),
  GrupoMusicaVista(actividad: ActividadMusicaVista.fuerza, listas: [_pesas]),
  GrupoMusicaVista(
    actividad: ActividadMusicaVista.cocinar,
    listas: [_cocinaTranquila, _domingo],
  ),
  GrupoMusicaVista(
    actividad: ActividadMusicaVista.leer,
    listas: [_cocinaTranquila],
  ),
  GrupoMusicaVista(
    actividad: ActividadMusicaVista.devocional,
    listas: [_paraOrar, _calma],
  ),
  GrupoMusicaVista(actividad: ActividadMusicaVista.trabajar),
];

/// Validador de ejemplo: solo acepta dos servicios inventados de la maqueta.
/// La pantalla real usa el del dominio de Hábitos.
String? _validarDeEjemplo(String t) =>
    t.startsWith('https://') &&
        (t.contains('open.spotify.example') ||
            t.contains('music.amazon.example'))
    ? null
    : TextosMusica.soloListasDeMusica;

String? _servicioDeEjemplo(String t) => t.contains('open.spotify.example')
    ? 'Spotify'
    : t.contains('music.amazon.example')
    ? 'Amazon Music'
    : null;

class _M1Musica extends StatelessWidget {
  const _M1Musica();

  @override
  Widget build(BuildContext context) => ListaMusicaPorActividad(
    grupos: _grupos,
    alAbrir: (_) {},
    alEditar: (_) {},
    alPonerPrimero: (_, _) {},
    alQuitar: (_) {},
    alAgregar: (_) {},
  );
}

class _M1NoSePudoAbrir extends StatelessWidget {
  const _M1NoSePudoAbrir();

  @override
  Widget build(BuildContext context) => ListaMusicaPorActividad(
    grupos: const [
      GrupoMusicaVista(
        actividad: ActividadMusicaVista.cocinar,
        listas: [_cocinaTranquila, _domingo],
      ),
    ],
    idNoSePudoAbrir: 'lista-cocina',
    mostrarIntroduccion: false,
    alAbrir: (_) {},
    alEditar: (_) {},
    alPonerPrimero: (_, _) {},
    alQuitar: (_) {},
    alCopiarEnlace: (_) {},
    alAgregar: (_) {},
  );
}

class _M1Vacia extends StatelessWidget {
  const _M1Vacia();

  @override
  Widget build(BuildContext context) => ListaMusicaPorActividad(
    grupos: const [],
    estado: EstadoVistaMusica.vacio,
    alAgregar: (_) {},
  );
}

class _M1Estados extends StatelessWidget {
  const _M1Estados();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const ListaMusicaPorActividad(
        grupos: [],
        estado: EstadoVistaMusica.cargando,
        mostrarIntroduccion: false,
      ),
      const SizedBox(height: 16),
      ListaMusicaPorActividad(
        grupos: const [
          GrupoMusicaVista(
            actividad: ActividadMusicaVista.cocinar,
            listas: [_domingo],
          ),
        ],
        estado: EstadoVistaMusica.sinConexion,
        mostrarIntroduccion: false,
        alAbrir: (_) {},
        alAgregar: (_) {},
      ),
      const SizedBox(height: 16),
      ListaMusicaPorActividad(
        grupos: const [],
        estado: EstadoVistaMusica.error,
        mostrarIntroduccion: false,
        alReintentar: () {},
      ),
    ],
  );
}

/// La hoja de un formulario, dibujada de corrido (en la app va en una hoja
/// modal o en un panel de la laptop).
class _HojaDeCorrido extends StatelessWidget {
  const _HojaDeCorrido({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: v.panel,
        border: Border.all(color: v.borde, width: v.grosorBorde),
        borderRadius: BorderRadius.circular(v.radioGrande),
      ),
      child: Padding(padding: EdgeInsets.all(v.espacio * 2), child: child),
    );
  }
}

class _M2Agregar extends StatelessWidget {
  const _M2Agregar();

  @override
  Widget build(BuildContext context) => _HojaDeCorrido(
    child: FormularioListaMusica(
      actividadesIniciales: const [ActividadMusicaVista.cocinar],
      validarEnlace: _validarDeEjemplo,
      servicioDeEnlace: _servicioDeEjemplo,
      alGuardar: (_) {},
      alCancelar: () {},
    ),
  );
}

class _M2Editar extends StatelessWidget {
  const _M2Editar();

  @override
  Widget build(BuildContext context) => _HojaDeCorrido(
    child: FormularioListaMusica(
      edicion: true,
      nombreInicial: 'Cocina tranquila',
      enlaceInicial: 'https://ruta.example/mapa/12345',
      actividadesIniciales: const [
        ActividadMusicaVista.cocinar,
        ActividadMusicaVista.leer,
      ],
      validarEnlace: _validarDeEjemplo,
      servicioDeEnlace: _servicioDeEjemplo,
      errorAlGuardar: 'Ya tienes 20 listas para esto; quita una.',
      alGuardar: (_) {},
      alCancelar: () {},
    ),
  );
}

class _M2Guardando extends StatelessWidget {
  const _M2Guardando();

  @override
  Widget build(BuildContext context) => _HojaDeCorrido(
    child: FormularioListaMusica(
      nombreInicial: 'Domingo',
      enlaceInicial: 'https://music.amazon.example/playlists/abc123',
      actividadesIniciales: const [ActividadMusicaVista.cocinar],
      validarEnlace: _validarDeEjemplo,
      servicioDeEnlace: _servicioDeEjemplo,
      guardando: true,
      sinConexion: true,
      alGuardar: (_) {},
      alCancelar: () {},
    ),
  );
}

class _M3MusicaPara extends StatelessWidget {
  const _M3MusicaPara();

  @override
  Widget build(BuildContext context) => HojaMusica(
    child: HojaMusicaPara(
      actividad: ActividadMusicaVista.cocinar,
      listas: const [_cocinaTranquila, _domingo],
      alAbrir: (_) {},
      alAgregar: () {},
      alCerrar: () {},
    ),
  );
}

class _M3Estados extends StatelessWidget {
  const _M3Estados();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _HojaDeCorrido(
        child: HojaMusicaPara(
          actividad: ActividadMusicaVista.trabajar,
          listas: const [],
          alAgregar: () {},
        ),
      ),
      const SizedBox(height: 16),
      const _HojaDeCorrido(
        child: HojaMusicaPara(
          actividad: ActividadMusicaVista.leer,
          listas: [],
          estado: EstadoVistaMusica.cargando,
        ),
      ),
      const SizedBox(height: 16),
      _HojaDeCorrido(
        child: HojaMusicaPara(
          actividad: ActividadMusicaVista.leer,
          listas: const [],
          estado: EstadoVistaMusica.error,
          alReintentar: () {},
        ),
      ),
      const SizedBox(height: 16),
      _HojaDeCorrido(
        child: HojaMusicaPara(
          actividad: ActividadMusicaVista.cocinar,
          listas: const [_cocinaTranquila, _domingo],
          estado: EstadoVistaMusica.sinConexion,
          idNoSePudoAbrir: 'lista-domingo',
          alAbrir: (_) {},
          alCopiarEnlace: () {},
        ),
      ),
    ],
  );
}

/// Una pantalla de ejemplo (una receta) con el botón compacto de 48 dp.
class _M5Compacto extends StatelessWidget {
  const _M5Compacto();

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Cocinar: sopa de verduras',
          style: v.lectura(
            tamano: 16,
            peso: FontWeight.w700,
            color: v.textoFuerte,
          ),
        ),
        SizedBox(height: v.espacio * 1.5),
        BotonMusica(
          estado: EstadoBotonMusica.conLista,
          actividad: ActividadMusicaVista.cocinar,
          nombreDeLaLista: 'Cocina tranquila',
          servicioTexto: 'Amazon Music',
          hayMasListas: true,
          alAbrir: () {},
          alElegirOtra: () {},
        ),
        SizedBox(height: v.espacio * 2),
        Text(
          'Leer: Salmos',
          style: v.lectura(
            tamano: 16,
            peso: FontWeight.w700,
            color: v.textoFuerte,
          ),
        ),
        SizedBox(height: v.espacio * 1.5),
        BotonMusica(
          estado: EstadoBotonMusica.conLista,
          actividad: ActividadMusicaVista.leer,
          nombreDeLaLista: 'Cocina tranquila',
          servicioTexto: 'Amazon Music',
          alAbrir: () {},
        ),
      ],
    );
  }
}

/// El botón grande de 64 dp de la bici y del gimnasio, con la personalidad
/// Sport (alto contraste).
class _M5Grande extends StatelessWidget {
  const _M5Grande();

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Planear la salida',
          style: v.lectura(
            tamano: 16,
            peso: FontWeight.w700,
            color: v.textoFuerte,
          ),
        ),
        SizedBox(height: v.espacio * 1.5),
        BotonMusica(
          estado: EstadoBotonMusica.conLista,
          actividad: ActividadMusicaVista.bicicleta,
          nombreDeLaLista: 'Rodada larga',
          servicioTexto: 'Spotify',
          tamano: TamanoBotonMusica.grande,
          alAbrir: () {},
        ),
        SizedBox(height: v.espacio * 3),
        Text(
          'Sesión de hoy',
          style: v.lectura(
            tamano: 16,
            peso: FontWeight.w700,
            color: v.textoFuerte,
          ),
        ),
        SizedBox(height: v.espacio * 1.5),
        BotonMusica(
          estado: EstadoBotonMusica.conLista,
          actividad: ActividadMusicaVista.fuerza,
          nombreDeLaLista: 'Pesas',
          servicioTexto: 'YouTube Music',
          tamano: TamanoBotonMusica.grande,
          hayMasListas: true,
          alAbrir: () {},
          alElegirOtra: () {},
        ),
      ],
    );
  }
}

class _M5Estados extends StatelessWidget {
  const _M5Estados();

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    Widget rotulo(String t) => Padding(
      padding: EdgeInsets.only(top: v.espacio * 2.5, bottom: v.espacio),
      child: Text(t, style: v.etiquetaPanel()),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        rotulo('SIN LISTA DE ESA ACTIVIDAD'),
        BotonMusica(
          estado: EstadoBotonMusica.sinLista,
          actividad: ActividadMusicaVista.trabajar,
          alAgregar: () {},
        ),
        rotulo('NO SE PUDO ABRIR'),
        BotonMusica(
          estado: EstadoBotonMusica.noSePudoAbrir,
          actividad: ActividadMusicaVista.cocinar,
          nombreDeLaLista: 'Cocina tranquila',
          servicioTexto: 'Amazon Music',
          alAbrir: () {},
          alCopiarEnlace: () {},
        ),
        rotulo('CARGANDO'),
        const BotonMusica(
          estado: EstadoBotonMusica.cargando,
          actividad: ActividadMusicaVista.leer,
        ),
        rotulo('ERROR'),
        BotonMusica(
          estado: EstadoBotonMusica.error,
          actividad: ActividadMusicaVista.leer,
          alReintentar: () {},
        ),
        rotulo('OCULTO (SIN HÁBITOS O SIN PERMISO): NO SE DIBUJA NADA'),
        const BotonMusica(
          estado: EstadoBotonMusica.oculto,
          actividad: ActividadMusicaVista.leer,
        ),
      ],
    );
  }
}
