extends RefCounted
## Город из этажей. Каждый столбик дома стоит на земле сам: выбей этаж — верхние упадут,
## выкопай землю под ним — просядет весь столбик.

const Art := preload("res://scripts/art.gd")
const Tune := preload("res://scripts/hungry/tune.gd")
const BW := 28.0
const BH := 24.0

const BOXES := [Color("#d98a6a"), Color("#6f9fb0"), Color("#d9b36a"), Color("#a8708f")]

var g
var cols: Array = []     # {x, ground, still, list: [{y — низ этажа, vy, hp, max, k, t, win}]}
var total := 0.0         # весь корм города
var gone := 0.0          # сколько уже разрушено
var houses := 0           # сколько домов построено; номер дома — в столбике
var crumble: Array = []  # рассыпаются от звона: {h, t}
var tall := {}           # номер дома: сколько в нём было этажей
var lost := {}           # и сколько уже нет
var palace := 0          # этажей во дворце на старте
var plots: Array = []    # участки: {x, wide, kind, lo, hi, house, t — когда опустел}
var cd := 0.0
var left := 0            # этажей стоит
var full := 0            # и сколько было в начале
var buried := 0          # этажей съедено из-под песка, для подсказки

func _init(game) -> void:
	g = game

func build() -> void:
	cols = []
	total = 0.0
	gone = 0.0
	buried = 0
	houses = 0
	crumble = []
	palace = 0
	tall = {}
	lost = {}
	plots = []
	cd = 0.0
	left = 0
	full = 0
	var x := 260.0
	for q in quarters():
		var end: float = x + q[1]
		var kind: int = q[0]
		if kind < 0:
			x = end
			continue
		while x < end - 60.0:
			var wide: int = [3, 3 + randi() % 2, 4, 5, 4, 11][kind]
			if kind < 5:
				plots.append({"x": x, "wide": wide, "kind": kind, "lo": q[2], "hi": q[3], "house": houses, "t": -1.0})
			raise(x, kind, wide, randi_range(q[2], q[3]))
			x += wide * BW + (40 + randi() % 50 if kind < 2 else 26 + randi() % 26)
			if kind >= 4:   # генератор и дворец стоят по одному
				break
		x = end
	full = left

## Кварталы слева направо. Большой город — тот же план и его отражение: посередине остаётся пригород, где начинает червь.
func quarters() -> Array:
	var all: Array = g.map.quarters.duplicate()
	if g.classic or g.map.has("calm") or g.map.has("capital"):
		return all
	var back := all.duplicate()
	back.reverse()
	return all + back

## Дом целиком, со своим силуэтом.
func raise(x: float, kind: int, wide: int, high: int) -> void:
	for i in wide:
		var top := high
		if kind == 3:
			top -= absi(i - wide / 2) * 3
		elif kind == 5:
			top -= absi(i - 5) * 2
		elif kind == 2 and (i == 0 or i == wide - 1):
			top -= 2
		elif kind == 0 and g.map.sand:
			top -= randi() % 3   # контейнеры стоят неровно
		add_col(x + i * BW, kind, maxi(1, top))
	if g.map.has("bells"):
		hang_bell(wide)
	houses += 1

