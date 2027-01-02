extends RefCounted
## Повороты захода: налёт гонит червя под землю, толчок — наверх, рой зовёт в воздух, жила — вглубь.
## Первый круг всегда один и тот же, дальше порядок и паузы случайные.
## Здесь же все удары с предупреждением: снаряд, трещина, глубинная бомба.

const Tune := preload("res://scripts/hungry/tune.gd")
const RED := Color("#ed629f")
const FIRE := Color("#ff9f43")
const GOLD := Color("#ffd58a")
const ORDER := ["raid", "swarm", "quake", "vein"]

var g
var phase := ""          # "" — затишье, raid — налёт, quake — толчок, swarm — рой, vein — жила
var left := 0.0
var queue: Array = []    # что ещё будет в этом круге
var last := ""
var cd := 0.0
var under := 0.0         # сколько червь не показывается наверху
var hits: Array = []     # {k: shell | crack | charge, p, r, t, full}

func _init(game) -> void:
	g = game

func reset() -> void:
	queue = ORDER.duplicate()
	last = ""
	phase = ""
	left = Tune.TIDE.first
	cd = 0.0
	under = 0.0
	hits = []

func step(dt: float) -> void:
	if g.map.has("calm"):
		return
	if not g.classic and (g.boss.on or g.lands.on("arena")):   # с боссом один на один: налёты и толчки ждут
		if phase != "":
			turn()
		left = maxf(left, 8.0)
		under = 0.0
		hits = []
		return
	left -= dt
	if left <= 0:
		turn()
	cd -= dt
	under = 0.0 if g.air else under + dt
	g.foes = g.foes.filter(func(f): return not f.has("fly") or absf(f.p.x - g.pos.x) < 2600)
	if phase == "vein" and gold().is_empty():
		g.learn(g.need() * g.num("gold", Tune.TIDE.gold))
		g.hud.flash("Жила съедена!", GOLD)
		g.snd.play("unlock")
		turn()
	if cd <= 0:
		cd = maxf(0.34, 0.8 - g.town_time / 2000.0)
		var ahead: float = g.pos.x + g.vel.x * randf_range(0.3, 1.0)
		if phase == "swarm":
			cd = 0.5
			bee()
		elif phase == "raid":
			mark("shell", Vector2(ahead + randf_range(-160, 160), 0), 85.0, 1.0)
		elif phase == "quake" and not g.air:
			mark("crack", Vector2(ahead + randf_range(-60, 60), 0), 42.0, 1.05)
		elif phase == "" and under > Tune.TIDE.hide and g.wrath.anger >= 1:
			cd = 1.5
			if under - dt * 2 - 1.6 < Tune.TIDE.hide:
				g.hud.flash("Глубинные бомбы! Засиделся", RED)
			mark("charge", g.pos + g.vel * randf_range(0.4, 1.0), 120.0, 1.1)
	for i in range(hits.size() - 1, -1, -1):
		hits[i].t -= dt
		if hits[i].t <= 0:
			var h: Dictionary = hits[i]
			hits.remove_at(i)
			land(h)

func turn() -> void:
	if phase != "":
		if phase == "vein":   # не успел — остыла
			g.deep.gems = g.deep.gems.filter(func(q): return not q.has("vein"))
		phase = ""
		left = randf_range(Tune.TIDE.rest[0], Tune.TIDE.rest[1])
	else:
		if queue.is_empty():
			queue = ORDER.duplicate()
			queue.shuffle()
			if queue[0] == last:
				queue.push_back(queue.pop_front())
		phase = queue.pop_front()
		last = phase
		left = Tune.TIDE[phase]
	cd = 1.2
	g.rec.note("tide", {"k": phase})
	if phase == "raid":
		g.hud.flash("Налёт! Ныряй: самородки вдвое сытнее", RED)
		g.snd.play("alarm")
	elif phase == "quake":
		g.hud.flash("Толчок! Наверх: дома трещат", FIRE)
		g.shake = 18
		g.snd.play("bigboom")
	elif phase == "swarm":
		g.hud.flash("Рой! Каждый дрон возвращает рывок", GOLD)
		g.snd.play("alarm")
	elif phase == "vein":
		lay()
		g.hud.flash("Золотая жила! Съешь, пока не остыла", GOLD)
		g.snd.play("unlock")

## Дрон роя: летит над городом насквозь и не стреляет.
func bee() -> void:
	var dir := 1.0 if randf() < 0.5 else -1.0
	var x: float = g.pos.x - dir * (640.0 / g.cam.zoom.x + 80.0)
	g.add_foe("drone", x, g.line_at(x) - randf_range(70, 270) * sqrt(g.size()))
	g.foes[-1].fly = dir

