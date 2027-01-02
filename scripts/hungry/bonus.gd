extends RefCounted
## Бонусы на карте. Узлы: под охраной лежит оружие или хлам на этот заход.
## Реликвии: лежат глубоко, берутся один раз и навсегда открывают механику — Чутьё, Норы, Изгнание, Вызов.

const Kit := preload("res://scripts/hungry/kit.gd")
const Tune := preload("res://scripts/hungry/tune.gd")
const INK := Color("#191b32")
const GOLD := Color("#ffd58a")
const ICE := Color("#a8e6f0")

var g
var banned := {}         # изгнано из выбора до конца захода
var bans := 0            # сколько изгнаний осталось
var holes: Array = []    # входы в Норы
var hole_cd := 0.0
var call_cd := 0.0       # до следующего Вызова
var note := ""           # что дала реликвия: подсказка внизу экрана
var note_t := 0.0

func _init(game) -> void:
	g = game

func has(k: String) -> bool:
	return not g.classic and g.save.get("relic", {}).has(k)

func reset() -> void:
	banned = {}
	bans = (Kit.BANS if has("banish") else 0) + int(g.meta("ban"))
	call_cd = Kit.CALL.first
	note_t = 0.0

## Разложить бонусы по новому городу.
func place() -> void:
	holes = []
	hole_cd = 0.0
	if g.classic or g.map.has("calm"):
		return
	var pool: Array = (Kit.WEAPONS.keys() + Kit.JUNK.keys()).filter(func(k): return g.arms.unlocked(k) and g.up(k) == 0)
	pool.shuffle()
	for part in Kit.NODES:
		if pool.is_empty():
			break
		var at := spot(g.right() * part)
		g.deep.dig(at, 80.0, "node")
		g.deep.gems[-1].item = pool.pop_back()
	for k in Kit.RELICS:
		if not has(k) and int(Kit.RELICS[k].town) == g.town:
			var x: float = g.right() * Kit.RELICS[k].at + randf_range(-250, 250)
			g.deep.gems.append({"p": Vector2(x, g.line_at(x) + randf_range(1020, 1120)), "k": "relic", "cave": {}, "id": k})
	if has("burrow"):
		for part in Kit.HOLES:
			var x: float = g.right() * part
			holes.append(Vector2(x, g.line_at(x) + 255))
			g.carve(holes[-1], 9)

## Место между лакунами, где рядом нет вулкана.
func spot(x: float) -> Vector2:
	var best := Vector2(x, g.line_at(x) + 600)
	var bd := 1e9
	var at := 980.0
	while at < g.right() - 400:
		var p := Vector2(at, g.line_at(at) + 600)
		var d := absf(at - x)
		if d < bd and not g.deep.lava.any(func(v): return v.p.distance_to(p) < 260):
			bd = d
			best = p
		at += 140.0 if g.deep.caves.any(func(c): return absf(c.p.x - at) < 230) else 60.0
	return best

func nodes() -> Array:
	return g.deep.gems.filter(func(q): return q.k == "node")

## Предмет из узла: новый, если есть место, иначе ранг тому, что уже есть.
func grab(q: Dictionary) -> void:
	var k: String = q.item
	var full: bool = g.up(k) == 0 and (g.arms.weapons() if Kit.WEAPONS.has(k) else g.arms.junk()).size() >= Kit.SLOTS
	if full or g.up(k) >= Kit.top(k):
		var own: Array = (g.arms.weapons() + g.arms.junk()).filter(func(w): return g.up(w) < Kit.top(w))
		if own.is_empty():
			g.mend(g.hp_max() * 0.25)
			return
		k = own.pick_random()
	g.perks[k] = g.up(k) + 1
	if k == "fridge":
		g.mend(25.0)
	g.rec.note("node", {"k": k})
	g.hud.flash("%s: %s" % ["Добыто" if g.up(k) == 1 else "Ранг %d" % g.up(k), Kit.item(k).n], GOLD)
	shine(q.p)

