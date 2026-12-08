-- =====================================================================
--  REGLAS DE NEGOCIO - BANCO DE ALIMENTOS
--  Oracle Database 21c
--  Ejecutar DESPUÉS del script DDL generado por Data Modeler.
--  En SQL Developer: ejecutar como script (F5).
--
--  Convención: cada regla tiene un código RN-XX y, si lanza error,
--  usa el código ORA-200XX (RN-05 -> -20005), para identificarla
--  fácilmente cuando falle.
-- =====================================================================


-- =====================================================================
--  BLOQUE 0: DATOS BASE DE CATÁLOGOS (no cuenta como regla)
--  Las reglas buscan los estados por nombre, así que deben existir.
-- =====================================================================
INSERT INTO estado_donante VALUES (seq_estado_donante.NEXTVAL, 'ACTIVO');
INSERT INTO estado_donante VALUES (seq_estado_donante.NEXTVAL, 'INACTIVO');

INSERT INTO estado_organizacion VALUES (seq_estado_organizacion.NEXTVAL, 'ACTIVA');
INSERT INTO estado_organizacion VALUES (seq_estado_organizacion.NEXTVAL, 'SUSPENDIDA');

INSERT INTO estado_donacion_ofrecida VALUES (seq_estado_donacion_ofrecida.NEXTVAL, 'PUBLICADA');
INSERT INTO estado_donacion_ofrecida VALUES (seq_estado_donacion_ofrecida.NEXTVAL, 'AGOTADA');
INSERT INTO estado_donacion_ofrecida VALUES (seq_estado_donacion_ofrecida.NEXTVAL, 'CANCELADA');

INSERT INTO estado_donacion VALUES (seq_estado_donacion.NEXTVAL, 'SOLICITADA');
INSERT INTO estado_donacion VALUES (seq_estado_donacion.NEXTVAL, 'APROBADA');
INSERT INTO estado_donacion VALUES (seq_estado_donacion.NEXTVAL, 'DESPACHADA');
INSERT INTO estado_donacion VALUES (seq_estado_donacion.NEXTVAL, 'ENTREGADA');
INSERT INTO estado_donacion VALUES (seq_estado_donacion.NEXTVAL, 'ANULADA');

INSERT INTO tipo_documento VALUES (seq_tipo_documento.NEXTVAL, 'DNI');
INSERT INTO tipo_documento VALUES (seq_tipo_documento.NEXTVAL, 'CE');
INSERT INTO tipo_documento VALUES (seq_tipo_documento.NEXTVAL, 'PASAPORTE');

COMMIT;


-- =====================================================================
--  BLOQUE 1: REGLAS DECLARATIVAS (CHECK)            -> 3 reglas
-- =====================================================================

-- RN-01: El email del donante debe tener formato válido.
ALTER TABLE donante
    ADD CONSTRAINT rn01_donante_email_ck
    CHECK (REGEXP_LIKE(email, '^[^@ ]+@[^@ ]+\.[^@ ]+$'));

-- RN-02: El email de la persona de recojo debe tener formato válido.
ALTER TABLE persona_recojo
    ADD CONSTRAINT rn02_persona_email_ck
    CHECK (REGEXP_LIKE(email, '^[^@ ]+@[^@ ]+\.[^@ ]+$'));

-- RN-03: La serie del comprobante tiene 4 caracteres alfanuméricos (formato SUNAT).
ALTER TABLE comprobante
    ADD CONSTRAINT rn03_comprobante_serie_ck
    CHECK (REGEXP_LIKE(serie, '^[A-Z0-9]{4}$'));


-- =====================================================================
--  BLOQUE 2: REGISTRO DE DONANTES Y ORGANIZACIONES  -> 1 regla
-- =====================================================================

-- RN-04: El número de documento debe corresponder a su tipo
--        (DNI = 8 dígitos, CE = 9 dígitos, PASAPORTE = 6-12 alfanuméricos).
CREATE OR REPLACE TRIGGER trg_rn04_formato_documento
BEFORE INSERT OR UPDATE OF id_tipo_documento, num_documento ON persona_recojo
FOR EACH ROW
DECLARE
    v_tipo tipo_documento.tipo_doc%TYPE;
