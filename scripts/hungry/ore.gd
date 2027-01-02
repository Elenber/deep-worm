extends RefCounted
## Руда: она же опыт и деньги. Кусок откусил пастью — часть твоя сразу, остальное отлетает в сторону;
## убил оружием или дом рухнул сам — отлетает всё. Без Магнита руду глотают в упор, с ним она тянется сама.
## Жилы в породе отдают руду так же. Числа — ORE в kit.gd.

const Kit := preload("res://scripts/hungry/kit.gd")
const INK := Color("#191b32")
const MINT := Color("#a6ed91")
const GOLD := Color("#ffd58a")

var g
var list: Array = []     # {p, v, n, t, rest}
var pile := 0.0          # мелочь, которая ещё не набралась на кусок
var got := 0.0           # сколько руды собрано за заход
var fell := 0.0          # сколько отлетело за заход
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
	fell = 0.0
	took = 0.0
	rush = 0.0
	find = null
	find_cd = Kit.ORE.find[0] * hurry()

## Заработано на n опыта в точке p. burst — крупная добыча: куски летят сразу.
func earn(p: Vector2, n: float, burst := false) -> void:
	if g.classic:
		g.learn(n)
		return
	n *= g.hard_k("ore")
	var now: float = n * (Kit.ORE.bite if g.maws.chewing else 0.0)
	pay(now)
	pile += n - now
	fell += n - now
	var unit: float = g.need() * Kit.ORE.unit
	if pile < unit and not burst:
		return
	var k := clampi(int(pile / unit), 1, 9)
	for i in k:
		throw(p, pile / k)
	pile = 0.0

func pay(n: float) -> void:
	got += n
	g.learn(n)

func throw(p: Vector2, n: float) -> void:
	var v: Vector2
	if p.y < g.line_at(p.x) - 4:
		v = Vector2(randf_range(140, 620) * (1.0 if randf() < 0.5 else -1.0), -randf_range(200, 640))
	else:
		v = Vector2.from_angle(randf() * TAU) * randf_range(380, 980)
	list.append({"p": p, "v": v * (0.8 + 0.2 * g.size()), "n": n, "t": 0.0, "rest": false})
	if list.size() > Kit.ORE.most:   # старый кусок слипается с соседом
		var old: Dictionary = list.pop_front()
		var near: Dictionary = list[0]
		for q in list:
			if q.p.distance_squared_to(old.p) < near.p.distance_squared_to(old.p):
				near = q
		near.n += old.n

## Откуда добыча сама летит в пасть. Одинаково для всего: руды, самородков, коконов, реликвий, Большого магнита.
func radius() -> float:
	var n: int = g.up("lode")
	var far: float = (0.0 if n == 0 else Kit.ORE.pull[mini(n, Kit.ORE.pull.size()) - 1]) + g.meta("magnet")
	return (far + Kit.ORE.near) * g.deep.scale() + g.bite_r()

## Шаг добычи к пасти: издалека тянет еле-еле, у пасти срывается.
func lure(p: Vector2, dt: float) -> Vector2:
	var far := radius()
	var d: float = p.distance_to(g.pos)
	return p if d >= far else p.move_toward(g.pos, lerpf(560.0, 130.0, d / far) * dt * (1.0 + 0.3 * g.size()))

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
			q.p = lure(q.p, dt)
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
	took += q.n
	g.maws.bit()
	g.rec.acc.ore += q.n
	g.burst(q.p, 3, MINT, 160, true)
	if g.now > ding:
		ding = g.now + 0.06
		g.snd.play("install", 0.0, randf_range(1.5, 1.8))

var ding := 0.0
var took := 0.0          # и сколько из этого подобрано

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

