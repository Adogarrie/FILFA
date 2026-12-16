-- ═══════════════════════════════════════════════════════════════
-- FILFA — Importar la clasificación de quinielas anterior (Excel
-- "CLASIFICACIÓN QUINIELAS 26_27.xlsx", J1–J11) en UNA federación.
--
-- Requiere supabase_quiniela_importacion.sql.
--
-- 1. Borra la quiniela de la J11 de la app (partidos, pronósticos y
--    resultados): sus aciertos ya están en el Excel.
-- 2. Crea una quiniela "resumen" en la jornada 0, ya resuelta y sin
--    partidos, con una fila por equipo: aciertos, JOR, Pleno 11, MAX, JG
--    y aciertos por competición (Primera, Segunda, TN, CL). La
--    clasificación de quinielas la suma a las de la app.
--
-- Equipos: primero se buscan por nombre exacto (sin mayúsculas, acentos
-- ni signos) y los que no casan se asignan al equipo libre más parecido.
--
-- USO
--   1. Cambia el UUID de v_fed y ejecuta tal cual (v_aplicar = false):
--      es una PRUEBA, no guarda nada y termina con un "error" que muestra
--      cómo ha emparejado cada equipo.
--   2. Si el emparejamiento está bien, pon v_aplicar := true y ejecútalo
--      otra vez. Se puede repetir: reemplaza la importación anterior.
-- No toca presupuestos.
-- ═══════════════════════════════════════════════════════════════
do $$
declare
  v_fed     uuid    := '<UUID_FEDERACION>';   -- ← cambia esto
  v_aplicar boolean := false;                 -- ← true para guardar
  v_q       bigint;
  v_r       record;
  v_inf     text := '';
  v_n       int;
