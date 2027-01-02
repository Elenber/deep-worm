extends "res://scripts/hungry/boss.gd"
## Магмовый змей, Вулкан. Раскалён добела: не укусить, а за ним остаются лужи огня.
## Выпрыгивает из земли и падает остывать. Пока он тёмный, его можно грызть с любого места.

const FIRE := Color("#ff9f43")
const COOL := 9.0
const LONG := 15

var spill_cd := 0.0
var leap_cd := 7.0
var flying := false
var heat := 1.0

func title() -> String:
	return "Магмовый змей"

func whom() -> String:
	return "Магмового змея"

func advice() -> String:
	return "жди, пока остынет наверху"

func omen() -> String:
	return "Земля раскаляется: близко Магмовый змей! Подлечись"

func state() -> String:
	return "остыл, грызи!" if mode == "tired" else "раскалён, не трогай: скоро выпрыгнет остывать"

func wake(x: float) -> void:
	p = Vector2(x, g.line_at(x) + 560)
	v = Vector2(0, -200)
	a = -PI / 2
	heat = 1.0
	flying = false
	leap_cd = 6.0
	rise()
	segs = []
	for i in LONG:
		segs.append(p + Vector2(0, 30 * (i + 1)))

func weak() -> Vector2:
	return segs[segs.size() / 2] if mode == "tired" else p

func tail() -> Vector2:
	return weak()

func step(dt: float) -> void:
	if not on:
		return
	reward()
	t -= dt
	cd -= dt
	sore -= dt
	hit -= dt
	spill_cd -= dt
	heat = move_toward(heat, 0.0 if mode == "tired" else 1.0, dt * 1.6)
	var line: float = g.line_at(p.x)
	if mode == "tired":
		# лежит на земле
		p.y = lerpf(p.y, line - 12 * z, 1.0 - exp(-6.0 * dt))
		for i in segs.size():
			segs[i].y = lerpf(segs[i].y, g.line_at(segs[i].x) - 12 * z, 1.0 - exp(-5.0 * dt))
		if t <= 0:
			mode = "hunt"
			leap_cd = 6.5 if mad else 8.0
			v = Vector2(signf(g.pos.x - p.x) * 200, 300)
			p.y = line + 30
			g.hud.flash("Змей снова раскалился!", RED)
			g.snd.play("alarm")
		return
	if flying:
		v.y += 780 * dt
		a = v.angle()
		if p.y > line - 8 and v.y > 0:
			flying = false
			mode = "tired"
			t = COOL
			g.shake = 20
			g.hud.flash("Змей остывает: грызи!", GOLD)
			g.snd.play("bigboom")
			g.burst(p, 30, FIRE, 460)
	else:
		leap_cd -= dt
		var want: float
		var fast: float = 360.0 if mad else 300.0
		if leap_cd <= 0:   # разгон наверх, под червя
			want = (Vector2(g.pos.x + g.vel.x * 0.5, line - 400) - p).angle()
			fast = 640.0
		else:
			var aim: Vector2 = g.segs[g.segs.size() / 2] if fmod(g.clock, 5.0) < 3.0 else g.pos
			want = (aim - p).angle()
		a += clampf(wrapf(want - a, -PI, PI), -(4.0 if leap_cd <= 0 else 2.2) * dt, (4.0 if leap_cd <= 0 else 2.2) * dt)
		v = v.lerp(Vector2.from_angle(a) * fast, minf(1.0, 6 * dt))
		if p.y < line - 4:
			if leap_cd <= 0:
				flying = true
				v = Vector2(clampf(g.pos.x - p.x, -260, 260), -800)
				spew()
			else:   # рано вылезать
				a = absf(a)
				v.y = absf(v.y)
				p.y = line + 6
		g.carve(p, int(7 * z))
		if spill_cd <= 0:
			spill_cd = 0.5
			g.lands.spot(segs[-1], 40 * z, 0.3, 3.2, Tune.BOSS.bite * 0.7, title())
	p += v * dt
	p.x = clampf(p.x, 60, g.right() - 60)
	p.y = minf(p.y, g.WH - 70)
	var lead := p
	for i in segs.size():
		var q: Vector2 = segs[i]
		if q.distance_to(lead) > 31 * z:
			q = lead + (q - lead).normalized() * 31 * z
		segs[i] = q
		lead = q
	if cd <= 0:
		for i in range(-1, segs.size(), 2):
			if touch_worm(p if i < 0 else segs[i], 22.0 * z, Tune.BOSS.rush * 0.8 if i < 0 else Tune.BOSS.bite * 0.8):
				cd = 1.0
				break

func spew() -> void:
	g.snd.play("bigboom")
	for i in 13 if mad else 9:
		var dir := Vector2.from_angle(-PI * (i + 0.5) / (13.0 if mad else 9.0))
		g.shots.append({"p": p, "v": dir * 400, "l": 2.8, "d": Tune.BOSS.spit, "by": title(), "mine": false, "g": 420.0, "king": FIRE})

func bite(at: Vector2, r: float, d: float) -> void:
	if not on or sore > 0:
		return
	if p.distance_to(at) >= r + 30 * z and not segs.any(func(q): return q.distance_to(at) < r + 20 * z):
		return
	if mode == "tired":
		lose(d, 1.0, true)
		g.burst(at, 4, GOLD, 260)
	else:
		lose(d, 0.04)
		g.burst(at, 2, FIRE, 200)

func draw() -> void:
	if not on:
		return
	var pulse: float = 0.5 + 0.5 * sin(g.now * 7)
	var hot := Color(2.1, 0.95 + 0.25 * pulse, 0.45)
	var tint := flare(Color(0.75, 0.7, 0.8).lerp(hot, heat))
	if leap_cd <= 0 and not flying and mode != "tired":
		var x: float = p.x
		g.draw_arc(Vector2(x, g.line_at(x)), 60 + 20 * pulse, PI, TAU, 24, Color(RED, 0.8), 6)
	for i in range(segs.size() - 1, -1, -1):
		var ahead: Vector2 = p if i == 0 else segs[i - 1]
		var q: float = (ahead - segs[i]).angle()
		var flip := Vector2(1, -1.0 if cos(q) < 0 else 1.0)
		if heat > 0.05:
			g.draw_circle(segs[i], (30 + 5 * pulse) * z, Color(1.0, 0.5, 0.15, 0.28 * heat))
		else:
			g.draw_circle(segs[i], 27 * z, Color(GOLD, 0.2))
		g.part("queen_tail" if i == segs.size() - 1 else "queen_weak" if i % 2 == 0 else "queen_seg", segs[i], 58 * z, q, false, tint, flip, 36 * z)
	g.draw_circle(p, (46 + 6 * pulse) * z, Color(1.0, 0.5, 0.15, 0.3 * heat))
	g.part("queen", p + Vector2.from_angle(a) * 12 * z, 112 * z, a, false, tint, Vector2(1, -1.0 if cos(a) < 0 else 1.0), 80 * z)
