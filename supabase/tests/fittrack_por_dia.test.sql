-- Prueba de 18: el reenvío de un día pasado a las 07:00 no crea otro bloque.
\set ON_ERROR_STOP on
insert into auth.users (id) values ('00000000-0000-0000-0000-000000000001');
insert into clave_integracion (user_id, nombre, token_hash)
values ('00000000-0000-0000-0000-000000000001', 'fittrack',
        encode(sha256(convert_to('tok', 'utf8')), 'hex'));

do $$
declare
  ayer date := (now() at time zone 'America/Bogota')::date - 1;
  tarde timestamptz := (ayer::text || 'T18:00:00-05:00')::timestamptz;
  manana timestamptz := (ayer::text || 'T07:00:00-05:00')::timestamptz;
  n int; r text; hora text;
begin
  -- 1. Ayer en la tarde: guardó al terminar, la función usa esa hora.
  r := registrar_entrenamiento('tok', tarde, 45);
  if r <> 'bloque creado' then raise exception 'paso 1: %', r; end if;

  -- 2. Hoy guarda cualquier cosa: sync-becario reenvía ayer con las 07:00.
  r := registrar_entrenamiento('tok', manana, 50);
  if r <> 'bloque actualizado' then raise exception 'paso 2 (FR-001): esperaba actualizar, dio %', r; end if;

  select count(*) into n from bloque where titulo = 'Entrenamiento';
  if n <> 1 then raise exception 'FR-001: % bloques para un mismo día', n; end if;

  -- FR-002: la hora del bloque sigue siendo la de la tarde; los minutos sí cambian.
  select to_char(real_inicio at time zone 'America/Bogota', 'HH24:MI') || '/' ||
         extract(epoch from (real_fin - real_inicio))::int / 60
    into hora from bloque where titulo = 'Entrenamiento';
  if hora <> '18:00/50' then raise exception 'FR-002: esperaba 18:00/50, dio %', hora; end if;

  -- FR-003: otro día sigue creando su propio bloque.
  r := registrar_entrenamiento('tok', manana - interval '1 day', 30);
  if r <> 'bloque creado' then raise exception 'FR-003: %', r; end if;
  select count(*) into n from bloque where titulo = 'Entrenamiento';
  if n <> 2 then raise exception 'FR-003: esperaba 2 bloques, hay %', n; end if;

  raise notice 'ok: un bloque por día';
end $$;
