/// B6 · Rutas guardadas a mano (7.1, F-B6; CA-B-18, CA-B-25).
///
/// **Solo en el equipo donde se escribieron**: el almacén local cifrado con la
/// llave local (`UbicacionLocal`, tipo `ubicacion_local`). Nada de esto va a la
/// nube, a la cola, a la IA ni al respaldo automático; la laptop y la tablet
/// pública ni la muestran (`ProtegerUbicacion`). Nadie sabe dónde estás: no hay
/// GPS ni mapa, solo lo que la persona escribe. Cada ruta se puede borrar.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitos_dominio/habitos_dominio.dart' as dom;

import '../../../../app/bicicleta/acceso_bicicleta.dart';
import '../../../../app/bicicleta/proveedores_bicicleta.dart'
    show ubicacionLocalProvider;
import '../../../../diseno/bici/bici.dart' as ui;
import '../../../../diseno/valores_diseno.dart';
import '../../../../nucleo/bici/ids_bici.dart';
import '../../../../nucleo/bici/ubicacion_local.dart';
import '../estado/proveedores_bici.dart';
import 'comun_bici.dart';
import 'textos_habitos_bici.dart';
import 'vistas_bici.dart';

class PantallaRutas extends ConsumerWidget {
  const PantallaRutas({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(ubicacionLocalProvider);
    return MarcoBici(
      destino: DestinoBici.rutas,
      cuerpo: u == null
          ? const SinPersonaBici()
          : vistaAsincronaBici<LecturaUbicacion?>(
              ref.watch(lecturaUbicacionProvider),
              alReintentar: () => ref.invalidate(lecturaUbicacionProvider),
              listo: (l) => l == null
                  ? const SinPersonaBici()
                  : _Cuerpo(lectura: l, ubicacion: u),
            ),
    );
  }
}

class _Cuerpo extends ConsumerWidget {
  const _Cuerpo({required this.lectura, required this.ubicacion});

  final LecturaUbicacion lectura;
  final UbicacionLocal ubicacion;

  Future<void> _abrirEditor(
    BuildContext context,
    WidgetRef ref, {
    RutaLocal? ruta,
  }) async {
    final cambio = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => EditorRuta(ubicacion: ubicacion, ruta: ruta),
    );
    if (cambio == true) ref.read(versionBiciProvider.notifier).state++;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (lectura.bloqueada) ...[
          const ui.AvisoBici(texto: TextosHabitosBici.lecturaBloqueada),
          SizedBox(height: v.espacio * 1.5),
        ],
        ui.ListaRutas(
          rutas: [
            for (final r in lectura.rutas)
              ui.RutaVista(
                id: r.id,
                nombre: r.favorita ? '★ ${r.nombre}' : r.nombre,
                distanciaTexto: r.distanciaM == null
                    ? null
                    : kmTexto(r.distanciaM!),
                desnivelTexto: r.desnivelM == null ? null : '${r.desnivelM} m',
                superficie: superficieVista(dom.SuperficieSalida.deId(r.superficie)),
                tramosTexto: r.tramos.isEmpty
                    ? null
                    : '${r.tramos.length} ${r.tramos.length == 1 ? 'tramo' : 'tramos'}',
              ),
          ],
          alElegir: (id) {
            final r = lectura.rutaPorId(id);
            if (r != null) _abrirEditor(context, ref, ruta: r);
          },
          alNueva: lectura.bloqueada
              ? null
              : () => _abrirEditor(context, ref),
        ),
        SizedBox(height: v.espacio * 1.5),
        const Text(
          TextosHabitosBici.rutasSoloAqui,
          key: ValueKey('bici-rutas-solo-aqui'),
        ),
        SizedBox(height: v.espacio),
        const Text(ui.TextosBici.soloEnEsteEquipo),
      ],
    );
  }
}

/// Nueva ruta o edición de una existente. Se cierra con `true` si algo cambió.
class EditorRuta extends StatefulWidget {
  const EditorRuta({super.key, required this.ubicacion, this.ruta});

  final UbicacionLocal ubicacion;
  final RutaLocal? ruta;

  @override
  State<EditorRuta> createState() => _EstadoEditorRuta();
}

class _TramoEditable {
  _TramoEditable(this.superficie, String metros)
    : metros = TextEditingController(text: metros);

  String superficie;
  final TextEditingController metros;
}

class _EstadoEditorRuta extends State<EditorRuta> {
  late final TextEditingController _nombre;
  late final TextEditingController _km;
  late final TextEditingController _desnivel;
  late final TextEditingController _tiempo;
  late final TextEditingController _enlace;
  late final TextEditingController _nota;
  String? _superficie;
  int? _dificultad;
  bool _favorita = false;
  final _tramos = <_TramoEditable>[];
  String? _error;

  @override
  void initState() {
    super.initState();
    final r = widget.ruta;
    _nombre = TextEditingController(text: r?.nombre ?? '');
    _km = TextEditingController(
      text: r?.distanciaM == null ? '' : kmCaja(r!.distanciaM!),
    );
    _desnivel = TextEditingController(text: r?.desnivelM?.toString() ?? '');
    _tiempo = TextEditingController(text: r?.tiempoEstMin?.toString() ?? '');
    _enlace = TextEditingController(text: r?.enlace ?? '');
    _nota = TextEditingController(text: r?.nota ?? '');
    _superficie = r?.superficie;
    _dificultad = r?.dificultad;
    _favorita = r?.favorita ?? false;
    for (final t in r?.tramos ?? const <TramoRuta>[]) {
      _tramos.add(_TramoEditable(t.superficie, t.metros.toString()));
    }
  }

