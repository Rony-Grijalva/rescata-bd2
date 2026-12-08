-- Reglas de negocio RN-04 a RN-18 (3.PoneReglas.sql) como triggers de SQLite.
-- Cada trigger deja una fila en rn_log cuando la regla se cumple (la aplicacion la muestra en
-- "Detras de escena") y lanza RAISE(ABORT, 'ORA-200xx: ...') cuando se viola, con el mismo codigo de Oracle.
-- RAISE solo acepta texto fijo en SQLite; el detalle numerico (lote, kg, fecha) lo agrega engine.py al mostrar el error.
-- SQLite no permite cambiar :NEW en un BEFORE trigger, por eso RN-17 se hace con AFTER INSERT/UPDATE.

CREATE TRIGGER trg_rn04_formato_documento BEFORE INSERT ON persona_recojo
BEGIN
  INSERT INTO rn_log (rn, trigger_name, detalle)
  SELECT 'RN-04', 'trg_rn04_formato_documento', 'documento valido para el tipo'
   WHERE NOT EXISTS (SELECT 1 FROM tipo_documento t WHERE t.id_tipo_documento = NEW.id_tipo_documento AND (
        (t.tipo_doc = 'DNI' AND NOT (NEW.num_documento REGEXP '^[0-9]{8}$'))
     OR (t.tipo_doc = 'CE' AND NOT (NEW.num_documento REGEXP '^[0-9]{9}$'))
     OR (t.tipo_doc = 'PASAPORTE' AND NOT (NEW.num_documento REGEXP '^[A-Z0-9]{6,12}$'))));
  SELECT RAISE(ABORT, 'ORA-20004: RN-04: El número de documento no corresponde al tipo')
   WHERE EXISTS (SELECT 1 FROM tipo_documento t WHERE t.id_tipo_documento = NEW.id_tipo_documento AND (
        (t.tipo_doc = 'DNI' AND NOT (NEW.num_documento REGEXP '^[0-9]{8}$'))
     OR (t.tipo_doc = 'CE' AND NOT (NEW.num_documento REGEXP '^[0-9]{9}$'))
     OR (t.tipo_doc = 'PASAPORTE' AND NOT (NEW.num_documento REGEXP '^[A-Z0-9]{6,12}$'))));
END;

CREATE TRIGGER trg_rn05_donante_activo BEFORE INSERT ON donacion_ofrecida
BEGIN
  INSERT INTO rn_log (rn, trigger_name, detalle)
  SELECT 'RN-05', 'trg_rn05_donante_activo', 'donante activo'
   WHERE (SELECT e.estado FROM donante d JOIN estado_donante e ON e.id_estado_donante = d.id_estado_donante
           WHERE d.id_donante = NEW.id_donante) = 'ACTIVO';
  SELECT RAISE(ABORT, 'ORA-20005: RN-05: El donante no está activo y no puede publicar donaciones')
   WHERE (SELECT e.estado FROM donante d JOIN estado_donante e ON e.id_estado_donante = d.id_estado_donante
           WHERE d.id_donante = NEW.id_donante) <> 'ACTIVO';
END;

CREATE TRIGGER trg_rn06_oferta_no_vencida BEFORE INSERT ON detalle_donacion_ofrecida
BEGIN
  INSERT INTO rn_log (rn, trigger_name, detalle)
  SELECT 'RN-06', 'trg_rn06_oferta_no_vencida', 'fecha de vencimiento vigente'
   WHERE NEW.fecha_vencimiento >= date('now','localtime');
  SELECT RAISE(ABORT, 'ORA-20006: RN-06: No se puede ofrecer un alimento vencido')
   WHERE NEW.fecha_vencimiento < date('now','localtime');
END;

CREATE TRIGGER trg_rn07_organizacion_activa BEFORE INSERT ON donacion_parcial
BEGIN
  INSERT INTO rn_log (rn, trigger_name, detalle)
  SELECT 'RN-07', 'trg_rn07_organizacion_activa', 'organización activa'
   WHERE (SELECT e.estado FROM organizacion o JOIN estado_organizacion e ON e.id_estado_organizacion = o.id_estado_organizacion
           WHERE o.id_organizacion = NEW.id_organizacion) = 'ACTIVA';
  SELECT RAISE(ABORT, 'ORA-20007: RN-07: La organización no está activa y no puede solicitar donaciones')
   WHERE (SELECT e.estado FROM organizacion o JOIN estado_organizacion e ON e.id_estado_organizacion = o.id_estado_organizacion
           WHERE o.id_organizacion = NEW.id_organizacion) <> 'ACTIVA';
