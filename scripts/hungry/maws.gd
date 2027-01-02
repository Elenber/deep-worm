extends RefCounted
## Линия пасти: растёт отдельно от оружия и мест не занимает.
## 5 уровень — улучшение своей пасти, 10 — вторая пасть на хвост от любого открытого червяка,
## 15 — улучшение второй (или ещё одно своей), 25 — пасти срастаются. Данные — в kit.gd.

const Kit := preload("res://scripts/hungry/kit.gd")

var g
var done := 0            # сколько ступеней уже пройдено
var tail := ""           # чья пасть на хвосте
var ups := {}            # взятые улучшения: "head_gulp", "tail_wide"
var fused := ""          # каким свойством срослись пасти
var cd := 0.0
var bite_cd := 0.0
var dug := 0.0           # сколько ещё червь вязнет под домом

func _init(game) -> void:
	g = game

func reset() -> void:
	done = 0
	tail = ""
	ups = {}
	fused = ""
	cd = 0.0
	bite_cd = 0.0

func worms() -> Array:
	return Kit.WORMS.keys().filter(func(w): return g.arms.unlocked(w))

# ---------- выбор ----------
## Что предложить сейчас; пусто — ничего. Ступень, где выбирать не из чего, проходит сама.
func offer() -> Array:
	while done < Kit.MAW_AT.size() and g.pick_level() >= Kit.MAW_AT[done]:
		var out: Array = cards()
		if not out.is_empty():
			return out.map(func(k): return "maw_" + k)
		done += 1
	return []

func cards() -> Array:
	match done:
		0: return left("head")
		1:
			var all := worms()
			if all.size() < 2:
				g.hud.flash("Вторая пасть закрыта: нужен ещё один червяк", Color("#ffd58a"))
				return []
			return all.map(func(w): return "tail_" + w)
		2: return left("tail" if tail != "" else "head")
		3: return ["fuse_" + blend()] if tail != "" else []
	return []

func owner(place: String) -> String:
	return g.worm if place == "head" else tail

func left(place: String) -> Array:
	return Kit.MAWS[owner(place)].keys().filter(func(k): return not ups.has(place + "_" + k))

func blend() -> String:
	return "twin" if tail == g.worm and tail == "gulper" else "sink" if tail == g.worm else "vacuum"

## Карточка: {n, d, art, head}.
func card(k: String) -> Dictionary:
	if k.begins_with("tail_"):
		var w: Dictionary = Kit.WORMS[k.trim_prefix("tail_")]
		return {"n": "Пасть на хвост: " + w.n, "d": w.tail, "art": w.head}
	if k.begins_with("fuse_"):
		var u: Dictionary = Kit.FUSED[k.trim_prefix("fuse_")]
		return {"n": u.n, "d": u.d, "art": u.art}
	for w in Kit.MAWS:
		if Kit.MAWS[w].has(k):
			return Kit.MAWS[w][k]
	return {}

func title() -> String:
	return ["Твоя пасть растёт: одно из двух", "На хвосте прорезалась вторая пасть", "Вторая пасть растёт: одно из двух" if tail != "" else "Твоя пасть растёт ещё", "Пасти срослись!"][done]

func take(k: String) -> void:
	k = k.trim_prefix("maw_")
	if k.begins_with("tail_"):
		tail = k.trim_prefix("tail_")
	elif k.begins_with("fuse_"):
		fused = k.trim_prefix("fuse_")
	else:
		ups[("tail_" if done == 2 and tail != "" else "head_") + k] = true
	done += 1
	g.rec.note("maw", {"k": k})
	g.hud.flash(card(k).n + "!", Color("#ffd58a"))
	g.rings.append({"p": g.pos, "l": 1.0, "r": 260.0})
	g.shake = 10
	g.snd.play("grow")

func has(place: String, k: String) -> bool:
	return ups.has(place + "_" + k)

# ---------- поправки к укусу ----------
func bite_k(place: String) -> float:
	return 1.5 if has(place, "mill") else 1.0

## Во сколько раз больнее охотникам и жителям глубины.
func prey_k(place: String) -> float:
	return (1.6 if owner(place) == "drill" else 1.0) * (2.0 if has(place, "fang") else 1.0)

## Сколько скорости остаётся на прочном этаже.
func drag(k: float) -> float:
	return lerpf(k, 1.0, 0.5) if has("head", "mill") else k

func speed() -> float:
	return 1.15 if not g.classic and g.worm == "drill" and not g.air else 1.0

# ---------- каждый кадр ----------
func step(dt: float) -> void:
	if g.classic or g.segs.is_empty():
		return
	cd -= dt
	bite_cd -= dt
	if cd <= 0:
		cd = 0.09
		for place in ["head", "tail"]:
			var at: Vector2 = g.pos if place == "head" else g.segs[-1]
			if owner(place) == "drill":
				dig(at, place)
			if has(place, "gulp") or fused == "vacuum":
				inhale(at)
	if tail != "" and bite_cd <= 0:
		bite_cd = 0.15
		var end: Vector2 = g.segs[-1]
		var twin := fused == "twin"
		var r: float = g.bite_r() * (1.0 if twin else 0.7)
		var d: float = g.power() * bite_k("tail") * (1.0 if twin else 0.6)
		if g.map.sand or end.y < g.line_at(end.x) + r:
			g.city.bite(end, r, d, 0.9, 0.15)
		g.strike(end, r, d, prey_k("tail"))
		g.arms.gather(g.arms.more.circle(end, r))

## Бур грызёт дом снизу, не вылезая.
func dig(at: Vector2, place: String) -> void:
	var line: float = g.line_at(at.x)
	var s: float = sqrt(g.size())
	if at.y < line or at.y > line + 95 * s:
		return
	var wide: float = 1.9 if has(place, "wide") else 1.0
	var res: Vector2i = g.city.bite(Vector2(at.x, line - 10), 32 * s * wide, g.power() * (1.3 if place == "head" else 0.8), 1.0, 0.08)
	if res.x == 0:
		return
	if place == "head":
		g.vel *= 0.92   # вгрызся — вязнет под домом
	g.shake = maxf(g.shake, 3)
	g.burst(Vector2(at.x, line), 2, Color("#ffb347"), 200)
	if fused == "sink" and randf() < 0.12:
		for c in g.city.cols:
			if absf(c.x - at.x) < 30 and not c.list.is_empty():
				g.city.collapse(c.house, Vector2(c.x, line - 40))
				break

## Вдох: люди летят в пасть, враги подползают ближе. Под землёй работает только у сросшихся Живоглота и Бура.
func inhale(at: Vector2) -> void:
	var s: float = sqrt(g.size())
	var far: float = (250.0 if fused == "vacuum" else 170.0) * s
	if fused != "vacuum" and at.y > g.line_at(at.x) + 50 * s:
		return
	var n := 0
	for i in range(g.folk.size() - 1, -1, -1):
		var f: Dictionary = g.folk[i]
		var p := Vector2(f.x, g.stand_at(f.x) - 8)
		if p.distance_to(at) < far:
			g.folk.remove_at(i)
			g.tally.folk += 1
			g.swallow(p, 2.0 if f.car else 1.0, f.c)
			n += 1
			if n >= 2:
				break
	for f in g.foes:
		if f.k != "bunker" and not f.has("champ") and not f.has("drag") and f.p.distance_to(at) < far:
			if f.k == "drone":
				f.p = f.p.move_toward(at, 22.0)
			else:
				f.p.x = move_toward(f.p.x, at.x, 20.0)
