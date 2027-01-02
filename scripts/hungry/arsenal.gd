extends RefCounted
## Оружие, которое открывается по ходу игры: Лазер, Мины, Эхолот, Разряд, Споры, Кладка, Жар.
## Общие приёмы (кого ранить, размах, перезарядка) берёт из arms.gd, данные — из kit.gd.

const Tune := preload("res://scripts/hungry/tune.gd")
const Kit := preload("res://scripts/hungry/kit.gd")
const INK := Color("#191b32")
const GOLD := Color("#ffd58a")
const RED := Color("#ed629f")
const FIRE := Color("#ff9f43")
const ICE := Color("#a8e6f0")
const ROT := Color("#a6ed91")

const MINES := 24
const KIDS := 10

var g
var arms:                # через игру, а не напрямую: иначе два модуля держат друг друга и не выгружаются
	get: return g.arms
var laser_cd := 0.0
var mines: Array = []     # {p, t — до взвода, l, small, from}
var mine_cd := 0.0
var waves: Array = []     # {p, r, max, id, tick, houses}
var wave_cd := 0.0
var wave_id := 0
var again := 0.0          # до второй волны
var heard := {}           # номер дома: сколько волн услышал
var charge := 0.0
var bolts: Array = []     # {pts, l}
var storm: Array = []     # удары с неба, которые ещё не случились: {t, p}
var spore_cd := 0.0
var sick: Array = []      # заражённые: {k, o}; у самого врага rot — сколько ещё болеет
var sick_cd := 0.0
var clouds: Array = []    # {p, r, l}
var eggs: Array = []      # {p, t}
var egg_cd := 0.0
var aura_cd := 0.0
var jets: Array = []      # струи Жерла: {x, t — до удара, l, r}
var jet_cd := 0.0

func _init(game) -> void:
	g = game

func new_town() -> void:
	laser_cd = 0.0
	mines = []
	mine_cd = 1.0
	waves = []
	wave_cd = 1.5
	again = 0.0
	heard = {}
	charge = 0.0
	bolts = []
	storm = []
	spore_cd = 1.5
	sick = []
	clouds = []
	eggs = []
	egg_cd = 2.0
	aura_cd = 0.0
	jets = []
	jet_cd = 1.0

func s() -> float:
	return sqrt(g.size())

func step(dt: float) -> void:
	if g.up("laser") > 0:
		laser(dt)
	if g.up("mine") > 0 or not mines.is_empty():
		mining(dt)
	if g.up("sonar") > 0 or not waves.is_empty():
		sonar(dt)
	if g.up("spark") > 0:
		spark(dt)
	if g.up("spore") > 0 or not sick.is_empty():
		spores(dt)
	if g.up("brood") > 0 or g.maws.hen() or not eggs.is_empty():
		brood(dt)
	if g.up("aura") > 0:
		aura(dt)
	if g.up("vent") > 0 or not jets.is_empty():
		vents(dt)
	for list in [bolts, clouds]:
		for i in range(list.size() - 1, -1, -1):
			list[i].l -= dt
			if list[i].l <= 0:
				list.remove_at(i)

# ---------- общее ----------
func circle(p: Vector2, r: float) -> Callable:
	return func(q: Vector2, pad: float) -> bool: return q.distance_to(p) < r + pad

func blast(p: Vector2, r: float, d: float, col := FIRE) -> void:
	g.rings.append({"p": p, "l": 1.0, "r": r})
	g.burst(p, 10, col, 300)
	g.snd.play("boom", p.distance_to(g.pos))
	var touch := circle(p, r)
	arms.sweep(touch, d)
	arms.gather(touch)
	g.city.bite(p, r, d, 0.7, 0.1)

