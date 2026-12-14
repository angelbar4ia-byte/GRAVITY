-- Finanzas · fin_proponer_transferencia es idempotente por id (cola sin conexión; migración 20261179).
-- Reenvío igual = mismo id sin duplicar, también tras confirmar, rechazar o cancelar y aunque la subcuenta o la cuenta ya cambiaron;
-- otro contenido, id ajeno, tercera persona y a uno mismo se rechazan. Todo inventado (Hogar Ejemplo).
begin;
select pruebas.como('ana@ejemplo.test');
select public.fin_casa_configurar('f1000000-0000-4000-8000-000000000001', 'mes');
select pruebas.como_postgres();
insert into public.fin_casa_subcuentas (id, hogar_id, libro_id, categoria_id)
values ('a1051000-0000-4000-8000-0000000000f1', 'b0000000-0000-4000-8000-000000000001',
        'f1000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000010');

-- Alex (pareja) propone a Ana (id 1) y a la casa (id 2); reenvía las dos
select pruebas.como('alex@ejemplo.test');
select public.fin_proponer_transferencia('a1640000-0000-4000-8000-000000000001', 'c4000000-0000-4000-8000-000000000001',
  pruebas.id_persona('ana@ejemplo.test'), 50000, '2026-11-10', 'Para el seguro');
select public.fin_proponer_transferencia('a1640000-0000-4000-8000-000000000002', 'c4000000-0000-4000-8000-000000000001',
  null, 60000, '2026-11-10', null, 'a1051000-0000-4000-8000-0000000000f1');
select pruebas.igual(public.fin_proponer_transferencia('a1640000-0000-4000-8000-000000000001', 'c4000000-0000-4000-8000-000000000001',
  pruebas.id_persona('ana@ejemplo.test'), 50000, '2026-11-10', 'Para el seguro'),
  'a1640000-0000-4000-8000-000000000001'::uuid, '1: reenvío igual (a persona) devuelve el mismo id');
select pruebas.igual(public.fin_proponer_transferencia('a1640000-0000-4000-8000-000000000002', 'c4000000-0000-4000-8000-000000000001',
  null, 60000, '2026-11-10', null, 'a1051000-0000-4000-8000-0000000000f1'),
  'a1640000-0000-4000-8000-000000000002'::uuid, '1: reenvío igual (a la casa) devuelve el mismo id');
select pruebas.igual((select count(*)::int from public.fin_transferencias), 2, '1: reenviar no duplica filas');
select pruebas.ok((select count(*)::int from public.avisos where objeto_id = 'a1640000-0000-4000-8000-000000000001') <= 1,
  '1: reenviar no duplica el aviso (clave transferencia:id)');

-- Otro contenido con el mismo id
select pruebas.falla($$select public.fin_proponer_transferencia('a1640000-0000-4000-8000-000000000001', 'c4000000-0000-4000-8000-000000000001',
  pruebas.id_persona('ana@ejemplo.test'), 50001, '2026-11-10', 'Para el seguro')$$, '2: mismo id con otro monto', '23505');
select pruebas.falla($$select public.fin_proponer_transferencia('a1640000-0000-4000-8000-000000000001', 'c4000000-0000-4000-8000-000000000001',
  pruebas.id_persona('ana@ejemplo.test'), 50000, '2026-11-11', 'Para el seguro')$$, '2: mismo id con otra fecha', '23505');
select pruebas.falla($$select public.fin_proponer_transferencia('a1640000-0000-4000-8000-000000000001', 'c4000000-0000-4000-8000-000000000001',
  null, 50000, '2026-11-10', 'Para el seguro', 'a1051000-0000-4000-8000-0000000000f1')$$, '2: mismo id con otro destino', '23505');

-- Ana responde: la 1 se confirma, la 2 se rechaza; el reenvío de Alex sigue devolviendo el id y no cambia el estado
select pruebas.como('ana@ejemplo.test');
select public.fin_responder_transferencia('a1640000-0000-4000-8000-000000000001', 'confirmar', 'c3000000-0000-4000-8000-000000000001');
select public.fin_responder_transferencia('a1640000-0000-4000-8000-000000000002', 'rechazar');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(public.fin_proponer_transferencia('a1640000-0000-4000-8000-000000000001', 'c4000000-0000-4000-8000-000000000001',
  pruebas.id_persona('ana@ejemplo.test'), 50000, '2026-11-10', 'Para el seguro'),
  'a1640000-0000-4000-8000-000000000001'::uuid, '3: reenvío tras confirmar devuelve el id');
