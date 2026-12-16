-- ═══════════════════════════════════════════════════════════════
-- FILFA — Quiniela: clasificación importada, columnas de torneo y
-- columnas visibles
-- Ejecutar en: Supabase Dashboard → SQL Editor (después de
-- supabase_quiniela.sql). Se puede ejecutar varias veces.
--
-- 1. quiniela_resultados: una fila puede resumir varias jornadas (la
--    clasificación importada de un Excel, en la "quiniela" de la
--    jornada 0). En las filas normales estas columnas quedan a null y
--    la app usa 1 jornada, `ganador` y `aciertos`.
-- 2. competiciones.quiniela_columna: columna de la clasificación de
--    quinielas en la que suman los aciertos de ese torneo (p. ej. 'TN').
--    Varios torneos pueden compartir columna. Null = su propio nombre.
-- 3. federaciones.quiniela_columnas_ocultas: columnas de la
--    clasificación de quinielas que el admin ha ocultado.
-- ═══════════════════════════════════════════════════════════════

alter table quiniela_resultados
  add column if not exists jornadas     int check (jornadas >= 0),
  add column if not exists ganadas      int check (ganadas >= 0),
  add column if not exists max_aciertos int check (max_aciertos >= 0);

alter table competiciones
  add column if not exists quiniela_columna text
    check (quiniela_columna is null or length(trim(quiniela_columna)) between 1 and 30);

alter table federaciones
  add column if not exists quiniela_columnas_ocultas text[] not null default '{}';
