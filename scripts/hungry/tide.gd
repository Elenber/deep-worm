extends RefCounted
## Прилив и отлив опасности: налёт гонит червя под землю, толчок — наверх.
## Здесь же все удары с предупреждением: снаряд, трещина, глубинная бомба.

const Tune := preload("res://scripts/hungry/tune.gd")
const RED := Color("#ed629f")
const FIRE := Color("#ff9f43")
const ORDER := ["", "raid", "", "quake"]

var g
var phase := ""          # "" — затишье, raid — налёт, quake — толчок
var left := 0.0
var at := 0
var cd := 0.0
var under := 0.0         # сколько червь не показывается наверху
var hits: Array = []     # {k: shell | crack | charge, p, r, t, full}

func _init(game) -> void:
	g = game

func reset() -> void:
	at = 0
	phase = ""
	left = Tune.TIDE.first
	cd = 0.0
	under = 0.0
	hits = []

func step(dt: float) -> void:
	if g.map.has("calm"):
		return
	left -= dt
	if left <= 0:
		turn()
	cd -= dt
	under = 0.0 if g.air else under + dt
	if cd <= 0:
		cd = maxf(0.34, 0.8 - g.town_time / 2000.0)
		var ahead: float = g.pos.x + g.vel.x * randf_range(0.3, 1.0)
		if phase == "raid":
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
	at = (at + 1) % ORDER.size()
	phase = ORDER[at]
	left = {"raid": Tune.TIDE.raid, "quake": Tune.TIDE.quake}.get(phase, Tune.TIDE.rest)
	cd = 1.2
	g.rec.note("tide", {"k": phase})
	if phase == "raid":
		g.hud.flash("Налёт! Ныряй: самородки вдвое сытнее", RED)
		g.snd.play("alarm")
	elif phase == "quake":
		g.hud.flash("Толчок! Наверх: дома трещат", FIRE)
		g.shake = 18
		g.snd.play("bigboom")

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
	return {"raid": "Налёт: прячься внизу · %d", "quake": "Толчок: выбирайся наверх · %d"}[phase] % ceili(left) if phase != "" else ""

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
