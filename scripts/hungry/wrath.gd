extends RefCounted
## Злость города. Растёт от разрушений и от времени и не падает: сначала прячутся, потом идут толпой,
## потом армия, потом выпускают червяков-охотников, которые достают и под землёй.

const Tune := preload("res://scripts/hungry/tune.gd")
const INK := Color("#191b32")
const RED := Color("#ed629f")

var g
var anger := 0.0
var base := 0.0          # с чем червь пришёл из прошлого города
var star := 0
var wave_cd := 6.0
var wave := 0
var hunters: Array = []  # {p, v, a, hp, max, segs, cd, rest, t, hit, air}

func _init(game) -> void:
	g = game

func reset(from := 0.0) -> void:
	base = from
	anger = from
	star = int(from)
	wave_cd = 7.0
	hunters = []

## Во сколько раз больнее и живучее люди при нынешней злости.
func hard() -> float:
	return 1.0 + anger * Tune.ANGER_DAMAGE + anger * anger * Tune.ANGER_RAGE

## Во сколько раз крепче дома.
func wall() -> float:
	return 1.0 + minf(anger, 5.0 + anger * 0.35) * Tune.ANGER_WALL * g.map.get("wall", 1.0)

func tough() -> float:
	return 1.0 + anger * Tune.ANGER_HP

func step(dt: float) -> void:
	if g.map.has("calm"):
		return
	anger = base + g.city.share() * Tune.ANGER_CITY + g.town_time / Tune.ANGER_TIME + maxf(0.0, g.town_time - Tune.ANGER_LATE) / Tune.ANGER_LATE_TIME
	if int(anger) > star:
		star = int(anger)
		if star < Tune.ANGER_SAY.size():
			g.hud.flash(Tune.ANGER_SAY[star], RED)
			wave_cd = minf(wave_cd, 1.0)
		g.snd.play("alarm")
	wave_cd -= dt
	if wave_cd <= 0:
		wave_cd = maxf(4.5, 10.0 - anger * 0.5) * (1.6 if g.boss.on else 1.0)
		wave += 1
		send()
	for i in range(hunters.size() - 1, -1, -1):
		crawl(hunters[i], dt)

func count(k: String) -> int:
	return g.foes.filter(func(f): return f.k == k).size()

func send() -> void:
	# карта большая: отставшие не держат место новых
	g.foes = g.foes.filter(func(f): return f.k == "bunker" or absf(f.p.x - g.pos.x) < 3200)
	var side := 1.0 if randf() < 0.5 else -1.0
	if anger >= 1:
		var n := mini(5 + int(anger * 2.5), 60 - count("mob"))
		var both := anger >= 3 and wave % 3 == 0    # орава: сразу с двух сторон
		for i in n * (2 if both else 1):
			g.add_foe("mob", edge(side if not both or i % 2 == 0 else -side, i * 13.0), 0.0)
	if anger >= 2:
		for i in mini(1 + int(anger * 0.3), 3 + int(anger * 0.7) - count("tank")):
			g.add_foe("tank", edge(-side, i * 80.0), 0.0)
		if wave % 2 == 0:
			for i in mini(1 + int(anger * 0.35), 2 + int(anger * 0.7) - count("drone")):
				var x := edge(side, i * 60.0)
				g.add_foe("drone", x, g.line_at(x) - randf_range(180, 360))
	if anger >= 4 and wave % 2 == 1:
		for i in mini(1 + int((anger - 4) * 0.35), 2 + int((anger - 4) * 0.6) - hunters.size()):
			hatch(edge(side if i % 2 == 0 else -side, i * 70.0))

## Точка за краем экрана с нужной стороны; у стены мира — с другой.
func edge(side: float, more: float) -> float:
	var far: float = 640.0 / g.cam.zoom.x + 120.0 + more
	var x: float = g.pos.x + side * far
	if x < 40 or x > g.right() - 40:
		x = g.pos.x - side * far
	return clampf(x, 40, g.right() - 40)

# ---------- охотники ----------
func hatch(x: float) -> void:
	var p := Vector2(x, g.line_at(x) + randf_range(120, 380))
	var hp: float = Tune.HUNTER.hp * tough()
	var segs: Array = []
	for i in 6:
		segs.append(p)
	hunters.append({"p": p, "v": Vector2.ZERO, "a": (g.pos - p).angle(), "hp": hp, "max": hp, "segs": segs, "cd": 0.0, "rest": 0.0, "t": 0.0, "hit": 0.0, "dash": randf_range(1, 4)})

