-- ═══════════════════════════════════════════════════════════════
-- FILFA — Renombrar un torneo
--
-- La quiniela guarda el nombre del torneo como texto:
--   · quiniela_partidos.competicion (protegido por el trigger
--     quiniela_partidos_validar, la app no puede cambiarlo)
--   · quiniela_resultados.por_competicion ({ "Nombre": aciertos })
--     (la app solo puede leerlo)
-- Si solo se cambiara competiciones.nombre, la columna del torneo en la
-- clasificación de quinielas se partiría en dos (nombre viejo y nuevo).
--
-- renombrar_torneo(id, nombre) cambia el nombre en los tres sitios a la vez.
-- Admin o moderador de la federación. No admite un nombre repetido en la
-- misma federación (la quiniela y el palmarés identifican el torneo por nombre).
--
-- Si otro torneo tiene el mismo nombre antiguo, solo se mueven los aciertos de los
-- partidos del que se renombra.
-- El id va como texto: competiciones.id puede ser entero o uuid según la instalación.
-- Requiere: supabase_quiniela.sql y supabase_fix_moderadores_rls.sql.
-- Ejecutar en: Supabase Dashboard → SQL Editor
-- ═══════════════════════════════════════════════════════════════

create or replace function renombrar_torneo(p_competicion_id text, p_nombre text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_comp  record;
  v_nuevo text := btrim(coalesce(p_nombre, ''));
begin
  select id, federacion_id, nombre into v_comp
    from competiciones where id::text = p_competicion_id for update;
  if not found then raise exception 'torneo_no_encontrado'; end if;
  if not es_admin_o_mod(v_comp.federacion_id) then raise exception 'no_autorizado'; end if;
  if v_nuevo = '' then raise exception 'nombre_vacio'; end if;
  if v_nuevo = v_comp.nombre then return jsonb_build_object('ok', true, 'cambios', 0); end if;
  if exists (select 1 from competiciones
              where federacion_id = v_comp.federacion_id and id <> v_comp.id
                and lower(btrim(nombre)) = lower(v_nuevo)) then
    raise exception 'nombre_repetido';
  end if;

  update competiciones set nombre = v_nuevo where id = v_comp.id;

  -- Partidos de quiniela de este torneo (el trigger deja pasar el cambio
  -- solo con esta variable activa, igual que al resolver).
  perform set_config('filfa.quiniela_resolviendo', '1', true);
  update quiniela_partidos qp set competicion = v_nuevo
    from partidos_competicion pc
    join fases_competicion f on f.id = pc.fase_id
   where qp.origen = 'torneo' and qp.partido_id = pc.id::text
     and f.competicion_id = v_comp.id and qp.competicion = v_comp.nombre;
  perform set_config('filfa.quiniela_resolviendo', '0', true);

  if not exists (select 1 from competiciones
                  where federacion_id = v_comp.federacion_id and id <> v_comp.id and nombre = v_comp.nombre) then
    -- Aciertos por torneo ya resueltos: renombra la clave (suma si ya existía).
    update quiniela_resultados
       set por_competicion = (por_competicion - v_comp.nombre)
           || jsonb_build_object(v_nuevo,
                coalesce((por_competicion ->> v_nuevo)::int, 0) + (por_competicion ->> v_comp.nombre)::int)
     where federacion_id = v_comp.federacion_id and por_competicion ? v_comp.nombre;
  else
    -- Hay otro torneo con el mismo nombre: la clave mezcla los aciertos de los
    -- dos. Solo se pasan al nombre nuevo los de los partidos de este torneo.
    update quiniela_resultados r
       set por_competicion =
             case when x.otros or (r.por_competicion ->> v_comp.nombre)::int > x.n
                  then r.por_competicion || jsonb_build_object(v_comp.nombre,
                         greatest((r.por_competicion ->> v_comp.nombre)::int - x.n, 0))
                  else r.por_competicion - v_comp.nombre end
             || jsonb_build_object(v_nuevo, coalesce((r.por_competicion ->> v_nuevo)::int, 0) + x.n)
      from (select pr.quiniela_id, pr.participante_id,
                   (count(*) filter (where pr.acertado and f.competicion_id = v_comp.id))::int as n,
                   bool_or(f.competicion_id = v_comp.id) as suyos,
                   bool_or(qp.competicion = v_comp.nombre) as otros
              from quiniela_pronosticos pr
              join quiniela_partidos qp on qp.id = pr.quiniela_partido_id
              left join partidos_competicion pc on pc.id::text = qp.partido_id
              left join fases_competicion f on f.id = pc.fase_id
             where qp.origen = 'torneo' and not qp.excluido
               and qp.competicion in (v_nuevo, v_comp.nombre)
             group by pr.quiniela_id, pr.participante_id) x
     where x.suyos and r.quiniela_id = x.quiniela_id and r.participante_id = x.participante_id
       and r.federacion_id = v_comp.federacion_id and r.por_competicion ? v_comp.nombre;
  end if;

  return jsonb_build_object('ok', true, 'anterior', v_comp.nombre, 'nombre', v_nuevo);
end;
$$;

grant execute on function renombrar_torneo(text, text) to authenticated;
