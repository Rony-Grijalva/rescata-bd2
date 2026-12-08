"""Convierte 1.CreaTablas.sql (Oracle) a database/sqlite/schema.sql.
Mantiene tablas, tipos, PK, UNIQUE, FK, CHECK e indices. Agrega los CHECK RN-01 a RN-03 de 3.PoneReglas.sql
y la tabla historial_estado_donacion. Uso: python tools/build_sqlite.py"""
import re, os
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OFI = os.path.join(RAIZ, 'database', 'oficial')
SAL = os.path.join(RAIZ, 'database', 'sqlite', 'schema.sql')

def sin_comentarios(t):
    return '\n'.join(l for l in t.split('\n') if not l.strip().startswith('--'))

def tipo(t):
    t = t.upper()
    if t.startswith('NUMBER'):
        m = re.match(r'NUMBER\s*\((\d+)(?:\s*,\s*(\d+))?\)', t)
        return 'INTEGER' if (not m or not m.group(2) or m.group(2) == '0') else 'NUMERIC'
    if t.startswith('VARCHAR2') or t.startswith('CHAR'): return 'TEXT'
    return 'TEXT'   # DATE y TIMESTAMP se guardan como texto ISO

def sp(x):
    return re.sub(r'\s+', '', x)


def conv_expr(e):
    e = re.sub(r"REGEXP_LIKE\(\s*(\w+)\s*,\s*('(?:[^']|'')*')\s*\)", r"(\1 REGEXP \2)", e)
    return e

ddl = sin_comentarios(open(os.path.join(OFI, '1.CreaTablas.sql'), encoding='utf8', errors='ignore').read())
r3 = sin_comentarios(open(os.path.join(OFI, '3.PoneReglas.sql'), encoding='utf8', errors='ignore').read())
tablas = {}
orden = []
for m in re.finditer(r'CREATE TABLE (\w+)\s*\((.*?)\)\s*LOGGING', ddl, re.S):
    cols = []
    for linea in m.group(2).split('\n'):
        linea = linea.strip().rstrip(',').strip()
        if not linea: continue
        mm = re.match(r'(\w+)\s+((?:NUMBER|VARCHAR2|CHAR|DATE|TIMESTAMP)(?:\s*\([^)]*\))?)\s*(.*)$', linea, re.I)
        if not mm: continue
        nom, ty, resto = mm.groups()
        d = re.search(r'DEFAULT\s+(SYSTIMESTAMP|SYSDATE|\'[^\']*\'|\d+)', resto, re.I)
        txt = f'{nom} {tipo(ty)}'
        if re.search(r'NOT NULL', resto, re.I): txt += ' NOT NULL'
        if d:
            v = d.group(1)
            if v.upper() in ('SYSTIMESTAMP', 'SYSDATE'): v = "(datetime('now','localtime'))"
            txt += f' DEFAULT {v}'
        cols.append(txt)
    tablas[m.group(1)] = {'cols': cols, 'cons': []}
    orden.append(m.group(1))

for m in re.finditer(r'ALTER TABLE (\w+)\s+ADD CONSTRAINT (\w+)\s+(.*?);', ddl, re.S):
    t, nom, cuerpo = m.groups()
    cuerpo = ' '.join(cuerpo.split())
    if cuerpo.upper().startswith('PRIMARY KEY'):
        c = re.search(r'\(([^)]*)\)', cuerpo).group(1)
        tablas[t]['cons'].append(f'CONSTRAINT {nom} PRIMARY KEY ({sp(c)})')
    elif cuerpo.upper().startswith('UNIQUE'):
        c = re.search(r'\(([^)]*)\)', cuerpo).group(1)
        tablas[t]['cons'].append(f'CONSTRAINT {nom} UNIQUE ({sp(c)})')
    elif cuerpo.upper().startswith('CHECK'):
        tablas[t]['cons'].append(f'CONSTRAINT {nom} {conv_expr(cuerpo)}')
    elif cuerpo.upper().startswith('FOREIGN KEY'):
        mm = re.match(r'FOREIGN KEY\s*\(([^)]*)\)\s*REFERENCES\s+(\w+)\s*\(([^)]*)\)', cuerpo, re.I)
        a, rt, b = mm.groups()
        tablas[t]['cons'].append(f'CONSTRAINT {nom} FOREIGN KEY ({sp(a)}) REFERENCES {rt} ({sp(b)})')

# RN-01, RN-02, RN-03 (script 3)
for m in re.finditer(r'ALTER TABLE (\w+)\s+ADD CONSTRAINT (\w+)\s+CHECK \((.*?)\);', r3, re.S):
    t, nom, e = m.groups()
    tablas[t]['cons'].append(f'CONSTRAINT {nom} CHECK ({conv_expr(" ".join(e.split()))})')

out = ['-- Generado por tools/build_sqlite.py a partir de database/oficial/1.CreaTablas.sql y 3.PoneReglas.sql (RN-01 a RN-03).',
       '-- No editar a mano.', 'PRAGMA foreign_keys = OFF;', '']
for t in orden:
    items = tablas[t]['cols'] + tablas[t]['cons']
    out.append(f'CREATE TABLE {t} (\n    ' + ',\n    '.join(items) + '\n);\n')
for m in re.finditer(r'CREATE INDEX (\w+) ON (\w+)\s*\(\s*(.*?)\s*\)\s*;', ddl, re.S):
    cols = ', '.join(c.strip().replace(' ASC', '') for c in m.group(3).split(','))
    out.append(f'CREATE INDEX {m.group(1)} ON {m.group(2)} ({cols});')
out.append('''
-- historial_estado_donacion: tabla que crea el script 3 para la regla RN-18
CREATE TABLE historial_estado_donacion (
    id_historial INTEGER PRIMARY KEY AUTOINCREMENT,
    id_donacion_parcial INTEGER NOT NULL REFERENCES donacion_parcial (id_donacion_parcial),
    id_estado_anterior INTEGER REFERENCES estado_donacion (id_estado_donacion),
    id_estado_nuevo INTEGER NOT NULL REFERENCES estado_donacion (id_estado_donacion),
    fecha_cambio TEXT DEFAULT (datetime('now','localtime')) NOT NULL,
    usuario TEXT DEFAULT 'RESCATA' NOT NULL
);
CREATE INDEX historial_parcial_ix ON historial_estado_donacion (id_donacion_parcial);

-- tablas propias de la aplicacion (no son parte de los scripts de Oracle)
CREATE TABLE rn_log (id INTEGER PRIMARY KEY AUTOINCREMENT, rn TEXT NOT NULL, trigger_name TEXT NOT NULL, detalle TEXT);
CREATE TABLE rn_stats (rn TEXT PRIMARY KEY, cumplidas INTEGER NOT NULL DEFAULT 0, rechazos INTEGER NOT NULL DEFAULT 0);
CREATE TABLE bitacora (id INTEGER PRIMARY KEY AUTOINCREMENT, ts TEXT NOT NULL, rol TEXT NOT NULL, titulo TEXT NOT NULL, ok INTEGER NOT NULL, mensaje TEXT, pasos TEXT NOT NULL);
''')
open(SAL, 'w', encoding='utf8').write('\n'.join(out))
print('tablas', len(orden), '->', SAL)
