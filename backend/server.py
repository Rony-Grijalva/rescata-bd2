"""Servidor de RESCATA: API JSON + archivos del frontend. Solo usa la libreria estandar de Python.
Uso:  python backend/server.py   (puerto 8000, o el que indique la variable PORT)"""
import json, os, re, sys, threading, datetime
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from urllib.parse import urlparse

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from backend import db, engine

RAIZ = db.RAIZ
FRONT = os.path.join(RAIZ, 'frontend')
LOCK = threading.RLock()
CON = db.abrir()
REF = json.load(open(os.path.join(RAIZ, 'backend', 'referencia.json'), encoding='utf8'))
FILES = ['oficial/1.CreaTablas.sql', 'oficial/2.LlenaTablas.sql', 'oficial/3.PoneReglas.sql', 'oficial/4.CreaVistas.sql',
         'oficial/5.ConsultasJoin.sql', 'extension/6.PlsqlBloques.sql', 'extension/7.Funciones.sql',
         'extension/8.Procedimientos.sql', 'extension/9.Cursores.sql', 'extension/10.PruebasPlsql.sql']
MIME = {'.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8',
        '.json': 'application/json; charset=utf-8', '.svg': 'image/svg+xml', '.txt': 'text/plain; charset=utf-8'}


def q(sql, p=()):
    return [list(r) for r in CON.execute(sql, p).fetchall()]


# dias desde hoy a medianoche (igual que TRUNC(SYSDATE))
OFF = "ROUND(julianday({c}) - julianday(date('now','localtime')), 4)"


def estado():
    D = {}
    mp = lambda s: {r[0]: r[1] for r in q(s)}
    D['est_don'] = mp('SELECT id_estado_donacion, estado FROM estado_donacion')
    D['est_ofe'] = mp('SELECT id_estado_donacion_ofrecida, estado FROM estado_donacion_ofrecida')
    D['est_org'] = mp('SELECT id_estado_organizacion, estado FROM estado_organizacion')
    D['est_dnt'] = mp('SELECT id_estado_donante, estado FROM estado_donante')
    D['um'] = mp('SELECT id_unidad_medida, tipo_medida FROM unidad_medida')
    D['cat'] = mp('SELECT id_categoria_alimento, nombre_categoria FROM categoria_alimento')
    D['tipo_org'] = mp('SELECT id_tipo_organizacion, tipo FROM tipo_organizacion')
    zona = mp("SELECT z.id_zona, z.nombre_zona || ', ' || d.nombre_distrito FROM zona z JOIN distrito d ON d.id_distrito = z.id_distrito")
    D['alimentos'] = q('SELECT id_alimento, nombre_alimento, id_categoria_alimento, requiere_refrigeracion FROM alimento')
    D['donantes'] = q('SELECT id_donante, nombre_donante, ruc, id_estado_donante FROM donante')
    D['ofertas'] = [[r[0], r[1], r[2], r[3], zona.get(r[4]), r[5]] for r in q(
        f'SELECT id_donacion_ofrecida, id_donante, id_estado_donacion_ofrecida, {OFF.format(c="fecha_publicacion")}, id_zona, direccion FROM donacion_ofrecida')]
    # lineas: ..., saldo (v_saldo_linea) y si esta en v_lotes_disponibles
    D['lineas'] = q(f"""SELECT l.id_detalle_donacion_ofrecida, l.id_donacion_ofrecida, l.id_alimento, l.marca, l.codigo_lote,
        {OFF.format(c='l.fecha_vencimiento')}, l.cantidad, l.id_unidad_medida, l.peso_total_kg, l.costo_unitario, s.saldo,
        CASE WHEN v.id_detalle_donacion_ofrecida IS NULL THEN 0 ELSE 1 END
        FROM detalle_donacion_ofrecida l JOIN v_saldo_linea s ON s.id_detalle_donacion_ofrecida = l.id_detalle_donacion_ofrecida
        LEFT JOIN v_lotes_disponibles v ON v.id_detalle_donacion_ofrecida = l.id_detalle_donacion_ofrecida""")
    D['orgs'] = [[r[0], r[1], r[2], r[3], r[4], zona.get(r[5])] for r in q(
        'SELECT id_organizacion, nombre_organizacion, id_estado_organizacion, id_tipo_organizacion, tiene_refrigeracion, id_zona FROM organizacion')]
    D['personas'] = q('SELECT id_persona_recojo, id_organizacion, nombres, apellidos FROM persona_recojo')
    D['vehiculos'] = q('SELECT id_vehiculo, placa, marca, modelo, capacidad_kg, id_organizacion FROM vehiculo')
    D['parciales'] = q(f'SELECT id_donacion_parcial, id_organizacion, {OFF.format(c="fecha_solicitud")}, id_estado_donacion FROM donacion_parcial')
    D['dparciales'] = q('SELECT id_detalle_donacion_parcial, id_donacion_parcial, id_detalle_donacion_ofrecida, cantidad FROM detalle_donacion_parcial')
    D['despachos'] = q(f'SELECT id_despacho, id_donacion_parcial, id_vehiculo, {OFF.format(c="fecha_programada")} FROM despacho')
    D['desresp'] = q('SELECT id_despacho_responsable, id_despacho, id_persona_recojo FROM despacho_responsable')
    D['comprobantes'] = q(f'SELECT id_comprobante, id_donacion_parcial, serie, numero, {OFF.format(c="fecha_emision")}, monto_total FROM comprobante')
    D['hist'] = q("SELECT id_historial, id_donacion_parcial, id_estado_anterior, id_estado_nuevo, substr(fecha_cambio, 12, 8) FROM historial_estado_donacion ORDER BY id_historial")
    D['ref_rn'] = REF['rn']
    D['rn'] = {r[0]: {'ok': r[1], 'err': r[2]} for r in q('SELECT rn, cumplidas, rechazos FROM rn_stats')}
    D['bitacora'] = [{'id': r[0], 'ts': r[1], 'rol': r[2], 'title': r[3], 'ok': bool(r[4]), 'msg': r[5], 'steps': json.loads(r[6])}
                     for r in q('SELECT id, ts, rol, titulo, ok, mensaje, pasos FROM bitacora ORDER BY id DESC LIMIT 30')]
    D['motor'] = 'SQLite ' + CON.execute('select sqlite_version()').fetchone()[0]
    D['hoy'] = datetime.date.today().isoformat()
    return D


