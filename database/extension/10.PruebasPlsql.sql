-- RESCATA | pruebas de procedimientos y funciones (Oracle 21c)
-- ejecutar después de los scripts 6 a 9
-- cada prueba termina en rollback, no deja datos nuevos

-- PRUEBA 1: solicitud, asignación, entrega y comprobante
set serveroutput on
declare
    v_org number;
    v_alim number;
    v_parcial number;
    v_asignado number;
    v_id_comp number;
    v_serie comprobante.serie%type;
    v_numero comprobante.numero%type;
    v_monto comprobante.monto_total%type;
    v_hist number;
begin
    -- organización activa con refrigeración
    select id_organizacion into v_org
    from (select g.id_organizacion
          from organizacion g
          inner join estado_organizacion e on e.id_estado_organizacion = g.id_estado_organizacion
          where e.estado = 'ACTIVA' and g.tiene_refrigeracion = 1
          order by g.id_organizacion)
    where rownum = 1;

    -- alimento con al menos 10 unidades disponibles
    select id_alimento into v_alim
    from (select det.id_alimento
          from detalle_donacion_ofrecida det
          inner join donacion_ofrecida o on o.id_donacion_ofrecida = det.id_donacion_ofrecida
          inner join estado_donacion_ofrecida eo on eo.id_estado_donacion_ofrecida = o.id_estado_donacion_ofrecida
          inner join v_saldo_linea s on s.id_detalle_donacion_ofrecida = det.id_detalle_donacion_ofrecida
          where eo.estado = 'PUBLICADA' and s.saldo > 0 and det.fecha_vencimiento > sysdate
          group by det.id_alimento
          having sum(s.saldo) >= 10
          order by det.id_alimento)
    where rownum = 1;

    sp_registrar_solicitud(v_org, v_parcial);
    dbms_output.put_line('solicitud creada : ' || v_parcial);

    sp_asignar_automatico(v_parcial, v_alim, 5, v_asignado);
    dbms_output.put_line('unidades asignadas : ' || v_asignado);
    dbms_output.put_line('valor : S/ ' || fn_valor_solicitud(v_parcial));
    dbms_output.put_line('peso  : ' || fn_peso_solicitud(v_parcial) || ' kg');

    sp_cambiar_estado_solicitud(v_parcial, 'ASIGNADA');
    sp_cambiar_estado_solicitud(v_parcial, 'ENTREGADA');

    sp_emitir_comprobante(v_parcial, 'F001', v_id_comp);
    select serie, numero, monto_total into v_serie, v_numero, v_monto
    from comprobante
    where id_comprobante = v_id_comp;
    dbms_output.put_line('comprobante ' || v_serie || '-' || v_numero || ' por S/ ' || v_monto);

    select count(*) into v_hist
    from historial_estado_donacion
    where id_donacion_parcial = v_parcial;
    dbms_output.put_line('filas en el historial : ' || v_hist);

    rollback;
exception
    when others then
        dbms_output.put_line('error ' || sqlcode || ': ' || sqlerrm);
        rollback;
end;
/

-- PRUEBA 2: pedir más que el saldo (error -20102)
set serveroutput on
declare
    v_org number;
    v_det number;
    v_saldo number;
    v_parcial number;
    v_asig number;
begin
    select min(g.id_organizacion) into v_org
    from organizacion g
    inner join estado_organizacion e on e.id_estado_organizacion = g.id_estado_organizacion
    where e.estado = 'ACTIVA';

    select min(id_detalle_donacion_ofrecida) into v_det from v_lotes_disponibles;
    v_saldo := fn_saldo_linea(v_det);

    sp_registrar_solicitud(v_org, v_parcial);
    dbms_output.put_line('se piden ' || (v_saldo + 1) || ' y el saldo es ' || v_saldo);
    sp_asignar_linea(v_parcial, v_det, v_saldo + 1, v_asig);
    dbms_output.put_line('no debía llegar aquí');
    rollback;
exception
    when others then
        dbms_output.put_line('error esperado ' || sqlcode || ': ' || sqlerrm);
        rollback;
end;
/

-- PRUEBA 3: cantidad cero (-20101) y stock imposible (-20104)
set serveroutput on
declare
    v_org number;
    v_alim number;
    v_parcial number;
    v_asig number;
    v_total number;
begin
    select min(g.id_organizacion) into v_org
    from organizacion g
    inner join estado_organizacion e on e.id_estado_organizacion = g.id_estado_organizacion
    where e.estado = 'ACTIVA' and g.tiene_refrigeracion = 1;

    select min(id_alimento) into v_alim from alimento;
    sp_registrar_solicitud(v_org, v_parcial);

    begin
        sp_asignar_linea(v_parcial, 1, 0, v_asig);
    exception
        when others then
            dbms_output.put_line('error esperado ' || sqlcode || ': ' || sqlerrm);
    end;

    begin
        sp_asignar_automatico(v_parcial, v_alim, 99999999, v_total);
    exception
        when others then
            dbms_output.put_line('error esperado ' || sqlcode || ': ' || sqlerrm);
    end;
    rollback;
end;
/

-- PRUEBA 4: organización que no está ACTIVA (regla RN-07)
set serveroutput on
declare
    v_org number;
    v_parcial number;
begin
    select min(g.id_organizacion) into v_org
    from organizacion g
    inner join estado_organizacion e on e.id_estado_organizacion = g.id_estado_organizacion
    where e.estado <> 'ACTIVA';

    sp_registrar_solicitud(v_org, v_parcial);
    dbms_output.put_line('no debía llegar aquí');
    rollback;
exception
    when others then
        dbms_output.put_line('error esperado ' || sqlcode || ': ' || sqlerrm);
        rollback;
end;
/

-- PRUEBA 5: despacho (puede ser rechazado por RN-12 a RN-15)
set serveroutput on
declare
    v_parcial number;
    v_veh number;
    v_pers number;
    v_desp number;
begin
    select min(p.id_donacion_parcial) into v_parcial
    from donacion_parcial p
    inner join estado_donacion e on e.id_estado_donacion = p.id_estado_donacion
    where e.estado = 'ASIGNADA';

    select id_vehiculo into v_veh
    from (select id_vehiculo
          from vehiculo
          where id_organizacion is null
          order by capacidad_kg desc nulls last, id_vehiculo)
    where rownum = 1;

    select min(r.id_persona_recojo) into v_pers
    from persona_recojo r
    inner join donacion_parcial p on p.id_organizacion = r.id_organizacion
    where p.id_donacion_parcial = v_parcial;

    sp_registrar_despacho(v_parcial, v_veh, systimestamp, v_pers, v_desp);
    dbms_output.put_line('despacho registrado : ' || v_desp);
    rollback;
exception
    when others then
        dbms_output.put_line('rechazado por una regla: ' || sqlcode || ' ' || sqlerrm);
        rollback;
end;
/