## Люди отстраивают съеденное за краем экрана, и со временем всё выше.
func rebuild(dt: float) -> void:
	cd -= dt
	if cd > 0:
		return
	cd = Tune.BUILD_EVERY * (0.5 if g.boss.on else 1.0)
	var stands := {}
	for c in cols:
		if not c.list.is_empty():
			stands[c.house] = true
	var far: float = g.get_viewport_rect().size.x / g.cam.zoom.x / 2.0 + 200.0
	var free: Array = []
	for q in plots:
		if stands.has(q.house):
			q.t = -1.0
		elif q.t < 0:
			q.t = g.clock
		elif q.kind == 4:
			if gens() > 0 and g.clock - q.t > Tune.GEN_REST:
				q.t = -1.0
				cols = cols.filter(func(c): return c.house != q.house)
				q.house = houses
				raise(q.x, 4, q.wide, q.hi)
				g.hud.flash("Генератор починили!", Color("#ed629f"))
				return
		elif g.clock - q.t > Tune.BUILD_REST and absf(q.x + 60 - g.pos.x) > far:
			free.append(q)
	if free.is_empty() or left > full * Tune.BUILD_FULL:
		return
	var q: Dictionary = free.pick_random()
	cols = cols.filter(func(c): return c.house != q.house)
	tall.erase(q.house)
	lost.erase(q.house)
	var kind: int = q.kind
	var lo: int = q.lo
	var hi: int = q.hi
	var up := int(randf() * g.town_time / Tune.BUILD_BIGGER * 2.0)
	if up > 0 and kind < 3:
		kind = mini(3, kind + up)
		lo = [2, 4, 7, 12][kind]
		hi = [4, 8, 11, 15][kind]
	q.house = houses
	q.t = -1.0
	raise(q.x, kind, q.wide, randi_range(lo, hi))
	for i in 3 if g.folk.size() < 170 else 0:
		g.add_folk(q.x + randf_range(-60, 140), false)

## Новый дом посреди захода.
func add_house(x: float, kind: int, wide: int, high: int) -> void:
	for i in wide:
		add_col(x + i * BW, kind, high)
	houses += 1

func add_col(x: float, kind: int, high: int) -> void:
	var ground: float = g.top_at(x)
	var list: Array = []
	var info: Dictionary = Tune.BLOCKS[kind]
	var hp: float = info.hp * g.map.hp * (g.map.get("big", 1.0) if kind in [2, 3] else 1.0)
	for i in high:
		list.append({"y": ground - i * BH, "vy": 0.0, "hp": hp, "max": hp, "k": kind, "t": 0.0, "acid": 0.0, "win": randi() % 4, "bell": false, "armor": g.map.has("armor") and high >= 4 and i < ceili(high * 0.5)})
		palace += 1 if kind == 5 else 0
		if full == 0:
			total += info.food
		left += 1
	tall[houses] = tall.get(houses, 0) + high
	cols.append({"x": x, "ground": ground, "still": false, "list": list, "house": houses, "was": kind})

## Звенящий этаж: в верхней половине дома, сам хрупкий.
func hang_bell(wide: int) -> void:
	var c: Dictionary = cols[cols.size() - 1 - randi() % wide]
	var b: Dictionary = c.list[randi_range(c.list.size() / 2, c.list.size() - 1)]
	b.bell = true
	b.hp = Tune.BELL_HP
	b.max = Tune.BELL_HP

func bell_of(house: int):
	for c in cols:
		if c.house == house:
			for b in c.list:
				if b.bell:
					return Vector2(c.x, b.y - BH / 2)
	return null

## Сколько генераторов ещё держат щит дворца.
func gens() -> int:
	var seen := {}
	for c in cols:
		if not c.list.is_empty() and c.list[0].k == 4:
			seen[c.house] = true
	return seen.size()

func palace_gone() -> float:
	var n := 0
	for c in cols:
		if not c.list.is_empty() and c.list[0].k == 5:
			n += c.list.size()
	return 1.0 - float(n) / maxi(1, palace)

func crumble_step(dt: float) -> void:
	for i in range(crumble.size() - 1, -1, -1):
		var q: Dictionary = crumble[i]
		q.t -= dt
		if q.t > 0:
			continue
		q.t = 0.04
		var mine: Array = cols.filter(func(c): return c.house == q.h and not c.list.is_empty())
		if mine.is_empty():
			crumble.remove_at(i)
			continue
		var c: Dictionary = mine.pick_random()
		drop(c, c.list.size() - 1, 0.85)

func share() -> float:
	return gone / maxf(1.0, total)

