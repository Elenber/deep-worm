extends RefCounted
## События захода: колонна, поезд, ярмарка, корабль. Съел всё целиком — получи корм и здоровье.

const Tune := preload("res://scripts/hungry/tune.gd")
const WIDE := {"truck": 62.0, "tanker": 68.0, "loco": 84.0, "wagon": 82.0, "ship": 71.0, "tent": 76.0}   # ширина картинок
const RED := Color("#ed629f")

var g
var next_t := 0.0
var cur := {}            # идущее событие: {k, total, eaten, x}
var cars: Array = []     # {k, p, dir, v, hp, t, hit, c}
var done := 0            # собрано целиком за заход

func _init(game) -> void:
	g = game

func reset() -> void:
	cars = []
	cur = {}
	next_t = g.clock + randf_range(16, 22)

func step(dt: float) -> void:
	if cur.is_empty() and g.clock >= next_t and not g.map.events.is_empty():
		start(g.map.events.pick_random())
	for i in range(cars.size() - 1, -1, -1):
		var c: Dictionary = cars[i]
		c.hit -= dt
		c.p.x += c.dir * c.v * dt
		c.p.y = g.line_at(c.p.x) if c.k in ["loco", "wagon", "ship"] else g.stand_at(c.p.x)
		if (c.dir > 0 and c.p.x > minf(g.right() + 60.0, g.pos.x + 3000)) or (c.dir < 0 and c.p.x < maxf(-60.0, g.pos.x - 3000)):
			cars.remove_at(i)
	if cars.is_empty() and not cur.is_empty():
		close()

func close() -> void:
	cur = {}
	next_t = g.clock + (randf_range(3, 6) if g.lands.on("depot") else randf_range(5, 9) if g.boss.on else randf_range(24, 34))

func start(k: String) -> void:
	var info: Dictionary = Tune.EVENTS[k]
	cars = []
	cur = {"k": k, "total": 0, "eaten": 0}
	# едут навстречу с той стороны, где больше города, и начинают за краем экрана
	var dir: float = -1.0 if g.pos.x < g.right() / 2.0 else 1.0
	var from: float = clampf(g.pos.x - dir * (640.0 / g.cam.zoom.x + 420.0), -20.0, g.right() + 20.0)
	match k:
		"convoy":
			for i in 5:
				add("tanker" if i == 2 else "truck", from - dir * i * 74, dir, 150.0)
		"train":
			for i in 7:
				add("loco" if i == 0 else "wagon", from - dir * i * 80, dir, 300.0)
		"ship":
			for i in 5:
				add("ship", from - dir * i * 70, dir, 130.0)
		"fair":
			var x: float = clampf(g.pos.x - dir * 1000, 400, g.right() - 400)
			for i in 4:
				add("tent", x + (i - 1.5) * 95, 1.0, 0.0)
			for i in 26:
				g.add_folk(x + randf_range(-230, 230), false)
	g.hud.flash(info.say)
	g.snd.play("unlock")

func add(k: String, x: float, dir: float, v: float) -> void:
	cars.append({"k": k, "p": Vector2(x, g.line_at(x)), "dir": dir, "v": v, "hp": Tune.CARS[k].hp, "t": 0.0, "hit": 0.0, "i": cars.size(),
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
	g.agony.ate(2)
	g.maws.ate("foe")
	var at: Vector2 = c.p + Vector2(0, -14)
	g.swallow(at, Tune.CARS[c.k].food, RED, Tune.FOE_MEAL)
	g.say(at + Vector2(0, -20), "+%d" % roundi(Tune.CARS[c.k].food * g.combo_k() * g.tasty()), Color("#a6ed91"))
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
		g.arms.count(cur.k)
		g.gain(info.food * g.tasty())
		var more: float = info.heal
		g.mend(more)
		g.slow = 0.25
		g.hud.flash(info.win + "  +%d здоровья" % more)
		g.snd.play("unlock")
		close()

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

# ---------- отрисовка ----------
func draw() -> void:
	# корпус корабля цельный: на склоне все секции стоят на одной высоте
	var deck := 0.0
	for c in cars:
		deck += c.p.y / cars.size()
	for c in cars:
		var at: Vector2 = c.p + Vector2(0, 2)
		var art: String = c.k
		var tint := Color.WHITE
		match c.k:
			"ship":
				# корпус из пяти секций: нос, три трюма с контейнерами, корма с рубкой
				art = "ship_bow" if c.i == 0 else "ship_stern" if c.i == 4 else "ship_hold"
				at.y = deck + 6
			"truck", "wagon":
				tint = Color.WHITE.lerp(c.c, 0.4)
			"tanker":
				var k: float = 1.15 + 0.2 * sin(g.now * 8)
				tint = Color(k, k, k)
		g.part(art, at, WIDE[c.k], 0, true, Color(2.4, 2.4, 2.4) if c.hit > 0 else tint, Vector2(c.dir, 1))
