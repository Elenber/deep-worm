extends RefCounted
## Пасть растёт от еды, отдельно от уровней и оружия. Съеденное пастью копит сытость; набралась —
## начинается Обжорство: червь беснуется, быстр и неуязвим, пасть раздута. Чем в это время питаешься, тем она и становится.
## Когда расти больше некуда, сытость копится дальше, и Обжорство приходит просто так.
## Порядок: своя пасть, вторая на хвосте (когда открыт ещё один червяк), её улучшение, срастание. Данные — в kit.gd.

const Kit := preload("res://scripts/hungry/kit.gd")
const INK := Color("#191b32")
const PINK := Color("#ffb3d1")
const GOLD := Color("#ffd58a")
const SAY := {"home": "дома", "folk": "люди", "foe": "враги"}

var g
var tail := ""           # чья пасть на хвосте
var ups := {}            # взятые улучшения: "head_gulp", "tail_wide"
var fused := ""          # каким свойством срослись пасти
var chewing := false     # прямо сейчас кусает пасть, а не оружие
var full := 0.0          # сытость
var feasts := 0          # сколько Обжорств прошло
var ready := false       # сытость полна, ждём первого укуса
var left := 0.0          # сколько секунд Обжорства осталось
var choice: Array = []   # из чего выбираем: одно или два
var taste := {}          # что съедено за это Обжорство
var diet := {}           # и за весь заход: решает ничью
var cd := 0.0
var bite_cd := 0.0

func _init(game) -> void:
	g = game

func reset() -> void:
	tail = ""
	ups = {}
	fused = ""
	chewing = false
	full = 0.0
	feasts = 0
	ready = false
	left = 0.0
	choice = []
	taste = {}
	diet = {}
	cd = 0.0
	bite_cd = 0.0

func worms() -> Array:
	return Kit.WORMS.keys().filter(func(w): return g.arms.unlocked(w))

func owner(place: String) -> String:
	return g.worm if place == "head" else tail

func has(place: String, k: String) -> bool:
	return ups.has(place + "_" + k)

func missing(place: String) -> Array:
	return Kit.MAWS[owner(place)].keys().filter(func(k): return not has(place, k))

# ---------- сытость ----------
## Съедено пастью. Виды еды весят по-разному: домов много, людей мало.
func ate(kind: String) -> void:
	if g.classic or not chewing:
		return
	var n: float = Kit.FOOD[kind]
	diet[kind] = diet.get(kind, 0.0) + n
	if left > 0:
		taste[kind] = taste.get(kind, 0.0) + n
		return
	if ready:
		if not g.agony.on:
			begin()
			taste[kind] = n
	else:
		full += n

func need() -> float:
	return Kit.FEAST.need[mini(feasts, Kit.FEAST.need.size() - 1)]

func feasting() -> bool:
	return left > 0

## Что вырастет в следующий раз; пусто — пасть выросла целиком.
func options() -> Array:
	var own := missing("head")
	if own.size() == Kit.MAWS[g.worm].size():
		return own
	if tail == "":
		if worms().size() > 1:
			return worms().map(func(w): return "tail_" + w)
		return own   # второго червяка нет: растёт своя
	if missing("tail").size() == Kit.MAWS[tail].size():
		return missing("tail")
	return ["fuse_" + blend()] if fused == "" else []

func blend() -> String:
	return "twin" if tail == g.worm and tail == "gulper" else "sink" if tail == g.worm else "vacuum"

## Карточка варианта: {n, d, art, food}.
func card(k: String) -> Dictionary:
	if k.begins_with("tail_"):
		var w: Dictionary = Kit.WORMS[k.trim_prefix("tail_")]
		return {"n": w.n + " на хвосте", "d": w.tail, "art": w.head, "food": w.food}
	if k.begins_with("fuse_"):
		return Kit.FUSED[k.trim_prefix("fuse_")]
	for w in Kit.MAWS:
		if Kit.MAWS[w].has(k):
			return Kit.MAWS[w][k]
	return {}

