extends RefCounted
## Особые цели слоя: трубопровод, конвой, застывшая песня. Баз на таком слое меньше, но их тоже надо разрушить.
## Состояние лежит в g.quest. Провал не кончает забег: вместо цели приходят ещё две базы.

const Data := preload("res://scripts/data.gd")

const CHANCE := 0.6      # доля слоёв с особой целью; хотя бы одна за забег будет всегда

const LINES := [4, 5, 5]  # труб в каждой ветке: перекрыл одну — люди пускают запасную
const GAP := 560.0       # между трубами
const PULSE := 7.0       # со второй ветки трубы бьют давлением, как у Насоса
const WARN := 1.2
const REACH := 46.0
const TOP := 90.0        # трубу можно грызть между этими глубинами
const DEEP := 460.0
const BITES := 2         # рывок снимает сразу два
const MEND := 24.0

const TRUCKS := 12       # первая половина едет с одной стороны, вторая — с другой
const EVERY := 6.0       # между машинами колонны
const MAY_PASS := 3      # столько машин можно упустить

const NOTES := 11
const AT_ONCE := 2
const FAR := 900.0       # новая нота звучит не ближе
const MAY_LOSE := 4
const CHEW := 6.0        # сколько копатель грызёт ноту
const THIEF_EVERY := 12.0

## Какая цель будет на слое n; пустая строка — обычные базы.
static func pick(g, n: int) -> String:
	var last: int = g.run_layers - (2 if g.wake >= 4 and g.shaft == "deep" else 1)
	# в самом первом забеге игрок ещё учится бить базы
	if n < 2 or n > last or (int(g.meta.act) < 2 and g.meta.log.is_empty()):
		return ""
	if randf() > CHANCE and not (n == last and g.tally.goals.is_empty()):
		return ""
	var pool: Array = Data.GOALS.keys().filter(func(k): return not g.tally.goals.has(k))
	return pool.pick_random() if not pool.is_empty() else ""

static func make(g, id: String) -> Dictionary:
	if id == "":
		return {}
	g.tally.goals.append(id)
	var q := {"id": id, "done": 0, "lost": 0, "need": 0, "t": 0.0}
	match id:
		"pipes":
			for n in LINES:
				q.need += n
			q["line"] = 0
			lay(q)
		"convoy":
			q.need = TRUCKS - MAY_PASS
			q["left"] = TRUCKS
			q["dir"] = 1.0 if randf() < 0.5 else -1.0
			q.t = 2.5
		"song":
			q.need = NOTES
			q["notes"] = []
			for i in AT_ONCE:
				sing(g, q)
			q.t = 3.0
	return q

## Новая ветка: трубы встают на другие места.
static func lay(q: Dictionary) -> void:
	var n: int = LINES[q.line]
	q["pulse"] = PULSE
	q["pipes"] = range(n).map(func(i): return {"x": Data.WW / 2.0 + (i - (n - 1) / 2.0) * GAP + randf_range(-110, 110), "hp": BITES, "cut": 0.0, "cd": 0.0, "side": 0.0, "at": 260.0})

static func left(q: Dictionary) -> int:
	return maxi(0, q.need - q.done) if not q.is_empty() else 0

static func update(g, dt: float) -> void:
	var q: Dictionary = g.quest
	if q.is_empty() or left(q) == 0:
		return
	g.tutor.hint("goal_" + q.id)
	match q.id:
		"pipes": pipes(g, q, dt)
		"convoy": convoy(g, q, dt)
		"song": song(g, q, dt)
	if g.quest.is_empty():
		return
	if left(q) == 0:
		g.ui.show_bossbar(false)
		var n: int = g.enemies.filter(func(e): return e.k == "base").size()
		if n > 0:
			g.snd.play("clear")
			g.ui.flash("%s: готово!\nОсталось баз: %d" % [Data.GOALS[q.id].n, n], 2.6)
		return
	g.ui.update_boss(float(q.done) / q.need, status(q), Data.GOALS[q.id].n)

static func status(q: Dictionary) -> String:
	match q.id:
		"pipes": return "— ветка %d из %d, целых труб: %d%s" % [q.line + 1, LINES.size(), alive(q), " — выброс! Прочь от труб" if hot(q) else ""]
		"convoy": return "— остановлено %d из %d, ушло %d" % [q.done, q.need, q.lost]
	return "— собрано нот %d из %d, потеряно %d" % [q.done, q.need, q.lost]

