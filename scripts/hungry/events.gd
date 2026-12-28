extends RefCounted
## События вылазки: колонна, поезд, ярмарка и сирена. Каждое предупреждает о себе заранее;
## съел всё — получи корм и время.

const Tune := preload("res://scripts/hungry/tune.gd")
const INK := Color("#191b32")
const RED := Color("#ed629f")

var g
var plan: Array = []     # [{t, k}] по порядку
var cur := {}            # идущее событие: {k, total, eaten, x}
var cars: Array = []     # {k, p, dir, v, hp, t, hit, c}
var siren := 0.0         # сколько ещё воет сирена
var done := 0            # собрано целиком за вылазку

func _init(game) -> void:
	g = game

func reset() -> void:
	cars = []
	cur = {}
	siren = 0.0
	done = 0
	var pool := ["convoy", "train", "fair"]
	pool.shuffle()
	plan = [{"t": randf_range(14, 18), "k": pool[0]}, {"t": randf_range(38, 43), "k": pool[1]}, {"t": randf_range(62, 66), "k": "siren"}]

func step(dt: float) -> void:
	if not plan.is_empty() and g.clock >= plan[0].t:
		start(plan.pop_front().k)
	if siren > 0:
		siren -= dt
		if siren <= 0:
			cur = {}
	for i in range(cars.size() - 1, -1, -1):
		var c: Dictionary = cars[i]
		c.hit -= dt
		c.p.x += c.dir * c.v * dt
		c.p.y = g.line_at(c.p.x) if c.k in ["loco", "wagon"] else g.stand_at(c.p.x)
		if (c.dir > 0 and c.p.x > g.WW + 60) or (c.dir < 0 and c.p.x < -60):
			cars.remove_at(i)
	if cars.is_empty() and siren <= 0:
		cur = {}

func start(k: String) -> void:
	var info: Dictionary = Tune.EVENTS[k]
	cars = []
	cur = {"k": k, "total": 0, "eaten": 0}
	# едут с дальней стороны: успеваешь занять место
	var dir: float = -1.0 if g.pos.x < g.WW / 2.0 else 1.0
	var from: float = g.WW + 20.0 if dir < 0 else -20.0
	match k:
		"convoy":
			for i in 5:
				add("tanker" if i == 2 else "truck", from - dir * i * 74, dir, 150.0)
		"train":
			for i in 7:
				add("loco" if i == 0 else "wagon", from - dir * i * 80, dir, 300.0)
		"fair":
			var x: float = clampf(g.pos.x + (900 if g.pos.x < g.WW / 2.0 else -900), 400, g.WW - 400)
			for i in 4:
				add("tent", x + (i - 1.5) * 95, 1.0, 0.0)
			for i in 26:
				g.add_folk(x + randf_range(-230, 230), false)
		"siren":
			siren = info.time
			g.call_army(3 + g.stage, 2 + g.stage)
	g.hud.flash(info.say)
	g.snd.play("alarm")

func add(k: String, x: float, dir: float, v: float) -> void:
	cars.append({"k": k, "p": Vector2(x, g.line_at(x)), "dir": dir, "v": v, "hp": Tune.CARS[k].hp, "t": 0.0, "hit": 0.0,
		"c": [Color("#ed8fb4"), Color("#ffd58a"), Color("#a8e6f0"), Color("#d8d2e4")][cars.size() % 4]})
	cur.total += 1

## Бьёт всё, что едет, в круге.
func bite(p: Vector2, r: float, dmg: float) -> void:
	for c in cars.duplicate():
		if c.t > g.clock or absf(c.p.x - p.x) > r + 30 or absf(c.p.y - 14 - p.y) > r + 14:
			continue
		c.t = g.clock + 0.12
		c.hp -= dmg
		c.hit = 0.1
		if c.hp <= 0 and cars.has(c):
			eat(c)

func eat(c: Dictionary) -> void:
	cars.erase(c)
	cur.eaten += 1
	var at: Vector2 = c.p + Vector2(0, -14)
	g.swallow(at, Tune.CARS[c.k].food, RED)
	g.say(at + Vector2(0, -20), "+%d" % roundi(Tune.CARS[c.k].food * g.combo_k()), Color("#a6ed91"))
	g.snd.play("boom")
	if c.k == "tanker":
		blast(at)
	elif c.k == "loco" and cars.size() > 0:
		for q in cars:
			q.v = 0.0
		g.say(at + Vector2(0, -60), "поезд встал!", Color("#ffd58a"), true)
	if not cur.is_empty() and cur.eaten >= cur.total:
		var info: Dictionary = Tune.EVENTS[cur.k]
		done += 1
		g.gain(info.food)
		g.add_time(info.time)
		g.slow = 0.25
		g.hud.flash(info.win + "  +%d с" % info.time)
		g.snd.play("unlock")
		cur = {}

