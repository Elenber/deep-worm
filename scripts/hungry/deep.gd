extends RefCounted
## Глубина: лакуны с жителями, самородки и вулканы. Есть зачем спускаться и чего там бояться.

const Tune := preload("res://scripts/hungry/tune.gd")
const INK := Color("#191b32")
const GOLD := Color("#ffd58a")
const RED := Color("#ed629f")
const MINT := Color("#a6ed91")
const FIRE := Color("#ff9f43")

const NAMES := {"ore": "самородок", "heart": "корень жизни", "core": "жар-камень", "cocoon": "кокон"}

var g
var caves: Array = []    # {p, r, kind: nest | vault, left, back}
var gems: Array = []     # {p, k, cave}
var beasts: Array = []   # {k, cave, p, v, a, hp, max, hit, t, cd, mode, mt, segs}
var lava: Array = []     # вулканы {p, r, off, hot}
var lost: Array = []     # одиночные самородки, которые вырастут снова: время
var burn_cd := 0.0
var got := 0             # самородков за заход
var slain := 0           # жителей съедено
var raided := 0          # лакун разорено

func _init(game) -> void:
	g = game

func reset() -> void:
	caves = []
	gems = []
	beasts = []
	lava = []
	lost = []
	burn_cd = 0.0
	got = 0
	slain = 0
	raided = 0
	var calm: bool = g.map.has("calm")
	var end: float = g.right() - 200
	# лакуны в два этажа, вулканы между ними
	var x := 700.0
	var n := 0
	while x < end:
		var low := n % 2 == 1
		var at := Vector2(x + randf_range(-60, 60), 0)
		at.y = g.line_at(at.x) + (randf_range(820, 1000) if low and not calm else randf_range(360, 460))
		dig(at, 120.0 if low else 95.0, "vault" if low and not calm else "nest")
		n += 1
		x += 560
	if not calm:
		x = 980.0
		while x < end:
			var vx := x + randf_range(-50, 50)
			lava.append({"p": Vector2(vx, g.line_at(vx) + randf_range(560, 1050)), "r": randf_range(60, 85), "c": randf() * 6.0, "off": randf() * 9.0, "hot": 0.0})
			x += 1120
	for i in 8 if calm else Tune.LOOSE:
		loose(false)

## Лакуна — настоящая полость в породе, она не затягивается.
func dig(p: Vector2, r: float, kind: String) -> void:
	var c := {"p": p, "r": r, "kind": kind, "left": 0, "back": -1.0}
	caves.append(c)
	var C: int = g.C
	for y in range(int((p.y - r) / C), int((p.y + r) / C) + 1):
		for x in range(int((p.x - r * 1.5) / C), int((p.x + r * 1.5) / C) + 1):
			if x < 0 or x >= g.GW or y < 0 or y >= g.GH - 3:
				continue
			var d := Vector2((x * C - p.x) / 1.5, y * C - p.y)
			if d.length() < r * (0.88 + 0.14 * sin(d.angle() * 3 + p.x) + 0.06 * sin(d.angle() * 7)):
				g.grid[y * g.GW + x] = 0
	g.dirty = true
	fill(c)

func fill(c: Dictionary) -> void:
	c.back = -1.0
	if g.map.has("calm"):
		for i in 2:
			gems.append({"p": c.p + Vector2(-40 + 80 * i, c.r * 0.4), "k": "ore", "cave": c})
		c.left = 0
		return
	if c.kind == "vault":
		beast("guard", c, c.p)
		gems.append({"p": c.p + Vector2(0, c.r * 0.55), "k": "cocoon", "cave": c})
		gems.append({"p": c.p + Vector2(70, c.r * 0.35), "k": "core", "cave": c})
	else:
		for i in 3 + mini(4, int(g.town_time / 180.0)):
			beast("grub", c, c.p + Vector2(randf_range(-80, 80), randf_range(-30, 40)))
		for i in 3:
			gems.append({"p": c.p + Vector2(-60 + 60 * i, c.r * 0.5), "k": "ore" if i != 1 else "heart", "cave": c})

func beast(k: String, c: Dictionary, p: Vector2) -> void:
	var hp: float = Tune.BEASTS[k].hp * tough()
	var segs: Array = []
	for i in 4:
		segs.append(p)
	beasts.append({"k": k, "cave": c, "p": p, "v": Vector2.ZERO, "a": randf() * TAU, "hp": hp, "max": hp, "hit": 0.0, "t": 0.0, "cd": 0.0, "mode": "sleep", "mt": 0.0, "segs": segs})
	c.left += 1