## Все враги списком: {k — чей, o — кто, p — где}. Бункеры и то, что висит на языке, не считаем.
func everyone() -> Array:
	var out: Array = []
	for h in g.wrath.hunters:
		out.append({"k": "hunter", "o": h, "p": h.p})
	for b in g.deep.beasts:
		out.append({"k": "beast", "o": b, "p": b.p})
	for f in g.foes:
		if f.hp > 0 and not f.has("drag"):
			out.append({"k": "foe", "o": f, "p": f.p + Vector2(0, -8)})
	return out

func harm(e: Dictionary, d: float) -> void:
	match e.k:
		"hunter": g.wrath.harm(e.o, d)
		"beast": g.deep.harm(e.o, d)
		_: g.hurt(e.o, d)

func nearest(all: Array, p: Vector2, far: float, skip: Callable) -> Dictionary:
	var best := {}
	for e in all:
		var d: float = e.p.distance_to(p)
		if d < far and not skip.call(e):
			far = d
			best = e
	return best

# ---------- Лазер ----------
## Отрезки луча: от пасти до хвоста, а у Паутины ещё и между сегментами через один узел.
func beams() -> Array:
	if g.segs.size() < 3:
		return []
	var n: int = g.up("laser")
	var a: Vector2 = g.pos + Vector2.from_angle(g.ang) * 16.0 * g.size()
	var z: Vector2 = g.segs[-1]
	if n >= 3:
		var out: float = (80.0 + 20.0 * n) * s()
		a += Vector2.from_angle(g.ang) * out
		z += (g.segs[-1] - g.segs[-3]).normalized() * out
		return web([[a, g.pos], [g.pos, g.segs[-1]], [g.segs[-1], z]])
	return web([[a, z]])

func web(all: Array) -> Array:
	if not arms.evolved("laser"):
		return all
	var knots: Array = [g.pos]
	for i in range(3, g.segs.size(), 4):
		knots.append(g.segs[i])
	for i in knots.size() - 2:
		all.append([knots[i], knots[i + 2]])
	return all

func laser_w() -> float:
	return (5.0 + g.up("laser")) * s() * arms.area()

func laser(dt: float) -> void:
	laser_cd -= dt
	if laser_cd > 0:
		return
	laser_cd = 0.15 * arms.quick()
	var w := laser_w()
	var d: float = g.power() * (0.3 + 0.12 * g.up("laser"))
	var all := beams()
	var touch := func(p: Vector2, pad: float) -> bool:
		for b in all:
			if Geometry2D.get_closest_point_to_segment(p, b[0], b[1]).distance_to(p) < w + pad:
				return true
		return false
	arms.sweep(touch, d)
	arms.gather(touch)
	for b in all:
		if minf(b[0].y, b[1].y) < g.line_at(b[0].x) + 60:
			g.city.cut(b[0], b[1], w, d * 1.2, 0.12)

# ---------- Мины ----------
func mining(dt: float) -> void:
	var n: int = g.up("mine")
	mine_cd -= dt
	if n > 0 and mine_cd <= 0 and not g.segs.is_empty():
		mine_cd = (2.8 - 0.3 * n) * arms.quick()
		for i in 1 + g.extra():
			var p: Vector2 = g.segs[-1] + Vector2(randf_range(-26, 26), randf_range(-20, 20)) * i
			p.y = maxf(p.y, g.line_at(p.x) + 8)   # в полёте падают на землю
			lay(p, false)
	for i in range(mines.size() - 1, -1, -1):
		var q: Dictionary = mines[i]
		q.t -= dt
		q.l -= dt
		if q.l <= 0:
			mines.remove_at(i)
	if mines.is_empty():
		return
	var all := everyone()
	for q in mines.duplicate():
		if q.t <= 0 and all.any(func(e): return e.o.hp > 0 and e.p.distance_to(q.p) < 46.0 * s()):
			explode(q)

func lay(p: Vector2, small: bool) -> void:
	mines.append({"p": p, "t": 0.35, "l": (5.0 if small else 14.0) * arms.longer(), "small": small})
	if mines.size() > MINES:
		mines.pop_front()

