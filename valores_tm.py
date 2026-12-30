"""
Lectura de los valores de mercado de Transfermarkt.

Transfermarkt cambia de vez en cuando cómo escribe los valores:
  '45,00 mill. €', '45,00M€', '500 mil €', '500k €', '45.000.000 EUR'…
valor_a_euros() los convierte todos a euros (int), o None si no hay valor
('-', 'N/D', vacío…). Así un cambio de formato no deja los valores a 0.
"""

import re


def valor_a_euros(texto):
    if texto is None:
        return None
    if isinstance(texto, (int, float)):
        return int(texto) if texto > 0 else None
    t = str(texto).replace("\xa0", "").replace(" ", "").strip().lower()
    if not t or t in ("-", "n/d", "?", "0"):
        return None
    m = re.match(r"^([\d.,]+)", t)
    if not m:
        return None
    num_txt, resto = m.group(1), t[m.end():]
    resto = resto.replace("€", "").replace("eur", "").strip(".")

    def a_float(s):
        # '45,00' / '45.5' / '1.250' (miles) / '45.000.000'
        if "," in s and "." in s:
            s = s.replace(".", "").replace(",", ".")
        elif "," in s:
            s = s.replace(",", ".")
        elif s.count(".") > 1 or re.match(r"^\d{1,3}\.\d{3}$", s):
            s = s.replace(".", "")
        return float(s)

    try:
        num = a_float(num_txt)
    except ValueError:
        return None
    if resto.startswith(("mill", "mio")) or (resto.startswith("m") and not resto.startswith("mil")):
        mult = 1_000_000
    elif resto.startswith(("mil", "k", "th")):
        mult = 1_000
    elif resto.startswith(("bn", "mrd")):
        mult = 1_000_000_000
    else:
        mult = 1                        # '45.000.000 EUR' (ya normalizado)
    v = int(round(num * mult))
    return v if v > 0 else None


def euros_a_texto(v):
    """45000000 → '45.000.000 EUR' (formato del caché)."""
    return f"{v:,} EUR".replace(",", ".") if v else "N/D"


if __name__ == "__main__":
    pruebas = {"45,00M€": 45_000_000, "45,00 mill. €": 45_000_000, "1,50M€": 1_500_000, "600.000 EUR": 600_000,
               "500 mil €": 500_000, "500k €": 500_000, "45.000.000 EUR": 45_000_000, "-": None, "N/D": None,
               "150,00M€": 150_000_000, "1,2bn €": 1_200_000_000, "300Th.€": 300_000}
    for txt, esperado in pruebas.items():
        r = valor_a_euros(txt)
        print(("OK " if r == esperado else "MAL"), repr(txt), "→", r)