static func fail(g, text: String) -> void:
	g.quest = {}
	g.ui.show_bossbar(false)
	g.ui.flash(text + "\nЛюди подвели ещё две базы", 3.0)
	g.snd.play("alarm")
	for side in [-1.0, 1.0]:
		var x: float = g.worm.x + side * 700
		if x < 200 or x > Data.WW - 200:
			x = g.worm.x - side * 1250
		g.add_base(clampf(x, 200, Data.WW - 200), false)


# ---------- трубопровод ----------
static func pipes(g, q: Dictionary, dt: float) -> void:
	var w: Dictionary = g.worm
	for p in q.pipes:
		p.cd -= dt
		if p.cut > 0:
			p.cut -= dt
			if p.cut <= 0:
				p.hp = BITES
				g.ui.note("Трубу починили", g.RED_NOTE)
			continue
		var y: float = w.y - g.surface_at(p.x)
		var side := signf(w.x - p.x)
		var crossed: bool = side != p.side or absf(w.x - p.x) < 10
		p.side = side
		if crossed and p.cd <= 0 and absf(w.x - p.x) < 40 and y > TOP and y < DEEP:
			bite(g, p, w.y, 2 if g.was_boost else 1)
		for s in w.segs:
			var deep: float = s.y - g.surface_at(p.x)
			if s.t == "cutter" and p.cut <= 0 and p.cd <= 0 and absf(s.x - p.x) < 16 and deep > TOP and deep < DEEP:
				bite(g, p, s.y, 1)
	var before := 0
	for i in q.line:
		before += LINES[i]
	q.done = before + LINES[q.line] - alive(q)
	if alive(q) == 0 and q.line < LINES.size() - 1:
		q.line += 1
		lay(q)
		g.snd.play("alarm")
		g.ui.flash("Ветка перекрыта!\nЛюди пустили запасную" if q.line == 1 else "Последняя ветка!", 2.4)
		return
	if q.line == 0:
		return
	q.pulse -= dt
	if q.pulse <= 0:
		q.pulse = PULSE
		blow(g, q)

static func alive(q: Dictionary) -> int:
	return q.pipes.filter(func(p): return p.cut <= 0).size()

static func hot(q: Dictionary) -> bool:
	return q.line > 0 and q.pulse < WARN

static func blow(g, q: Dictionary) -> void:
	var w: Dictionary = g.worm
	for p in q.pipes:
		if p.cut > 0:
			continue
		var y: float = g.surface_at(p.x)
		g.snd.play("steam", g.far(p.x, y + 200))
		for k in 8:
			g.burst(p.x, y + TOP + k * (DEEP - TOP) / 8, 3, Color("#ed629f"), 200, 0.5)
		var hit := func(x: float, at: float) -> bool: return absf(x - p.x) < REACH and at > y + TOP - 60 and at < y + DEEP + 30
		if hit.call(w.x, w.y):
			g.hit_head(10, "насос")
		for i in range(w.segs.size() - 1, -1, -1):
			if i < w.segs.size() and hit.call(w.segs[i].x, w.segs[i].y):
				g.hit_seg(i, 7)

static func bite(g, p: Dictionary, y: float, n: int) -> void:
	p.cd = 0.6
	p.hp -= n
	p.at = y - g.surface_at(p.x)
	g.shake = maxf(g.shake, 7)
	g.burst(p.x, y, 16, Color("#a6ed91"), 240, 0.6)
	if p.hp > 0:
		g.snd.play("stuck", 300.0, 1.4)
		g.say(p.x, y - 24, "ещё укус", true, Color("#c7c9e6"), "pipe")
		return
	p.cut = MEND
	g.snd.play("breach", 200.0, 1.3)
	g.say(p.x, y - 24, "труба перегрызена", true, null, "pipe")


# ---------- конвой ----------
static func convoy(g, q: Dictionary, dt: float) -> void:
	q.t -= dt
	if q.left > 0 and q.t <= 0:
		q.t = EVERY
		q.left -= 1
		if q.left == TRUCKS / 2 - 1:
			q.dir = -q.dir
			g.ui.note("Вторая колонна идёт навстречу", g.RED_NOTE)
		var x: float = 40.0 if q.dir > 0 else Data.WW - 40.0
		g.enemies.append(g.mk_enemy("tank", x, g.surface_at(x), 50.0 + g.layer * 20, {"vy": 0.0, "cd": 2.0, "dir": q.dir, "cargo": true, "gone": false}))
	for e in g.enemies.filter(func(e): return e.get("gone", false)):
		g.enemies.erase(e)
		q.lost += 1
		g.ui.note("Машина ушла", g.RED_NOTE)
	if q.lost > MAY_PASS:
		for e in g.enemies:
			e.erase("cargo")  # остаток колонны становится обычными танками
		fail(g, "Конвой ушёл.")

