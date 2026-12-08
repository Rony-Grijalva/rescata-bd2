-- Generado por tools/build_sqlite.py a partir de database/oficial/1.CreaTablas.sql y 3.PoneReglas.sql (RN-01 a RN-03).
-- No editar a mano.
PRAGMA foreign_keys = OFF;

CREATE TABLE alimento (
    id_alimento INTEGER NOT NULL,
    nombre_alimento TEXT NOT NULL,
    id_categoria_alimento INTEGER NOT NULL,
    requiere_refrigeracion INTEGER NOT NULL DEFAULT 0,
    CONSTRAINT alimento_refrig_ck CHECK (requiere_refrigeracion IN (0, 1)),
    CONSTRAINT alimento_pk PRIMARY KEY (id_alimento),
    CONSTRAINT alimento_nombre_uk UNIQUE (nombre_alimento),
    CONSTRAINT alimento_categoria_fk FOREIGN KEY (id_categoria_alimento) REFERENCES categoria_alimento (id_categoria_alimento)
);

CREATE TABLE categoria_alimento (
    id_categoria_alimento INTEGER NOT NULL,
    nombre_categoria TEXT NOT NULL,
    CONSTRAINT categoria_alimento_pk PRIMARY KEY (id_categoria_alimento),
    CONSTRAINT categoria_alimento_uk UNIQUE (nombre_categoria)
);

CREATE TABLE comprobante (
    id_comprobante INTEGER NOT NULL,
    id_donacion_parcial INTEGER NOT NULL,
    serie TEXT NOT NULL,
    numero INTEGER NOT NULL,
    fecha_emision TEXT NOT NULL DEFAULT (datetime('now','localtime')),
    monto_total NUMERIC,
    CONSTRAINT comprobante_monto_ck CHECK (monto_total >= 0),
    CONSTRAINT comprobante_pk PRIMARY KEY (id_comprobante),
    CONSTRAINT comprobante_donacion_uk UNIQUE (id_donacion_parcial),
    CONSTRAINT comprobante_serie_numero_uk UNIQUE (serie,numero),
    CONSTRAINT comprobante_parcial_fk FOREIGN KEY (id_donacion_parcial) REFERENCES donacion_parcial (id_donacion_parcial),
    CONSTRAINT rn03_comprobante_serie_ck CHECK ((serie REGEXP '^[A-Z0-9]{4}$'))
);

CREATE TABLE despacho (
    id_despacho INTEGER NOT NULL,
    id_donacion_parcial INTEGER NOT NULL,
    id_vehiculo INTEGER NOT NULL,
    fecha_programada TEXT NOT NULL,
    fecha_llegada TEXT,
    fecha_salida TEXT,
    fecha_arribo TEXT,
    CONSTRAINT despacho_arribo_ck CHECK (fecha_arribo >= fecha_salida),
    CONSTRAINT despacho_salida_ck CHECK (fecha_salida >= fecha_llegada),
    CONSTRAINT despacho_pk PRIMARY KEY (id_despacho),
    CONSTRAINT despacho_parcial_fk FOREIGN KEY (id_donacion_parcial) REFERENCES donacion_parcial (id_donacion_parcial),
    CONSTRAINT despacho_vehiculo_fk FOREIGN KEY (id_vehiculo) REFERENCES vehiculo (id_vehiculo)
);

CREATE TABLE despacho_responsable (
    id_despacho_responsable INTEGER NOT NULL,
    id_despacho INTEGER NOT NULL,
    id_persona_recojo INTEGER NOT NULL,
    CONSTRAINT despacho_responsable_pk PRIMARY KEY (id_despacho_responsable),
    CONSTRAINT despacho_persona_uk UNIQUE (id_despacho,id_persona_recojo),
    CONSTRAINT resp_despacho_fk FOREIGN KEY (id_despacho) REFERENCES despacho (id_despacho),
    CONSTRAINT resp_persona_fk FOREIGN KEY (id_persona_recojo) REFERENCES persona_recojo (id_persona_recojo)
);

