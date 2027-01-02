extends RefCounted
## Пасть растёт от еды, отдельно от уровней и оружия. Съеденное ею самой идёт сразу в две шкалы:
## опыт пасти — полон, и выбираешь карточку, что она отрастит; обжорство — полно, и следующий укус начинает Бешенство:
## несколько секунд червь быстр и неуязвим. Порядок роста: своя пасть, вторая на хвосте (когда открыт ещё один червяк),
## её улучшение, срастание. Данные — в kit.gd.

const Kit := preload("res://scripts/hungry/kit.gd")
const INK := Color("#191b32")
const PINK := Color("#ffb3d1")
const GOLD := Color("#ffd58a")

var g
var tail := ""           # чья пасть на хвосте
var ups := {}            # взятые улучшения: "head_gulp", "tail_wide"
var fused := ""          # каким свойством срослись пасти
var chewing := false     # прямо сейчас кусает пасть, а не оружие
var full := 0.0          # накопленное обжорство
var feasts := 0          # сколько раз бесился
var ready := false       # обжорство полно, ждём укуса
var lore := 0.0          # опыт пасти
var grew := 0            # сколько раз она выросла
var left := 0.0          # сколько секунд Бешенства осталось
var cd := 0.0
var bite_cd := 0.0
var tails: Array = []    # какие червяки просятся на хвост
var deep := {}           # была ли пасть под землёй: Кувалда бьёт, когда это меняется
var slam_cd := {}
var ring_cd := {}        # Уроборос: до следующего кольца
var loop := PackedVector2Array()   # само кольцо, чтобы нарисовать
var loop_l := 0.0
var spin := 0.0          # Колесо: сколько ещё катиться
var sick: Array = []     # отравленные Аспидом: {k, o, l}
var sick_cd := 0.0
var spit_cd := 0.0
var egg := 0.0           # Наседка: сколько еды до яйца
var ember := 0.0         # Саламандра: нагрев, 0..1
var tail_segs := 0       # Пиксель: сколько сегментов вырастил
var bits := 0            # и кусков руды до следующего
var fresh := {}          # что только что выросло: {k, t} — для плашки на экране
var can_feast := false   # Пир: Бешенство по клавише ещё не потрачено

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
	lore = 0.0
	grew = 0
	cd = 0.0
	bite_cd = 0.0
	tails = []
	deep = {}
	slam_cd = {}
	ring_cd = {}
	loop = PackedVector2Array()
	loop_l = 0.0
	spin = 0.0
	sick = []
	spit_cd = 0.0
	egg = 0.0
	ember = 0.0
	tail_segs = 0
	bits = 0
	fresh = {}
	can_feast = g.bonus.has("glutton")

func worms() -> Array:
	return Kit.WORMS.keys().filter(func(w): return g.arms.unlocked(w))

func owner(place: String) -> String:
	return g.worm if place == "head" else tail

func has(place: String, k: String) -> bool:
	return ups.has(place + "_" + k)

func missing(place: String) -> Array:
	return Kit.MAWS[owner(place)].keys().filter(func(k): return not has(place, k))

# ---------- обжорство ----------
## Съедено пастью. Виды еды весят по-разному: домов много, людей мало.
func ate(kind: String) -> void:
	if g.classic:
		return
	hatch_by(kind)
	if g.worm == "sala" and chewing:
		ember = minf(1.0, ember + Kit.EMBER.food * {"home": 1.0, "folk": 2.0, "foe": 3.0}[kind] * (2.0 if forge() else 1.0))
	if not chewing:
		return
	var n: float = Kit.FOOD[kind]
	lore += n * (1.0 + g.meta("sate"))
	if left > 0:
		return
	if ready:
		if not g.agony.on:
			begin()
	else:
		full += n * (1.0 + g.meta("sate"))

func need() -> float:
	return Kit.FEAST.need[mini(feasts, Kit.FEAST.need.size() - 1)]

func grow_need() -> float:
	return Kit.GROWTH[mini(grew, Kit.GROWTH.size() - 1)]