## Машина конвоя: едет только вперёд, целиком не глотается, снизу пробивается с одного удара.
static func drive(g, e: Dictionary, dt: float) -> void:
	var w: Dictionary = g.worm
	e.y = minf(g.surface_at(e.x), minf(g.surface_at(e.x - 14), g.surface_at(e.x + 14)))
	e.x += e.dir * (56 + g.layer * 4) * dt
	if e.x < 25 or e.x > Data.WW - 25:
		e.gone = true
		return
	e.cd -= dt
	var tgt = g.nearest_exposed(e.x, e.y - 12, 400)
	if tgt and e.cd <= 0:
		e.cd = 2.0
		g.shoot_at(e.x, e.y - 14, tgt, 380, 6)
	if Vector2(w.x - e.x, w.y - e.y + 8).length() < 32:
		g.dmg_enemy(e, Data.HEADS[g.head_kind].ram * 1.5 * dt, "ram")

static func stopped(g) -> void:
	if g.quest.get("id", "") == "convoy":
		g.quest.done += 1
		g.ui.note("Машина остановлена")


# ---------- застывшая песня ----------
static func sing(g, q: Dictionary) -> void:
	var p := Vector2.ZERO
	for i in 60:
		p = Vector2(160 + randf() * (Data.WW - 320), 0)
		p.y = lerpf(g.surface_at(p.x) + 180, Data.WH - 110, randf())
		if p.distance_to(Vector2(g.worm.x, g.worm.y)) > FAR and q.notes.all(func(n): return Vector2(n.x, n.y).distance_to(p) > 500):
			break
	q.notes.append({"x": p.x, "y": p.y, "hp": 1.0})

static func song(g, q: Dictionary, dt: float) -> void:
	var w: Dictionary = g.worm
	for n in q.notes.duplicate():
		if Vector2(w.x - n.x, w.y - n.y).length() < 36:
			q.notes.erase(n)
			q.done += 1
			w.ore += 2
			g.rings.append({"x": n.x, "y": n.y, "l": 1.0, "r": 150.0})
			g.burst(n.x, n.y, 26, Color("#c7b2ff"), 260, 0.8)
			g.snd.play("install", 0.0, 0.7 + 0.08 * q.done)
			g.say(n.x, n.y - 30, "нота %d" % q.done, true, null, "note")
		elif n.hp <= 0:
			q.notes.erase(n)
			q.lost += 1
			g.burst(n.x, n.y, 20, Color("#7886af"), 200, 0.6)
			g.ui.note("Копатель разбил ноту", g.RED_NOTE)
			if q.lost > MAY_LOSE:
				for e in g.enemies:
					e.erase("thief")
				fail(g, "Песня умолкла.")
				return
	while q.notes.size() < mini(AT_ONCE, left(q)):
		sing(g, q)
	q.t -= dt
	if q.t <= 0 and not q.notes.is_empty():
		q.t = THIEF_EVERY
		if g.enemies.filter(func(e): return e.has("thief")).size() < 3:
			var n: Dictionary = q.notes.pick_random()
			var x := clampf(n.x + (500.0 if randf() < 0.5 else -500.0), 60, Data.WW - 60)
			g.enemies.append(g.mk_enemy("digger", x, g.surface_at(x) + 120, 30.0 + g.layer * 8, {"a": PI / 2, "thief": true}))

## Копатель, который идёт за нотой, а не за хвостом. Его можно проглотить.
static func thief(g, e: Dictionary, dt: float) -> void:
	var w: Dictionary = g.worm
	var best = null
	for n in g.quest.get("notes", []):
		if best == null or Vector2(n.x - e.x, n.y - e.y).length() < Vector2(best.x - e.x, best.y - e.y).length():
			best = n
	if best:
		var to := Vector2(best.x - e.x, best.y - e.y)
		if to.length() < 26:
			best.hp -= dt / CHEW
			if randf() < 0.2:
				g.burst(best.x, best.y, 2, Color("#c7b2ff"), 120, 0.3)
		else:
			e.a += clampf(Data.wrap_angle(to.angle() - e.a), -3 * dt, 3 * dt)
			e.x += cos(e.a) * 130 * dt
			e.y += sin(e.a) * 130 * dt
			g.carve(e.x, e.y, 3, false)
	if Vector2(w.x - e.x, w.y - e.y).length() < 28:
		e.hp = 0.0
		e.eaten = true