select pruebas.igual(public.fin_proponer_transferencia('a1640000-0000-4000-8000-000000000002', 'c4000000-0000-4000-8000-000000000001',
  null, 60000, '2026-11-10', null, 'a1051000-0000-4000-8000-0000000000f1'),
  'a1640000-0000-4000-8000-000000000002'::uuid, '3: reenvío tras rechazar devuelve el id');
select pruebas.igual((select estado from public.fin_transferencias where id = 'a1640000-0000-4000-8000-000000000001'), 'confirmada', '3: sigue confirmada');
select pruebas.igual((select estado from public.fin_transferencias where id = 'a1640000-0000-4000-8000-000000000002'), 'rechazada', '3: sigue rechazada (no revive)');
select pruebas.igual((select count(*)::int from public.fin_transferencias), 2, '3: sigue habiendo dos');
select pruebas.igual((select count(*)::int from public.fin_movimientos where id = (select movimiento_id from public.fin_transferencias
  where id = 'a1640000-0000-4000-8000-000000000001')), 1, '3: un solo movimiento');

-- Reenvío tardío con la subcuenta ya desactivada y tras cancelar: sigue devolviendo el id
select pruebas.como_postgres();
update public.fin_casa_subcuentas set activa = false where id = 'a1051000-0000-4000-8000-0000000000f1';
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(public.fin_proponer_transferencia('a1640000-0000-4000-8000-000000000002', 'c4000000-0000-4000-8000-000000000001',
  null, 60000, '2026-11-10', null, 'a1051000-0000-4000-8000-0000000000f1'),
  'a1640000-0000-4000-8000-000000000002'::uuid, '4: reenvío tardío con la subcuenta desactivada devuelve el id (sin 22023)');
select pruebas.falla($$select public.fin_proponer_transferencia('a1640000-0000-4000-8000-000000000003', 'c4000000-0000-4000-8000-000000000001',
  null, 60000, '2026-11-10', null, 'a1051000-0000-4000-8000-0000000000f1')$$, '4: pero un id NUEVO sí revisa la subcuenta', '22023');

-- Id ajeno: Ana intenta reusar el id de Alex (con el contenido que quiera)
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select public.fin_proponer_transferencia('a1640000-0000-4000-8000-000000000001', 'c3000000-0000-4000-8000-000000000001',
  null, 50000, '2026-11-10', 'Para el seguro', 'a1051000-0000-4000-8000-0000000000f1')$$, '5: el id de otra persona no se reusa', '23505');
-- Tercera persona: ni la familiar, ni la cuidadora, ni la cuenta Casa, ni anon reenvían (o reusan) ese id
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select public.fin_proponer_transferencia('a1640000-0000-4000-8000-000000000001', 'c4000000-0000-4000-8000-000000000001',
  pruebas.id_persona('ana@ejemplo.test'), 50000, '2026-11-10', 'Para el seguro')$$, '6: la familiar no reenvía el id de otro', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select public.fin_proponer_transferencia('a1640000-0000-4000-8000-000000000001', 'c4000000-0000-4000-8000-000000000001',
  pruebas.id_persona('ana@ejemplo.test'), 50000, '2026-11-10', 'Para el seguro')$$, '6: la cuidadora tampoco', '42501');
select pruebas.como_anon();
select pruebas.falla($$select public.fin_proponer_transferencia('a1640000-0000-4000-8000-000000000001', 'c4000000-0000-4000-8000-000000000001',
  pruebas.id_persona('ana@ejemplo.test'), 50000, '2026-11-10', 'Para el seguro')$$, '6: anon no ejecuta', '42501');

-- A uno mismo y rutas inexistentes siguen rechazadas, con id nuevo o repetido
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select public.fin_proponer_transferencia('a1640000-0000-4000-8000-000000000009', 'c4000000-0000-4000-8000-000000000001',
  pruebas.id_persona('alex@ejemplo.test'), 100, '2026-11-10')$$, '7: a uno mismo no', '22023');
select pruebas.falla($$select public.fin_proponer_transferencia('a1640000-0000-4000-8000-000000000009', 'c4000000-0000-4000-8000-000000000001',
  pruebas.id_persona('alex@ejemplo.test'), 100, '2026-11-10')$$, '7: y reintentarlo no lo deja pasar', '22023');
select pruebas.igual((select count(*)::int from public.fin_transferencias where id = 'a1640000-0000-4000-8000-000000000009'), 0, '7: no quedó nada');
rollback;
