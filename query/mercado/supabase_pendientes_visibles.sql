-- ═══════════════════════════════════════════════════════════════
-- FILFA — Fichajes pendientes visibles para toda la liga
-- Ejecutar en: Supabase Dashboard → SQL Editor
--
-- Problema: la política de supabase_fichajes_pendientes.sql solo deja ver
-- los fichajes pendientes (puja ganada con la plantilla llena, a la espera
-- de hacer hueco) a su propio equipo y al admin de la liga. El mercado de
-- los demás no los veía y mostraba a esos jugadores como libres.
--
-- Solución: cualquier miembro de la liga puede LEER los fichajes pendientes
-- de los equipos de su liga (como ya pasa con las plantillas). No cambia
-- quién puede crearlos o borrarlos.
-- ═══════════════════════════════════════════════════════════════

drop policy if exists "Miembros ven fichajes pendientes de su liga" on fichajes_pendientes;
create policy "Miembros ven fichajes pendientes de su liga"
  on fichajes_pendientes for select
  to authenticated
  using (
    exists (
      select 1
        from participantes pa
        join participantes yo on yo.federacion_id = pa.federacion_id
       where pa.id = fichajes_pendientes.participante_id
         and yo.user_id = auth.uid()
    )
  );
