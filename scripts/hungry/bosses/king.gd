extends "res://scripts/hungry/boss.gd"
## Царь-червь, Столица. Пока целы генераторы, его держит щит. Потом он дерётся твоим же оружием:
## берёт три самых сильных из твоей сборки. Тело и хвост — как у Матки, уязвим хвост.

const Kit := preload("res://scripts/hungry/kit.gd")
const INK := Color("#191b32")
const FIRE := Color("#ff9f43")
const MINT := Color("#a6ed91")
const ICE := Color("#a8e6f0")

var book: Array = []     # чем он дерётся
var page := 0
var cast_cd := 4.0
var spell := ""          # что колдует сейчас
var spell_t := 0.0
var tick := 0.0
var spots: Array = []    # опасные места: {p, r, t — до срабатывания, l, d, col, once}
var beam: Array = []     # [от, до, t — до удара, l]
var wave := {}
var shield := 0.0        # сколько ещё держится щит, даже если генераторы целы

func title() -> String:
	return "Царь-червь"

func whom() -> String:
	return "Царь-червя"

func advice() -> String:
	return "бей в хвост" if not shielded() else "съешь генераторы щита"

func omen() -> String:
	return "Столица замерла: выходит Царь-червь! Подлечись"

func state() -> String:
	if shielded():
		return "под щитом: съешь генераторы (%d)" % g.city.gens()
	if spell != "":
		return "бьёт твоим же оружием: " + Kit.WEAPONS[spell].n
	return super()

func shielded() -> bool:
	return g.city.gens() > 0 and shield > 0

func reset() -> void:
	super()
	book = []
	spots = []
	beam = []
	wave = {}
	spell = ""

func wake(x: float) -> void:
	super(x)
	top = Tune.BOSS.hp * g.num("boss_hp", 1.0) * 1.4
	hp = top
	spots = []
	beam = []
	wave = {}
	spell = ""
	cast_cd = 4.0
	shield = 35.0
	page = 0
	book = g.arms.weapons()
	book.sort_custom(func(a, b): return g.up(a) + (3 if g.arms.evolved(a) else 0) > g.up(b) + (3 if g.arms.evolved(b) else 0))
	book = book.slice(0, 3)

func weak() -> Vector2:
	if shielded():
		var best := tail()
		var bd := 1e9
		for c in g.city.cols:
			if c.was == 4 and not c.list.is_empty() and absf(c.x - g.pos.x) < bd:
				bd = absf(c.x - g.pos.x)
				best = Vector2(c.x, c.list[0].y - 10)
		return best
	return tail()

func bite(at: Vector2, r: float, d: float) -> void:
	if on and shielded():
		if segs.any(func(q): return q.distance_to(at) < r + 18 * z):
			g.shield_hit(at)
		return
	super(at, r, d)

func step(dt: float) -> void:
	super(dt)
	if not on:
		return
	if shielded():
		shield -= dt
		if shield <= 0:
			g.hud.flash("Генераторы перегорели: щит упал!", GOLD)
			g.snd.play("bigboom")
	cast_cd -= dt
	if spell == "" and cast_cd <= 0 and not book.is_empty() and mode != "tired":
		spell = book[page % book.size()]
		page += 1
		spell_t = 3.0
		tick = 0.0
		start(spell)
		g.say(p + Vector2(0, -80), Kit.WEAPONS[spell].n + "!", RED, true)
		g.snd.play("alarm", 300.0, 1.2)
	if spell != "":
		spell_t -= dt
		tick -= dt
		if tick <= 0:
			tick = 0.2
			go_on(spell)
		if spell_t <= 0:
			spell = ""
			cast_cd = 2.4 if mad else 3.4
	hazards(dt)

func spot(at: Vector2, r: float, wait: float, l: float, d: float, col: Color, once := false) -> void:
	spots.append({"p": at, "r": r, "t": wait, "l": l, "d": d, "col": col, "once": once})
	if spots.size() > 40:
		spots.pop_front()

func start(k: String) -> void:
	match k:
		"mine":
			for i in 6:
				spot(g.pos + g.vel * 0.25 * i + Vector2(randf_range(-90, 90), randf_range(-70, 70)), 72, 1.0 + 0.15 * i, 0.15, Tune.BOSS.bite * 1.4, FIRE, true)
		"vent":
			for i in 7:
				spot(Vector2(g.pos.x + (i - 3) * 110, g.pos.y + randf_range(-40, 40)), 62, 0.9 + 0.1 * absi(i - 3), 0.15, Tune.BOSS.bite * 1.3, FIRE, true)
		"sonar":
			wave = {"r": 30.0, "done": false}
		"spark":
			for i in [0, 3, 6]:
				if i < g.segs.size():
					spot(g.segs[i], 62, 0.8, 0.15, Tune.BOSS.bite * 1.4, ICE, true)
		"laser":
			beam = [0.8, 1.6]
		"tongue":
			beam = [0.55, 0.25, g.pos]
		"brood":
			for i in 2:
				g.wrath.hatch(p.x + 90 * (i * 2 - 1))

