/// Ajustes de Finanzas › «Libro de la casa para la comida» (decisión del dueño
/// del 11/dic/2026). Las compras de la lista de comida se registran como gasto
/// de la categoría «Alimentación» (una cuenta de gasto que vive dentro de un
/// libro): lo que se elige aquí es **el libro compartido** donde se registran.
/// Solo el dueño lo cambia; la pareja y la cuenta maestra lo ven.
///
/// Sin saldos ni montos: solo nombres de libros y de personas.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart' show Libro, TipoLibro;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../diseno/diseno.dart' hide TipoLibro;
import '../../../../nucleo/contratos/roles.dart';
import '../../estado/proveedores.dart';
import '../../estado/proveedores_libro_casa.dart';
import '../comunes.dart';

/// Los libros que se pueden elegir: compartidos, vigentes (no archivados) y
/// donde la persona escribe (quien cierra la compra tiene que poder escribir
/// en él). Ordenados por nombre.
List<Libro> librosElegiblesParaLaCasa(ContextoFinanzas c) {
  final l = [
    for (final libro in c.libros)
      if (libro.tipo == TipoLibro.compartido &&
          !libro.archivado &&
          c.permisoEn(libro).escribir)
        libro,
  ]..sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()));
  return l;
}

/// La tarjeta de Ajustes. No se dibuja para quien no ve Alimentación de la
/// casa (familiar, cuidadora, Casa).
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
      if (mounted) ref.read(libroCasaAlimentacionProvider.notifier).refrescar();
    });
  }

  Future<void> _elegir(String? libroId, String nombre) async {
    setState(() => _guardando = true);
    final ok = await intentar(
      context,
      () => ref.read(libroCasaAlimentacionProvider.notifier).fijar(libroId),
    );
    if (!mounted) return;
    setState(() => _guardando = false);
    if (ok) {
      avisar(
        context,
        libroId == null
            ? 'Listo. Alimentación te preguntará el libro al cerrar la '
                  'próxima compra.'
            : 'Listo. Las compras de comida que cierres desde ahora van a '
                  '«$nombre».',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.contexto;
    final elegido = ref.watch(libroCasaAlimentacionProvider);
    // Solo el dueño (no la cuenta maestra) cambia el libro; la pareja y la
    // cuenta maestra lo ven (la política del servidor les deja leerlo).
    final edita = c.rol == Rol.dueno && !c.esMaestra && !c.soloLecturaTotal;
    final libros = librosElegiblesParaLaCasa(c);
    final id = elegido.value;
    final actual = id == null
        ? null
        : c.libros.where((l) => l.id == id).firstOrNull;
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
            'puedes cambiar. Quien cierra la compra necesita escribir en ese '
            'libro.',
          ),
          const SizedBox(height: 8),
          if (elegido.isLoading && !elegido.hasValue)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(
                key: ValueKey('libro-casa-cargando'),
              ),
            )
          else if (elegido.hasError && !elegido.hasValue)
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
                  onPressed: () => ref
                      .read(libroCasaAlimentacionProvider.notifier)
                      .refrescar(),
                  child: const Text('Reintentar'),
                ),
              ],
            )
          else ...[
            Text(
              id == null
                  ? 'Todavía no hay un libro elegido.'
                  : actual == null
                  ? 'El libro elegido ya no está disponible para ti: elige '
                        'otro.'
                  : 'Libro elegido: ${actual.nombre}.',
              key: const ValueKey('libro-casa-actual'),
            ),
            const SizedBox(height: 4),
            if (libros.isEmpty)
              const Text(
                key: ValueKey('libro-casa-sin-libros'),
                'No hay un libro compartido donde escribas. Crea uno en '
                '«Libros» (abajo) y vuelve aquí.',
              )
            else
              for (final l in libros)
                _OpcionLibro(
                  key: ValueKey('libro-casa-${l.id}'),
                  titulo: l.nombre,
                  subtitulo:
                      'Lo llevan: ${[for (final m in l.vigentes(c.hoy)) c.carga.nombreDe(m.personaId)].join(', ')}',
                  seleccionado: l.id == id,
                  onTap: !edita || _guardando || l.id == id
                      ? null
                      : () => _elegir(l.id, l.nombre),
                ),
            if (id != null)
              _OpcionLibro(
                key: const ValueKey('libro-casa-ninguno'),
                titulo: 'Sin elegir',
                subtitulo: 'Alimentación te pregunta al cerrar la compra.',
                seleccionado: false,
                onTap: !edita || _guardando
                    ? null
                    : () => _elegir(null, 'Sin elegir'),
              ),
            if (!edita)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('Solo lectura: lo cambia el dueño.'),
              ),
          ],
        ],
      ),
    );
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
    subtitle: Text(subtitulo),
    onTap: onTap,
  );
}
