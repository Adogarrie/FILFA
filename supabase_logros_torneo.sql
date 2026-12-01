-- ============================================================
-- FILFA — Logros de torneo: inicio de la temporada
-- ============================================================
-- Los logros de torneo (Campeón, Finalista, Copero, Sangre fría, Remontada,
-- Pasar ronda) son de temporada. Los torneos NO se borran al reiniciar la
-- temporada, así que hace falta saber cuándo empezó la actual: solo cuentan
-- los torneos creados después de `temporada_inicio`.
--
-- La app la rellena al reiniciar la temporada. Mientras esté vacía (ligas que
-- aún no han reiniciado desde este cambio) cuentan todos los torneos.
--
-- Si en tu liga hay torneos de la temporada pasada que no has borrado y ya
-- empezó la nueva, ajusta la fecha a mano al día del reinicio, p. ej.:
--   update federaciones set temporada_inicio = '2026-08-15'
--   where id = '<id de la federación>';
-- ============================================================

alter table federaciones
  add column if not exists temporada_inicio timestamptz;