## Большой магнит: редкая находка, разом стягивает всю выпавшую руду. Самородки, жилы и остальное не трогает.
func seek(dt: float) -> void:
	if find == null:
		find_cd -= dt
		if find_cd <= 0 and not g.boss.on:
			for i in 20:
				var x := randf_range(300, g.right() - 300)
				var p := Vector2(x, g.line_at(x) + randf_range(220, 620))
				if absf(x - g.pos.x) > 900 and not g.deep.lava.any(func(v): return v.p.distance_to(p) < v.r + 90):
					find = p
					g.hud.flash("В городе Большой магнит: он соберёт всю выпавшую руду!", GOLD)
					g.snd.play("unlock")
					return
	else:
		find = lure(find, dt)
	if find != null and find.distance_to(g.pos) < grab_r() + 26 * g.deep.scale():
		g.rings.append({"p": find, "l": 1.3, "r": 420.0})
		find = null
		find_cd = Kit.ORE.find[1] * hurry()
		pull_all(4.0)
		g.hud.flash("Вся выпавшая руда летит к тебе!", GOLD)
		g.rec.note("magnet", {"ore": roundi(worth())})

## Копилка: Большой магнит вдвое чаще.
func hurry() -> float:
	return 0.5 if g.bonus.has("hoard") else 1.0

func pull_all(sec: float) -> void:
	rush = sec
	g.shake = 12
	g.snd.play("bigboom", 0.0, 1.5)

func worth() -> float:
	return list.reduce(func(s, q): return s + q.n, 0.0)

func draw(x0: float, x1: float) -> void:
	if g.classic:
		return
	var unit: float = g.need() * Kit.ORE.unit
	var far := radius()
	if g.up("lode") > 0 or g.meta("magnet") > 0:
		g.draw_arc(g.pos, far, 0, TAU, 64, Color(MINT, 0.13), 3.0)
	for q in list:
		if q.p.x < x0 - 30 or q.p.x > x1 + 30:
			continue
		# богатый кусок — не крупнее, а горсткой: два или три кристалла
		var many := 1 if q.n < unit * 1.8 else 2 if q.n < unit * 5.0 else 3
		var s: float = (0.75 + 0.25 * g.size()) * Kit.ORE.size
		var turn: float = sin(q.p.x * 12.9) * 0.5 if q.rest else q.t * 7.0 + q.n
		for k in many:
			shard(q.p + Vector2([0.0, -5.0, 5.0][k], [0.0, 1.5, 2.0][k]) * s, s * [1.0, 0.8, 0.7][k], turn + [0.0, -0.5, 0.55][k], fmod(g.now * 0.6 + q.p.x * 0.013, 1.0) < 0.12)
	if find != null:
		var k: float = 1.0 + 0.08 * sin(g.now * 4)
		g.draw_circle(find, 62 * k, Color(GOLD, 0.16))
		g.draw_arc(find, 50 * k, 0, TAU, 40, GOLD, 4)
		g.part("junk_magnet", find, 78 * k, sin(g.now * 2) * 0.15, false, Color.WHITE)

## Один кристаллик: светлая и тёмная грань в тонком контуре, иногда блестит.
func shard(at: Vector2, s: float, turn: float, shine: bool) -> void:
	g.draw_set_transform(at, turn, Vector2(s, s))
	g.draw_colored_polygon(PackedVector2Array([Vector2(0, -8), Vector2(5, -2), Vector2(3.6, 6), Vector2(-3.6, 6), Vector2(-5, -2)]), INK)
	g.draw_colored_polygon(PackedVector2Array([Vector2(0, -6.4), Vector2(0, 4.8), Vector2(-2.8, 4.8), Vector2(-3.7, -1.7)]), Color.WHITE if shine else Color("#d6ffc4"))
	g.draw_colored_polygon(PackedVector2Array([Vector2(0, -6.4), Vector2(3.7, -1.7), Vector2(2.8, 4.8), Vector2(0, 4.8)]), Color("#d6ffc4") if shine else Color("#5fd08a"))
	g.draw_set_transform(Vector2.ZERO)