func explode(q: Dictionary, k := 1.0) -> void:
	mines.erase(q)
	var r: float = (74.0 if not q.small else 50.0) * s() * arms.area() * k
	blast(q.p, r, g.power() * (1.6 + 0.6 * g.up("mine")) * (0.5 if q.small else 1.0))
	if arms.evolved("mine") and not q.small:
		for i in 3:
			var p: Vector2 = q.p + Vector2.from_angle(TAU * i / 3.0 + randf()) * r * 1.3
			p.y = maxf(p.y, g.line_at(p.x) + 8)
			lay(p, true)

# ---------- Эхолот ----------
func sonar(dt: float) -> void:
	var n: int = g.up("sonar")
	wave_cd -= dt
	if n > 0 and wave_cd <= 0:
		wave_cd = (4.2 - 0.25 * n - (0.6 if n >= 5 else 0.0)) * arms.quick()
		again = 0.4 if n >= 3 else 0.0
		ping()
	if again > 0:
		again -= dt
		if again <= 0:
			ping()
	for i in range(waves.size() - 1, -1, -1):
		var w: Dictionary = waves[i]
		w.r += dt * w.max / 0.7
		w.p = g.pos   # волна идёт вместе с головой, иначе попутчик от неё убегает
		w.tick -= dt
		if w.tick <= 0 or w.r >= w.max:
			w.tick = 0.06
			front(w)
		if w.r >= w.max:
			waves.remove_at(i)
			if arms.evolved("sonar"):
				for h in w.houses:
					heard[h] = heard.get(h, 0) + 1
					if heard[h] >= 3:
						heard.erase(h)
						g.city.collapse(h, w.houses[h])

func ping() -> void:
	wave_id += 1
	waves.append({"p": g.pos, "r": 20.0, "was": 0.0, "max": (250.0 + 40.0 * g.up("sonar")) * s() * arms.area(), "id": wave_id, "tick": 0.0, "houses": {}})
	g.snd.play("breach", 500.0, 1.6)

## Фронт волны: каждого бьёт один раз, охотников сбивает с толку, Мины подрывает.
func front(w: Dictionary) -> void:
	var d: float = g.power() * (0.9 + 0.35 * g.up("sonar"))
	for e in everyone():
		var far: float = e.p.distance_to(w.p)
		if far < w.r and e.o.get("echo", 0) != w.id and far >= w.was - 40.0:
			e.o.echo = w.id
			harm(e, d)
			if e.k == "hunter":
				e.o.rest = maxf(e.o.rest, 0.5)
	if g.boss.on and g.boss.sore <= 0 and absf(g.boss.tail().distance_to(w.p) - w.r) < 40.0:
		g.boss.bite(g.boss.tail(), 4.0, d)
	for q in mines.duplicate():
		if q.t <= 0 and q.p.distance_to(w.p) < w.r:
			explode(q, 1.4)
	w.houses.merge(g.city.ring(w.p, w.was, w.r, d * 0.8))
	w.was = w.r

