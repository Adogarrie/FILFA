-- ═══════════════════════════════════════════════════════════════
-- FILFA — Bloqueo de alineaciones, capitán y comodines en Supabase
--
-- Hasta ahora solo la app impedía cambiar una alineación cerrada; las
-- reglas de acceso dejaban a cada equipo editar la suya siempre. Con esto
-- lo impide también la base de datos.
--
-- Una jornada está CERRADA si ha pasado su hora de cierre (jornadas_cierre),
-- si está archivada (alineaciones_snapshot) o si es anterior a la jornada
-- actual de la liga. Se mira en el momento de guardar: si el admin mueve el
-- cierre a una fecha futura, la jornada vuelve a estar abierta.
--
-- Con la jornada cerrada, un equipo solo puede cambiar a los jugadores de
-- partidos aplazados (jugadores_aplazados). Los que ya jugaron quedan fijos:
-- mismo sitio (titular / suplente / fuera), misma posición usada y mismo
-- orden relativo en el banquillo y en los penaltis. El capitán y los
-- comodines no se pueden cambiar.
--
-- No se aplica al admin de la liga, al admin de la plataforma ni a las
-- llamadas sin usuario (clave de servicio, SQL Editor).
--
-- La app guarda la alineación con la función guardar_alineacion (una sola
-- petición), que compara la alineación nueva con la vigente (la guardada en
-- la jornada o, si no hay, la heredada de la anterior). Las escrituras
-- directas en la tabla siguen permitidas en jornadas abiertas y, en las
-- cerradas, solo sobre filas de aplazados (o sin cambios).
--
-- Además, los moderadores con permiso de puntos pueden quitar de una
-- alineación a un jugador aplazado (lo hace "Pts Jugadores" con los
-- aplazados traspasados a otro equipo).
--
-- ORDEN: sube antes index.html y sw.js (la app funciona sin este SQL) y
-- después ejecuta este archivo en Supabase Dashboard → SQL Editor.
-- Se puede ejecutar más de una vez.
-- ═══════════════════════════════════════════════════════════════

-- ── 1. Funciones auxiliares ─────────────────────────────────────

-- ¿Está cerrada la jornada para los equipos?
create or replace function alineacion_jornada_cerrada(p_federacion_id uuid, p_jornada int)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (select 1 from jornadas_cierre c
                  where c.federacion_id = p_federacion_id and c.jornada = p_jornada and c.cierre <= now())
      or exists (select 1 from alineaciones_snapshot s
                  where s.federacion_id = p_federacion_id and s.jornada = p_jornada)
      or coalesce(p_jornada < (select f.jornada_actual from federaciones f where f.id = p_federacion_id), false)
$$;

-- ¿Puede el usuario actual saltarse el bloqueo? (admin de la liga o de la plataforma)
create or replace function alineacion_gestor(p_federacion_id uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select auth.uid() is not null and (
    es_admin()
    or exists (select 1 from federaciones f where f.id = p_federacion_id and f.admin_user_id = auth.uid())
  )
$$;

-- ¿Está bloqueada esta fila? (jornada cerrada y jugador sin partido aplazado)
create or replace function alineacion_fila_bloqueada(p_federacion_id uuid, p_jornada int, p_jugador_id uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select alineacion_jornada_cerrada(p_federacion_id, p_jornada)
     and not exists (select 1 from jugadores_aplazados a
                      where a.federacion_id = p_federacion_id and a.jornada = p_jornada
                        and a.jugador_id = p_jugador_id)
$$;

-- ── 2. Trigger en alineaciones ──────────────────────────────────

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

  -- Reescribir una fila sin cambios (la app guarda la alineación entera).
  if tg_op = 'UPDATE'
     and (new.participante_id, new.jornada, new.jugador_id, new.es_titular,
          new.orden_suplente, new.posicion_usada, new.orden_penalti)
         is not distinct from
         (old.participante_id, old.jornada, old.jugador_id, old.es_titular,
          old.orden_suplente, old.posicion_usada, old.orden_penalti) then
    return new;
  end if;

  if tg_op in ('UPDATE', 'DELETE') and alineacion_fila_bloqueada(v_fed, old.jornada, old.jugador_id) then
    raise exception 'alineacion_cerrada';
  end if;
  -- En un upsert (insert ... on conflict do update) el trigger de INSERT salta
  -- antes de ver el conflicto: si la fila ya existe, decide el de UPDATE.
  if tg_op = 'INSERT' and exists (select 1 from alineaciones a
                                   where a.participante_id = new.participante_id and a.jornada = new.jornada
                                     and a.jugador_id = new.jugador_id) then
    return new;
  end if;
  if tg_op in ('UPDATE', 'INSERT') and alineacion_fila_bloqueada(v_fed, new.jornada, new.jugador_id) then
    raise exception 'alineacion_cerrada';
  end if;

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

drop trigger if exists alineaciones_bloqueo on alineaciones;
create trigger alineaciones_bloqueo
  before insert or update or delete on alineaciones
  for each row execute function alineaciones_bloqueo();

-- ── 3. Guardar una alineación completa ──────────────────────────
-- p_filas: [{ jugador_id, es_titular, orden_suplente, posicion_usada, orden_penalti }, ...]
-- Sustituye la alineación del equipo en esa jornada por estas filas.

create or replace function guardar_alineacion(p_participante_id uuid, p_jornada int, p_filas jsonb)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  v_fed     uuid;
  v_user    uuid;
  v_gestor  boolean;
  v_ref     int;
  v_ok      boolean;
begin
  if auth.uid() is null then raise exception 'sin_permiso'; end if;
  select federacion_id, user_id into v_fed, v_user from participantes where id = p_participante_id;
  if v_fed is null then raise exception 'sin_permiso'; end if;
  v_gestor := alineacion_gestor(v_fed);
  if not v_gestor and v_user is distinct from auth.uid() then raise exception 'sin_permiso'; end if;
  if p_filas is null or jsonb_typeof(p_filas) <> 'array' then raise exception 'alineacion_datos'; end if;

  if not v_gestor and alineacion_jornada_cerrada(v_fed, p_jornada) then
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

-- ── 4. Capitán y comodines: sin cambios con la jornada cerrada ──

create or replace function capitan_comodin_bloqueo()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_part uuid;
  v_jor  int;
  v_fed  uuid;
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

-- ── 5. Moderadores con permiso de puntos: quitar aplazados ──────
-- "Pts Jugadores" quita de la alineación del equipo antiguo a los aplazados
-- traspasados. Antes solo le dejaba al admin (al moderador le fallaba sin avisar).

drop policy if exists "Mod con puntos quita aplazados de alineaciones" on alineaciones;
create policy "Mod con puntos quita aplazados de alineaciones"
  on alineaciones for delete
  using (
    exists (
      select 1 from participantes pa
        join federaciones f on f.id = pa.federacion_id
       where pa.id = alineaciones.participante_id
         and f.puntos_mod_habilitado = true
         and es_admin_o_mod(f.id)
         and exists (select 1 from jugadores_aplazados ap
                      where ap.federacion_id = f.id and ap.jornada = alineaciones.jornada
                        and ap.jugador_id = alineaciones.jugador_id)
    )
  );
