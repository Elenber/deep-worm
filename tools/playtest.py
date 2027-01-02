"""Разбор записей плейтеста «Прожорливого».

py tools/playtest.py              все заходы живого игрока
py tools/playtest.py --last 3     три последних
py tools/playtest.py --bots       и заходы бота
py tools/playtest.py --dir ПАПКА  записи из другого места
"""
import argparse, collections, json, os, pathlib, sys

sys.stdout.reconfigure(encoding="utf-8")
KIND = ["домики", "средние", "высокие", "высотки", "генераторы", "дворец"]
SLOW = 30      # секунд
GAIN = 0.01    # меньше этой доли города за SLOW секунд — провал темпа
HOW = {"win": "победа", "death": "смерть", "stop": "вышел из захода", "closed": "закрыл игру"}


def clock(s):
    return f"{int(s) // 60}:{int(s) % 60:02d}"


def load(p):
    rows = []
    for line in p.read_text(encoding="utf-8").splitlines():
        try:
            rows.append(json.loads(line))
        except ValueError:
            pass  # последняя строка оборвалась вместе с игрой
    return rows


def lulls(ticks):
    """Отрезки, где город почти не убывает: [(начало, конец, доля времени в твёрдых стенах, что стоит)]."""
    bad = []
    for i, a in enumerate(ticks):
        b = next((q for q in ticks[i:] if q["t"] - a["t"] >= SLOW), None)
        if b is None or a["boss"] or b["boss"] or b["share"] >= b["goal"]:
            continue
        if b.get("need"):   # с 8-й сборки город не кончается: темп — это рост
            slow = sum(q["food"] for q in ticks if a["t"] < q["t"] <= b["t"]) < 0.2 * b["need"]
        else:
            slow = b["share"] - a["share"] < GAIN
        if slow:
            if bad and a["t"] <= bad[-1][1]:
                bad[-1][1] = b["t"]
            else:
                bad.append([a["t"], b["t"]])
    out = []
    for a, b in bad:
        part = [q for q in ticks if a < q["t"] <= b]
        out.append((a, b, sum(q["grind"] for q in part) / (b - a), part[-1]["left"]))
    return out


