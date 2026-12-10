/// Ajustes de Finanzas › «Libro de la casa para la comida» (decisión del dueño
/// del 11/dic/2026). Las compras de la lista de comida se registran como gasto
/// de la categoría «Alimentación» (una cuenta de gasto que vive dentro de un
/// libro): lo que se elige aquí es **el libro compartido** donde se registran.
/// El dueño y la pareja lo fijan o lo cambian en cualquier momento (con
/// `ali_fijar_libro_casa`); la cuenta maestra lo ve y nada más.
///
/// Usa el servicio que deja Alimentación (`servicioLibroCasaProvider` y
/// `libroCasaProvider`, `modulos/alimentacion/alimentacion.dart`): la misma
/// fila `ali_ajustes.libro_casa_id` que lee el cierre de la compra, así las dos
/// pantallas dicen siempre lo mismo (no hay otro lector del libro en Finanzas:
/// al cambiarlo se invalida `libroCasaProvider`, el de Alimentación). Sin
/// saldos ni montos: solo nombres. Sin señal no se guarda: se avisa.
library;

import 'package:alimentacion_dominio/alimentacion_dominio.dart'
    show ErrorPresupuestoSimple;
import 'package:finanzas_dominio/finanzas_dominio.dart' show Libro;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../diseno/diseno.dart' hide TipoLibro;
import '../../../../nucleo/contratos/roles.dart';
import '../../../alimentacion/alimentacion.dart'
    show
        EstadoLibroCasa,
        LibroCasaAlimentacion,
        SituacionLibroCasa,
        libroCasaProvider,
        servicioLibroCasaProvider;
import '../../estado/proveedores.dart';
import '../comunes.dart';

/// La tarjeta de Ajustes. Se dibuja para el dueño y la pareja (y la cuenta
/// maestra, que es una pareja); no para el familiar, la cuidadora ni Casa.
class TarjetaLibroCasaAlimentacion extends ConsumerStatefulWidget {
  const TarjetaLibroCasaAlimentacion({super.key, required this.contexto});

  final ContextoFinanzas contexto;

  @override
  ConsumerState<TarjetaLibroCasaAlimentacion> createState() =>
      _TarjetaLibroCasaAlimentacionState();
}

class _TarjetaLibroCasaAlimentacionState
    extends ConsumerState<TarjetaLibroCasaAlimentacion> {
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    // Otro aparato pudo cambiarlo: al abrir Ajustes se vuelve a leer.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(libroCasaProvider);
    });
  }

  Future<void> _elegir(LibroCasaAlimentacion libro) async {
    setState(() => _guardando = true);
    String? error;
    try {
      await ref.read(servicioLibroCasaProvider).cambiar(libro.id);
      ref.invalidate(libroCasaProvider);
    } on ErrorPresupuestoSimple catch (e) {
      error = e.mensaje;
    } catch (_) {
      // Nada de la excepción: podría traer texto del servidor.
      error = 'No se pudo guardar. Revisa tu conexión e inténtalo de nuevo.';
    }
    if (!mounted) return;
    setState(() => _guardando = false);
    avisar(
      context,
      error ??
          'Listo. Las compras de comida que cierres desde ahora van a '
              '«${libro.nombre}».',
    );
  }

  String _quienesLoLlevan(Libro? l, ContextoFinanzas c) => l == null
      ? ''
      : 'Lo llevan: ${[for (final m in l.vigentes(c.hoy)) c.carga.nombreDe(m.personaId)].join(', ')}';

  @override
  Widget build(BuildContext context) {
    final c = widget.contexto;
    final situacion = ref.watch(libroCasaProvider);
    // El dueño y la pareja (no la cuenta maestra) cambian el libro: lo dice el
    // servicio de Alimentación y aquí se vuelve a exigir.
    final edita =
        (c.rol == Rol.dueno || c.rol == Rol.coadministrador) &&
        !c.esMaestra &&
        !c.soloLecturaTotal;
    return TarjetaModulo(
      key: const ValueKey('ajustes-libro-casa-alimentacion'),
      titulo: 'Libro de la casa para la comida',
      icono: Icons.shopping_basket_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Las compras de la lista de comida se registran como gasto de '
            '«Alimentación» en un libro compartido: el de la casa. Si el hogar '
            'tiene un solo libro compartido, se usa ese; si hay varios, '
            'Alimentación te pregunta al cerrar la primera compra y aquí lo '
            'puedes cambiar. Lo ya registrado se queda donde está. Quien '
            'cierra la compra necesita escribir en ese libro.',
          ),
          const SizedBox(height: 8),
          if (situacion.isLoading && !situacion.hasValue)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(
                key: ValueKey('libro-casa-cargando'),
              ),
            )
          else if (situacion.hasError && !situacion.hasValue)
            Row(
              key: const ValueKey('libro-casa-error'),
              children: [
                const Expanded(
                  child: Text(
                    'No pude leer qué libro está elegido. Revisa tu conexión.',
                  ),
                ),
                TextButton(
                  key: const ValueKey('libro-casa-reintentar'),
                  onPressed: () => ref.invalidate(libroCasaProvider),
                  child: const Text('Reintentar'),
                ),
              ],
            )
          else
            ..._contenido(situacion.requireValue, c, edita),
        ],
      ),
    );
  }

  List<Widget> _contenido(
    SituacionLibroCasa s,
    ContextoFinanzas c,
    bool edita,
  ) {
    final actual = s.estado == EstadoLibroCasa.elegido ? s.libro?.id : null;
    final texto = switch (s.estado) {
      EstadoLibroCasa.elegido => 'Libro elegido: ${s.libro!.nombre}.',
      EstadoLibroCasa.unicoSinGuardar =>
        'Todavía no hay un libro elegido: se usará «${s.libro!.nombre}», el '
            'único libro compartido, y quedará guardado al cerrar la primera '
            'compra.',
      EstadoLibroCasa.variosSinElegir =>
        'Todavía no hay un libro elegido: Alimentación te preguntará al '
            'cerrar la primera compra, o elígelo aquí.',
      EstadoLibroCasa.sinLibros =>
        'No hay un libro compartido. Crea uno en «Libros» (abajo) y vuelve '
            'aquí.',
      EstadoLibroCasa.noDisponible =>
        'El libro de la casa todavía no está activo en tu hogar.',
    };
    return [
      Text(texto, key: const ValueKey('libro-casa-actual')),
      const SizedBox(height: 4),
      for (final l in s.opciones)
        _OpcionLibro(
          key: ValueKey('libro-casa-${l.id}'),
          titulo: l.nombre,
          subtitulo: _quienesLoLlevan(
            c.libros.where((x) => x.id == l.id).firstOrNull,
            c,
          ),
          seleccionado: l.id == actual,
          onTap: !edita || !s.puedeElegir || _guardando || l.id == actual
              ? null
              : () => _elegir(l),
        ),
      if (!edita)
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Text('Solo lectura: lo cambian el dueño y la pareja.'),
        ),
    ];
  }
}

class _OpcionLibro extends StatelessWidget {
  const _OpcionLibro({
    super.key,
    required this.titulo,
    required this.subtitulo,
    required this.seleccionado,
    required this.onTap,
  });

  final String titulo;
  final String subtitulo;
  final bool seleccionado;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    minTileHeight: 48,
    selected: seleccionado,
    leading: Icon(
      seleccionado ? Icons.radio_button_checked : Icons.radio_button_unchecked,
    ),
    title: Text(titulo),
    subtitle: subtitulo.isEmpty ? null : Text(subtitulo),
    onTap: onTap,
  );
}
