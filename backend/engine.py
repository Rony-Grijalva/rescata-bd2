"""Procedimientos de RESCATA (script 8 y 9) y registro de lo que ocurre dentro de la base.
Cada accion se ejecuta en una transaccion real de SQLite. Los triggers (database/sqlite/triggers.sql) validan las
reglas; este modulo solo orquesta, como lo hacen los procedimientos almacenados del script 8."""
import json, re, time, datetime


class Ora(Exception):
    def __init__(self, code, msg):
        super().__init__(f'ORA-{code:05d}: {msg}')
        self.code, self.msg = code, msg


def _mapear(e):
    """Convierte un error de SQLite al ORA equivalente."""
    t = str(e)
    m = re.match(r'ORA-(\d{5}): (.*)', t, re.S)
    if m:
        return Ora(int(m.group(1)), m.group(2))
    m = re.match(r'CHECK constraint failed: (\w+)', t)
    if m:
        return Ora(2290, f'restricción de control (RESCATA.{m.group(1).upper()}) violada')
    if t.startswith('UNIQUE constraint failed'):
        return Ora(1, 'restricción única violada (' + t.split(': ', 1)[1] + ')')
    if t.startswith('FOREIGN KEY'):
        return Ora(2291, 'restricción de integridad violada: no se encontró la clave padre')
    if t.startswith('NOT NULL constraint failed'):
        return Ora(1400, 'no se puede insertar NULL en ' + t.split(': ', 1)[1])
    return Ora(600, t)


class Ctx:
    def __init__(self, con):
        self.con, self.steps, self.dep = con, [], 0
        self.ok_rn = []
        r = con.execute('SELECT IFNULL(MAX(id),0) FROM rn_log').fetchone()
        self.ultimo = r[0]

    # ---- registro ----
    def st(self, k, n, f=None, d=None, ok=True, sql=None):
        self.steps.append({'k': k, 'n': n, 'f': f, 'd': d, 'ok': ok, 'sql': sql, 'dep': self.dep})

    def drenar(self):
        for r in self.con.execute('SELECT id, rn, trigger_name, detalle FROM rn_log WHERE id > ? ORDER BY rn, id', (self.ultimo,)).fetchall():
            self.ultimo = max(self.ultimo, r['id'])
            self.ok_rn.append(r['rn'])
            self.st('trg', r['trigger_name'], 3, f"{r['rn']} cumple: {r['detalle']}")

    def sql(self, nombre, detalle, oracle, real, params=()):
        """Ejecuta una sentencia, deja el paso SQL y los triggers que se dispararon."""
        try:
            cur = self.con.execute(real, params)
        except Exception as e:
            self.drenar()
            raise self._detallar(_mapear(e), params)
        self.drenar()
        self.st('sql', nombre, None, detalle, True, oracle)
        return cur

    def _detallar(self, ora, params):
        """RAISE de SQLite solo admite texto fijo: aqui se completan los numeros del mensaje (lote, kg, fecha)."""
        try:
            if ora.code == 20011:                      # params: (id, parcial, linea, cantidad)
                l, c = params[2], params[3]
                of = self.uno('SELECT cantidad FROM detalle_donacion_ofrecida WHERE id_detalle_donacion_ofrecida = ?', (l,))
                asig = self.uno("""SELECT IFNULL(SUM(dp.cantidad),0) FROM detalle_donacion_parcial dp
                    JOIN donacion_parcial p ON p.id_donacion_parcial = dp.id_donacion_parcial
                    JOIN estado_donacion e ON e.id_estado_donacion = p.id_estado_donacion
                    WHERE dp.id_detalle_donacion_ofrecida = ? AND e.estado <> 'ANULADA'""", (l,)) + c
                return Ora(20011, f'RN-11: Saldo insuficiente en el lote {l} (ofrecido {of:g}, asignado {asig:g})')
            if ora.code == 20014 and 'supera' in ora.msg:   # params: (id, parcial, vehiculo, fecha)
                peso = self.uno("""SELECT SUM(dp.cantidad * 1.0 / dof.cantidad * dof.peso_total_kg) FROM detalle_donacion_parcial dp
                    JOIN detalle_donacion_ofrecida dof ON dof.id_detalle_donacion_ofrecida = dp.id_detalle_donacion_ofrecida
                    WHERE dp.id_donacion_parcial = ?""", (params[1],))
                cap = self.uno('SELECT capacidad_kg FROM vehiculo WHERE id_vehiculo = ?', (params[2],))
                return Ora(20014, f'RN-14: Peso estimado {peso:.2f} kg supera la capacidad del vehículo ({cap:g} kg)')
            if ora.code == 20015:
                v = self.uno("""SELECT MIN(dof.fecha_vencimiento) FROM detalle_donacion_parcial dp
                    JOIN detalle_donacion_ofrecida dof ON dof.id_detalle_donacion_ofrecida = dp.id_detalle_donacion_ofrecida
                    WHERE dp.id_donacion_parcial = ?""", (params[1],))
                d = str(v)[:10].split('-')
                return Ora(20015, f'RN-15: El despacho se programa después del vencimiento ({d[2]}/{d[1]}/{d[0]})')
        except Exception:
            pass
        return ora

    def uno(self, real, params=()):
        r = self.con.execute(real, params).fetchone()
        return None if r is None else r[0]

    def nextval(self, tabla, col):
        return (self.uno(f'SELECT IFNULL(MAX({col}),0) FROM {tabla}') or 0) + 1

    def proc(self, nombre, f, args):
        ctx = self
        class _P:
            def __enter__(s):
                ctx.st('proc', nombre, f, args); ctx.dep += 1
            def __exit__(s, *a):
                ctx.dep -= 1
        return _P()

    def err(self, code, msg):
        self.st('err', f'ORA-{code:05d}', None, msg, False)
        raise Ora(code, msg)


