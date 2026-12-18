-- ═══════════════════════════════════════════════════════════════
-- FILFA — Cargar la pantalla Alineación en una sola petición
--
-- Antes, abrir Alineación (o cambiar de jornada) hacía 10-11 peticiones:
-- plantilla, posiciones de la liga, alineación, cierre, cesiones,
-- aplazados, snapshot, capitán, comodín de la jornada, comodines de la
-- temporada y, si no hay alineación guardada, la heredada. Cada petición
-- es una línea del Log Ingest del plan gratuito de Supabase.
--
-- cargar_alineacion(participante, federación, jornada) lo devuelve todo
-- en un jsonb. Es SECURITY INVOKER: se aplican las mismas reglas RLS que a
-- las consultas sueltas (cada usuario ve exactamente lo mismo que antes).
-- La app vuelve a las consultas sueltas si la función no existe.
--
-- Requiere: supabase_alineaciones_validacion.sql (alineaciones_heredadas).
-- Ejecutar en: Supabase Dashboard → SQL Editor
-- ═══════════════════════════════════════════════════════════════

create or replace function cargar_alineacion(p_participante_id uuid, p_federacion_id uuid, p_jornada int)
returns jsonb
language sql stable
set search_path = public
as $$
  select jsonb_build_object(
    'plantilla', coalesce((
      select jsonb_agg(jsonb_build_object(
               'jugador_id', p.jugador_id, 'lesionado', p.lesionado,
               'jugadores', (select jsonb_build_object('id', j.id, 'nombre', j.nombre, 'equipo', j.equipo,
                                                       'posicion', j.posicion, 'posicion_alt', j.posicion_alt)
                               from jugadores j where j.id = p.jugador_id)))
        from plantillas p where p.participante_id = p_participante_id), '[]'::jsonb),
    'pos_fed', coalesce((
      select jsonb_agg(jsonb_build_object('jugador_id', o.jugador_id, 'posicion', o.posicion, 'posicion_alt', o.posicion_alt))
        from jugadores_posicion_fed o where o.federacion_id = p_federacion_id), '[]'::jsonb),
    'ali', coalesce((
      select jsonb_agg(jsonb_build_object('jugador_id', a.jugador_id, 'es_titular', a.es_titular,
                                          'orden_suplente', a.orden_suplente, 'posicion_usada', a.posicion_usada,
                                          'orden_penalti', a.orden_penalti))
        from alineaciones a where a.participante_id = p_participante_id and a.jornada = p_jornada), '[]'::jsonb),
    'cierre', (select c.cierre from jornadas_cierre c
                where c.federacion_id = p_federacion_id and c.jornada = p_jornada limit 1),
    'cesiones', coalesce((
      select jsonb_agg(jsonb_build_object(
               'jugador_id', c.jugador_id,
               'jugadores', (select jsonb_build_object('id', j.id, 'nombre', j.nombre, 'equipo', j.equipo,
                                                       'posicion', j.posicion, 'posicion_alt', j.posicion_alt)
                               from jugadores j where j.id = c.jugador_id)))
        from cesiones c
       where c.participante_id = p_participante_id and c.federacion_id = p_federacion_id
         and c.jornada = p_jornada and c.estado = 'aprobada'), '[]'::jsonb),
    'aplazados', coalesce((
      select jsonb_agg(x.jugador_id) from jugadores_aplazados x
       where x.federacion_id = p_federacion_id and x.jornada = p_jornada), '[]'::jsonb),
    'snapshot', (
      select jsonb_build_object('datos', s.datos, 'puntos_totales', s.puntos_totales, 'cerrada_at', s.cerrada_at)
        from alineaciones_snapshot s
       where s.federacion_id = p_federacion_id and s.participante_id = p_participante_id and s.jornada = p_jornada
       limit 1),
    'capitan', (select k.jugador_id from capitanes k
                 where k.participante_id = p_participante_id and k.jornada = p_jornada limit 1),
    'comodines', coalesce((
      select jsonb_agg(jsonb_build_object('tipo', u.tipo, 'jornada', u.jornada))
        from comodines_usados u
       where u.participante_id = p_participante_id
         and (u.jornada = p_jornada or u.federacion_id = p_federacion_id)), '[]'::jsonb),
    -- Sin alineación guardada en la jornada: la heredada (misma regla que la RPC).
    'heredada', case
      when p_jornada > 1 and not exists (select 1 from alineaciones a
                                          where a.participante_id = p_participante_id and a.jornada = p_jornada)
      then coalesce((select jsonb_agg(to_jsonb(h))
                       from alineaciones_heredadas(array[p_participante_id], p_jornada) h), '[]'::jsonb)
    end
  );
$$;

revoke execute on function cargar_alineacion(uuid, uuid, int) from public, anon;
grant  execute on function cargar_alineacion(uuid, uuid, int) to authenticated;
