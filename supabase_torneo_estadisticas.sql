-- ============================================================
-- FILFA — Estadísticas de torneo: puntos fantasy por partido
-- ============================================================
-- Los partidos de torneo solo guardaban el marcador (goles). Para las
-- estadísticas de puntos (mejor/peor puntuación, media por equipo) se
-- guardan también los puntos fantasy de cada equipo en esa jornada, con los
-- comodines según su ámbito en el torneo y SIN la ventaja local (igual que
-- h2h_partidos.fantasy_local/visitante).
--
-- Se rellenan al calcular un partido (▶/↻, "Calcular ronda"), sin peticiones
-- extra. Los partidos ya jugados se rellenan al recalcularlos.
--
-- Ejecutar en el SQL Editor de Supabase antes de subir index.html (si no, la
-- app guarda el resultado igualmente, pero sin los puntos).
-- ============================================================

alter table partidos_competicion
  add column if not exists fantasy_local     numeric,
  add column if not exists fantasy_visitante numeric;
