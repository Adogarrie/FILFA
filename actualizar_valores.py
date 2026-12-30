"""
Actualiza los valores de mercado (y nombres/clubes) de los jugadores desde Transfermarkt,
A MITAD DE TEMPORADA, sin crear duplicados ni tocar plantillas, puntos o pujas.

A diferencia de actualizar_temporada.py (pensado para empezar temporada):
  · Empareja cada jugador por su URL de Transfermarkt, que no cambia aunque cambie
    el nombre («Dmitrovic» → «Dmitrović») o el club.
  · No desactiva ni borra a nadie: los que ya no salen en Transfermarkt solo se listan.
  · No pone valores a 0: si Transfermarkt no da valor, se conserva el que había.
  · Los porteros que cambian de club NO se cambian solos (en la app un portero es la
    portería de su club): se listan; con --porteros se aplican también.
  · Los fichajes nuevos de LaLiga no se dan de alta: se listan (alta desde la app,
    Admin → Plataforma → sincronizar, o a mano).

Flujo:
    python transfermarkt_scraper.py --prueba     # comprobar el scraping
    python transfermarkt_scraper.py              # guarda jugadores_cache.json
    python actualizar_valores.py --prueba        # informe, sin guardar nada
    python actualizar_valores.py                 # informe + confirmación + guardar

Opciones:
    --prueba      solo muestra el informe
    --porteros    aplica también los cambios de club de los porteros
    --cache RUTA  otro archivo de caché (por defecto jugadores_cache.json)
    --si          no pide confirmación (para usarlo en scripts)
"""

import sys, io, os, json, argparse, unicodedata

if __name__ == "__main__":
    sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8", errors="replace")

from valores_tm import valor_a_euros

CACHE = "jugadores_cache.json"


def norm(s):
    s = unicodedata.normalize("NFD", str(s or "")).encode("ascii", "ignore").decode()
    return " ".join(s.lower().split())


def fmt(v):
    return f"{(v or 0) / 1_000_000:,.1f}M".replace(",", "X").replace(".", ",").replace("X", ".")


def planificar(cache, bd, plantillas, participantes, aplicar_porteros=False):
    """
    cache: [{nombre, equipo, posicion, valor, url, ...}] (jugadores_cache.json)
    bd:    [{id, nombre, equipo, posicion, valor_mercado, url_tm, activo, baja}]
    plantillas: [{participante_id, jugador_id}]; participantes: [{id, nombre}]
    Devuelve el plan: { cambios: [{id, datos, motivo...}], informe... }
    """
    nombre_part = {p["id"]: p["nombre"] for p in participantes}
    duenos = {}
    for r in plantillas:
        duenos.setdefault(r["jugador_id"], []).append(nombre_part.get(r["participante_id"], "?"))

    por_url = {}
    for j in bd:
        if j.get("url_tm"):
            por_url.setdefault(j["url_tm"].strip(), []).append(j)
    por_nombre_eq = {}
    for j in bd:
        por_nombre_eq.setdefault((norm(j["nombre"]), j["equipo"]), []).append(j)
    ocupado = {(j["nombre"], j["equipo"]): j["id"] for j in bd}     # unique (nombre, equipo)

    plan = {"cambios": [], "valores": [], "nombres": [], "clubes": [], "porteros_club": [], "reactivados": [],
            "sin_valor": [], "nuevos": [], "no_estan": [], "duplicados": [], "conflictos": []}
    vistos = set()

    for t in cache:
        url = (t.get("url") or "").strip()
        valor = valor_a_euros(t.get("valor"))
        candidatos = por_url.get(url, []) if url else []
        if not candidatos:
            # Sin URL guardada en la app (altas a mano): mismo nombre (sin tildes) y club.
            candidatos = [j for j in por_nombre_eq.get((norm(t["nombre"]), t["equipo"]), []) if not j.get("url_tm")]
        if not candidatos:
            plan["nuevos"].append(t)
            continue
        if len(candidatos) > 1:
            # Duplicado en la app: se queda el fichado (o el activo); el resto se lista para fusionarlo.
            candidatos.sort(key=lambda j: (j["id"] not in duenos, not j.get("activo")))
            plan["duplicados"].append((t, candidatos))
        j = candidatos[0]
        vistos.update(c["id"] for c in candidatos)

        datos, motivos = {}, []
        if valor is None:
            plan["sin_valor"].append((t, j))
        elif round(float(j.get("valor_mercado") or 0)) != valor:
            datos["valor_mercado"] = valor
            plan["valores"].append((j, valor))
        if url and j.get("url_tm") != url:
            datos["url_tm"] = url
        nombre_nuevo, equipo_nuevo = t["nombre"].strip(), t["equipo"]
        cambia_club = equipo_nuevo != j["equipo"]
        if cambia_club and j["posicion"] == "POR" and not aplicar_porteros:
            plan["porteros_club"].append((j, equipo_nuevo, duenos.get(j["id"], [])))
            equipo_nuevo = j["equipo"]
            cambia_club = False
        destino = (nombre_nuevo, equipo_nuevo)
        if destino != (j["nombre"], j["equipo"]):
            otro = ocupado.get(destino)
            if otro and otro != j["id"]:
                plan["conflictos"].append((j, destino))          # ya hay otra fila con ese nombre y club
            else:
                if nombre_nuevo != j["nombre"]:
                    datos["nombre"] = nombre_nuevo
                    plan["nombres"].append((j, nombre_nuevo))
                if cambia_club:
                    datos["equipo"] = equipo_nuevo
                    plan["clubes"].append((j, equipo_nuevo, duenos.get(j["id"], [])))
                ocupado.pop((j["nombre"], j["equipo"]), None)
                ocupado[destino] = j["id"]
        if not j.get("activo"):
            datos["activo"] = True
            plan["reactivados"].append(j)
        if datos:
            plan["cambios"].append({"id": j["id"], "datos": datos, "nombre": j["nombre"]})

    for j in bd:
        if j["id"] not in vistos and j.get("activo") and not j.get("baja"):
            plan["no_estan"].append((j, duenos.get(j["id"], [])))
    return plan


