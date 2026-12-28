extends RefCounted
## Пробуждение: пять ступеней сложности для спуска на дно. Каждая включает и предыдущие.
## 1 толчки, 2 плиты под базами, 3 толчки чаще от длины, 4 две машины на четвёртом слое, 5 вторая стадия финала.

const Data := preload("res://scripts/data.gd")

const QUAKE := 60.0      # между толчками
const WARN := 2.5
const HASTE := 0.08      # третья ступень: насколько каждый сегмент сверх FREE ускоряет толчки
const FREE := 10
const FASTEST := 20.0
const ROWS := 13         # строк за кадр: обвал идёт волной и не роняет частоту кадров
const BLOCK := 10        # клеток в блоке, который обвал обходит рядом с червём
const PLATE_Y := 56.0    # глубина плиты под базой
const PLATE_W := 46.0

static func fresh() -> Dictionary:
	return {"t": QUAKE, "row": -1, "seed": 0, "keep": {}, "warned": false, "count": 0}

static func interval(g) -> float:
	if g.wake < 3:
		return QUAKE
	return maxf(FASTEST, QUAKE / (1.0 + HASTE * maxi(0, g.worm.segs.size() - FREE)))

static func update(g, dt: float) -> void:
	var q: Dictionary = g.quake
	if q.row >= 0:
		collapse(g, q)
	if g.wake >= 2:
		for e in g.enemies:
			if e.get("plate", false):
				cut(g, e)
	if g.wake < 1 or g.won:
		return
	# запас считается в долях срока: выросший червь сразу приближает толчок
	q.t -= dt * QUAKE / interval(g)
	if q.t <= WARN and not q.warned:
		q.warned = true
		g.snd.play("stuck", 0.0, 0.45)
		g.ui.note("Спящий ворочается", g.RED_NOTE)
		g.tutor.hint("wake_big" if g.wake >= 3 else "wake_quake")
	if q.warned:
		g.shake = maxf(g.shake, 4)
	if q.t <= 0:
		strike(g, q)

static func strike(g, q: Dictionary) -> void:
	q.t = QUAKE
	q.warned = false
	q.count += 1
	q.seed = randi() % 100000
	q.row = Data.GH - 4
	q.keep = {}
	var w: Dictionary = g.worm
	var safe: Array = [w] + w.segs
	for T in g.tails:
		for s in T.segs:
			safe.append({"x": s.fx, "y": s.fy})
	for e in g.enemies:
		if e.k == "chest" or e.k == "digger":
			safe.append(e)
	for s in safe:
		var b := Vector2i(floori(s.x / Data.C / BLOCK), floori(s.y / Data.C / BLOCK))
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				q.keep[b + Vector2i(dx, dy)] = true
	g.shake = maxf(g.shake, 16)
	g.snd.play("bigboom", 300.0, 0.6)
	# свод сыплется рядом с червём: круги видно заранее
	if not w.air:
		for off in [Vector2(w.vx, w.vy) * 0.7, Vector2(150, 40), Vector2(-150, 40)]:
			g.warns.append({"x": clampf(w.x + off.x, 40, Data.WW - 40), "y": clampf(w.y + off.y, 60, Data.WH - 40), "t": 1.3, "d": 9.0})

## Часть нор заваливает: наверху камнем, на дне землёй, иначе отросткам было бы слишком легко застрять.
static func collapse(g, q: Dictionary) -> void:
	var fill := 2 if g.at_bottom() else 3
	for y in range(q.row, maxi(-1, q.row - ROWS), -1):
		var from: int = y * Data.GW
		var i: int = g.grid.find(0, from)
		while i >= 0 and i < from + Data.GW:
			var x: int = i - from
			if y > g.surf[x] + 8 and not q.keep.has(Vector2i(x / BLOCK, y / BLOCK)) and Data.vn(x / 14.0, y / 14.0, q.seed) > 0.45:
				g.grid[i] = fill
			i = g.grid.find(0, i + 1)
	q.row -= ROWS
	g.dirty = true

## Плиту снимает только проход сбоку: голова идёт поперёк, а не вверх.
static func cut(g, e: Dictionary) -> void:
	var w: Dictionary = g.worm
	# w.air не проверяем: после пары ударов под базой воронка, и червь в ней «в воздухе»
	if absf(w.x - e.x) > PLATE_W or absf(w.y - e.y - PLATE_Y) > 32 or absf(w.vx) < absf(w.vy) * 1.2:
		return
	e.plate = false
	g.shake = maxf(g.shake, 9)
	g.snd.play("breach", 200.0, 1.3)
	g.burst(e.x, e.y + PLATE_Y, 26, Color("#c7c9e6"), 260, 0.7)
	g.say(e.x, e.y + PLATE_Y - 24, "плита снята", true, null, "plate")

static func draw_plate(g, e: Dictionary) -> void:
	var y: float = e.y + PLATE_Y
	var beat := 0.5 + 0.5 * sin(g.now * 5)
	g.draw_rect(Rect2(e.x - PLATE_W - 3, y - 9, PLATE_W * 2 + 6, 18), Color("#191b32"))
	g.draw_rect(Rect2(e.x - PLATE_W, y - 6, PLATE_W * 2, 12), Color("#8f97c4"))
	g.draw_rect(Rect2(e.x - PLATE_W, y - 6, PLATE_W * 2, 4), Color("#c7c9e6"))
	for k in range(-2, 3):
		g.draw_circle(Vector2(e.x + k * 19, y + 1), 2.5, Color("#191b32"))
	# стрелки сбоку: заходить отсюда
	for side in [-1.0, 1.0]:
		var p := Vector2(e.x + side * (PLATE_W + 26 + 6 * beat), y)
		g.draw_colored_polygon(PackedVector2Array([p + Vector2(-side * 12, 0), p + Vector2(side * 6, -10), p + Vector2(side * 6, 10)]), Color("#a6ed91", 0.55 + 0.45 * beat))
