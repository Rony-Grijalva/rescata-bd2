-- Vistas del script 4 (4.CreaVistas.sql) en dialecto SQLite.
-- NVL -> IFNULL, SYSDATE -> datetime('now','localtime'), LPAD -> printf.

CREATE VIEW v_saldo_linea AS
SELECT l.id_detalle_donacion_ofrecida,
       l.id_donacion_ofrecida,
       l.id_alimento,
       l.cantidad                             AS cantidad_publicada,
       IFNULL(SUM(dd.cantidad), 0)            AS cantidad_repartida,
       l.cantidad - IFNULL(SUM(dd.cantidad), 0) AS saldo
  FROM detalle_donacion_ofrecida l
  LEFT JOIN (SELECT dp.id_detalle_donacion_ofrecida, dp.cantidad
               FROM detalle_donacion_parcial dp
               JOIN donacion_parcial p ON p.id_donacion_parcial = dp.id_donacion_parcial
               JOIN estado_donacion e  ON e.id_estado_donacion = p.id_estado_donacion
              WHERE e.estado <> 'ANULADA'
                AND e.estado NOT LIKE 'CANCELADA%') dd
         ON dd.id_detalle_donacion_ofrecida = l.id_detalle_donacion_ofrecida
 GROUP BY l.id_detalle_donacion_ofrecida, l.id_donacion_ofrecida, l.id_alimento, l.cantidad;

CREATE VIEW v_lotes_disponibles AS
SELECT l.id_donacion_ofrecida,
       det.id_detalle_donacion_ofrecida,
       don.nombre_donante,
       dis.nombre_distrito,
       z.nombre_zona,
       a.nombre_alimento,
       a.requiere_refrigeracion,
       m.tipo_medida,
       sl.saldo,
       det.costo_unitario,
       det.fecha_vencimiento,
       ROUND(julianday(det.fecha_vencimiento) - julianday('now','localtime'), 1) AS dias_para_vencer
  FROM donacion_ofrecida l
  INNER JOIN estado_donacion_ofrecida s    ON s.id_estado_donacion_ofrecida = l.id_estado_donacion_ofrecida
  INNER JOIN donante don                   ON don.id_donante = l.id_donante
  INNER JOIN zona z                        ON z.id_zona = l.id_zona
  INNER JOIN distrito dis                  ON dis.id_distrito = z.id_distrito
  INNER JOIN detalle_donacion_ofrecida det ON det.id_donacion_ofrecida = l.id_donacion_ofrecida
  INNER JOIN v_saldo_linea sl              ON sl.id_detalle_donacion_ofrecida = det.id_detalle_donacion_ofrecida
  INNER JOIN alimento a                    ON a.id_alimento = det.id_alimento
  INNER JOIN unidad_medida m               ON m.id_unidad_medida = det.id_unidad_medida
 WHERE s.estado IN ('PUBLICADA', 'ASIGNADO')
   AND sl.saldo > 0
   AND det.fecha_vencimiento > datetime('now','localtime');

CREATE VIEW v_demanda_organizacion AS
SELECT o.id_organizacion,
       o.nombre_organizacion,
       e.estado                                       AS estado_solicitud,
       COUNT(DISTINCT d.id_donacion_parcial)          AS solicitudes,
       IFNULL(SUM(dd.cantidad * det.costo_unitario), 0) AS valor_repartido_soles
  FROM organizacion o
  INNER JOIN donacion_parcial d            ON d.id_organizacion = o.id_organizacion
  INNER JOIN estado_donacion e             ON e.id_estado_donacion = d.id_estado_donacion
  LEFT  JOIN detalle_donacion_parcial dd   ON dd.id_donacion_parcial = d.id_donacion_parcial
  LEFT  JOIN detalle_donacion_ofrecida det ON det.id_detalle_donacion_ofrecida = dd.id_detalle_donacion_ofrecida
 GROUP BY o.id_organizacion, o.nombre_organizacion, e.estado;

CREATE VIEW v_comprobante_valorizado AS
SELECT c.id_comprobante,
       c.serie || '-' || printf('%08d', c.numero) AS comprobante,
       c.fecha_emision,
       don.nombre_donante,
       don.ruc,
       o.nombre_organizacion                     AS receptora,
       c.monto_total                             AS monto_emitido,
       SUM(dd.cantidad * det.costo_unitario)     AS monto_recalculado
  FROM comprobante c
  INNER JOIN donacion_parcial d            ON d.id_donacion_parcial = c.id_donacion_parcial
  INNER JOIN organizacion o                ON o.id_organizacion = d.id_organizacion
  INNER JOIN detalle_donacion_parcial dd   ON dd.id_donacion_parcial = d.id_donacion_parcial
  INNER JOIN detalle_donacion_ofrecida det ON det.id_detalle_donacion_ofrecida = dd.id_detalle_donacion_ofrecida
  INNER JOIN donacion_ofrecida l           ON l.id_donacion_ofrecida = det.id_donacion_ofrecida
  INNER JOIN donante don                   ON don.id_donante = l.id_donante
 GROUP BY c.id_comprobante, c.serie, c.numero, c.fecha_emision, c.monto_total,
          don.nombre_donante, don.ruc, o.nombre_organizacion;
