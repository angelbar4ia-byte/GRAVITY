#!/usr/bin/env python3
"""B7 · recálculo INDEPENDIENTE de la especificación de la bicicleta (no lee el código del dominio).
Aplica solo las fórmulas de docs/specs/fase-8-habitos-bicicleta.md 4.1, 4.6, 4.7, 4.8, 4.9 y 4.11."""
from datetime import datetime, timedelta
import math

def mh(f):  # minutos entre dos datetime
    return int((f[1]-f[0]).total_seconds()//60)

MIN47 = 47*60  # 48 h - 60 min (reglas.dart:185 según la spec)
sab = datetime(2026,12,5,8,0)   # sábado 5/dic/2026 8:00
def semana(d,h,m): # día del mes de dic/2026 / nov/2026
    return datetime(2026,12,d,h,m)

casos48 = {
 'C jueves 19:15': (datetime(2026,12,3,19,15), sab),
 'C viernes 19:15': (datetime(2026,12,4,19,15), sab),
 'C viernes 20:00': (datetime(2026,12,4,20,0), sab),
 'C miércoles 19:15': (datetime(2026,12,2,19,15), sab),
 'C martes 19:15': (datetime(2026,12,1,19,15), sab),
 'C jueves 9:00': (datetime(2026,12,3,9,0), sab),
 'ruta -> C martes siguiente': (sab, datetime(2026,12,8,19,15)),
 'A lunes 19:15 -> B miércoles 19:15': (datetime(2026,11,30,19,15), datetime(2026,12,2,19,15)),
}
print('== 48 h (inicio a inicio; mínimo 47 h = 2820 min)')
for k,(a,b) in casos48.items():
    i = mh((a,b)); falta = max(0, MIN47 - i)
    print(f'{k:40s} {i:5d} min = {i//60} h {i%60:02d} min · faltan {falta} · {"cumple" if falta==0 else "AVISA"}')

print('\n== Revisión 14:30 (regreso + margen 90 <= 14:30)')
rev = 14*60+30
for dur in (240, 300, 330, 210):
    reg = 8*60+dur; listo = reg+90
    print(f'duración {dur//60} h {dur%60:02d} min -> regreso {reg//60}:{reg%60:02d}, listo {listo//60}:{listo%60:02d}, '
          + ('cabe, sobran %d' % (rev-listo) if listo<=rev else 'NO cabe, faltan %d' % (listo-rev)))
print('duración máxima que cabe:', rev-90-8*60, 'min (', (rev-90-8*60)//60, 'h )')
print('pasar la revisión: oferta si ahora > ', rev-75, '= 13:15 ->', f'{(rev-75)//60}:{(rev-75)%60:02d}')
print('revisión pasada a más tarde (regreso 14:00 + 90 = 15:30) redondeada a 15:', ((14*60+90+14)//15)*15)

print('\n== Odómetro (km)')
print('350 + 62 + 58 =', 350+62+58)
print('lectura 480 (12/dic) + salida 60 posterior =', 480+60)
print('salida omitida / sin bici / mismo día de la lectura / anterior a la lectura: no suman')

print('\n== Duración prevista = promedio de las últimas 4 redondeado a 15 min (mitad arriba)')
def r15(v): return int(math.floor(sum(v)/4/15+0.5))*15
for v in ([235,250,260,245],[240,240,240,240],[200,210,230,240],[150,150,150,151]):
    print(v, '->', r15(v), f'(promedio {sum(v)/4})')

print('\n== Progresión informativa (tope 20 % estricto; promedio de las 4 anteriores 240 min)')
for actual in (288, 289, 276, 300, 241):
    pasa = actual*100 > 240*(100+20)
    print(f'actual {actual} min = +{(actual-240)/240*100:.2f} % -> nota: {pasa}')

print('\n== Mantenimiento (km desde el último registro, semanas completas)')
catalogo = {'lubricar_cadena':(150,4),'limpiar_transmision':(400,12),'revisar_frenos_llantas':(300,8),'revision_general':(2000,26)}
for t,(km,sem) in catalogo.items():
    print(f'{t:24s} cada {km} km o {sem} semanas · toca con {km} km exactos: {km>=km} · con {km-1} km: {km-1>=km} · con {sem*7} días: {sem*7//7>=sem} · con {sem*7-1} días: {(sem*7-1)//7>=sem}')
print('lubricar hecha a 350 km: a 470 ->', 470-350, 'km (no toca); a 500 ->', 500-350, '(toca); a 505 ->', 505-350,'(toca)')

print('\n== Meta mensual: salidas del mes (hecha o parcial; la omitida no suma)')
print('3 hechas + 1 parcial + 1 omitida en noviembre =', 3+1)

print('\n== Preparación del viernes: primer hueco de 15 min desde 19:30 y antes de dormir-60')
print('dormir 22:00 -> límite 21:00; sin ocupados -> 19:30; ocupado 19:15-20:00 -> 20:00; ocupado 19:15-21:00 -> sin hueco (sábado 7:15)')
print('sábado: 8:00 - 45 = 7:15 =', 8*60-45)
