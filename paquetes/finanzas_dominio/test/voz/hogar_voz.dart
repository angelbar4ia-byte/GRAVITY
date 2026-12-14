// Hogar inventado para las pruebas de voz (spec fase-8 registro por voz, 4.5).
// Hoy = viernes 11/dic/2026. Cuentas: Efectivo, Nu (tarjeta de Ana), BBVA Azul
// (tarjeta, apodo «la azul»), BBVA Débito y Compartida (libro compartido).
// Personas: Ana, Alex, Mateo. Todo es inventado.
import 'package:finanzas_dominio/finanzas_dominio.dart';

final hoy = Fecha(2026, 12, 11);

const libroAna = 'libro-ana';
const libroCasa = 'libro-casa';
const libroAlex = 'libro-alex';
const libroPapa = 'libro-papa';

const efectivo = 'cta-efectivo';
const nu = 'cta-nu';
const azul = 'cta-azul';
const debito = 'cta-debito';
const compartida = 'cta-compartida';
const ctaAlex = 'cta-alex';
const ctaPapa = 'cta-papa';

Categoria _raiz(String id, String nombre) =>
    Categoria(id: id, nivel: 1, nombre: nombre, cuentaGastoId: 'g-$id');

Categoria _sub(String id, String nombre, String padre) =>
    Categoria(id: id, nivel: 2, nombre: nombre, padreId: padre);

final categoriasVoz = [
  _raiz('c-vivienda', 'Vivienda y servicios'),
  _sub('c-luz', 'Luz', 'c-vivienda'),
  _sub('c-agua', 'Agua', 'c-vivienda'),
  _raiz('c-alimentacion', 'Alimentación'),
  _sub('c-despensa', 'Despensa y abarrotes', 'c-alimentacion'),
  _sub('c-lacteos', 'Lácteos y huevo', 'c-alimentacion'),
  _sub('c-panaderia', 'Panadería y tortillería', 'c-alimentacion'),
  _sub('c-fuera', 'Comidas fuera', 'c-alimentacion'),
  _raiz('c-transporte', 'Transporte'),
  _sub('c-combustible', 'Combustible', 'c-transporte'),
  _sub('c-estacionamiento', 'Estacionamiento y peajes', 'c-transporte'),
  _sub('c-taxi', 'Taxi y apps de transporte', 'c-transporte'),
  _raiz('c-hijos', 'Hijos y familia'),
  _sub('c-panales', 'Pañales y artículos de bebé', 'c-hijos'),
  _raiz('c-limpieza', 'Limpieza y mantenimiento del hogar'),
  _sub('c-productos', 'Productos de limpieza (detergentes)', 'c-limpieza'),
  _raiz('c-salud', 'Salud'),
  _sub('c-medicinas', 'Medicinas', 'c-salud'),
  _raiz('c-cuidado', 'Cuidado personal'),
  _sub('c-estetica', 'Estética y peluquería', 'c-cuidado'),
];

final librosVoz = [
  Libro(
    id: libroAna,
    nombre: 'Libro de Ana',
    tipo: TipoLibro.personal,
    titularId: 'ana',
    miembros: const [MiembroLibro(personaId: 'ana', papel: PapelLibro.titular)],
  ),
  Libro(
    id: libroCasa,
    nombre: 'Gastos de la casa',
    tipo: TipoLibro.compartido,
    miembros: const [
      MiembroLibro(personaId: 'ana', papel: PapelLibro.miembro),
      MiembroLibro(personaId: 'alex', papel: PapelLibro.miembro),
    ],
  ),
  Libro(
    id: libroAlex,
    nombre: 'Libro de Alex',
    tipo: TipoLibro.personal,
    titularId: 'alex',
    miembros: const [
      MiembroLibro(personaId: 'alex', papel: PapelLibro.titular),
    ],
  ),
  Libro(
    id: libroPapa,
    nombre: 'Libro de Papá',
    tipo: TipoLibro.representado,
    titularId: 'papa',
    miembros: const [
      MiembroLibro(personaId: 'papa', papel: PapelLibro.titular),
      MiembroLibro(personaId: 'ana', papel: PapelLibro.albacea),
    ],
  ),
];

List<Cuenta> cuentasVoz({int? limiteNu = 300000}) => [
  const Cuenta(
    id: efectivo,
    nombre: 'Efectivo',
    tipo: TipoCuenta.efectivo,
    libroId: libroAna,
  ),
  Cuenta(
    id: nu,
    nombre: 'Nu',
    tipo: TipoCuenta.tarjeta,
    libroId: libroAna,
    limiteCentavos: limiteNu,
  ),
  const Cuenta(
    id: azul,
    nombre: 'BBVA Azul',
    tipo: TipoCuenta.tarjeta,
    libroId: libroAna,
  ),
  const Cuenta(
    id: debito,
    nombre: 'BBVA Débito',
    tipo: TipoCuenta.banco,
    libroId: libroAna,
  ),
  const Cuenta(
    id: compartida,
    nombre: 'Compartida',
    tipo: TipoCuenta.banco,
    libroId: libroCasa,
  ),
  const Cuenta(
    id: ctaAlex,
    nombre: 'Cuenta Alex',
    tipo: TipoCuenta.banco,
    libroId: libroAlex,
  ),
  const Cuenta(
    id: ctaPapa,
    nombre: 'Cuenta Papá',
    tipo: TipoCuenta.banco,
    libroId: libroPapa,
  ),
];

const personasVoz = [
  PersonaDelHogar(id: 'ana', nombre: 'Ana'),
  PersonaDelHogar(id: 'alex', nombre: 'Alex'),
  PersonaDelHogar(id: 'mateo', nombre: 'Mateo'),
  PersonaDelHogar(id: 'papa', nombre: 'Papá', desconectada: true),
];

/// El contexto de Ana (escribe en su libro y en el compartido; no en el de
/// Alex ni, desconectado, en el de Papá).
ContextoDeVoz contextoDeAna({
  String? ultima = efectivo,
  List<ComercioVisto> comercios = const [],
  DiccionarioDelHogar? diccionario,
  List<Libro>? libros,
  List<PersonaDelHogar>? personas,
  Set<String> desconectados = const {},
}) {
  var n = 0;
  return ContextoDeVoz(
    hoy: hoy,
    personaId: 'ana',
    libros: libros ?? [librosVoz[0], librosVoz[1]],
    cuentas: cuentasVoz(),
    categorias: ArbolCategorias(categoriasVoz),
    personas: personas ?? personasVoz,
    ultimaCuentaId: ultima,
    categoriasSugeridas: const [
      'c-combustible',
      'c-despensa',
      'c-fuera',
      'c-luz',
      'c-medicinas',
    ],
    comerciosVistos: comercios,
    diccionario:
        diccionario ??
        const DiccionarioDelHogar([
          Apodo(
            alias: 'la azul',
            tipo: TipoApodo.cuenta,
            destinoId: azul,
            libroId: libroAna,
          ),
        ]),
    librosDesconectados: desconectados,
    generadorDeIds: () => 'id${++n}',
  );
}
