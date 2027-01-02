extends RefCounted
## Форма червя: Глотка, Бур или Таран. Выбирается один раз за заход и задаёт, где и как охотиться,
## а позже развивается одним из двух путей. Числа — в tune.gd, здесь только поведение.

const Tune := preload("res://scripts/hungry/tune.gd")

var g
var kind := ""
var path := ""
var charge := 0.0        # Таран: накопленный разгон, 0..1
var dash_t := 0.0        # Таран: сколько ещё длится пробивающий рывок
var dig_cd := 0.0
var pull_cd := 0.0
var comet_cd := 0.0
var eaten := 0           # Безумие: этажей с прошлого раза
var frenzy := 0.0
var tip_t := 0.0
var kids: Array = []     # Выводок: {p, v, a, segs, to, cd}

func _init(game) -> void:
	g = game

func reset() -> void:
	kind = ""
	path = ""
	tip_t = 0.0
	eaten = 0
	new_town()

func new_town() -> void:
	charge = 0.0
	dash_t = 0.0
	frenzy = 0.0
	kids = []
	if path == "brood":
		hatch()

## Что предложить на уровне lvl вместо обычных способностей; пусто — ничего.
func offer(lvl: int) -> Array:
	if kind == "" and lvl >= Tune.FORM_AT:
		return Tune.FORMS.keys()
	if kind != "" and path == "" and lvl >= Tune.PATH_AT:
		return Tune.FORMS[kind].paths.duplicate()
	return []

static func info(k: String) -> Dictionary:
	return Tune.FORMS[k] if Tune.FORMS.has(k) else Tune.PATHS[k]

func take(k: String) -> void:
	if Tune.FORMS.has(k):
		kind = k
	else:
		path = k
		if k == "brood":
			hatch()
	tip_t = 9.0
	g.rings.append({"p": g.pos, "l": 1.0, "r": 260.0})
	g.rings.append({"p": g.pos, "l": 1.4, "r": 380.0})
	g.shake = 12
	g.snd.play("bigboom")
	g.hud.flash(info(k).n + "!", Color("#ffd58a"))

func title() -> String:
	if kind == "":
		return ""
	return Tune.FORMS[kind].n + (": " + Tune.PATHS[path].n if path != "" else "")

func head() -> String:
	return Tune.FORMS[kind].art if kind != "" else "head_maw"

# ---------- поправки к числам червя ----------
func reach() -> float:
	return {"gullet": 1.35, "ram": 0.9}.get(kind, 1.0) * (1.5 if frenzy > 0 else 1.0)

func strength() -> float:
	return (2.5 if dash_t > 0 else 1.0) * (1.5 if frenzy > 0 else 1.0)

func speed() -> float:
	return 1.3 if kind == "drill" and not g.air else 1.0

func weight() -> float:
	return 1.25 if kind == "drill" else 1.0

## Во сколько раз теряется скорость на прочном этаже.
func drag() -> float:
	return 0.97 if dash_t > 0 else (0.86 if kind == "gullet" else 0.72)

func slam() -> float:
	return 1.0 + 0.8 * charge

func slam_power() -> float:
	return 1.0 + 3.0 * charge

# ---------- каждый кадр ----------
func step(dt: float, boost: bool) -> void:
	dash_t -= dt
	frenzy -= dt
	dig_cd -= dt
	pull_cd -= dt
	comet_cd -= dt
	tip_t -= dt
	var s: float = g.size()
	if kind == "ram" and not g.air:
		charge = clampf(charge + (dt / 1.3 if boost else -dt * 1.5), 0.0, 1.0)
	if kind == "drill" and not g.air and dig_cd <= 0 and g.pos.y < g.line_at(g.pos.x) + 95 * sqrt(s):
		# грызёт дом снизу, не вылезая
		dig_cd = 0.08
		var wide := 1.9 if path == "deep" else 1.0
		var res: Vector2i = g.city.bite(Vector2(g.pos.x, g.line_at(g.pos.x) - 10), 32 * sqrt(s) * wide, g.power() * 1.4, 1.0, 0.07)
		if res.x > 0:
			g.vel *= 0.9   # вгрызся — вязнет под домом
			g.shake = maxf(g.shake, 3)
			g.burst(Vector2(g.pos.x, g.line_at(g.pos.x)), 2, Color("#ffb347"), 200)
	if path == "abyss" and g.air and pull_cd <= 0:
		pull_cd = 0.07
		inhale(300.0 * sqrt(s))
	if path == "comet" and dash_t > 0 and comet_cd <= 0:
		comet_cd = 0.11
		g.smash(g.pos, 62 * sqrt(s), g.power() * 0.8)
	for k in kids:
		crawl(k, dt)

## Бездна: в полёте ближайший человек, машина или дрон сам летит в пасть.
func inhale(r: float) -> void:
	for f in g.foes:
		if f.k != "bunker" and f.p.distance_to(g.pos) < r:
			g.burst(f.p, 4, Color("#ed629f"), 160, true)
			g.hurt(f, g.power() * 2.0)
			return
	for i in g.folk.size():
		var f: Dictionary = g.folk[i]
		var at := Vector2(f.x, g.stand_at(f.x) - 8)
		if at.distance_to(g.pos) < r:
			g.folk.remove_at(i)
			g.swallow(at, 2.0 if f.car else 1.0, f.c)
			return