## Опыта хватает, и расти ещё есть куда: пора выбирать.
func ripe() -> bool:
	return lore >= grow_need() and not options().is_empty()

func feasting() -> bool:
	return left > 0

## Что вырастет в следующий раз; пусто — пасть выросла целиком.
func options() -> Array:
	var own := missing("head")
	if own.size() == Kit.MAWS[g.worm].size():
		return own
	if tail == "":
		if worms().size() > 1:
			return suitors()
		return own   # второго червяка нет: растёт своя
	if missing("tail").size() == Kit.MAWS[tail].size():
		return missing("tail")
	return ["fuse_" + blend()] if fused == "" else []

func blend() -> String:
	var both := [g.worm, tail]
	if both.has("gulper"):
		return "twin" if tail == g.worm else "vacuum"
	return "sink" if both.has("drill") else "twin"

## Кто просится на хвост: трое случайных из открытых червяков.
func suitors() -> Array:
	if tails.is_empty():
		tails = worms().map(func(w): return "tail_" + w)
		tails.shuffle()
		tails.resize(mini(3, tails.size()))
	return tails

## Карточка варианта: {n, d, art}.
func card(k: String) -> Dictionary:
	if k.begins_with("tail_"):
		var w: Dictionary = Kit.WORMS[k.trim_prefix("tail_")]
		return {"n": w.n + " на хвосте", "d": w.tail, "art": w.head}
	if k.begins_with("fuse_"):
		return Kit.FUSED[k.trim_prefix("fuse_")]
	for w in Kit.MAWS:
		if Kit.MAWS[w].has(k):
			return Kit.MAWS[w][k]
	return {}

## Бешенство. free — вызвано Пиром, обжорство не тратится.
func begin(free := false) -> void:
	left = sec()
	if not free:
		ready = false
		full = 0.0
		feasts += 1
	g.hud.flash("БЕШЕНСТВО!", PINK)
	for r in [240.0, 380.0]:
		g.rings.append({"p": g.pos, "l": 1.2, "r": r})
	g.burst(g.pos, 30, PINK, 460)
	g.shake = 16
	g.slow = 0.25
	g.snd.play("bigboom")
	g.rec.note("feast", {"n": feasts})

func sec() -> float:
	return Kit.FEAST.sec + (Kit.FEAST.more if g.bonus.has("glutton") else 0.0)

## Пир: раз за заход Бешенство начинается по клавише. Обжорство при этом не тратится.
func call_feast() -> void:
	if not can_feast or ready or left > 0 or g.agony.on or not g.running:
		return
	can_feast = false
	begin(true)

## Агония обрывает Бешенство; накопленное обжорство остаётся.
func hold() -> void:
	left = 0.0

## Отрастить. picked — выбрано карточкой: плашка уже ни к чему, значок сразу летит к головам.
func grow(k: String, picked := false) -> void:
	lore = maxf(0.0, lore - grow_need())
	grew += 1
	if k.begins_with("tail_"):
		tail = k.trim_prefix("tail_")
	elif k.begins_with("fuse_"):
		fused = k.trim_prefix("fuse_")
	else:
		ups[("head_" if missing("head").has(k) and (tail == "" or missing("head").size() == Kit.MAWS[g.worm].size()) else "tail_") + k] = true
	g.rec.note("maw", {"k": k})
	fresh = {"k": k, "t": 3.4 if picked else 0.0}
	for r in [180.0, 300.0]:
		g.rings.append({"p": g.pos, "l": 1.2, "r": r})
	g.burst(g.pos, 30, GOLD, 420)
	g.slow = 0.5
	g.snd.play("unlock")

## Подсказка внизу экрана.
func hint() -> String:
	if left > 0:
		return "Бешенство: ты быстрее, и тебя не ранить. Кусай всё!"
	return "Обжорство полно! Укуси что-нибудь, и начнётся Бешенство" if ready else ""