def hoy():
    return datetime.date.today()


# ===================== funciones (script 7) =====================
def fn_saldo_linea(c, l):
    v = c.uno('SELECT saldo FROM v_saldo_linea WHERE id_detalle_donacion_ofrecida = ?', (l,))
    c.st('fn', 'fn_saldo_linea', 7, f'línea {l} → saldo {v}')
    return v


# ===================== procedimientos (script 8) =====================
def estado_id(c, nombre):
    return c.uno('SELECT id_estado_donacion FROM estado_donacion WHERE estado = ?', (nombre,))


def sp_registrar_solicitud(c, org):
    with c.proc('sp_registrar_solicitud', 8, f'p_id_organizacion={org}'):
        pen = estado_id(c, 'PENDIENTE')
        if pen is None:
            c.err(100, 'No existe el estado PENDIENTE')
        pid = c.nextval('donacion_parcial', 'id_donacion_parcial')
        c.sql('INSERT donacion_parcial', f'solicitud {pid}',
              f"INSERT INTO donacion_parcial (id_donacion_parcial, id_organizacion, fecha_solicitud, id_estado_donacion)\nVALUES ({pid}, {org}, SYSTIMESTAMP, {pen});",
              "INSERT INTO donacion_parcial (id_donacion_parcial, id_organizacion, fecha_solicitud, id_estado_donacion) VALUES (?,?,datetime('now','localtime'),?)",
              (pid, org, pen))
        return pid


def sp_asignar_linea(c, p, l, cant):
    with c.proc('sp_asignar_linea', 8, f'p_id_parcial={p}, p_id_detalle={l}, p_cantidad={cant}'):
        if cant is None or cant <= 0:
            c.err(20101, 'La cantidad debe ser mayor que cero')
        s = fn_saldo_linea(c, l)
        if s is None or cant > s:
            c.err(20102, f'Saldo insuficiente en la línea {l}')
        did = c.nextval('detalle_donacion_parcial', 'id_detalle_donacion_parcial')
        try:
            c.sql('INSERT detalle_donacion_parcial', f'línea {l} x {cant}',
                  f"INSERT INTO detalle_donacion_parcial (id_detalle_donacion_parcial, id_donacion_parcial, id_detalle_donacion_ofrecida, cantidad)\nVALUES ({did}, {p}, {l}, {cant});",
                  'INSERT INTO detalle_donacion_parcial (id_detalle_donacion_parcial, id_donacion_parcial, id_detalle_donacion_ofrecida, cantidad) VALUES (?,?,?,?)',
                  (did, p, l, cant))
        except Ora as e:
            if e.code == 1:   # dup_val_on_index
                c.st('chk', 'det_parcial_linea_uk', 1, 'UNIQUE (id_donacion_parcial, id_detalle_donacion_ofrecida)', False)
                c.err(20103, f'La línea {l} ya está en la solicitud {p}')
            raise
        return did