END;

CREATE TRIGGER trg_rn08_asignacion_no_vencida BEFORE INSERT ON detalle_donacion_parcial
BEGIN
  INSERT INTO rn_log (rn, trigger_name, detalle)
  SELECT 'RN-08', 'trg_rn08_asignacion_no_vencida', 'lote vigente'
   WHERE (SELECT fecha_vencimiento FROM detalle_donacion_ofrecida WHERE id_detalle_donacion_ofrecida = NEW.id_detalle_donacion_ofrecida) >= date('now','localtime');
  SELECT RAISE(ABORT, 'ORA-20008: RN-08: El lote está vencido y no puede asignarse')
   WHERE (SELECT fecha_vencimiento FROM detalle_donacion_ofrecida WHERE id_detalle_donacion_ofrecida = NEW.id_detalle_donacion_ofrecida) < date('now','localtime');
END;

CREATE TRIGGER trg_rn09_oferta_publicada BEFORE INSERT ON detalle_donacion_parcial
BEGIN
  INSERT INTO rn_log (rn, trigger_name, detalle)
  SELECT 'RN-09', 'trg_rn09_oferta_publicada', 'oferta publicada'
   WHERE (SELECT e.estado FROM detalle_donacion_ofrecida d
            JOIN donacion_ofrecida o ON o.id_donacion_ofrecida = d.id_donacion_ofrecida
            JOIN estado_donacion_ofrecida e ON e.id_estado_donacion_ofrecida = o.id_estado_donacion_ofrecida
           WHERE d.id_detalle_donacion_ofrecida = NEW.id_detalle_donacion_ofrecida) = 'PUBLICADA';
  SELECT RAISE(ABORT, 'ORA-20009: RN-09: La oferta no está publicada')
   WHERE (SELECT e.estado FROM detalle_donacion_ofrecida d
            JOIN donacion_ofrecida o ON o.id_donacion_ofrecida = d.id_donacion_ofrecida
            JOIN estado_donacion_ofrecida e ON e.id_estado_donacion_ofrecida = o.id_estado_donacion_ofrecida
           WHERE d.id_detalle_donacion_ofrecida = NEW.id_detalle_donacion_ofrecida) <> 'PUBLICADA';
END;

CREATE TRIGGER trg_rn10_refrigeracion BEFORE INSERT ON detalle_donacion_parcial
BEGIN
  INSERT INTO rn_log (rn, trigger_name, detalle)
  SELECT 'RN-10', 'trg_rn10_refrigeracion', 'refrigeración compatible'
   WHERE NOT ((SELECT a.requiere_refrigeracion FROM detalle_donacion_ofrecida d JOIN alimento a ON a.id_alimento = d.id_alimento
                WHERE d.id_detalle_donacion_ofrecida = NEW.id_detalle_donacion_ofrecida) = 1
          AND (SELECT o.tiene_refrigeracion FROM donacion_parcial p JOIN organizacion o ON o.id_organizacion = p.id_organizacion
                WHERE p.id_donacion_parcial = NEW.id_donacion_parcial) = 0);
  SELECT RAISE(ABORT, 'ORA-20010: RN-10: El alimento requiere refrigeración y la organización no la tiene')
   WHERE (SELECT a.requiere_refrigeracion FROM detalle_donacion_ofrecida d JOIN alimento a ON a.id_alimento = d.id_alimento
           WHERE d.id_detalle_donacion_ofrecida = NEW.id_detalle_donacion_ofrecida) = 1
     AND (SELECT o.tiene_refrigeracion FROM donacion_parcial p JOIN organizacion o ON o.id_organizacion = p.id_organizacion
           WHERE p.id_donacion_parcial = NEW.id_donacion_parcial) = 0;
END;

