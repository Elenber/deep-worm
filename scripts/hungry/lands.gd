extends RefCounted
## Правила новых городов и секретных уровней: тонущие дома, лёд, поезда в туннелях, кучи хлама, лава, темнота и прочее.
## Что в каком городе включено, говорят метки в CITIES (tune.gd), числа — LANDS в kit.gd. В прежней игре всё это молчит.

const Kit := preload("res://scripts/hungry/kit.gd")
const Art := preload("res://scripts/art.gd")
const INK := Color("#191b32")
const RED := Color("#ed629f")
const GOLD := Color("#ffd58a")
const FIRE := Color("#ff9f43")
const ICE := Color("#a8e6f0")
const TRASH := ["junk_weight", "junk_fridge", "junk_hose", "junk_rail", "junk_till", "junk_battery", "junk_turbine", "junk_hydrant"]

var g
var spots: Array = []     # опасные места: {p, r, t — до срабатывания, l, d, col, by}
var chill := 0.0          # замёрз: ползёт медленнее
var sinking := {}         # какие дома тонут
var sink_cd := 0.0
var ice_cd := 0.0
var trains: Array = []    # поезда в туннелях: {deep, dir, x, wait, cars: [{hp, max, hit}]}
var train_cd := 0.0
var ram_cd := 0.0
var heaps: Array = []     # кучи хлама: {x, hp, max, hit, art, back}
var hot_y := 1e9          # выше этого — ещё земля, ниже — лава
var burn_cd := 0.0
var sky_t := 0.0          # сколько секунд подряд червь наверху, в Глубине
var dry := true           # ни разу не вылетел за этот заход
var thief_cd := 0.0
var round := 0            # какой босс по счёту: Все боссы и Бесконечный город
var when := 0.0           # когда следующий

func _init(game) -> void:
	g = game

func on(k: String) -> bool:
	return not g.classic and g.map.has(k)

func reset() -> void:
	spots = []
	chill = 0.0
	sinking = {}
	sink_cd = 12.0
	ice_cd = 0.0
	trains = []
	train_cd = 9.0
	ram_cd = 0.0
	heaps = []
	hot_y = 1e9
	burn_cd = 0.0
	sky_t = 0.0
	dry = true
	round = 0
	when = 0.0
	if g.classic:
		return
	when = (Kit.TOWNS[g.town].get("at", Kit.NUM.boss_at) if Kit.known(g.town) else Kit.NUM.boss_at) * g.hard_k("when")
	if rails():
		for d in Kit.LANDS.metro.deep:
			tunnel(d)
	if on("dump"):
		for i in Kit.LANDS.dump.n:
			heap(randf_range(250, g.right() - 250))

func rails() -> bool:
	return on("metro") or on("depot")

## Начало захода: особый запас сил у Великана и арены.
func start() -> void:
	if on("giant"):
		g.mass = Kit.LANDS.giant.mass
		g.stage = g.stage_of(g.size())
		g.place_body()
	if on("arena"):
		g.level = Kit.LANDS.arena.start
		g.picks = Kit.LANDS.arena.start
		g.hp = g.hp_max()

# ---------- каждый кадр ----------
func step(dt: float) -> void:
	if g.classic or g.map.has("calm"):
		return
	chill -= dt
	if g.air:
		dry = false
	if g.town == 8 and dry:
		g.arms.peak("under", g.town_time)
	hazards(dt)
	if on("bog"):
		bog(dt)
	if on("ice"):
		ice_cd -= dt
	if rails():
		rail(dt)
	if on("metro") and g.pos.y < Kit.LANDS.metro.roof:
		g.pos.y = Kit.LANDS.metro.roof
		g.vel.y = absf(g.vel.y) * 0.4
		g.burst(g.pos, 4, Color("#a89f94"), 220)
	if on("dump"):
		for q in heaps:
			q.hit -= dt
			if q.hp <= 0:
				q.back -= dt
				if q.back <= 0 and absf(q.x - g.pos.x) > 900:
					q.hp = q.max
	if on("lavatide"):
		lava(dt)
	if on("abyss"):
		abyss(dt)
	if on("giant") and g.win_t <= 0 and not g.agony.on:
		thin(dt)
	thieves(dt)

