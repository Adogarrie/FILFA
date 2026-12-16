-- ============================================================
-- FILFA — Predicción de torneos
-- ============================================================
-- La predicción de cada torneo (probabilidad de ganarlo, de pasar cada cruce
-- y de superar cada ronda) la calcula el admin en la pestaña 🔮 Predicción
-- del torneo y se guarda aquí, para que el resto solo la lea (un único
-- campo, sin recalcular en cada visita).
-- ============================================================

alter table competiciones
  add column if not exists prediccion jsonb;
