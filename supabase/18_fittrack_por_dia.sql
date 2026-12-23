-- ============================================================================
-- EL BECARIO — Migración 18: un solo bloque de FitTrack por día
-- ============================================================================
-- Para REVISIÓN antes de aplicar. Incremental: solo reemplaza la función
-- `registrar_entrenamiento` de la migración 15. No toca datos.
--
-- El problema: FitTrack guarda el día de cada entrenamiento pero no la hora, y
-- la función `sync-becario` reenvía la última semana cada vez que guardas algo.
-- Al de hoy le pone la hora del guardado; a los días pasados, las 07:00. La
-- migración 15 reconocía el bloque solo dentro de ±6 h, así que un entreno de
-- la tarde reenviado al otro día a las 07:00 quedaba a más de 6 h y se creaba
-- un segundo bloque "Entrenamiento" a las 7 de la mañana.
--
-- El arreglo: FitTrack tiene un solo entrenamiento por fecha, así que el bloque
-- se reconoce por el DÍA (hora de Colombia), no por la cercanía en horas.
--   - Primero el bloque de ese día que ya tiene tiempo real (el que FitTrack ya
--     llenó); si no hay, el planeado más cercano a la hora que llega.
--   - La primera hora que llega sigue mandando (igual que en la 15): reenviar
--     no mueve el bloque, solo actualiza los minutos.
-- ============================================================================

create or replace function registrar_entrenamiento(
  p_token   text,
  p_inicio  timestamptz,
  p_minutos int
) returns text
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  clave clave_integracion%rowtype;
  ini   uuid;
  blq   uuid;
  fin   timestamptz;
  dia   date;
begin
  if p_minutos is null or p_minutos < 0 or p_minutos > 600 then
    raise exception 'minutos fuera de rango (0..600)';
  end if;
  if p_inicio is null or p_inicio < now() - interval '1 year' or p_inicio > now() + interval '1 day' then
    raise exception 'inicio fuera de rango';
  end if;

  select * into clave from clave_integracion
   where token_hash = encode(sha256(convert_to(p_token, 'utf8')), 'hex');
  if clave.user_id is null then
    raise exception 'token inválido' using errcode = '28000';
  end if;
  update clave_integracion set ultimo_uso = now() where id = clave.id;

  select id into ini from iniciativa
   where user_id = clave.user_id and categoria = 'ejercicio' and activa
   order by creada_en limit 1;
  if ini is null then
    insert into iniciativa (user_id, nombre, descripcion, categoria)
    values (clave.user_id, 'Ejercicio', 'Se alimenta de FitTrack.', 'ejercicio')
    returning id into ini;
  end if;

  -- El día en Colombia, que es el día con que FitTrack guarda el entrenamiento.
  dia := (p_inicio at time zone 'America/Bogota')::date;

  select b.id into blq from bloque b
   where b.user_id = clave.user_id
     and coalesce((select t.iniciativa_id from tarea t where t.id = b.tarea_id), b.iniciativa_id) = ini
     and (b.inicio at time zone 'America/Bogota')::date = dia
   order by (b.real_inicio is null), abs(extract(epoch from (b.inicio - p_inicio)))
   limit 1;

  if p_minutos = 0 then
    if blq is null then return 'sin bloque planeado que marcar'; end if;
    update bloque set no_cumplido = true, real_inicio = null, real_fin = null
     where id = blq;
    return 'marcado como no cumplido';
  end if;

  fin := p_inicio + make_interval(mins => p_minutos);

  if blq is null then
    insert into bloque (user_id, iniciativa_id, titulo, tipo, inicio, fin, real_inicio, real_fin)
    values (clave.user_id, ini, 'Entrenamiento', 'autocuidado', p_inicio, fin, p_inicio, fin);
    return 'bloque creado';
  end if;

  update bloque
     set real_inicio = coalesce(real_inicio, p_inicio),
         real_fin    = coalesce(real_inicio, p_inicio) + make_interval(mins => p_minutos),
         no_cumplido = false
   where id = blq;
  return 'bloque actualizado';
end $$;

revoke all on function registrar_entrenamiento(text, timestamptz, int) from public;
grant execute on function registrar_entrenamiento(text, timestamptz, int) to anon, authenticated;

-- ----------------------------------------------------------------------------
-- Los bloques repetidos que ya existen NO se borran solos. Para verlos (solo
-- lectura), días con más de un bloque "Entrenamiento" de FitTrack:
--
--   select (b.inicio at time zone 'America/Bogota')::date as dia,
--          count(*) as bloques,
--          string_agg(to_char(b.inicio at time zone 'America/Bogota', 'HH24:MI'), ', '
--                     order by b.inicio) as horas
--   from bloque b
--   join iniciativa i on i.id = b.iniciativa_id and i.categoria = 'ejercicio'
--   where b.titulo = 'Entrenamiento'
--   group by 1 having count(*) > 1
--   order by 1 desc;
--
-- Se borran a mano desde el calendario de El Becario (el de las 7:00 de cada
-- día de la lista, si ese día entrenaste en otro horario).
-- ----------------------------------------------------------------------------
