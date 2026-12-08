-- RESCATA | procedimientos almacenados (Oracle 21c)
-- ejecutar después de los scripts 1 a 4 y del 7 (usa fn_saldo_linea)
-- no hacen commit; los triggers RN-04 a RN-18 siguen validando
-- errores propios desde -20100

-- crea una solicitud PENDIENTE para una organización
create or replace procedure sp_registrar_solicitud (
    p_id_organizacion in number,
    p_id_parcial out number
)
is
    v_estado number;
begin
    select id_estado_donacion into v_estado
    from estado_donacion
    where estado = 'PENDIENTE';

    p_id_parcial := seq_donacion_parcial.nextval;
    insert into donacion_parcial (id_donacion_parcial, id_organizacion, fecha_solicitud, id_estado_donacion)
    values (p_id_parcial, p_id_organizacion, systimestamp, v_estado);
exception
    when no_data_found then
        raise_application_error(-20100, 'No existe el estado PENDIENTE');
end;
/

-- reserva una cantidad de una línea ofrecida para la solicitud
create or replace procedure sp_asignar_linea (
    p_id_parcial in number,
    p_id_detalle in number,
    p_cantidad in number,
    p_id_asignacion out number
)
is
    v_saldo number;
begin
    if p_cantidad is null or p_cantidad <= 0 then
        raise_application_error(-20101, 'La cantidad debe ser mayor que cero');
    end if;

    v_saldo := fn_saldo_linea(p_id_detalle);
    if v_saldo is null or p_cantidad > v_saldo then
        raise_application_error(-20102, 'Saldo insuficiente en la línea ' || p_id_detalle);
    end if;

    p_id_asignacion := seq_detalle_donacion_parcial.nextval;
    insert into detalle_donacion_parcial (id_detalle_donacion_parcial, id_donacion_parcial, id_detalle_donacion_ofrecida, cantidad)
    values (p_id_asignacion, p_id_parcial, p_id_detalle, p_cantidad);
exception
    when dup_val_on_index then
        raise_application_error(-20103, 'La línea ' || p_id_detalle || ' ya está en la solicitud ' || p_id_parcial);
end;
/

-- reparte un alimento entre las líneas que vencen primero
-- si no alcanza el stock, deshace lo asignado
create or replace procedure sp_asignar_automatico (
    p_id_parcial in number,
    p_id_alimento in number,
    p_cantidad in number,
    p_asignado out number
)
is
    v_refrig number;
    v_pendiente number := p_cantidad;
    v_tomar number;
    v_id number;

    cursor c_lineas (cp_alimento number, cp_parcial number, cp_refrig number) is
        select det.id_detalle_donacion_ofrecida as id_detalle, s.saldo
        from detalle_donacion_ofrecida det
        inner join donacion_ofrecida o on o.id_donacion_ofrecida = det.id_donacion_ofrecida
        inner join estado_donacion_ofrecida eo on eo.id_estado_donacion_ofrecida = o.id_estado_donacion_ofrecida
        inner join v_saldo_linea s on s.id_detalle_donacion_ofrecida = det.id_detalle_donacion_ofrecida
        inner join alimento a on a.id_alimento = det.id_alimento
        where det.id_alimento = cp_alimento
        and eo.estado = 'PUBLICADA'
        and s.saldo > 0
        and det.fecha_vencimiento > sysdate
        and (a.requiere_refrigeracion = 0 or cp_refrig = 1)
        and not exists (select 1 from detalle_donacion_parcial x
                        where x.id_donacion_parcial = cp_parcial
                        and x.id_detalle_donacion_ofrecida = det.id_detalle_donacion_ofrecida)
        order by det.fecha_vencimiento;
begin
    p_asignado := 0;

    begin
        select g.tiene_refrigeracion into v_refrig
        from donacion_parcial p
        inner join organizacion g on g.id_organizacion = p.id_organizacion
        where p.id_donacion_parcial = p_id_parcial;
    exception
        when no_data_found then
            raise_application_error(-20105, 'La solicitud ' || p_id_parcial || ' no existe');
    end;

    savepoint sp_inicio_auto;

    for r in c_lineas(p_id_alimento, p_id_parcial, v_refrig) loop
        exit when v_pendiente <= 0;
        v_tomar := least(r.saldo, v_pendiente);
        sp_asignar_linea(p_id_parcial, r.id_detalle, v_tomar, v_id);
        v_pendiente := v_pendiente - v_tomar;
        p_asignado := p_asignado + v_tomar;
    end loop;

    if v_pendiente > 0 then
        rollback to sp_inicio_auto;
        p_asignado := 0;
        raise_application_error(-20104, 'Stock insuficiente: faltaron ' || v_pendiente || ' unidades');
    end if;
end;
/

-- cambia el estado de la solicitud (el trigger RN-18 guarda el historial)
create or replace procedure sp_cambiar_estado_solicitud (
    p_id_parcial in number,
    p_estado in varchar2
)
is
    v_estado number;
begin
    begin
        select id_estado_donacion into v_estado
        from estado_donacion
        where estado = p_estado;
    exception
        when no_data_found then
            raise_application_error(-20111, 'Estado desconocido: ' || p_estado);
    end;

    update donacion_parcial
    set id_estado_donacion = v_estado
    where id_donacion_parcial = p_id_parcial;

    if sql%rowcount = 0 then
        raise_application_error(-20110, 'La solicitud ' || p_id_parcial || ' no existe');
    end if;
end;
/

-- emite el comprobante de una solicitud ENTREGADA (el monto lo calcula RN-17)
create or replace procedure sp_emitir_comprobante (
    p_id_parcial in number,
    p_serie in varchar2,
    p_id_comprobante out number
)
is
    v_numero number;
begin
    select nvl(max(numero), 0) + 1 into v_numero
    from comprobante
    where serie = p_serie;

    p_id_comprobante := seq_comprobante.nextval;
    insert into comprobante (id_comprobante, id_donacion_parcial, serie, numero, fecha_emision, monto_total)
    values (p_id_comprobante, p_id_parcial, p_serie, v_numero, systimestamp, 0);
exception
    when dup_val_on_index then
        raise_application_error(-20120, 'La solicitud ' || p_id_parcial || ' ya tiene comprobante');
end;
/

-- programa el despacho y su responsable de recojo
create or replace procedure sp_registrar_despacho (
    p_id_parcial in number,
    p_id_vehiculo in number,
    p_fecha_programada in timestamp,
    p_id_persona in number,
    p_id_despacho out number
)
is
begin
    p_id_despacho := seq_despacho.nextval;
    insert into despacho (id_despacho, id_donacion_parcial, id_vehiculo, fecha_programada)
    values (p_id_despacho, p_id_parcial, p_id_vehiculo, p_fecha_programada);

    insert into despacho_responsable (id_despacho_responsable, id_despacho, id_persona_recojo)
    values (seq_despacho_responsable.nextval, p_id_despacho, p_id_persona);
end;
/

show errors