def sp_asignar_automatico(c, p, ali, cant):
    with c.proc('sp_asignar_automatico', 8, f'p_id_parcial={p}, p_id_alimento={ali}, p_cantidad={cant}'):
        fila = c.con.execute('SELECT o.tiene_refrigeracion FROM donacion_parcial p JOIN organizacion o ON o.id_organizacion = p.id_organizacion WHERE p.id_donacion_parcial = ?', (p,)).fetchone()
        if fila is None:
            c.err(20105, f'La solicitud {p} no existe')
        refrig = fila[0]
        c.con.execute('SAVEPOINT sp_inicio_auto')
        c.st('tx', 'SAVEPOINT sp_inicio_auto', None, 'punto de retorno')
        lineas = c.con.execute("""
            SELECT det.id_detalle_donacion_ofrecida, s.saldo
              FROM detalle_donacion_ofrecida det
              JOIN donacion_ofrecida o ON o.id_donacion_ofrecida = det.id_donacion_ofrecida
              JOIN estado_donacion_ofrecida eo ON eo.id_estado_donacion_ofrecida = o.id_estado_donacion_ofrecida
              JOIN v_saldo_linea s ON s.id_detalle_donacion_ofrecida = det.id_detalle_donacion_ofrecida
              JOIN alimento a ON a.id_alimento = det.id_alimento
             WHERE det.id_alimento = ? AND eo.estado = 'PUBLICADA' AND s.saldo > 0
               AND det.fecha_vencimiento > datetime('now','localtime')
               AND (a.requiere_refrigeracion = 0 OR ? = 1)
               AND NOT EXISTS (SELECT 1 FROM detalle_donacion_parcial x WHERE x.id_donacion_parcial = ? AND x.id_detalle_donacion_ofrecida = det.id_detalle_donacion_ofrecida)
             ORDER BY det.fecha_vencimiento, det.id_detalle_donacion_ofrecida""", (ali, refrig, p)).fetchall()
        c.st('cur', 'c_lineas', 8, f'cursor con parámetros ({ali}, {p}, {refrig}): {len(lineas)} líneas, vence primero')
        pend, dado = cant, 0
        for ln in lineas:
            if pend <= 0:
                break
            t = min(ln['saldo'], pend)
            sp_asignar_linea(c, p, ln['id_detalle_donacion_ofrecida'], t)
            pend -= t
            dado += t
        if pend > 0:
            c.con.execute('ROLLBACK TO sp_inicio_auto')
            c.st('tx', 'ROLLBACK TO sp_inicio_auto', None, 'se deshace lo asignado', False)
            c.err(20104, f'Stock insuficiente: faltaron {int(pend) if pend == int(pend) else pend} unidades')
        c.con.execute('RELEASE sp_inicio_auto')
        return dado


def sp_cambiar_estado(c, p, nombre):
    with c.proc('sp_cambiar_estado_solicitud', 8, f"p_id_parcial={p}, p_estado='{nombre}'"):
        eid = estado_id(c, nombre)
        if eid is None:
            c.err(20111, f'Estado desconocido: {nombre}')
        ant = c.uno('SELECT id_estado_donacion FROM donacion_parcial WHERE id_donacion_parcial = ?', (p,))
        if ant is None:
            c.err(20110, f'La solicitud {p} no existe')
        c.sql('UPDATE donacion_parcial', f'→ {nombre}',
              f"UPDATE donacion_parcial\n   SET id_estado_donacion = {eid}  -- {nombre}\n WHERE id_donacion_parcial = {p};",
              'UPDATE donacion_parcial SET id_estado_donacion = ? WHERE id_donacion_parcial = ?', (eid, p))