BEGIN
    SELECT tipo_doc INTO v_tipo
      FROM tipo_documento
     WHERE id_tipo_documento = :NEW.id_tipo_documento;

    IF (v_tipo = 'DNI'       AND NOT REGEXP_LIKE(:NEW.num_documento, '^[0-9]{8}$'))
    OR (v_tipo = 'CE'        AND NOT REGEXP_LIKE(:NEW.num_documento, '^[0-9]{9}$'))
    OR (v_tipo = 'PASAPORTE' AND NOT REGEXP_LIKE(:NEW.num_documento, '^[A-Z0-9]{6,12}$')) THEN
        RAISE_APPLICATION_ERROR(-20004,
            'RN-04: El número de documento no corresponde al tipo ' || v_tipo);
    END IF;
END;
/


-- =====================================================================
--  BLOQUE 3: PUBLICACIÓN DE OFERTAS                 -> 2 reglas
-- =====================================================================

-- RN-05: Solo un donante ACTIVO puede publicar una donación.
CREATE OR REPLACE TRIGGER trg_rn05_donante_activo
BEFORE INSERT ON donacion_ofrecida
FOR EACH ROW
DECLARE
    v_estado estado_donante.estado%TYPE;
BEGIN
    SELECT e.estado INTO v_estado
      FROM donante d
      JOIN estado_donante e ON e.id_estado_donante = d.id_estado_donante
     WHERE d.id_donante = :NEW.id_donante;

    IF v_estado <> 'ACTIVO' THEN
        RAISE_APPLICATION_ERROR(-20005,
            'RN-05: El donante no está activo y no puede publicar donaciones');
    END IF;
END;
/

-- RN-06: No se puede ofrecer un alimento ya vencido.
CREATE OR REPLACE TRIGGER trg_rn06_oferta_no_vencida
BEFORE INSERT OR UPDATE OF fecha_vencimiento ON detalle_donacion_ofrecida
FOR EACH ROW
BEGIN
    IF :NEW.fecha_vencimiento < TRUNC(SYSDATE) THEN
        RAISE_APPLICATION_ERROR(-20006,
            'RN-06: No se puede ofrecer un alimento vencido');
    END IF;
END;
/


-- =====================================================================
--  BLOQUE 4: SOLICITUD Y ASIGNACIÓN PARCIAL         -> 5 reglas
-- =====================================================================

-- RN-07: Solo una organización ACTIVA puede solicitar donaciones.
CREATE OR REPLACE TRIGGER trg_rn07_organizacion_activa
BEFORE INSERT ON donacion_parcial
FOR EACH ROW
DECLARE
    v_estado estado_organizacion.estado%TYPE;
BEGIN
    SELECT e.estado INTO v_estado
      FROM organizacion o
      JOIN estado_organizacion e ON e.id_estado_organizacion = o.id_estado_organizacion
     WHERE o.id_organizacion = :NEW.id_organizacion;

    IF v_estado <> 'ACTIVA' THEN
        RAISE_APPLICATION_ERROR(-20007,
            'RN-07: La organización no está activa y no puede solicitar donaciones');
    END IF;
END;
/

-- RN-08: No se puede asignar un lote que ya venció.
CREATE OR REPLACE TRIGGER trg_rn08_asignacion_no_vencida
BEFORE INSERT OR UPDATE OF id_detalle_donacion_ofrecida ON detalle_donacion_parcial
FOR EACH ROW
DECLARE
    v_vence DATE;
BEGIN
    SELECT fecha_vencimiento INTO v_vence
      FROM detalle_donacion_ofrecida
     WHERE id_detalle_donacion_ofrecida = :NEW.id_detalle_donacion_ofrecida;

    IF v_vence < TRUNC(SYSDATE) THEN
        RAISE_APPLICATION_ERROR(-20008,
            'RN-08: El lote está vencido y no puede asignarse');
    END IF;
END;
/

-- RN-09: Solo se puede asignar de una oferta en estado PUBLICADA.
CREATE OR REPLACE TRIGGER trg_rn09_oferta_publicada
BEFORE INSERT OR UPDATE OF id_detalle_donacion_ofrecida ON detalle_donacion_parcial
FOR EACH ROW
DECLARE
    v_estado estado_donacion_ofrecida.estado%TYPE;
BEGIN
    SELECT e.estado INTO v_estado
      FROM detalle_donacion_ofrecida d
      JOIN donacion_ofrecida o        ON o.id_donacion_ofrecida = d.id_donacion_ofrecida
      JOIN estado_donacion_ofrecida e ON e.id_estado_donacion_ofrecida = o.id_estado_donacion_ofrecida
     WHERE d.id_detalle_donacion_ofrecida = :NEW.id_detalle_donacion_ofrecida;

    IF v_estado <> 'PUBLICADA' THEN
        RAISE_APPLICATION_ERROR(-20009,
            'RN-09: La oferta no está publicada (estado: ' || v_estado || ')');
    END IF;