## Глубина звереет вместе с городом.
func tough() -> float:
	return 1.0 + g.town_time / Tune.DEEP_TOUGH

func loose(far: bool) -> void:
	for k in 12:
		var x := randf_range(250, g.right() - 200)
		if far and absf(x - g.pos.x) < 900:
			continue
		var y: float = g.line_at(x) + randf_range(200, 1150)
		if y > g.WH - 80 or g.cell(int(x / g.C), int(y / g.C)) == 0:
			continue
		if lava.any(func(v): return v.p.distance_to(Vector2(x, y)) < v.r + 70):
			continue
		gems.append({"p": Vector2(x, y), "k": "ore" if randf() < 0.85 else "heart", "cave": {}})
		return

## Насколько глубоко голова.
func depth() -> float:
	return g.pos.y - g.line_at(g.pos.x)

func scale() -> float:
	return pow(g.size(), 0.6)

func step(dt: float) -> void:
	burn_cd -= dt
	for i in range(gems.size() - 1, -1, -1):
		var q: Dictionary = gems[i]
		# рядом с пастью добыча летит сама: иначе вокруг неё можно кружить вечно
		if q.p.distance_to(g.pos) < 130.0 * scale() + g.bite_r():
			q.p = q.p.move_toward(g.pos, 420.0 * dt)
		if q.p.distance_to(g.pos) < g.bite_r() + 16 * scale():
			gems.remove_at(i)
			if q.cave.is_empty():
				lost.append(g.clock + Tune.LOOSE_BACK)
			take(q)
	if not lost.is_empty() and lost[0] <= g.clock:
		lost.pop_front()
		loose(true)
	for c in caves:
		if c.back > 0 and g.clock > c.back and absf(c.p.x - g.pos.x) > 800:
			gems = gems.filter(func(q): return not is_same(q.cave, c))
			fill(c)
		elif c.back < 0 and c.left == 0 and not gems.any(func(q): return is_same(q.cave, c)):
			c.back = g.clock + Tune.CAVE_BACK * (2.0 if c.kind == "vault" else 1.0)
	for b in beasts:
		crawl(b, dt)
	for v in lava:
		boil(v, dt)

func take(q: Dictionary) -> void:
	got += 1
	g.rec.acc.gems += 1
	g.lesson.did("gem")
	g.goals.did("gems")
	var k: float = 2.0 if g.tide.phase == "raid" else 1.0
	var shine: float = 2.0 if g.up("gem") else 1.0
	var gave := ""
	match q.k:
		"ore":
			g.gain(6.0 * k)
			g.learn(g.need() * Tune.GEM.ore * k * shine)
			if g.up("gem"):
				g.mend(5.0 * k)
			gave = "самородок" + ("  ×2" if k > 1 else "")
		"heart":
			g.mend(g.hp_max() * Tune.GEM.heart * k)
			gave = "+%d здоровья" % roundi(g.hp_max() * Tune.GEM.heart * k)
		"core":
			g.heat = Tune.GEM.core
			gave = "жар-камень: укус в полтора раза сильнее"
		"cocoon":
			g.goals.did("cocoon")
			g.learn((g.need() - g.xp) / (1.0 + 0.03 * g.den("xp")) + 0.1)
			gave = "кокон: новый уровень!"
	g.say(q.p + Vector2(0, -30), gave, tint(q.k), q.k in ["core", "cocoon"])
	g.burst(q.p, 14, tint(q.k), 260, true)
	g.rings.append({"p": q.p, "l": 0.8, "r": 70.0 * scale()})
	g.snd.play("unlock" if q.k == "cocoon" else "install", 0.0, 1.3)

func tint(k: String) -> Color:
	return {"ore": MINT, "heart": RED, "core": FIRE, "cocoon": GOLD}[k]

