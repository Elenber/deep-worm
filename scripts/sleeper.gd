extends RefCounted
## Финальный бой на дне: отростки Спящего. Удар снизу здесь не работает.
## Отросток ползёт за червём, замирает и бросается по прямой. Влетел в камень — застрял: перекуси его.

const Data := preload("res://scripts/data.gd")

const CREEP := 205.0
const TURN := 1.9
const AIM := 0.75        # замер перед броском: время уйти за камень
const LUNGE := 0.75
const LUNGE_SPEED := 660.0
const STUCK := 5.0
const REST := 2.6        # перекушенный отросток вырастает заново
const STEP := 14.0       # между звеньями
const LINKS := 34
const SKIN := Color(0.72, 0.6, 1.0)   # лиловый оттенок: отросток не спутать с червём
const BITE := 27.0       # как близко голова достаёт до шеи
const NECK := [3, 22]    # какие звенья можно перекусить
const CORE := 0.09       # доля прочности за укус, с рывком больше
const CORE_DASH := 0.12
const SECOND := 0.5      # с какой долей прочности он поднимается второй раз
const HASTE := 0.45      # насколько отростки быстрее к концу боя

static func make(g, hp: float) -> Dictionary:
	var e: Dictionary = g.mk_enemy("boss", g.worm.x + 420, 760, hp, {"pump": false, "deep": true, "st": "move", "open": false, "t": 0.0,
		"cd": 0.0, "arms": [], "stage": 1})
	arena(g)
	e.arms.append(sprout(g, 1.5))
	return e

## Дно: сплошная порода с крупными валунами, на которых и держится весь бой.
static func arena(g) -> void:
	var placed: Array = []
	for i in 400:
		if placed.size() >= 46:
			break
		var p := Vector2(120 + randf() * (Data.WW - 240), 150 + randf() * (Data.WH - 300))
		if p.distance_to(Vector2(g.worm.x, g.worm.y)) < 130 or placed.any(func(q): return p.distance_to(q) < 190):
			continue
		placed.append(p)
		boulder(g, p, 44 + randf() * 30)

static func boulder(g, p: Vector2, r: float) -> void:
	var n := ceili(r / Data.C)
	var c := Vector2i(p / Data.C)
	for dy in range(-n, n + 1):
		for dx in range(-n, n + 1):
			var m: int = g.get_cell(c.x + dx, c.y + dy)
			var edge: float = r * (0.86 + 0.14 * sin(atan2(dy, dx) * 5.0 + p.x))
			if m != 5 and Vector2(dx, dy).length() * Data.C < edge:
				g.setc(c.x + dx, c.y + dy, 3)

static func sprout(g, wait: float) -> Dictionary:
	return {"st": "rest", "t": wait, "x": -999.0, "y": -999.0, "a": 0.0, "pts": [], "cut": [], "cutT": 0.0, "cd": 0.0}

static func rise(g, m: Dictionary) -> void:
	var w: Dictionary = g.worm
	var a := randf() * TAU
	var p := Vector2(w.x, w.y) + Vector2.from_angle(a) * 460
	if p.x < 80 or p.x > Data.WW - 80:
		p.x = w.x - (p.x - w.x)
	if p.y < 120 or p.y > Data.WH - 80:
		p.y = w.y - (p.y - w.y)
	m.x = clampf(p.x, 60, Data.WW - 60)
	m.y = clampf(p.y, 100, Data.WH - 60)
	m.a = atan2(w.y - m.y, w.x - m.x)
	m.pts = [Vector2(m.x, m.y)]
	m.st = "creep"
	m.t = 2.0 + randf()
	# рядом с червём поднимается новый валун: без камня бой не выиграть
	var side := Vector2.from_angle(m.a + (PI / 2 if randf() < 0.5 else -PI / 2)) * 210
	var at := Vector2(w.x, w.y) + side
	if at.x > 120 and at.x < Data.WW - 120 and at.y > 140 and at.y < Data.WH - 120 and w.segs.all(func(s): return Vector2(s.x, s.y).distance_to(at) > 80):
		boulder(g, at, 50)