# ---------- Разряд ----------
func spark(dt: float) -> void:
	var n: int = g.up("spark")
	charge = minf(1.0, charge + g.vel.length() * dt / ((1000.0 - 90.0 * n) * s() * arms.quick()))
	for i in range(storm.size() - 1, -1, -1):
		storm[i].t -= dt
		if storm[i].t <= 0:
			var q: Dictionary = storm.pop_at(i)
			bolts.append({"pts": jag(q.p + Vector2(randf_range(-60, 60), -700), q.p, 9), "l": 0.25})
			blast(q.p, 62.0 * s() * arms.area(), g.power() * (1.2 + 0.3 * n), ICE)
	if charge < 1.0:
		return
	var all := everyone()
	var d: float = g.power() * (1.5 + 0.5 * n)
	var hit: Array = []
	var from: Vector2 = g.pos
	var far: float = 280.0 * s() * arms.area()
	for i in 2 + n + g.extra():
		var e := nearest(all, from, far, func(q): return q.o.hp <= 0 or hit.any(func(h): return is_same(h, q.o)))
		if e.is_empty():
			break
		hit.append(e.o)
		bolts.append({"pts": jag(from, e.p, 5), "l": 0.22})
		from = e.p
		harm(e, d)
		d *= 0.92
		far = 220.0 * s() * arms.area()
	if hit.is_empty():
		return
	charge = 0.0
	g.snd.play("flak", 0.0, 1.4)
	# молния бежит по слизи: бьёт всех, кто в ней стоит
	if arms.slime.size() > 1:
		var pts: Array = arms.slime.map(func(q): return q.p)
		arms.sweep(arms.near_any(pts, arms.slime_r()), g.power() * (0.8 + 0.25 * n))
		bolts.append({"pts": PackedVector2Array(pts), "l": 0.25})
	if arms.evolved("spark"):
		thunder(n)

## Гроза: молнии по улице — сначала в тех, кто на ней стоит, остальные в дома.
func thunder(n: int) -> void:
	var far: float = 700.0 * s()
	var marks: Array = g.foes.filter(func(f): return absf(f.p.x - g.pos.x) < far).map(func(f): return f.p)
	marks.shuffle()
	marks = marks.slice(0, 4)
	var near: Array = g.city.cols.filter(func(c): return not c.list.is_empty() and absf(c.x - g.pos.x) < far)
	for i in 6 - marks.size():
		if not near.is_empty():
			var c: Dictionary = near.pick_random()
			marks.append(Vector2(c.x, c.list[-1].y - 12))
	for i in marks.size():
		storm.append({"t": 0.08 * i, "p": marks[i]})

func jag(a: Vector2, z: Vector2, n: int) -> PackedVector2Array:
	var out := PackedVector2Array([a])
	var side := (z - a).orthogonal().normalized()
	for i in range(1, n):
		out.append(a.lerp(z, float(i) / n) + side * randf_range(-1, 1) * a.distance_to(z) * 0.09)
	out.append(z)
	return out

# ---------- Споры ----------
func spores(dt: float) -> void:
	var n: int = g.up("spore")
	spore_cd -= dt
	if n > 0 and spore_cd <= 0:
		spore_cd = 0.4
		var all := everyone()
		var got := 0
		for i in 3 if n >= 5 else 2 if n >= 3 else 1:
			var e := nearest(all, g.pos, 270.0 * s() * arms.area(), func(q): return q.o.hp <= 0 or q.o.has("rot"))
			if not e.is_empty():
				infect(e)
				got += 1
		if got > 0:
			spore_cd = (3.2 - 0.25 * n) * arms.quick()
			clouds.append({"p": g.pos, "r": 60.0 * s(), "l": 0.6})
			g.snd.play("steam", 400.0, 1.4)
	sick_cd -= dt
	if sick_cd > 0 or sick.is_empty():
		return
	sick_cd = 0.5
	var all := everyone()
	var mould: bool = arms.evolved("spore")
	for q in sick.duplicate():
		var o: Dictionary = q.o
		if o.hp > 0:
			ache(q, all, n, mould)
		if o.hp <= 0 or o.rot <= 0:
			sick.erase(q)
			if o.hp <= 0 and mould:
				puff(where(q), all)
			o.erase("rot")

func where(q: Dictionary) -> Vector2:
	return q.o.p + (Vector2(0, -8) if q.k == "foe" else Vector2.ZERO)

