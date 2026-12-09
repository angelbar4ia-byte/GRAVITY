# alimentacion_dominio

Lógica pura del módulo **Alimentación** de GRAVITY (Dart sin Flutter). La usan la app y las pruebas; no depende de la base de datos, la red ni la interfaz.

Base: `docs/specs/fase-8-alimentacion-presupuesto-simple.md` (presupuesto de comida simple: monto semanal del hogar y lista de compras con precios).

| Archivo | Qué resuelve |
|---|---|
| `dinero.dart` | Centavos y cantidades en milésimas; total de un renglón con la regla R1 (al centavo, medios lejos de cero) |
| `semana.dart` | Semana de lunes a domingo, sin hora |
| `presupuesto_simple.dart` | Monto semanal heredado, renglones de la lista, restante, sobregiro, estado (`sinMonto`, `dentro`, `cerca`, `pasado`), arrastre a la semana nueva, resumen por semana y por persona, simulación de «agregar» y lote por registrar (inactivo) |
| `permisos_presupuesto_simple.dart` | Quién ve, agrega, edita y marca por cuenta (D5, D28, D32); espejo de lo que aplica el servidor |
| `voz_sin_dinero.dart` | Proyección de la lista sin precios para voz y asistente (D3, D6) |

Reglas: dinero en centavos (`int`), semana en lunes, un renglón sin precio no suma, todo es gasto del hogar (quién agregó es solo atribución), nada de Papá.

## Pruebas

```bash
cd paquetes/alimentacion_dominio
dart pub get
dart analyze
dart test
```