## Что пасть или хвост отрастили: этим рисуются ближние к ним сегменты.
func badge(i: int, n: int) -> String:
	var place := "head" if i < 2 else "tail" if i >= n - 3 and i < n - 1 else ""
	if place == "" or owner(place) == "":
		return ""
	var own: Array = Kit.MAWS[owner(place)].keys().filter(func(k): return has(place, k))
	var at: int = i if place == "head" else n - 2 - i
	return Kit.MAWS[owner(place)][own[at]].art if at < own.size() else ""

# ---------- поправки к укусу ----------
func reach() -> float:
	return Kit.FEAST.wide if left > 0 else 1.0

## Голова на вид раздувается плавно и сдувается в последние полсекунды.
func swell() -> float:
	return 1.0 + (Kit.FEAST.wide - 1.0) * clampf(minf(left, sec() - left + 0.1) * 3.0, 0, 1)

func bite_k(place: String) -> float:
	return (1.5 if has(place, "mill") else 1.0) * (1.25 if has(place, "wall") else 1.0) * (Kit.FEAST.jaw if left > 0 else 1.0)

func forge() -> bool:
	return has("head", "forge") or has("tail", "forge")

func snake() -> bool:
	return not g.classic and (g.worm == "pixel" or tail == "pixel")

## Прибавка к урону от жара Саламандры и длины Пикселя.
func might() -> float:
	return (1.0 + Kit.EMBER.might * ember) * (1.0 + Kit.SNAKE.might * tail_segs)

## Пиксель проглотил кусок руды.
func bit() -> void:
	if not snake() or tail_segs >= Kit.SNAKE.most:
		return
	bits += 1
	if bits >= (Kit.SNAKE.ore / 2 if has("head", "grow") or has("tail", "grow") else Kit.SNAKE.ore):
		bits = 0
		tail_segs += 1
		g.rings.append({"p": g.pos, "l": 0.8, "r": 60.0 * g.size()})

## Червя ранили: Саламандра стынет, у Пикселя отрывается хвост.
func struck() -> void:
	ember *= 0.5 if forge() else 0.2
	if tail_segs > 0 and not g.segs.is_empty():
		var n := mini(tail_segs, Kit.SNAKE.loss)
		tail_segs -= n
		for i in n:
			g.burst(g.segs[-1 - i] if g.segs.size() > i else g.pos, 6, Color("#a6ed91"), 240)

## Отложит ли что-нибудь Наседка.
func hen() -> bool:
	return not g.classic and (g.worm == "hen" or tail == "hen")

func kid_k() -> float:
	return 2.0 if has("head", "guard") or has("tail", "guard") else 1.0

## Во сколько раз больнее охотникам и жителям глубины.
func prey_k(place: String) -> float:
	return (1.6 if owner(place) == "drill" else 1.0) * (2.0 if has(place, "fang") else 1.0)

## Сколько скорости остаётся на прочном этаже.
func drag(k: float) -> float:
	return 1.0 if left > 0 or has("head", "wall") else lerpf(k, 1.0, 0.5) if has("head", "mill") else k

func speed() -> float:
	return (1.15 if not g.classic and g.worm == "drill" and not g.air else 1.0) * (Kit.FEAST.fast if left > 0 else 1.0) * (1.3 if spin > 0 else 1.0)

# ---------- каждый кадр ----------
func step(dt: float) -> void:
	if g.classic or g.segs.is_empty() or g.map.has("calm"):
		return
	if left > 0:
		left -= dt
		rave(dt)
		if left <= 0:
			g.safe = 1.0
	elif not ready and full >= need() and not g.agony.on and g.moving <= 0:
		ready = true
		g.snd.play("alarm", 300.0, 1.4)
	if not fresh.is_empty():
		fresh.t += dt
		if fresh.t > 4.2:
			fresh = {}
	chewing = true
	chew(dt)
	chewing = false

var rave_cd := 0.0