static func rock_at(g, x: float, y: float) -> int:
	var n := 0
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			n += int(g.get_cell(floori(x / Data.C) + dx, floori(y / Data.C) + dy) == 3)
	return n

## Ход в мягкой породе: камень и руду отросток обходит, а не грызёт.
static func dig(g, x: float, y: float) -> void:
	var cx := floori(x / Data.C)
	var cy := floori(y / Data.C)
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var m: int = g.get_cell(cx + dx, cy + dy)
			if dx * dx + dy * dy <= 5 and (m == 1 or m == 2):
				g.setc(cx + dx, cy + dy, 0)

static func want(e: Dictionary) -> int:
	var k: float = e.hp / e.max
	if e.stage == 2:
		return 3
	return 1 if k > 0.66 else (2 if k > 0.3 else 3)

static func update(g, e: Dictionary, dt: float) -> void:
	var w: Dictionary = g.worm
	while e.arms.size() < want(e):
		e.arms.append(sprout(g, 1.0))
	e.open = false
	e.st = "move"
	var rage: float = 1.0 + HASTE * (1.0 if e.stage == 2 else 1.0 - e.hp / e.max)
	var near := 1e9
	for m in e.arms:
		m.t -= dt
		m.cd -= dt
		m.cutT = maxf(0.0, m.cutT - dt)
		match m.st:
			"rest":
				if m.t <= 0:
					rise(g, m)
				continue
			"creep":
				var d := Data.wrap_angle(atan2(w.y - m.y, w.x - m.x) - m.a)
				# приманка уводит отросток за собой
				var lure = g.decoy_near(m.x, 500)
				if lure:
					d = Data.wrap_angle(atan2(lure.y - m.y, lure.x - m.x) - m.a)
				m.a += clampf(d, -TURN * rage * dt, TURN * rage * dt)
				move(g, m, CREEP * rage * dt)
				if m.t <= 0 and Vector2(w.x - m.x, w.y - m.y).length() < 380:
					m.st = "aim"
					m.t = AIM / rage
					g.snd.play("stuck", g.far(m.x, m.y), 0.6)
			"aim":
				e.st = "drill"
				var d := Data.wrap_angle(atan2(w.y - m.y, w.x - m.x) - m.a)
				# последние мгновения прицел уже не меняется
				if m.t > 0.3:
					m.a += clampf(d, -4.0 * dt, 4.0 * dt)
				if m.t <= 0:
					m.st = "lunge"
					m.t = LUNGE
					g.snd.play("dash", g.far(m.x, m.y))
			"lunge":
				e.st = "drill"
				move(g, m, LUNGE_SPEED * dt)
				if rock_at(g, m.x, m.y) >= 14:
					m.st = "stuck"
					m.t = STUCK
					g.shake = maxf(g.shake, 10)
					g.burst(m.x, m.y, 20, Color("#7886af"), 260, 0.6)
					g.snd.play("stuck", g.far(m.x, m.y))
					g.ui.flash(Story.STUCK[3], 1.8)
				elif m.t <= 0:
					m.st = "creep"
					m.t = (1.4 + randf()) / rage
			"stuck":
				e.open = true
				if bitten(m, w):
					bite(g, e, m)
					if e.hp <= 0:
						return
					continue
				if m.t <= 0:
					m.st = "creep"
					m.t = 1.2
					m.a += PI * 0.75
		touch(g, m, w)
		if not g.running:
			return
		var far: float = Vector2(m.x - w.x, m.y - w.y).length() - (2000.0 if m.st == "stuck" else 0.0)
		if far < near:
			near = far
			e.x = m.x
			e.y = m.y