func begin() -> void:
	ready = false
	left = Kit.FEAST.sec
	taste = {}
	g.hud.flash("ОБЖОРСТВО!", PINK)
	for r in [240.0, 380.0]:
		g.rings.append({"p": g.pos, "l": 1.2, "r": r})
	g.burst(g.pos, 30, PINK, 460)
	g.shake = 16
	g.slow = 0.25
	g.snd.play("bigboom")
	g.rec.note("feast", {"of": choice})

## Агония перебивает: Обжорство начнётся заново, когда всё успокоится.
func hold() -> void:
	if left > 0:
		left = 0.0
		ready = true

## Сколько набрал вариант: съеденное, умноженное на его вкус.
func score(k: String, eaten: Dictionary) -> float:
	var out := 0.0
	var food: Dictionary = card(k).get("food", {})
	for f in food:
		out += eaten.get(f, 0.0) * food[f]
	return out

## Кто побеждает сейчас. Ничью решает то, что ел весь заход.
func leader() -> String:
	if choice.size() < 2:
		return "" if choice.is_empty() else choice[0]
	var a := score(choice[0], taste)
	var b := score(choice[1], taste)
	if is_equal_approx(a, b):
		a = score(choice[0], diet)
		b = score(choice[1], diet)
	return choice[0] if a >= b else choice[1]

func finish() -> void:
	var k := leader()
	left = 0.0
	full = 0.0
	feasts += 1
	g.safe = 1.0
	if k == "":   # расти некуда: просто отбесился
		g.hud.flash("Отпустило")
		return
	if k.begins_with("tail_"):
		tail = k.trim_prefix("tail_")
	elif k.begins_with("fuse_"):
		fused = k.trim_prefix("fuse_")
	else:
		ups[("head_" if missing("head").has(k) and (tail == "" or missing("head").size() == Kit.MAWS[g.worm].size()) else "tail_") + k] = true
	g.rec.note("maw", {"k": k, "taste": taste})
	g.hud.flash("Пасть выросла: %s!" % card(k).n, GOLD)
	for r in [180.0, 300.0]:
		g.rings.append({"p": g.pos, "l": 1.2, "r": r})
	g.burst(g.pos, 24, PINK, 380)
	g.shake = 12
	g.snd.play("unlock")
	g.snd.play("bigboom")

## Подсказка внизу экрана: что есть и что из этого выйдет.
func hint() -> String:
	if not ready and left <= 0:
		return ""
	var bits: Array = choice.map(func(k): return "%s → %s" % [", ".join(card(k).get("food", {}).keys().map(func(f): return SAY[f])), card(k).n] if card(k).has("food") and choice.size() > 1 else card(k).n + ": " + card(k).d)
	return ("Ты сыт! Укуси, и начнётся Обжорство. " if ready else "Обжорство: тебя не ранить! ") + "   ·   ".join(bits)

# ---------- поправки к укусу ----------
func reach() -> float:
	return Kit.FEAST.wide if left > 0 else 1.0

## Голова на вид раздувается плавно и сдувается в последние полсекунды.
func swell() -> float:
	return 1.0 + (Kit.FEAST.wide - 1.0) * clampf(minf(left, Kit.FEAST.sec - left + 0.1) * 3.0, 0, 1)

func bite_k(place: String) -> float:
	return (1.5 if has(place, "mill") else 1.0) * (Kit.FEAST.jaw if left > 0 else 1.0)

## Во сколько раз больнее охотникам и жителям глубины.
func prey_k(place: String) -> float:
	return (1.6 if owner(place) == "drill" else 1.0) * (2.0 if has(place, "fang") else 1.0)

## Сколько скорости остаётся на прочном этаже.
func drag(k: float) -> float:
	return 1.0 if left > 0 else lerpf(k, 1.0, 0.5) if has("head", "mill") else k

func speed() -> float:
	return (1.15 if not g.classic and g.worm == "drill" and not g.air else 1.0) * (Kit.FEAST.fast if left > 0 else 1.0)

# ---------- каждый кадр ----------
func step(dt: float) -> void:
	if g.classic or g.segs.is_empty() or g.map.has("calm"):
		return
	if left > 0:
		left -= dt
		rave(dt)
		if left <= 0:
			finish()
	elif not ready and full >= need() and not g.agony.on and g.moving <= 0:
		choice = options()
		ready = true
		g.snd.play("alarm", 300.0, 1.4)
	chewing = true
	chew(dt)
	chewing = false