def imprimir(plan, n_cache):
    def titulo(t, n):
        print(f"\n── {t} ({n}) " + "─" * max(0, 60 - len(t)))
    print(f"Jugadores en Transfermarkt: {n_cache}  ·  cambios a guardar: {len(plan['cambios'])}")

    titulo("Valores que cambian", len(plan["valores"]))
    for j, v in sorted(plan["valores"], key=lambda x: -abs(x[1] - float(x[0].get("valor_mercado") or 0)))[:25]:
        print(f"  {j['nombre']:<28} {j['equipo']:<22} {fmt(j.get('valor_mercado')):>8} → {fmt(v):>8}")
    if len(plan["valores"]) > 25:
        print(f"  … y {len(plan['valores']) - 25} más")

    titulo("Cambios de club (se aplican)", len(plan["clubes"]))
    for j, eq, d in plan["clubes"]:
        print(f"  {j['nombre']:<28} {j['equipo']} → {eq}" + (f"   [fichado por: {', '.join(d)}]" if d else ""))

    titulo("Porteros que cambian de club (NO se aplican: usa --porteros)", len(plan["porteros_club"]))
    for j, eq, d in plan["porteros_club"]:
        print(f"  {j['nombre']:<28} {j['equipo']} → {eq}" + (f"   ⚠️ portería de {', '.join(d)}" if d else ""))

    titulo("Nombres que cambian", len(plan["nombres"]))
    for j, n in plan["nombres"]:
        print(f"  {j['nombre']} → {n}")

    titulo("Reactivados (estaban inactivos y siguen en LaLiga)", len(plan["reactivados"]))
    for j in plan["reactivados"]:
        print(f"  {j['nombre']} ({j['equipo']})")

    titulo("Sin valor en Transfermarkt (se conserva el actual)", len(plan["sin_valor"]))
    for t, j in plan["sin_valor"]:
        print(f"  {t['nombre']:<28} {t['equipo']:<22} {t.get('valor')!r} · en la app: {fmt(j.get('valor_mercado'))}")

    titulo("Duplicados en la app (misma URL): fusionar a mano", len(plan["duplicados"]))
    for t, cs in plan["duplicados"]:
        print(f"  {t['nombre']}: " + " | ".join(f"{c['nombre']} ({c['equipo']}, {'activo' if c.get('activo') else 'inactivo'})" for c in cs)
              + "  → se actualiza el primero")

    titulo("Conflictos de nombre (ya hay otra fila con ese nombre y club): no se renombran", len(plan["conflictos"]))
    for j, (n, eq) in plan["conflictos"]:
        print(f"  {j['nombre']} ({j['equipo']}) → {n} ({eq})")

    titulo("Fichajes nuevos de LaLiga (no están en la app: no se dan de alta)", len(plan["nuevos"]))
    for t in plan["nuevos"]:
        print(f"  {t['nombre']:<28} {t['equipo']:<22} {t.get('posicion','?'):<4} {t.get('valor')}")

    titulo("En la app pero ya no en Transfermarkt (no se tocan)", len(plan["no_estan"]))
    for j, d in plan["no_estan"]:
        print(f"  {j['nombre']:<28} {j['equipo']:<22}" + (f"   [fichado por: {', '.join(d)}]" if d else ""))


