extends RefCounted
## Газовый ствол: карманы газа под землёй. Рывок, выстрел или взрыв поджигает газ,
## через FUSE секунд он рвётся и бьёт вверх, по всему, что стоит над карманом. Потом карман наполняется снова.

const Data := preload("res://scripts/data.gd")

const COUNT := 20
const FUSE := 0.7        # успеваешь проскочить рывком; длинный хвост опалит
const BLAST := 100.0
const HURT := 11.0       # голове и каждому сегменту рядом
const DMG := 70.0        # врагам
const VENT := 320.0      # с такой глубины пламя ещё достаёт до поверхности
const REFILL := 25.0
const READY := 0.6       # полупустой карман не горит
const JAM := 20.0        # Комбайн нельзя заклинить чаще

const AMBER := Color("#ffcf7a")
const BODY := Color("#d99a5b")
const DIM := Color("#6b5570")  # выгоревший карман
const INK := Color("#191b32")

static func fill(g) -> void:
	g.gas = []
	if g.shaft != "gas":
		return
	for e in g.enemies:
		if e.k == "base":
			put(g, e.x + randf_range(-20, 20), 180.0)
	for i in 200:
		if g.gas.size() >= COUNT:
			break
		var x := 120 + randf() * (Data.WW - 240)
		# у босса карманы ближе к поверхности: ими его и ловят
		put(g, x, randf_range(160, 230) if g.layer >= g.run_layers else randf_range(150, 700))

static func put(g, x: float, deep: float) -> void:
	var at := Vector2(x, minf(g.surface_at(x) + deep, Data.WH - 120))
	if at.distance_to(Vector2(g.worm.x, g.worm.y)) < 260 or g.gas.any(func(q): return Vector2(q.x, q.y).distance_to(at) < 210):
		return
	var r := randf_range(46, 62)
	g.gas.append({"x": at.x, "y": at.y, "r": r, "amt": 1.0, "fuse": 0.0, "ph": randf() * TAU})
	g.carve(at.x, at.y, roundi(r * 0.75 / Data.C), false)

static func lit(q: Dictionary) -> bool:
	return q.fuse > 0

static func light(g, q: Dictionary) -> void:
	if lit(q) or q.amt < READY:
		return
	q.fuse = FUSE
	g.snd.play("steam", g.far(q.x, q.y), 1.5)

## Огонь в точке: поджигает карман или струйку газа над ним.
static func spark(g, x: float, y: float, r := 0.0) -> void:
	for q in g.gas:
		if lit(q) or q.amt < READY:
			continue
		if Vector2(q.x - x, q.y - y).length() < q.r + r or (absf(q.x - x) < 20 + r and vents(g, q) and absf(g.surface_at(q.x) - 12 - y) < 24 + r):
			light(g, q)

static func vents(g, q: Dictionary) -> bool:
	return q.y - g.surf[clampi(floori(q.x / Data.C), 0, Data.GW - 1)] * Data.C < VENT

static func update(g, dt: float) -> void:
	if g.gas.is_empty():
		return
	var w: Dictionary = g.worm
	var head := Vector2(w.x, w.y)
	for b in g.bullets:
		spark(g, b.x, b.y)
	for q in g.gas:
		var d := Vector2(q.x, q.y).distance_to(head)
		if d < 260:
			g.tutor.hint("shaft_gas")
		if g.was_boost and d < q.r:
			light(g, q)
		if lit(q):
			q.fuse -= dt
			if q.fuse <= 0:
				q.fuse = 0.0
				q.amt = 0.0
				blow(g, q)
				if not g.running:
					return
		else:
			q.amt = minf(1.0, q.amt + dt / REFILL)