def consultas():
    txt = open(os.path.join(RAIZ, 'database', 'oficial', '5.ConsultasJoin.sql'), encoding='utf8').read()
    out = {}
    for cid, titulo, cuerpo in re.findall(r'-- (C\d\d) ([^\n]*)\n(.*?);', txt, re.S):
        cuerpo = re.sub(r"DECODE\(urgencia, 'CRITICA', 1, 'ALTA', 2, 'MEDIA', 3, 4\)",
                        "CASE urgencia WHEN 'CRITICA' THEN 1 WHEN 'ALTA' THEN 2 WHEN 'MEDIA' THEN 3 ELSE 4 END", cuerpo)
        cur = CON.execute(cuerpo)
        cols = [d[0] for d in cur.description]
        filas = [list(r) for r in cur.fetchall()]
        out[cid] = {'titulo': titulo, 'cols': cols, 'total': len(filas), 'rows': filas[:15]}
    return out


def accion(b):
    a, rol = b.get('accion'), b.get('rol', 'admin')
    I = lambda k: int(b[k]) if b.get(k) not in (None, '') else None
    N = lambda v: int(v) if float(v) == int(float(v)) else float(v)
    if a == 'reset':
        global CON
        CON.close(); CON, _ = db.crear(); return {'ok': True, 'pasos': [], 'titulo': 'reset', 'valor': None, 'mensaje': None}
    E = engine
    if a == 'pedido_auto':
        t = f"Pedido automático de {N(b['cantidad'])} unidades"
        return E.ejecutar(CON, rol, t, lambda c: (lambda p: (E.sp_asignar_automatico(c, p, I('alimento'), N(b['cantidad'])), p)[1])(E.sp_registrar_solicitud(c, I('org'))))
    if a == 'pedido_manual':
        def f(c):
            p = E.sp_registrar_solicitud(c, I('org'))
            for it in b['items']:
                E.sp_asignar_linea(c, p, int(it['l']), N(it['c']))
            return p
        return E.ejecutar(CON, rol, f"Solicitud manual de {len(b['items'])} lotes", f)
    if a == 'estado':
        return E.ejecutar(CON, rol, f"Cambiar estado de la solicitud #{b['p']} a {b['estado']}", lambda c: E.sp_cambiar_estado(c, I('p'), b['estado']))
    if a == 'cancelar':
        return E.ejecutar(CON, rol, f"Cancelar solicitud #{b['p']}", lambda c: E.sp_cambiar_estado(c, I('p'), 'CANCELADA: A SOLICITUD'))
    if a == 'comprobante':
        return E.ejecutar(CON, rol, f"Emitir comprobante de la solicitud #{b['p']}", lambda c: E.sp_emitir_comprobante(c, I('p'), (b.get('serie') or '').upper()))
    if a == 'despacho':
        return E.ejecutar(CON, rol, f"Programar recojo de la solicitud #{b['p']}", lambda c: E.sp_registrar_despacho(c, I('p'), I('vehiculo'), b['fecha'], I('persona')))
    if a == 'cerrar_vencidas':
        return E.ejecutar(CON, rol, 'Cerrar ofertas vencidas', lambda c: E.sp_cerrar_ofertas_vencidas(c))
    if a == 'publicar':
        f = {k: b[k] for k in ('ali', 'marca', 'lote', 'cant', 'um', 'peso', 'costo', 'venc', 'dir')}
        return E.ejecutar(CON, rol, 'Publicar oferta de ' + str(CON.execute('SELECT nombre_alimento FROM alimento WHERE id_alimento = ?', (f['ali'],)).fetchone()[0]), lambda c: E.publicar_oferta(c, I('donante'), f))
    if a == 'estado_org':
        return E.ejecutar(CON, rol, f"{'Suspender' if b['estado'] == 'SUSPENDIDA' else 'Activar'} organización #{b['id']}", lambda c: E.cambiar_estado_catalogo(
            c, 'organizacion', 'id_organizacion', 'id_estado_organizacion', 'estado_organizacion', 'id_estado_organizacion', I('id'), b['estado'], 'organización'))
    if a == 'estado_donante':
        return E.ejecutar(CON, rol, f"{'Activar' if b['estado'] == 'ACTIVO' else 'Desactivar'} donante #{b['id']}", lambda c: E.cambiar_estado_catalogo(
            c, 'donante', 'id_donante', 'id_estado_donante', 'estado_donante', 'id_estado_donante', I('id'), b['estado'], 'donante'))
    raise ValueError('acción desconocida: ' + str(a))


