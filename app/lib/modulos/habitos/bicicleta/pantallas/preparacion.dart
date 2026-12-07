/// B3 · Preparación (4.2, CA-B-13): la lista del viernes en la noche y la de
/// antes de salir. Marcar es un toque y se deshace; **un punto sin marcar no
/// bloquea nada**. La persona apaga puntos del catálogo y agrega hasta 10 propios
/// de 60 caracteres. El contenido nace `borrador` («Contenido en revisión»).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitos_dominio/habitos_dominio.dart' as dom;

import '../../../../app/bicicleta/acceso_bicicleta.dart';
import '../../../../diseno/bici/bici.dart' as ui;
import '../../../../diseno/valores_diseno.dart';
import '../casos_uso/servicio_bicicleta.dart';
import '../datos/modelos_bici.dart';
import '../estado/proveedores_bici.dart';
import 'comun_bici.dart';
import 'textos_habitos_bici.dart';
import 'vistas_bici.dart';

/// Las marcas de la salida del [sabado] para un momento.
final marcasPrepProvider =
    FutureProvider.family<Set<String>, (DateTime, dom.MomentoPreparacion)>((
      ref,
      clave,
    ) async {
      ref.watch(versionBiciProvider);
      final s = ref.watch(servicioBicicletaProvider);
      if (s == null) return <String>{};
      return s.marcasDe(clave.$1, clave.$2);
    });

class PantallaPreparacion extends ConsumerWidget {
  const PantallaPreparacion({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servicio = ref.watch(servicioBicicletaProvider);
    return MarcoBici(
      destino: DestinoBici.preparacion,
      cuerpo: servicio == null
          ? const SinPersonaBici()
          : vistaAsincronaBici<DatosBici?>(
              ref.watch(datosBiciProvider),
              alReintentar: () => ref.invalidate(datosBiciProvider),
              listo: (d) => d == null
                  ? const SinPersonaBici()
                  : vistaAsincronaBici<PlanSalida?>(
                      ref.watch(planSalidaProvider),
                      alReintentar: () => ref.invalidate(planSalidaProvider),
                      listo: (p) => p == null
                          ? const SinPersonaBici()
                          : _Cuerpo(datos: d, plan: p, servicio: servicio),
                    ),
            ),
    );
  }
}

class _Cuerpo extends ConsumerStatefulWidget {
  const _Cuerpo({
    required this.datos,
    required this.plan,
    required this.servicio,
  });

  final DatosBici datos;
  final PlanSalida plan;
  final ServicioBicicleta servicio;

  @override
  ConsumerState<_Cuerpo> createState() => _EstadoCuerpo();
}

class _EstadoCuerpo extends ConsumerState<_Cuerpo> {
  late dom.MomentoPreparacion _momento = widget.servicio.hoy.weekday ==
          DateTime.saturday
      ? dom.MomentoPreparacion.antesDeSalir
      : dom.MomentoPreparacion.viernes;

  Future<void> _cambiar(String id) async {
    try {
      await widget.servicio.alternar(widget.plan.fecha, _momento, id);
    } on Exception {
      if (mounted) avisarBici(context, TextosHabitosBici.noSePudoGuardar);
      return;
    }
    if (mounted) recargarBici(ref);
  }