## В Бешенстве кусает всё тело.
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
			match owner(place):
				"drill": dig(at, place)
				"ouro": coil(place)
				"asp": bite_venom(at, place)
				"sala": scorch(at, place)
			if has(place, "gulp") or fused == "vacuum":
				inhale(at)
	loop_l -= dt
	spin -= dt
	ember = maxf(0.0, ember - Kit.EMBER.cool * dt)
	for place in ["head", "tail"]:
		if owner(place) == "hammer":
			hammer(place, g.pos if place == "head" else g.segs[-1], dt)
	if not sick.is_empty() or g.worm == "asp":
		venom(dt)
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

# ---------- Кувалда ----------
## Волна, когда пасть выходит из земли или уходит в неё.
func hammer(place: String, at: Vector2, dt: float) -> void:
	slam_cd[place] = slam_cd.get(place, 0.0) - dt
	var now: bool = at.y > g.line_at(at.x)
	if deep.get(place, now) == now:
		deep[place] = now
		return
	deep[place] = now
	if slam_cd[place] > 0:
		return
	slam_cd[place] = 0.5
	var r: float = 78.0 * sqrt(g.size()) * (1.8 if has(place, "slam") else 1.0) * (1.0 if place == "head" else 0.75)
	var p := Vector2(at.x, g.line_at(at.x) - 6)
	g.smash(p, r, g.power() * (1.5 if place == "head" else 1.0))
	if has(place, "crush"):
		for c in g.city.cols:
			if absf(c.x - at.x) < r * 0.6 and not c.list.is_empty():
				g.city.collapse(c.house, Vector2(c.x, p.y - 30))
				break

# ---------- Уроборос ----------
## Пасть догнала хвост: всё, что внутри кольца, получает удар.
func coil(place: String) -> void:
	ring_cd[place] = ring_cd.get(place, 0.0) - 0.09
	var n: int = g.segs.size()
	if ring_cd[place] > 0 or n < 6:
		return
	var near: float = (34.0 if place == "head" else 75.0) * g.size()
	var at := -1
	for i in range(n / 2, n):
		if g.segs[i].distance_to(g.pos) < near:
			at = i
			break
	if at < 0:
		return
	ring_cd[place] = 1.8 if place == "head" else 0.9
	var pts := PackedVector2Array([g.pos])
	for i in at + 1:
		pts.append(g.segs[i])
	loop = pts
	loop_l = 0.45
	var mid := Vector2.ZERO
	for q in pts:
		mid += q / pts.size()
	var r := 0.0
	for q in pts:
		r += q.distance_to(mid) / pts.size()
	var d: float = g.power() * 3.2 * (2.0 if has(place, "coil") else 1.0)
	var touch := func(p: Vector2, pad: float) -> bool:
		return p.distance_to(mid) < r + pad or Geometry2D.is_point_in_polygon(p, pts)
	g.arms.sweep(touch, d)
	g.arms.gather(touch)
	if mid.y < g.line_at(mid.x) + r:
		g.city.bite(mid, r, d, 0.8, 0.1)
	g.burst(mid, 16, GOLD, 320)
	g.rings.append({"p": mid, "l": 1.0, "r": r})
	g.shake = maxf(g.shake, 7)
	g.snd.play("boom", 0.0, 1.3)
	if has(place, "spin"):
		spin = 3.0
		g.mend(g.hp_max() * 0.03)

# ---------- Саламандра ----------
## Хвост жжёт всегда, голова — с Углями и только горячая.
func scorch(at: Vector2, place: String) -> void:
	if place == "head" and (not has("head", "ember") or ember < 0.25):
		return
	var r: float = (95.0 if has(place, "ember") else 60.0) * sqrt(g.size())
	var heat: float = ember if place == "head" else 0.6
	if g.arms.sweep(g.arms.more.circle(at, r), g.power() * 0.35 * heat) > 0 or randf() < 0.2:
		g.burst(at + Vector2.from_angle(randf() * TAU) * r * 0.7, 2, Color("#ff9f43"), 160)

