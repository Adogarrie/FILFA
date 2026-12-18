# Consultas SQL de Supabase

Migraciones manuales: cada archivo se pega y ejecuta en **Supabase Dashboard → SQL Editor**.
Los nombres de archivo no han cambiado (la app los cita en sus mensajes de error), solo se han
agrupado por tema. La cabecera de cada archivo indica si depende de otro o si debe ejecutarse
antes o después de subir `index.html`.

| Carpeta | Contenido |
|---|---|
| `base/` | Esquema inicial (`supabase_schema.sql`, ejecutar primero), seguridad y RLS (`supabase_seguridad.sql`), usuarios, catálogo de jugadores de la plataforma, reinicio de temporada, limpieza de imágenes de Storage. |
| `federacion/` | Federaciones (ligas): datos, logo, bloques de información, admin y moderadores, divisiones, máximo de jugadores, colores de clasificación, escudos de equipos, draft. |
| `jugadores/` | Datos de jugadores: vínculo con LaLiga Fantasy, nacimiento, nacionalidad, posición por federación y doble posición, lesiones, estadísticas y ranking. |
| `mercado/` | Pujas y su cierre automático, ofertas, fichajes y traspasos pendientes, fichajes del admin, ventas y bajas, porcentajes de venta, permisos de mercado, cesiones. |
| `alineaciones/` | Alineaciones y su validación/bloqueo, orden de suplentes, capitanes y comodines, aplazados, sustituciones automáticas, cierre (archivo) de jornada. |
| `puntos_clasificacion/` | Puntos por jugador y jornada, clasificación de la Liga Fantástica y su predicción. |
| `liga_h2h/` | Liga FILFA (H2H): calendario, desempates, puntos fantasy, jornadas por división, vueltas extra, predicción. |
| `torneos/` | Torneos: eliminatorias, modo por puntos, penaltis, formato suizo, estadísticas, predicción, consolación, torneos agrupados y renombrar torneos. |
| `tablon/` | Tablón de anuncios: mensajes de usuarios y del admin, reacciones y respuestas. |
| `logros/` | Logros de temporada y de torneo. |
| `palmares/` | Palmarés histórico y cierre de temporada. |
| `quiniela/` | Quiniela de la jornada, diagnóstico, clasificación importada. `datos/`: scripts de datos puntuales (no son migraciones), p. ej. la importación de la clasificación de quinielas desde Excel. |

El orden en que se crearon y qué archivo corrige o redefine a cuál está en [`CRONOLOGIA.md`](CRONOLOGIA.md).

Los archivos de funcionalidades descontinuadas siguen en `legacy/sql/`.