## Во сколько раз медленнее ползёт замёрзший.
func speed() -> float:
	return 0.62 if chill > 0 else 1.0

## Насколько крепко держится в повороте: на льду заносит.
func grip() -> float:
	return Kit.LANDS.ice.grip if on("ice") else 9.0

func spot(at: Vector2, r: float, wait: float, l: float, d: float, by: String, col := FIRE) -> void:
	spots.append({"p": at, "r": r, "t": wait, "l": l, "d": d, "by": by, "col": col})
	if spots.size() > 60:
		spots.pop_front()

func hazards(dt: float) -> void:
	for i in range(spots.size() - 1, -1, -1):
		var q: Dictionary = spots[i]
		q.t -= dt
		if q.t > 0:
			continue
		for k in range(-1, g.segs.size()):
			var w: Vector2 = g.pos if k < 0 else g.segs[k]
			if w.distance_to(q.p) < q.r + 6.0 * g.size():
				g.wound(q.d, w, q.by, q.p)
				break
		q.l -= dt
		if q.l <= 0:
			spots.remove_at(i)

## Удар червя в круге: поезда и кучи.
func bite(p: Vector2, r: float, d: float) -> void:
	hurt(func(q: Vector2, pad: float) -> bool: return q.distance_to(p) < r + pad, d)

func hurt(touch: Callable, d: float) -> void:
	if g.classic:
		return
	for t in trains.duplicate():
		if t.wait > 0:
			continue
		for i in t.cars.size():
			var c: Dictionary = t.cars[i]
			if c.hp > 0 and c.cd <= g.clock and touch.call(car_at(t, i), 24.0):
				c.cd = g.clock + 0.12
				c.hp -= d
				c.hit = 0.1
				if c.hp <= 0:
					wreck(t, i)
	for q in heaps:
		if q.hp > 0 and q.cd <= g.clock and touch.call(heap_at(q), 30.0):
			q.cd = g.clock + 0.12
			q.hp -= d
			q.hit = 0.1
			g.burst(heap_at(q), 2, Color("#c08a5a"), 200)
			if q.hp <= 0:
				spill(q)

# ---------- Болото ----------
## Дома по одному начинают тонуть; нижний этаж уходит в трясину, и съесть его уже нельзя.
func bog(dt: float) -> void:
	sink_cd -= dt
	if sink_cd <= 0:
		sink_cd = Kit.LANDS.bog.every
		var c: Dictionary = g.city.cols.pick_random()
		if not c.list.is_empty() and not sinking.has(c.house):
			sinking[c.house] = true
	for c in g.city.cols:
		if not sinking.has(c.house) or c.list.is_empty():
			continue
		c.dip = c.get("dip", 0.0) + Kit.LANDS.bog.speed * dt
		c.still = false
		if c.dip >= g.city.BH:
			c.dip -= g.city.BH
			c.list.remove_at(0)
			g.city.left -= 1
			if randf() < 0.3:
				g.burst(Vector2(c.x, g.line_at(c.x)), 3, g.map.ground[2], 120)

# ---------- Ледник ----------
## Вылетел с разгона — лёд раскололся, и дома вокруг посыпались.
func breach(p: Vector2) -> void:
	if not on("ice") or ice_cd > 0:
		return
	var wide: float = Kit.LANDS.ice.wide * sqrt(g.size())
	var hit := {}
	for c in g.city.cols:
		if absf(c.x - p.x) < wide and not c.list.is_empty():
			hit[c.house] = c
	if hit.is_empty():
		return
	ice_cd = Kit.LANDS.ice.crack
	for h in hit:
		g.city.collapse(h, Vector2(hit[h].x, p.y - 30))
	g.arms.count("crack")
	g.say(p + Vector2(0, -80), "лёд треснул!", ICE, true)
	for r in [wide * 0.6, wide]:
		g.rings.append({"p": p, "l": 1.2, "r": r})
	g.burst(p, 26, ICE, 460)
	g.shake = maxf(g.shake, 14)
	g.snd.play("bigboom", 0.0, 1.4)

