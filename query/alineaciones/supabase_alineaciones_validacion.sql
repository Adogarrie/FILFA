-- ═══════════════════════════════════════════════════════════════
-- FILFA — Alineaciones heredadas sin doble recuento y más comprobaciones
--          en Supabase al guardar alineaciones, capitán y comodines
--
-- 1. ALINEACIONES HEREDADAS
--    Si un equipo no guarda alineación en una jornada, vale la guardada más
--    reciente anterior. Hasta ahora se copiaba entera, también con jugadores
--    que el equipo ya había vendido antes de la jornada (o que solo tenía
--    cedidos en aquella jornada): esos jugadores puntuaban para el equipo
--    antiguo y para el nuevo.
--
--    Ahora, de la alineación heredada solo cuenta un jugador si:
--      · sigue en la plantilla del equipo, o
--      · está cedido al equipo en esa jornada, o
--      · el equipo lo vendió DESPUÉS del cierre de la jornada (ya había
--        jugado para él), salvo que su partido esté aplazado: entonces lo
--        pierde (regla de los aplazados).
--    Para saber cuándo se vendió cada jugador, se apuntan las bajas de las
--    plantillas (tabla plantilla_bajas, desde que se ejecuta este archivo).
--    Momento del cierre: la hora de cierre de la jornada (jornadas_cierre) o,
--    si no hay, cuando se archivó. Sin ninguno de los dos, un jugador vendido
--    no cuenta en la alineación heredada.
--    La app pide las alineaciones heredadas ya filtradas con la función
--    alineaciones_heredadas (una sola petición para todos los equipos).
--
-- 2. COMPROBACIONES AL GUARDAR (guardar_alineacion), además del bloqueo de
--    jornada cerrada de supabase_bloqueo_alineaciones.sql:
--      · cada jugador es del equipo (plantilla o cesión aprobada de la jornada);
--      · no hay lesionados;
--      · la posición usada es una de las del jugador (en esta liga);
--      · como mucho 11 titulares y, con 11, 1 portero y una formación válida.
--    Con la jornada cerrada se comprueban solo los aplazados (el resto tiene
--    que quedar igual que estaba). Las escrituras directas en la tabla
--    (sin guardar_alineacion) ya no se permiten a los equipos; borrar sí.
--
-- 3. CAPITÁN Y COMODINES (además del bloqueo con la jornada cerrada):
--      · el capitán es un jugador del equipo (plantilla o cesión de la jornada);
--      · el comodín está activado en la liga, no se pasa del máximo de usos
--        y no hay otro comodín en la misma jornada.
--
-- Nada de esto se aplica al admin de la liga, al admin de la plataforma ni
-- a las llamadas sin usuario (clave de servicio, SQL Editor).
--
-- ORDEN: requiere supabase_bloqueo_alineaciones.sql. Sube antes index.html y
-- sw.js (la app funciona sin este SQL) y después ejecuta este archivo en
-- Supabase Dashboard → SQL Editor. Se puede ejecutar más de una vez.
-- ═══════════════════════════════════════════════════════════════

-- ── 1. Registro de bajas de las plantillas ──────────────────────

create table if not exists plantilla_bajas (
  id              bigserial   primary key,
  federacion_id   uuid        not null references federaciones(id)  on delete cascade,
  participante_id uuid        not null references participantes(id) on delete cascade,
  jugador_id      uuid        not null references jugadores(id)     on delete cascade,
  fecha           timestamptz not null default now()
);
create index if not exists plantilla_bajas_part_jug on plantilla_bajas (participante_id, jugador_id);
create index if not exists plantilla_bajas_fed      on plantilla_bajas (federacion_id);

alter table plantilla_bajas enable row level security;
grant select on plantilla_bajas to authenticated;

drop policy if exists "Miembros ven bajas de plantilla" on plantilla_bajas;
create policy "Miembros ven bajas de plantilla" on plantilla_bajas for select
  using (es_admin() or es_admin_o_mod(federacion_id) or es_miembro_federacion(federacion_id));