def sp_emitir_comprobante(c, p, serie):
    with c.proc('sp_emitir_comprobante', 8, f"p_id_parcial={p}, p_serie='{serie}'"):
        if c.uno('SELECT 1 FROM donacion_parcial WHERE id_donacion_parcial = ?', (p,)) is None:
            c.err(20110, f'La solicitud {p} no existe')
        num = (c.uno('SELECT IFNULL(MAX(numero),0) FROM comprobante WHERE serie = ?', (serie,)) or 0) + 1
        cid = c.nextval('comprobante', 'id_comprobante')
        try:
            c.sql('INSERT comprobante', f'{serie}-{num:08d}',
                  f"INSERT INTO comprobante (id_comprobante, id_donacion_parcial, serie, numero, fecha_emision, monto_total)\nVALUES ({cid}, {p}, '{serie}', {num}, SYSTIMESTAMP, 0);  -- RN-17 pone el monto",
                  "INSERT INTO comprobante (id_comprobante, id_donacion_parcial, serie, numero, fecha_emision, monto_total) VALUES (?,?,?,?,datetime('now','localtime'),0)",
                  (cid, p, serie, num))
        except Ora as e:
            if e.code == 1 and 'id_donacion_parcial' in e.msg:
                c.err(20120, f'La solicitud {p} ya tiene comprobante')
            if e.code == 2290 and 'RN03' in e.msg:
                c.st('chk', 'rn03_comprobante_serie_ck', 3, 'RN-03: la serie debe tener 4 caracteres alfanuméricos', False)
            raise
        c.st('chk', 'rn03_comprobante_serie_ck', 3, 'RN-03: serie válida')
        c.ok_rn.append('RN-03')
        return cid


def sp_registrar_despacho(c, p, v, fecha, per):
    with c.proc('sp_registrar_despacho', 8, f'p_id_parcial={p}, p_id_vehiculo={v}, p_id_persona={per}'):
        did = c.nextval('despacho', 'id_despacho')
        c.sql('INSERT despacho', f'despacho {did}',
              f"INSERT INTO despacho (id_despacho, id_donacion_parcial, id_vehiculo, fecha_programada)\nVALUES ({did}, {p}, {v}, TIMESTAMP '{fecha} 08:00:00');",
              'INSERT INTO despacho (id_despacho, id_donacion_parcial, id_vehiculo, fecha_programada) VALUES (?,?,?,?)',
              (did, p, v, fecha + ' 08:00:00'))
        rid = c.nextval('despacho_responsable', 'id_despacho_responsable')
        c.sql('INSERT despacho_responsable', f'persona {per}',
              f"INSERT INTO despacho_responsable (id_despacho_responsable, id_despacho, id_persona_recojo)\nVALUES ({rid}, {did}, {per});",
              'INSERT INTO despacho_responsable (id_despacho_responsable, id_despacho, id_persona_recojo) VALUES (?,?,?)',
              (rid, did, per))
        return did


# ===================== cursor del script 9 =====================
def sp_cerrar_ofertas_vencidas(c):
    with c.proc('sp_cerrar_ofertas_vencidas', 9, 'p_cerradas OUT'):
        cerr = c.uno("SELECT id_estado_donacion_ofrecida FROM estado_donacion_ofrecida WHERE estado = 'CERRADO'")
        filas = c.con.execute("""
            SELECT o.id_donacion_ofrecida FROM donacion_ofrecida o
              JOIN estado_donacion_ofrecida eo ON eo.id_estado_donacion_ofrecida = o.id_estado_donacion_ofrecida
             WHERE eo.estado IN ('PUBLICADA','ASIGNADO')
               AND EXISTS (SELECT 1 FROM detalle_donacion_ofrecida det WHERE det.id_donacion_ofrecida = o.id_donacion_ofrecida)
               AND NOT EXISTS (SELECT 1 FROM detalle_donacion_ofrecida det WHERE det.id_donacion_ofrecida = o.id_donacion_ofrecida
                                AND det.fecha_vencimiento >= datetime('now','localtime'))""").fetchall()
        for r in filas:
            c.con.execute('UPDATE donacion_ofrecida SET id_estado_donacion_ofrecida = ? WHERE id_donacion_ofrecida = ?', (cerr, r[0]))
        c.st('cur', 'c_ofertas', 9, f'FOR UPDATE OF ... WHERE CURRENT OF: {len(filas)} ofertas pasan a CERRADO')
        return len(filas)