  @override
  void dispose() {
    for (final c in [_nombre, _km, _desnivel, _tiempo, _enlace, _nota]) {
      c.dispose();
    }
    for (final t in _tramos) {
      t.metros.dispose();
    }
    super.dispose();
  }

  int? _entero(String t) {
    final x = t.trim();
    return x.isEmpty ? null : int.parse(x);
  }

  Future<void> _guardar() async {
    final RutaLocal ruta;
    try {
      final enlace = _enlace.text.trim();
      ruta = RutaLocal(
        id: widget.ruta?.id ?? IdsBici.ruta(),
        nombre: _nombre.text.trim(),
        superficie: _superficie,
        distanciaM: metrosDeKm(_km.text),
        desnivelM: _entero(_desnivel.text),
        tiempoEstMin: _entero(_tiempo.text),
        dificultad: _dificultad,
        tramos: [
          for (final t in _tramos)
            TramoRuta(
              superficie: t.superficie,
              metros: int.tryParse(t.metros.text.trim()) ?? 0,
            ),
        ],
        enlace: enlace.isEmpty ? null : enlace,
        favorita: _favorita,
        nota: _nota.text.trim().isEmpty ? null : _nota.text.trim(),
      );
    } on FormatException {
      setState(() => _error = TextosHabitosBici.rutaInvalida);
      return;
    }
    final errores = ruta.errores();
    if (errores.isNotEmpty) {
      setState(
        () => _error = errores.contains('enlace')
            ? TextosHabitosBici.enlaceInvalido
            : TextosHabitosBici.rutaInvalida,
      );
      return;
    }
    try {
      await widget.ubicacion.guardarRuta(ruta);
    } on Exception {
      if (mounted) setState(() => _error = TextosHabitosBici.noSePudoGuardar);
      return;
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _borrar() async {
    final r = widget.ruta;
    if (r == null) return;
    final ok = await confirmarBici(
      context,
      titulo: TextosHabitosBici.borrarRuta,
      texto: r.nombre,
      si: TextosHabitosBici.borrarRuta,
    );
    if (!ok) return;
    try {
      await widget.ubicacion.quitarRuta(r.id);
    } on Exception {
      if (mounted) setState(() => _error = TextosHabitosBici.noSePudoGuardar);
      return;
    }
    if (mounted) Navigator.of(context).pop(true);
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
            widget.ruta == null
                ? TextosHabitosBici.nuevaRuta
                : TextosHabitosBici.editarRuta,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          TextField(
            key: const ValueKey('ruta-nombre'),
            controller: _nombre,
            maxLength: 60,
            decoration: const InputDecoration(
              labelText: TextosHabitosBici.nombreRuta,
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final s in dom.SuperficieSalida.values)
                ChoiceChip(
                  label: Text(superficieVista(s)!.texto),
                  selected: _superficie == s.id,
                  onSelected: (x) =>
                      setState(() => _superficie = x ? s.id : null),
                ),
            ],
          ),
          TextField(
            key: const ValueKey('ruta-km'),
            controller: _km,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: TextosHabitosBici.distanciaKm,
            ),
          ),
          TextField(
            key: const ValueKey('ruta-desnivel'),
            controller: _desnivel,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: TextosHabitosBici.desnivelRuta,
            ),
          ),
          TextField(
            key: const ValueKey('ruta-tiempo'),
            controller: _tiempo,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: TextosHabitosBici.tiempoRuta,
            ),
          ),
          const SizedBox(height: 8),
          const Text(TextosHabitosBici.dificultad),
          Wrap(
            spacing: 8,
            children: [
              for (var n = 1; n <= 5; n++)
                ChoiceChip(
                  label: Text('$n'),
                  selected: _dificultad == n,
                  onSelected: (x) => setState(() => _dificultad = x ? n : null),
                ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(TextosHabitosBici.tramos),
          for (var i = 0; i < _tramos.length; i++)
            Row(
              children: [
                DropdownButton<String>(
                  value: _tramos[i].superficie,
                  items: [
                    for (final s in superficiesDeTramo.toList()..sort())
                      DropdownMenuItem(value: s, child: Text(s)),
                  ],
                  onChanged: (x) =>
                      setState(() => _tramos[i].superficie = x ?? 'calle'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _tramos[i].metros,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: TextosHabitosBici.metros,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: TextosHabitosBici.quitar,
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => setState(() {
                    _tramos.removeAt(i).metros.dispose();
                  }),
                ),
              ],
            ),
          if (_tramos.length < maximoTramosPorRuta)
            TextButton.icon(
              onPressed: () =>
                  setState(() => _tramos.add(_TramoEditable('calle', ''))),
              icon: const Icon(Icons.add),
              label: const Text(TextosHabitosBici.agregarTramo),
            ),
          TextField(
            key: const ValueKey('ruta-enlace'),
            controller: _enlace,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: TextosHabitosBici.enlaceRuta,
            ),
          ),
          TextField(
            key: const ValueKey('ruta-nota'),
            controller: _nota,
            maxLength: 200,
            decoration: const InputDecoration(
              labelText: TextosHabitosBici.notaRuta,
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(TextosHabitosBici.favorita),
            value: _favorita,
            onChanged: (x) => setState(() => _favorita = x),
          ),
          if (_error != null)
            Text(
              _error!,
              key: const ValueKey('ruta-error'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                key: const ValueKey('ruta-guardar'),
                onPressed: _guardar,
                child: const Text(ui.TextosBici.guardar),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text(TextosHabitosBici.cancelar),
              ),
              if (widget.ruta != null)
                TextButton(
                  key: const ValueKey('ruta-borrar'),
                  onPressed: _borrar,
                  child: const Text(TextosHabitosBici.borrarRuta),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
