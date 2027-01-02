extends RefCounted
## Гейзеры Пепельной крепости: пузырятся, потом бьют. Кто под струёй — летит выше крыш.

const CYCLE := 6.0
const BOIL := 3.4        # с этой секунды пузырится
const BLAST := 4.6       # с этой бьёт

var g
var list: Array = []     # {x, off, used}

func _init(game) -> void:
	g = game

func reset() -> void:
	list = []
	if not g.map.has("vents"):
		return
	var x := 520.0
	while x < g.right() - 300.0:
		# ищем щель между домами
		var at := x
		for k in 40:
			if not g.city.cols.any(func(c): return absf(c.x - at) < 34):
				break
			at += 9.0
		list.append({"x": at, "off": randf() * CYCLE, "used": -9.0})
		x = at + 560.0

func phase(v: Dictionary) -> float:
	return fmod(g.clock + v.off, CYCLE)

func step(_dt: float) -> void:
	for v in list:
		if phase(v) < BLAST:
			continue
		var line: float = g.line_at(v.x)
		for f in g.foes.duplicate():
			if f.k != "bunker" and absf(f.p.x - v.x) < 26 and f.p.y > line - 260:
				g.hurt(f, 99.0)
		if g.clock - v.used < 2.0 or absf(g.pos.x - v.x) > 30 * sqrt(g.size()) + 14:
			continue
		if g.pos.y > line - 40 and g.pos.y < line + 230 * sqrt(g.size()):
			v.used = g.clock
			g.arms.count("vent")
			g.pos = Vector2(v.x, line - 12)
			g.vel = Vector2(g.vel.x * 0.25, -930.0 * pow(g.size(), 0.25))
			g.ang = g.vel.angle()
			if not g.air:
				g.leave_ground(true)
			g.dashes = g.dash_max()
			g.say(g.pos + Vector2(0, -60), "гейзер!", Color("#ffb347"), true)
			g.snd.play("bigboom")

func draw(ci: CanvasItem, x0: float, x1: float) -> void:
	for v in list:
		if v.x < x0 - 80 or v.x > x1 + 80:
			continue
		var y: float = g.line_at(v.x)
		var p := phase(v)
		var ink := Color("#191b32")
		ci.draw_colored_polygon(PackedVector2Array([Vector2(v.x - 34, y + 4), Vector2(v.x - 14, y - 15), Vector2(v.x + 14, y - 15), Vector2(v.x + 34, y + 4)]), ink)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(v.x - 28, y + 3), Vector2(v.x - 12, y - 12), Vector2(v.x + 12, y - 12), Vector2(v.x + 28, y + 3)]), Color("#6b4350"))
		# жила вниз: видно, где ждать под землёй
		ci.draw_line(Vector2(v.x, y), Vector2(v.x, y + 210), Color(1.0, 0.55, 0.2, 0.18 if p < BOIL else 0.5), 16)
		ci.draw_rect(Rect2(v.x - 10, y - 13, 20, 4), Color("#ff9f43"))
		if p >= BLAST:
			var h := 420.0 * sin(PI * (p - BLAST) / (CYCLE - BLAST))
			for k in 3:
				var w := 44.0 - 13 * k + 4 * sin(g.now * 30 + k)
				ci.draw_rect(Rect2(v.x - w / 2, y - 12 - h, w, h), [Color(1.0, 0.45, 0.2, 0.55), Color(1.0, 0.65, 0.25, 0.75), Color(1.0, 0.9, 0.65, 0.9)][k])
		elif p >= BOIL:
			for k in 6:
				var t := fmod(g.now * 1.7 + k * 0.37, 1.0)
				ci.draw_circle(Vector2(v.x + sin(k * 2.4) * 11, y - 14 - t * 46), 6 * (1 - t) + 1, Color("#ffb347"))
