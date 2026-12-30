"""
Actualiza los jugadores a una nueva temporada de LaLiga.

  1. Marca como inactivos (activo=false) todos los jugadores actuales.
  2. Carga los jugadores del jugadores_cache.json como activos.
  3. Elimina los jugadores que siguen inactivos (ya no están en la liga).
     AVISO: si hay jugadores referenciados en plantillas o alineaciones la
     BD rechazará el borrado. Ejecuta el reinicio de temporada primero.

Flujo completo:
    # Paso 1: actualizar la caché con los jugadores de la nueva temporada
    python transfermarkt_scraper.py --prueba   # para verificar
    python transfermarkt_scraper.py            # guarda jugadores_cache.json

    # Paso 2: cargar en Supabase
    python actualizar_temporada.py
    python actualizar_temporada.py --prueba    # simula sin guardar

Uso:
    python actualizar_temporada.py
    python actualizar_temporada.py --prueba
"""

import sys, io, os, json, argparse
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8", errors="replace")

from dotenv import load_dotenv
from valores_tm import valor_a_euros
load_dotenv()

SUPABASE_URL = os.getenv("SUPABASE_URL")
SUPABASE_KEY = os.getenv("SUPABASE_SERVICE_KEY")

CACHE = "jugadores_cache.json"

POSICIONES_VALIDAS = {"POR", "DEF", "MED", "DEL"}

POSICIONES_MAP = {
    "Portero":                  "POR",
    "Portero suplente":         "POR",
    "Defensa central":          "DEF",
    "Lateral derecho":          "DEF",
    "Lateral izquierdo":        "DEF",
    "Defensa":                  "DEF",
    "Centrocampista":           "MED",
    "Centrocampista defensivo": "MED",
    "Centrocampista ofensivo":  "MED",
    "Pivote":                   "MED",
    "Mediapunta":               "MED",
    "Extremo derecho":          "DEL",
    "Extremo izquierdo":        "DEL",
    "Delantero centro":         "DEL",
    "Delantero":                "DEL",
    "Segunda punta":            "DEL",
}

def mapear_posicion(pos_raw):
    """Acepta códigos ya mapeados (POR/DEF/MED/DEL) o nombres en español."""
    if pos_raw in POSICIONES_VALIDAS:
        return pos_raw
    return POSICIONES_MAP.get(pos_raw)


def get_supabase():
    from supabase import create_client
    return create_client(SUPABASE_URL, SUPABASE_KEY)


def main():
    parser = argparse.ArgumentParser(description="Actualiza jugadores a nueva temporada")
    parser.add_argument("--prueba", action="store_true", help="Simula sin guardar")
    args = parser.parse_args()

    if not os.path.exists(CACHE):
        raise SystemExit(f"No se encontró {CACHE}. Ejecuta primero transfermarkt_scraper.py")

    with open(CACHE, encoding="utf-8") as f:
        cache = json.load(f)

    print(f"Jugadores en caché: {len(cache)}\n")

    # Preparar registros
    registros = []
    sin_pos    = []
    sin_valor  = []
    for j in cache:
        pos_raw = j.get("posicion", "")
        pos = mapear_posicion(pos_raw)
        if not pos:
            sin_pos.append(f"  {j.get('nombre','?')} ({pos_raw})")
            continue
        # Sin valor reconocible ('N/D', formato nuevo de Transfermarkt…): no se toca el que tenga
        # en la BD (antes se guardaba 0).
        valor = valor_a_euros(j.get("valor"))
        if valor is None:
            sin_valor.append(f"  {j.get('nombre','?')} ({j.get('valor')!r})")
        nacionalidad = j.get("nacionalidad")
        if nacionalidad in (None, "", "N/D"):
            nacionalidad = None
        fecha_nacimiento = j.get("fecha_nacimiento")
        if fecha_nacimiento in (None, "", "N/D"):
            fecha_nacimiento = None
        registros.append({
            "nombre":           j["nombre"],
            "equipo":           j["equipo"],
            "posicion":         pos,
            **({"valor_mercado": float(valor)} if valor is not None else {}),
            "url_tm":           j.get("url"),
            "nacionalidad":     nacionalidad,
            "fecha_nacimiento": fecha_nacimiento,
            "activo":           True,
        })

    if sin_pos:
        print(f"Jugadores con posición no reconocida ({len(sin_pos)}) — se omiten:")
        for s in sin_pos[:10]:
            print(s)
        if len(sin_pos) > 10:
            print(f"  … y {len(sin_pos)-10} más")
        print()

    if sin_valor:
        print(f"Jugadores sin valor reconocible ({len(sin_valor)}) — se conserva el que tengan en la BD:")
        for s in sin_valor[:10]:
            print(s)
        if len(sin_valor) > 10:
            print(f"  … y {len(sin_valor)-10} más")
        print()
        # Si fallan muchos, casi seguro que Transfermarkt ha cambiado el formato: mejor no seguir.
        if len(sin_valor) > 0.2 * max(1, len(registros)):
            raise SystemExit("Más del 20 % de los jugadores no tienen un valor reconocible: revisa el formato de "
                             "'valor' en jugadores_cache.json y valores_tm.py antes de cargar nada.")

    print(f"Jugadores válidos a cargar: {len(registros)}")

    if args.prueba:
        print("\nMuestra (primeros 5):")
        for r in registros[:5]:
            print(f"  {r['nombre']:<30} {r['equipo']:<25} {r['posicion']}  {(r['nacionalidad'] or 'N/D'):<15} {(r['fecha_nacimiento'] or 'N/D'):<12} {r.get('valor_mercado', 0):,.0f}€")
        print("\n[PRUEBA] No se ha guardado nada.")
        return

    sb = get_supabase()

    # 1. Desactivar todos los jugadores existentes
    print("\nPaso 1: Desactivando jugadores de la temporada anterior…")
    sb.table("jugadores").update({"activo": False}).gt("valor_mercado", -1).execute()
    print("  Hecho.")

    # 2. Cargar nuevos jugadores (upsert por nombre+equipo → activo=True)
    print(f"Paso 2: Cargando {len(registros)} jugadores nuevos…")
    batch = 200
    cargados = 0
    # Los que no traen valor van aparte: en una misma petición todos deben tener las mismas columnas.
    con_valor = [r for r in registros if "valor_mercado" in r]
    sin_val   = [r for r in registros if "valor_mercado" not in r]
    for grupo in (con_valor, sin_val):
        for i in range(0, len(grupo), batch):
            sb.table("jugadores").upsert(
                grupo[i:i+batch],
                on_conflict="nombre,equipo"
            ).execute()
            cargados += len(grupo[i:i+batch])
            print(f"  {cargados}/{len(registros)}…")

    # 3. Borrar jugadores que ya no están en la liga
    print("\nPaso 3: Eliminando jugadores que ya no están en la liga…")
    try:
        resp = sb.table("jugadores").delete().eq("activo", False).execute()
        borrados = len(resp.data) if resp.data else "?"
        print(f"  {borrados} jugadores eliminados.")
    except Exception as e:
        print(f"  AVISO: no se pudieron borrar ({e}).")
        print(f"  Puede haber jugadores referenciados en plantillas o alineaciones.")
        print(f"  Ejecuta el reinicio de temporada primero y vuelve a intentarlo.")

    print(f"\nTemporada actualizada correctamente.")
    print(f"  Jugadores cargados : {len(registros)}")
    print(f"  Jugadores sin pos  : {len(sin_pos)}")


if __name__ == "__main__":
    main()