CREATE TABLE detalle_donacion_ofrecida (
    id_detalle_donacion_ofrecida INTEGER NOT NULL,
    id_donacion_ofrecida INTEGER NOT NULL,
    id_alimento INTEGER NOT NULL,
    marca TEXT,
    codigo_lote TEXT,
    fecha_vencimiento TEXT NOT NULL,
    cantidad NUMERIC NOT NULL,
    id_unidad_medida INTEGER NOT NULL,
    peso_total_kg NUMERIC,
    costo_unitario NUMERIC NOT NULL,
    CONSTRAINT det_ofrecida_cant_ck CHECK (cantidad > 0),
    CONSTRAINT det_ofrecida_peso_ck CHECK (peso_total_kg > 0),
    CONSTRAINT det_ofrecida_costo_ck CHECK (costo_unitario >= 0),
    CONSTRAINT detalle_donacion_ofrecida_pk PRIMARY KEY (id_detalle_donacion_ofrecida),
    CONSTRAINT det_ofrecida_alimento_fk FOREIGN KEY (id_alimento) REFERENCES alimento (id_alimento),
    CONSTRAINT det_ofrecida_donacion_fk FOREIGN KEY (id_donacion_ofrecida) REFERENCES donacion_ofrecida (id_donacion_ofrecida),
    CONSTRAINT det_ofrecida_medida_fk FOREIGN KEY (id_unidad_medida) REFERENCES unidad_medida (id_unidad_medida)
);

CREATE TABLE detalle_donacion_parcial (
    id_detalle_donacion_parcial INTEGER NOT NULL,
    id_donacion_parcial INTEGER NOT NULL,
    id_detalle_donacion_ofrecida INTEGER NOT NULL,
    cantidad NUMERIC NOT NULL,
    CONSTRAINT det_parcial_cant_ck CHECK (cantidad > 0),
    CONSTRAINT detalle_donacion_parcial_pk PRIMARY KEY (id_detalle_donacion_parcial),
    CONSTRAINT det_parcial_linea_uk UNIQUE (id_donacion_parcial,id_detalle_donacion_ofrecida),
    CONSTRAINT det_parcial_det_ofrecida_fk FOREIGN KEY (id_detalle_donacion_ofrecida) REFERENCES detalle_donacion_ofrecida (id_detalle_donacion_ofrecida),
    CONSTRAINT det_parcial_donacion_fk FOREIGN KEY (id_donacion_parcial) REFERENCES donacion_parcial (id_donacion_parcial)
);

CREATE TABLE distrito (
    id_distrito INTEGER NOT NULL,
    nombre_distrito TEXT NOT NULL,
    provincia TEXT NOT NULL DEFAULT 'LIMA',
    CONSTRAINT distrito_pk PRIMARY KEY (id_distrito),
    CONSTRAINT distrito_prov_nombre_uk UNIQUE (provincia,nombre_distrito)
);

CREATE TABLE donacion_ofrecida (
    id_donacion_ofrecida INTEGER NOT NULL,
    id_donante INTEGER NOT NULL,
    fecha_publicacion TEXT NOT NULL DEFAULT (datetime('now','localtime')),
    id_estado_donacion_ofrecida INTEGER NOT NULL,
    direccion TEXT,
    id_zona INTEGER NOT NULL,
    CONSTRAINT donacion_ofrecida_pk PRIMARY KEY (id_donacion_ofrecida),
    CONSTRAINT ofrecida_donante_fk FOREIGN KEY (id_donante) REFERENCES donante (id_donante),
    CONSTRAINT ofrecida_estado_fk FOREIGN KEY (id_estado_donacion_ofrecida) REFERENCES estado_donacion_ofrecida (id_estado_donacion_ofrecida),
    CONSTRAINT ofrecida_zona_fk FOREIGN KEY (id_zona) REFERENCES zona (id_zona)
);

CREATE TABLE donacion_parcial (
    id_donacion_parcial INTEGER NOT NULL,
    id_organizacion INTEGER NOT NULL,
    fecha_solicitud TEXT NOT NULL DEFAULT (datetime('now','localtime')),
    id_estado_donacion INTEGER NOT NULL,
    CONSTRAINT donacion_parcial_pk PRIMARY KEY (id_donacion_parcial),
    CONSTRAINT parcial_estado_fk FOREIGN KEY (id_estado_donacion) REFERENCES estado_donacion (id_estado_donacion),
    CONSTRAINT parcial_organizacion_fk FOREIGN KEY (id_organizacion) REFERENCES organizacion (id_organizacion)
);

