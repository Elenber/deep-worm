extends RefCounted
## Руда: она же опыт и деньги. Кусок откусил пастью — часть твоя сразу, остальное отлетает в сторону;
## убил оружием или дом рухнул сам — отлетает всё. Без Магнита руду глотают в упор, с ним она тянется сама.
## Жилы в породе отдают руду так же. Числа — ORE в kit.gd.

const Kit := preload("res://scripts/hungry/kit.gd")
const Art := preload("res://scripts/art.gd")
const INK := Color("#191b32")
const MINT := Color("#a6ed91")
const GOLD := Color("#ffd58a")

var g
var list: Array = []     # {p, v, n, t, rest}
var pile := 0.0          # мелочь, которая ещё не набралась на кусок
var got := 0.0           # сколько руды собрано за заход
var rush := 0.0          # сколько секунд вся руда города летит к червю
var find = null          # где лежит Большой магнит
var find_cd := 0.0
var vein_cd := 0.0

func _init(game) -> void:
	g = game

func reset() -> void:
	list = []
	pile = 0.0
	got = 0.0
	rush = 0.0
	find = null
	find_cd = Kit.ORE.find[0]

## Заработано на n опыта в точке p. burst — крупная добыча: куски летят сразу.
func earn(p: Vector2, n: float, burst := false) -> void:
	if g.classic:
		g.learn(n)
		return
	var now: float = n * (Kit.ORE.bite if g.maws.chewing else 0.0)
	pay(now)
	pile += n - now
	var unit: float = g.need() * Kit.ORE.unit
	if pile < unit and not burst:
		return
	var k := clampi(int(pile / unit), 1, 5)
	for i in k:
		throw(p, pile / k)
	pile = 0.0

func pay(n: float) -> void:
	got += n
	g.learn(n)

func throw(p: Vector2, n: float) -> void:
	var v: Vector2
	if p.y < g.line_at(p.x) - 4:
		v = Vector2(randf_range(120, 330) * (1.0 if randf() < 0.5 else -1.0), -randf_range(160, 420))
	else:
		v = Vector2.from_angle(randf() * TAU) * randf_range(260, 560)
	list.append({"p": p, "v": v * (0.8 + 0.2 * g.size()), "n": n, "t": 0.0, "rest": false})
	if list.size() > Kit.ORE.most:   # старый кусок слипается с соседом
		var old: Dictionary = list.pop_front()
		var near: Dictionary = list[0]
		for q in list:
			if q.p.distance_squared_to(old.p) < near.p.distance_squared_to(old.p):
				near = q
		near.n += old.n

## Откуда тянет Магнит.
func radius() -> float:
	var n: int = g.up("lode")
	return 0.0 if n == 0 else Kit.ORE.pull[mini(n, Kit.ORE.pull.size()) - 1] * g.deep.scale() + g.bite_r()

func grab_r() -> float:
	return g.bite_r() + 14.0 * g.deep.scale()

func step(dt: float) -> void:
	if g.classic:
		return
	rush -= dt
	seek(dt)
	veins(dt)
	var far := radius()
	var mouth := grab_r()
	for i in range(list.size() - 1, -1, -1):
		var q: Dictionary = list[i]
		q.t += dt
		var d: float = q.p.distance_to(g.pos)
		if q.t > 0.3 and d < mouth:
			list.remove_at(i)
			eaten(q)
			continue
		if rush > 0 and q.t > 0.3:
			q.p = q.p.move_toward(g.pos, 2600.0 * dt)
			q.rest = false
			q.v = Vector2.ZERO
			continue
		if q.t > 0.45 and d < far:
			# издалека тянет еле-еле, у пасти срывается
			q.p = q.p.move_toward(g.pos, lerpf(560.0, 130.0, d / far) * dt * (1.0 + 0.3 * g.size()))
			q.rest = false
			q.v = Vector2.ZERO
			continue
		if not q.rest:
			fly(q, dt)

func fly(q: Dictionary, dt: float) -> void:
	var line: float = g.line_at(q.p.x)
	var above: bool = q.p.y < line - 5
	if above:
		q.v.y += 1100 * dt
	else:
		q.v *= maxf(0.0, 1.0 - 6.0 * dt)
	q.p += q.v * dt
	q.p.x = clampf(q.p.x, 30, g.right() - 30)
	q.p.y = minf(q.p.y, g.WH - 70)
	if above and q.p.y >= line - 5:
		q.p.y = line - 5
		settle(q)
	elif not above and q.v.length() < 12:
		settle(q)

