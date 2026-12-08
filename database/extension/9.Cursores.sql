-- RESCATA | cursores (Oracle 21c)
-- ejecutar después de los scripts 1 a 4 y del 7

-- CURSOR EXPLICITO
set serveroutput on
declare
    cursor c_urgentes is
        select nombre_alimento, nombre_donante, saldo, dias_para_vencer
        from v_lotes_disponibles
        where dias_para_vencer <= 30
        order by dias_para_vencer;
    fila c_urgentes%rowtype;
begin
    open c_urgentes;
    loop
        fetch c_urgentes into fila;
        exit when c_urgentes%notfound or c_urgentes%rowcount > 10;
        dbms_output.put_line(c_urgentes%rowcount || '. ' || rpad(fila.nombre_alimento, 28) ||
            rpad(fila.nombre_donante, 30) || lpad(fila.saldo, 6) || ' | ' ||
            round(fila.dias_para_vencer) || ' dias | ' || fn_urgencia(fila.dias_para_vencer));
    end loop;
    close c_urgentes;
end;
/

-- CURSOR CON FOR
set serveroutput on
begin
    for r in (select estado, count(*) as total
              from donacion_parcial p
              inner join estado_donacion e on e.id_estado_donacion = p.id_estado_donacion
              group by estado
              order by total desc) loop
        dbms_output.put_line(rpad(r.estado, 30) || r.total);
    end loop;
end;
/

-- CURSOR CON PARAMETRO
set serveroutput on
declare
    cursor c_donante (p_minimo number) is
        select d.nombre_donante, count(*) as lotes
        from donante d
        inner join donacion_ofrecida o on o.id_donante = d.id_donante
        group by d.nombre_donante
        having count(*) > p_minimo
        order by lotes desc, d.nombre_donante;
    minimo number := &ingrese_minimo_de_lotes;
begin
    for r in c_donante(minimo) loop
        dbms_output.put_line(rpad(r.nombre_donante, 40) || r.lotes || ' lotes');
    end loop;
end;
/

-- CURSORES ANIDADOS
set serveroutput on
declare
    cursor c_org is
        select *
        from (select g.id_organizacion, g.nombre_organizacion, count(*) as total
              from organizacion g
              inner join donacion_parcial p on p.id_organizacion = g.id_organizacion
              group by g.id_organizacion, g.nombre_organizacion
              order by total desc, g.id_organizacion)
        where rownum <= 3;

    cursor c_est (p_org number) is
        select e.estado, count(*) as n
        from donacion_parcial p
        inner join estado_donacion e on e.id_estado_donacion = p.id_estado_donacion
        where p.id_organizacion = p_org
        group by e.estado
        order by n desc, e.estado;
begin
    for o in c_org loop
        dbms_output.put_line(o.nombre_organizacion || ' (' || o.total || ' solicitudes)');
        for e in c_est(o.id_organizacion) loop
            dbms_output.put_line('    ' || rpad(e.estado, 28) || e.n);
        end loop;
    end loop;
end;
/

-- CURSOR PARA ACTUALIZAR (FOR UPDATE / WHERE CURRENT OF)
-- cierra las ofertas cuyas líneas ya vencieron todas
create or replace procedure sp_cerrar_ofertas_vencidas (p_cerradas out number)
is
    v_cerrado number;

    cursor c_ofertas is
        select o.id_donacion_ofrecida
        from donacion_ofrecida o
        inner join estado_donacion_ofrecida eo
            on eo.id_estado_donacion_ofrecida = o.id_estado_donacion_ofrecida
        where eo.estado in ('PUBLICADA', 'ASIGNADO')
        and exists (select 1 from detalle_donacion_ofrecida det
                    where det.id_donacion_ofrecida = o.id_donacion_ofrecida)
        and not exists (select 1 from detalle_donacion_ofrecida det
                        where det.id_donacion_ofrecida = o.id_donacion_ofrecida
                        and det.fecha_vencimiento >= sysdate)
        for update of o.id_estado_donacion_ofrecida;
begin
    p_cerradas := 0;
    select id_estado_donacion_ofrecida into v_cerrado
    from estado_donacion_ofrecida
    where estado = 'CERRADO';

    for r in c_ofertas loop
        update donacion_ofrecida
        set id_estado_donacion_ofrecida = v_cerrado
        where current of c_ofertas;
        p_cerradas := p_cerradas + 1;
    end loop;
end;
/

show errors

set serveroutput on
declare
    n number;
begin
    sp_cerrar_ofertas_vencidas(n);
    dbms_output.put_line('ofertas cerradas: ' || n);
    rollback;
end;
/
