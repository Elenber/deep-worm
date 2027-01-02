extends "res://scripts/hungry/boss.gd"
## Панцирник, Пепельная крепость. Ходячая крепость: снизу и с боков броня, уязвим люк на спине.
## Взлети на гейзере и упади сверху. Или замани его самого на гейзер: перевернётся и откроет брюхо.

const INK := Color("#191b32")
const FIRE := Color("#ff9f43")
const HIGH := 150.0      # высота спины над землёй
const OPEN := 8.0

var quakes: Array = []   # волны топота: {x, dir, l}
var flip_cd := 8.0
var legs := 0.0

func title() -> String:
	return "Панцирник"

func whom() -> String:
	return "Панцирника"

func advice() -> String:
	return "падай ему на спину"

func omen() -> String:
	return "Тяжёлые шаги: близко Панцирник! Подлечись"

func state() -> String:
	return "перевернулся, грызи!" if mode == "tired" else "снизу броня, бей сверху или замани на гейзер" if not g.vents.list.is_empty() else "снизу броня, бей сверху"

func reset() -> void:
	super()
	quakes = []

func wake(x: float) -> void:
	p = Vector2(x, g.line_at(x))
	quakes = []
	flip_cd = 8.0
	rise()
	layout()

func back() -> Vector2:
	return p + Vector2(0, -HIGH) * z

func weak() -> Vector2:
	return p + Vector2(0, -70) * z if mode == "tired" else back()

func tail() -> Vector2:
	return weak()

func layout() -> void:
	segs = [back(), p + Vector2(-96, -60) * z, p + Vector2(96, -60) * z, p + Vector2(-50, -20) * z, p + Vector2(50, -20) * z, p + Vector2(0, -70) * z]

func step(dt: float) -> void:
	if not on:
		return
	reward()
	t -= dt
	cd -= dt
	sore -= dt
	hit -= dt
	flip_cd -= dt
	stamp(dt)
	match mode:
		"tired":
			if t <= 0:
				mode = "hunt"
				t = 2.0
				flip_cd = 14.0
				g.shake = 12
				g.snd.play("boom")
		"hunt":
			var d: float = g.pos.x - p.x
			if absf(d) > 60:
				p.x += signf(d) * (115.0 if mad else 88.0) * dt
				legs += dt * 7
			if t <= 0:
				mode = ["stomp", "stomp", "mortar"].pick_random()
				t = 0.85
				g.snd.play("alarm", 300.0, 0.7)
		"stomp":
			if t <= 0:
				for side in [-1, 1]:
					quakes.append({"x": p.x + side * 90 * z, "dir": side, "l": 1.9})
				g.shake = 18
				g.snd.play("bigboom", p.distance_to(g.pos))
				mode = "hunt"
				t = randf_range(2.2, 3.2) * (0.7 if mad else 1.0)
		"mortar":
			if t <= 0:
				shell()
				mode = "hunt"
				t = randf_range(2.4, 3.4) * (0.7 if mad else 1.0)
	p.x = clampf(p.x, 160, g.right() - 160)
	p.y = lerpf(p.y, g.line_at(p.x), minf(1.0, 8 * dt))
	if mode != "tired" and flip_cd <= 0:
		for w in g.vents.list:
			if absf(w.x - p.x) < 60 * z and g.vents.phase(w) >= g.vents.BLAST:
				topple("Гейзер перевернул Панцирника: грызи!")
				break
	if g.vents.list.is_empty() and mode == "hunt" and flip_cd < -4.0:   # гейзеров нет — оступится сам
		topple("Панцирник оступился: грызи!")
	layout()
	if cd <= 0 and mode != "tired":
		for q in [Vector2(-96, -14), Vector2(96, -14)]:   # давит лапами
			if touch_worm(p + q * z, 20.0 * z, Tune.BOSS.bite):
				cd = 1.1
				break

func topple(say := "Панцирник перевернулся: грызи!") -> void:
	mode = "tired"
	t = OPEN
	g.hud.flash(say, GOLD)
	g.burst(p, 30, FIRE, 460)
	g.shake = 20
	g.snd.play("bigboom")

