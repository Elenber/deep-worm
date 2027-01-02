extends "res://scripts/hungry/boss.gd"
## Старьёвщик, Свалка. Висит над улицей и держит вокруг себя хлам: кидается им и прикрывается.
## Отгрызи весь хлам — рухнет на землю. Новый хлам он собирает из руды, что лежит вокруг: подбери её раньше.

const INK := Color("#191b32")
const MOST := 10
const DOWN := 9.5
const PART_LOSS := 0.022   # сколько теряет он сам с каждым куском

var parts_on: Array = []  # {art, a, hp, top, hit}
var fed := 0.0
var spin := 0.0

func title() -> String:
	return "Старьёвщик"

func whom() -> String:
	return "Старьёвщика"

func advice() -> String:
	return "обгрызи с него хлам" if mode != "tired" else "грызи, пока лежит"

func omen() -> String:
	return "Железо ползёт по улице: близко Старьёвщик! Подлечись"

func state() -> String:
	return "рухнул, грызи!" if mode == "tired" else "собирает хлам из руды, подбери её!" if mode == "suck" else "хлама на нём: %d" % parts_on.size()

func wake(x: float) -> void:
	p = Vector2(x, g.line_at(x) - 700)
	rise()
	parts_on = []
	for i in MOST:
		attach()
	layout()

func attach() -> void:
	var hp1: float = top * 0.02 * g.num("boss_chunk", 1.0) * 3.0 * hold()
	parts_on.append({"art": g.lands.TRASH.pick_random(), "a": TAU * parts_on.size() / MOST + randf() * 0.3, "hp": hp1, "top": hp1, "hit": 0.0})

func where(q: Dictionary) -> Vector2:
	return p + Vector2(cos(q.a + spin) * 118, sin(q.a + spin) * 84) * z

func weak() -> Vector2:
	if mode == "tired" or parts_on.is_empty():
		return p
	var best: Vector2 = p
	var bd := 1e9
	for q in parts_on:
		var at := where(q)
		if at.distance_to(g.pos) < bd:
			bd = at.distance_to(g.pos)
			best = at
	return best

func tail() -> Vector2:
	return weak()

func layout() -> void:
	segs = [p]
	for q in parts_on:
		segs.append(where(q))

func step(dt: float) -> void:
	if not on:
		return
	reward()
	t -= dt
	cd -= dt
	sore -= dt
	hit -= dt
	spin += dt * (1.5 if mad else 1.0)
	for q in parts_on:
		q.hit -= dt
	var line: float = g.line_at(p.x)
	if mode == "tired":
		p.y = lerpf(p.y, line - 46 * z, 1.0 - exp(-5.0 * dt))
		if t <= 0:
			mode = "suck"
			t = 3.4
			fed = 0.0
			g.hud.flash("Старьёвщик собирает хлам из руды: подбери её!", RED)
			g.snd.play("alarm")
	else:
		var high: float = line - 172 * z + 16 * sin(g.now * 1.7)
		p.y = lerpf(p.y, high, 1.0 - exp(-2.5 * dt))
		if mode == "suck":
			suck(dt)
			if t <= 0:
				while parts_on.size() < (6 if mad else 5):
					attach()
				mode = "hunt"
				t = 1.5
		else:
			p.x = clampf(move_toward(p.x, g.pos.x, (150.0 if mad else 110.0) * dt), 200, g.right() - 200)
			if t <= 0:
				if parts_on.size() > 3 and randf() < 0.75:
					hurl()
				else:
					crush()
				t = randf_range(1.5, 2.3) * (0.7 if mad else 1.0)
			if parts_on.is_empty():
				mode = "tired"
				t = DOWN
				g.hud.flash("Хлам кончился, Старьёвщик рухнул: грызи!", GOLD)
				g.shake = 18
				g.snd.play("bigboom")
	layout()
	if cd <= 0 and mode != "tired":
		for s in segs:
			if touch_worm(s, 20.0 * z, Tune.BOSS.bite * 0.8):
				cd = 1.1
				break