func go_on(k: String) -> void:
	match k:
		"thorn":
			for i in range(0, segs.size(), 2):
				if touch_worm(segs[i], 26.0 * z, Tune.BOSS.bite):
					break
		"slime":
			spot(tail(), 34, 0.4, 4.0, Tune.BOSS.bite * 0.7, MINT)
		"spore":
			if int(spell_t * 5) % 5 == 0:
				spot(g.pos + g.vel * 0.3, 105, 0.9, 2.6, Tune.BOSS.bite * 0.7, MINT)
		"flame":
			for i in 3:
				g.shots.append({"p": p, "v": Vector2.from_angle((g.pos - p).angle() + randf_range(-0.3, 0.3)) * 420, "l": 0.75, "d": Tune.BOSS.spit, "by": title(), "mine": false, "king": FIRE})
		"turret":
			g.shots.append({"p": segs[randi() % segs.size()], "v": Vector2.ZERO, "l": 1.8, "d": Tune.BOSS.spit, "by": title(), "mine": false, "king": RED})
			g.shots[-1].v = (g.pos + g.vel * 0.25 - g.shots[-1].p).normalized() * 430
			g.snd.play("gun", p.distance_to(g.pos))
		"aura":
			touch_worm(p, 135.0, Tune.BOSS.bite * 0.8)

func hazards(dt: float) -> void:
	for i in range(spots.size() - 1, -1, -1):
		var q: Dictionary = spots[i]
		q.t -= dt
		if q.t > 0:
			continue
		if q.once and q.l == 0.15:
			g.rings.append({"p": q.p, "l": 0.8, "r": q.r})
			g.burst(q.p, 10, q.col, 300)
			g.snd.play("boom", q.p.distance_to(g.pos))
			touch_worm(q.p, q.r - 8, q.d)
		elif not q.once:
			touch_worm(q.p, q.r - 10, q.d)
		q.l -= dt
		if q.l <= 0:
			spots.remove_at(i)
	if not wave.is_empty():
		wave.r += 560 * dt
		if not wave.done and absf(g.pos.distance_to(p) - wave.r) < 24:
			wave.done = true
			g.wound(Tune.BOSS.bite * 1.2, g.pos, title(), p)
		if wave.r > 430:
			wave = {}
	if beam.size() > 1:
		if beam[0] > 0:
			beam[0] -= dt
		else:
			beam[1] -= dt
			var a: Vector2 = p
			var z: Vector2 = tail() if beam.size() == 2 else beam[2]
			for i in range(-1, g.segs.size()):
				var q: Vector2 = g.pos if i < 0 else g.segs[i]
				if Geometry2D.get_closest_point_to_segment(q, a, z).distance_to(q) < 14 + 10 * g.size():
					g.wound(Tune.BOSS.bite, q, title(), a)
					if beam.size() == 3:   # Язык тащит к пасти
						g.vel += (p - g.pos).normalized() * 380
					break
			if beam[1] <= 0:
				beam = []

func draw() -> void:
	if not on:
		return
	for q in spots:
		if q.t > 0:
			g.draw_circle(q.p, q.r, Color(q.col, 0.12))
			g.draw_arc(q.p, q.r, 0, TAU, 36, Color(q.col, 0.5 + 0.4 * sin(g.now * 22)), 4)
		else:
			g.draw_circle(q.p, q.r * (0.95 + 0.05 * sin(g.now * 9 + q.p.x)), Color(q.col, 0.4 * clampf(q.l, 0, 1) + 0.1))
	if spell == "aura":
		g.draw_circle(p, 135 + 5 * sin(g.now * 12), Color(FIRE, 0.25))
		g.draw_arc(p, 135, 0, TAU, 44, Color(FIRE, 0.8), 5)
	if not wave.is_empty():
		g.draw_arc(p, wave.r, 0, TAU, 56, Color(ICE, 0.9), 8)
	if beam.size() > 1:
		var z: Vector2 = tail() if beam.size() == 2 else beam[2]
		var hot: bool = beam[0] <= 0
		var col := RED if beam.size() == 2 else Color("#ffb3d1")
		g.draw_line(p, z, Color(col, 0.9 if hot else 0.25 + 0.2 * sin(g.now * 30)), 16 if hot else 6)
		if hot:
			g.draw_line(p, z, Color.WHITE, 5)
	super()
	if spell == "thorn":
		for i in range(0, segs.size(), 2):
			for s in [-1, 1]:
				var n: Vector2 = ((p if i == 0 else segs[i - 1]) - segs[i]).normalized().orthogonal() * s
				g.draw_colored_polygon(PackedVector2Array([segs[i] + n * 44 * z, segs[i] + (n * 14 + n.orthogonal() * 8) * z, segs[i] + (n * 14 - n.orthogonal() * 8) * z]), Color("#f1f0e8"))
	if shielded():
		g.draw_arc(p, 78 * z, 0, TAU, 40, Color(ICE, 0.7 + 0.2 * sin(g.now * 6)), 6)
		for i in range(0, segs.size(), 3):
			g.draw_arc(segs[i], 44 * z, 0, TAU, 24, Color(ICE, 0.35), 3)
