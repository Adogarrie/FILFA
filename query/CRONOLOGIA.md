# Cronología de las consultas SQL

Orden en que se añadió cada archivo al repositorio (primer commit que lo contiene, `git log --diff-filter=A`).
Es el orden en que se fueron ejecutando en Supabase. Para montar una base de datos desde cero, ejecútalos de arriba abajo
(los que salen tarde en la lista pueden redefinir funciones o políticas de otros anteriores).

**Modifica a**: archivos anteriores cuyas funciones, políticas RLS o triggers vuelve a crear o borra este archivo
(detectado automáticamente en el SQL). Los `fix_` son correcciones; otros archivos también amplían funciones anteriores.

| # | Fecha | Archivo | Modifica a |
|---|---|---|---|
| 1 | 2026-04-11 | [supabase_permisos_mercado.sql](mercado/supabase_permisos_mercado.sql) |  |
| 2 | 2026-04-11 | [supabase_schema.sql](base/supabase_schema.sql) |  |
| 3 | 2026-04-11 | [supabase_usuarios.sql](base/supabase_usuarios.sql) |  |
| 4 | 2026-04-11 | [supabase_alineaciones.sql](alineaciones/supabase_alineaciones.sql) |  |
| 5 | 2026-04-11 | [supabase_pujas.sql](mercado/supabase_pujas.sql) |  |
| 6 | 2026-06-27 | [supabase_federaciones.sql](federacion/supabase_federaciones.sql) |  |
| 7 | 2026-06-27 | [supabase_seguridad.sql](base/supabase_seguridad.sql) | `supabase_permisos_mercado.sql` (política "actualizar presupuesto anon" en participantes, política "borrar plantillas anon" en plantillas, p…)<br>`supabase_schema.sql` (política "edición propia participante" en participantes, política "gestión propia plantilla" en plantillas)<br>`supabase_alineaciones.sql` (política "escritura libre alineaciones" en alineaciones, política "escritura libre jornadas_cierre" en jorn…)<br>`supabase_pujas.sql` (política "escritura libre pujas" en pujas) |
| 8 | 2026-07-03 | [supabase_admin_liga.sql](federacion/supabase_admin_liga.sql) |  |
| 9 | 2026-07-03 | [supabase_moderadores.sql](federacion/supabase_moderadores.sql) |  |
| 10 | 2026-07-03 | [supabase_puntos_jugador.sql](puntos_clasificacion/supabase_puntos_jugador.sql) |  |
| 11 | 2026-07-06 | [supabase_tablon.sql](tablon/supabase_tablon.sql) |  |
| 12 | 2026-07-06 | [**supabase_fix_pujas_rls.sql**](mercado/supabase_fix_pujas_rls.sql) | `supabase_seguridad.sql` (política "actualizar puja propia o admin" en pujas) |
| 13 | 2026-07-06 | [supabase_orden_suplentes.sql](alineaciones/supabase_orden_suplentes.sql) |  |
| 14 | 2026-07-06 | [**supabase_fix_clasificacion_rls.sql**](puntos_clasificacion/supabase_fix_clasificacion_rls.sql) | `supabase_seguridad.sql` (política "escritura solo admin clasificacion" en clasificacion) |
| 15 | 2026-07-07 | [**supabase_fix_divisiones_rls.sql**](federacion/supabase_fix_divisiones_rls.sql) | `supabase_admin_liga.sql` (política "admin federacion gestiona divisiones" en divisiones, política "autenticado gestiona divisiones" e…) |
| 16 | 2026-07-07 | [**supabase_fix_puntos_federacion.sql**](puntos_clasificacion/supabase_fix_puntos_federacion.sql) | `supabase_puntos_jugador.sql` (política "admin escribe puntos_jugador" en puntos_jugador) |
| 17 | 2026-07-07 | [supabase_fichajes_pendientes.sql](mercado/supabase_fichajes_pendientes.sql) |  |
| 18 | 2026-07-07 | [**supabase_fix_moderadores_rls.sql**](federacion/supabase_fix_moderadores_rls.sql) | `supabase_fichajes_pendientes.sql` (activar_fichaje_pendiente, anular_fichaje_pendiente, resolver_puja)<br>`supabase_puntos_jugador.sql` (política "admin escribe puntos_jugador" en puntos_jugador) |
| 19 | 2026-07-07 | [**supabase_fix_pujas_admin.sql**](mercado/supabase_fix_pujas_admin.sql) | `supabase_seguridad.sql` (política "actualizar puja propia o admin" en pujas, política "borrar puja propia o admin" en pujas, polític…)<br>`supabase_pujas.sql` (política "escritura libre pujas" en pujas) |
| 20 | 2026-07-07 | [supabase_cierre_automatico.sql](mercado/supabase_cierre_automatico.sql) |  |
| 21 | 2026-07-08 | [**supabase_fix_rls_seguridad.sql**](base/supabase_fix_rls_seguridad.sql) | Corrige RLS de tablas de supabase_schema.sql y supabase_admin_liga.sql y elimina la tabla de supabase_usuarios.sql (según su cabecera) |
| 22 | 2026-07-13 | [supabase_logo_federacion.sql](federacion/supabase_logo_federacion.sql) |  |
| 23 | 2026-07-14 | [supabase_ofertas.sql](mercado/supabase_ofertas.sql) |  |
| 24 | 2026-07-14 | [supabase_aceptar_oferta.sql](mercado/supabase_aceptar_oferta.sql) |  |
| 25 | 2026-07-14 | [supabase_traspaso_pendiente.sql](mercado/supabase_traspaso_pendiente.sql) |  |
| 26 | 2026-07-14 | [supabase_escudos_equipos.sql](federacion/supabase_escudos_equipos.sql) |  |
| 27 | 2026-07-17 | [supabase_pct_venta_mercado.sql](mercado/supabase_pct_venta_mercado.sql) |  |
| 28 | 2026-07-17 | [supabase_h2h.sql](liga_h2h/supabase_h2h.sql) |  |
| 29 | 2026-07-17 | [supabase_h2h_desempate.sql](liga_h2h/supabase_h2h_desempate.sql) |  |
| 30 | 2026-07-17 | [supabase_lesiones.sql](jugadores/supabase_lesiones.sql) | `supabase_fichajes_pendientes.sql` (activar_fichaje_pendiente) |
| 31 | 2026-07-17 | [supabase_cesiones.sql](mercado/supabase_cesiones.sql) |  |
| 32 | 2026-07-17 | [supabase_sustituciones_auto.sql](alineaciones/supabase_sustituciones_auto.sql) |  |
| 33 | 2026-07-18 | [supabase_h2h_fantasy.sql](liga_h2h/supabase_h2h_fantasy.sql) |  |
| 34 | 2026-07-18 | [supabase_h2h_vueltas_extra.sql](liga_h2h/supabase_h2h_vueltas_extra.sql) |  |
| 35 | 2026-07-21 | [supabase_federation_info.sql](federacion/supabase_federation_info.sql) |  |
| 36 | 2026-07-21 | [supabase_h2h_fantasy_pts.sql](liga_h2h/supabase_h2h_fantasy_pts.sql) |  |
| 37 | 2026-07-21 | [supabase_reiniciar_temporada.sql](base/supabase_reiniciar_temporada.sql) |  |
| 38 | 2026-07-21 | [supabase_anuncios_usuarios.sql](tablon/supabase_anuncios_usuarios.sql) | `supabase_tablon.sql` (política "insertar anuncios" en anuncios, política "ver anuncios de la federación" en anuncios) |
| 39 | 2026-07-21 | [supabase_moderadores_tablon_info.sql](federacion/supabase_moderadores_tablon_info.sql) | `supabase_federation_info.sql` (política "admin actualiza info" en federation_info_blocks, política "admin elimina info" en federation_info…)<br>`supabase_anuncios_usuarios.sql` (política "admin actualiza anuncios" en anuncios, política "admin elimina anuncios" en anuncios)<br>`supabase_tablon.sql` (política "insertar anuncios" en anuncios) |
| 40 | 2026-07-22 | [supabase_max_jugadores.sql](federacion/supabase_max_jugadores.sql) | `supabase_fichajes_pendientes.sql` (activar_fichaje_pendiente, resolver_puja)<br>`supabase_traspaso_pendiente.sql` (anular_traspaso_pendiente)<br>`supabase_cierre_automatico.sql` (procesar_cierre_pujas) |
| 41 | 2026-07-22 | [supabase_doble_posicion.sql](jugadores/supabase_doble_posicion.sql) |  |
| 42 | 2026-07-23 | [supabase_aplazados.sql](alineaciones/supabase_aplazados.sql) |  |
| 43 | 2026-07-23 | [**supabase_fix_alineaciones_admin.sql**](alineaciones/supabase_fix_alineaciones_admin.sql) | Corrige las políticas de `alineaciones` de supabase_alineaciones.sql (según su cabecera) |
| 44 | 2026-07-23 | [supabase_cierre_jornada.sql](alineaciones/supabase_cierre_jornada.sql) |  |
| 45 | 2026-07-23 | [supabase_capitanes_comodines.sql](alineaciones/supabase_capitanes_comodines.sql) |  |
| 46 | 2026-07-23 | [supabase_comodines_scope.sql](alineaciones/supabase_comodines_scope.sql) |  |
| 47 | 2026-07-24 | [**supabase_fix_anuncios_cesion.sql**](tablon/supabase_fix_anuncios_cesion.sql) | `supabase_tablon.sql` (política "insertar anuncios" en anuncios) |
| 48 | 2026-07-24 | [supabase_clasif_colores.sql](federacion/supabase_clasif_colores.sql) |  |
| 49 | 2026-07-25 | [supabase_jornada_h2h_actual.sql](liga_h2h/supabase_jornada_h2h_actual.sql) |  |
| 50 | 2026-07-26 | [**supabase_fix_portero_doble.sql**](jugadores/supabase_fix_portero_doble.sql) | `supabase_fichajes_pendientes.sql` (activar_fichaje_pendiente, resolver_puja) |
| 51 | 2026-07-28 | [supabase_vender_jugador.sql](mercado/supabase_vender_jugador.sql) |  |
| 52 | 2026-07-28 | [supabase_anular_fichaje_pendiente.sql](mercado/supabase_anular_fichaje_pendiente.sql) | `supabase_fichajes_pendientes.sql` (anular_fichaje_pendiente) |
| 53 | 2026-07-29 | [supabase_vender_plantilla_completa.sql](mercado/supabase_vender_plantilla_completa.sql) |  |
| 54 | 2026-07-29 | [supabase_fichar_jugador_admin.sql](mercado/supabase_fichar_jugador_admin.sql) |  |
| 55 | 2026-07-30 | [supabase_liberar_jugador_precio_compra.sql](mercado/supabase_liberar_jugador_precio_compra.sql) |  |
| 56 | 2026-07-30 | [supabase_asignar_jugador_a_equipo.sql](mercado/supabase_asignar_jugador_a_equipo.sql) |  |
| 57 | 2026-07-30 | [supabase_mensajes_tablon.sql](tablon/supabase_mensajes_tablon.sql) |  |
| 58 | 2026-07-31 | [supabase_h2h_jornada_division.sql](liga_h2h/supabase_h2h_jornada_division.sql) |  |
| 59 | 2026-08-03 | [supabase_fichar_sustituto_lesion.sql](mercado/supabase_fichar_sustituto_lesion.sql) |  |
| 60 | 2026-08-03 | [supabase_draft.sql](federacion/supabase_draft.sql) |  |
| 61 | 2026-08-09 | [supabase_vueltas_extra_division.sql](liga_h2h/supabase_vueltas_extra_division.sql) |  |
| 62 | 2026-08-20 | [supabase_baja_jugador.sql](mercado/supabase_baja_jugador.sql) |  |
| 63 | 2026-08-20 | [supabase_posicion_federacion.sql](jugadores/supabase_posicion_federacion.sql) |  |
| 64 | 2026-08-22 | [**supabase_fix_clasificacion_moderadores.sql**](puntos_clasificacion/supabase_fix_clasificacion_moderadores.sql) | `supabase_fix_clasificacion_rls.sql` (política "escritura admin federacion clasificacion" en clasificacion) |
| 65 | 2026-08-25 | [supabase_eliminar_imagenes.sql](base/supabase_eliminar_imagenes.sql) |  |
| 66 | 2026-09-03 | [**supabase_fix_pct_venta_liberar_pendiente.sql**](mercado/supabase_fix_pct_venta_liberar_pendiente.sql) | `supabase_fichajes_pendientes.sql` (activar_fichaje_pendiente) |
| 67 | 2026-09-23 | [supabase_logros.sql](logros/supabase_logros.sql) |  |
| 68 | 2026-09-23 | [supabase_tablon_reacciones.sql](tablon/supabase_tablon_reacciones.sql) |  |
| 69 | 2026-09-25 | [supabase_fecha_nacimiento_jugadores.sql](jugadores/supabase_fecha_nacimiento_jugadores.sql) |  |
| 70 | 2026-09-25 | [supabase_nacionalidad_jugadores.sql](jugadores/supabase_nacionalidad_jugadores.sql) |  |
| 71 | 2026-10-06 | [supabase_logros_progreso.sql](logros/supabase_logros_progreso.sql) |  |
| 72 | 2026-10-06 | [supabase_estadisticas_jugadores.sql](jugadores/supabase_estadisticas_jugadores.sql) |  |
| 73 | 2026-10-06 | [supabase_ranking_jugadores.sql](jugadores/supabase_ranking_jugadores.sql) |  |
| 74 | 2026-10-22 | [**supabase_fix_cesiones_admin.sql**](mercado/supabase_fix_cesiones_admin.sql) | `supabase_cesiones.sql` (política "cancelar cesion propia" en cesiones, política "solicitar cesion" en cesiones) |
| 75 | 2026-10-25 | [supabase_prediccion_fantasy.sql](puntos_clasificacion/supabase_prediccion_fantasy.sql) |  |
| 76 | 2026-10-26 | [supabase_prediccion_h2h.sql](liga_h2h/supabase_prediccion_h2h.sql) | `supabase_prediccion_fantasy.sql` (proteger_prediccion_fantasy, trigger proteger_prediccion_fantasy) |
| 77 | 2026-10-29 | [supabase_quiniela.sql](quiniela/supabase_quiniela.sql) |  |
| 78 | 2026-10-29 | [supabase_quiniela_diagnostico.sql](quiniela/supabase_quiniela_diagnostico.sql) |  |
| 79 | 2026-10-30 | [supabase_palmares.sql](palmares/supabase_palmares.sql) |  |
| 80 | 2026-11-01 | [supabase_laliga.sql](jugadores/supabase_laliga.sql) |  |
| 81 | 2026-11-03 | [supabase_torneos_puntos.sql](torneos/supabase_torneos_puntos.sql) |  |
| 82 | 2026-11-07 | [supabase_catalogo_plataforma.sql](base/supabase_catalogo_plataforma.sql) | `supabase_fix_rls_seguridad.sql` (política "lectura jugadores" en jugadores) |
| 83 | 2026-11-08 | [supabase_logros_valor_decimal.sql](logros/supabase_logros_valor_decimal.sql) |  |
| 84 | 2026-11-25 | [supabase_penaltis.sql](torneos/supabase_penaltis.sql) |  |
| 85 | 2026-11-26 | [supabase_penaltis_tanda.sql](torneos/supabase_penaltis_tanda.sql) |  |
| 86 | 2026-11-26 | [supabase_eliminatorias.sql](torneos/supabase_eliminatorias.sql) |  |
| 87 | 2026-11-26 | [supabase_suizo.sql](torneos/supabase_suizo.sql) |  |
| 88 | 2026-12-01 | [supabase_torneo_estadisticas.sql](torneos/supabase_torneo_estadisticas.sql) |  |
| 89 | 2026-12-01 | [supabase_logros_torneo.sql](logros/supabase_logros_torneo.sql) |  |
| 90 | 2026-12-01 | [supabase_prediccion_torneo.sql](torneos/supabase_prediccion_torneo.sql) |  |
| 91 | 2026-12-02 | [supabase_bloqueo_alineaciones.sql](alineaciones/supabase_bloqueo_alineaciones.sql) |  |
| 92 | 2026-12-09 | [supabase_torneo_consolacion.sql](torneos/supabase_torneo_consolacion.sql) |  |
| 93 | 2026-12-09 | [supabase_alineaciones_validacion.sql](alineaciones/supabase_alineaciones_validacion.sql) | `supabase_bloqueo_alineaciones.sql` (alineaciones_bloqueo, capitan_comodin_bloqueo, guardar_alineacion, trigger alineaciones_bloqueo, trigger ca…) |
| 94 | 2026-12-15 | [supabase_quiniela_importacion.sql](quiniela/supabase_quiniela_importacion.sql) |  |
| 95 | 2026-12-16 | [supabase_torneos_agrupados.sql](torneos/supabase_torneos_agrupados.sql) |  |
| 96 | 2026-12-18 | [supabase_renombrar_torneo.sql](torneos/supabase_renombrar_torneo.sql) |  |
| 97 | 2026-12-18 | [supabase_cargar_alineacion.sql](alineaciones/supabase_cargar_alineacion.sql) |  |
| 98 | 2026-12-18 | [supabase_datos_inicio.sql](federacion/supabase_datos_inicio.sql) |  |

Para regenerar esta lista tras añadir archivos: `git log --diff-filter=A --name-only --format="%ad" --date=short --reverse -- "*.sql"`.