CREATE TABLE donante (
    id_donante INTEGER NOT NULL,
    nombre_donante TEXT NOT NULL,
    direccion TEXT,
    id_zona INTEGER,
    telefono TEXT,
    email TEXT,
    id_estado_donante INTEGER NOT NULL,
    ruc TEXT,
    CONSTRAINT donante_ruc_ck CHECK ((ruc REGEXP '^[0-9]{11}$')),
    CONSTRAINT donante_pk PRIMARY KEY (id_donante),
    CONSTRAINT donante_ruc_uk UNIQUE (ruc),
    CONSTRAINT donante_estado_fk FOREIGN KEY (id_estado_donante) REFERENCES estado_donante (id_estado_donante),
    CONSTRAINT donante_zona_fk FOREIGN KEY (id_zona) REFERENCES zona (id_zona),
    CONSTRAINT rn01_donante_email_ck CHECK ((email REGEXP '^[^@ ]+@[^@ ]+\.[^@ ]+$'))
);

CREATE TABLE estado_donacion (
    id_estado_donacion INTEGER NOT NULL,
    estado TEXT NOT NULL,
    CONSTRAINT estado_donacion_pk PRIMARY KEY (id_estado_donacion),
    CONSTRAINT estado_donacion_uk UNIQUE (estado)
);

CREATE TABLE estado_donacion_ofrecida (
    id_estado_donacion_ofrecida INTEGER NOT NULL,
    estado TEXT NOT NULL,
    CONSTRAINT estado_donacion_ofrecida_pk PRIMARY KEY (id_estado_donacion_ofrecida),
    CONSTRAINT estado_donacion_ofrecida_uk UNIQUE (estado)
);

CREATE TABLE estado_donante (
    id_estado_donante INTEGER NOT NULL,
    estado TEXT NOT NULL,
    CONSTRAINT estado_donante_pk PRIMARY KEY (id_estado_donante),
    CONSTRAINT estado_donante_uk UNIQUE (estado)
);

CREATE TABLE estado_organizacion (
    id_estado_organizacion INTEGER NOT NULL,
    estado TEXT NOT NULL,
    CONSTRAINT estado_organizacion_pk PRIMARY KEY (id_estado_organizacion),
    CONSTRAINT estado_organizacion_uk UNIQUE (estado)
);

CREATE TABLE organizacion (
    id_organizacion INTEGER NOT NULL,
    nombre_organizacion TEXT NOT NULL,
    direccion TEXT,
    id_zona INTEGER NOT NULL,
    fecha_habilitacion TEXT DEFAULT (datetime('now','localtime')),
    id_estado_organizacion INTEGER NOT NULL,
    id_tipo_organizacion INTEGER NOT NULL,
    tiene_refrigeracion INTEGER NOT NULL DEFAULT 0,
    CONSTRAINT org_refrigeracion_ck CHECK (tiene_refrigeracion IN (0, 1)),
    CONSTRAINT organizacion_pk PRIMARY KEY (id_organizacion),
    CONSTRAINT organizacion_estado_fk FOREIGN KEY (id_estado_organizacion) REFERENCES estado_organizacion (id_estado_organizacion),
    CONSTRAINT organizacion_tipo_fk FOREIGN KEY (id_tipo_organizacion) REFERENCES tipo_organizacion (id_tipo_organizacion),
    CONSTRAINT organizacion_zona_fk FOREIGN KEY (id_zona) REFERENCES zona (id_zona)
);

CREATE TABLE persona_recojo (
    id_persona_recojo INTEGER NOT NULL,
    id_organizacion INTEGER NOT NULL,
    nombres TEXT NOT NULL,
    apellidos TEXT NOT NULL,
    id_tipo_documento INTEGER NOT NULL,
    num_documento TEXT NOT NULL,
    sexo TEXT,
    telefono TEXT,
    email TEXT,
    CONSTRAINT persona_sexo_ck CHECK (sexo IN ('F', 'M')),
    CONSTRAINT persona_recojo_pk PRIMARY KEY (id_persona_recojo),
    CONSTRAINT persona_org_doc_uk UNIQUE (id_organizacion,id_tipo_documento,num_documento),
    CONSTRAINT persona_organizacion_fk FOREIGN KEY (id_organizacion) REFERENCES organizacion (id_organizacion),
    CONSTRAINT persona_tipo_doc_fk FOREIGN KEY (id_tipo_documento) REFERENCES tipo_documento (id_tipo_documento),
    CONSTRAINT rn02_persona_email_ck CHECK ((email REGEXP '^[^@ ]+@[^@ ]+\.[^@ ]+$'))
);

