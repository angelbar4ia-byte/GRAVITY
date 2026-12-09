/// Aviso de una compra que supera lo disponible de la tarjeta (decisión del
/// dueño, 10/dic/2026; `docs/specs/fase-8-finanzas-limite-y-totales.md`, 2.2).
///
/// Calmado y sin culpa: borde ámbar del tema (no el rojo de peligro), el texto
/// de la decisión y **un solo botón útil: «Registrar pago»**. No hay «registrar
/// de todos modos» ni forma de cambiar el límite desde aquí: el límite solo se
/// edita en la ficha de la tarjeta (Deudas).
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide
        Semaforo,
        formatearCentavos,
        TipoLibro,
        VisibilidadLibro,
        puntosBaseEnCien,
        BolsaAhorro,
        NivelFondo,
        NivelAlerta;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../diseno/diseno.dart';
import '../../datos/repositorio.dart' show ErrorLimiteTarjeta;
import '../../estado/proveedores.dart';
import '../fase2/hoja_pago.dart';

/// Las cifras del [exceso] (lo disponible y, si se rebasó el límite, cuánto)
/// con el formato de siempre o, con los montos ocultos, ocultas igual que el
/// resto de Finanzas. El mensaje de la decisión no lleva cifras.
List<String> cifrasDeLimite(ExcesoDeLimite exceso, {required bool ocultos}) =>
    exceso.cifras((c) => ocultos ? montoOculto : formatearCentavos(c));

/// El mensaje completo en un solo texto (aviso emergente y lectores de
/// pantalla): la decisión y luego las cifras.
String textoDeLimite(ExcesoDeLimite exceso, {required bool ocultos}) => [
  exceso.mensaje,
  ...cifrasDeLimite(exceso, ocultos: ocultos),
].join(' ');

/// La deuda (ficha) de la tarjeta del [exceso], solo si la persona puede
/// registrar un pago en su libro; si no, no hay botón útil que ofrecer.
Deuda? deudaParaPagar(ContextoFinanzas c, ExcesoDeLimite exceso) {
  final id = exceso.deudaId;
  if (id == null) return null;
  final deuda = c.datos.deudas.where((d) => d.id == id).firstOrNull;
  final libro = deuda == null ? null : c.datos.libro(deuda.libroId);
  if (deuda == null || libro == null) return null;
  return c.permisoEn(libro).escribir ? deuda : null;
}

class AvisoLimiteTarjeta extends ConsumerWidget {
  const AvisoLimiteTarjeta({super.key, required this.exceso});

  final ExcesoDeLimite exceso;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final ocultos = ref.watch(montosOcultosProvider);
    final c = ref.watch(contextoFinanzasProvider).value;
    final deuda = c == null ? null : deudaParaPagar(c, exceso);
    final cifras = cifrasDeLimite(exceso, ocultos: ocultos);
    return Semantics(
      container: true,
      liveRegion: true,
      label: '${exceso.nombreTarjeta}. ${exceso.mensaje} ${cifras.join(' ')}',
      child: DecoratedBox(
        key: const ValueKey('aviso-limite-tarjeta'),
        decoration: BoxDecoration(
          color: v.panel,
          border: Border.all(color: v.alerta, width: v.grosorBorde + 1),
          borderRadius: BorderRadius.circular(v.radioMediano),
        ),
        child: Padding(
          padding: EdgeInsets.all(e * 1.5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: v.alerta, size: 20),
                  SizedBox(width: e),
                  Expanded(
                    child: Text(
                      exceso.nombreTarjeta,
                      style: v.lectura(
                        tamano: 14,
                        peso: FontWeight.w600,
                        color: v.textoFuerte,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: e * 0.5),
              Text(
                exceso.mensaje,
                key: const ValueKey('aviso-limite-texto'),
                style: v.lectura(tamano: 14, color: v.texto),
              ),
              SizedBox(height: e * 0.5),
              Text(
                cifras.join(' '),
                key: const ValueKey('aviso-limite-cifras'),
                style: v.lectura(tamano: 13, color: v.textoTenue),
              ),
              if (deuda != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    key: const ValueKey('limite-registrar-pago'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => mostrarHojaPago(context, deuda: deuda),
                    child: const Text('Registrar pago'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Avisa del [error] como lo hace el resto de Finanzas (un aviso en pantalla),
/// pero con la acción útil: **Registrar pago**. La usa `avisarError` para las
/// pantallas que no pintan el aviso dentro de su hoja.
void avisarLimiteExcedido(BuildContext context, ErrorLimiteTarjeta error) {
  final mensajero = ScaffoldMessenger.maybeOf(context);
  if (mensajero == null) return;
  var ocultos = false;
  Deuda? deuda;
  try {
    final contenedor = ProviderScope.containerOf(context);
    ocultos = contenedor.read(montosOcultosProvider);
    final c = contenedor.read(contextoFinanzasProvider).value;
    deuda = c == null ? null : deudaParaPagar(c, error.exceso);
  } catch (_) {
    // Sin estado a la mano, el mensaje solo informa.
  }
  // El contexto de la raíz sigue vivo aunque la hoja que falló ya se cierre.
  final raiz = Navigator.maybeOf(context, rootNavigator: true)?.context;
  final pagar = deuda;
  mensajero.showSnackBar(
    SnackBar(
      key: const ValueKey('aviso-limite-snack'),
      duration: const Duration(seconds: 12),
      content: Text(textoDeLimite(error.exceso, ocultos: ocultos)),
      action: pagar == null || raiz == null
          ? null
          : SnackBarAction(
              label: 'Registrar pago',
              onPressed: () => mostrarHojaPago(raiz, deuda: pagar),
            ),
    ),
  );
}