-- Cada jugador que sale de una plantilla (venta, traspaso, liberación, baja
-- del catálogo...). Si se borra el equipo entero no se apunta nada.
create or replace function plantillas_apuntar_baja()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  insert into plantilla_bajas (federacion_id, participante_id, jugador_id)
  select p.federacion_id, old.participante_id, old.jugador_id
    from participantes p
   where p.id = old.participante_id and old.jugador_id is not null
     and exists (select 1 from jugadores j where j.id = old.jugador_id);
  return old;
end;
$$;

drop trigger if exists plantillas_apuntar_baja on plantillas;
create trigger plantillas_apuntar_baja
  after delete on plantillas
  for each row execute function plantillas_apuntar_baja();

-- ── 2. Regla de la alineación heredada ──────────────────────────

-- Momento en que se cerró la jornada: hora de cierre o, si no hay, archivo.
create or replace function alineacion_momento_cierre(p_federacion_id uuid, p_jornada int)
returns timestamptz
language sql stable security definer set search_path = public
as $$
  select coalesce(
    (select c.cierre from jornadas_cierre c
      where c.federacion_id = p_federacion_id and c.jornada = p_jornada),
    (select min(s.cerrada_at) from alineaciones_snapshot s
      where s.federacion_id = p_federacion_id and s.jornada = p_jornada))
$$;