# ---------- Метро и Депо ----------
func tunnel(deep: float) -> void:
	var C: int = g.C
	for x in g.GW:
		if x * C > g.right():
			break
		var y := int((g.line_at(x * C) + deep) / C)
		for k in range(-6, 7):
			if y + k > 0 and y + k < g.GH - 3:
				g.grid[(y + k) * g.GW + x] = 0
	g.dirty = true

func car_at(t: Dictionary, i: int) -> Vector2:
	var x: float = t.x - t.dir * i * 92.0
	return Vector2(x, g.line_at(clampf(x, 0, g.right())) + t.deep)

func rail(dt: float) -> void:
	train_cd -= dt
	ram_cd -= dt
	if train_cd <= 0 and not (g.boss.on and on("metro")):
		train_cd = (Kit.LANDS.depot.every if on("depot") else Kit.LANDS.metro.every) * randf_range(0.8, 1.2)
		send_train()
	for i in range(trains.size() - 1, -1, -1):
		var t: Dictionary = trains[i]
		if t.wait > 0:   # гудок: рельсы мигают
			t.wait -= dt
			continue
		t.x += t.dir * Kit.LANDS.metro.speed * dt
		for k in t.cars.size():
			t.cars[k].hit -= dt
		var end: float = t.x - t.dir * t.cars.size() * 92.0
		if t.dir > 0 and end > g.pos.x + 2200 or t.dir < 0 and end < g.pos.x - 2200:
			trains.remove_at(i)
			continue
		if ram_cd <= 0:
			ram(t)

func send_train() -> void:
	var dir := 1.0 if randf() < 0.5 else -1.0
	var far: float = 640.0 / g.cam.zoom.x + 700.0
	var deep: Array = Kit.LANDS.metro.deep
	var cars: Array = []
	for i in 5:
		var hp: float = 4.0 * g.wrath.tough()
		cars.append({"hp": hp, "max": hp, "hit": 0.0, "cd": 0.0})
	trains.append({"deep": deep[0] if g.pos.y < g.line_at(g.pos.x) + 470 else deep[1], "dir": dir, "x": g.pos.x - dir * far, "wait": Kit.LANDS.metro.warn, "cars": cars})
	g.snd.play("alarm", 200.0, 0.7)

func ram(t: Dictionary) -> void:
	for i in t.cars.size():
		if t.cars[i].hp <= 0:
			continue
		var at := car_at(t, i)
		for k in range(-1, g.segs.size()):
			var w: Vector2 = g.pos if k < 0 else g.segs[k]
			if absf(w.x - at.x) < 44 and absf(w.y - at.y) < 20 + 6 * g.size():
				ram_cd = 0.9
				g.wound(4.5 if i == 0 else 2.5, w, "поезда", at)
				if k < 0:
					g.vel += Vector2(t.dir * 420, -160)
				return

func wreck(t: Dictionary, i: int) -> void:
	var at := car_at(t, i)
	g.agony.ate(2)
	g.maws.ate("foe")
	g.ore.earn(at, 9.0 * g.num("kill", 0.0), true)
	g.swallow(at, 9.0, RED, 6)
	g.burst(at, 14, GOLD, 320)
	g.snd.play("boom")
	if t.cars.all(func(c): return c.hp <= 0):
		trains.erase(t)
		g.arms.count("rail")
		g.arms.count("train")
		g.mend(10.0)
		g.hud.flash("Поезд съеден! +10 здоровья", GOLD)
		g.snd.play("unlock")

# ---------- Свалка ----------
func heap(x: float) -> void:
	var art: Array = []
	for i in 9:
		art.append({"a": TRASH.pick_random(), "r": randf_range(-0.7, 0.7)})
	heaps.append({"x": x, "hp": 9.0, "max": 9.0, "hit": 0.0, "cd": 0.0, "back": 0.0, "art": art})

