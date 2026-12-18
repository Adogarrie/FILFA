-- ═══════════════════════════════════════════════════════════════
-- FILFA — Datos de inicio de sesión en una sola petición
--
-- Al abrir la app se pedían por separado: mis equipos, las ligas en las que
-- juego, las ligas que administro y si soy moderador (4 peticiones, cada una
-- una línea del Log Ingest del plan gratuito de Supabase).
--
-- datos_inicio() lo devuelve todo en un jsonb para el usuario conectado:
--   participantes: mis equipos (más antiguo primero), cada uno con su federación
--   admin_feds:    federaciones que administro
--   moderador:     ids de mis equipos que son moderadores de su liga
-- Es SECURITY INVOKER: se aplican las mismas reglas RLS que a las consultas
-- sueltas. La app vuelve a las consultas sueltas si la función no existe.
--
-- Ejecutar en: Supabase Dashboard → SQL Editor
-- ═══════════════════════════════════════════════════════════════

create or replace function datos_inicio()
returns jsonb
language sql stable
set search_path = public
as $$
  select jsonb_build_object(
    'participantes', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', p.id, 'nombre', p.nombre, 'federacion_id', p.federacion_id,
               'presupuesto', p.presupuesto, 'division_id', p.division_id,
               'federacion', (select to_jsonb(f) from federaciones f where f.id = p.federacion_id))
             order by p.created_at)
        from participantes p where p.user_id = auth.uid()), '[]'::jsonb),
    'admin_feds', coalesce((
      select jsonb_agg(to_jsonb(f)) from federaciones f where f.admin_user_id = auth.uid()), '[]'::jsonb),
    'moderador', coalesce((
      select jsonb_agg(m.participante_id)
        from moderadores m join participantes p on p.id = m.participante_id
       where p.user_id = auth.uid()), '[]'::jsonb)
  );
$$;

revoke execute on function datos_inicio() from public, anon;
grant  execute on function datos_inicio() to authenticated;
