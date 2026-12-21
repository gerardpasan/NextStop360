#!/usr/bin/env python3
"""Genera bici.json para NextStop360: carriles bici de Palma y estaciones de BiciPalma.

- Carriles bici, ciclocalles y sendas ciclables: OpenStreetMap (Overpass API), © colaboradores
  de OpenStreetMap, licencia ODbL. Se guardan como celdas de una cuadrícula de ~150 m, que es
  lo que usa la app para estimar qué parte del trayecto en bici va por carril bici.
- Estaciones de BiciPalma: CityBikes (api.citybik.es), solo posición y capacidad. Las bicis y
  anclajes libres los consulta la app en directo.

Si una de las dos descargas falla, conserva lo que ya hubiera en bici.json.
Uso: python3 prep_bici.py --out bici.json   (o --osm fichero.json --est fichero.json para probar)
"""
import argparse, json, math, os, sys, time, urllib.parse, urllib.request
from datetime import date

BBOX = (39.48, 2.55, 39.66, 2.86)  # sur, oeste, norte, este: Palma y alrededores
G = 0.0015                          # tamaño de celda en grados (~165 m norte-sur, ~130 m este-oeste)
OVERPASS = ["https://overpass-api.de/api/interpreter", "https://overpass.kumi.systems/api/interpreter"]
CITYBIKES = "https://api.citybik.es/v2/networks/bicipalma"
UA = {"User-Agent": "NextStop360/1.3 (https://nextstop360.appsis360.com)"}

def query():
    s, w, n, e = BBOX
    b = f"({s},{w},{n},{e})"
    lane = "lane|track|opposite_lane|opposite_track|shared_busway|separate"
    parts = [
        f'way["highway"="cycleway"]{b};',
        f'way["cycleway"~"^({lane})$"]{b};',
        f'way["cycleway:left"~"^({lane})$"]{b};',
        f'way["cycleway:right"~"^({lane})$"]{b};',
        f'way["cycleway:both"~"^({lane})$"]{b};',
        f'way["cyclestreet"="yes"]{b};',
        f'way["bicycle_road"="yes"]{b};',
        f'way["highway"~"^(path|footway|pedestrian|track)$"]["bicycle"="designated"]{b};',
    ]
    return "[out:json][timeout:180];(" + "".join(parts) + ");out geom;"

def fetch(url, data=None, tries=3):
    for k in range(tries):
        try:
            req = urllib.request.Request(url, data=data, headers=UA)
            with urllib.request.urlopen(req, timeout=240) as r:
                return json.loads(r.read().decode("utf-8"))
        except Exception as ex:
            print(f"  aviso: {url} falló ({ex})", file=sys.stderr)
            time.sleep(10 * (k + 1))
    return None

def cells_of(ways):
    """Celdas de la cuadrícula que toca cada tramo (muestreo cada ~40 m)."""
    out = set()
    km = 0.0
    for w in ways:
        g = w.get("geometry") or []
        for a, b in zip(g, g[1:]):
            la1, lo1, la2, lo2 = a["lat"], a["lon"], b["lat"], b["lon"]
            dy = (la2 - la1) * 111320
            dx = (lo2 - lo1) * 111320 * math.cos(math.radians(la1))
            d = math.hypot(dx, dy)
            km += d / 1000
            n = max(1, int(d / 40))
            for i in range(n + 1):
                t = i / n
                out.add(f"{round((la1 + (la2 - la1) * t) / G)}|{round((lo1 + (lo2 - lo1) * t) / G)}")
    return sorted(out), km

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="bici.json")
    ap.add_argument("--osm", help="respuesta de Overpass ya descargada (pruebas)")
    ap.add_argument("--est", help="respuesta de CityBikes ya descargada (pruebas)")
    a = ap.parse_args()
    old = {}
    if os.path.exists(a.out):
        try:
            old = json.load(open(a.out, encoding="utf-8"))
        except Exception:
            old = {}

    # Carriles bici
    osm = json.load(open(a.osm, encoding="utf-8")) if a.osm else None
    if osm is None:
        body = urllib.parse.urlencode({"data": query()}).encode()
        for url in OVERPASS:
            osm = fetch(url, body)
            if osm:
                break
    carril = old.get("carril")
    if osm and osm.get("elements"):
        ways = [e for e in osm["elements"] if e.get("type") == "way"]
        cells, km = cells_of(ways)
        if len(cells) > 200:  # protección frente a una respuesta incompleta
            carril = {"g": G, "km": round(km, 1), "tramos": len(ways), "c": cells}
            print(f"Carriles: {len(ways)} tramos, {km:.0f} km, {len(cells)} celdas")
        else:
            print(f"Carriles: respuesta demasiado pequeña ({len(cells)} celdas); se conservan los anteriores")
    else:
        print("Carriles: sin datos nuevos; se conservan los anteriores")

    # Estaciones de BiciPalma
    cb = json.load(open(a.est, encoding="utf-8")) if a.est else fetch(CITYBIKES)
    est = old.get("est")
    if cb and cb.get("network", {}).get("stations"):
        est = []
        for s in cb["network"]["stations"]:
            cap = (s.get("free_bikes") or 0) + (s.get("empty_slots") or 0)
            est.append([str(s.get("id")), (s.get("name") or "").strip(), round(s["latitude"], 6), round(s["longitude"], 6), cap])
        est.sort(key=lambda x: x[1])
        print(f"Estaciones BiciPalma: {len(est)}")
    else:
        print("Estaciones: sin datos nuevos; se conservan las anteriores")

    new = {"carril": carril or {"g": G, "km": 0, "tramos": 0, "c": []}, "est": est or []}
    same = {k: old.get(k) for k in new} == new
    new["updated"] = old.get("updated") if same and old.get("updated") else date.today().isoformat()
    new["fuentes"] = "Carriles bici: © colaboradores de OpenStreetMap (ODbL). Estaciones: BiciPalma vía CityBikes."
    json.dump(new, open(a.out, "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
    print("Sin cambios." if same else f"Guardado {a.out}")

if __name__ == "__main__":
    main()