func settle(q: Dictionary) -> void:
	q.rest = true
	for o in list:
		if o.rest and not is_same(o, q) and o.p.distance_squared_to(q.p) < 400:
			o.n += q.n
			list.erase(q)
			return

func eaten(q: Dictionary) -> void:
	pay(q.n)
	g.rec.acc.ore += q.n
	g.burst(q.p, 3, MINT, 160, true)
	if g.now > ding:
		ding = g.now + 0.06
		g.snd.play("install", 0.0, randf_range(1.5, 1.8))

var ding := 0.0

## Магнит вытягивает руду и из жил в породе.
func veins(dt: float) -> void:
	vein_cd -= dt
	if vein_cd > 0 or g.up("lode") == 0:
		return
	vein_cd = 0.1
	var far := radius()
	for i in 6:
		var at: Vector2 = g.pos + Vector2.from_angle(randf() * TAU) * far * sqrt(randf())
		var n: int = g.mine(at, 2)
		if n > 0:
			list.append({"p": at, "v": Vector2.ZERO, "n": n * Kit.ORE.vein, "t": 0.3, "rest": true})
			return

## Большой магнит: редкая находка, разом стягивает всю руду города.
func seek(dt: float) -> void:
	if find == null:
		find_cd -= dt
		if find_cd <= 0 and not g.boss.on:
			for i in 20:
				var x := randf_range(300, g.right() - 300)
				var p := Vector2(x, g.line_at(x) + randf_range(220, 620))
				if absf(x - g.pos.x) > 900 and not g.deep.lava.any(func(v): return v.p.distance_to(p) < v.r + 90):
					find = p
					g.hud.flash("В городе Большой магнит: он соберёт всю руду!", GOLD)
					g.snd.play("unlock")
					return
	elif find.distance_to(g.pos) < grab_r() + 26 * g.deep.scale():
		g.rings.append({"p": find, "l": 1.3, "r": 420.0})
		find = null
		find_cd = Kit.ORE.find[1]
		pull_all(4.0)
		g.hud.flash("Вся руда города летит к тебе!", GOLD)
		g.rec.note("magnet", {"ore": roundi(worth())})

func pull_all(sec: float) -> void:
	rush = sec
	g.shake = 12
	g.snd.play("bigboom", 0.0, 1.5)

func worth() -> float:
	return list.reduce(func(s, q): return s + q.n, 0.0)

func draw(x0: float, x1: float) -> void:
	if g.classic:
		return
	var t := Art.tex("ore")
	var unit: float = g.need() * Kit.ORE.unit
	var far := radius()
	if far > 0:
		g.draw_arc(g.pos, far, 0, TAU, 64, Color(MINT, 0.13), 3.0)
	for q in list:
		if q.p.x < x0 - 30 or q.p.x > x1 + 30:
			continue
		var w: float = 17.0 * clampf(pow(q.n / unit, 0.33), 0.85, 2.4) * (0.7 + 0.3 * g.size())
		var at: Vector2 = q.p + (Vector2(0, sin(g.now * 3 + q.p.x) * 1.5) if q.rest else Vector2.ZERO)
		# яркий кружок и блик, чтобы не путать с жилами в породе
		g.draw_circle(at, w * 0.78, INK)
		g.draw_circle(at, w * 0.66, Color("#3fae7a"))
		g.draw_texture_rect(t, Rect2(at - Vector2(w * 0.5, w * 0.62), Vector2(w, w * 1.2)), false, Color(1.5, 1.5, 1.3))
		var z: float = fmod(g.now * 0.7 + q.p.x * 0.013, 1.0)
		if z < 0.25:
			g.draw_circle(at + Vector2(w * 0.25, -w * 0.35), w * 0.28 * sin(z * 4 * PI), Color(1, 1, 1, 0.9))
	if find != null:
		var k: float = 1.0 + 0.08 * sin(g.now * 4)
		g.draw_circle(find, 62 * k, Color(GOLD, 0.16))
		g.draw_arc(find, 50 * k, 0, TAU, 40, GOLD, 4)
		g.part("junk_magnet", find, 78 * k, sin(g.now * 2) * 0.15, false, Color.WHITE)