# ---------- отрисовка ----------
## Точки для стрелок за краем экрана.
static func marks(g) -> Array:
	var q: Dictionary = g.quest
	if q.is_empty() or left(q) == 0:
		return []
	match q.id:
		"pipes": return q.pipes.filter(func(p): return p.cut <= 0).map(func(p): return {"k": "goal", "x": p.x, "y": g.surface_at(p.x) + 260})
		"song": return q.notes.map(func(n): return {"k": "goal", "x": n.x, "y": n.y})
	return g.enemies.filter(func(e): return e.has("cargo")).map(func(e): return {"k": "goal", "x": e.x, "y": e.y})

static func draw(g) -> void:
	var q: Dictionary = g.quest
	if q.is_empty():
		return
	if q.id == "pipes":
		for p in q.pipes:
			if hot(q) and p.cut <= 0:
				var y: float = g.surface_at(p.x)
				g.draw_line(Vector2(p.x, y + TOP - 60), Vector2(p.x, y + DEEP + 30), Color(0.93, 0.38, 0.62, 0.2 + 0.1 * sin(g.now * 14)), REACH * 2)
			draw_pipe(g, p, g.surface_at(p.x))
	elif q.id == "song":
		for n in q.notes:
			draw_note(g, n)

static func draw_pipe(g, p: Dictionary, y: float) -> void:
	var ink := Color("#191b32")
	var dead: bool = p.cut > 0
	var steel := Color("#4a5480") if dead else Color("#8f97c4")
	var bits := [[y - 34, y + DEEP + 40]] if not dead else [[y - 34, y + p.at - 26], [y + p.at + 26, y + DEEP + 40]]
	for b in bits:
		g.draw_line(Vector2(p.x, b[0]), Vector2(p.x, b[1]), ink, 22)
		g.draw_line(Vector2(p.x, b[0]), Vector2(p.x, b[1]), steel, 14)
		g.draw_line(Vector2(p.x, b[0]), Vector2(p.x, b[1]), ink, 5)
	# вентиль наверху: видно, где искать трубу
	g.draw_circle(Vector2(p.x, y - 36), 17, ink)
	g.draw_circle(Vector2(p.x, y - 36), 12, Color("#4a5480") if dead else Color("#ed629f"))
	if dead:
		g.text(p.x, y - 62, "чинят: %d с" % ceili(p.cut), 13, Color.WHITE, false)
		return
	var at := DEEP - fmod(g.now * 90, 46)
	while at > 20:
		g.draw_circle(Vector2(p.x, y + at), 4, Color("#a6ed91"))
		at -= 46
	for k in [TOP, DEEP]:
		g.draw_line(Vector2(p.x - 14, y + k), Vector2(p.x + 14, y + k), ink, 12)
		g.draw_line(Vector2(p.x - 12, y + k), Vector2(p.x + 12, y + k), steel, 7)
	if p.hp < BITES:
		g.draw_arc(Vector2(p.x, y + p.at), 14, 0, TAU, 20, Color("#a6ed91"), 3)

static func draw_note(g, n: Dictionary) -> void:
	var c := Vector2(n.x, n.y + 3 * sin(g.now * 2))
	for k in 3:
		var r := fmod(g.now * 34 + k * 26, 78)
		g.draw_arc(c, 18 + r, 0, TAU, 36, Color(0.78, 0.7, 1.0, 0.75 * (1.0 - r / 78)), 3)
	for q in [[1.25, Color("#191b32")], [1.0, Color("#c7b2ff")]]:
		var s: float = q[0]
		g.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -24) * s, c + Vector2(13, -6) * s, c + Vector2(8, 18) * s, c + Vector2(-8, 18) * s, c + Vector2(-13, -6) * s]), q[1])
	g.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -24), c + Vector2(4, -4), c + Vector2(-8, 18), c + Vector2(-13, -6)]), Color("#f1f0e8"))
	if n.hp < 1.0:
		g.draw_arc(c, 32, -PI / 2, -PI / 2 + TAU * n.hp, 32, Color("#ed629f"), 4)

## Груз на машине: светлый ящик с рудой.
static func draw_cargo(g, e: Dictionary) -> void:
	var c := Vector2(e.x - e.dir * 5, e.y - 29)
	g.draw_rect(Rect2(c.x - 17, c.y - 9, 34, 20), Color("#191b32"))
	g.draw_rect(Rect2(c.x - 14, c.y - 6, 28, 14), Color("#c7c9e6"))
	for k in [-8, 0, 8]:
		g.draw_circle(Vector2(c.x + k, c.y - 7), 5, Color("#a6ed91"))