func dashed() -> void:
	if kind == "ram":
		dash_t = 0.4

func left_ground() -> void:
	charge = 0.0

func landed(fall: float) -> void:
	dash_t = 0.0
	if path == "shock" and fall > 260:
		var r: float = 58.0 * sqrt(g.size())
		for i in [1, 2, 3, 4]:
			for d in [-1, 1]:
				var x: float = g.pos.x + d * i * r * 1.3
				g.later.append({"t": g.clock + i * 0.1, "p": Vector2(x, g.line_at(x) - 10), "r": r, "d": g.power() * 1.3})

func ate_floor() -> void:
	if path != "frenzy" or frenzy > 0:
		return
	eaten += 1
	if eaten >= Tune.FRENZY_AT:
		eaten = 0
		frenzy = 5.0
		g.hud.flash("Безумие!", Color("#ed629f"))
		g.snd.play("grow")

# ---------- Выводок ----------
func hatch() -> void:
	kids = []
	for i in 2:
		var p: Vector2 = g.pos + Vector2(-40 - 40 * i, 30)
		var segs: Array = []
		for j in 5:
			segs.append(p)
		kids.append({"p": p, "v": Vector2.ZERO, "a": 0.0, "segs": segs, "to": p, "cd": 0.0, "bite": 0.0})

## Куда ползти: сперва охотник рядом с мамой, потом случайный дом поблизости.
func goal(k: Dictionary) -> Vector2:
	var best = null
	var bd := 750.0
	for h in g.wrath.hunters:
		var d: float = h.p.distance_to(g.pos)
		if d < bd:
			bd = d
			best = h.p
	if best != null:
		return best
	var near: Array = g.city.cols.filter(func(c): return not c.list.is_empty() and absf(c.x - g.pos.x) < 520)
	if near.is_empty():
		return g.pos + Vector2(randf_range(-160, 160), 60)
	var c: Dictionary = near.pick_random()
	return Vector2(c.x, c.list[mini(1, c.list.size() - 1)].y - 12)

func crawl(k: Dictionary, dt: float) -> void:
	k.cd -= dt
	k.bite -= dt
	if k.p.distance_to(g.pos) > 1300:   # отстал — выныривает рядом
		k.p = g.pos + Vector2(randf_range(-80, 80), 60)
		k.cd = 0.0
	if k.cd <= 0 or k.p.distance_to(k.to) < 24:
		k.cd = 1.6
		k.to = goal(k)
	if k.p.y > g.line_at(k.p.x):
		k.a += clampf(wrapf((k.to - k.p).angle() - k.a, -PI, PI), -5.0 * dt, 5.0 * dt)
		k.v = k.v.lerp(Vector2.from_angle(k.a) * g.pace() * 1.25, minf(1.0, 8 * dt))
		g.carve(k.p, 3)
	else:
		k.v.y += 780 * dt
		k.a = k.v.angle()
	k.p += k.v * dt
	k.p.x = clampf(k.p.x, 20, g.right() - 20)
	k.p.y = minf(k.p.y, g.WH - 30)
	var gap: float = 15.0 * sqrt(g.size())
	var lead: Vector2 = k.p
	for i in k.segs.size():
		if k.segs[i].distance_to(lead) > gap:
			k.segs[i] = lead + (k.segs[i] - lead).normalized() * gap
		lead = k.segs[i]
	if k.bite <= 0:
		k.bite = 0.14
		var r: float = 20.0 * sqrt(g.size())
		var w: float = g.power() * k.get("w", 0.6)   # у детёнышей Кладки своя сила
		g.city.bite(k.p, r, w, 0.9, 0.14)
		g.strike(k.p, r, w)

func draw() -> void:
	var s: float = sqrt(g.size())
	for k in kids:
		for i in range(k.segs.size() - 1, -1, -1):
			var a: float = ((k.p if i == 0 else k.segs[i - 1]) - k.segs[i]).angle()
			g.part("tail" if i == k.segs.size() - 1 else "seg_living", k.segs[i], 24 * s, a, false, Color.WHITE, Vector2(1, -1.0 if cos(a) < 0 else 1.0))
		g.part("head_drill", k.p, 34 * s, k.a, false, Color.WHITE, Vector2(1, -1.0 if cos(k.a) < 0 else 1.0))

## Знаки формы у головы: заряд Тарана, рывок, Безумие.
func draw_marks() -> void:
	var s: float = g.size()
	if charge > 0.05:
		var full := charge >= 1.0
		g.draw_arc(g.pos, 44 * s, -PI / 2, -PI / 2 + TAU * charge, 40, Color("#ffb347") if full else Color("#ffd58a"), (5 if full else 3) * s)
	if dash_t > 0:
		for i in 3:
			g.draw_circle(g.pos - g.vel.normalized() * (18 + 20 * i) * s, (20 - 5 * i) * s, Color(1.0, 0.7, 0.28, 0.35))
	if frenzy > 0:
		g.draw_arc(g.pos, g.bite_r(), 0, TAU, 48, Color(0.93, 0.38, 0.62, 0.5 + 0.3 * sin(g.now * 18)), 4 * s)
