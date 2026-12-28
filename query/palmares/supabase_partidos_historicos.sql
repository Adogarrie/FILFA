-- ═══════════════════════════════════════════════════════════════
-- Partidos históricos (para el ⚔️ Cara a cara)
-- Requiere supabase_palmares.sql. Se puede ejecutar varias veces.
--
-- Los partidos de la Liga FILFA (h2h_partidos) se borran al reiniciar la
-- temporada. Aquí se guardan los de temporadas pasadas:
--   · importados desde Excel (Admin → Competiciones → Partidos históricos)
--   · copiados solos al cerrar la temporada (cerrar_temporada, abajo)
--
-- Cada equipo va por nombre (así se conservan los que ya no están en la
-- liga) y, si sigue en la liga, también por su id de participante.
-- Goles = resultado (con la ventaja local); pts = puntos fantasy SIN la
-- ventaja local, como h2h_partidos.fantasy_local/visitante.
-- ═══════════════════════════════════════════════════════════════

create table if not exists partidos_historicos (
  id              bigint generated always as identity primary key,
  federacion_id   uuid    not null references federaciones(id) on delete cascade,
  temporada       text    not null,
  competicion     text    not null,                  -- 'Liga FILFA', 'Primera División', 'Torneo de Navidad'…
  tipo            text    not null default 'liga' check (tipo in ('liga', 'torneo', 'otra')),
  ronda           text,                              -- 'J5', 'Semifinales'…
  orden           int,                               -- para ordenar dentro de la temporada (nº de jornada)
  local           text    not null,
  visitante       text    not null,
  local_id        uuid    references participantes(id) on delete set null,
  visitante_id    uuid    references participantes(id) on delete set null,
  goles_local     int,
  goles_visitante int,
  pen_local       int,
  pen_visitante   int,
  pts_local       numeric,
  pts_visitante   numeric,
  origen          text    not null default 'importado' check (origen in ('importado', 'app')),
  created_at      timestamptz not null default now()
);

create index if not exists partidos_historicos_fed_temp on partidos_historicos (federacion_id, temporada, competicion);
create index if not exists partidos_historicos_local    on partidos_historicos (local_id);
create index if not exists partidos_historicos_visit    on partidos_historicos (visitante_id);

alter table partidos_historicos enable row level security;
drop policy if exists partidos_historicos_select on partidos_historicos;
drop policy if exists partidos_historicos_admin  on partidos_historicos;
create policy partidos_historicos_select on partidos_historicos for select to authenticated
  using (es_miembro_federacion(federacion_id));
create policy partidos_historicos_admin on partidos_historicos for all to authenticated
  using (federacion_id in (select id from federaciones where admin_user_id = auth.uid()))
  with check (federacion_id in (select id from federaciones where admin_user_id = auth.uid()));
revoke all on partidos_historicos from anon;
grant select, insert, update, delete on partidos_historicos to authenticated;

-- Resumen por temporada y competición (lista de la pestaña Partidos sin descargar todas las filas).
-- security_invoker: respeta el RLS de partidos_historicos (solo miembros de la federación).
create or replace view partidos_historicos_grupos with (security_invoker = true) as
  select federacion_id, temporada, competicion, min(tipo) as tipo, count(*)::int as partidos,
         count(distinct ronda)::int as rondas, bool_or(origen = 'app') as app,
         max(id) as ultimo_id   -- cambia al reimportar: la app renueva su copia local
    from partidos_historicos
   group by federacion_id, temporada, competicion;
revoke all on partidos_historicos_grupos from anon;
grant select on partidos_historicos_grupos to authenticated;

-- Equivalencias de nombres del Excel → equipo ({ "gonzalez unt": "<uuid>" | "n:Nombre" }),
-- para no tener que elegirlas otra vez en la siguiente importación.
alter table federaciones add column if not exists alias_equipos jsonb not null default '{}'::jsonb;

-- ─── Cerrar la temporada: además, copia los partidos de la Liga FILFA ───
-- Igual que en supabase_palmares.sql, pero antes del reinicio guarda en
-- partidos_historicos los partidos de liga ya jugados, con el nombre de la
-- temporada del palmarés. Con p_datos null (sin palmarés) no se copian.
create or replace function cerrar_temporada(p_federacion_id uuid, p_datos jsonb)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare v_temp bigint;
begin
  if p_datos is not null then
    v_temp := guardar_palmares_temporada(p_federacion_id, p_datos || '{"origen":"app"}'::jsonb);
    insert into partidos_historicos (federacion_id, temporada, competicion, tipo, ronda, orden,
                                     local, visitante, local_id, visitante_id,
                                     goles_local, goles_visitante, pts_local, pts_visitante, origen)
    select m.federacion_id, trim(p_datos->>'temporada'), coalesce(d.nombre, 'Liga FILFA'), 'liga', 'J' || m.jornada, m.jornada,
           pl.nombre, pv.nombre, m.local_id, m.visitante_id,
           round(m.pts_local)::int, round(m.pts_visitante)::int, m.fantasy_local, m.fantasy_visitante, 'app'
      from h2h_partidos m
      join participantes pl on pl.id = m.local_id
      join participantes pv on pv.id = m.visitante_id
      left join divisiones d on d.id = m.division_id
     where m.federacion_id = p_federacion_id
       and m.pts_local is not null and m.pts_visitante is not null;
  end if;
  perform reiniciar_federacion(p_federacion_id);
  return jsonb_build_object('ok', true, 'temporada_id', v_temp);
end;
$$;

revoke all on function cerrar_temporada(uuid, jsonb) from public, anon;
grant execute on function cerrar_temporada(uuid, jsonb) to authenticated;
