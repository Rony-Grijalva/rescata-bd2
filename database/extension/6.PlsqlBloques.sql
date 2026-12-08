-- RESCATA | bloques anónimos PL/SQL (Oracle 21c)
-- ejecutar después de los scripts 1, 2, 3 y 4

-- BLOQUE BASICO
set serveroutput on
begin
    dbms_output.put_line('RESCATA - Banco de alimentos');
    dbms_output.put_line('Fecha: ' || to_char(sysdate, 'dd-mm-yyyy'));
end;
/

-- VARIABLES Y %TYPE
set serveroutput on
declare
    nombre donante.nombre_donante%type;
    ruc_donante donante.ruc%type;
    total number;
begin
    select nombre_donante, ruc
    into nombre, ruc_donante
    from donante
    where id_donante = (select min(id_donante) from donante);

    select count(*) into total
    from donacion_ofrecida
    where id_donante = (select min(id_donante) from donante);

    dbms_output.put_line('donante : ' || nombre);
    dbms_output.put_line('ruc     : ' || ruc_donante);
    dbms_output.put_line('lotes   : ' || total);
end;
/

-- %ROWTYPE
set serveroutput on
declare
    fila organizacion%rowtype;
begin
    select * into fila
    from organizacion
    where id_organizacion = (select min(id_organizacion) from organizacion);

    dbms_output.put_line('organizacion : ' || fila.nombre_organizacion);
    dbms_output.put_line('refrigeracion: ' || fila.tiene_refrigeracion);
end;
/

-- INGRESO DE DATOS (teclado)
set serveroutput on
declare
    id_buscado number := &ingrese_id_donante;
    nombre donante.nombre_donante%type;
    estado estado_donante.estado%type;
begin
    select d.nombre_donante, e.estado
    into nombre, estado
    from donante d
    inner join estado_donante e on e.id_estado_donante = d.id_estado_donante
    where d.id_donante = id_buscado;

    dbms_output.put_line(nombre || ' esta ' || estado);
end;
/

-- CONDICIONALES
set serveroutput on
declare
    dias number := &ingrese_dias_para_vencer;
begin
    if dias <= 15 then
        dbms_output.put_line('urgencia critica');
    elsif dias <= 30 then
        dbms_output.put_line('urgencia alta');
    elsif dias <= 60 then
        dbms_output.put_line('urgencia media');
    else
        dbms_output.put_line('urgencia normal');
    end if;
end;
/

--  SWITCH
set serveroutput on
declare
    x number := &ingrese_id_estado_donacion;
    nombre estado_donacion.estado%type;
begin
    select estado into nombre
    from estado_donacion
    where id_estado_donacion = x;

    case nombre
        when 'PENDIENTE' then dbms_output.put_line('esperando asignacion');
        when 'ASIGNADA' then dbms_output.put_line('lista para despachar');
        when 'ENTREGADA' then dbms_output.put_line('ya se entrego');
        else dbms_output.put_line('cancelada: ' || nombre);
    end case;
end;
/

-- BLOQUES ANIDADOS
set serveroutput on
declare
    x number := 20;
    y number := 30;
begin
    dbms_output.put_line('Externo');
    dbms_output.put_line('X:= ' || x);
    x := 5000;
    declare
        x number := 200;
        z number := 30;
    begin
        dbms_output.put_line('Interno');
        dbms_output.put_line('X:= ' || x);
        dbms_output.put_line('Y:= ' || y);
        dbms_output.put_line('Z:= ' || z);
    end;
    dbms_output.put_line('Externo');
    dbms_output.put_line('X:= ' || x);
end;
/

-- ITERACIONES
set serveroutput on
declare
    x number := 1;
begin
    loop
        dbms_output.put_line('valor de x : ' || x);
        x := x + 1;
        exit when x = 6;
    end loop;
end;
/

set serveroutput on
declare
    total number;
begin
    for x in 1..5 loop
        select count(*) into total
        from donacion_parcial
        where id_estado_donacion = x;
        dbms_output.put_line('estado ' || x || ' : ' || total || ' solicitudes');
    end loop;
end;
/

set serveroutput on
declare
    acumulado number := 0;
    lote number := 1;
    valor number;
    ultimo number;
begin
    select max(id_donacion_ofrecida) into ultimo from donacion_ofrecida;
    while acumulado < 5000 and lote <= ultimo loop
        select nvl(sum(cantidad * costo_unitario), 0) into valor
        from detalle_donacion_ofrecida
        where id_donacion_ofrecida = lote;
        acumulado := acumulado + valor;
        lote := lote + 1;
    end loop;
    dbms_output.put_line('acumulado ' || acumulado || ' con ' || (lote - 1) || ' lotes revisados');
end;
/

-- EXCEPCIONES
set serveroutput on
declare
    nombre donante.nombre_donante%type;
begin
    select nombre_donante into nombre
    from donante
    where id_donante = -1;
exception
    when no_data_found then
        dbms_output.put_line('no existe el donante -1');
end;
/

set serveroutput on
declare
    nombre donante.nombre_donante%type;
begin
    select nombre_donante into nombre from donante;
exception
    when too_many_rows then
        dbms_output.put_line('la consulta devuelve varias filas');
end;
/

set serveroutput on
declare
    sin_lotes exception;
    total number;
begin
    select count(*) into total
    from donacion_ofrecida
    where id_donante = -1;
    if total = 0 then
        raise sin_lotes;
    end if;
exception
    when sin_lotes then
        dbms_output.put_line('el donante no tiene lotes');
end;
/

-- ERROR DE CHECK (ORA-02290)
set serveroutput on
declare
    check_violado exception;
    pragma exception_init(check_violado, -2290);
begin
    update detalle_donacion_ofrecida
    set cantidad = 0
    where id_detalle_donacion_ofrecida = (select min(id_detalle_donacion_ofrecida) from detalle_donacion_ofrecida);
    rollback;
exception
    when check_violado then
        dbms_output.put_line('cantidad debe ser mayor que 0');
        rollback;
end;
/

-- SAVEPOINT
set serveroutput on
declare
    id_v vehiculo.id_vehiculo%type;
    antes vehiculo.capacidad_kg%type;
    durante vehiculo.capacidad_kg%type;
    despues vehiculo.capacidad_kg%type;
begin
    select min(id_vehiculo) into id_v from vehiculo;
    select capacidad_kg into antes from vehiculo where id_vehiculo = id_v;

    savepoint antes_del_cambio;
    update vehiculo set capacidad_kg = capacidad_kg + 100 where id_vehiculo = id_v;
    select capacidad_kg into durante from vehiculo where id_vehiculo = id_v;

    rollback to antes_del_cambio;
    select capacidad_kg into despues from vehiculo where id_vehiculo = id_v;
    rollback;

    dbms_output.put_line('antes   : ' || antes);
    dbms_output.put_line('durante : ' || durante);
    dbms_output.put_line('despues : ' || despues);
end;
/
