/// Datos de prueba INVENTADOS (ni personas ni precios reales).
library;

import 'package:alimentacion_dominio/alimentacion_dominio.dart';

const ana = 'persona-ana';
const beto = 'persona-beto';

/// Lunes de la semana de ejemplo.
final semana1 = DateTime.utc(2026, 12, 7);
final semana2 = DateTime.utc(2026, 12, 14);

/// Hoy en la semana 1 (miércoles 9/dic/2026).
final hoySemana1 = DateTime(2026, 12, 9, 12);

/// Lista de ejemplo de la semana del 7/dic: total con precio = 28088.
List<ItemLista> listaEjemplo() => [
  ItemLista(
    id: 'i1',
    nombre: 'Leche',
    cantidadMilesimas: 2000,
    precioUnitarioCentavos: 2850,
    agregadoPorId: ana,
    agregadoEn: DateTime(2026, 12, 7, 9),
  ),
  ItemLista(
    id: 'i2',
    nombre: 'Jitomate',
    cantidadMilesimas: 750,
    precioUnitarioCentavos: 3200,
    agregadoPorId: beto,
    agregadoEn: DateTime(2026, 12, 7, 10),
  ),
  ItemLista(
    id: 'i3',
    nombre: 'Pollo',
    cantidadMilesimas: 1250,
    precioUnitarioCentavos: 8990,
    agregadoPorId: ana,
    agregadoEn: DateTime(2026, 12, 8, 9),
  ),
  ItemLista(
    id: 'i4',
    nombre: 'Tortillas',
    cantidadMilesimas: 1000,
    precioUnitarioCentavos: 2400,
    agregadoPorId: beto,
    agregadoEn: DateTime(2026, 12, 8, 10),
  ),
  ItemLista(
    id: 'i5',
    nombre: 'Arroz',
    cantidadMilesimas: 2000,
    precioUnitarioCentavos: 3175,
    agregadoPorId: ana,
    agregadoEn: DateTime(2026, 12, 9, 9),
  ),
  ItemLista(
    id: 'i6',
    nombre: 'Pan',
    cantidadMilesimas: 1000,
    agregadoPorId: beto,
    agregadoEn: DateTime(2026, 12, 9, 10),
  ),
];

/// $1,500.00 desde la semana del 7/dic.
final montoEjemplo = [MontoSemanal(semana: semana1, centavos: 150000)];