# ---------- Аспид ----------
func bite_venom(at: Vector2, place: String) -> void:
	var r: float = g.bite_r() * (1.25 if place == "head" else 1.0) + 10.0
	for e in g.arms.more.everyone():
		if e.p.distance_to(at) < r + 12.0:
			poison(e)
	if at.y < g.line_at(at.x) + r:
		g.city.douse(at, r, g.power() * 0.3)

func poison(e: Dictionary) -> void:
	for q in sick:
		if is_same(q.o, e.o):
			q.l = 4.0
			return
	if sick.size() < 40:
		sick.append({"k": e.k, "o": e.o, "l": 4.0})

func venom(dt: float) -> void:
	var strong: bool = has("head", "venom") or has("tail", "venom")
	spit_cd -= dt
	if (has("head", "spit") or has("tail", "spit")) and spit_cd <= 0:
		spit_cd = 0.5
		var e: Dictionary = g.arms.more.nearest(g.arms.more.everyone(), g.pos, 430.0 * sqrt(g.size()), func(q): return q.o.hp <= 0)
		if not e.is_empty():
			spit_cd = 1.5
			poison(e)
			g.shots.append({"p": g.pos, "v": (e.p - g.pos).normalized() * g.arms.BULLET, "l": 0.9, "d": g.power() * 1.2, "mine": true, "arm": true, "to": e.o})
			g.snd.play("steam", 300.0, 1.5)
	sick_cd -= dt
	if sick_cd > 0:
		return
	sick_cd = 0.4
	var d: float = g.power() * 0.45 * (2.0 if strong else 1.0)
	var all: Array = g.arms.more.everyone() if strong else []
	for q in sick.duplicate():
		q.l -= 0.4
		if q.o.hp > 0:
			g.arms.more.harm({"k": q.k, "o": q.o}, d)
			g.burst(q.o.p, 2, Color("#a6ed91"), 110)
			if strong and randf() < 0.25:
				var e: Dictionary = g.arms.more.nearest(all, q.o.p, 120.0 * sqrt(g.size()), func(w): return w.o.hp <= 0 or is_same(w.o, q.o))
				if not e.is_empty():
					poison(e)
		if q.o.hp <= 0 or q.l <= 0:
			sick.erase(q)

# ---------- Наседка ----------
## Наелась — снесла яйцо. Голова считает только съеденное пастью, хвост — всё.
func hatch_by(kind: String) -> void:
	if not (g.worm == "hen" and chewing or tail == "hen") or g.segs.is_empty():
		return
	egg += {"home": 1.0, "folk": 2.0, "foe": 3.0}[kind]
	if egg < (22.0 if has("head", "nest") or has("tail", "nest") else 45.0) * sqrt(g.size()):
		return
	egg = 0.0
	if g.form.kids.size() + g.arms.more.eggs.size() < 8:
		var p: Vector2 = g.segs[-1]
		p.y = maxf(p.y, g.line_at(p.x) + 14)
		g.arms.more.eggs.append({"p": p, "t": 1.2})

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
## У головы: обжорство полно — мигает кольцо, идёт Бешенство — кольцо показывает, сколько осталось.
func draw() -> void:
	if loop_l > 0 and loop.size() > 2:
		g.draw_polyline(loop, Color(GOLD, loop_l * 2.0), 9.0 * g.size())
		g.draw_line(loop[-1], loop[0], Color(GOLD, loop_l * 2.0), 9.0 * g.size())
	if left <= 0 and not ready:
		return
	var z: float = 1.0 / g.cam.zoom.x
	var r: float = 46.0 * g.size() + 10.0 * z
	if ready:
		g.draw_arc(g.pos, r, 0, TAU, 56, Color(PINK, 0.45 + 0.35 * sin(g.now * 8)), 5.0 * z)
		return
	g.draw_circle(g.pos, g.bite_r(), Color(PINK, 0.14 + 0.06 * sin(g.now * 14)))
	g.draw_arc(g.pos, r, 0, TAU, 56, Color(INK, 0.7), 10.0 * z)
	g.draw_arc(g.pos, r, -PI / 2, -PI / 2 + TAU * left / sec(), 56, PINK, 6.0 * z)
