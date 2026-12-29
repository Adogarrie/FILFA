-- Sistema de puntuación de la Liga Fantástica de cada temporada del palmarés.
-- null = la puntuación actual. Las temporadas con otro nombre (p. ej. «Clásica 90s»)
-- tienen sus récords de puntos fantasy aparte: no se comparan con las demás.
alter table palmares_temporadas add column if not exists sistema_fantasy text
  check (sistema_fantasy is null or length(trim(sistema_fantasy)) between 1 and 40);
