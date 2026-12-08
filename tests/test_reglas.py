"""Pruebas de las reglas de negocio contra la base real (SQLite). Ejecutar:  python -m unittest discover tests"""
import os, sys, tempfile, unittest
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
os.environ['RESCATA_DB'] = os.path.join(tempfile.mkdtemp(), 'prueba.db')
from backend import server as s


def run(**b):
    return s.accion(b)


class Reglas(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.C = s.CON
        q = lambda sql: cls.C.execute(sql).fetchone()[0]
        cls.activa = q("SELECT o.id_organizacion FROM organizacion o JOIN estado_organizacion e USING(id_estado_organizacion) WHERE e.estado='ACTIVA' AND tiene_refrigeracion=1 LIMIT 1")
        cls.susp = q("SELECT o.id_organizacion FROM organizacion o JOIN estado_organizacion e USING(id_estado_organizacion) WHERE e.estado<>'ACTIVA' LIMIT 1")

    def test_00_vistas_y_datos(self):
        self.assertEqual(self.C.execute('SELECT COUNT(*) FROM donacion_parcial').fetchone()[0], 443)
        self.assertGreater(self.C.execute('SELECT COUNT(*) FROM v_lotes_disponibles').fetchone()[0], 0)

    def test_01_pedido_automatico_confirma(self):
        r = run(accion='pedido_auto', org=self.activa, alimento=96, cantidad=2)
        self.assertTrue(r['ok'], r['mensaje'])
        self.assertEqual(self.C.execute('SELECT COUNT(*) FROM historial_estado_donacion WHERE id_donacion_parcial=?', (r['valor'],)).fetchone()[0], 1)  # RN-18

    def test_02_rn07_organizacion_suspendida(self):
        n = self.C.execute('SELECT COUNT(*) FROM donacion_parcial').fetchone()[0]
        r = run(accion='pedido_auto', org=self.susp, alimento=96, cantidad=1)
        self.assertFalse(r['ok']); self.assertIn('ORA-20007', r['mensaje'])
        self.assertEqual(self.C.execute('SELECT COUNT(*) FROM donacion_parcial').fetchone()[0], n)  # rollback

    def test_03_stock_insuficiente_deshace_todo(self):
        n = self.C.execute('SELECT COUNT(*) FROM detalle_donacion_parcial').fetchone()[0]
        r = run(accion='pedido_auto', org=self.activa, alimento=96, cantidad=99999999)
        self.assertFalse(r['ok']); self.assertIn('ORA-20104', r['mensaje'])
        self.assertEqual(self.C.execute('SELECT COUNT(*) FROM detalle_donacion_parcial').fetchone()[0], n)

    def test_04_comprobante_solo_entregada_y_serie(self):
        p = run(accion='pedido_auto', org=self.activa, alimento=96, cantidad=1)['valor']
        self.assertIn('ORA-20016', run(accion='comprobante', p=p, serie='F001')['mensaje'])
        self.assertTrue(run(accion='estado', p=p, estado='ENTREGADA')['ok'])
        self.assertIn('ORA-02290', run(accion='comprobante', p=p, serie='ab')['mensaje'])
        self.assertTrue(run(accion='comprobante', p=p, serie='F001')['ok'])
        self.assertIn('ORA-20120', run(accion='comprobante', p=p, serie='F001')['mensaje'])
        monto = self.C.execute('SELECT monto_total FROM comprobante WHERE id_donacion_parcial=?', (p,)).fetchone()[0]
        self.assertGreater(monto, 0)  # RN-17

    def test_05_vehiculo_de_otra_organizacion(self):
        p = run(accion='pedido_auto', org=self.activa, alimento=96, cantidad=1)['valor']
        v = self.C.execute('SELECT id_vehiculo FROM vehiculo WHERE id_organizacion IS NOT NULL AND id_organizacion<>? LIMIT 1', (self.activa,)).fetchone()[0]
        pe = self.C.execute('SELECT id_persona_recojo FROM persona_recojo WHERE id_organizacion=? LIMIT 1', (self.activa,)).fetchone()
        r = run(accion='despacho', p=p, vehiculo=v, persona=pe[0] if pe else 1, fecha=__import__('datetime').date.today().isoformat())
        self.assertFalse(r['ok']); self.assertIn('ORA-20013', r['mensaje'])

    def test_05b_rn14_capacidad(self):
        p = run(accion='pedido_auto', org=self.activa, alimento=96, cantidad=3)['valor']
        v = self.C.execute('SELECT id_vehiculo FROM vehiculo WHERE id_organizacion=? LIMIT 1', (self.activa,)).fetchone()
        pe = self.C.execute('SELECT id_persona_recojo FROM persona_recojo WHERE id_organizacion=? LIMIT 1', (self.activa,)).fetchone()
        if not v or not pe:
            self.skipTest('la organizacion de prueba no tiene vehiculo o persona')
        self.C.execute('UPDATE vehiculo SET capacidad_kg = 1 WHERE id_vehiculo = ?', (v[0],))
        r = run(accion='despacho', p=p, vehiculo=v[0], persona=pe[0], fecha=__import__('datetime').date.today().isoformat())
        self.assertFalse(r['ok']); self.assertIn('ORA-20014', r['mensaje'])

    def test_06_publicar_valida_check_y_vencimiento(self):
        d = self.C.execute('SELECT id_donante FROM donante WHERE id_estado_donante=1 LIMIT 1').fetchone()[0]
        base = dict(accion='publicar', donante=d, ali=1, marca='m', lote='L', cant=5, um=1, peso=5, costo=1, venc='2099-01-01', dir='Av 1')
        self.assertIn('ORA-02290', run(**{**base, 'cant': 0})['mensaje'])
        self.assertIn('ORA-20006', run(**{**base, 'venc': '2020-01-01'})['mensaje'])
        self.assertTrue(run(**base)['ok'])


if __name__ == '__main__':
    unittest.main()