## Жила: цепочка самородков волной, начинается недалеко впереди.
func lay() -> void:
	var dir: float = signf(g.vel.x) if absf(g.vel.x) > 20 else 1.0
	if g.pos.x + dir * 1300 < 150 or g.pos.x + dir * 1300 > g.right() - 150:
		dir = -dir
	for i in 11:
		var x: float = clampf(g.pos.x + dir * (320 + i * 85), 80, g.right() - 80)
		var p := Vector2(x, g.line_at(x) + 330 + 120 * sin(i * 0.75))
		if not g.deep.lava.any(func(v): return v.p.distance_to(p) < v.r + 60):
			g.deep.gems.append({"p": p, "k": "ore", "cave": {}, "vein": true})

func gold() -> Array:
	return g.deep.gems.filter(func(q): return q.has("vein"))

## Куда ведёт поворот: ближний самородок жилы.
func goal():
	var best = null
	for q in gold():
		if best == null or q.p.distance_to(g.pos) < best.distance_to(g.pos):
			best = q.p
	return best

func color() -> Color:
	return {"raid": RED, "quake": FIRE}.get(phase, GOLD)

func mark(k: String, p: Vector2, r: float, t: float) -> void:
	p.x = clampf(p.x, 40, g.right() - 40)
	if k == "shell":
		p.y = g.line_at(p.x)
	hits.append({"k": k, "p": p, "r": r, "t": t, "full": t})

func inside(h: Dictionary, q: Vector2) -> bool:
	if h.k == "crack":
		return absf(q.x - h.p.x) < h.r + 6 * g.size() and q.y > g.line_at(h.p.x)
	return q.distance_to(h.p) < h.r + 8 * g.size()

func land(h: Dictionary) -> void:
	var body: Array = [g.pos] + g.segs.slice(0, 5)
	if body.any(func(q): return inside(h, q)):
		g.wound(Tune.TIDE[h.k] / sqrt(g.wrath.hard()), g.pos, {"shell": "снаряды", "crack": "толчки", "charge": "глубинные бомбы"}[h.k])
	if h.k == "shell":
		g.city.bite(h.p, h.r * 0.7, 3.0, 0.0, 0.1)
	elif h.k == "crack":
		h.t = 0.3
		g.rings.append({"p": Vector2(h.p.x, g.line_at(h.p.x)), "l": 1.0, "r": 90.0})
		g.burst(Vector2(h.p.x, clampf(g.pos.y, g.line_at(h.p.x), g.WH)), 14, FIRE, 420)
	g.burst(h.p if h.k != "crack" else Vector2(h.p.x, g.line_at(h.p.x)), 16, FIRE, 380)
	g.shake = maxf(g.shake, 6)
	g.snd.play("boom", absf(h.p.x - g.pos.x))

## Во время толчка дома держатся хуже.
func soft() -> float:
	return Tune.TIDE.soft if phase == "quake" else 1.0

func label() -> String:
	return {"raid": "Налёт: прячься внизу · %d", "quake": "Толчок: выбирайся наверх · %d", "swarm": "Рой: лови дронов рывками · %d", "vein": "Золотая жила внизу · %d"}[phase] % ceili(left) if phase != "" else ""

func draw() -> void:
	for h in hits:
		var k: float = 1.0 - h.t / h.full
		var c := Color(FIRE if h.k == "crack" else RED, 0.2 + 0.35 * k)
		if h.k == "crack":
			var top: float = g.line_at(h.p.x)
			g.draw_rect(Rect2(h.p.x - h.r, top, h.r * 2, g.WH - top), Color(c, 0.1 + 0.35 * k * k))
			g.draw_rect(Rect2(h.p.x - h.r * k, top, h.r * 2 * k, g.WH - top), Color(c, 0.35))
		else:
			g.draw_circle(h.p, h.r, Color(c, 0.18))
			g.draw_circle(h.p, h.r * k, c)
			g.draw_arc(h.p, h.r, 0, TAU, 40, Color(c, 0.9), 4)
			if h.k == "shell":
				# снаряд виден в полёте
				var q: Vector2 = h.p + Vector2(120, -900) * (h.t / h.full)
				g.draw_line(q, q + Vector2(8, -60), Color(FIRE, 0.6), 7)
				g.draw_circle(q, 11, Color("#191b32"))
				g.draw_circle(q, 8, FIRE)