func heap_at(q: Dictionary) -> Vector2:
	return Vector2(q.x, g.line_at(q.x) - 26)

func spill(q: Dictionary) -> void:
	q.back = Kit.LANDS.dump.back
	q.max = 9.0 * g.wrath.tough()
	g.agony.ate(3)
	g.maws.ate("foe")
	g.tally.fell += 1
	g.mend(Kit.LANDS.dump.heal)
	g.ore.earn(heap_at(q), g.need() * Kit.LANDS.dump.ore, true)
	for c in [Color("#c08a5a"), Color("#a7aecf"), Color("#ed629f")]:
		g.burst(heap_at(q), 8, c, 360)
	g.shake = maxf(g.shake, 6)
	g.snd.play("boom")

# ---------- Вулкан ----------
func lava(dt: float) -> void:
	var q: Dictionary = Kit.LANDS.lava
	hot_y = 560.0 + lerpf(q.from, q.to, clampf(g.town_time / q.time, 0, 1))
	burn_cd -= dt
	if burn_cd > 0:
		return
	burn_cd = 0.6
	# всё, что под лавой, сгорело
	g.deep.gems = g.deep.gems.filter(func(w): return w.p.y < hot_y + 20)
	g.deep.beasts = g.deep.beasts.filter(func(w): return w.p.y < hot_y + 40)
	g.deep.lava = g.deep.lava.filter(func(w): return w.p.y < hot_y)
	for c in g.deep.caves:
		if c.p.y > hot_y:
			c.back = 1e12
			c.left = 0
	if g.ore.find != null and g.ore.find.y > hot_y - 20:
		g.ore.find = null
	for k in range(-1, g.segs.size()):
		var w: Vector2 = g.pos if k < 0 else g.segs[k]
		if w.y > hot_y:
			g.wound(q.burn, w, "лава", w + Vector2(0, 60))
			if k < 0:
				g.vel.y = minf(g.vel.y, -260.0)
			break

# ---------- Глубина ----------
func abyss(dt: float) -> void:
	sky_t = sky_t + dt if g.pos.y < g.line_at(g.pos.x) - 8 else 0.0
	burn_cd -= dt
	if sky_t > Kit.LANDS.abyss.free and burn_cd <= 0:
		burn_cd = Kit.LANDS.abyss.every
		g.wound(Kit.LANDS.abyss.burn, g.pos, "пожар наверху", g.pos + Vector2(0, -60))

# ---------- Великан ----------
func thin(dt: float) -> void:
	var was: float = g.mass
	g.mass *= 1.0 - Kit.LANDS.giant.thin * dt
	g.stage = g.stage_of(g.size())
	for low in [5000.0, 2200.0]:
		if was >= low and g.mass < low:
			g.hud.flash("Худеешь! Ешь больше", RED)
			g.snd.play("alarm")
	if g.mass < Kit.LANDS.giant.low:
		g.hurt_by = "голод"
		g.hp = 0.0
		if not g.agony.begin():
			g.finish()
		else:
			g.mass = Kit.LANDS.giant.low * 2.2

# ---------- воры ----------
## Магниты Свалки подтягивают лежащую руду к себе.
func thieves(dt: float) -> void:
	thief_cd -= dt
	var all: Array = g.foes.filter(func(f): return f.get("sort", "") == "thief")
	if all.is_empty():
		return
	for f in all:
		var at: Vector2 = f.p + Vector2(0, -22)
		for i in range(g.ore.list.size() - 1, -1, -1):
			var q: Dictionary = g.ore.list[i]
			var d: float = q.p.distance_to(at)
			if q.t < 1.0 or d > 260:
				continue
			if d < 22:
				f.loot = f.get("loot", 0.0) + q.n
				g.ore.list.remove_at(i)
			else:
				q.p = q.p.move_toward(at, 210 * dt)
				q.rest = false
				q.v = Vector2.ZERO

# ---------- боссы подряд ----------
func parade() -> bool:
	return on("arena") or on("endless")