  Future<void> _editar() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => _EditorLista(
        datos: widget.datos,
        servicio: widget.servicio,
        alCambiar: () {
          if (mounted) recargarBici(ref);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final s = widget.servicio;
    final p = widget.plan;
    final puntos = s.puntos(widget.datos, _momento, superficie: p.superficie);
    final marcas = ref
        .watch(marcasPrepProvider((p.fecha, _momento)))
        .maybeWhen(data: (m) => m, orElse: () => const <String>{});
    final toca = [
      for (final e in s.mantenimientoDe(widget.datos))
        if (e.estado == dom.EstadoTarea.toca) nombreTarea(e.tarea),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SegmentedButton<dom.MomentoPreparacion>(
          key: const ValueKey('bici-momento'),
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(
              value: dom.MomentoPreparacion.viernes,
              label: Text(TextosHabitosBici.momentoViernes),
            ),
            ButtonSegment(
              value: dom.MomentoPreparacion.antesDeSalir,
              label: Text(TextosHabitosBici.momentoAntes),
            ),
          ],
          selected: {_momento},
          onSelectionChanged: (x) => setState(() => _momento = x.first),
        ),
        SizedBox(height: v.espacio * 1.5),
        ui.ListaPreparacion(
          momento: momentoPrepVista(_momento),
          puntos: [
            for (final pt in puntos)
              ui.PuntoPreparacionVista(
                id: pt.id,
                texto: pt.texto,
                marcado: marcas.contains(pt.id),
                ambito: ambitoVista(pt.aplicaA),
                propio: pt.propio,
              ),
          ],
          alCambiar: (id, _) => _cambiar(id),
          alListo: () => context.go(DestinoBici.hoy.ruta),
          alEditar: _editar,
          mostrarGuia: _momento == dom.MomentoPreparacion.viernes,
        ),
        if (_momento == dom.MomentoPreparacion.viernes && toca.isNotEmpty) ...[
          SizedBox(height: v.espacio),
          for (final t in toca)
            Text(
              dom.MensajesBici.mantenimientoToca(t),
              key: const ValueKey('bici-prep-mantenimiento'),
            ),
        ],
        SizedBox(height: v.espacio * 1.5),
        const ui.TarjetaContenidoEnRevisionBici(compacta: true),
      ],
    );
  }
}

/// Apagar puntos del catálogo y agregar o quitar puntos propios. Cada cambio se
/// guarda al momento.
class _EditorLista extends StatefulWidget {
  const _EditorLista({
    required this.datos,
    required this.servicio,
    required this.alCambiar,
  });

  final DatosBici datos;
  final ServicioBicicleta servicio;
  final VoidCallback alCambiar;

  @override
  State<_EditorLista> createState() => _EstadoEditor();
}

class _EstadoEditor extends State<_EditorLista> {
  late dom.PreparacionPersonal _p = widget.datos.perfil.preparacion;
  final _texto = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> _guardar(dom.PreparacionPersonal nueva) async {
    try {
      await widget.servicio.guardarPreparacion(widget.datos, nueva);
    } on Exception {
      if (mounted) setState(() => _error = TextosHabitosBici.noSePudoGuardar);
      return;
    }
    if (!mounted) return;
    setState(() {
      _p = nueva;
      _error = null;
    });
    widget.alCambiar();
  }

  Future<void> _agregar() async {
    final e = _p.errorAlAgregar(_texto.text);
    if (e != null) {
      setState(() => _error = e.detalle);
      return;
    }
    await _guardar(_p.conPropio(_texto.text));
    _texto.clear();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          Text(
            TextosHabitosBici.editarLista,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            TextosHabitosBici.apagarPuntos,
            style: Theme.of(context).textTheme.labelLarge,
          ),
          for (final pt in dom.catalogoPreparacion)
            SwitchListTile(
              key: ValueKey('bici-punto-${pt.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text(pt.texto),
              value: !_p.apagados.contains(pt.id),
              onChanged: (x) => _guardar(_p.conActivo(pt.id, x)),
            ),
          const Divider(),
          Text(
            TextosHabitosBici.puntoPropio,
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const Text(TextosHabitosBici.hasta10),
          for (var i = 0; i < _p.propios.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_p.propios[i]),
              trailing: IconButton(
                tooltip: TextosHabitosBici.quitar,
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _guardar(_p.sinPropio(i)),
              ),
            ),
          TextField(
            key: const ValueKey('bici-punto-nuevo'),
            controller: _texto,
            maxLength: _p.maxLargo,
            decoration: InputDecoration(
              labelText: TextosHabitosBici.agregarPunto,
              errorText: _error,
            ),
            onSubmitted: (_) => _agregar(),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton(
              key: const ValueKey('bici-punto-agregar'),
              onPressed: _agregar,
              child: const Text(TextosHabitosBici.agregarPunto),
            ),
          ),
        ],
      ),
    ),
  );
}