-- RN-11 es un COMPOUND TRIGGER en Oracle (AFTER STATEMENT); aqui se evalua despues de cada fila
CREATE TRIGGER trg_rn11_saldo_oferta AFTER INSERT ON detalle_donacion_parcial
BEGIN
  INSERT INTO rn_log (rn, trigger_name, detalle)
  SELECT 'RN-11', 'trg_rn11_saldo_oferta', 'asignado <= ofrecido'
   WHERE (SELECT IFNULL(SUM(dp.cantidad), 0) FROM detalle_donacion_parcial dp
            JOIN donacion_parcial p ON p.id_donacion_parcial = dp.id_donacion_parcial
            JOIN estado_donacion e ON e.id_estado_donacion = p.id_estado_donacion
           WHERE dp.id_detalle_donacion_ofrecida = NEW.id_detalle_donacion_ofrecida AND e.estado <> 'ANULADA')
         <= (SELECT cantidad FROM detalle_donacion_ofrecida WHERE id_detalle_donacion_ofrecida = NEW.id_detalle_donacion_ofrecida);
  SELECT RAISE(ABORT, 'ORA-20011: RN-11: Saldo insuficiente en el lote')
   WHERE (SELECT IFNULL(SUM(dp.cantidad), 0) FROM detalle_donacion_parcial dp
            JOIN donacion_parcial p ON p.id_donacion_parcial = dp.id_donacion_parcial
            JOIN estado_donacion e ON e.id_estado_donacion = p.id_estado_donacion
           WHERE dp.id_detalle_donacion_ofrecida = NEW.id_detalle_donacion_ofrecida AND e.estado <> 'ANULADA')
         > (SELECT cantidad FROM detalle_donacion_ofrecida WHERE id_detalle_donacion_ofrecida = NEW.id_detalle_donacion_ofrecida);
END;

CREATE TRIGGER trg_rn12_persona_misma_org BEFORE INSERT ON despacho_responsable
BEGIN
  INSERT INTO rn_log (rn, trigger_name, detalle)
  SELECT 'RN-12', 'trg_rn12_persona_misma_org', 'persona de la misma organización'
   WHERE (SELECT id_organizacion FROM persona_recojo WHERE id_persona_recojo = NEW.id_persona_recojo)
       = (SELECT p.id_organizacion FROM despacho d JOIN donacion_parcial p ON p.id_donacion_parcial = d.id_donacion_parcial WHERE d.id_despacho = NEW.id_despacho);
  SELECT RAISE(ABORT, 'ORA-20012: RN-12: La persona de recojo no pertenece a la organización solicitante')
   WHERE (SELECT id_organizacion FROM persona_recojo WHERE id_persona_recojo = NEW.id_persona_recojo)
      <> (SELECT p.id_organizacion FROM despacho d JOIN donacion_parcial p ON p.id_donacion_parcial = d.id_donacion_parcial WHERE d.id_despacho = NEW.id_despacho);
END;

CREATE TRIGGER trg_rn13_vehiculo_org BEFORE INSERT ON despacho
BEGIN
  INSERT INTO rn_log (rn, trigger_name, detalle)
  SELECT 'RN-13', 'trg_rn13_vehiculo_org', 'vehículo de la organización o del banco'
   WHERE (SELECT id_organizacion FROM vehiculo WHERE id_vehiculo = NEW.id_vehiculo) IS NULL
      OR (SELECT id_organizacion FROM vehiculo WHERE id_vehiculo = NEW.id_vehiculo)
       = (SELECT id_organizacion FROM donacion_parcial WHERE id_donacion_parcial = NEW.id_donacion_parcial);
  SELECT RAISE(ABORT, 'ORA-20013: RN-13: El vehículo pertenece a otra organización')
   WHERE (SELECT id_organizacion FROM vehiculo WHERE id_vehiculo = NEW.id_vehiculo) IS NOT NULL
     AND (SELECT id_organizacion FROM vehiculo WHERE id_vehiculo = NEW.id_vehiculo)
      <> (SELECT id_organizacion FROM donacion_parcial WHERE id_donacion_parcial = NEW.id_donacion_parcial);
END;

CREATE TRIGGER trg_rn14_capacidad_vehiculo BEFORE INSERT ON despacho
BEGIN
  SELECT RAISE(ABORT, 'ORA-20014: RN-14: Hay lotes sin peso registrado; no se puede validar la capacidad')
   WHERE EXISTS (SELECT 1 FROM detalle_donacion_parcial dp
                   JOIN detalle_donacion_ofrecida dof ON dof.id_detalle_donacion_ofrecida = dp.id_detalle_donacion_ofrecida
                  WHERE dp.id_donacion_parcial = NEW.id_donacion_parcial AND dof.peso_total_kg IS NULL);
  SELECT RAISE(ABORT, 'ORA-20014: RN-14: El peso estimado supera la capacidad del vehículo')
   WHERE (SELECT capacidad_kg FROM vehiculo WHERE id_vehiculo = NEW.id_vehiculo) IS NOT NULL
     AND IFNULL((SELECT SUM(dp.cantidad * 1.0 / dof.cantidad * dof.peso_total_kg) FROM detalle_donacion_parcial dp
                  JOIN detalle_donacion_ofrecida dof ON dof.id_detalle_donacion_ofrecida = dp.id_detalle_donacion_ofrecida
                 WHERE dp.id_donacion_parcial = NEW.id_donacion_parcial), 0)
       > (SELECT capacidad_kg FROM vehiculo WHERE id_vehiculo = NEW.id_vehiculo);
  INSERT INTO rn_log (rn, trigger_name, detalle) VALUES ('RN-14', 'trg_rn14_capacidad_vehiculo', 'peso dentro de la capacidad');
