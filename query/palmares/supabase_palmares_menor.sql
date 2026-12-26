-- ═══════════════════════════════════════════════════════════════
-- Palmarés: marcar a mano si una competición es "menor"
-- Requiere supabase_palmares.sql. Se puede ejecutar varias veces.
--
-- menor = null  → automático (consolación o división inferior = menor)
-- menor = true  → menor: su campeón sale en la vitrina como logro, no como título
-- menor = false → cuenta como título aunque sea consolación o división inferior
--
-- Lo edita el admin desde Admin → Competiciones → Palmarés (✏️ Editar).
-- Las políticas de palmares_competiciones ya permiten al admin modificarla.
-- ═══════════════════════════════════════════════════════════════

alter table palmares_competiciones
  add column if not exists menor boolean;