## Кто выходит сейчас.
func boss_kind() -> String:
	if on("arena"):
		return Kit.PARADE[mini(round, Kit.PARADE.size() - 1)]
	if on("endless"):
		return Kit.PARADE.pick_random() if round > 0 else "queen"
	return Kit.TOWNS[g.town].boss

## Во сколько раз живучее очередной босс.
func stout() -> float:
	return 1.0 + round * (Kit.LANDS.arena.grow if on("arena") else Kit.LANDS.endless.grow) if parade() else 1.0

## Босс убит, но заход не кончился. Возвращает, идём ли дальше.
func another() -> bool:
	if not parade() or on("arena") and round + 1 >= Kit.PARADE.size():
		return false
	round += 1
	var n: int = Kit.LANDS.arena.more
	if on("arena"):
		g.level += n
		g.picks += n
		g.prize += 1
		g.picks += 1
		when = g.town_time + Kit.LANDS.arena.rest
	else:
		g.prize += 1
		g.picks += 1
		when = Kit.LANDS.endless.every * (round + 1)
	g.mend(g.hp_max() * (0.8 if on("arena") else 0.5))
	g.arms.peak("bosses", round)
	g.next_boss()
	g.hud.flash("Боссов съедено: %d. Следующий — %s" % [round, g.boss.title()], GOLD)
	g.snd.play("win")
	return true

# ---------- отрисовка ----------
## Под домами: туннели, кучи.
func draw_under(x0: float, x1: float) -> void:
	if g.classic:
		return
	if rails():
		for d in Kit.LANDS.metro.deep:
			var hot: bool = trains.any(func(t): return t.deep == d and t.wait > 0 and int(g.now * 8) % 2 == 0)
			var was = null
			var x := floorf(x0 / 60.0) * 60.0
			while x < x1 + 60:
				var p := Vector2(x, g.line_at(clampf(x, 0, g.right())) + d + 26)
				if was != null and x < g.right() and x > 0:
					g.draw_line(was, p, INK, 9)
					g.draw_line(was, p, RED if hot else Color("#8a86a0"), 4)
					g.draw_line(p + Vector2(0, -4), p + Vector2(0, 8), Color("#5a4a48"), 10)
				was = p
				x += 60
	for q in heaps:
		if q.hp <= 0 or q.x < x0 - 90 or q.x > x1 + 90:
			continue
		var base := Vector2(q.x, g.line_at(q.x) + 2)
		var tint := Color(1.8, 1.8, 1.8) if q.hit > 0 else Color(0.82, 0.78, 0.8)
		for i in 9:
			var row := 0 if i < 4 else 1 if i < 7 else 2
			var k: int = [i - 1.5, i - 5.0, i - 7.5][row] * 2
			g.part(q.art[i].a, base + Vector2(k * 13, -14 - row * 22), 38, q.art[i].r, false, tint)

