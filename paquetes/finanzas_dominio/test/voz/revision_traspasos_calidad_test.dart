// Revisión de calidad · traspasos por voz (docs/revisiones/fase-8-traspasos-cola-ci.md).
//
// Las pruebas con la etiqueta `hallazgo` fallan A PROPÓSITO: demuestran un
// defecto del dominio de voz (clasificación de frases, comandos, propuestas).
// Se excluyen del CI (`--exclude-tags hallazgo`). Cuando el defecto se corrija,
// se les quita la etiqueta. Las demás son controles que hoy pasan.
//
// Cómo correrlas:
//   cd paquetes/finanzas_dominio && dart test -t hallazgo test/voz/revision_traspasos_calidad_test.dart
//   cd paquetes/finanzas_dominio && dart test --exclude-tags hallazgo test/voz/revision_traspasos_calidad_test.dart
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'hogar_voz.dart';

ContextoDeVoz ctxDe({
  ParteEnTransferencias parte = ParteEnTransferencias.otra,
  List<Cuenta>? cuentas,
}) {
  var n = 0;
  return ContextoDeVoz(
    hoy: hoy,
    personaId: 'ana',
    libros: [librosVoz[0], librosVoz[1]],
    cuentas: cuentas ?? cuentasVoz(),
    categorias: ArbolCategorias(categoriasVoz),
    personas: personasVoz,
    generadorDeIds: () => 'id${++n}',
    parteEnTransferencias: parte,
    duenoId: 'alex',
  );
}

/// Una sola cuenta de efectivo y una de banco: el depósito queda completo.
List<Cuenta> soloUnaDeCada() => [
  for (final c in cuentasVoz())
    if (c.id == efectivo || c.id == debito || c.id == nu || c.id == azul) c,
];