func step(dt: float) -> void:
	crumble_step(dt)
	for c in cols:
		if g.map.sand:
			if not c.still:
				slide(c, dt)
			continue
		var ground: float = g.stand_at(c.x) + c.get("dip", 0.0)
		if c.still and ground == c.ground:
			continue
		c.ground = ground
		c.still = true
		var floor_y := ground
		var i := 0
		while i < c.list.size():
			var b: Dictionary = c.list[i]
			if b.y < floor_y - 0.5:
				c.still = false
				b.vy += 1000 * dt
				b.y += b.vy * dt
			if melt(c, i, b, dt):
				continue
			if b.y >= floor_y:
				b.y = floor_y
				if b.vy > 240:
					b.hp -= (b.vy - 200) * 0.02
					g.dust(c.x, b.y)
				b.vy = 0.0
				if b.hp <= 0:
					drop(c, i, 0.5)
					continue
			floor_y = b.y - BH
			i += 1

## Песок: опоры нет — столбик сползает в нору и остаётся там, даже когда ход затянет.
func slide(c: Dictionary, dt: float) -> void:
	c.still = true
	if c.list.is_empty():
		return
	var line: float = g.line_at(c.x)
	var floor_y: float = g.base_at(c.x, c.list[0].y)
	var i := 0
	while i < c.list.size():
		var b: Dictionary = c.list[i]
		if b.y < floor_y - 0.5:
			c.still = false
			b.vy = minf(b.vy + 900 * dt, 240.0 if b.y >= line - 2 else 900.0)
			b.y += b.vy * dt
		if melt(c, i, b, dt):
			continue
		if b.y >= floor_y:
			b.y = floor_y
			b.vy = 0.0
		floor_y = b.y - BH
		i += 1

## Слюна доедает надкушенный этаж.
func melt(c: Dictionary, i: int, b: Dictionary, dt: float) -> bool:
	if b.acid <= 0:
		return false
	c.still = false
	b.hp -= b.acid * dt
	if b.hp > 0:
		return false
	var bite: float = b.acid
	drop(c, i, 0.7)
	if g.up("melt"):
		for j in [i - 1, i]:
			if j >= 0 and j < c.list.size() and not c.list[j].armor and c.list[j].k != 5:
				c.list[j].acid = maxf(c.list[j].acid, bite * 0.8)
	return true

## Земля под столбиками изменилась: пусть проверят опору.
func wake(x0: float, x1: float) -> void:
	for c in cols:
		if c.x > x0 and c.x < x1:
			c.still = false

func sunk(c: Dictionary, b: Dictionary) -> bool:
	return b.y - BH * 0.5 > g.line_at(c.x)

func inside(p: Vector2) -> bool:
	for c in cols:
		if absf(c.x - p.x) < BW / 2 and not c.list.is_empty() and p.y > c.list[-1].y - BH and p.y < c.list[0].y:
			return true
	return false

## Верхний этаж ближайшего дома не дальше r.
func near(p: Vector2, r: float):
	var best = null
	for c in cols:
		if c.list.is_empty() or absf(c.x - p.x) > r:
			continue
		var at := Vector2(c.x, c.list[-1].y - BH / 2)
		var d := at.distance_to(p)
		if d < r and at.y < g.line_at(c.x):
			r = d
			best = at
	return best

## Убирает этаж; share — какая доля корма досталась червю.
func drop(c: Dictionary, i: int, part: float) -> void:
	var b: Dictionary = c.list[i]
	c.list.remove_at(i)
	c.still = false
	gone += Tune.BLOCKS[b.k].food
	left -= 1
	lost[c.house] = lost.get(c.house, 0) + 1
	# подгрызенный дом не стоит: остаток рушится сам
	if g.map.has("brittle") and lost[c.house] == ceili(tall[c.house] * g.map.brittle) and tall[c.house] > lost[c.house]:
		crumble.append({"h": c.house, "t": 0.15})
		g.toppled(Vector2(c.x, b.y - BH / 2), tall[c.house])
	if b.bell:
		crumble.append({"h": c.house, "t": 0.12})
		g.rang(Vector2(c.x, b.y - BH / 2))
	if b.k == 4 and gens() == 0:
		g.shield_down()
	if g.map.sand and sunk(c, b):
		buried += 1
	g.ate_block(c.x, b.y - BH / 2, b.k, part)