func draw(x0: float, x1: float) -> void:
	if g.classic:
		return
	for t in trains:
		if t.wait > 0:
			continue
		for i in t.cars.size():
			var c: Dictionary = t.cars[i]
			var at := car_at(t, i)
			if c.hp > 0 and at.x > x0 - 80 and at.x < x1 + 80:
				g.part("loco" if i == 0 else "wagon", at + Vector2(0, 27), 94, 0, true, Color(2.2, 2.2, 2.2) if c.hit > 0 else Color(1.15, 1.1, 1.2), Vector2(t.dir, 1))
				if i == 0:
					g.draw_colored_polygon(PackedVector2Array([at + Vector2(44 * t.dir, -6), at + Vector2(330 * t.dir, -46), at + Vector2(330 * t.dir, 40)]), Color(1, 0.95, 0.7, 0.14))
	for q in spots:
		if q.p.x < x0 - q.r or q.p.x > x1 + q.r:
			continue
		if q.t > 0:
			g.draw_circle(q.p, q.r, Color(q.col, 0.12))
			g.draw_arc(q.p, q.r, 0, TAU, 32, Color(q.col, 0.5 + 0.4 * sin(g.now * 22)), 4)
		else:
			g.draw_circle(q.p, q.r * (0.95 + 0.05 * sin(g.now * 9 + q.p.x)), Color(q.col, 0.45 * clampf(q.l, 0, 1) + 0.1))
			g.draw_circle(q.p, q.r * 0.6, Color(q.col.lightened(0.4), 0.3 * clampf(q.l, 0, 1)))
	if on("lavatide") and hot_y < g.WH:
		var pts := PackedVector2Array()
		var x := x0
		while x < x1 + 40:
			pts.append(Vector2(x, hot_y + 7 * sin(x * 0.018 + g.now * 2.2) + 4 * sin(x * 0.041 - g.now * 3)))
			x += 24
		var line := pts.duplicate()
		pts.append(Vector2(x1 + 40, g.WH + 200))
		pts.append(Vector2(x0, g.WH + 200))
		g.draw_colored_polygon(pts, Color(0.93, 0.36, 0.14, 0.86))
		g.draw_polyline(line, Color("#ffe2a6"), 7)
		for i in 9:
			var bx: float = x0 + fmod(i * 397.0 + floorf(g.now * 0.5 + i * 0.3) * 211.0, x1 - x0)
			var u := fmod(g.now * 0.5 + i * 0.3, 1.0)
			g.draw_circle(Vector2(bx, hot_y + 40 - 34 * u), 9 * (1 - u) + 2, Color("#ffb347"))
	if on("abyss"):
		var x := floorf(x0 / 46.0) * 46.0
		while x < x1:
			var y: float = g.line_at(clampf(x, 0, g.right()))
			var h: float = 50 + 26 * sin(g.now * 5 + x * 0.3) + 18 * sin(g.now * 9 + x)
			g.draw_colored_polygon(PackedVector2Array([Vector2(x - 26, y), Vector2(x + 3 * sin(g.now * 4 + x), y - h), Vector2(x + 26, y)]), Color(1.0, 0.45, 0.2, 0.34))
			x += 46
	if on("metro"):
		roof(x0, x1)
	if chill > 0:
		for i in range(0, g.segs.size(), 2):
			g.draw_circle(g.segs[i], 15 * g.size(), Color(ICE, 0.3))

## Потолок Метро: балки и лампы.
func roof(x0: float, x1: float) -> void:
	var y: float = Kit.LANDS.metro.roof - 24
	g.draw_rect(Rect2(x0 - 50, y - 1400, x1 - x0 + 100, 1400), Color("#2b2a3e"))
	g.draw_rect(Rect2(x0 - 50, y - 16, x1 - x0 + 100, 16), Color("#55516b"))
	g.draw_line(Vector2(x0 - 50, y), Vector2(x1 + 50, y), INK, 5)
	var x := floorf(x0 / 300.0) * 300.0
	while x < x1 + 300:
		g.draw_rect(Rect2(x - 13, y, 26, 22), INK)
		g.draw_circle(Vector2(x, y + 25), 10, Color("#ffe2a6"))
		g.draw_colored_polygon(PackedVector2Array([Vector2(x - 12, y + 26), Vector2(x + 12, y + 26), Vector2(x + 120, y + 330), Vector2(x - 120, y + 330)]), Color(1, 0.9, 0.65, 0.07))
		x += 300

## Темнота Ночи: поверх всего, кроме полосок.
func draw_night(w: float) -> void:
	if not on("night"):
		return
	var r: float = Kit.LANDS.night.see * sqrt(g.size()) * (1.5 if g.maws.feasting() else 1.0)
	var dark := Color(0.035, 0.04, 0.1)
	for i in 6:
		g.draw_arc(g.pos, r + 26 * i, 0, TAU, 72, Color(dark, 0.15 + 0.14 * i), 28)
	g.draw_arc(g.pos, r + 138 + w, 0, TAU, 72, Color(dark, 0.95), w * 2)
	if g.boss.on:   # глаза босса видны издалека
		for s in [-1, 1]:
			g.draw_circle(g.boss.p + Vector2(s * 16, -6) * g.boss.z, 6 * g.boss.z, Color(RED, 0.6 + 0.3 * sin(g.now * 5)))