END;
/

-- RN-10: Un alimento que requiere refrigeración solo puede asignarse
--        a una organización que tenga refrigeración.
CREATE OR REPLACE TRIGGER trg_rn10_refrigeracion
BEFORE INSERT OR UPDATE OF id_detalle_donacion_ofrecida, id_donacion_parcial
ON detalle_donacion_parcial
FOR EACH ROW
DECLARE
    v_requiere NUMBER(1);
    v_tiene    NUMBER(1);
BEGIN
    SELECT a.requiere_refrigeracion INTO v_requiere
      FROM detalle_donacion_ofrecida d
      JOIN alimento a ON a.id_alimento = d.id_alimento
     WHERE d.id_detalle_donacion_ofrecida = :NEW.id_detalle_donacion_ofrecida;

    SELECT o.tiene_refrigeracion INTO v_tiene
      FROM donacion_parcial p
      JOIN organizacion o ON o.id_organizacion = p.id_organizacion
     WHERE p.id_donacion_parcial = :NEW.id_donacion_parcial;

    IF v_requiere = 1 AND v_tiene = 0 THEN
        RAISE_APPLICATION_ERROR(-20010,
            'RN-10: El alimento requiere refrigeración y la organización no la tiene');
    END IF;
END;
/

-- RN-11: La suma asignada de un lote (sin contar donaciones ANULADAS)
--        no puede superar la cantidad ofrecida.
--        Trigger compuesto: evita el error de tabla mutante (ORA-04091)
--        y bloquea el lote ofrecido para que dos asignaciones simultáneas
--        no reserven el mismo saldo.
CREATE OR REPLACE TRIGGER trg_rn11_saldo_oferta
FOR INSERT OR UPDATE OF cantidad, id_detalle_donacion_ofrecida ON detalle_donacion_parcial
COMPOUND TRIGGER
    TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    g_ids   t_ids;
    v_dummy NUMBER;

    BEFORE EACH ROW IS
    BEGIN
        SELECT 1 INTO v_dummy
          FROM detalle_donacion_ofrecida
         WHERE id_detalle_donacion_ofrecida = :NEW.id_detalle_donacion_ofrecida
           FOR UPDATE;
        g_ids(g_ids.COUNT + 1) := :NEW.id_detalle_donacion_ofrecida;
    END BEFORE EACH ROW;

    AFTER STATEMENT IS
        v_ofrecida NUMBER;
        v_asignada NUMBER;
    BEGIN
        FOR i IN 1 .. g_ids.COUNT LOOP
            SELECT cantidad INTO v_ofrecida
              FROM detalle_donacion_ofrecida
             WHERE id_detalle_donacion_ofrecida = g_ids(i);

            SELECT NVL(SUM(dp.cantidad), 0) INTO v_asignada
              FROM detalle_donacion_parcial dp
              JOIN donacion_parcial p ON p.id_donacion_parcial = dp.id_donacion_parcial
              JOIN estado_donacion e  ON e.id_estado_donacion = p.id_estado_donacion
             WHERE dp.id_detalle_donacion_ofrecida = g_ids(i)
               AND e.estado <> 'ANULADA';

            IF v_asignada > v_ofrecida THEN
                RAISE_APPLICATION_ERROR(-20011,
                    'RN-11: Saldo insuficiente en el lote ' || g_ids(i) ||
                    ' (ofrecido ' || v_ofrecida || ', asignado ' || v_asignada || ')');
            END IF;
        END LOOP;
    END AFTER STATEMENT;
END trg_rn11_saldo_oferta;
/


-- =====================================================================
--  BLOQUE 5: DESPACHO Y RECOJO                      -> 4 reglas
-- =====================================================================

-- RN-12: La persona responsable del recojo debe pertenecer a la misma
--        organización que hizo la solicitud.
CREATE OR REPLACE TRIGGER trg_rn12_persona_misma_org
BEFORE INSERT OR UPDATE ON despacho_responsable
FOR EACH ROW
DECLARE
    v_org_persona NUMBER;
    v_org_parcial NUMBER;
BEGIN
    SELECT id_organizacion INTO v_org_persona
      FROM persona_recojo
     WHERE id_persona_recojo = :NEW.id_persona_recojo;

    SELECT p.id_organizacion INTO v_org_parcial
      FROM despacho d
      JOIN donacion_parcial p ON p.id_donacion_parcial = d.id_donacion_parcial
     WHERE d.id_despacho = :NEW.id_despacho;

    IF v_org_persona <> v_org_parcial THEN
        RAISE_APPLICATION_ERROR(-20012,
            'RN-12: La persona de recojo no pertenece a la organización solicitante');
    END IF;
