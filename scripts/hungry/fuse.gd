extends RefCounted
## Гибриды: два выросших органа сливаются. Сила обоих остаётся, место освобождается, появляется новое свойство.

const Tune := preload("res://scripts/hungry/tune.gd")
const GOLD := Color("#ffd58a")

var g
var plates := 0          # самородные пластины: каждая держит один удар
var eaten := 0           # сколько проглочено с последнего лечения Прорвы
var back := 0.0          # с какого времени снова сработает Второе дыхание
var sting := 0.0

func _init(game) -> void:
	g = game

func reset() -> void:
	plates = 0
	eaten = 0
	back = 0.0
	sting = 0.0

func on(k: String) -> bool:
	return g.up(k) > 0

func taken() -> Array:
	return g.perks.keys().filter(func(k): return Tune.HYBRIDS.has(k))

## В каком гибриде уже живёт орган; пусто — сам по себе.
func home(k: String) -> String:
	for h in taken():
		if Tune.HYBRIDS[h].of.has(k):
			return h
	return ""

func grown(k: String) -> bool:
	return g.up(k) >= Tune.HYBRID_AT and g.fork_of(k) != "" and home(k) == ""

## Какие слияния доступны прямо сейчас.
func ready() -> Array:
	return Tune.HYBRIDS.keys().filter(func(h): return g.up(h) == 0 and Tune.HYBRIDS[h].of.all(grown))

## Чем заняты места: по одной записи на орган или гибрид.
func cells() -> Array:
	var out := []
	for k in g.organs():
		if home(k) == "":
			out.append([k])
	for h in taken():
		out.append(Tune.HYBRIDS[h].of)
	return out

## С каким своим органом этот может слиться: [гибрид, напарник] или пусто.
func match_for(k: String) -> Array:
	if home(k) != "":
		return []
	for h in Tune.HYBRIDS:
		var of: Array = Tune.HYBRIDS[h].of
		if of.has(k):
			var mate: String = of[0] if of[1] == k else of[1]
			if g.up(mate) > 0 and home(mate) == "":
				return [h, mate]
	return []

func hint(k: String) -> String:
	var m := match_for(k)
	return "" if m.is_empty() else "%d ранг + %s → %s" % [Tune.HYBRID_AT, Tune.UPS[m[1]].n, Tune.HYBRIDS[m[0]].n]

func fused(h: String) -> void:
	g.hud.flash("Гибрид: %s! Место свободно" % Tune.HYBRIDS[h].n, GOLD)
	g.rings.append({"p": g.pos, "l": 1.4, "r": 320.0})
	g.burst(g.pos, 30, GOLD, 420)
	g.shake = 12
	g.snd.play("unlock")

# ---------- свойства ----------
## Жало: хвост сам пускает ракеты.
func step(dt: float) -> void:
	sting -= dt
	if not on("sting") or sting > 0 or g.segs.is_empty():
		return
	sting = 0.3
	var from: Vector2 = g.segs[-1]
	if from.y > g.line_at(from.x):
		return
	var far: float = 460.0 * sqrt(g.size())
	var to = g.city.near(from, far)
	for f in g.foes:
		if f.p.distance_to(from) < far * 0.7:
			to = f.p
			break
	if to == null:
		return
	sting = 1.1
	g.shots.append({"p": from, "v": (to - from).normalized() * 480, "l": 1.4, "d": g.power() * 2.0, "mine": true, "boom": 50.0 * sqrt(g.size())})
	g.snd.play("rocket")

## Прорва: каждые столько проглоченных лечат.
func ate() -> void:
	if not on("glut"):
		return
	eaten += 1
	if eaten >= Tune.GLUT.every:
		eaten = 0
		g.mend(g.hp_max() * Tune.GLUT.heal)
		g.say(g.pos + Vector2(0, -40 * g.size()), "+%d" % roundi(g.hp_max() * Tune.GLUT.heal), GOLD)

func gem() -> void:
	if on("plates"):
		plates = mini(Tune.PLATES, plates + 1)

## Держит ли удар самородная пластина.
func blocked(p: Vector2) -> bool:
	if plates <= 0:
		return false
	plates -= 1
	g.rings.append({"p": p, "l": 1.0, "r": 60.0 * g.size()})
	g.say(p + Vector2(0, -24), "пластина", GOLD)
	return true

## Второе дыхание: вместо смерти — треть здоровья.
func saved() -> bool:
	if not on("rebirth") or g.clock < back:
		return false
	back = g.clock + Tune.REBIRTH
	g.hp = g.hp_max() / 3.0
	g.safe = 2.5
	g.rings.append({"p": g.pos, "l": 1.4, "r": 400.0})
	g.hud.flash("Второе дыхание!", GOLD)
	g.snd.play("grow")
	return true

func roared(r: float) -> void:
	if on("dragon"):
		var dir := Vector2.from_angle(g.ang)
		for i in range(1, 6):
			g.later.append({"t": g.clock + 0.07 * i, "p": g.pos + dir * r * 0.75 * i, "r": r * (0.4 + 0.07 * i), "d": g.power() * 1.6})
	if on("salvo"):
		for i in 10:
			g.shots.append({"p": g.pos, "v": Vector2.from_angle(TAU * i / 10.0) * 460, "l": 0.9, "d": g.power() * 1.5, "mine": true, "boom": 45.0 * sqrt(g.size())})
		g.snd.play("rocket")

func breached() -> void:
	var s: float = sqrt(g.size())
	if on("volcano"):
		for i in 6:
			g.shots.append({"p": g.pos + Vector2(0, -20), "v": Vector2(-300 + 120 * i, -430 - 40 * (i % 2)) * s, "l": 4.0, "d": g.power() * 1.4, "mine": true, "boom": 55.0 * s, "g": 700.0})
	if on("wave"):
		for i in range(1, 7):
			for d in [-1, 1]:
				var x: float = g.pos.x + d * i * 95.0 * s
				if x > 30 and x < g.right() - 30:
					g.later.append({"t": g.clock + 0.09 * i, "p": Vector2(x, g.line_at(x) - 10), "r": 60.0 * s, "d": g.power()})

## Пластины видны кружками вокруг головы.
func draw() -> void:
	for i in plates:
		var p: Vector2 = g.pos + Vector2.from_angle(g.now * 2.0 + TAU * i / maxi(1, plates)) * 34.0 * g.size()
		g.draw_circle(p, 7.0 * sqrt(g.size()), Color("#191b32"))
		g.draw_circle(p, 5.0 * sqrt(g.size()), GOLD)
