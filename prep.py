"""Convierte los GTFS de EMT Palma y TIB Mallorca en data.json para NextStop360.

Uso: python3 scripts/prep.py --emt CARPETA_EMT --tib CARPETA_TIB --out data.json
Cada carpeta es un GTFS descomprimido (stops.txt, routes.txt, trips.txt, stop_times.txt).
"""
import argparse, csv, datetime, json, os, re

MODES = {"1": "metro", "2": "tren", "3": "bus", "715": "bus"}


def rows(folder, name):
    path = os.path.join(folder, name)
    if not os.path.exists(path):
        return []
    with open(path, encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def mins(t):
    t = (t or "").strip()
    if not re.fullmatch(r"\d{1,2}:\d{2}:\d{2}", t):
        return None
    h, m, s = map(int, t.split(":"))
    return h * 60 + m + s / 60


def load(folder, prefix, agency):
    stops = {}
    for s in rows(folder, "stops.txt"):
        if (s.get("location_type") or "").strip() not in ("", "0"):
            continue
        try:
            lat, lon = float(s["stop_lat"]), float(s["stop_lon"])
        except (ValueError, KeyError):
            continue
        name = re.sub(r"^\d+-", "", s["stop_name"]).strip()
        name = re.sub(r"\s*\(\d+\)$", "", name)
        stops[s["stop_id"]] = [prefix + s["stop_id"], name, round(lat, 6), round(lon, 6), s.get("stop_code", "")]

    times = {}
    for r in rows(folder, "stop_times.txt"):
        times.setdefault(r["trip_id"], []).append((int(r["stop_sequence"]), r["stop_id"], mins(r.get("arrival_time"))))

    best = {}
    for t in rows(folder, "trips.txt"):
        seq = sorted(times.get(t["trip_id"], []))
        key = (t["route_id"], t.get("direction_id") or "0")
        old = best.get(key)
        if old is None or len(seq) > len(old[1]):
            best[key] = (t.get("trip_headsign") or "", seq)

    routes = []
    for r in rows(folder, "routes.txt"):
        dirs = []
        for d in ("0", "1"):
            if (r["route_id"], d) not in best:
                continue
            head, seq = best[(r["route_id"], d)]
            seq = [x for x in seq if x[1] in stops]
            if len(seq) < 2:
                continue
            out = {"h": head or stops[seq[-1][1]][1], "s": [stops[x[1]][0] for x in seq]}
            if all(x[2] is not None for x in seq):
                out["t"] = [round(x[2] - seq[0][2], 1) for x in seq]
            dirs.append(out)
        if not dirs:
            continue
        color = (r.get("route_color") or "").strip() or "555555"
        text = (r.get("route_text_color") or "").strip() or "ffffff"
        mode = MODES.get(r.get("route_type", "3").strip(), "bus")
        routes.append({"n": r["route_short_name"], "l": r["route_long_name"], "c": "#" + color, "tc": "#" + text,
                       "m": mode, "a": agency if mode == "bus" else mode.capitalize(), "d": dirs})
    used = {s for r in routes for d in r["d"] for s in d["s"]}
    return [v for v in stops.values() if v[0] in used], routes


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--emt", required=True)
    ap.add_argument("--tib", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    s1, r1 = load(a.emt, "e", "EMT")
    s2, r2 = load(a.tib, "t", "TIB")
    data = {"updated": datetime.date.today().isoformat(), "stops": s1 + s2, "routes": r1 + r2}
    # Si los datos no han cambiado, se mantiene la fecha anterior (así no se crea un commit vacío)
    if os.path.exists(a.out):
        try:
            with open(a.out, encoding="utf-8") as f:
                old = json.load(f)
            if old.get("stops") == data["stops"] and old.get("routes") == data["routes"]:
                print("Sin cambios en los datos")
                return
        except (OSError, ValueError):
            pass
    with open(a.out, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
    print(f"{len(data['stops'])} paradas, {len(data['routes'])} líneas -> {a.out}")


if __name__ == "__main__":
    main()