func shell() -> void:
	for i in 6 if not mad else 9:
		var from := back() + Vector2(randf_range(-50, 50), 0)
		var far: float = clampf(g.pos.x + randf_range(-140, 140) - from.x, -900, 900)
		g.shots.append({"p": from, "v": Vector2(far / 1.5, randf_range(-560, -470)), "l": 3.0, "d": Tune.BOSS.spit * 1.3, "by": title(), "mine": false, "g": 620.0})
	g.snd.play("flak", p.distance_to(g.pos))

## Топот бежит по поверхности в обе стороны: уйди глубже или взлети.
func stamp(dt: float) -> void:
	for i in range(quakes.size() - 1, -1, -1):
		var q: Dictionary = quakes[i]
		q.l -= dt
		q.x += q.dir * 470 * dt
		if q.l <= 0 or q.x < 20 or q.x > g.right() - 20:
			quakes.remove_at(i)
			continue
		var line: float = g.line_at(q.x)
		if randf() < 0.6:
			g.burst(Vector2(q.x, line), 1, FIRE, 200)
		for k in range(-1, g.segs.size()):
			var w: Vector2 = g.pos if k < 0 else g.segs[k]
			if absf(w.x - q.x) < 20 and w.y > line - 46 and w.y < line + 110:
				g.wound(Tune.BOSS.rush * 0.9, w, title(), Vector2(q.x - q.dir * 60, line))
				q.l = minf(q.l, 0.25)
				break

func bite(at: Vector2, r: float, d: float) -> void:
	if not on or sore > 0:
		return
	if mode == "tired":
		if segs.any(func(q): return q.distance_to(at) < r + 50 * z):
			lose(d, 1.0, true)
			g.burst(at, 4, GOLD, 260)
		return
	if at.distance_to(back()) < r + 62 * z and at.y < p.y - 95 * z:
		lose(d, 1.0)
		g.burst(back(), 4, GOLD, 260)
	elif segs.any(func(q): return q.distance_to(at) < r + 40 * z):
		lose(d, 0.04)
		g.burst(at, 1, Color("#a7aecf"), 160)
		if shield_say < g.clock:
			shield_say = g.clock + 2.0
			g.say(at + Vector2(0, -30), "броня", Color("#a7aecf"), true)

func draw() -> void:
	if not on:
		return
	for q in quakes:
		var line: float = g.line_at(q.x)
		for k in 4:
			var h: float = (46 - 9 * k) * (0.7 + 0.3 * sin(g.now * 25 + k))
			g.draw_rect(Rect2(q.x - q.dir * k * 17 - 7, line - h, 14, h), Color(FIRE, 0.85 - 0.17 * k))
	var open := mode == "tired"
	var tint := flare(Color(1.25, 1.1, 1.05))
	var body := p + Vector2(0, -20 + 4 * sin(legs * 2)) * z
	if open:
		g.draw_circle(p + Vector2(0, -70) * z, (120 + 6 * sin(g.now * 8)) * z, Color(GOLD, 0.2))
	elif mode == "hunt" or mode == "stomp" or mode == "mortar":
		g.draw_arc(back() + Vector2(0, 8), (46 + 4 * sin(g.now * 7)) * z, PI, TAU, 24, Color(GOLD, 0.8), 6)
	var lift: float = 26.0 * z * (0.85 - t) if mode == "stomp" else 0.0
	for i in 6:   # лапы
		var side := -1.0 if i < 3 else 1.0
		var k := i % 3
		var hip := body + Vector2(side * (40 + 26 * k), -18) * z
		var foot := p + Vector2(side * (76 + 34 * k) + 10 * sin(legs + i * 2.1), -maxf(0.0, 12 * sin(legs + i * 2.1))) * z - Vector2(0, lift)
		if open:
			foot = hip + Vector2(side * 30, -110 + 10 * sin(g.now * 9 + i)) * z
		var knee := (hip + foot) / 2 + Vector2(side * 14, -26) * z
		g.draw_polyline(PackedVector2Array([hip, knee, foot]), INK, 20 * z)
		g.draw_polyline(PackedVector2Array([hip, knee, foot]), Color("#5b6178"), 12 * z)
	g.part("base_elite", body + Vector2(0, (-45 if open else -62) * z - lift), 260 * z, PI if open else 0.0, false, tint)
	if not open:
		g.part("queen_weak", back() + Vector2(0, 14 - lift), 62 * z, 0, false, tint)