static func move(g, m: Dictionary, step: float) -> void:
	m.x += cos(m.a) * step
	m.y += sin(m.a) * step
	if m.x < 40 or m.x > Data.WW - 40:
		m.a = PI - m.a
		m.x = clampf(m.x, 40, Data.WW - 40)
	if m.y < 70 or m.y > Data.WH - 40:
		m.a = -m.a
		m.y = clampf(m.y, 70, Data.WH - 40)
	dig(g, m.x, m.y)
	var p := Vector2(m.x, m.y)
	if m.pts[0].distance_to(p) >= STEP:
		m.pts.push_front(p)
		if m.pts.size() > LINKS:
			m.pts.resize(LINKS)

static func bitten(m: Dictionary, w: Dictionary) -> bool:
	for i in range(NECK[0], mini(NECK[1], m.pts.size())):
		if m.pts[i].distance_to(Vector2(w.x, w.y)) < BITE:
			m["at"] = i
			return true
	return false

static func bite(g, e: Dictionary, m: Dictionary) -> void:
	var dash: bool = g.was_boost
	g.boss_strikes += 1
	g.boss_hits += 1
	var k: float = (CORE_DASH if dash else CORE) * (1.5 if g.under_t >= Data.AMBUSH_TIME else 1.0)
	if k > CORE_DASH:
		g.under_t = 0.0
	var dmg := ceili(e.max * k)
	g.dmg_enemy(e, dmg, "core")
	var p: Vector2 = m.pts[m.at]
	g.shake = 18
	g.burst(p.x, p.y, 44, Color("#a6ed91"), 340, 0.9)
	g.rings.append({"x": p.x, "y": p.y, "l": 1.0, "r": 120.0})
	g.say(p.x, p.y - 40, "−%d" % dmg, true, null, "strike")
	g.snd.play("breach", 0.0, 0.8)
	m.cut = m.pts
	m.cutT = 0.9
	m.pts = []
	m.st = "rest"
	m.t = REST
	if e.stage == 2:
		crumble(g, Vector2(m.x, m.y))
	elif e.hp <= 0 and g.wake >= 5:
		wake_up(g, e)

## Пятая ступень: вместо гибели он просыпается, и три отростка поднимаются сразу.
static func wake_up(g, e: Dictionary) -> void:
	e.stage = 2
	e.hp = e.max * SECOND
	for i in e.arms.size():
		var m: Dictionary = e.arms[i]
		if m.st != "rest":
			m.cut = m.pts
			m.cutT = 0.9
			m.pts = []
			m.st = "rest"
		m.t = 2.5 + i * 0.8
	g.shake = 30
	g.snd.play("bigboom", 0.0, 0.5)
	g.ui.flash(Story.STAGE, 3.5)

## Проснувшийся крошит валун, в котором застрял: за одним камнем весь бой не простоять.
static func crumble(g, p: Vector2) -> void:
	var c := Vector2i(p / Data.C)
	for dy in range(-12, 13):
		for dx in range(-12, 13):
			if dx * dx + dy * dy <= 144 and g.get_cell(c.x + dx, c.y + dy) == 3:
				g.setc(c.x + dx, c.y + dy, 2)
	g.burst(p.x, p.y, 24, Color("#7886af"), 280, 0.7)

static func touch(g, m: Dictionary, w: Dictionary) -> void:
	if m.st == "stuck" or m.st == "rest" or m.cd > 0:
		return
	var hard: bool = m.st == "lunge"
	var tip := Vector2(m.x, m.y)
	if tip.distance_to(Vector2(w.x, w.y)) < 28:
		m.cd = 0.9
		g.hit_head(24 if hard else 10, "отросток")
		return
	for i in range(1, m.pts.size()):
		if m.pts[i].distance_to(Vector2(w.x, w.y)) < 22:
			m.cd = 0.9
			g.hit_head(6, "отросток")
			return
	for i in w.segs.size():
		if tip.distance_to(Vector2(w.segs[i].x, w.segs[i].y)) < 24:
			m.cd = 0.9
			g.hit_seg(i, 20 if hard else 9)
			return