END;

CREATE TRIGGER trg_rn15_programacion_vencimiento BEFORE INSERT ON despacho
BEGIN
  SELECT RAISE(ABORT, 'ORA-20015: RN-15: El despacho se programa después del vencimiento')
   WHERE date(NEW.fecha_programada) > (SELECT MIN(dof.fecha_vencimiento) FROM detalle_donacion_parcial dp
            JOIN detalle_donacion_ofrecida dof ON dof.id_detalle_donacion_ofrecida = dp.id_detalle_donacion_ofrecida
           WHERE dp.id_donacion_parcial = NEW.id_donacion_parcial);
  INSERT INTO rn_log (rn, trigger_name, detalle) VALUES ('RN-15', 'trg_rn15_programacion_vencimiento', 'programado antes del vencimiento');
END;

CREATE TRIGGER trg_rn16_comprobante_entregada BEFORE INSERT ON comprobante
BEGIN
  INSERT INTO rn_log (rn, trigger_name, detalle)
  SELECT 'RN-16', 'trg_rn16_comprobante_entregada', 'solicitud entregada'
   WHERE (SELECT e.estado FROM donacion_parcial p JOIN estado_donacion e ON e.id_estado_donacion = p.id_estado_donacion
           WHERE p.id_donacion_parcial = NEW.id_donacion_parcial) = 'ENTREGADA';
  SELECT RAISE(ABORT, 'ORA-20016: RN-16: Solo se emite comprobante de donaciones entregadas')
   WHERE (SELECT e.estado FROM donacion_parcial p JOIN estado_donacion e ON e.id_estado_donacion = p.id_estado_donacion
           WHERE p.id_donacion_parcial = NEW.id_donacion_parcial) <> 'ENTREGADA';
END;

CREATE TRIGGER trg_rn17_monto_comprobante AFTER INSERT ON comprobante
BEGIN
  UPDATE comprobante SET monto_total = (SELECT IFNULL(SUM(dp.cantidad * dof.costo_unitario), 0)
           FROM detalle_donacion_parcial dp
           JOIN detalle_donacion_ofrecida dof ON dof.id_detalle_donacion_ofrecida = dp.id_detalle_donacion_ofrecida
          WHERE dp.id_donacion_parcial = NEW.id_donacion_parcial)
   WHERE id_comprobante = NEW.id_comprobante;
  INSERT INTO rn_log (rn, trigger_name, detalle) VALUES ('RN-17', 'trg_rn17_monto_comprobante', 'monto_total calculado desde las líneas');
END;

CREATE TRIGGER trg_rn18_historial_insert AFTER INSERT ON donacion_parcial
BEGIN
  INSERT INTO historial_estado_donacion (id_donacion_parcial, id_estado_anterior, id_estado_nuevo)
  VALUES (NEW.id_donacion_parcial, NULL, NEW.id_estado_donacion);
  INSERT INTO rn_log (rn, trigger_name, detalle) VALUES ('RN-18', 'trg_rn18_historial_estado', 'registra NULL → ' || (SELECT estado FROM estado_donacion WHERE id_estado_donacion = NEW.id_estado_donacion));
END;

CREATE TRIGGER trg_rn18_historial_update AFTER UPDATE OF id_estado_donacion ON donacion_parcial
WHEN OLD.id_estado_donacion IS NULL OR OLD.id_estado_donacion <> NEW.id_estado_donacion
BEGIN
  INSERT INTO historial_estado_donacion (id_donacion_parcial, id_estado_anterior, id_estado_nuevo)
  VALUES (NEW.id_donacion_parcial, OLD.id_estado_donacion, NEW.id_estado_donacion);
  INSERT INTO rn_log (rn, trigger_name, detalle) VALUES ('RN-18', 'trg_rn18_historial_estado', 'registra ' ||
    (SELECT estado FROM estado_donacion WHERE id_estado_donacion = OLD.id_estado_donacion) || ' → ' ||
    (SELECT estado FROM estado_donacion WHERE id_estado_donacion = NEW.id_estado_donacion));
END;