var rave_cd := 0.0

## В Обжорстве кусает всё тело.
func rave(dt: float) -> void:
	rave_cd -= dt
	if rave_cd > 0:
		return
	rave_cd = 0.15
	var r: float = 26.0 * g.size()
	var pts: Array = []
	for i in range(0, g.segs.size(), 2):
		pts.append(g.segs[i])
		if randf() < 0.25:
			g.burst(g.segs[i], 1, PINK, 160)
	var touch := func(p: Vector2, pad: float) -> bool:
		return pts.any(func(q): return q.distance_squared_to(p) < (r + pad) * (r + pad))
	g.arms.sweep(touch, g.power() * Kit.FEAST.body)
	g.arms.gather(touch)

func chew(dt: float) -> void:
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
	var wide: float = (1.9 if has(place, "wide") else 1.0) * reach()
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
			ate("folk")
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

# ---------- отрисовка ----------
## Обжорство у головы: кольцо времени, по бокам два варианта, между ними — кто перевешивает.
func draw() -> void:
	if left <= 0 and not ready:
		return
	var z: float = 1.0 / g.cam.zoom.x
	var r: float = 46.0 * g.size() + 10.0 * z
	if ready:
		g.draw_arc(g.pos, r, 0, TAU, 56, Color(PINK, 0.45 + 0.35 * sin(g.now * 8)), 5.0 * z)
		return
	g.draw_circle(g.pos, g.bite_r(), Color(PINK, 0.14 + 0.06 * sin(g.now * 14)))
	g.draw_arc(g.pos, r, 0, TAU, 56, Color(INK, 0.7), 10.0 * z)
	g.draw_arc(g.pos, r, -PI / 2, -PI / 2 + TAU * left / Kit.FEAST.sec, 56, PINK, 6.0 * z)
	var top: Vector2 = g.pos + Vector2(0, -r - 44.0 * z)
	var win := leader()
	for i in choice.size():
		var side: float = 0.0 if choice.size() == 1 else -1.0 if i == 0 else 1.0
		var on: bool = choice[i] == win
		var at: Vector2 = top + Vector2(side * 88.0 * z, 0)
		var u := card(choice[i])
		g.draw_circle(at, (31.0 if on else 25.0) * z, INK)
		g.draw_arc(at, (30.0 if on else 24.0) * z, 0, TAU, 32, GOLD if on else Color(PINK, 0.5), (4.0 if on else 2.0) * z)
		g.part(u.art, at, (42.0 if on else 32.0) * z, 0.0, false, Color.WHITE if on else Color(0.65, 0.65, 0.75))
		if choice.size() > 1:
			word(at + Vector2(0, -38.0 * z), ", ".join(u.food.keys().map(func(f): return SAY[f])), 17, GOLD if on else PINK, z)
	if choice.size() > 1:
		var a := score(choice[0], taste)
		var b := score(choice[1], taste)
		var k := 0.5 if a + b <= 0 else a / (a + b)
		var box := Rect2(top + Vector2(-46, -6) * z, Vector2(92, 12) * z)
		g.draw_rect(box.grow(3.0 * z), INK)
		g.draw_rect(Rect2(box.position, Vector2(box.size.x * k, box.size.y)), GOLD if win == choice[0] else Color(PINK, 0.6))
		g.draw_rect(Rect2(box.position + Vector2(box.size.x * k, 0), Vector2(box.size.x * (1.0 - k), box.size.y)), GOLD if win == choice[1] else Color(PINK, 0.6))
		g.draw_line(box.position + Vector2(box.size.x * k, -2 * z), box.position + Vector2(box.size.x * k, box.size.y + 2 * z), INK, 3.0 * z)

func word(at: Vector2, t: String, sz: int, col: Color, z: float) -> void:
	g.draw_set_transform(at, 0, Vector2(z, z))
	g.draw_string_outline(g.font, Vector2(-100, 0), t, HORIZONTAL_ALIGNMENT_CENTER, 200, sz, 7, INK)
	g.draw_string(g.font, Vector2(-100, 0), t, HORIZONTAL_ALIGNMENT_CENTER, 200, sz, col)
	g.draw_set_transform(Vector2.ZERO)