void main() {
  group('verbos de gasto que el intérprete de traspasos se queda', () {
    test(
      'HALLAZGO T-M1 «pasé por el súper y gasté trescientos en leche» es un '
      'GASTO, no una transferencia entre cuentas',
      () {
        final r = Conversacion.nueva(ctxDe()).decir(
          'pasé por el súper y gasté trescientos en leche',
        );
        expect(
          r.estado.traspasos,
          isEmpty,
          reason: '«pasé» es un verbo cotidiano; sin cuentas dichas no es transferencia',
        );
        expect(r.estado.borradores, hasLength(1));
      },
      tags: 'hallazgo',
    );

    test(
      'HALLAZGO T-M1 «mandé a arreglar la lavadora por mil quinientos» es un '
      'GASTO, no una propuesta rechazada con «sin ruta»',
      () {
        final r = Conversacion.nueva(ctxDe()).decir(
          'mandé a arreglar la lavadora por mil quinientos',
        );
        expect(r.avisos, isNot(contains(AvisoDeTurno.sinRutaEntrePersonas)));
        expect(r.estado.borradores, hasLength(1));
      },
      tags: 'hallazgo',
    );

    test(
      'HALLAZGO T-M1 «metí gasolina por trescientos» es un gasto: con una sola '
      'cuenta de banco el DEPÓSITO queda completo y se confirma con un toque',
      () {
        final c = ctxDe(cuentas: soloUnaDeCada());
        final r = Conversacion.nueva(c).decir('metí gasolina por trescientos');
        expect(
          r.estado.traspasos.where((b) => b.completo),
          isEmpty,
          reason: 'una transferencia Efectivo → BBVA lista para confirmar '
              'no es lo que dijo la persona',
        );
      },
      tags: 'hallazgo',
    );

    test('control: «saqué doscientos de la billetera» sigue siendo gasto', () {
      final r = Conversacion.nueva(ctxDe()).decir(
        'saqué doscientos de la billetera para la gasolina',
      );
      expect(r.estado.traspasos, isEmpty);
      expect(r.estado.borradores, hasLength(1));
    });
  });

  group('aporte a una persona que no es la casa', () {
    test(
      'HALLAZGO T-M2 «aporté mil a mi mamá» NO se vuelve una propuesta a la '
      'casa: la persona nombrada no se reconoce y se manda a la casa por omisión',
      () {
        for (final parte in [
          ParteEnTransferencias.dueno,
          ParteEnTransferencias.pareja,
        ]) {
          final r = Conversacion.nueva(ctxDe(parte: parte)).decir(
            'aporté mil a mi mamá',
          );
          expect(
            r.estado.traspasos,
            isEmpty,
            reason: '${parte.name}: «a mi mamá» no es «la casa»',
          );
        }
      },
      tags: 'hallazgo',
    );

    test('control: «aporté mil a la casa» sí es una propuesta a la casa', () {
      final r = Conversacion.nueva(
        ctxDe(parte: ParteEnTransferencias.dueno),
      ).decir('aporté mil a la casa');
      expect(r.estado.traspasos.single.tipo, TipoTraspaso.entrePersonas);
      expect(r.estado.traspasos.single.ruta, RutaVoz.duenoACasa);
    });

    test('control: «papá» no existe, ni con el verbo de aporte', () {
      for (final f in [
        'mandé mil a papá',
        'aporté mil a papá',
        'le mandé mil pesos a mi papá',
      ]) {
        final r = Conversacion.nueva(
          ctxDe(parte: ParteEnTransferencias.dueno),
        ).decir(f);
        expect(r.estado.traspasos, isEmpty, reason: f);
      }
    });
  });

  group('comandos hablados', () {
    ResultadoDeTurno conTarjetaLista(String frase) {
      final c = Conversacion.nueva(ctxDe());
      final e = c.decir('retiré quinientos de BBVA Débito a efectivo').estado;
      expect(e.puedeConfirmarTraspaso(e.traspasos.single.id), isTrue);
      return e.decir(frase);
    }

    test(
      'HALLAZGO T-B1 «confirmar» lleva el foco al botón Confirmar (decisión del '
      'dueño y spec 7.7); hoy responde «No te entendí»',
      () {
        final r = conTarjetaLista('confirmar');
        expect(r.accion, AccionDeTurno.enfocarConfirmar);
      },
      tags: 'hallazgo',
    );

    test('control: «guardar» y «listo» llevan el foco, no confirman', () {
      for (final f in ['guardar', 'listo']) {
        final r = conTarjetaLista(f);
        expect(r.accion, AccionDeTurno.enfocarConfirmar, reason: f);
        expect(r.estado.traspasos, hasLength(1), reason: 'no se quita nada');
      }
    });

    test(
      'HALLAZGO T-B2 «ya» (una palabra de uso común en cualquier plática cerca '
      'del micrófono) borra todas las tarjetas pendientes',
      () {
        final r = conTarjetaLista('ya');
        expect(
          r.accion,
          isNot(AccionDeTurno.cancelar),
          reason: 'con la escucha continua, «ya» suelto no debería vaciar la hoja',
        );
      },
      tags: 'hallazgo',
    );
  });

  group('propuestas repetidas', () {
    test(
      'HALLAZGO T-M3 dos propuestas iguales (misma ruta y monto) no avisan '
      '«posible duplicado»: sin señal la persona no ve que ya quedó en la cola',
      () {
        final ctx = ctxDe(parte: ParteEnTransferencias.dueno);
        var e = Conversacion.nueva(ctx);
        e = e.decir('aporté mil pesos a la casa').estado;
        e = e.decir('aporté mil pesos a la casa').estado;
        expect(e.traspasos, hasLength(2));
        final avisos = revisarTraspasos(
          datos: DatosFinanzas(
            libros: [librosVoz[0]],
            cuentas: cuentasVoz(),
            movimientos: const [],
          ),
          borradores: e.traspasos,
          ahora: DateTime.utc(2026, 12, 11, 12),
          personaId: 'ana',
        );
        expect(
          avisos.where((a) => a.tipo == TipoAviso.posibleDuplicado),
          isNotEmpty,
        );
      },
      tags: 'hallazgo',
    );
  });
}