static func draw(g, e: Dictionary, flash: bool) -> void:
	for m in e.arms:
		if m.cutT > 0:
			body(g, m.cut, m.cutT / 0.9 * 0.8, false, flash)
		if m.st == "rest":
			continue
		var tip := Vector2(m.x, m.y)
		var dir := Vector2.from_angle(m.a)
		if m.st == "aim":
			g.draw_dashed_line(tip, tip + dir * LUNGE_SPEED * LUNGE, Color(0.93, 0.38, 0.62, 0.35 + 0.5 * (1.0 - m.t / AIM)), 4, 12)
		body(g, [tip] + m.pts, 1.0, m.st == "stuck", flash)
		# бутон на конце: закрытый глаз, в броске он раскрывается
		var hot: bool = m.st == "aim" or m.st == "lunge"
		var tint := Color(2.2, 2.2, 2.2) if flash else (SKIN if not hot else Color(1.0, 0.8, 1.0))
		if g.worm_part("arm_tip_hot" if hot else "arm_tip", tip + dir * 6, 96, m.a, tint):
			mark(g, m)
			continue
		var side := dir.orthogonal()
		var wide := 13.0 if not hot else 17.0
		for q in [[4.0, Color("#191b32")], [0.0, Color("#f1f0e8")]]:
			var o: float = q[0]
			g.draw_colored_polygon(PackedVector2Array([tip + dir * (30 + o), tip + side * (wide + o), tip - dir * (14 + o), tip - side * (wide + o)]), q[1])
		g.draw_line(tip - dir * 6, tip + dir * 18, Color("#ed629f") if hot else Color("#4f3f86"), 5 if hot else 3)
		mark(g, m)

## Куда кусать застрявший отросток.
static func mark(g, m: Dictionary) -> void:
	if m.st == "stuck":
		var at: Vector2 = m.pts[mini(9, m.pts.size() - 1)]
		g.draw_arc(at, 30 + 4 * sin(g.now * 10), 0, TAU, 28, Color("#a6ed91"), 3)
		g.text(at.x, at.y - 52, "перекуси: %d с" % ceili(m.t), 14, Color.WHITE, false)

static func body(g, pts: Array, alpha: float, soft: bool, flash: bool) -> void:
	var beat := 0.5 + 0.5 * sin(g.now * 9)
	if g.Art.tex("arm_link") != null:
		# звено через точку: чешуя соседей перекрывается, как у змеи
		for i in range((pts.size() - 1) / 2 * 2, 0, -2):
			var k := float(i) / LINKS
			var a := alpha * minf(1.0, (1.0 - k) * 2.2 + 0.1)
			var weak: bool = soft and i >= NECK[0] and i < NECK[1]
			var c := Color(2.2, 2.2, 2.2) if flash else SKIN
			if weak:
				c = Color(0.75, 1.05, 0.75).lerp(Color(1.1, 1.6, 1.1), beat)
			var to: Vector2 = pts[i - 1] - pts[mini(i + 1, pts.size() - 1)]
			g.worm_part("arm_link_weak" if weak else "arm_link", pts[i], 46 + 12 * minf(1.0, k * 2.0), to.angle(), Color(c, a))
		return
	for pass_i in 2:
		for i in range(pts.size() - 1, 0, -1):
			var k := float(i) / LINKS
			var a := alpha * minf(1.0, (1.0 - k) * 2.2 + 0.1)
			var r := 9.0 + 9.0 * minf(1.0, k * 2.0)
			if pass_i == 0:
				g.draw_circle(pts[i], r + 4, Color(0.1, 0.105, 0.2, a))
				continue
			var c := Color("#cfd3ee") if i % 2 == 0 else Color("#7f78bd")
			if soft and i >= NECK[0] and i < NECK[1]:
				c = c.lerp(Color("#a6ed91"), 0.45 + 0.45 * beat)
			if flash:
				c = Color.WHITE
			g.draw_circle(pts[i], r, Color(c, a))