func relic(q: Dictionary) -> void:
	if not g.save.has("relic"):
		g.save.relic = {}
	g.save.relic[q.id] = 1
	g.store()
	var u: Dictionary = Kit.RELICS[q.id]
	if q.id == "banish":
		bans += Kit.BANS
	note = "%s: %s" % [u.n, u.d]
	note_t = 9.0
	g.rec.note("relic", {"k": q.id})
	g.hud.flash("Реликвия: %s!" % u.n, ICE)
	shine(q.p)

func shine(p: Vector2) -> void:
	for r in [120.0, 220.0, 320.0]:
		g.rings.append({"p": p, "l": 1.3, "r": r})
	g.burst(p, 30, GOLD, 420)
	g.shake = 10
	g.slow = 0.3
	g.snd.play("unlock")
	g.snd.play("bigboom")

func step(dt: float) -> void:
	note_t -= dt
	hole_cd -= dt
	if g.classic:
		return
	if g.wrath.champ().is_empty():
		call_cd -= dt
	if hole_cd <= 0 and not g.air:
		for i in holes.size():
			if holes[i].distance_to(g.pos) < 30.0 + 10.0 * g.size():
				leap(i)
				break

## Норы: вход выводит из соседней в ту сторону, куда ползёшь.
func leap(i: int) -> void:
	var dir := 1 if g.vel.x >= 0 else -1
	var to: Vector2 = holes[posmod(i + dir, holes.size())]
	hole_cd = 4.0
	g.pos = to
	g.ang = -0.25 if dir > 0 else PI + 0.25
	g.vel = Vector2.from_angle(g.ang) * g.pace()
	g.trail = [to]
	for k in 60:
		g.trail.append(to)
	g.place_body()
	g.safe = maxf(g.safe, 1.2)
	g.cam.position = g.cam_goal()
	g.cam.reset_smoothing()
	g.rings.append({"p": to, "l": 1.0, "r": 200.0})
	g.snd.play("breach")

# ---------- Изгнание и Вызов ----------
func can_ban() -> bool:
	return bans > 0 and g.choosing and g.can_swap()

func ban(i: int) -> void:
	if not can_ban() or i >= g.offer.size():
		return
	bans -= 1
	banned[g.offer[i]] = true
	g.rec.note("ban", {"k": g.offer[i]})
	g.make_offer()
	if g.offer.is_empty():
		g.choosing = false
		g.picks = 0
	g.hud.show_choice()

func can_call() -> bool:
	return has("call") and call_cd <= 0 and g.running and g.wrath.champ().is_empty() and not g.boss.on and not g.agony.on and not g.map.has("capital")

func summon() -> void:
	if not can_call():
		return
	call_cd = Kit.CALL.every
	g.wrath.champ_cd = maxf(g.wrath.champ_cd, 30.0)
	g.wrath.call_champ()
	g.rec.note("call")

# ---------- отрисовка ----------
func draw() -> void:
	for p in holes:
		var spin: float = g.now * 2.0
		g.draw_circle(p, 46, Color(INK, 0.9))
		for i in 3:
			g.draw_arc(p, 42.0 - 11 * i, spin * (1 + i * 0.4), spin * (1 + i * 0.4) + 4.2, 28, Color(ICE, 0.75 - 0.2 * i), 5)

## Узел: предмет на подставке, под решёткой, пока жив сторож. Реликвия светится сама.
func draw_gem(q: Dictionary, s: float) -> void:
	var p: Vector2 = q.p + Vector2(0, 4 * sin(g.now * 2.2 + q.p.x))
	var col := ICE if q.k == "relic" else GOLD
	for i in 3:
		g.draw_circle(p, (52.0 - 13 * i) * s, Color(col, 0.11 + 0.03 * sin(g.now * 4)))
	var art: String = Kit.RELICS[q.id].art if q.k == "relic" else Kit.item(q.item).art
	g.part(art, p, 46.0 * s, 0.0, false, Color(1.15, 1.15, 1.2))
	if q.k == "node" and q.cave.left > 0:
		for i in 5:
			var x: float = (-30.0 + 15.0 * i) * s
			g.draw_line(p + Vector2(x, -36 * s), p + Vector2(x, 36 * s), INK, 6.0 * s)
			g.draw_line(p + Vector2(x, -36 * s), p + Vector2(x, 36 * s), Color("#a7aecf"), 3.0 * s)
