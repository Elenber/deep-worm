extends "res://scripts/hungry/boss.gd"
## Звонарь, Кристальный квартал. Жук с колоколом ходит под землёй и звонит. Волна идёт по породе и ранит всех, кто в ней:
## пережидай в воздухе или в лакуне. Панцирь трескается, когда рядом рассыпается дом со звенящим этажом.

const INK := Color("#191b32")
const ICE := Color("#a8e6f0")
const HEAR := 640.0      # на таком расстоянии он слышит чужой звон
const OPEN := 9.0        # столько секунд открыт
const DEAF := 32.0       # никто не звонит так долго — глохнет от собственного колокола

var waves: Array = []    # {p, r, done}
var deaf := 0.0
var rings := 0

func title() -> String:
	return "Звонарь"

func whom() -> String:
	return "Звонаря"

func advice() -> String:
	return "съешь звенящий этаж рядом с ним"

func omen() -> String:
	return "Стёкла дрожат: близко Звонарь! Подлечись"

func state() -> String:
	return "панцирь треснул, грызи!" if mode == "tired" else "от волны прыгай, панцирь колет звенящий дом" if g.map.has("bells") else "от волны прыгай, скоро он оглохнет"

func reset() -> void:
	super()
	waves = []
	deaf = 0.0

func wake(x: float) -> void:
	p = Vector2(x, g.line_at(x) + 300)
	waves = []
	deaf = 0.0
	rings = 0
	rise()
	layout()

## Цель: пока панцирь цел — ближайший звенящий этаж рядом с ним.
func weak() -> Vector2:
	if mode == "tired":
		return p
	var best: Vector2 = p
	var bd := 1e9
	for c in g.city.cols:
		if absf(c.x - p.x) < HEAR * 0.8:
			for b in c.list:
				if b.bell and absf(c.x - g.pos.x) < bd:
					bd = absf(c.x - g.pos.x)
					best = Vector2(c.x, b.y - 8)
	return best

func tail() -> Vector2:
	return weak()

func layout() -> void:
	segs = [p, p + Vector2(-46, 0) * z, p + Vector2(46, 0) * z, p + Vector2(0, -52) * z]

func heard(at: Vector2) -> void:
	if on and mode != "tired" and at.distance_to(p) < HEAR:
		crack("Панцирь треснул: грызи!")

func crack(say: String) -> void:
	mode = "tired"
	t = OPEN
	deaf = 0.0
	g.hud.flash(say, GOLD)
	g.burst(p, 26, ICE, 420)
	g.rings.append({"p": p, "l": 1.4, "r": 260.0})
	g.shake = 16
	g.snd.play("bigboom")

func step(dt: float) -> void:
	if not on:
		return
	reward()
	t -= dt
	cd -= dt
	sore -= dt
	hit -= dt
	ring_out(dt)
	match mode:
		"tired":
			if t <= 0:
				mode = "hunt"
				t = 2.0
				g.say(p + Vector2(0, -70), "панцирь сросся", ICE, true)
		"hunt":
			deaf += dt
			var to := Vector2(g.pos.x, g.line_at(g.pos.x) + 260)
			v = v.lerp((to - p).limit_length(1.0) * (190.0 if mad else 150.0), minf(1.0, 3 * dt))
			p += v * dt
			if t <= 0:
				mode = "mark"
				t = 1.0
				g.snd.play("alarm", 200.0, 1.6)
		"mark":   # замахивается колоколом
			if t <= 0:
				rings += 1
				toll()
				if mad and rings % 2 == 1:
					t = 0.55
				else:
					mode = "hunt"
					t = randf_range(2.6, 3.6)
					if deaf > (DEAF if g.map.has("bells") else 12.0):   # звенящих домов нет — глохнет быстрее
						crack("Оглох от собственного звона: грызи!")
	p.x = clampf(p.x, 80, g.right() - 80)
	p.y = clampf(p.y, g.line_at(p.x) + 90, g.WH - 90)
	g.carve(p, int(13 * z))
	layout()
	if cd <= 0 and mode != "tired" and touch_worm(p, 44.0 * z, Tune.BOSS.bite):
		cd = 1.1