# ---------- жители ----------
func crawl(b: Dictionary, dt: float) -> void:
	var u: Dictionary = Tune.BEASTS[b.k]
	b.hit -= dt
	b.cd -= dt
	b.mt -= dt
	var far: float = b.p.distance_to(b.cave.p)
	var near: float = b.p.distance_to(g.pos)
	var up: bool = g.pos.y < g.line_at(g.pos.x)
	if b.mode == "sleep":
		b.v = b.v.lerp(Vector2.ZERO, 3 * dt)
		if near < u.sight * scale() and not up and g.moving <= 0:
			b.mode = "hunt"
			b.mt = randf_range(0.8, 1.8)
			if b.k == "guard":
				g.say(b.p + Vector2(0, -60), "!", RED, true)
				g.snd.play("alarm")
	elif b.mode == "home":
		steer(b, b.cave.p, u.speed * 1.2, dt)
		if far < 50:
			b.mode = "sleep"
	else:
		# метит в тело, а не в пасть
		var aim: Vector2 = g.pos
		var bd := 1e9
		for i in range(1, g.segs.size()):
			var d: float = g.segs[i].distance_to(b.p)
			if d < bd:
				bd = d
				aim = g.segs[i]
		if far > u.leash or up and bd > 200:
			b.mode = "home"
		elif b.mode == "mark":
			b.v = b.v.lerp(Vector2.ZERO, 8 * dt)
			b.a = lerp_angle(b.a, (aim - b.p).angle(), minf(1.0, 6 * dt))
			if b.mt <= 0:
				b.mode = "rush"
				b.mt = 0.7
				g.snd.play("dash")
		elif b.mode == "rush":
			b.v = Vector2.from_angle(b.a) * u.rush
			if b.mt <= 0:
				b.mode = "hunt"
				b.mt = randf_range(1.6, 2.6)
		else:
			steer(b, aim, u.speed, dt)
			if b.k == "guard" and b.mt <= 0 and bd < 420 * scale():
				b.mode = "mark"
				b.mt = 0.6
	b.p += b.v * dt
	b.p.x = clampf(b.p.x, 30, g.right() - 30)
	b.p.y = clampf(b.p.y, g.line_at(b.p.x) + 60, g.WH - 40)
	if b.v.length() > 40:
		g.carve(b.p, 7 if b.k == "guard" else 3)
	var lead: Vector2 = b.p
	for i in b.segs.size():
		if b.segs[i].distance_to(lead) > 12 * scale():
			b.segs[i] = lead + (b.segs[i] - lead).normalized() * 12 * scale()
		lead = b.segs[i]
	if b.cd <= 0 and b.mode in ["hunt", "rush"]:
		var r: float = u.r * scale() + 12.0 * g.size()
		for i in range(1, g.segs.size()):
			if g.segs[i].distance_to(b.p) < r:
				b.cd = 1.1
				g.wound(u.bite, b.p, u.by)
				break

func steer(b: Dictionary, to: Vector2, sp: float, dt: float) -> void:
	b.a += clampf(wrapf((to - b.p).angle() - b.a, -PI, PI), -3.4 * dt, 3.4 * dt)
	b.v = b.v.lerp(Vector2.from_angle(b.a) * sp, minf(1.0, 6 * dt))

func bite(p: Vector2, r: float, dmg: float) -> void:
	for b in beasts.duplicate():
		if b.t > g.clock or b.p.distance_to(p) > r + Tune.BEASTS[b.k].r * scale():
			continue
		b.t = g.clock + 0.12
		b.hp -= dmg
		b.hit = 0.1
		if b.mode == "sleep":
			b.mode = "hunt"
		if b.hp <= 0:
			kill(b)

func kill(b: Dictionary) -> void:
	beasts.erase(b)
	b.cave.left -= 1
	slain += 1
	g.rec.acc.beasts += 1
	g.goals.did("beasts")
	g.tally.folk += 1
	g.learn(g.need() * Tune.BEASTS[b.k].xp)
	g.swallow(b.p, Tune.BEASTS[b.k].food, RED)
	g.burst(b.p, 18, RED, 320)
	g.snd.play("boom")
	if b.cave.left == 0:
		raided += 1
		g.goals.did("nest")
		g.say(b.p + Vector2(0, -50), "лакуна разорена", GOLD, true)

# ---------- вулканы ----------
func phase(v: Dictionary) -> float:
	return v.c

func boil(v: Dictionary, dt: float) -> void:
	v.hot -= dt
	v.c = fmod(v.c + dt * (Tune.LAVA.quake if g.tide.phase == "quake" else 1.0), Tune.LAVA.cycle)
	var p := phase(v)
	var head: Array = [g.pos] + g.segs.slice(0, 4)
	if burn_cd <= 0 and head.any(func(q): return q.distance_to(v.p) < v.r + 6 * g.size()):
		burn(Tune.LAVA.touch)
	if p < Tune.LAVA.blast:
		return
	if v.hot <= 0:
		v.hot = 3.0
		if absf(v.p.x - g.pos.x) < 1400:
			g.shake = maxf(g.shake, 7)
			g.snd.play("bigboom", v.p.distance_to(g.pos))
		var line: float = g.line_at(v.p.x)
		g.city.bite(Vector2(v.p.x, line - 60), 110.0, 40.0 * g.power(), 0.4, 0.1)
		for f in g.foes.duplicate():
			if absf(f.p.x - v.p.x) < 60 and f.p.y > line - 300:
				g.hurt(f, 99.0)
	if burn_cd <= 0 and head.any(func(q): return absf(q.x - v.p.x) < Tune.LAVA.wide and q.y < v.p.y and q.y > g.line_at(v.p.x) - 240):
		burn(Tune.LAVA.jet)