static func blow(g, q: Dictionary) -> void:
	g.explode(q.x, q.y, BLAST, DMG, true)
	g.snd.play("bigboom", g.far(q.x, q.y) * 0.7)
	g.rings.append({"x": q.x, "y": q.y, "l": 1.0, "r": BLAST * 1.3})
	if vents(g, q):
		var top: float = g.surface_at(q.x)
		for k in 6:
			g.burst(q.x, lerpf(q.y, top - 50, k / 5.0), 5, AMBER, 190, 0.6)
		for e in g.enemies.duplicate():
			if e.hp <= 0 or e.k in ["chest", "digger", "drone"] or absf(e.x - q.x) > q.r + g.hb(e)[0] * 0.5 or e.y > q.y:
				continue
			# до ближних уже дотянулся сам взрыв
			if Vector2(e.x - q.x, e.y - g.hb(e)[2] - q.y).length() >= BLAST + g.hb(e)[0] * 0.5:
				g.dmg_enemy(e, DMG)
			if e.k == "boss":
				jam(g, e)
	g.damage_near(q.x, q.y, BLAST, HURT)

## Взрыв под Комбайном заклинивает бур раньше срока.
static func jam(g, e: Dictionary) -> void:
	if e.has("deep") or e.pump or e.st == "stuck" or g.now < e.get("jam", -1.0):
		return
	e["jam"] = g.now + JAM
	e.st = "stuck"
	e.t = Data.BOSS_STUCK * 0.75
	e.open = true
	g.pack_ground(e)
	g.snd.play("stuck")
	g.ui.flash(Story.JAM, 2.6)

static func draw(g) -> void:
	var vs: float = g.get_viewport_rect().size.x
	for q in g.gas:
		if q.x < g.cam.x - 120 or q.x > g.cam.x + vs + 120:
			continue
		var c := Vector2(q.x, q.y)
		var k: float = q.amt
		if lit(q):
			var f: float = 1.0 - q.fuse / FUSE
			g.draw_circle(c, BLAST, Color(0.93, 0.38, 0.62, 0.12 + 0.22 * f))
			g.draw_arc(c, BLAST, 0, TAU, 40, Color("#ed629f"), 3)
			g.draw_circle(c, q.r * (0.5 + 0.6 * f), Color(1, 0.95, 0.8, 0.5 + 0.4 * f))
			continue
		# клубы: тёмная обводка, как у остального арта, и светлая середина
		for pass_n in 3:
			for i in 6:
				var a: float = q.ph + i * TAU / 6 + 0.35 * sin(i * 2.7 + q.ph) + 0.12 * sin(g.now * 0.7 + i)
				var p: Vector2 = c + Vector2.from_angle(a) * q.r * 0.52 * (0.3 + 0.7 * k) + Vector2(0, 3 * sin(g.now * 1.6 + i))
				var r: float = q.r * (0.42 + 0.13 * sin(q.ph * 3 + i * 1.9) + 0.03 * sin(g.now * 1.3 + i * 2)) * (0.3 + 0.7 * k)
				match pass_n:
					0: g.draw_circle(p, r + 3.5, INK)
					1: g.draw_circle(p, r, DIM.lerp(BODY, k))
					2: g.draw_circle(p + Vector2(-r, -r) * 0.16, r * 0.62, DIM.lerp(AMBER, k))
			if pass_n > 0:
				g.draw_circle(c, q.r * (0.42 if pass_n == 1 else 0.3) * (0.3 + 0.7 * k), DIM.lerp(BODY if pass_n == 1 else AMBER, k))
		if k < READY:
			continue
		for i in 3:
			var t := fmod(g.now * 0.5 + i / 3.0 + q.ph, 1.0)
			g.draw_circle(c + Vector2(sin(t * 7 + i * 2) * q.r * 0.4, q.r * (0.5 - t)), 3.5, Color(1, 0.96, 0.84, 0.8))
		if vents(g, q):
			var y: float = g.surface_at(q.x)
			for i in 4:
				var t := fmod(g.now * 0.45 + i / 4.0 + q.ph, 1.0)
				g.draw_circle(Vector2(q.x + sin(t * 6 + i) * 7, y - t * 34), 3 + 4 * t, Color(AMBER, 0.75 * (1 - t)))