## Полсекунды болезни: слабеет, не нападает и бьёт ближайшего своего.
func ache(q: Dictionary, all: Array, n: int, mould: bool) -> void:
	var o: Dictionary = q.o
	o.rot -= 0.5
	if not o.has("champ"):
		match q.k:
			"hunter": o.rest = maxf(o.rest, 0.6)
			"beast":
				o.mode = "rest"
				o.mt = 0.6
			_: o.cd = maxf(o.cd, 0.7)
	var at := where(q)
	var guns: bool = q.k == "foe" and o.k in ["tank", "drone", "bunker"]
	var mate := nearest(all, at, (360.0 if guns else 150.0) * s(), func(e): return is_same(e.o, o) or e.o.hp <= 0 or e.o.has("rot"))
	if not mate.is_empty():
		var d: float = g.power() * (0.35 + 0.12 * n) * (3.0 if mould else 1.0)
		if guns:   # танк стреляет по своим
			g.shots.append({"p": at, "v": (mate.p - at).normalized() * arms.BULLET, "l": 0.8, "d": d, "mine": true, "arm": true, "to": mate.o})
		else:
			harm(mate, d)
			g.burst(mate.p, 2, ROT, 140)
		if mate.o.hp > 0 and randf() < 0.3 + 0.06 * n and sick.size() < 40:
			infect(mate)
	harm(q, g.power() * (0.25 + 0.12 * n))

func infect(e: Dictionary) -> void:
	e.o.rot = 5.0 * arms.longer()
	sick.append({"k": e.k, "o": e.o})
	g.burst(e.p, 5, ROT, 160)

func puff(p: Vector2, all: Array) -> void:
	var r: float = 120.0 * s() * arms.area()
	clouds.append({"p": p, "r": r, "l": 0.7})
	var left := 4
	for e in all:
		if left > 0 and e.o.hp > 0 and not e.o.has("rot") and e.p.distance_to(p) < r and sick.size() < 40:
			infect(e)
			left -= 1

## Огонь взрывает заражённых, и споры летят дальше.
func scorch(touch: Callable) -> void:
	for q in sick.duplicate():
		if q.o.hp > 0 and touch.call(where(q), 10.0):
			var at := where(q)
			sick.erase(q)
			q.o.erase("rot")
			blast(at, 78.0 * s() * arms.area(), g.power() * (1.0 + 0.3 * g.up("spore")), ROT)
			puff(at, everyone().filter(func(e): return not is_same(e.o, q.o)))

# ---------- Кладка ----------
func brood(dt: float) -> void:
	var n: int = maxi(1, g.up("brood"))
	var lays: bool = g.up("brood") > 0
	var swarm: bool = arms.evolved("brood")
	var most: int = 1 + n / 2 + g.extra()
	egg_cd -= dt
	if lays and egg_cd <= 0 and g.form.kids.size() + eggs.size() < most and not g.segs.is_empty():
		egg_cd = (6.0 - 0.6 * n) * arms.quick()
		var p: Vector2 = g.segs[-1]
		p.y = maxf(p.y, g.line_at(p.x) + 14)
		eggs.append({"p": p, "t": 1.6})
	for i in range(eggs.size() - 1, -1, -1):
		eggs[i].t -= dt
		if eggs[i].t <= 0:
			born(eggs[i].p, 22.0 * arms.longer())
			eggs.remove_at(i)
	for k in g.form.kids.duplicate():
		k.l -= dt
		k.w = (0.22 + 0.06 * n) * g.maws.kid_k()
		if swarm and not k.has("split") and k.l < k.full * 0.5:
			k.split = true
			if g.form.kids.size() < KIDS:
				born(k.p, k.full * 0.5)
				g.form.kids[-1].split = true
				g.burst(k.p, 10, GOLD, 240)
		if k.l <= 0:
			g.form.kids.erase(k)
			g.burst(k.p, 8, GOLD, 200)

func born(p: Vector2, l: float) -> void:
	var segs: Array = []
	for j in 5:
		segs.append(p)
	g.form.kids.append({"p": p, "v": Vector2.ZERO, "a": randf() * TAU, "segs": segs, "to": p, "cd": 0.0, "bite": 0.0, "w": 0.3, "l": l, "full": l})
	g.burst(p, 10, GOLD, 220)
	g.snd.play("eat", p.distance_to(g.pos), 1.5)