func burn(d: float) -> void:
	burn_cd = 0.9
	g.safe = 0.0
	g.wound(d / sqrt(g.wrath.hard()), g.pos, "вулканы")   # стихия злеет вдвое медленнее людей

## Ближайшая добыча для стрелки цели.
func nearest(kinds: Array):
	var best = null
	var bd := 1e9
	for q in gems:
		if kinds.has(q.k) and q.p.distance_to(g.pos) < bd:
			bd = q.p.distance_to(g.pos)
			best = q.p
	return best

func lair():
	var best = null
	var bd := 1e9
	for b in beasts:
		if b.p.distance_to(g.pos) < bd:
			bd = b.p.distance_to(g.pos)
			best = b.p
	return best

# ---------- отрисовка ----------
func draw(x0: float, x1: float) -> void:
	var s := scale()
	for v in lava:
		if v.p.x < x0 - 160 or v.p.x > x1 + 160:
			continue
		var p := phase(v)
		var line: float = g.line_at(v.p.x)
		var w: float = Tune.LAVA.wide
		# жерло видно всегда: в нём и ударит
		g.draw_line(v.p, Vector2(v.p.x, line), Color(1.0, 0.5, 0.18, 0.16), w * 1.4)
		if p >= Tune.LAVA.blast:
			for k in 3:
				var ww := w * 2.0 - 26 * k + 5 * sin(g.now * 30 + k)
				g.draw_rect(Rect2(v.p.x - ww / 2, line - 240, ww, v.p.y - line + 240), [Color(1.0, 0.4, 0.15, 0.55), Color(1.0, 0.62, 0.22, 0.75), Color(1.0, 0.9, 0.6, 0.9)][k])
		elif p >= Tune.LAVA.boil:
			var a: float = 0.3 + 0.3 * sin(g.now * 22)
			g.draw_rect(Rect2(v.p.x - w, line - 40, w * 2, v.p.y - line + 40), Color(1.0, 0.45, 0.2, a))
		var pts := PackedVector2Array()
		var core := PackedVector2Array()
		for i in 22:
			var a := TAU * i / 22
			var r: float = v.r * (1.0 + 0.06 * sin(a * 5 + g.now * 3 + v.off))
			pts.append(v.p + Vector2.from_angle(a) * (r + 7))
			core.append(v.p + Vector2.from_angle(a) * r)
		g.draw_colored_polygon(pts, INK)
		g.draw_colored_polygon(core, Color("#d9482b"))
		g.draw_circle(v.p, v.r * 0.72, Color("#ff8a35"))
		g.draw_circle(v.p + Vector2(4 * sin(g.now * 2), 0), v.r * 0.42, Color("#ffe08a"))
		for i in 4:
			var t: float = fmod(g.now * 0.7 + i * 0.27, 1.0)
			g.draw_circle(v.p + Vector2(sin(i * 2.4 + v.off) * v.r * 0.6, v.r * (0.5 - t)), 7 * (1 - t) + 1, Color("#ffd58a"))
	for q in gems:
		if q.p.x > x0 - 60 and q.p.x < x1 + 60:
			gem(q, s)
	for b in beasts:
		if b.p.x > x0 - 100 and b.p.x < x1 + 100:
			body(b, s)