func crawl(h: Dictionary, dt: float) -> void:
	h.cd -= dt
	h.hit -= dt
	h.rest -= dt
	h.dash -= dt
	if h.dash < -0.7:
		h.dash = randf_range(2.5, 5.0)
	# метит в тело, а не в пасть
	var aim: Vector2 = g.pos
	var bd := 1e9
	for i in range(2, g.segs.size()):
		var d: float = g.segs[i].distance_to(h.p)
		if d < bd:
			bd = d
			aim = g.segs[i]
	var want: float = (aim - h.p).angle() + (PI if h.rest > 0 else 0.0)
	if h.p.y > g.line_at(h.p.x):
		var sp: float = (Tune.HUNTER.speed + anger * 7.0) * (1.7 if h.dash < 0 else 1.0)
		h.a += clampf(wrapf(want - h.a, -PI, PI), -3.0 * dt, 3.0 * dt)
		h.v = h.v.lerp(Vector2.from_angle(h.a) * sp, minf(1.0, 8 * dt))
		g.carve(h.p + Vector2.from_angle(h.a) * 8, 3)
	else:
		h.v.y += 780 * dt
		h.a = h.v.angle()
	h.p += h.v * dt
	h.p.x = clampf(h.p.x, 20, g.WW - 20)
	h.p.y = minf(h.p.y, g.WH - 30)
	var lead: Vector2 = h.p
	for i in h.segs.size():
		var q: Vector2 = h.segs[i]
		if q.distance_to(lead) > 17:
			q = lead + (q - lead).normalized() * 17
		h.segs[i] = q
		lead = q
	if h.cd <= 0 and h.rest <= 0:
		var r: float = 13.0 * g.size() + 12
		for i in range(1, g.segs.size()):
			if g.segs[i].distance_to(h.p) < r:
				h.cd = 1.2
				h.rest = 0.9
				g.wound(Tune.HUNTER.bite, h.p, "червяки-охотники")
				break

## Червь бьёт охотников в круге: по голове и по хвосту.
func bite(p: Vector2, r: float, dmg: float) -> void:
	for h in hunters.duplicate():
		if h.t > g.clock:
			continue
		var near: bool = h.p.distance_to(p) < r + 14
		for q in h.segs:
			near = near or q.distance_to(p) < r + 8
		if not near:
			continue
		h.t = g.clock + 0.12
		h.hp -= dmg
		h.hit = 0.1
		h.rest = maxf(h.rest, 0.35)
		if h.hp <= 0:
			hunters.erase(h)
			g.killed += 1
			g.swallow(h.p, Tune.HUNTER.food, RED)
			g.say(h.p + Vector2(0, -24), "червяк съеден", Color("#a6ed91"))
			g.burst(h.p, 16, RED, 320)
			g.snd.play("boom")

func draw() -> void:
	var steel := Color(0.62, 0.52, 0.86)
	for h in hunters:
		var tint: Color = Color(2.4, 2.4, 2.4) if h.hit > 0 else steel
		for i in range(h.segs.size() - 1, -1, -1):
			var lead: Vector2 = h.p if i == 0 else h.segs[i - 1]
			var a: float = (lead - h.segs[i]).angle()
			g.part("tail" if i == h.segs.size() - 1 else "seg_armor", h.segs[i], 27, a, false, tint, Vector2(1, -1.0 if cos(a) < 0 else 1.0))
		g.part("head_drill", h.p + Vector2.from_angle(h.a) * 6, 40, h.a, false, tint, Vector2(1, -1.0 if cos(h.a) < 0 else 1.0))
		g.draw_circle(h.p + Vector2.from_angle(h.a) * 2 + Vector2(0, -5), 3.0, RED)
		if h.hp < h.max:
			g.draw_rect(Rect2(h.p + Vector2(-17, -30), Vector2(34, 5)), INK)
			g.draw_rect(Rect2(h.p + Vector2(-16, -29), Vector2(32 * h.hp / h.max, 3)), RED)
