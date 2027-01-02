extends "res://scripts/hungry/boss.gd"
## Жаба, Болото. Прыгает по городу, бьёт языком и глотает дома. Шкура скользкая: зубы не держатся.
## Пока она жуёт проглоченный дом, пасть раскрыта, вот тогда её и грызть.

const INK := Color("#191b32")
const TONGUE := Color("#ff8fbf")
const CHEW := 8.5

var hops := 0
var tip := Vector2.ZERO   # кончик языка
var want := Vector2.ZERO
var prey := -1            # какой дом глотает
var air := false
var squash := 0.0

func title() -> String:
	return "Жаба"

func whom() -> String:
	return "Жабу"

func advice() -> String:
	return "грызи, пока она жуёт"

func omen() -> String:
	return "Трясина булькает: близко Жаба! Подлечись"

func state() -> String:
	return "жуёт, грызи!" if mode == "tired" else "шкура скользкая, жди, пока проглотит дом"

func wake(x: float) -> void:
	p = Vector2(x, g.line_at(x) - 500)
	v = Vector2.ZERO
	air = true
	hops = 0
	rise()
	layout()

func weak() -> Vector2:
	return p + Vector2(0, -66) * z

func tail() -> Vector2:
	return weak()

func mouth() -> Vector2:
	return p + Vector2(34.0 * (1.0 if g.pos.x > p.x else -1.0), -62) * z

func layout() -> void:
	segs = [weak(), p + Vector2(-62, -40) * z, p + Vector2(62, -40) * z, p + Vector2(0, -20) * z]

func step(dt: float) -> void:
	if not on:
		return
	reward()
	t -= dt
	cd -= dt
	sore -= dt
	hit -= dt
	squash = move_toward(squash, 0.0, dt * 2.5)
	if air:
		v.y += 1500 * dt
		p += v * dt
		p.x = clampf(p.x, 140, g.right() - 140)
		if p.y >= g.line_at(p.x) and v.y > 0:
			land()
	else:
		p.y = lerpf(p.y, g.line_at(p.x), minf(1.0, 10 * dt))
		match mode:
			"hunt":
				if t <= 0:
					if hops >= (2 if mad else 3):
						hops = 0
						gulp()
					elif hops == 1 and g.pos.distance_to(p) < 620 * z and randf() < 0.7:
						hops += 1
						mode = "mark"
						t = 0.7
						want = g.pos + g.vel * 0.25
						g.snd.play("alarm", 250.0, 1.3)
					else:
						hop()
			"mark":
				tip = mouth()
				if t <= 0:
					mode = "lick"
					t = 0.55
					g.snd.play("dash")
			"lick":
				tip = tip.move_toward(want, 2300 * dt) if t > 0.25 else tip.move_toward(mouth(), 2600 * dt)
				if cd <= 0 and touch_worm(tip, 26.0 * z, Tune.BOSS.rush * 0.8):
					cd = 0.9
					g.vel += (mouth() - g.pos).normalized() * 620
				if t <= 0:
					mode = "hunt"
					t = 0.7
			"gulp":
				tip = tip.move_toward(want, 1900 * dt)
				if t <= 0:
					if prey >= 0:
						g.city.collapse(prey, want)
					mode = "tired"
					t = CHEW
					g.hud.flash("Жаба подавилась домом: грызи!", GOLD)
					g.shake = 14
					g.snd.play("bigboom")
			"tired":
				if t <= 0:
					mode = "hunt"
					t = 0.6
					g.say(p + Vector2(0, -150) * z, "проглотила", RED, true)
	layout()

func hop() -> void:
	hops += 1
	air = true
	var far: float = clampf(g.pos.x + g.vel.x * 0.4 - p.x, -620, 620)
	v = Vector2(far / 1.0, -760)
	g.snd.play("breach", p.distance_to(g.pos))

func land() -> void:
	air = false
	p.y = g.line_at(p.x)
	squash = 1.0
	t = 0.75 if mad else 1.05
	g.shake = maxf(g.shake, 16)
	g.snd.play("bigboom", p.distance_to(g.pos))
	g.rings.append({"p": p, "l": 1.0, "r": 190.0 * z})
	g.burst(p, 20, g.map.ground[2], 380)
	# сотрясение достаёт и неглубоко под землёй
	for k in range(-1, g.segs.size()):
		var w: Vector2 = g.pos if k < 0 else g.segs[k]
		if absf(w.x - p.x) < 150 * z and w.y > p.y - 120 * z and w.y < p.y + 120:
			g.wound(Tune.BOSS.rush * 0.9, w, title(), p)
			break

## Языком срывает ближайший дом. Домов рядом нет — зевает: пасть всё равно открыта.
func gulp() -> void:
	prey = -1
	var bd: float = 700.0 * z
	want = mouth() + Vector2(0, -60)
	for c in g.city.cols:
		if c.list.size() > 1 and c.was < 4 and absf(c.x - p.x) < bd:
			bd = absf(c.x - p.x)
			prey = c.house
			want = Vector2(c.x, c.list[c.list.size() / 2].y)
	tip = mouth()
	mode = "gulp"
	t = 0.6

func bite(at: Vector2, r: float, d: float) -> void:
	if not on or sore > 0 or not segs.any(func(q): return q.distance_to(at) < r + 52 * z):
		return
	if mode == "tired":
		lose(d, 1.0, true)
		g.burst(at, 4, GOLD, 260)
	else:
		lose(d, 0.05)
		if shield_say < g.clock:
			shield_say = g.clock + 2.0
			g.say(at + Vector2(0, -30), "скользко", Color("#a6ed91"), true)

func draw() -> void:
	if not on:
		return
	var dir := 1.0 if g.pos.x > p.x else -1.0
	var open := mode == "tired"
	if open:
		g.draw_circle(weak(), (104 + 5 * sin(g.now * 8)) * z, Color(GOLD, 0.22))
	if mode == "mark":
		g.draw_line(mouth(), want, Color(RED, 0.3 + 0.25 * sin(g.now * 30)), 14)
		g.draw_arc(want, 30 * z, 0, TAU, 28, Color(RED, 0.8), 5)
	if mode in ["lick", "gulp"]:
		g.draw_line(mouth(), tip, INK, 26 * z)
		g.draw_line(mouth(), tip, TONGUE, 17 * z)
		g.draw_circle(tip, 21 * z, INK)
		g.draw_circle(tip, 16 * z, TONGUE)
	var k := 1.0 - 0.22 * squash + (0.06 * sin(g.now * 14) if open else 0.0)
	g.part("toad_open" if open or mode in ["lick", "gulp"] else "toad", p + Vector2(0, 8), 230 * z, 0.0, true, flare(Color(1.15, 1.1, 1.05) if open else Color.WHITE), Vector2(dir * (2.0 - k), k))