func gem(q: Dictionary, s: float) -> void:
	var c := tint(q.k)
	var p: Vector2 = q.p + Vector2(0, 3 * sin(g.now * 2.5 + q.p.x))
	var glow := 0.16 + 0.07 * sin(g.now * 4 + q.p.x)
	g.draw_circle(p, 34 * s, Color(c, glow))
	match q.k:
		"cocoon":
			g.draw_set_transform(p, 0.12 * sin(g.now * 3), Vector2(0.75, 1.1) * s)
			g.draw_circle(Vector2.ZERO, 24, INK)
			g.draw_circle(Vector2.ZERO, 20.5, c)
			for i in 3:
				g.draw_line(Vector2(-18, -10 + 10 * i), Vector2(18, -5 + 10 * i), c.darkened(0.3), 3)
			g.draw_circle(Vector2(-7, -9), 4.5, Color.WHITE)
		"heart":
			g.draw_set_transform(p, 0, Vector2(s, s) * (1.0 + 0.08 * sin(g.now * 6)))
			for k in [[3.5, INK], [0.0, c]]:
				g.draw_circle(Vector2(-6, -4), 8 + k[0], k[1])
				g.draw_circle(Vector2(6, -4), 8 + k[0], k[1])
				g.draw_colored_polygon(PackedVector2Array([Vector2(-13.5 - k[0], -1), Vector2(13.5 + k[0], -1), Vector2(0, 15 + k[0] * 1.4)]), k[1])
			g.draw_circle(Vector2(-7, -6), 2.5, Color.WHITE)
		_:
			g.draw_set_transform(p, 0, Vector2(s, s))
			var big := 1.35 if q.k == "core" else 1.0
			var out := PackedVector2Array([Vector2(0, -20), Vector2(14, -6), Vector2(9, 15), Vector2(-9, 15), Vector2(-14, -6)])
			var inn := PackedVector2Array([Vector2(0, -15), Vector2(10, -4.5), Vector2(6.5, 11.5), Vector2(-6.5, 11.5), Vector2(-10, -4.5)])
			for i in 5:
				out[i] *= big
				inn[i] *= big
			g.draw_colored_polygon(out, INK)
			g.draw_colored_polygon(inn, c)
			g.draw_colored_polygon(PackedVector2Array([inn[0], inn[1], Vector2.ZERO]), c.lightened(0.55))
			g.draw_colored_polygon(PackedVector2Array([inn[2], inn[3], Vector2.ZERO]), c.darkened(0.3))
	g.draw_set_transform(Vector2.ZERO)

func body(b: Dictionary, s: float) -> void:
	var white: bool = b.hit > 0
	var asleep: bool = b.mode in ["sleep", "home"]
	if b.k == "grub":
		var c := Color.WHITE if white else Color("#e8b7c8")
		for i in range(b.segs.size() - 1, -1, -1):
			g.draw_circle(b.segs[i], (11.0 - i * 1.6) * s, INK)
			g.draw_circle(b.segs[i], (8.4 - i * 1.4) * s, c.darkened(0.08 * i))
		g.draw_circle(b.p, 13 * s, INK)
		g.draw_circle(b.p, 10 * s, c)
		var f := Vector2.from_angle(b.a)
		for k in [-1, 1]:
			var side: Vector2 = f.orthogonal() * k
			g.draw_line(b.p + (f * 8 + side * 5) * s, b.p + (f * 18 + side * 3) * s, INK, 4 * s)
			g.draw_circle(b.p + (f * 4 + side * 4.5) * s, 2.4 * s, INK if asleep else RED)
	else:
		if b.mode == "mark":
			g.draw_line(b.p, b.p + Vector2.from_angle(b.a) * 480, Color(RED, 0.25 + 0.2 * sin(g.now * 30)), 22 * s)
		g.draw_set_transform(b.p, b.a, Vector2(s, s * (-1.0 if cos(b.a) < 0 else 1.0)))
		var shell := Color.WHITE if white else Color("#5b5f9c")
		for i in 3:
			var x := -20.0 + 18 * i
			var swing := 6 * sin(g.now * 12 + i * 2) if not asleep else 0.0
			for k in [-1, 1]:
				g.draw_line(Vector2(x, 14 * k), Vector2(x + swing, 36 * k), INK, 6)
		for k in [-1, 1]:
			g.draw_polyline(PackedVector2Array([Vector2(26, 10 * k), Vector2(50, 17 * k), Vector2(60, 4 * k)]), INK, 10)
			g.draw_polyline(PackedVector2Array([Vector2(26, 10 * k), Vector2(49, 16 * k), Vector2(57, 5 * k)]), GOLD, 5)
		g.draw_circle(Vector2(-8, 0), 32, INK)
		g.draw_circle(Vector2(-8, 0), 28, shell)
		g.draw_line(Vector2(-36, 0), Vector2(18, 0), INK, 4)
		g.draw_circle(Vector2(-14, -13), 6, shell.lightened(0.35))
		g.draw_circle(Vector2(24, 0), 17, INK)
		g.draw_circle(Vector2(24, 0), 13.5, shell.darkened(0.25) if not white else shell)
		for k in [-1, 1]:
			g.draw_circle(Vector2(30, 6 * k), 3.6, INK if asleep else RED)
		g.draw_set_transform(Vector2.ZERO)
	if b.hp < b.max:
		g.draw_rect(Rect2(b.p + Vector2(-25, -46) * s, Vector2(50, 7) * s), INK)
		g.draw_rect(Rect2(b.p + Vector2(-23, -44.5) * s, Vector2(46 * maxf(0.0, b.hp) / b.max, 4) * s), RED)