func blast(at: Vector2) -> void:
	g.rings.append({"p": at, "l": 1.2, "r": 170.0})
	g.burst(at, 40, Color("#ffb347"), 520)
	g.shake = 14.0
	g.snd.play("bigboom")
	g.city.bite(at, 150.0, 16.0, 0.6, 0.1)
	bite(at, 90.0, 6.0)

## Где сейчас событие: для стрелки у края экрана.
func mark():
	return null if cars.is_empty() else cars[0].p

func label() -> String:
	if cur.is_empty():
		return ""
	if siren > 0:
		return "Сирена: машины дают время"
	return "%s: %d из %d" % [Tune.EVENTS[cur.k].n, cur.eaten, cur.total]

# ---------- отрисовка ----------
func draw(ci: CanvasItem) -> void:
	for c in cars:
		ci.draw_set_transform(c.p, 0, Vector2(c.dir, 1))
		var body: Color = Color.WHITE if c.hit > 0 else c.c
		match c.k:
			"truck":
				block(ci, -28, -24, 38, 19, body)
				block(ci, 11, -18, 16, 13, Color("#565f8f"))
				ci.draw_rect(Rect2(18, -15, 7, 5), Color("#a8e6f0"))
				wheels(ci, [-20, -8, 18])
			"tanker":
				ci.draw_circle(Vector2(-22, -14), 11, INK)
				ci.draw_circle(Vector2(4, -14), 11, INK)
				ci.draw_rect(Rect2(-22, -25, 26, 22), INK)
				var col := Color.WHITE if c.hit > 0 else RED.lerp(Color("#ffb347"), 0.5 + 0.5 * sin(g.now * 8))
				ci.draw_circle(Vector2(-22, -14), 9, col)
				ci.draw_circle(Vector2(4, -14), 9, col)
				ci.draw_rect(Rect2(-22, -23, 26, 18), col)
				ci.draw_colored_polygon(PackedVector2Array([Vector2(-9, -21), Vector2(-15, -9), Vector2(-3, -9)]), INK)
				block(ci, 13, -18, 15, 13, Color("#565f8f"))
				ci.draw_rect(Rect2(19, -15, 7, 5), Color("#a8e6f0"))
				wheels(ci, [-20, -8, 20])
			"loco":
				block(ci, -36, -34, 30, 28, Color.WHITE if c.hit > 0 else RED)
				block(ci, -8, -25, 38, 19, Color("#565f8f"))
				ci.draw_colored_polygon(PackedVector2Array([Vector2(30, -25), Vector2(42, -5), Vector2(30, -5)]), INK)
				ci.draw_rect(Rect2(-30, -29, 16, 9), Color("#ffe2a6"))
				block(ci, 12, -36, 9, 12, Color("#565f8f"))
				ci.draw_circle(Vector2(33, -14), 4, Color("#ffe2a6"))
				wheels(ci, [-28, -14, 2, 18])
			"wagon":
				ci.draw_rect(Rect2(34, -9, 14, 3), INK)
				block(ci, -36, -30, 70, 24, body)
				for k in 4:
					ci.draw_rect(Rect2(-29 + k * 16, -25, 9, 9), Color("#565f8f"))
				wheels(ci, [-26, -13, 13, 26])
			"tent":
				block(ci, -28, -20, 56, 20, body)
				ci.draw_colored_polygon(PackedVector2Array([Vector2(-36, -19), Vector2(0, -44), Vector2(36, -19)]), INK)
				ci.draw_colored_polygon(PackedVector2Array([Vector2(-31, -21), Vector2(0, -41), Vector2(31, -21)]), RED if c.hit <= 0 else Color.WHITE)
				ci.draw_colored_polygon(PackedVector2Array([Vector2(-11, -21), Vector2(0, -41), Vector2(11, -21)]), Color("#f1f0e8"))
				ci.draw_rect(Rect2(-8, -15, 16, 15), INK)
	ci.draw_set_transform(Vector2.ZERO)

func block(ci: CanvasItem, x: float, y: float, w: float, h: float, col: Color) -> void:
	ci.draw_rect(Rect2(x - 2, y - 2, w + 4, h + 4), INK)
	ci.draw_rect(Rect2(x, y, w, h), col)
	ci.draw_rect(Rect2(x, y + h - 4, w, 4), col.darkened(0.2))

func wheels(ci: CanvasItem, at: Array) -> void:
	for x in at:
		ci.draw_circle(Vector2(x, -4), 5, INK)
		ci.draw_circle(Vector2(x, -4), 2, Color("#a7aecf"))
