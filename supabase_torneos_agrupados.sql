-- ═══════════════════════════════════════════════════════════════
-- FILFA — Torneos agrupados (torneo principal + torneos de consolación)
-- Ejecutar en: Supabase Dashboard → SQL Editor. Se puede ejecutar varias
-- veces y antes o después de subir index.html (sin estas columnas la app
-- trata cada torneo por separado, como antes).
--
-- competiciones.torneo_principal_id: torneo del que cuelga (un solo
--   nivel). Si se borra el principal, sus torneos vuelven a estar sueltos.
-- competiciones.orden_grupo: orden dentro del grupo (0 = el principal).
--   Decide los puestos del palmarés: el principal da los primeros puestos,
--   después el primer torneo de consolación, luego el segundo…
-- ═══════════════════════════════════════════════════════════════

-- La columna con el mismo tipo que competiciones.id.
do $$
declare
  v_tipo text;
begin
  select format_type(atttypid, atttypmod) into v_tipo
    from pg_attribute where attrelid = 'public.competiciones'::regclass and attname = 'id';
  if not exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'competiciones' and column_name = 'torneo_principal_id') then
    execute format('alter table public.competiciones add column torneo_principal_id %s references public.competiciones(id) on delete set null', v_tipo);
  end if;
end $$;

alter table public.competiciones add column if not exists orden_grupo int not null default 0;
create index if not exists competiciones_principal_idx on public.competiciones(torneo_principal_id);

-- Coherencia: misma federación, no colgar de sí mismo y un solo nivel
-- (el principal no cuelga de otro y un torneo con torneos propios no
-- puede colgar de otro).
create or replace function public.competiciones_grupo_validar()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_principal competiciones;
begin
  if new.torneo_principal_id is null then return new; end if;
  if new.torneo_principal_id = new.id then raise exception 'torneo_grupo_mismo'; end if;
  select * into v_principal from competiciones where id = new.torneo_principal_id;
  if not found or v_principal.federacion_id <> new.federacion_id then raise exception 'torneo_grupo_federacion'; end if;
  if v_principal.torneo_principal_id is not null then raise exception 'torneo_grupo_niveles'; end if;
  if exists (select 1 from competiciones where torneo_principal_id = new.id) then raise exception 'torneo_grupo_niveles'; end if;
  return new;
end;
$$;

drop trigger if exists competiciones_grupo_validar on public.competiciones;
create trigger competiciones_grupo_validar
  before insert or update of torneo_principal_id on public.competiciones
  for each row execute function public.competiciones_grupo_validar();