## Бьёт все этажи в круге. Возвращает, сколько задел и сколько из них устояло.
func bite(p: Vector2, r: float, dmg: float, part: float, pause: float) -> Vector2i:
	var shielded: bool = g.map.has("capital") and gens() > 0
	var hit := 0
	var held := 0
	for c in cols:
		if absf(c.x - p.x) > r + BW / 2:
			continue
		for i in range(c.list.size() - 1, -1, -1):
			var b: Dictionary = c.list[i]
			var near := Vector2(clampf(p.x, c.x - BW / 2, c.x + BW / 2), clampf(p.y, b.y - BH, b.y))
			if b.t > g.clock or near.distance_to(p) > r:
				continue
			hit += 1
			if not chew(c, i, near, dmg, part, pause, shielded):
				held += 1
	return Vector2i(hit, held)

## Бьёт один этаж. Возвращает, рухнул ли он.
func chew(c: Dictionary, i: int, near: Vector2, dmg: float, part: float, pause: float, shielded: bool) -> bool:
	var b: Dictionary = c.list[i]
	b.t = g.clock + pause
	var k: float = Tune.SOFT if g.map.sand and sunk(c, b) else 1.0
	if b.armor:
		if c.list[-1].armor:   # выше мягкого не осталось — броня лопается
			for q in c.list:
				q.armor = false
			g.snd.play("boom", absf(c.x - g.pos.x))
		else:
			k = 0.9 if g.form.kind == "drill" else Tune.ARMOR
	if b.k == 5 and shielded:
		k = 0.0
		g.shield_hit(near)
	b.hp -= dmg / (g.wrath.wall() * g.tide.soft()) * k
	if b.hp <= 0:
		drop(c, i, part)
		return true
	if g.up("acid") > 0 and k > 0.9 and part > 0.8:
		b.acid = g.power() * (0.3 + 0.15 * g.up("acid"))
		c.still = false
	g.chip(near.x, near.y, b.k)
	return false

## Режет всё, через что проходит отрезок: луч Лазера.
func cut(a: Vector2, z: Vector2, r: float, dmg: float, pause: float) -> void:
	if a.x > z.x:
		var t := a
		a = z
		z = t
	var shielded: bool = g.map.has("capital") and gens() > 0
	var tilt: float = (z.y - a.y) / maxf(1.0, z.x - a.x)
	for c in cols:
		if c.list.is_empty() or c.x < a.x - BW / 2 or c.x > z.x + BW / 2:
			continue
		var y0: float = a.y + tilt * (clampf(c.x - BW / 2, a.x, z.x) - a.x)
		var y1: float = a.y + tilt * (clampf(c.x + BW / 2, a.x, z.x) - a.x)
		var up := minf(y0, y1) - r
		var low := maxf(y0, y1) + r
		for i in range(c.list.size() - 1, -1, -1):
			var b: Dictionary = c.list[i]
			if b.t <= g.clock and b.y > up and b.y - BH < low:
				chew(c, i, Vector2(c.x, b.y - BH / 2), dmg, 0.8, pause, shielded)

## Бьёт этажи между двумя кругами: фронт волны Эхолота. Возвращает номера задетых домов.
func ring(p: Vector2, r0: float, r1: float, dmg: float) -> Dictionary:
	var shielded: bool = g.map.has("capital") and gens() > 0
	var seen := {}
	for c in cols:
		if absf(c.x - p.x) > r1:
			continue
		for i in range(c.list.size() - 1, -1, -1):
			var b: Dictionary = c.list[i]
			var at := Vector2(c.x, b.y - BH / 2)
			var d := at.distance_to(p)
			if d >= r0 and d < r1:
				seen[c.house] = at
				chew(c, i, at, dmg, 0.7, 0.1, shielded)
	return seen

## Дом рассыпается целиком; генераторы и дворец так не взять.
func collapse(house: int, at: Vector2) -> void:
	if crumble.any(func(q): return q.h == house) or not cols.any(func(c): return c.house == house and c.was < 4 and not c.list.is_empty()):
		return
	crumble.append({"h": house, "t": 0.12})
	g.toppled(at, tall.get(house, 20))