## Тянет к себе лежащую руду: каждые три куска — новый хлам.
func suck(dt: float) -> void:
	for i in range(g.ore.list.size() - 1, -1, -1):
		var q: Dictionary = g.ore.list[i]
		var d: float = q.p.distance_to(p)
		if q.t < 0.4 or d > 760:
			continue
		if d < 60 * z:
			g.ore.list.remove_at(i)
			fed += 1.0
			if fed >= 3.0 and parts_on.size() < MOST:
				fed = 0.0
				attach()
				g.burst(p, 6, Color("#a7aecf"), 240)
		else:
			q.p = q.p.move_toward(p, 430 * dt)
			q.rest = false
			q.v = Vector2.ZERO

## Кидает кусок хлама, он достаёт и под землёй.
func hurl() -> void:
	for i in 2 if mad else 1:
		if parts_on.size() < 2:
			return
		var q: Dictionary = parts_on.pop_back()
		var from := where(q)
		var aim: Vector2 = g.pos + g.vel * 0.35
		g.shots.append({"p": from, "v": (aim - from).normalized() * 560, "l": 1.9, "d": Tune.BOSS.rush * 0.75, "by": title(), "mine": false, "deep": true, "king": Color("#d8d2e4"), "art": q.art})
	g.snd.play("flak", p.distance_to(g.pos))

## Роняет магнитный удар прямо вниз.
func crush() -> void:
	for i in 4:
		g.lands.spot(Vector2(g.pos.x + g.vel.x * 0.3 * i, g.pos.y + g.vel.y * 0.2 * i), 70, 0.8 + 0.16 * i, 0.12, Tune.BOSS.bite * 1.2, title(), Color("#c9a3ff"))

func bite(at: Vector2, r: float, d: float) -> void:
	if not on or sore > 0:
		return
	if mode == "tired":
		if p.distance_to(at) < r + 74 * z:
			lose(d, 1.0, true)
			g.burst(p, 4, GOLD, 260)
		return
	for q in parts_on:
		if where(q).distance_to(at) < r + 24 * z:
			sore = 0.1
			q.hit = 0.1
			q.hp -= minf(d, q.top * 0.16 / hold() * 1.5)
			if q.hp <= 0:
				var w := where(q)
				parts_on.erase(q)
				hp = maxf(top * 0.02, hp - top * PART_LOSS)
				mad = mad or hp < top * 0.5
				g.burst(w, 14, Color("#c08a5a"), 340)
				for i in 3:
					g.ore.throw(w, g.need() * 0.008)
				g.snd.play("boom")
			return

func draw() -> void:
	if not on:
		return
	var open := mode == "tired"
	if open:
		g.draw_circle(p, (100 + 5 * sin(g.now * 8)) * z, Color(GOLD, 0.22))
	if mode == "suck":
		for i in 4:
			var u := fmod(g.now * 1.3 + i * 0.25, 1.0)
			g.draw_arc(p, lerpf(620, 80, u), 0, TAU, 48, Color("#c9a3ff", 0.5 * u), 5)
	for q in parts_on:
		if sin(q.a + spin) < 0:
			g.part(q.art, where(q), 50 * z, q.a + g.now, false, Color(2, 2, 2) if q.hit > 0 else Color(0.75, 0.75, 0.85))
	g.part("pump_open", p, 170 * z, 0.06 * sin(g.now * 3) + (0.3 if open else 0.0), false, flare(Color(1.25, 1.15, 1.05)) if open else Color(1.0, 0.95, 1.1))
	g.part("junk_magnet", p + Vector2(0, -74) * z, 74 * z, PI, false, Color(1.1, 1.1, 1.1))
	for q in parts_on:
		if sin(q.a + spin) >= 0:
			g.part(q.art, where(q), 56 * z, q.a + g.now, false, Color(2, 2, 2) if q.hit > 0 else Color(1.05, 1.05, 1.1))