# ---------- Жерло ----------
const JET := 260.0   # высота струи

func jet_r() -> float:
	return (26.0 + 4.0 * g.up("vent")) * s() * arms.area()

func jet(x: float, wait: float) -> void:
	jets.append({"x": clampf(x, 40, g.right() - 40), "t": wait, "l": 0.45 * arms.longer(), "r": jet_r(), "hit": 0.0})

func vents(dt: float) -> void:
	var n: int = g.up("vent")
	jet_cd -= dt
	if n > 0 and jet_cd <= 0:
		jet_cd = (3.0 - 0.25 * n) * arms.quick()
		var far: float = 520.0 * s()
		var marks: Array = everyone().filter(func(e): return e.o.hp > 0 and absf(e.p.x - g.pos.x) < far and e.p.y < g.line_at(e.p.x) + 200).map(func(e): return e.p.x)
		marks.shuffle()
		var houses: Array = g.city.cols.filter(func(c): return not c.list.is_empty() and absf(c.x - g.pos.x) < far)
		for i in (3 if n >= 5 else 2 if n >= 3 else 1) + g.extra():
			if i < marks.size():
				jet(marks[i], 0.3 + 0.08 * i)
			elif not houses.is_empty():
				jet(houses.pick_random().x, 0.3 + 0.08 * i)
		if arms.evolved("vent") and not jets.is_empty():   # Извержение бежит по улице
			var from: float = jets[-1].x
			for k in range(1, 5):
				for side in [-1, 1]:
					jet(from + side * k * 95.0 * s(), 0.3 + 0.13 * k)
	for i in range(jets.size() - 1, -1, -1):
		var q: Dictionary = jets[i]
		q.t -= dt
		if q.t > 0:
			continue
		q.l -= dt
		q.hit -= dt
		if q.l <= 0:
			jets.remove_at(i)
			continue
		if q.hit <= 0:
			q.hit = 0.15
			var line: float = g.line_at(q.x)
			var d: float = g.power() * (0.9 + 0.3 * maxi(1, n))
			var touch := func(p: Vector2, pad: float) -> bool:
				return absf(p.x - q.x) < q.r + pad and p.y > line - JET * s() and p.y < line + 170
			arms.sweep(touch, d)
			arms.gather(touch)
			g.city.cut(Vector2(q.x - q.r, line - 20), Vector2(q.x + q.r, line - 20), JET * s() * 0.8, d, 0.12)
			g.shake = maxf(g.shake, 3)
			if q.l > 0.3:
				g.snd.play("steam", absf(q.x - g.pos.x), 0.8)

func draw_jets() -> void:
	for q in jets:
		var line: float = g.line_at(q.x)
		if q.t > 0:
			g.draw_line(Vector2(q.x, line + 150), Vector2(q.x, line), Color(FIRE, 0.45), q.r * 0.8)
			continue
		var h: float = JET * s() * clampf(q.l * 5.0, 0.2, 1.0)
		for k in 3:
			var w: float = q.r * (2.0 - 0.6 * k) + 4 * sin(g.now * 30 + k)
			g.draw_rect(Rect2(q.x - w / 2, line - h, w, h + 90), [Color(1.0, 0.4, 0.2, 0.55), Color(1.0, 0.62, 0.25, 0.75), Color(1.0, 0.9, 0.65, 0.9)][k])

# ---------- Жар ----------
func aura_r() -> float:
	return (74.0 + 13.0 * g.up("aura")) * s() * arms.area() * (1.35 if arms.evolved("aura") else 1.0)

func aura(dt: float) -> void:
	aura_cd -= dt
	if aura_cd > 0:
		return
	aura_cd = 0.25 * arms.quick()
	var r := aura_r()
	var d: float = g.power() * (0.3 + 0.12 * g.up("aura"))
	var touch := circle(g.pos, r)
	var dead: int = arms.sweep(touch, d)
	arms.gather(touch)
	if g.pos.y < g.line_at(g.pos.x) + r:
		g.city.bite(g.pos, r, d * 0.9, 0.8, 0.2)
	if dead > 0 and arms.evolved("aura"):
		g.mend(g.hp_max() * 0.012 * mini(dead, 4))

