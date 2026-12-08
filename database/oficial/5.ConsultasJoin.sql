-- =====================================================================
-- RESCATA | Las 10 consultas principales
-- Requiere haber ejecutado antes 07_vistas.sql.
--
--   Con JOIN (6): C01 a C06
--   Sin JOIN  (4): C07 a C10 (leen de vistas)
-- =====================================================================

SET LINESIZE 200
SET PAGESIZE 50
COLUMN nombre_alimento     FORMAT A34
COLUMN nombre_donante      FORMAT A28
COLUMN nombre_organizacion FORMAT A34
COLUMN nombre_categoria    FORMAT A24


-- =====================================================================
--  CONSULTAS CON JOIN
-- =====================================================================

-- C01 INNER JOIN: solicitudes atendidas por organización
SELECT o.nombre_organizacion,
       COUNT(d.id_donacion_parcial) AS donaciones_atendidas
  FROM organizacion o
  INNER JOIN donacion_parcial d ON d.id_organizacion = o.id_organizacion
  INNER JOIN estado_donacion e  ON e.id_estado_donacion = d.id_estado_donacion
 WHERE e.estado IN ('ASIGNADA', 'ENTREGADA')
 GROUP BY o.nombre_organizacion
 ORDER BY donaciones_atendidas DESC, o.nombre_organizacion;

-- C02 LEFT JOIN: organizaciones con o sin solicitudes (detecta inactivas)
SELECT o.nombre_organizacion, t.tipo, COUNT(d.id_donacion_parcial) AS solicitudes
  FROM organizacion o
  INNER JOIN tipo_organizacion t ON t.id_tipo_organizacion = o.id_tipo_organizacion
  LEFT  JOIN donacion_parcial d  ON d.id_organizacion = o.id_organizacion
 GROUP BY o.nombre_organizacion, t.tipo
 ORDER BY solicitudes DESC, o.nombre_organizacion;

-- C03 LEFT JOIN anti-join: donantes registrados que nunca publicaron
SELECT don.nombre_donante, don.ruc
  FROM donante don
  LEFT JOIN donacion_ofrecida l ON l.id_donante = don.id_donante
 WHERE l.id_donacion_ofrecida IS NULL
 ORDER BY don.nombre_donante;

-- C04 CROSS JOIN: combinaciones prohibidas por la regla RN-10
--     (alimento refrigerado x organización sin refrigeración)
SELECT o.nombre_organizacion, a.nombre_alimento
  FROM organizacion o
  CROSS JOIN alimento a
 WHERE a.requiere_refrigeracion = 1
   AND o.tiene_refrigeracion = 0
 ORDER BY o.nombre_organizacion, a.nombre_alimento;

-- C05 JOIN + GROUP BY: valor repartido por categoría
--     (sin contar solicitudes canceladas)
SELECT c.nombre_categoria,
       COUNT(*)                              AS lineas,
       SUM(dd.cantidad * det.costo_unitario) AS valor_soles
  FROM detalle_donacion_parcial dd
 INNER JOIN donacion_parcial p            ON p.id_donacion_parcial = dd.id_donacion_parcial
 INNER JOIN estado_donacion e             ON e.id_estado_donacion = p.id_estado_donacion
 INNER JOIN detalle_donacion_ofrecida det ON det.id_detalle_donacion_ofrecida = dd.id_detalle_donacion_ofrecida
 INNER JOIN alimento a                    ON a.id_alimento = det.id_alimento
 INNER JOIN categoria_alimento c          ON c.id_categoria_alimento = a.id_categoria_alimento
 WHERE e.estado NOT LIKE 'CANCELADA%'
 GROUP BY c.nombre_categoria
 ORDER BY valor_soles DESC;

-- C06 JOIN + COUNT, SUM, MAX, MIN, AVG: resumen de oferta por categoría
SELECT c.nombre_categoria,
       COUNT(*)                          AS lineas,
       SUM(det.cantidad)                 AS unidades,
       MAX(det.costo_unitario)           AS costo_max,
       MIN(det.costo_unitario)           AS costo_min,
       ROUND(AVG(det.costo_unitario), 2) AS costo_prom
  FROM detalle_donacion_ofrecida det
 INNER JOIN alimento a           ON a.id_alimento = det.id_alimento
 INNER JOIN categoria_alimento c ON c.id_categoria_alimento = a.id_categoria_alimento
 GROUP BY c.nombre_categoria
 ORDER BY lineas DESC, c.nombre_categoria;


-- =====================================================================
--  CONSULTAS SIN JOIN (sobre vistas)
-- =====================================================================

-- C07 Alerta de vencimientos a 30 días
SELECT nombre_alimento, nombre_donante, saldo,
       ROUND(dias_para_vencer) AS dias,
       CASE WHEN dias_para_vencer <= 15 THEN 'CRITICA'
            ELSE 'ALTA' END    AS urgencia
  FROM v_lotes_disponibles
 WHERE dias_para_vencer <= 30
 ORDER BY dias_para_vencer;

-- C08 Resumen del stock vigente por nivel de urgencia
SELECT urgencia, COUNT(*) AS lineas, SUM(valor) AS valor_soles
  FROM (SELECT saldo * costo_unitario AS valor,
               CASE WHEN dias_para_vencer <= 15 THEN 'CRITICA'
                    WHEN dias_para_vencer <= 30 THEN 'ALTA'
                    WHEN dias_para_vencer <= 60 THEN 'MEDIA'
                    ELSE 'NORMAL' END AS urgencia
          FROM v_lotes_disponibles)
 GROUP BY urgencia
 ORDER BY DECODE(urgencia, 'CRITICA', 1, 'ALTA', 2, 'MEDIA', 3, 4);

-- C09 Control de comprobantes: monto emitido vs. recalculado (regla RN-17)
SELECT comprobante, nombre_donante, receptora, monto_emitido, monto_recalculado,
       CASE WHEN monto_emitido = monto_recalculado
            THEN 'Coincide' ELSE 'Difiere' END AS control
  FROM v_comprobante_valorizado
 ORDER BY comprobante;

-- C10 Ranking de organizaciones por valor recibido (RANK)
SELECT receptora,
       SUM(monto_emitido)                             AS recibido_soles,
       RANK() OVER (ORDER BY SUM(monto_emitido) DESC) AS puesto
  FROM v_comprobante_valorizado
 GROUP BY receptora
 ORDER BY puesto;