begin
  if not exists (select 1 from federaciones where id = v_fed) then
    raise exception 'No existe la federación %', v_fed;
  end if;
  if not exists (select 1 from information_schema.columns
                  where table_name = 'quiniela_resultados' and column_name = 'max_aciertos') then
    raise exception 'Falta ejecutar supabase_quiniela_importacion.sql';
  end if;

  -- Nombre normalizado y parecido por trigramas (como pg_trgm, sin extensión).
  create or replace function pg_temp.qn(t text) returns text language sql immutable as $f$
    select trim(regexp_replace(regexp_replace(upper(translate(coalesce(t, ''),
             'áéíóúàèìòùäëïöüâêîôûÁÉÍÓÚÀÈÌÒÙÄËÏÖÜÂÊÎÔÛ', 'aeiouaeiouaeiouaeiouAEIOUAEIOUAEIOUAEIOU')),
             '[^A-Z0-9Ñ ]', ' ', 'g'), '\s+', ' ', 'g'))
  $f$;
  create or replace function pg_temp.qtri(t text) returns setof text language sql immutable as $f$
    select distinct substr(w, i, 3)
      from (select '  ' || p || ' ' as w from regexp_split_to_table(pg_temp.qn(t), ' ') p where p <> '') x,
           generate_series(1, length(w) - 2) i
  $f$;
  create or replace function pg_temp.qsim(a text, b text) returns numeric language sql immutable as $f$
    select coalesce(round((select count(*) from (select pg_temp.qtri(a) intersect select pg_temp.qtri(b)) i)::numeric
                  / nullif((select count(*) from (select pg_temp.qtri(a) union select pg_temp.qtri(b)) u), 0), 2), 0)
  $f$;

  drop table if exists pg_temp._imp_quiniela;
  create temp table _imp_quiniela (nombre text, aciertos int, jornadas int, exactos int, max_aciertos int, ganadas int,
                                   por_comp jsonb, participante_id uuid, parecido numeric);
  insert into _imp_quiniela (nombre, aciertos, jornadas, exactos, max_aciertos, ganadas, por_comp) values
    ('LEGENDARIO CF', 60, 11, 3, 7, 4, '{"Primera": 42, "Segunda": 18}'::jsonb),
    ('CD SAN BLAS', 59, 11, 0, 8, 2, '{"Primera": 42, "Segunda": 17}'::jsonb),
    ('COMO TÚ CF', 58, 11, 1, 8, 3, '{"Primera": 40, "Segunda": 18}'::jsonb),
    ('AC RIERA TEAM', 52, 11, 0, 7, 0, '{"Primera": 32, "Segunda": 20}'::jsonb),
    ('MIRAFLOWERS', 52, 11, 0, 6, 2, '{"Primera": 35, "Segunda": 17}'::jsonb),
    ('LOS GOONIES', 49, 11, 1, 6, 1, '{"Primera": 34, "Segunda": 15}'::jsonb),
    ('TIRALINEAS TEAM', 48, 11, 1, 7, 1, '{"Primera": 30, "Segunda": 18}'::jsonb),
    ('CUADRABONDIGAS UNITED', 48, 11, 0, 8, 1, '{"Primera": 30, "Segunda": 18}'::jsonb),
    ('BUGUIS', 47, 11, 2, 7, 2, '{"Primera": 32, "Segunda": 15}'::jsonb),
    ('CD FUENTEOLLETAS', 44, 11, 0, 6, 0, '{"Primera": 27, "Segunda": 17}'::jsonb),
    ('DEPORTIVO MAPE', 42, 11, 0, 6, 0, '{"Primera": 30, "Segunda": 12}'::jsonb),
    ('MACCABI DE LEVANTAR', 42, 11, 1, 7, 1, '{"Primera": 31, "Segunda": 11}'::jsonb),
    ('POLIDEPORTIVO ALIKINDOI', 41, 11, 0, 6, 0, '{"Primera": 33, "Segunda": 8}'::jsonb),
    ('GRANJA SUAREZ', 38, 11, 0, 5, 1, '{"Primera": 22, "Segunda": 16}'::jsonb);

  -- 1. Nombres que coinciden exactamente (normalizados).
  update _imp_quiniela i set participante_id = p.id, parecido = 1
    from participantes p
   where p.federacion_id = v_fed and pg_temp.qn(p.nombre) = pg_temp.qn(i.nombre);

  -- 2. El resto: la pareja (fila del Excel, equipo libre) más parecida, una a una.
  loop
    select i.nombre, p.id, pg_temp.qsim(i.nombre, p.nombre) as s into v_r
      from _imp_quiniela i
      cross join participantes p
     where i.participante_id is null
       and p.federacion_id = v_fed
       and not exists (select 1 from _imp_quiniela x where x.participante_id = p.id)
     order by 3 desc, i.nombre, p.nombre
     limit 1;
    exit when not found;
    update _imp_quiniela set participante_id = v_r.id, parecido = v_r.s where nombre = v_r.nombre;
  end loop;

  if exists (select 1 from _imp_quiniela where participante_id is null) then
    raise exception 'Hay más equipos en el Excel que en la federación; sin asignar: %',
      (select string_agg(nombre, ', ') from _imp_quiniela where participante_id is null);
  end if;

  -- Informe del emparejamiento.
  for v_r in select i.nombre, p.nombre as app, i.parecido
               from _imp_quiniela i join participantes p on p.id = i.participante_id
              order by i.parecido, i.nombre loop
    v_inf := v_inf || E'\n  ' || case when v_r.parecido = 1 then '   ' else '⚠️ ' end
          || v_r.nombre || '  →  ' || v_r.app
          || case when v_r.parecido = 1 then '' else '  (parecido ' || v_r.parecido || ')' end;
  end loop;
  select string_agg(nombre, ', ') into v_r from participantes p
   where p.federacion_id = v_fed and not exists (select 1 from _imp_quiniela i where i.participante_id = p.id);
  if v_r.string_agg is not null then
    v_inf := v_inf || E'\nEquipos de la federación que no están en el Excel: ' || v_r.string_agg;
  end if;
  select string_agg('J' || jornada || ' (' || estado || ')', ', ' order by jornada) into v_r
    from quinielas where federacion_id = v_fed and jornada between 1 and 10;
  if v_r.string_agg is not null then
    v_inf := v_inf || E'\n⚠️ Ya hay quinielas en la app de jornadas que incluye el Excel (contarían dos veces): '
          || v_r.string_agg;
  end if;
  select count(*) into v_n from quinielas where federacion_id = v_fed and jornada = 11;
  v_inf := v_inf || E'\nQuiniela J11 en la app: ' || case when v_n > 0 then 'se borrará' else 'no hay' end;

  if not v_aplicar then
    raise exception E'MODO PRUEBA: no se ha guardado nada. Emparejamiento (Excel → app):%\nSi está bien, pon v_aplicar := true y vuelve a ejecutarlo.', v_inf;
  end if;

  -- 3. Borrar la quiniela J11 de la app (en cascada: partidos, pronósticos y resultados).
  delete from quinielas where federacion_id = v_fed and jornada = 11;

  -- 4. Quiniela resumen (jornada 0), resuelta y sin partidos.
  insert into quinielas (federacion_id, jornada, estado, resuelta_at, premio, coste)
  values (v_fed, 0, 'resuelta', now(), 0, 0)
  on conflict (federacion_id, jornada) do nothing;
  select id into v_q from quinielas where federacion_id = v_fed and jornada = 0;

  delete from quiniela_resultados where quiniela_id = v_q;
  insert into quiniela_resultados
    (quiniela_id, federacion_id, participante_id, jornada, aciertos, exactos, por_competicion,
     ganador, premio, coste, jornadas, ganadas, max_aciertos)
  select v_q, v_fed, participante_id, 0, aciertos, exactos, por_comp, false, 0, 0, jornadas, ganadas, max_aciertos
    from _imp_quiniela;
  get diagnostics v_n = row_count;
  raise notice 'Importados % equipos. Emparejamiento:%', v_n, v_inf;
end $$;
