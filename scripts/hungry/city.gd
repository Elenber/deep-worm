extends RefCounted
## Город из этажей. Каждый столбик дома стоит на земле сам: выбей этаж — верхние упадут,
## выкопай землю под ним — просядет весь столбик.

const Tune := preload("res://scripts/hungry/tune.gd")
const BW := 28.0
const BH := 24.0

const BOXES := [Color("#d98a6a"), Color("#6f9fb0"), Color("#d9b36a"), Color("#a8708f")]

var g
var cols: Array = []     # {x, ground, still, list: [{y — низ этажа, vy, hp, max, k, t, win}]}
var total := 0.0         # весь корм города
var gone := 0.0          # сколько уже разрушено
var buried := 0          # этажей съедено из-под песка, для подсказки

func _init(game) -> void:
	g = game

func build() -> void:
	cols = []
	total = 0.0
	gone = 0.0
	buried = 0
	var x := 260.0
	for q in g.map.quarters:
		var end: float = x + q[1]
		var kind: int = q[0]
		if kind < 0:
			x = end
			continue
		while x < end - 60.0:
			var wide: int = [3, 3 + randi() % 2, 4, 5][kind]
			var high := randi_range(q[2], q[3])
			for i in wide:
				var top := high
				if kind == 3:
					top -= absi(i - 2) * 3
				elif kind == 2 and (i == 0 or i == wide - 1):
					top -= 2
				elif kind == 0 and g.map.sand:
					top = maxi(1, top - randi() % 3)   # контейнеры стоят неровно
				add_col(x + i * BW, kind, top)
			x += wide * BW + (40 + randi() % 50 if kind < 2 else 26 + randi() % 26)
		x = end

func add_col(x: float, kind: int, high: int) -> void:
	var ground: float = g.top_at(x)
	var list: Array = []
	var info: Dictionary = Tune.BLOCKS[kind]
	for i in high:
		list.append({"y": ground - i * BH, "vy": 0.0, "hp": info.hp * g.map.hp, "max": info.hp * g.map.hp, "k": kind, "t": 0.0, "acid": 0.0, "win": randi() % 4})
		total += info.food
	cols.append({"x": x, "ground": ground, "still": false, "list": list})

func share() -> float:
	return gone / maxf(1.0, total)

func step(dt: float) -> void:
	for c in cols:
		if g.map.sand:
			if not c.still:
				slide(c, dt)
			continue
		var ground: float = g.stand_at(c.x)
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
	drop(c, i, 0.7)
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
	if g.map.sand and sunk(c, b):
		buried += 1
	g.ate_block(c.x, b.y - BH / 2, b.k, part)

## Бьёт все этажи в круге. Возвращает, сколько задел и сколько из них устояло.
func bite(p: Vector2, r: float, dmg: float, part: float, pause: float) -> Vector2i:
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
			b.t = g.clock + pause
			b.hp -= dmg / g.wrath.wall() * (Tune.SOFT if g.map.sand and sunk(c, b) else 1.0)
			if b.hp <= 0:
				drop(c, i, part)
			else:
				held += 1
				if g.up("acid") > 0 and part > 0.8:
					b.acid = g.power() * 0.6
					c.still = false
				g.chip(near.x, near.y, b.k)
	return Vector2i(hit, held)

func draw(ci: CanvasItem, left: float, right: float) -> void:
	for c in cols:
		if c.x < left - BW or c.x > right + BW:
			continue
		var x: float = c.x - BW / 2
		for i in c.list.size():
			var b: Dictionary = c.list[i]
			var info: Dictionary = Tune.BLOCKS[b.k]
			var wall: Color = g.map.walls[b.k]
			if g.map.sand:
				if b.k == 0:
					wall = BOXES[b.win]
				if sunk(c, b):
					wall = wall.darkened(0.3)
			if b.acid > 0:
				wall = wall.lerp(Color("#a6ed91"), 0.35)
			var y: float = b.y - BH
			var hot: bool = b.t > g.clock
			ci.draw_rect(Rect2(x, y, BW, BH), Color("#191b32"))
			ci.draw_rect(Rect2(x + 1.5, y + 1.5, BW - 3, BH - 2), wall.lightened(0.5) if hot else wall)
			ci.draw_rect(Rect2(x + 1.5, y + BH - 5, BW - 3, 4), wall.darkened(0.22))
			if g.map.sand and b.k == 0:
				# контейнер: рёбра вместо окон
				for k in 5:
					ci.draw_rect(Rect2(x + 4 + k * 4.6, y + 4, 1.6, BH - 10), wall.darkened(0.3))
			for k in 0 if g.map.sand and b.k == 0 else 2:
				var on: bool = b.win != k
				ci.draw_rect(Rect2(x + 5 + k * 11, y + 6, 7, 9), info.win if on else wall.darkened(0.45))
			if b.hp < b.max * 0.67:
				ci.draw_polyline(PackedVector2Array([Vector2(x + 4, y + 3), Vector2(x + 12, y + 11), Vector2(x + 9, y + 20)]), Color("#191b32"), 2)
			if b.hp < b.max * 0.34:
				ci.draw_polyline(PackedVector2Array([Vector2(x + 24, y + 4), Vector2(x + 16, y + 12), Vector2(x + 22, y + 21)]), Color("#191b32"), 2)
			if i == c.list.size() - 1:
				ci.draw_rect(Rect2(x - 2, y - 4, BW + 4, 6), Color("#191b32"))
				ci.draw_rect(Rect2(x - 1, y - 3, BW + 2, 3), Color("#ed8fb4") if b.k == 0 and not g.map.sand else wall.lightened(0.25))