# ---------- отрисовка ----------
func draw_under(x0: float, x1: float) -> void:
	draw_jets()
	if g.up("aura") > 0:
		var r := aura_r()
		var hot := FIRE if arms.evolved("aura") else Color("#ffb347")
		for i in 3:
			g.draw_circle(g.pos, r * (1.0 - 0.22 * i) * (1.0 + 0.02 * sin(g.now * 7 + i)), Color(hot, 0.09))
		g.draw_arc(g.pos, r, 0, TAU, 56, Color(hot, 0.4 + 0.12 * sin(g.now * 6)), 3.0 * s())
	for q in mines:
		if q.p.x < x0 - 30 or q.p.x > x1 + 30:
			continue
		var k: float = (0.62 if q.small else 1.0) * s()
		g.draw_circle(q.p, 11.0 * k, INK)
		for i in 6:
			g.draw_circle(q.p + Vector2.from_angle(TAU * i / 6.0) * 11.0 * k, 2.8 * k, INK)
		g.draw_circle(q.p, 8.5 * k, Color("#6d7389"))
		g.draw_circle(q.p, 3.6 * k, RED if q.t <= 0 and sin(g.now * 9 + q.p.x) > 0 else Color("#5a2b45"))
	for q in eggs:
		g.part("cocoon", q.p, 24.0 * s(), 0.2 * sin(g.now * 18))

func draw() -> void:
	for w in waves:
		var k: float = w.r / w.max
		for i in 3:
			g.draw_arc(w.p, maxf(1.0, w.r - 14.0 * i * s()), 0, TAU, 72, Color(ICE, (0.75 - 0.22 * i) * (1.0 - k * 0.7)), (6.0 - 1.5 * i) * s())
	if g.up("laser") > 0:
		var w := laser_w()
		var beat: float = 1.0 + 0.15 * sin(g.now * 40)
		for b in beams():
			g.draw_line(b[0], b[1], Color(RED, 0.25), w * 2.6 * beat)
			g.draw_line(b[0], b[1], Color(RED, 0.85), w * 1.1 * beat)
			g.draw_line(b[0], b[1], Color(1.0, 0.92, 0.97, 0.95), w * 0.4)
	for b in bolts:
		var a := clampf(b.l * 6.0, 0, 1)
		if b.pts.size() > 1:
			g.draw_polyline(b.pts, Color(0.35, 0.65, 1.0, 0.45 * a), 11.0 * s())
			g.draw_polyline(b.pts, Color(0.92, 0.98, 1.0, a), 3.5 * s())
	if g.up("spark") > 0 and charge > 0.1:   # заряд виден искрами на теле
		for i in int(charge * 6):
			var q: Vector2 = g.segs[(int(g.now * 12) + i * 3) % g.segs.size()]
			g.draw_polyline(jag(q + Vector2(-9, -12) * s(), q + Vector2(9, 10) * s(), 3), Color(0.75, 0.93, 1.0, 0.8), 2.5 * s())
	for c in clouds:
		for i in 7:
			var a: float = TAU * i / 7.0 + g.now
			g.draw_circle(c.p + Vector2.from_angle(a) * c.r * 0.55, c.r * 0.45, Color(0.6, 0.9, 0.45, 0.28 * clampf(c.l * 3, 0, 1)))
	for q in sick:
		if q.o.hp > 0:
			for i in 2:
				g.draw_circle(where(q) + Vector2(9 * sin(g.now * 4 + i * 3), -16 - 6 * fmod(g.now + i * 0.5, 1.0)) * s(), 3.5 * s(), Color(ROT, 0.8))