def todas_las_filas(consulta, tam=1000):
    filas, i = [], 0
    while True:
        r = consulta().range(i, i + tam - 1).execute()
        filas += r.data or []
        if len(r.data or []) < tam:
            return filas
        i += tam


def main():
    ap = argparse.ArgumentParser(description="Actualiza valores de mercado desde Transfermarkt (mitad de temporada)")
    ap.add_argument("--prueba", action="store_true", help="Solo muestra el informe")
    ap.add_argument("--porteros", action="store_true", help="Aplica también los cambios de club de los porteros")
    ap.add_argument("--cache", default=CACHE)
    ap.add_argument("--si", action="store_true", help="No pide confirmación")
    args = ap.parse_args()

    if not os.path.exists(args.cache):
        raise SystemExit(f"No se encontró {args.cache}. Ejecuta primero transfermarkt_scraper.py")
    with open(args.cache, encoding="utf-8") as f:
        cache = json.load(f)

    sin_valor = [t for t in cache if valor_a_euros(t.get("valor")) is None]
    if len(sin_valor) > 0.2 * max(1, len(cache)):
        raise SystemExit(f"{len(sin_valor)} de {len(cache)} jugadores no tienen un valor reconocible (p. ej. "
                         f"{sin_valor[0].get('valor')!r}). Transfermarkt habrá cambiado el formato: revisa valores_tm.py.")

    from dotenv import load_dotenv
    load_dotenv()
    url, clave = os.getenv("SUPABASE_URL"), os.getenv("SUPABASE_SERVICE_KEY")
    if not url or not clave:
        raise SystemExit("Faltan SUPABASE_URL y SUPABASE_SERVICE_KEY en el .env")
    from supabase import create_client
    sb = create_client(url, clave)

    bd = todas_las_filas(lambda: sb.table("jugadores").select("id, nombre, equipo, posicion, valor_mercado, url_tm, activo, baja").order("id"))
    plantillas = todas_las_filas(lambda: sb.table("plantillas").select("participante_id, jugador_id").order("id"))
    participantes = todas_las_filas(lambda: sb.table("participantes").select("id, nombre").order("id"))

    plan = planificar(cache, bd, plantillas, participantes, aplicar_porteros=args.porteros)
    imprimir(plan, len(cache))

    if args.prueba:
        print("\n[PRUEBA] No se ha guardado nada.")
        return
    if not plan["cambios"]:
        print("\nNo hay nada que cambiar.")
        return
    if not args.si and input(f"\n¿Guardar {len(plan['cambios'])} cambios en Supabase? [s/N]: ").strip().lower() != "s":
        print("Cancelado.")
        return

    errores = 0
    for k, c in enumerate(plan["cambios"], 1):
        try:
            sb.table("jugadores").update(c["datos"]).eq("id", c["id"]).execute()
        except Exception as e:
            errores += 1
            print(f"  ✖ {c['nombre']}: {e}")
        if k % 100 == 0:
            print(f"  {k}/{len(plan['cambios'])}…")
    print(f"\nHecho: {len(plan['cambios']) - errores} jugadores actualizados" + (f", {errores} con error" if errores else "") + ".")
    print("En la app, los cambios se ven al recargar (la caché de jugadores dura hasta 15 minutos).")


if __name__ == "__main__":
    main()
