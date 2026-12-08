-- RESCATA | funciones almacenadas (Oracle 21c)
-- ejecutar después de los scripts 1 a 4

-- saldo que queda de una línea ofrecida
create or replace function fn_saldo_linea (p_id_detalle number)
return number
is
    v_saldo number;
begin
    select saldo into v_saldo
    from v_saldo_linea
    where id_detalle_donacion_ofrecida = p_id_detalle;
    return v_saldo;
exception
    when no_data_found then
        return null;
end;
/

-- días que le quedan a una línea ofrecida
create or replace function fn_dias_para_vencer (p_id_detalle number)
return number
is
    v_dias number;
begin
    select round(fecha_vencimiento - sysdate, 1) into v_dias
    from detalle_donacion_ofrecida
    where id_detalle_donacion_ofrecida = p_id_detalle;
    return v_dias;
exception
    when no_data_found then
        return null;
end;
/

-- urgencia según los días (mismos cortes que el reporte)
create or replace function fn_urgencia (p_dias number)
return varchar2
is
begin
    if p_dias is null then
        return null;
    elsif p_dias <= 15 then
        return 'CRITICA';
    elsif p_dias <= 30 then
        return 'ALTA';
    elsif p_dias <= 60 then
        return 'MEDIA';
    end if;
    return 'NORMAL';
end;
/

-- valor en soles de lo asignado a una solicitud
create or replace function fn_valor_solicitud (p_id_parcial number)
return number
is
    v_valor number;
begin
    select nvl(sum(dp.cantidad * dof.costo_unitario), 0) into v_valor
    from detalle_donacion_parcial dp
    inner join detalle_donacion_ofrecida dof
        on dof.id_detalle_donacion_ofrecida = dp.id_detalle_donacion_ofrecida
    where dp.id_donacion_parcial = p_id_parcial;
    return v_valor;
end;
/

-- peso estimado en kg de una solicitud (igual que la regla RN-14)
create or replace function fn_peso_solicitud (p_id_parcial number)
return number
is
    v_peso number;
begin
    select nvl(sum(dp.cantidad / dof.cantidad * dof.peso_total_kg), 0) into v_peso
    from detalle_donacion_parcial dp
    inner join detalle_donacion_ofrecida dof
        on dof.id_detalle_donacion_ofrecida = dp.id_detalle_donacion_ofrecida
    where dp.id_donacion_parcial = p_id_parcial;
    return round(v_peso, 2);
end;
/

-- soles entregados por un donante (solicitudes ENTREGADAS)
create or replace function fn_total_donado (p_id_donante number)
return number
is
    v_total number;
begin
    select nvl(sum(dp.cantidad * dof.costo_unitario), 0) into v_total
    from donacion_ofrecida o
    inner join detalle_donacion_ofrecida dof
        on dof.id_donacion_ofrecida = o.id_donacion_ofrecida
    inner join detalle_donacion_parcial dp
        on dp.id_detalle_donacion_ofrecida = dof.id_detalle_donacion_ofrecida
    inner join donacion_parcial p
        on p.id_donacion_parcial = dp.id_donacion_parcial
    inner join estado_donacion e
        on e.id_estado_donacion = p.id_estado_donacion
    where o.id_donante = p_id_donante
    and e.estado = 'ENTREGADA';
    return v_total;
end;
/

show errors


-- uso de las funciones en consultas
select fn_urgencia(10), fn_urgencia(25), fn_urgencia(45), fn_urgencia(90) from dual;

select fn_saldo_linea(1) as saldo, fn_dias_para_vencer(1) as dias from dual;

select *
from (select nombre_alimento, nombre_donante, saldo, dias_para_vencer,
             fn_urgencia(dias_para_vencer) as urgencia
      from v_lotes_disponibles
      order by dias_para_vencer)
where rownum <= 10;

select *
from (select p.id_donacion_parcial,
             fn_valor_solicitud(p.id_donacion_parcial) as valor_soles,
             fn_peso_solicitud(p.id_donacion_parcial) as peso_kg
      from donacion_parcial p
      order by valor_soles desc)
where rownum <= 5;

select *
from (select d.nombre_donante, fn_total_donado(d.id_donante) as total_entregado
      from donante d
      order by total_entregado desc)
where rownum <= 5;