# ===================== insercion directa (no hay procedimiento en los scripts) =====================
def publicar_oferta(c, don, f):
    oid = c.nextval('donacion_ofrecida', 'id_donacion_ofrecida')
    zona = c.uno('SELECT id_zona FROM donante WHERE id_donante = ?', (don,))
    pub = c.uno("SELECT id_estado_donacion_ofrecida FROM estado_donacion_ofrecida WHERE estado = 'PUBLICADA'")
    c.sql('INSERT donacion_ofrecida', f'oferta {oid}',
          f"INSERT INTO donacion_ofrecida (id_donacion_ofrecida, id_donante, fecha_publicacion, id_estado_donacion_ofrecida, direccion, id_zona)\nVALUES ({oid}, {don}, SYSTIMESTAMP, {pub}, '{f['dir']}', {zona});",
          "INSERT INTO donacion_ofrecida (id_donacion_ofrecida, id_donante, fecha_publicacion, id_estado_donacion_ofrecida, direccion, id_zona) VALUES (?,?,datetime('now','localtime'),?,?,?)",
          (oid, don, pub, f['dir'], zona))
    lid = c.nextval('detalle_donacion_ofrecida', 'id_detalle_donacion_ofrecida')
    c.sql('INSERT detalle_donacion_ofrecida', f'línea {lid}',
          f"INSERT INTO detalle_donacion_ofrecida (id_detalle_donacion_ofrecida, id_donacion_ofrecida, id_alimento, marca, codigo_lote,\n   fecha_vencimiento, cantidad, id_unidad_medida, peso_total_kg, costo_unitario)\nVALUES ({lid}, {oid}, {f['ali']}, '{f['marca']}', '{f['lote']}', DATE '{f['venc']}', {f['cant']}, {f['um']}, {f['peso']}, {f['costo']});",
          'INSERT INTO detalle_donacion_ofrecida (id_detalle_donacion_ofrecida, id_donacion_ofrecida, id_alimento, marca, codigo_lote, fecha_vencimiento, cantidad, id_unidad_medida, peso_total_kg, costo_unitario) VALUES (?,?,?,?,?,?,?,?,?,?)',
          (lid, oid, f['ali'], f['marca'], f['lote'], f['venc'], f['cant'], f['um'], f['peso'], f['costo']))
    return oid


def cambiar_estado_catalogo(c, tabla, idcol, estcol, esttabla, estidcol, id_, nombre, etiqueta):
    eid = c.uno(f'SELECT {estidcol} FROM {esttabla} WHERE estado = ?', (nombre,))
    c.sql(f'UPDATE {tabla}', nombre,
          f"UPDATE {tabla} SET {estcol} = {eid} -- '{nombre}'\n WHERE {idcol} = {id_};",
          f'UPDATE {tabla} SET {estcol} = ? WHERE {idcol} = ?', (eid, id_))


# ===================== ejecutor de acciones =====================
def ejecutar(con, rol, titulo, fn):
    """Corre fn(ctx) dentro de una transaccion. COMMIT si sale bien, ROLLBACK si una regla la rechaza."""
    c = Ctx(con)
    con.execute('BEGIN')
    ok, valor, mensaje = True, None, None
    try:
        valor = fn(c)
        c.drenar()
        c.st('tx', 'COMMIT', None, 'Transacción confirmada')
        con.execute('DELETE FROM rn_log')
        for rn in c.ok_rn:
            con.execute('UPDATE rn_stats SET cumplidas = cumplidas + 1 WHERE rn = ?', (rn,))
        con.execute('COMMIT')
    except Exception as e:
        ok = False
        ora = e if isinstance(e, Ora) else _mapear(e)
        mensaje = str(ora)
        if not c.steps or c.steps[-1]['k'] != 'err':
            c.st('err', f'ORA-{ora.code:05d}', None, ora.msg, False)
        c.st('tx', 'ROLLBACK', None, 'Se deshace toda la transacción', False)
        con.execute('ROLLBACK')
        m = re.search(r'RN-(\d\d)', ora.msg)
        if m:
            con.execute('UPDATE rn_stats SET rechazos = rechazos + 1 WHERE rn = ?', (f'RN-{m.group(1)}',))
        else:
            m = re.search(r'RN(\d\d)', ora.msg.upper())
            if m:
                con.execute('UPDATE rn_stats SET rechazos = rechazos + 1 WHERE rn = ?', (f'RN-{m.group(1)}',))
    con.execute('INSERT INTO bitacora (ts, rol, titulo, ok, mensaje, pasos) VALUES (?,?,?,?,?,?)',
                (time.strftime('%Y-%m-%d %H:%M:%S'), rol, titulo, 1 if ok else 0, mensaje, json.dumps(c.steps, ensure_ascii=False)))
    return {'ok': ok, 'valor': valor, 'mensaje': mensaje, 'titulo': titulo, 'rol': rol, 'pasos': c.steps}