END;
/

-- RN-13: El vehículo debe ser de la organización solicitante o del
--        banco de alimentos (vehiculo.id_organizacion NULL).
CREATE OR REPLACE TRIGGER trg_rn13_vehiculo_org
BEFORE INSERT OR UPDATE OF id_vehiculo, id_donacion_parcial ON despacho
FOR EACH ROW
DECLARE
    v_org_vehiculo NUMBER;
    v_org_parcial  NUMBER;
BEGIN
    SELECT id_organizacion INTO v_org_vehiculo
      FROM vehiculo WHERE id_vehiculo = :NEW.id_vehiculo;

    SELECT id_organizacion INTO v_org_parcial
      FROM donacion_parcial WHERE id_donacion_parcial = :NEW.id_donacion_parcial;

    IF v_org_vehiculo IS NOT NULL AND v_org_vehiculo <> v_org_parcial THEN
        RAISE_APPLICATION_ERROR(-20013,
            'RN-13: El vehículo pertenece a otra organización');
    END IF;
END;
/

-- RN-14: El peso estimado de la donación no puede superar la capacidad
--        del vehículo. El peso se prorratea: cantidad asignada /
--        cantidad ofrecida * peso_total_kg. Exige que todos los lotes
--        tengan peso registrado.
CREATE OR REPLACE TRIGGER trg_rn14_capacidad_vehiculo
BEFORE INSERT OR UPDATE OF id_vehiculo, id_donacion_parcial ON despacho
FOR EACH ROW
DECLARE
    v_capacidad vehiculo.capacidad_kg%TYPE;
    v_peso      NUMBER;
    v_sin_peso  NUMBER;
BEGIN
    SELECT capacidad_kg INTO v_capacidad
      FROM vehiculo WHERE id_vehiculo = :NEW.id_vehiculo;

    SELECT NVL(SUM(dp.cantidad / dof.cantidad * dof.peso_total_kg), 0),
           COUNT(CASE WHEN dof.peso_total_kg IS NULL THEN 1 END)
      INTO v_peso, v_sin_peso
      FROM detalle_donacion_parcial dp
      JOIN detalle_donacion_ofrecida dof
        ON dof.id_detalle_donacion_ofrecida = dp.id_detalle_donacion_ofrecida
     WHERE dp.id_donacion_parcial = :NEW.id_donacion_parcial;

    IF v_sin_peso > 0 THEN
        RAISE_APPLICATION_ERROR(-20014,
            'RN-14: Hay lotes sin peso registrado; no se puede validar la capacidad');
    ELSIF v_capacidad IS NOT NULL AND v_peso > v_capacidad THEN
        RAISE_APPLICATION_ERROR(-20014,
            'RN-14: Peso estimado ' || ROUND(v_peso, 2) ||
            ' kg supera la capacidad del vehículo (' || v_capacidad || ' kg)');
    END IF;
END;
/

-- RN-15: La fecha programada del despacho no puede ser posterior al
--        vencimiento más próximo de los alimentos que transporta.
CREATE OR REPLACE TRIGGER trg_rn15_programacion_vencimiento
BEFORE INSERT OR UPDATE OF fecha_programada, id_donacion_parcial ON despacho
FOR EACH ROW
DECLARE
    v_min_vence DATE;
BEGIN
    SELECT MIN(dof.fecha_vencimiento) INTO v_min_vence
      FROM detalle_donacion_parcial dp
      JOIN detalle_donacion_ofrecida dof
        ON dof.id_detalle_donacion_ofrecida = dp.id_detalle_donacion_ofrecida
     WHERE dp.id_donacion_parcial = :NEW.id_donacion_parcial;

    IF v_min_vence IS NOT NULL
       AND TRUNC(CAST(:NEW.fecha_programada AS DATE)) > v_min_vence THEN
        RAISE_APPLICATION_ERROR(-20015,
            'RN-15: El despacho se programa después del vencimiento (' ||
            TO_CHAR(v_min_vence, 'DD/MM/YYYY') || ')');
    END IF;
END;
/


-- =====================================================================
--  BLOQUE 6: COMPROBANTE                            -> 2 reglas
-- =====================================================================

-- RN-16: Solo se emite comprobante de una donación ENTREGADA.
CREATE OR REPLACE TRIGGER trg_rn16_comprobante_entregada
BEFORE INSERT ON comprobante
FOR EACH ROW
DECLARE
    v_estado estado_donacion.estado%TYPE;