class H(BaseHTTPRequestHandler):
    server_version = 'Rescata/1.0'

    def log_message(self, fmt, *a):
        sys.stderr.write('[rescata] ' + fmt % a + '\n')

    def _json(self, obj, code=200):
        data = json.dumps(obj, ensure_ascii=False, default=str).encode('utf8')
        self.send_response(code)
        self.send_header('Content-Type', 'application/json; charset=utf-8')
        self.send_header('Content-Length', str(len(data)))
        self.send_header('Cache-Control', 'no-store')
        self.end_headers()
        self.wfile.write(data)

    def _file(self, path):
        if not os.path.isfile(path):
            return self._json({'error': 'no encontrado'}, 404)
        data = open(path, 'rb').read()
        self.send_response(200)
        self.send_header('Content-Type', MIME.get(os.path.splitext(path)[1], 'application/octet-stream'))
        self.send_header('Content-Length', str(len(data)))
        self.send_header('Cache-Control', 'no-cache')
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        p = urlparse(self.path).path
        try:
            with LOCK:
                if p == '/api/estado':
                    return self._json(estado())
                if p == '/api/consultas':
                    return self._json(consultas())
                if p == '/api/salud':
                    return self._json({'ok': True})
            m = re.fullmatch(r'/api/script/(\d+)', p)
            if m and 1 <= int(m.group(1)) <= 10:
                return self._file(os.path.join(RAIZ, 'database', FILES[int(m.group(1)) - 1]))
            if p == '/':
                p = '/index.html'
            ruta = os.path.normpath(os.path.join(FRONT, p.lstrip('/')))
            if not ruta.startswith(FRONT):
                return self._json({'error': 'prohibido'}, 403)
            return self._file(ruta)
        except Exception as e:
            self._json({'error': str(e)}, 500)

    def do_POST(self):
        p = urlparse(self.path).path
        try:
            n = int(self.headers.get('Content-Length', 0))
            body = json.loads(self.rfile.read(n) or b'{}')
            if p == '/api/accion':
                with LOCK:
                    return self._json(accion(body))
            self._json({'error': 'no encontrado'}, 404)
        except Exception as e:
            self._json({'error': str(e)}, 500)


def main():
    port = int(os.environ.get('PORT', 8000))
    host = os.environ.get('HOST', '127.0.0.1')
    srv = ThreadingHTTPServer((host, port), H)
    print(f'RESCATA en http://localhost:{port}  (base: {db.DB_PATH})')
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == '__main__':
    main()
