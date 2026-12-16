-- Torneo de consolación (sw v57).
-- Marca de competición: en un torneo de consolación (p. ej. para los
-- eliminados de otro) no se dan los logros "Pasar ronda", "Remontada",
-- "Campeón" ni "Finalista". Las victorias y las tandas de penaltis cuentan.
-- Se puede ejecutar antes o después de subir index.html y más de una vez:
-- sin esta columna, la app funciona igual y avisa al marcar la casilla.
alter table public.competiciones add column if not exists consolacion boolean not null default false;