-- ¿Cuenta este jugador de una alineación heredada para el equipo en la jornada?
create or replace function alineacion_heredada_vale(p_participante_id uuid, p_jornada int, p_jugador_id uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (select 1 from plantillas pl
                  where pl.participante_id = p_participante_id and pl.jugador_id = p_jugador_id)
      or exists (select 1 from cesiones c
                  where c.participante_id = p_participante_id and c.jornada = p_jornada
                    and c.jugador_id = p_jugador_id and c.estado = 'aprobada')
      or exists (
        select 1
          from participantes p
          join plantilla_bajas b on b.participante_id = p.id and b.jugador_id = p_jugador_id
         where p.id = p_participante_id
           and not exists (select 1 from jugadores_aplazados a
                            where a.federacion_id = p.federacion_id and a.jornada = p_jornada
                              and a.jugador_id = p_jugador_id)
           and b.fecha >= alineacion_momento_cierre(p.federacion_id, p_jornada))
$$;

-- Alineaciones heredadas (ya filtradas) de varios equipos en una jornada: la
-- guardada más reciente anterior a p_jornada de cada uno. Pensada para los
-- equipos que no tienen alineación propia en p_jornada. Respeta las reglas de
-- acceso de alineaciones (security invoker).
create or replace function alineaciones_heredadas(p_participantes uuid[], p_jornada int)
returns table (participante_id uuid, jornada_ref int, jugador_id uuid, es_titular boolean,
               orden_suplente int, posicion_usada text, orden_penalti int)
language sql stable set search_path = public
as $$
  with ref as (
    select a.participante_id as pid, max(a.jornada) as jref
      from alineaciones a
     where a.participante_id = any(p_participantes) and a.jornada < p_jornada
     group by a.participante_id
  )
  select a.participante_id, r.jref, a.jugador_id, a.es_titular, a.orden_suplente,
         a.posicion_usada::text, a.orden_penalti::int
    from ref r
    join alineaciones a on a.participante_id = r.pid and a.jornada = r.jref
   where alineacion_heredada_vale(r.pid, p_jornada, a.jugador_id)
$$;

revoke execute on function alineaciones_heredadas(uuid[], int) from public, anon;
grant  execute on function alineaciones_heredadas(uuid[], int) to authenticated;

-- ── 3. Guardar una alineación completa (sustituye a la anterior) ─
-- p_filas: [{ jugador_id, es_titular, orden_suplente, posicion_usada, orden_penalti }, ...]

create or replace function guardar_alineacion(p_participante_id uuid, p_jornada int, p_filas jsonb)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  v_fed     uuid;
  v_user    uuid;
  v_gestor  boolean;
  v_cerrada boolean;
  v_ref     int;
  v_ok      boolean;
  v_ajeno   boolean;
  v_les     boolean;
  v_pos     boolean;
  v_tit     int;
  v_por     int;
  v_def     int;
  v_med     int;
  v_del     int;
begin
  if auth.uid() is null then raise exception 'sin_permiso'; end if;
  select federacion_id, user_id into v_fed, v_user from participantes where id = p_participante_id;
  if v_fed is null then raise exception 'sin_permiso'; end if;
  v_gestor := alineacion_gestor(v_fed);
  if not v_gestor and v_user is distinct from auth.uid() then raise exception 'sin_permiso'; end if;
  if p_filas is null or jsonb_typeof(p_filas) <> 'array' then raise exception 'alineacion_datos'; end if;

  if not v_gestor then
    v_cerrada := alineacion_jornada_cerrada(v_fed, p_jornada);

    -- 3a. Jornada cerrada: solo pueden cambiar los aplazados.
    if v_cerrada then
      -- Alineación vigente: la guardada en la jornada o, si no hay, la heredada.
      if exists (select 1 from alineaciones where participante_id = p_participante_id and jornada = p_jornada) then
        v_ref := p_jornada;
      else
        select max(jornada) into v_ref from alineaciones
         where participante_id = p_participante_id and jornada < p_jornada;
      end if;

      with aplz as (
        select jugador_id from jugadores_aplazados where federacion_id = v_fed and jornada = p_jornada
      ), viejo as (
        select a.jugador_id, a.es_titular, a.orden_suplente,
               case when a.es_titular then a.posicion_usada::text end as pu, a.orden_penalti::int as op
          from alineaciones a
         where a.participante_id = p_participante_id and a.jornada = v_ref
           and not exists (select 1 from aplz where aplz.jugador_id = a.jugador_id)
           -- De una heredada solo cuenta lo que sigue valiendo (vendidos antes, no).
           and (v_ref = p_jornada or alineacion_heredada_vale(p_participante_id, p_jornada, a.jugador_id))
      ), nuevo as (
        select x.jugador_id, coalesce(x.es_titular, true) as es_titular, x.orden_suplente,
               case when coalesce(x.es_titular, true) then x.posicion_usada end as pu, x.orden_penalti as op
          from jsonb_to_recordset(p_filas) as x(jugador_id uuid, es_titular boolean, orden_suplente int,
                                                posicion_usada text, orden_penalti int)
         where not exists (select 1 from aplz where aplz.jugador_id = x.jugador_id)
      )
      select
            not exists (select jugador_id, es_titular, pu from viejo except select jugador_id, es_titular, pu from nuevo)
        and not exists (select jugador_id, es_titular, pu from nuevo except select jugador_id, es_titular, pu from viejo)
        -- Orden relativo del banquillo y de los penaltis entre los que ya jugaron.
        and (select array_agg(jugador_id order by orden_suplente nulls last, jugador_id) from viejo where not es_titular)
            is not distinct from
            (select array_agg(jugador_id order by orden_suplente nulls last, jugador_id) from nuevo where not es_titular)
        and (select array_agg(jugador_id order by op, jugador_id) from viejo where es_titular and op is not null)
            is not distinct from
            (select array_agg(jugador_id order by op, jugador_id) from nuevo where es_titular and op is not null)
        into v_ok;

      if not v_ok then raise exception 'alineacion_cerrada'; end if;
    end if;

    -- 3b. Jugadores que se comprueban: todos con la jornada abierta; con la
    --     jornada cerrada, los aplazados (el resto ya está comparado arriba).
    with f as (
      select x.jugador_id, coalesce(x.es_titular, true) as titular, x.posicion_usada as pu,
             coalesce(o.posicion, j.posicion)::text as pos,
             (case when o.jugador_id is not null then o.posicion_alt else j.posicion_alt end)::text as alt,
             not v_cerrada or exists (select 1 from jugadores_aplazados a
                                       where a.federacion_id = v_fed and a.jornada = p_jornada
                                         and a.jugador_id = x.jugador_id) as comprobar,
             exists (select 1 from plantillas pl
                      where pl.participante_id = p_participante_id and pl.jugador_id = x.jugador_id)
             or exists (select 1 from cesiones c
                         where c.participante_id = p_participante_id and c.jornada = p_jornada
                           and c.jugador_id = x.jugador_id and c.estado = 'aprobada') as del_equipo,
             exists (select 1 from plantillas pl
                      where pl.participante_id = p_participante_id and pl.jugador_id = x.jugador_id
                        and pl.lesionado) as lesionado
        from jsonb_to_recordset(p_filas) as x(jugador_id uuid, es_titular boolean, posicion_usada text)
        left join jugadores j on j.id = x.jugador_id
        left join jugadores_posicion_fed o on o.federacion_id = v_fed and o.jugador_id = x.jugador_id
    )
    select coalesce(bool_or(comprobar and not del_equipo), false),
           coalesce(bool_or(comprobar and lesionado), false),
           -- Posición usada: una de las del jugador en esta liga.
           coalesce(bool_or(comprobar and titular and pu is not null
                            and pu is distinct from pos and pu is distinct from alt), false),
           count(*) filter (where titular),
           count(*) filter (where titular and coalesce(pu, pos) = 'POR'),
           count(*) filter (where titular and coalesce(pu, pos) = 'DEF'),
           count(*) filter (where titular and coalesce(pu, pos) = 'MED'),
           count(*) filter (where titular and coalesce(pu, pos) = 'DEL')
      into v_ajeno, v_les, v_pos, v_tit, v_por, v_def, v_med, v_del
      from f;

    if v_ajeno then raise exception 'alineacion_jugador_ajeno'; end if;   -- ni en plantilla ni cedido
    if v_les   then raise exception 'alineacion_lesionado'; end if;
    if v_pos   then raise exception 'alineacion_posicion'; end if;
    -- Titulares y formación (con 11 titulares; con menos se puede guardar).
    if v_tit > 11 then raise exception 'alineacion_titulares'; end if;
    if v_tit = 11 and not (v_por = 1 and (v_def, v_med, v_del) in (
         (5,4,1),(5,3,2),(5,2,3),(4,5,1),(4,4,2),(4,3,3),(4,2,4),(3,5,2),(3,6,1),(3,4,3),(3,3,4))) then
      raise exception 'alineacion_formacion';
    end if;
  end if;

  perform set_config('filfa.alineacion_validada', 'on', true);

  delete from alineaciones a
   where a.participante_id = p_participante_id and a.jornada = p_jornada
     and not exists (select 1 from jsonb_to_recordset(p_filas) as x(jugador_id uuid) where x.jugador_id = a.jugador_id);

  insert into alineaciones (participante_id, jornada, jugador_id, es_titular, orden_suplente, posicion_usada, orden_penalti)
  select p_participante_id, p_jornada, x.jugador_id, coalesce(x.es_titular, true), x.orden_suplente,
         x.posicion_usada::posicion_tipo, x.orden_penalti
    from jsonb_to_recordset(p_filas) as x(jugador_id uuid, es_titular boolean, orden_suplente int,
                                          posicion_usada text, orden_penalti int)
  on conflict (participante_id, jornada, jugador_id) do update
     set es_titular     = excluded.es_titular,
         orden_suplente = excluded.orden_suplente,
         posicion_usada = excluded.posicion_usada,
         orden_penalti  = excluded.orden_penalti;

  perform set_config('filfa.alineacion_validada', 'off', true);
end;
$$;

revoke execute on function guardar_alineacion(uuid, int, jsonb) from public, anon;
grant  execute on function guardar_alineacion(uuid, int, jsonb) to authenticated;

-- ── 4. Escrituras directas en alineaciones ──────────────────────
-- Los equipos ya solo pueden añadir o cambiar filas con guardar_alineacion
-- (que lo comprueba todo). Borrar sigue igual: en jornada abierta cualquier
-- fila; en cerrada, solo las de aplazados.

create or replace function alineaciones_bloqueo()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_fed uuid;
begin
  -- Sin usuario (clave de servicio, SQL Editor) o ya validado por guardar_alineacion.
  if auth.uid() is null or coalesce(current_setting('filfa.alineacion_validada', true), '') = 'on' then
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;

  select federacion_id into v_fed from participantes
   where id = case when tg_op = 'DELETE' then old.participante_id else new.participante_id end;
  if v_fed is null or alineacion_gestor(v_fed) then
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;

  -- Reescribir una fila sin cambios.
  if tg_op = 'UPDATE'
     and (new.participante_id, new.jornada, new.jugador_id, new.es_titular,
          new.orden_suplente, new.posicion_usada, new.orden_penalti)
         is not distinct from
         (old.participante_id, old.jornada, old.jugador_id, old.es_titular,
          old.orden_suplente, old.posicion_usada, old.orden_penalti) then
    return new;
  end if;

  if tg_op in ('INSERT', 'UPDATE') then raise exception 'alineacion_usar_rpc'; end if;

  if alineacion_fila_bloqueada(v_fed, old.jornada, old.jugador_id) then
    raise exception 'alineacion_cerrada';
  end if;
  return old;
end;
$$;

drop trigger if exists alineaciones_bloqueo on alineaciones;
create trigger alineaciones_bloqueo
  before insert or update or delete on alineaciones
  for each row execute function alineaciones_bloqueo();

-- ── 5. Capitán y comodines ──────────────────────────────────────

create or replace function capitan_comodin_bloqueo()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_part uuid;
  v_jor  int;
  v_fed  uuid;
  v_max  int;
  v_hab  boolean;
begin
  if auth.uid() is null then
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;
  if tg_op = 'DELETE' then v_part := old.participante_id; v_jor := old.jornada;
  else v_part := new.participante_id; v_jor := new.jornada; end if;
  select federacion_id into v_fed from participantes where id = v_part;

  if v_fed is not null and not alineacion_gestor(v_fed) then
    if alineacion_jornada_cerrada(v_fed, v_jor) then raise exception 'alineacion_cerrada'; end if;
    -- Mover la fila a otra jornada (cerrada) tampoco.
    if tg_op = 'UPDATE' and alineacion_jornada_cerrada(v_fed, old.jornada) then raise exception 'alineacion_cerrada'; end if;

    if tg_op in ('INSERT', 'UPDATE') then
      if new.federacion_id is distinct from v_fed then raise exception 'sin_permiso'; end if;

      if tg_table_name = 'capitanes' then
        if new.jugador_id is not null
           and not exists (select 1 from plantillas pl
                            where pl.participante_id = v_part and pl.jugador_id = new.jugador_id)
           and not exists (select 1 from cesiones c
                            where c.participante_id = v_part and c.jornada = v_jor
                              and c.jugador_id = new.jugador_id and c.estado = 'aprobada') then
          raise exception 'alineacion_jugador_ajeno';
        end if;

      elsif tg_table_name = 'comodines_usados' then
        select case when new.tipo = 'capitan' then f.comodin_capitan_habilitado else f.comodin_banquillo_habilitado end,
               case when new.tipo = 'capitan' then f.max_comodin_capitan        else f.max_comodin_banquillo        end
          into v_hab, v_max
          from federaciones f where f.id = v_fed;
        if not coalesce(v_hab, false) then raise exception 'comodin_desactivado'; end if;
        if exists (select 1 from comodines_usados c
                    where c.participante_id = v_part and c.jornada = v_jor and c.tipo <> new.tipo
                      and (tg_op = 'INSERT' or c.id <> new.id)) then
          raise exception 'comodin_doble';
        end if;
        if v_max is not null and (select count(*) from comodines_usados c
                                   where c.participante_id = v_part and c.tipo = new.tipo
                                     and c.jornada <> v_jor
                                     and (tg_op = 'INSERT' or c.id <> new.id)) >= v_max then
          raise exception 'comodin_maximo';
        end if;
      end if;
    end if;
  end if;

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

drop trigger if exists capitanes_bloqueo on capitanes;
create trigger capitanes_bloqueo
  before insert or update or delete on capitanes
  for each row execute function capitan_comodin_bloqueo();

drop trigger if exists comodines_usados_bloqueo on comodines_usados;
create trigger comodines_usados_bloqueo
  before insert or update or delete on comodines_usados
  for each row execute function capitan_comodin_bloqueo();
