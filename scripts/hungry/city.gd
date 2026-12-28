extends RefCounted
## Город из этажей. Каждый столбик дома стоит на земле сам: выбей этаж — верхние упадут,
## выкопай землю под ним — просядет весь столбик.

const Tune := preload("res://scripts/hungry/tune.gd")
const BW := 28.0
const BH := 24.0

var g
var cols: Array = []     # {x, ground, still, list: [{y — низ этажа, vy, hp, max, k, t, win}]}
var total := 0.0         # весь корм города
var gone := 0.0          # сколько уже разрушено

func _init(game) -> void:
	g = game

func build() -> void:
	cols = []
	total = 0.0
	gone = 0.0
	var x := 260.0
	var mid: float = g.WW / 2.0
	while x < g.WW - 260.0:
		var d: float = absf(x - mid) / (mid - 260.0)   # 0 — центр, 1 — окраина
		var kind := 0
		var wide := 3
		var high := 2 + randi() % 2
		if d < 0.09:
			kind = 3; wide = 5; high = 17
		elif d < 0.38:
			kind = 2; wide = 4; high = 8 + randi() % 6
		elif d < 0.72:
			kind = 1; wide = 3 + randi() % 2; high = 4 + randi() % 4
		for i in wide:
			var top := high
			if kind == 3:
				top -= absi(i - 2) * 3
			elif kind == 2 and (i == 0 or i == wide - 1):
				top -= 2
			add_col(x + i * BW, kind, top)
		x += wide * BW + (40 + randi() % 50 if kind < 2 else 26 + randi() % 26)

func add_col(x: float, kind: int, high: int) -> void:
	var ground: float = g.top_at(x)
	var list: Array = []
	var info: Dictionary = Tune.BLOCKS[kind]
	for i in high:
		list.append({"y": ground - i * BH, "vy": 0.0, "hp": info.hp, "max": info.hp, "k": kind, "t": 0.0, "win": randi() % 4})
		total += info.food
	cols.append({"x": x, "ground": ground, "still": false, "list": list})

func share() -> float:
	return gone / maxf(1.0, total)

func step(dt: float) -> void:
	for c in cols:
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

## Убирает этаж; share — какая доля корма досталась червю.
func drop(c: Dictionary, i: int, part: float) -> void:
	var b: Dictionary = c.list[i]
	c.list.remove_at(i)
	c.still = false
	gone += Tune.BLOCKS[b.k].food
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
			b.hp -= dmg
			if b.hp <= 0:
				drop(c, i, part)
			else:
				held += 1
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
			var y: float = b.y - BH
			var hot: bool = b.t > g.clock
			ci.draw_rect(Rect2(x, y, BW, BH), Color("#191b32"))
			ci.draw_rect(Rect2(x + 1.5, y + 1.5, BW - 3, BH - 2), info.wall.lightened(0.5) if hot else info.wall)
			ci.draw_rect(Rect2(x + 1.5, y + BH - 5, BW - 3, 4), info.wall.darkened(0.22))
			for k in 2:
				var on: bool = b.win != k
				ci.draw_rect(Rect2(x + 5 + k * 11, y + 6, 7, 9), info.win if on else info.wall.darkened(0.45))
			if b.hp < b.max * 0.67:
				ci.draw_polyline(PackedVector2Array([Vector2(x + 4, y + 3), Vector2(x + 12, y + 11), Vector2(x + 9, y + 20)]), Color("#191b32"), 2)
			if b.hp < b.max * 0.34:
				ci.draw_polyline(PackedVector2Array([Vector2(x + 24, y + 4), Vector2(x + 16, y + 12), Vector2(x + 22, y + 21)]), Color("#191b32"), 2)
			if i == c.list.size() - 1:
				ci.draw_rect(Rect2(x - 2, y - 4, BW + 4, 6), Color("#191b32"))
				ci.draw_rect(Rect2(x - 1, y - 3, BW + 2, 3), Color("#ed8fb4") if b.k == 0 else info.wall.lightened(0.25))
