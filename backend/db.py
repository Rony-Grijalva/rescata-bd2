"""Base de datos de RESCATA: SQLite creada con los scripts de database/.
Esquema: database/sqlite/schema.sql (generado desde 1.CreaTablas.sql).
Datos:   database/oficial/2.LlenaTablas.sql (las fechas relativas a SYSDATE se calculan al crear la base).
Vistas:  database/sqlite/views.sql (script 4). Reglas: database/sqlite/triggers.sql (script 3)."""
import os, re, sqlite3

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DB_PATH = os.environ.get('RESCATA_DB', os.path.join(RAIZ, 'data', 'rescata.db'))
SQLITE = os.path.join(RAIZ, 'database', 'sqlite')
OFICIAL = os.path.join(RAIZ, 'database', 'oficial')

_FECHA = re.compile(r"(TRUNC\(SYSDATE\)|SYSDATE|SYSTIMESTAMP)((?:\s*[+-]\s*(?:\d+|INTERVAL '\d+' DAY|INTERVAL '\d+:\d+' HOUR TO MINUTE))*)")
_TERM = re.compile(r"([+-])\s*(\d+|INTERVAL '\d+' DAY|INTERVAL '\d+:\d+' HOUR TO MINUTE)")


def _fecha(m):
    base, resto = m.group(1), m.group(2)
    mods, con_hora = [], base != 'TRUNC(SYSDATE)'
    for sg, t in _TERM.findall(resto):
        if t.startswith('INTERVAL') and 'HOUR' in t:
            h, mi = re.search(r"'(\d+):(\d+)'", t).groups()
            mods += [f"{sg}{int(h)} hours", f"{sg}{int(mi)} minutes"]
            con_hora = True
        else:
            n = re.search(r'\d+', t).group()
            mods.append(f"{sg}{n} day")
    args = ",".join(["'now'", "'localtime'"] + [f"'{x}'" for x in mods])
    return f"{'datetime' if con_hora else 'date'}({args})"


def traducir_insert(linea):
    return _FECHA.sub(_fecha, linea.strip().rstrip(';'))


def conectar(path=None):
    con = sqlite3.connect(path or DB_PATH, check_same_thread=False, isolation_level=None)
    con.row_factory = sqlite3.Row
    con.create_function('regexp', 2, lambda pat, s: None if s is None else (1 if re.search(pat, str(s)) else 0), deterministic=True)
    con.execute('PRAGMA foreign_keys = ON')
    return con


def _script(nombre):
    return open(os.path.join(SQLITE, nombre), encoding='utf8').read()


def crear(path=None):
    destino = path or DB_PATH
    os.makedirs(os.path.dirname(destino), exist_ok=True)
    path = destino + '.nueva'
    for x in (path, path + '-journal'):
        if os.path.exists(x):
            os.remove(x)
    con = conectar(path)
    con.execute('PRAGMA foreign_keys = OFF')
    con.executescript(_script('schema.sql'))
    con.execute('BEGIN')
    n = 0
    for linea in open(os.path.join(OFICIAL, '2.LlenaTablas.sql'), encoding='utf8', errors='ignore'):
        if linea.startswith('INSERT INTO'):
            con.execute(traducir_insert(linea))
            n += 1
    con.execute('COMMIT')
    malas = con.execute('PRAGMA foreign_key_check').fetchall()
    if malas:
        raise RuntimeError(f'{len(malas)} filas con llave foranea rota en los datos')
    con.executescript(_script('views.sql'))
    con.executescript(_script('triggers.sql'))
    for i in range(1, 19):
        con.execute('INSERT INTO rn_stats (rn) VALUES (?)', (f'RN-{i:02d}',))
    con.close()
    for x in (destino, destino + '-journal'):
        if os.path.exists(x):
            os.remove(x)
    os.replace(path, destino)
    return conectar(destino), n


def _valida(path):
    try:
        con = conectar(path)
        ok = con.execute("SELECT COUNT(*) FROM sqlite_master WHERE name IN ('rn_log','v_lotes_disponibles','trg_rn07_organizacion_activa')").fetchone()[0] == 3
        ok = ok and con.execute('SELECT COUNT(*) FROM donacion_parcial').fetchone()[0] > 0
        con.close()
        return ok
    except Exception:
        return False


def abrir():
    """Abre la base; si no existe o quedo incompleta (por ejemplo, se cerro a la mitad), la vuelve a crear."""
    if not (os.path.exists(DB_PATH) and _valida(DB_PATH)):
        crear()
    return conectar()


if __name__ == '__main__':
    con, n = crear()
    print(f'Base creada en {DB_PATH} con {n} filas')
