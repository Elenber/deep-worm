extends "res://scripts/hungry/boss.gd"
## Мамонт, Ледник. Весь в ледяной броне, несётся по улице и засыпает снегом. Лёд под ним тонкий:
## покрутись прямо под брюхом, и он провалится. Пока выбирается, брони нет.

const INK := Color("#191b32")
const ICE := Color("#a8e6f0")
const NEED := 2.0        # столько секунд надо прокрутиться под ним
const STUCK := 9.0

var thin := 0.0          # насколько подточен лёд, 0..1
var dir := 1.0
var legs := 0.0
var sunk := 0.0

func title() -> String:
	return "Мамонт"

func whom() -> String:
	return "Мамонта"

func advice() -> String:
	return "подточи лёд прямо под ним"

func omen() -> String:
	return "Лёд трещит: близко Мамонт! Подлечись"

func state() -> String:
	return "провалился, грызи!" if mode == "tired" else "броня изо льда, крутись под брюхом: %d%%" % int(thin * 100)

func wake(x: float) -> void:
	p = Vector2(x, g.line_at(x))
	thin = 0.0
	sunk = 0.0
	rise()
	layout()

func weak() -> Vector2:
	return p + Vector2(0, -80 * z + sunk) if mode == "tired" else p + Vector2(0, 74)

func tail() -> Vector2:
	return weak()

func layout() -> void:
	var at := p + Vector2(0, sunk)
	segs = [at + Vector2(0, -90) * z, at + Vector2(-78, -60) * z, at + Vector2(78, -60) * z, at + Vector2(0, -24) * z]

func step(dt: float) -> void:
	if not on:
		return
	reward()
	t -= dt
	cd -= dt
	sore -= dt
	hit -= dt
	sunk = lerpf(sunk, 62.0 * z if mode == "tired" else 0.0, 1.0 - exp(-5.0 * dt))
	match mode:
		"tired":
			if t <= 0:
				mode = "hunt"
				t = 1.5
				thin = 0.0
				g.shake = 14
				g.hud.flash("Мамонт выбрался и снова обледенел", RED)
				g.snd.play("bigboom")
		"hunt":
			var d: float = g.pos.x - p.x
			if absf(d) > 50:
				dir = signf(d)
				p.x += dir * (120.0 if mad else 92.0) * dt
				legs += dt * 6
			if t <= 0:
				mode = ["mark", "mark", "snow"].pick_random()
				t = 0.9
				g.snd.play("alarm", 250.0, 0.6)
		"mark":
			if t <= 0:
				mode = "rush"
				t = 1.5 if mad else 1.25
				g.snd.play("dash")
		"rush":
			p.x += dir * (760.0 if mad else 640.0) * dt
			legs += dt * 22
			g.shake = maxf(g.shake, 4)
			if randf() < 0.5:
				g.burst(p, 2, ICE, 260)
			if t <= 0:
				mode = "hunt"
				t = randf_range(2.4, 3.4) * (0.75 if mad else 1.0)
		"snow":
			if t <= 0:
				blow()
				mode = "hunt"
				t = randf_range(2.2, 3.2)
	p.x = clampf(p.x, 170, g.right() - 170)
	p.y = lerpf(p.y, g.line_at(p.x), minf(1.0, 9 * dt))
	if mode != "tired":
		# подтачивает голова червя, пока она прямо под брюхом
		if absf(g.pos.x - p.x) < 130 * z and g.pos.y > p.y - 10 and g.pos.y < p.y + 190:
			thin += dt / NEED * (1.5 if g.was_boost else 1.0)
			if randf() < 0.4:
				g.burst(Vector2(g.pos.x, p.y), 1, ICE, 200)
		else:
			thin = maxf(0.0, thin - dt * 0.12)
		if thin >= 1.0:
			fall()
		if cd <= 0:
			for q in [Vector2(104 * dir, -40), Vector2(0, -14), Vector2(-60 * dir, -14)]:
				if touch_worm(p + q * z, 30.0 * z, Tune.BOSS.rush if mode == "rush" else Tune.BOSS.bite):
					cd = 1.1
					break
	layout()

func fall() -> void:
	mode = "tired"
	t = STUCK
	g.hud.flash("Лёд проломился: грызи Мамонта!", GOLD)
	g.rings.append({"p": p, "l": 1.3, "r": 260.0 * z})
	g.burst(p, 34, ICE, 480)
	g.shake = 20
	g.snd.play("bigboom", 0.0, 1.3)

func blow() -> void:
	g.snd.play("steam", p.distance_to(g.pos), 0.7)
	for i in 12 if mad else 9:
		var from := p + Vector2(110 * dir, -150) * z
		var far: float = clampf(g.pos.x + randf_range(-220, 220) - from.x, -900, 900)
		g.shots.append({"p": from, "v": Vector2(far / 1.4, randf_range(-520, -400)), "l": 3.0, "d": Tune.BOSS.spit, "by": title(), "mine": false, "g": 620.0, "chill": true, "king": Color("#e6f4fb"), "deep": true})

func bite(at: Vector2, r: float, d: float) -> void:
	if not on or sore > 0 or not segs.any(func(q): return q.distance_to(at) < r + 50 * z):
		return
	if mode == "tired":
		lose(d, 1.0, true)
		g.burst(at, 4, GOLD, 260)
	else:
		lose(d, 0.05)
		g.burst(at, 1, ICE, 180)

func draw() -> void:
	if not on:
		return
	var open := mode == "tired"
	if not open and thin > 0.02:   # трещины во льду
		for i in 7:
			var a := PI * (i + 0.5) / 7.0
			var far: float = 40 + 120 * thin * z
			g.draw_polyline(PackedVector2Array([p, p + Vector2.from_angle(a + 0.15) * far * 0.5, p + Vector2.from_angle(a) * far]), Color(1, 1, 1, 0.9), 5)
		bar(p + Vector2(0, 30), 120 * z, thin, ICE)
	if open:
		g.draw_circle(p + Vector2(0, -80 * z + sunk), (130 + 6 * sin(g.now * 8)) * z, Color(GOLD, 0.2))
	if mode == "mark":
		g.draw_line(p + Vector2(0, -50 * z), p + Vector2(dir * 900, -50 * z), Color(RED, 0.25 + 0.2 * sin(g.now * 30)), 40)
	var bob: float = 4 * absf(sin(legs)) * z
	g.part("mammoth", p + Vector2(0, 6 - bob + sunk), 290 * z, (0.05 * sin(legs) if not open else 0.12 * sin(g.now * 7)), true, flare(Color(1.2, 1.05, 1.0)) if open else Color(0.95, 1.1, 1.2), Vector2(dir, 1))
