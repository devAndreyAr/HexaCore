-- =====================================================================
-- SaludCloud - Pruebas del esquema (SCRUM-173)
-- Pegar completo en Supabase > SQL Editor > Run.
--
-- NO deja datos: al final lanza un error a propósito (PRUEBAS TERMINADAS)
-- que deshace todo. Ese "error" ES el reporte: cada línea es una prueba
-- con OK o FALLO.
-- =====================================================================
do $$
declare
    r text := '';
    v_pac1 bigint; v_pac2 bigint; v_med1 bigint; v_med2 bigint;
    v_int1 bigint; v_int2 bigint; v_cita1 bigint; v_cita2 bigint;
    v_exp bigint; v_pla bigint; v_cola bigint; n int;
begin
    insert into paciente(dni,nombre,correo) values ('T-1','Ana','ana@test.com') returning id_paciente into v_pac1;
    insert into paciente(dni,nombre,correo) values ('T-2','Luis','luis@test.com') returning id_paciente into v_pac2;
    insert into medico(licencia_medica,especialidad,nombre) values ('T-M1','Cardiología','Dra. Mora') returning id_medico into v_med1;
    insert into medico(licencia_medica,especialidad,nombre) values ('T-M2','Pediatría','Dr. Soto') returning id_medico into v_med2;
    insert into intervalo_agenda(id_medico,hora_inicio,hora_fin)
        values (v_med1,'2026-12-01 08:00+00','2026-12-01 08:30+00') returning id_intervalo into v_int1;
    insert into intervalo_agenda(id_medico,hora_inicio,hora_fin)
        values (v_med1,'2026-12-01 09:00+00','2026-12-01 09:30+00') returning id_intervalo into v_int2;
    r := r || E'\n' || 'OK    datos base creados (2 pacientes, 2 médicos, 2 intervalos)';

    -- 1 traslape de intervalos
    begin
        insert into intervalo_agenda(id_medico,hora_inicio,hora_fin) values (v_med1,'2026-12-01 08:15+00','2026-12-01 08:45+00');
        r := r || E'\n' || 'FALLO 1  intervalos traslapados del mismo médico: se permitió';
    exception when others then r := r || E'\n' || 'OK    1  rechaza intervalos traslapados del mismo médico'; end;

    -- 2 hora_fin <= hora_inicio
    begin
        insert into intervalo_agenda(id_medico,hora_inicio,hora_fin) values (v_med2,'2026-12-01 10:00+00','2026-12-01 09:00+00');
        r := r || E'\n' || 'FALLO 2  intervalo con fin anterior al inicio: se permitió';
    exception when others then r := r || E'\n' || 'OK    2  rechaza intervalo con fin anterior al inicio'; end;

    -- 3 cita válida
    insert into cita(id_paciente,id_medico,id_intervalo,fecha_hora,estado)
        values (v_pac1,v_med1,v_int1,'2026-12-01 08:00+00','CONFIRMADA') returning id_cita into v_cita1;
    r := r || E'\n' || 'OK    3  crea una cita válida';

    -- 4 doble reserva
    begin
        insert into cita(id_paciente,id_medico,id_intervalo,fecha_hora,estado) values (v_pac2,v_med1,v_int1,'2026-12-01 08:00+00','CONFIRMADA');
        r := r || E'\n' || 'FALLO 4  dos pacientes reservaron el mismo horario';
    exception when others then r := r || E'\n' || 'OK    4  rechaza la doble reserva del mismo horario'; end;

    -- 5 intervalo de otro médico
    begin
        insert into cita(id_paciente,id_medico,id_intervalo,fecha_hora) values (v_pac2,v_med2,v_int2,'2026-12-01 09:00+00');
        r := r || E'\n' || 'FALLO 5  cita con intervalo que pertenece a otro médico';
    exception when others then r := r || E'\n' || 'OK    5  rechaza cita con intervalo de otro médico'; end;

    -- 6 estado inválido
    begin
        insert into cita(id_paciente,id_medico,id_intervalo,fecha_hora,estado) values (v_pac2,v_med1,v_int2,'2026-12-01 09:00+00','XYZ');
        r := r || E'\n' || 'FALLO 6  estado de cita inválido aceptado';
    exception when others then r := r || E'\n' || 'OK    6  rechaza estados de cita inválidos'; end;

    -- 7 cancelar libera el horario
    update cita set estado='CANCELADA', version=version+1 where id_cita=v_cita1;
    insert into cita(id_paciente,id_medico,id_intervalo,fecha_hora,estado)
        values (v_pac2,v_med1,v_int1,'2026-12-01 08:00+00','CONFIRMADA') returning id_cita into v_cita2;
    r := r || E'\n' || 'OK    7  cancelar una cita libera el horario para otro paciente';

    -- 8 DNI duplicado
    begin
        insert into paciente(dni,nombre,correo) values ('T-1','Otro','otro@test.com');
        r := r || E'\n' || 'FALLO 8  DNI duplicado aceptado';
    exception when others then r := r || E'\n' || 'OK    8  rechaza DNI duplicado'; end;

    -- 9 expediente 1:1
    insert into expediente(id_paciente) values (v_pac1) returning id_expediente into v_exp;
    begin
        insert into expediente(id_paciente) values (v_pac1);
        r := r || E'\n' || 'FALLO 9  un paciente con dos expedientes';
    exception when others then r := r || E'\n' || 'OK    9  un paciente solo puede tener un expediente'; end;

    -- 10 agregar entrada
    update expediente set datos_historial = datos_historial || '[{"dx":"gripe"}]'::jsonb where id_expediente=v_exp;
    update expediente set datos_historial = datos_historial || '[{"dx":"alergia"}]'::jsonb where id_expediente=v_exp;
    r := r || E'\n' || 'OK    10 permite AGREGAR entradas al expediente';

    -- 11 modificar entrada existente
    begin
        update expediente set datos_historial = '[{"dx":"cambiado"},{"dx":"alergia"}]'::jsonb where id_expediente=v_exp;
        r := r || E'\n' || 'FALLO 11 se modificó una entrada existente del expediente';
    exception when others then r := r || E'\n' || 'OK    11 rechaza MODIFICAR entradas existentes'; end;

    -- 12 borrar entradas
    begin
        update expediente set datos_historial = '[]'::jsonb where id_expediente=v_exp;
        r := r || E'\n' || 'FALLO 12 se borró el historial';
    exception when others then r := r || E'\n' || 'OK    12 rechaza BORRAR entradas del historial'; end;

    -- 13 delete expediente
    begin
        delete from expediente where id_expediente=v_exp;
        r := r || E'\n' || 'FALLO 13 se eliminó un expediente';
    exception when others then r := r || E'\n' || 'OK    13 rechaza ELIMINAR el expediente'; end;

    -- 14 bitácora solo adición
    insert into bitacora(id_expediente,tipo_accion,autorizado) values (v_exp,'CONSULTA',true);
    begin
        update bitacora set autorizado=false;
        r := r || E'\n' || 'FALLO 14 se modificó la bitácora';
    exception when others then r := r || E'\n' || 'OK    14 bitácora: rechaza UPDATE'; end;
    begin
        delete from bitacora;
        r := r || E'\n' || 'FALLO 15 se borró la bitácora';
    exception when others then r := r || E'\n' || 'OK    15 bitácora: rechaza DELETE'; end;

    -- 16 notificaciones y cascada
    insert into plantilla_mensaje(tipo_canal,estructura_cuerpo) values ('CORREO','Su cita fue confirmada') returning id_plantilla into v_pla;
    insert into cola_notificaciones(id_cita,id_plantilla,destinatario) values (v_cita2,v_pla,'luis@test.com') returning id_cola into v_cola;
    insert into bitacora_envio(id_cola,estado_envio) values (v_cola,'FALLIDA');
    insert into bitacora_envio(id_cola,estado_envio) values (v_cola,'ENVIADA');
    delete from cola_notificaciones where id_cola=v_cola;
    select count(*) into n from bitacora_envio where id_cola=v_cola;
    r := r || E'\n' || case when n=0 then 'OK    16 al borrar un elemento de la cola se borran sus registros de envío'
                   else 'FALLO 16 quedaron registros de envío huérfanos' end;

    -- 17 reintentos > 3
    begin
        insert into cola_notificaciones(id_cita,id_plantilla,destinatario,intentos_reintento) values (v_cita2,v_pla,'x',4);
        r := r || E'\n' || 'FALLO 17 se aceptaron más de 3 reintentos';
    exception when others then r := r || E'\n' || 'OK    17 rechaza más de 3 reintentos'; end;

    -- 18 RLS
    select count(*) into n from pg_class
      where relnamespace='public'::regnamespace and relkind='r' and not relrowsecurity;
    r := r || E'\n' || case when n=0 then 'OK    18 RLS activado en todas las tablas'
                   else 'FALLO 18 hay '||n||' tablas sin RLS' end;

    -- Reporte (el error deshace todos los datos de prueba)
    raise exception E'PRUEBAS TERMINADAS (no se guardó ningún dato)\n\n%', r;
end
$$;
