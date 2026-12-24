-- ═══════════════════════════════════════════════════════════════
-- Palmarés: torneos de consolación enganchados a su torneo principal
-- Requiere supabase_palmares.sql. Se puede ejecutar varias veces.
--
-- Una competición de tipo torneo puede colgar de otro torneo de la misma
-- temporada (principal_id). Tiene su propio podio y su propia tabla de
-- puntos; ganarla no cuenta como título (sale aparte en la vitrina).
-- ═══════════════════════════════════════════════════════════════

alter table palmares_competiciones
  add column if not exists principal_id bigint references palmares_competiciones(id) on delete set null;

-- Reglas: torneo de un torneo, de la misma temporada y un solo nivel.
create or replace function palmares_comprobar_consolacion()
returns trigger
language plpgsql set search_path = public
as $$
declare p palmares_competiciones;
begin
  if new.principal_id is null then return new; end if;
  if new.principal_id = new.id then raise exception 'palmares_consolacion_invalida'; end if;
  select * into p from palmares_competiciones where id = new.principal_id;
  if p.id is null or p.temporada_id <> new.temporada_id or p.tipo <> 'torneo' or new.tipo <> 'torneo'
     or p.principal_id is not null then
    raise exception 'palmares_consolacion_invalida';
  end if;
  if exists (select 1 from palmares_competiciones where principal_id = new.id) then
    raise exception 'palmares_consolacion_invalida';
  end if;
  return new;
end;
$$;

drop trigger if exists palmares_consolacion_check on palmares_competiciones;
create trigger palmares_consolacion_check
  before insert or update of principal_id, temporada_id, tipo on palmares_competiciones
  for each row execute function palmares_comprobar_consolacion();

-- guardar_palmares_temporada: cada competición admite "principal" (nombre de
-- otro torneo de la misma temporada en p_datos). Resto igual que antes.
create or replace function guardar_palmares_temporada(p_federacion_id uuid, p_datos jsonb)
returns bigint
language plpgsql security definer set search_path = public
as $$
declare
  v_temp bigint;
  v_comp bigint;
  c jsonb;
  e jsonb;
  r jsonb;
  i int := 0;
begin
  if not exists (select 1 from federaciones where id = p_federacion_id and admin_user_id = auth.uid()) then
    raise exception 'no_autorizado';
  end if;
  if coalesce(trim(p_datos->>'temporada'), '') = '' then
    raise exception 'palmares_sin_temporada';
  end if;
  if exists (select 1 from palmares_temporadas where federacion_id = p_federacion_id
                                                  and nombre = trim(p_datos->>'temporada')) then
    raise exception 'palmares_temporada_existe';
  end if;

  insert into palmares_temporadas (federacion_id, nombre, origen)
  values (p_federacion_id, trim(p_datos->>'temporada'), coalesce(p_datos->>'origen', 'manual'))
  returning id into v_temp;

  for c in select * from jsonb_array_elements(coalesce(p_datos->'competiciones', '[]'::jsonb)) loop
    i := i + 1;
    insert into palmares_competiciones (temporada_id, federacion_id, tipo, nombre, orden, participantes, puntos)
    values (v_temp, p_federacion_id, c->>'tipo', trim(c->>'nombre'), coalesce((c->>'orden')::int, i),
            (c->>'participantes')::int, nullif(c->'puntos', 'null'::jsonb))
    returning id into v_comp;
    for e in select * from jsonb_array_elements(coalesce(c->'entradas', '[]'::jsonb)) loop
      insert into palmares (competicion_id, federacion_id, puesto, participante_id, equipo,
                            puntos_comp, movimiento, puntos_manual, detalle)
      values (v_comp, p_federacion_id, (e->>'puesto')::int, (e->>'participante_id')::uuid, trim(e->>'equipo'),
              (e->>'puntos_comp')::numeric, e->>'movimiento', (e->>'puntos_manual')::numeric, e->>'detalle');
    end loop;
  end loop;

  -- Consolaciones: enlazar con su torneo principal (por nombre, en esta temporada).
  for c in select * from jsonb_array_elements(coalesce(p_datos->'competiciones', '[]'::jsonb)) loop
    if coalesce(trim(c->>'principal'), '') <> '' then
      update palmares_competiciones h
         set principal_id = (select p.id from palmares_competiciones p
                              where p.temporada_id = v_temp and p.tipo = 'torneo' and p.nombre = trim(c->>'principal'))
       where h.temporada_id = v_temp and h.tipo = c->>'tipo' and h.nombre = trim(c->>'nombre');
    end if;
  end loop;

  for r in select * from jsonb_array_elements(coalesce(p_datos->'records', '[]'::jsonb)) loop
    insert into palmares_records (temporada_id, federacion_id, tipo, valor, participante_id, equipo, detalle)
    values (v_temp, p_federacion_id, r->>'tipo', (r->>'valor')::numeric, (r->>'participante_id')::uuid,
            trim(r->>'equipo'), r->>'detalle');
  end loop;

  return v_temp;
end;
$$;

revoke all on function guardar_palmares_temporada(uuid, jsonb) from public, anon;
grant execute on function guardar_palmares_temporada(uuid, jsonb) to authenticated;