def report(rows):
    head = rows[0]
    end = next((r for r in rows if r["e"] == "end"), {"how": "closed", "t": rows[-1]["t"], "by": ""})
    who = "БОТ" if head["bot"] else "игрок"
    print(f"\n=== {head['date']}  сборка {head['build']}, {who}, заход {head['run']}: {HOW[end['how']]} на {clock(end['t'])}" + (f", добили {end['by']}" if end["by"] else ""))
    names, by_town = {}, collections.OrderedDict()
    for r in rows:
        if r["e"] == "town":
            names[r["town"]] = r["n"]
        elif r["e"] == "tick":
            by_town.setdefault(r["town"], []).append(r)
    for town, ticks in by_town.items():
        last = ticks[-1]
        hurt = collections.Counter()
        for q in ticks:
            hurt.update(q["hurt"])
        goal = f" из {last['goal']:.0%}" if last["goal"] <= 1 else ""
        print(f"  {names.get(town, town)}: {clock(last['tt'])}, съедено {last['share']:.0%}{goal}, уровень {ticks[0]['lvl']}→{last['lvl']}, злость до {last['anger']:.1f}, "
              f"здоровье не ниже {min(q['hp'] / q['max'] for q in ticks):.0%}, в воздухе {sum(q['air'] for q in ticks) / max(1, last['tt']):.0%}")
        step = max(1, round(60 / 5))
        for i in range(0, len(ticks), step):
            part = ticks[i:i + step]
            floors = [sum(q["floors"][k] for q in part) for k in range(6)]
            ate = ", ".join(f"{KIND[k]} {v}" for k, v in enumerate(floors) if v) or "ни одного этажа"
            print(f"    мин {i // step + 1}: {part[-1]['share']:.0%}, корм {sum(q['food'] for q in part):.0f}, {ate}; в твёрдых стенах {sum(q['grind'] for q in part):.0f} с, рывков {sum(q['dash'] for q in part)}"
                  + (f"; в глубине {sum(q['deep'] for q in part):.0f} с, самородков {sum(q['gems'] for q in part)}, жителей {sum(q['beasts'] for q in part)}" if "deep" in part[0] else ""))
        for a, b, grind, left in lulls(ticks):
            stay = ", ".join(f"{KIND[k]} {v}" for k, v in enumerate(left) if v)
            print(f"    ! темп просел {clock(a)}–{clock(b)}: в твёрдых стенах {grind:.0%} времени; стоят {stay}")
        if hurt:
            print("    урон: " + ", ".join(f"{k} {v:.0f}" for k, v in hurt.most_common()))
    for r in rows:
        if r["e"] == "mark":
            print(f"  СКУЧНО на {clock(r['t'])}: {names.get(r['town'])}, съедено {r['share']:.0%}, уровень {r['lvl']}")
        elif r["e"] == "lesson":
            print(f"  урок «{r['k']}» закрыт на {clock(r['t'])}")
        elif r["e"] == "eaten":
            print(f"  пройден: {names.get(r['town'])} на {clock(r['t'])}")
    done = [f"{r['k']} {clock(r['t'])}" for r in rows if r["e"] == "goal"]
    if done:
        print("  цели: " + ", ".join(done))
    packs = [f"{'пришла' if r['k'] == 'come' else 'съедена'} {clock(r['t'])}" for r in rows if r["e"] == "pack"]
    if packs:
        print("  стаи: " + ", ".join(packs))
    champs = [f"{r['who']} {({'come': 'пришёл', 'eaten': 'съеден', 'gone': 'ушёл'})[r['k']]} {clock(r['t'])}" for r in rows if r["e"] == "champ"]
    if champs:
        print("  вожаки: " + ", ".join(champs))
    sky = [f"{clock(r['t'])}" for r in rows if r["e"] == "sky"]
    if sky:
        print("  засиделся в небе, поднялись дроны: " + ", ".join(sky))
    picks = [r for r in rows if r["e"] == "pick"]
    if picks:
        print("  выбирал: " + ", ".join(r["k"] for r in picks) + f"; думал в среднем {sum(r['sec'] for r in picks) / len(picks):.1f} с")
    grown = [f"{r['k']} {clock(r['t'])}" for r in rows if r["e"] == "evolve"]
    if grown:
        print("  эволюции: " + ", ".join(grown))
    maw = [f"{r['k']} {clock(r['t'])}" for r in rows if r["e"] == "maw"]
    if maw:
        print("  пасть: " + ", ".join(maw))
    found = [f"{r['k']} {clock(r['t'])}" for r in rows if r["e"] in ("node", "relic")]
    if found:
        print("  узлы и реликвии: " + ", ".join(found))
    last = [f"{'выжил' if r['k'] == 'won' else 'не успел'} {clock(r['t'])} ({r['got']} из {r['need']})" for r in rows if r["e"] == "agony" and r["k"] != "come"]
    if last:
        print("  агония: " + ", ".join(last))
    opened = [f"{r['k']} {clock(r['t'])}" for r in rows if r["e"] == "unlock"]
    if opened:
        print("  открыто: " + ", ".join(opened))
    low = [q["fps"] for t in by_town.values() for q in t if q["fps"] < 40]
    if low:
        print(f"  просадки кадров: {len(low)} снимков, худший {min(low)} к/с")
    return end, by_town, names, picks


def main():
    home = pathlib.Path.home()
    data = {"win32": pathlib.Path(os.environ.get("APPDATA", ".")) / "Godot", "darwin": home / "Library/Application Support/Godot"}.get(sys.platform, home / ".local/share/godot")
    base = data / "app_userdata" / "Глубинный змей" / "playtest"
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", type=pathlib.Path, default=base)
    ap.add_argument("--last", type=int, default=0)
    ap.add_argument("--bots", action="store_true")
    a = ap.parse_args()
    runs = [r for r in (load(p) for p in sorted(a.dir.glob("*.jsonl"))) if r and r[0]["e"] == "start" and (a.bots or not r[0]["bot"])]
    runs = runs[-a.last:] if a.last else runs
    if not runs:
        print("Записей нет:", a.dir)
        return
    ends, times, took, seen = collections.Counter(), {}, collections.Counter(), collections.Counter()
    for rows in runs:
        end, towns, names, picks = report(rows)
        ends[HOW[end["how"]] + (f" ({end['by']})" if end["by"] else "")] += 1
        for t, ticks in towns.items():
            times.setdefault(names.get(t, t), []).append(ticks[-1]["tt"])
        for r in picks:
            took[r["k"]] += 1
            seen.update(r["of"])
    print(f"\n=== Всего заходов: {len(runs)}")
    print("  чем кончились: " + ", ".join(f"{k} {v}" for k, v in ends.most_common()))
    for n, v in times.items():
        print(f"  {n}: в среднем {clock(sum(v) / len(v))}, заходов {len(v)}")
    never = [k for k in seen if not took[k] and seen[k] >= 3]
    print("  чаще берут: " + ", ".join(f"{k} {took[k]}/{seen[k]}" for k, _ in took.most_common(8)))
    if never:
        print("  видели, но не брали: " + ", ".join(never))


main()
