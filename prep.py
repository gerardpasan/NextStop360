"""Convierte los GTFS de EMT Palma y TIB Mallorca en data.json para NextStop360.

Uso: python3 prep.py --emt CARPETA_EMT --tib CARPETA_TIB --out data.json
Cada carpeta es un GTFS descomprimido (stops.txt, routes.txt, trips.txt, stop_times.txt).

Además de paradas y recorridos, guarda las salidas de cada línea para mostrar «próximos pasos según horario»:
- en cada sentido, "x" = [[servicio, primera salida, diferencias…], …] en minutos desde medianoche,
  medidos en la primera parada del recorrido (las horas de cada parada salen de sumar "t");
- "cal" = días en que circula cada servicio durante los próximos DIAS días (calendar, calendar_dates y frequencies).
"""
import argparse, csv, datetime, json, os, re

DIAS = 60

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


def calendar(folder, base, svc_index, svc_bits):
    """Rellena svc_bits con una cadena de DIAS caracteres ('1' = circula) por servicio."""
    days = [base + datetime.timedelta(days=i) for i in range(DIAS)]
    on = {}
    for c in rows(folder, "calendar.txt"):
        try:
            a = datetime.datetime.strptime(c["start_date"].strip(), "%Y%m%d").date()
            b = datetime.datetime.strptime(c["end_date"].strip(), "%Y%m%d").date()
        except (KeyError, ValueError):
            continue
        wd = [c.get(k, "0").strip() == "1" for k in ("monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday")]
        on[c["service_id"]] = {d for d in days if a <= d <= b and wd[d.weekday()]}
    for c in rows(folder, "calendar_dates.txt"):
        try:
            d = datetime.datetime.strptime(c["date"].strip(), "%Y%m%d").date()
        except (KeyError, ValueError):
            continue
        sset = on.setdefault(c["service_id"], set())
        if c.get("exception_type", "").strip() == "1" and d in days:
            sset.add(d)
        elif c.get("exception_type", "").strip() == "2":
            sset.discard(d)
    def idx(sid):
        if sid not in svc_index:
            svc_index[sid] = len(svc_bits)
            act = on.get(sid, set())
            svc_bits.append("".join("1" if d in act else "0" for d in days))
        return svc_index[sid]
    return idx


def load(folder, prefix, agency, base=None, svc_index=None, svc_bits=None):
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

    trips = rows(folder, "trips.txt")
    freqs = {}
    for f in rows(folder, "frequencies.txt"):
        a, b = mins(f.get("start_time")), mins(f.get("end_time"))
        try:
            h = int(f["headway_secs"]) / 60
        except (KeyError, ValueError):
            continue
        if a is not None and b is not None and h > 0:
            freqs.setdefault(f["trip_id"], []).append((a, b, h))
    svc = calendar(folder, base, svc_index, svc_bits) if base else None

    best = {}
    for t in trips:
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
            if svc:
                # sin horas en todas las paradas (EMT: solo la primera y frecuencias), se cuenta desde la primera parada
                x = departures(r["route_id"], d, seq, out.get("t"), trips, times, freqs, svc)
                if x:
                    out["x"] = x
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


def departures(route_id, d, seq, t, trips, times, freqs, svc):
    """Salidas de todos los viajes de la línea y sentido, pasadas a la primera parada del recorrido tipo."""
    pos = {}
    for i, x in enumerate(seq):
        pos.setdefault(x[1], i)
    by = {}
    for tr in trips:
        if tr["route_id"] != route_id or (tr.get("direction_id") or "0") != d:
            continue
        st = sorted(times.get(tr["trip_id"], []))
        if t:
            ref = next(((x[2], pos[x[1]]) for x in st if x[1] in pos and x[2] is not None), None)
        else:
            ref = (st[0][2], 0) if st and st[0][1] == seq[0][1] else None
        if ref is None or not st or st[0][2] is None:
            continue
        shift = ref[0] - (t[ref[1]] if t else 0)  # hora a la que este viaje "pasaría" por la primera parada del recorrido tipo
        k = svc(tr["service_id"])
        if tr["trip_id"] in freqs:
            first = st[0][2]
            for a, b, h in freqs[tr["trip_id"]]:
                m = a
                while m < b - 1e-6:
                    by.setdefault(k, set()).add(round(m + shift - first))
                    m += h
        else:
            by.setdefault(k, set()).add(round(shift))
    out = []
    for k in sorted(by):
        ms = sorted(by[k])
        out.append([k, ms[0]] + [b - a for a, b in zip(ms, ms[1:])])
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--emt", required=True)
    ap.add_argument("--tib", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    base = datetime.date.today()
    svc_index, svc_bits = {}, []
    s1, r1 = load(a.emt, "e", "EMT", base, {}, svc_bits)
    s2, r2 = load(a.tib, "t", "TIB", base, {}, svc_bits)
    data = {"updated": base.isoformat(), "stops": s1 + s2, "routes": r1 + r2,
            "cal": {"base": base.isoformat(), "s": svc_bits}}
    # Si los datos no han cambiado, se mantiene la fecha anterior (así no se crea un commit vacío)
    if os.path.exists(a.out):
        try:
            with open(a.out, encoding="utf-8") as f:
                old = json.load(f)
            if old.get("stops") == data["stops"] and old.get("routes") == data["routes"] and old.get("cal") == data["cal"]:
                print("Sin cambios en los datos")
                return
        except (OSError, ValueError):
            pass
    with open(a.out, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
    print(f"{len(data['stops'])} paradas, {len(data['routes'])} líneas -> {a.out}")


if __name__ == "__main__":
    main()