## Едкая слюна на все этажи в круге.
func douse(p: Vector2, r: float, a: float) -> void:
	for c in cols:
		if absf(c.x - p.x) > r + BW / 2:
			continue
		for b in c.list:
			if not b.armor and b.k != 5 and absf(b.y - BH / 2 - p.y) < r + BH / 2:
				b.acid = maxf(b.acid, a)
				c.still = false

## Все стены лежат в одной картинке walls.png (её собирает tools/pack_walls.py): так сотни этажей рисуются за один проход.
## Стены в ней светлые, цвет даёт краска города. Ячейка: столбец и ряд.
const CELL := Vector2(128, 112)
const BOX := Vector2i(6, 0)
const CRYSTAL := Vector2i(7, 0)
const PLATE := Vector2i(0, 2)
const CHIME := Vector2i(1, 2)
const TILES := Vector2i(2, 2)
const FLAT := Vector2i(3, 2)
const CRACK := Vector2i(4, 2)
const CRACKS := Vector2i(5, 2)

func cell(ci: CanvasItem, t: Texture2D, at: Vector2i, r: Rect2, tint := Color.WHITE, from := 0.0, to := 1.0) -> void:
	var src := Rect2(Vector2(at) * CELL + Vector2(8 + 112 * from, 8), Vector2(112 * (to - from), 96))
	ci.draw_texture_rect_region(t, Rect2(r.position.x + r.size.x * from, r.position.y, r.size.x * (to - from), r.size.y), src, tint)

func draw(ci: CanvasItem, left: float, right: float) -> void:
	var t: Texture2D = Art.tex("walls")
	var sand: bool = g.map.sand
	var gems: bool = g.map.has("bells")
	for c in cols:
		if c.x < left - BW or c.x > right + BW:
			continue
		var x: float = c.x - BW / 2
		for i in c.list.size():
			var b: Dictionary = c.list[i]
			var wall: Color = g.map.walls[b.k]
			var box: bool = sand and b.k == 0
			if box:
				wall = BOXES[b.win]
			if sand and sunk(c, b):
				wall = wall.darkened(0.3)
			if b.acid > 0:
				wall = wall.lerp(Color("#a6ed91"), 0.35)
			var r := Rect2(x, b.y - BH, BW, BH)
			var hot: bool = b.t > g.clock
			var flash := Color(1.8, 1.8, 1.8) if hot else Color.WHITE
			if b.armor:
				cell(ci, t, PLATE, r, flash)
			elif b.bell:
				var glow := 0.5 + 0.5 * sin(g.now * 6 + c.x)
				ci.draw_circle(r.get_center(), 22 + 8 * glow, Color(1, 1, 1, 0.22))
				cell(ci, t, CHIME, r, Color(1, 1, 1) * (1.0 + 0.5 * glow))
			else:
				var kind: Vector2i = BOX if box else CRYSTAL if gems and b.k < 3 else Vector2i(b.k, 0)
				cell(ci, t, kind, r, wall.lightened(0.5) * flash if hot else wall)
				if not box:
					# свет в окнах: в каждом втором этаже одно из двух не горит
					var light: Color = Color.WHITE if b.k == 4 else Tune.BLOCKS[b.k].win
					cell(ci, t, kind + Vector2i(0, 1), r, light, 0.5 if b.win == 0 and b.k != 4 else 0.0, 0.5 if b.win == 1 and b.k != 4 else 1.0)
			if b.hp < b.max * 0.67 and not b.bell:
				cell(ci, t, CRACKS if b.hp < b.max * 0.34 else CRACK, r)
			if i == c.list.size() - 1:
				if b.k == 0 and not sand:
					cell(ci, t, TILES, Rect2(x - 1, r.position.y - 9, BW + 2, 10))
				else:
					cell(ci, t, FLAT, Rect2(x - 1, r.position.y - 5, BW + 2, 6), wall.lightened(0.25))