func toll() -> void:
	waves.append({"p": p, "r": 40.0, "done": false})
	g.rings.append({"p": p, "l": 1.0, "r": 120.0})
	g.shake = maxf(g.shake, 8)
	g.snd.play("win", p.distance_to(g.pos), 0.6)
	if mad:   # в ярости ещё и осколки вверх
		for i in 7:
			g.shots.append({"p": Vector2(p.x, g.line_at(p.x) - 8), "v": Vector2.from_angle(-PI * (i + 1) / 8.0) * 380, "l": 2.6, "d": Tune.BOSS.spit, "by": title(), "mine": false, "g": 300.0})

func ring_out(dt: float) -> void:
	for i in range(waves.size() - 1, -1, -1):
		var w: Dictionary = waves[i]
		w.r += 520 * dt
		if w.r > 1000:
			waves.remove_at(i)
			continue
		if w.done:
			continue
		for k in range(-1, g.segs.size(), 2):
			var q: Vector2 = g.pos if k < 0 else g.segs[k]
			if absf(q.distance_to(w.p) - w.r) < 22 and in_rock(q):
				w.done = true
				g.wound(Tune.BOSS.rush * 0.9, q, title(), w.p)
				break

## Звон идёт по породе: в воздухе и в лакуне тихо.
func in_rock(q: Vector2) -> bool:
	return q.y > g.line_at(q.x) + 6 and not g.deep.caves.any(func(c): return Vector2((q.x - c.p.x) / 1.5, q.y - c.p.y).length() < c.r)

func bite(at: Vector2, r: float, d: float) -> void:
	if not on or sore > 0 or not segs.any(func(q): return q.distance_to(at) < r + 30 * z):
		return
	if mode == "tired":
		lose(d, 1.0, true)
		g.burst(p, 4, GOLD, 260)
	else:
		lose(d, 0.06)
		g.burst(at, 1, ICE, 160)

func draw() -> void:
	if not on:
		return
	for w in waves:
		var a := clampf(1.3 - w.r / 800.0, 0.15, 1.0)
		for k in 3:
			arc_in_rock(w.p, w.r - k * 12, Color(ICE, a * (0.9 - 0.28 * k)), 7 - 2 * k)
	var open := mode == "tired"
	var dir := 1.0 if g.pos.x > p.x else -1.0
	if open:
		g.draw_circle(p, (84 + 5 * sin(g.now * 8)) * z, Color(GOLD, 0.25))
	elif mode == "mark":
		g.draw_arc(p, (80 + 70 * t) * z, 0, TAU, 40, Color(ICE, 0.9), 5)
	var tint := flare(Color(1.4, 1.1, 0.9)) if open else Color(0.95, 1.3, 1.5)
	g.part("beetle", p, 190 * z, 0.0, false, tint, Vector2(dir, 1))
	g.part("junk_bell", p + Vector2(-10 * dir, -64) * z, 84 * z, sin(g.now * (16 if mode == "mark" else 3)) * (0.5 if mode == "mark" else 0.12), false, Color(1.1, 1.1, 1.1))
	if not open:   # кристальный панцирь
		for k in 6:
			var c := p + Vector2((-62 + 20 * k) * dir, -6 + 12 * sin(k * 2.0)) * z
			g.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -20) * z, c + Vector2(11, 0) * z, c + Vector2(0, 17) * z, c + Vector2(-11, 0) * z]), Color(ICE, 0.75))
			g.draw_polyline(PackedVector2Array([c + Vector2(0, -20) * z, c + Vector2(11, 0) * z, c + Vector2(0, 17) * z, c + Vector2(-11, 0) * z, c + Vector2(0, -20) * z]), INK, 2.5)

## Волна рисуется только там, где бьёт: под землёй.
func arc_in_rock(c: Vector2, r: float, col: Color, w: float) -> void:
	if r < 8:
		return
	var was = null
	for i in 65:
		var q := c + Vector2.from_angle(TAU * i / 64.0) * r
		if was != null and q.y > g.line_at(q.x) and was.y > g.line_at(was.x):
			g.draw_line(was, q, col, w)
		was = q