CREATE TABLE tipo_documento (
    id_tipo_documento INTEGER NOT NULL,
    tipo_doc TEXT NOT NULL,
    CONSTRAINT tipo_documento_pk PRIMARY KEY (id_tipo_documento),
    CONSTRAINT tipo_documento_uk UNIQUE (tipo_doc)
);

CREATE TABLE tipo_organizacion (
    id_tipo_organizacion INTEGER NOT NULL,
    tipo TEXT NOT NULL,
    CONSTRAINT tipo_organizacion_pk PRIMARY KEY (id_tipo_organizacion),
    CONSTRAINT tipo_organizacion_uk UNIQUE (tipo)
);

CREATE TABLE unidad_medida (
    id_unidad_medida INTEGER NOT NULL,
    tipo_medida TEXT NOT NULL,
    CONSTRAINT unidad_medida_pk PRIMARY KEY (id_unidad_medida),
    CONSTRAINT unidad_medida_uk UNIQUE (tipo_medida)
);

CREATE TABLE vehiculo (
    id_vehiculo INTEGER NOT NULL,
    placa TEXT NOT NULL,
    marca TEXT,
    modelo TEXT,
    capacidad_kg NUMERIC,
    id_organizacion INTEGER,
    CONSTRAINT vehiculo_capacidad_ck CHECK (capacidad_kg > 0),
    CONSTRAINT vehiculo_pk PRIMARY KEY (id_vehiculo),
    CONSTRAINT vehiculo_placa_uk UNIQUE (placa),
    CONSTRAINT vehiculo_organizacion_fk FOREIGN KEY (id_organizacion) REFERENCES organizacion (id_organizacion)
);

CREATE TABLE zona (
    id_zona INTEGER NOT NULL,
    id_distrito INTEGER NOT NULL,
    nombre_zona TEXT NOT NULL,
    CONSTRAINT zona_pk PRIMARY KEY (id_zona),
    CONSTRAINT zona_distrito_nombre_uk UNIQUE (id_distrito,nombre_zona),
    CONSTRAINT zona_distrito_fk FOREIGN KEY (id_distrito) REFERENCES distrito (id_distrito)
);

CREATE INDEX alimento_categoria_ix ON alimento (id_categoria_alimento);
CREATE INDEX despacho_parcial_ix ON despacho (id_donacion_parcial);
CREATE INDEX despacho_vehiculo_ix ON despacho (id_vehiculo);
CREATE INDEX resp_persona_ix ON despacho_responsable (id_persona_recojo);
CREATE INDEX detofr_lote_ix ON detalle_donacion_ofrecida (id_donacion_ofrecida);
CREATE INDEX detofr_alimento_ix ON detalle_donacion_ofrecida (id_alimento);
CREATE INDEX detofr_medida_ix ON detalle_donacion_ofrecida (id_unidad_medida);
CREATE INDEX detparc_detofr_ix ON detalle_donacion_parcial (id_detalle_donacion_ofrecida);
CREATE INDEX ofrecida_donante_ix ON donacion_ofrecida (id_donante);
CREATE INDEX ofrecida_zona_ix ON donacion_ofrecida (id_zona);
CREATE INDEX ofrecida_estado_fecha_ix ON donacion_ofrecida (id_estado_donacion_ofrecida, fecha_publicacion);
CREATE INDEX parcial_org_ix ON donacion_parcial (id_organizacion);
CREATE INDEX parcial_estado_ix ON donacion_parcial (id_estado_donacion);
CREATE INDEX donante_zona_ix ON donante (id_zona);
CREATE INDEX donante_estado_ix ON donante (id_estado_donante);
CREATE INDEX org_zona_ix ON organizacion (id_zona);
CREATE INDEX org_estado_ix ON organizacion (id_estado_organizacion);
CREATE INDEX org_tipo_ix ON organizacion (id_tipo_organizacion);
CREATE INDEX persona_tipodoc_ix ON persona_recojo (id_tipo_documento);
CREATE INDEX vehiculo_org_ix ON vehiculo (id_organizacion);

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