BEGIN
    SELECT e.estado INTO v_estado
      FROM donacion_parcial p
      JOIN estado_donacion e ON e.id_estado_donacion = p.id_estado_donacion
     WHERE p.id_donacion_parcial = :NEW.id_donacion_parcial;

    IF v_estado <> 'ENTREGADA' THEN
        RAISE_APPLICATION_ERROR(-20016,
            'RN-16: Solo se emite comprobante de donaciones entregadas');
    END IF;
END;
/

-- RN-17: El monto del comprobante se calcula automáticamente
--        (cantidad asignada x costo unitario); el usuario no lo digita.
CREATE OR REPLACE TRIGGER trg_rn17_monto_comprobante
BEFORE INSERT OR UPDATE OF id_donacion_parcial, monto_total ON comprobante
FOR EACH ROW
BEGIN
    SELECT NVL(SUM(dp.cantidad * dof.costo_unitario), 0)
      INTO :NEW.monto_total
      FROM detalle_donacion_parcial dp
      JOIN detalle_donacion_ofrecida dof
        ON dof.id_detalle_donacion_ofrecida = dp.id_detalle_donacion_ofrecida
     WHERE dp.id_donacion_parcial = :NEW.id_donacion_parcial;
END;
/


-- =====================================================================
--  BLOQUE 7: TRAZABILIDAD                           -> 1 regla
-- =====================================================================

-- RN-18: Todo cambio de estado de una donación parcial queda registrado
--        con fecha y usuario.
CREATE TABLE historial_estado_donacion
    (
     id_historial        NUMBER(10) GENERATED BY DEFAULT AS IDENTITY,
     id_donacion_parcial NUMBER(10)   NOT NULL,
     id_estado_anterior  NUMBER(10),
     id_estado_nuevo     NUMBER(10)   NOT NULL,
     fecha_cambio        TIMESTAMP    DEFAULT SYSTIMESTAMP NOT NULL,
     usuario             VARCHAR2(128) DEFAULT USER NOT NULL,
     CONSTRAINT historial_estado_pk     PRIMARY KEY (id_historial),
     CONSTRAINT historial_parcial_fk    FOREIGN KEY (id_donacion_parcial)
         REFERENCES donacion_parcial (id_donacion_parcial),
     CONSTRAINT historial_est_ant_fk    FOREIGN KEY (id_estado_anterior)
         REFERENCES estado_donacion (id_estado_donacion),
     CONSTRAINT historial_est_nuevo_fk  FOREIGN KEY (id_estado_nuevo)
         REFERENCES estado_donacion (id_estado_donacion)
    );

CREATE INDEX historial_parcial_ix ON historial_estado_donacion (id_donacion_parcial);

CREATE OR REPLACE TRIGGER trg_rn18_historial_estado
AFTER INSERT OR UPDATE OF id_estado_donacion ON donacion_parcial
FOR EACH ROW
WHEN (OLD.id_estado_donacion IS NULL
      OR OLD.id_estado_donacion <> NEW.id_estado_donacion)
BEGIN
    INSERT INTO historial_estado_donacion
        (id_donacion_parcial, id_estado_anterior, id_estado_nuevo)
    VALUES
        (:NEW.id_donacion_parcial, :OLD.id_estado_donacion, :NEW.id_estado_donacion);
END;
/


-- =====================================================================
--  RESUMEN DE REGLAS CREADAS
-- ---------------------------------------------------------------------
--  Bloque 1  Reglas declarativas (CHECK) .......... RN-01 a RN-03 :  3
--  Bloque 2  Registro ............................. RN-04         :  1
--  Bloque 3  Publicación de ofertas ............... RN-05 a RN-06 :  2
--  Bloque 4  Solicitud y asignación ............... RN-07 a RN-11 :  5
--  Bloque 5  Despacho y recojo .................... RN-12 a RN-15 :  4
--  Bloque 6  Comprobante .......................... RN-16 a RN-17 :  2
--  Bloque 7  Trazabilidad ......................... RN-18         :  1
-- ---------------------------------------------------------------------
--  TOTAL ...................................................... 18
--    3 CHECK + 15 triggers (1 compuesto) + 1 tabla de historial
-- =====================================================================

-- Verificación: listar los objetos de reglas creados
SELECT 'CHECK' AS tipo, constraint_name AS nombre
  FROM user_constraints WHERE constraint_name LIKE 'RN%'
UNION ALL
SELECT 'TRIGGER', trigger_name
  FROM user_triggers WHERE trigger_name LIKE 'TRG_RN%'
ORDER BY 2;
