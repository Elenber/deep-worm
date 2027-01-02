extends RefCounted
## Оружие и хлам: что предложить на уровне, эволюции и как всё это бьёт.
## Урон считается от силы укуса, поэтому растёт вместе с червём. Данные — в kit.gd.

const Tune := preload("res://scripts/hungry/tune.gd")
const Kit := preload("res://scripts/hungry/kit.gd")
const Art := preload("res://scripts/art.gd")
const Arsenal := preload("res://scripts/hungry/arsenal.gd")
const INK := Color("#191b32")
const GOLD := Color("#ffd58a")
const RED := Color("#ed629f")
const MINT := Color("#a6ed91")
const FIRE := Color("#ff9f43")
const STEEL := Color("#d8d2e4")

var g
var evo := {}             # что уже эволюционировало
var thorn_cd := 0.0
var tongue_cd := 0.0
var tongues: Array = []   # {k, o, t, tip, held, c, car, n}
var slime: Array = []     # {p, l, full, fire}: в порядке пути, от старого к новому
var slime_cd := 0.0
var spread_cd := 0.0
var last_drop := Vector2.INF
var flame_on := 0.0
var flame_cd := 0.0
var flame_hit := 0.0
var gun_cd := 0.0
var gun_i := 0
var heat := 0.0           # Батарея: разгон, 0..1
var hot := 0.0            # и перегрев
var gun_a := {}          # куда смотрит каждый ствол
var aim_at := Vector2.ZERO
var aim_t := 0.0
var flashes: Array = []   # вспышки у стволов: {i — ствол, l}

var more                  # оружие, которое открывается по ходу игры
var watch_cd := 0.0
var found: Array = []     # что открылось за этот заход

func _init(game) -> void:
	g = game
	more = Arsenal.new(game)

## Новый заход: в руках только оружие червяка.
func reset() -> void:
	evo = {}
	found = []
	new_town()
	if not g.classic:
		g.perks[Kit.WORMS[g.worm].start] = 1

func new_town() -> void:
	thorn_cd = 0.0
	tongue_cd = 1.0
	tongues = []
	slime = []
	slime_cd = 0.0
	spread_cd = 0.0
	last_drop = Vector2.INF
	flame_on = 0.0
	flame_cd = 1.0
	flame_hit = 0.0
	gun_cd = 0.5
	heat = 0.0
	hot = 0.0
	flashes = []
	gun_a = {}
	aim_t = 0.0
	more.new_town()

# ---------- что взято и что предложить ----------
func weapons() -> Array:
	return g.perks.keys().filter(func(k): return Kit.WEAPONS.has(k))

func junk() -> Array:
	return g.perks.keys().filter(func(k): return Kit.JUNK.has(k))

func evolved(k: String) -> bool:
	return evo.has(k)

## Как предмет называется сейчас: после эволюции — по-новому. Значок прежний.
func look(k: String) -> Dictionary:
	var u: Dictionary = Kit.item(k)
	return {"n": u.evo.n if evolved(k) else u.n, "art": u.art}

## Каким сегментом оружие видно на теле; хлам лежит внутри и не виден.
func seg(k: String) -> String:
	return "" if not Kit.WEAPONS.has(k) else Kit.WEAPONS[k].evo.seg if evolved(k) else Kit.WEAPONS[k].seg

func unlocked(k: String) -> bool:
	return not Kit.item(k).has("lock") or g.save.get("kit", {}).has(k)

## Оружие, которое созрело: высший ранг и нужный хлам в животе.
func ready() -> Array:
	return weapons().filter(func(k): return not evolved(k) and g.up(k) >= Kit.RANKS and g.up(Kit.WEAPONS[k].key) > 0)

## Сколько карточек на выбор.
func many() -> int:
	return 4 if g.bonus.has("fourth") else 3

func offer() -> Array:
	var m := many()
	if g.prize > 0:
		var ripe := ready()
		if not ripe.is_empty():
			ripe.shuffle()
			return ripe.slice(0, m).map(func(k): return "evo_" + k)
	var own: Array = (weapons() + junk()).filter(func(k): return g.up(k) < Kit.top(k) and not g.bonus.banned.has(k))
	own.shuffle()
	var fresh: Array = []
	if weapons().size() < Kit.SLOTS:
		fresh += Kit.WEAPONS.keys().filter(func(k): return g.up(k) == 0 and unlocked(k))
	if junk().size() < Kit.SLOTS:
		fresh += Kit.JUNK.keys().filter(func(k): return g.up(k) == 0 and unlocked(k))
	fresh = fresh.filter(func(k): return not g.bonus.banned.has(k))
	fresh.shuffle()
	if g.prize > 0:   # добыча вожака растит то, что уже есть
		return (own + fresh).slice(0, m)
	# чаще показываем пару к тому, что уже взято
	if randf() < 0.5:
		for k in fresh:
			if mates(k).any(func(m): return g.up(m) > 0):
				fresh.erase(k)
				fresh.push_front(k)
				break
	var n := 1 if randf() < 0.5 else 2
	var out: Array = own.slice(0, n) + fresh.slice(0, m - n)
	out += (own.slice(n) + fresh.slice(m - n)).slice(0, m - out.size())
	out.shuffle()
	return out

## С чем предмет складывается: оружие — со своим хламом, хлам — с одним или двумя видами оружия.
func mates(k: String) -> Array:
	return [Kit.WEAPONS[k].key] if Kit.WEAPONS.has(k) else Kit.pairs(k)

func take(k: String) -> void:
	if k.begins_with("evo_"):
		evolve(k.trim_prefix("evo_"))
		g.prize -= 1
		return
	var more := 1
	if g.prize > 0:
		g.prize -= 1
		more = mini(Tune.CHAMP.ranks, Kit.top(k) - g.up(k))
	g.perks[k] = g.up(k) + more
	if k == "fridge":
		g.mend(25.0 * more)

func evolve(k: String) -> void:
	evo[k] = true
	peak("evos", evo.size())
	g.rec.note("evolve", {"k": k})
	g.hud.flash(Kit.WEAPONS[k].evo.n + "!", GOLD)
	for r in [220.0, 340.0, 460.0]:
		g.rings.append({"p": g.pos, "l": 1.4, "r": r})
	g.burst(g.pos, 40, GOLD, 480)
	g.slow = 0.4
	g.shake = 16
	g.snd.play("bigboom")
	g.snd.play("unlock", 0.0, 0.8)

## Закрытое открывается прямо посреди захода и сразу попадает в выбор.
func watch(dt: float) -> void:
	watch_cd -= dt
	if watch_cd > 0:
		return
	watch_cd = 0.5
	if not g.save.has("stat"):
		g.save.stat = {}
	g.save.stat["with_" + g.worm] = maxf(float(g.save.stat.get("with_" + g.worm, 0.0)), g.clock)   # лучший заход этим червяком
	for k in Kit.locked():
		if not unlocked(k) and near_open(k) and have(k) >= Kit.item(k).lock.n:
			open(k)

## Счёт, который копится между заходами.
func count(what: String, n := 1.0) -> void:
	if g.classic:
		return
	if not g.save.has("stat"):
		g.save.stat = {}
	g.save.stat[what] = float(g.save.stat.get(what, 0.0)) + n
	if g.town > 0:   # и отдельно в каждом городе: у них свои задания
		var here := "%s@%d" % [what, g.town]
		g.save.stat[here] = float(g.save.stat.get(here, 0.0)) + n

## Лучший результат за один заход.
func peak(what: String, n: float) -> void:
	if not g.save.has("stat"):
		g.save.stat = {}
	g.save.stat[what] = maxf(float(g.save.stat.get(what, 0.0)), n)

## Можно ли открыть предмет прямо в этом заходе.
func near_open(k: String) -> bool:
	return Kit.item(k).lock.k == "with" or g.town >= Kit.town(k)

## Сколько уже сделано для открытия предмета.
func have(k: String) -> int:
	var l: Dictionary = Kit.item(k).lock
	match l.k:
		"clock": return int(g.clock)
		"level": return g.level
		"segs": return g.want_segs()
		"with": return int(g.save.get("stat", {}).get("with_" + l.of, 0))
		"folk": return g.tally.get("folk", 0)
		"rank": return l.of.map(func(w): return g.up(w)).max()
	return int(g.save.get("stat", {}).get(l.k if Kit.town(k) == 0 else "%s@%d" % [l.k, Kit.town(k)], 0))

## Что откроется раньше всего: для экрана после захода. Пусто — открыто всё.
func next_lock() -> String:
	var best := ""
	var bk := -1.0
	for k in Kit.locked():
		if unlocked(k) or not g.open(Kit.town(k)) or (Kit.item(k).lock.k == "with" and not unlocked(Kit.item(k).lock.of)):
			continue   # туда ещё не добраться, дразнить рано
		var part: float = float(have(k)) / Kit.item(k).lock.n
		if part > bk:
			bk = part
			best = k
	return best

func open(k: String) -> void:
	if unlocked(k):
		return
	if not g.save.has("kit"):
		g.save.kit = {}
	g.save.kit[k] = 1
	found.append(k)
	g.store()
	g.rec.note("unlock", {"k": k})
	g.hud.flash(("Открыт червяк: %s!" if Kit.WORMS.has(k) else "Открыто: %s!") % Kit.item(k).n, GOLD)
	g.snd.play("unlock")

# ---------- поправки к числам червя ----------
func reach() -> float:
	return 1.0 if g.classic else Kit.WORMS[g.worm].reach

func force() -> float:
	return 1.0 + 0.12 * g.up("weight") + g.meta("might")

func longer() -> float:
	return 1.0 + 0.25 * g.up("hydrant") + g.meta("long")

## Колокол: размах всего оружия.
func area() -> float:
	return 1.0 + 0.12 * g.up("bell") + g.meta("area")

## Аккумулятор: во сколько раз короче перезарядка.
func quick() -> float:
	return pow(0.92, g.up("battery")) * (1.0 - g.meta("haste"))

# ---------- каждый кадр ----------
func step(dt: float) -> void:
	if g.classic:
		return
	watch(dt)
	if g.up("thorn") > 0:
		thorns(dt)
	if g.up("tongue") > 0:
		tongue(dt)
	if g.up("slime") > 0 or not slime.is_empty():
		trail(dt)
	if g.up("flame") > 0:
		flame(dt)
	if g.up("turret") > 0:
		turrets(dt)
	more.step(dt)
	for i in range(flashes.size() - 1, -1, -1):
		flashes[i].l -= dt
		if flashes[i].l <= 0:
			flashes.remove_at(i)

## Ранит всех, кого касается touch(точка, запас). Каждого один раз за вызов. Возвращает, сколько убито.
func sweep(touch: Callable, d: float) -> int:
	var dead := 0
	for h in g.wrath.hunters.duplicate():
		var b: float = g.wrath.big(h)
		var near: bool = touch.call(h.p, 14.0 * b)
		for i in range(0, h.segs.size(), 2):
			near = near or touch.call(h.segs[i], 8.0 * b)
		if near:
			g.wrath.harm(h, d)
			dead += int(h.hp <= 0)
	for b in g.deep.beasts.duplicate():
		if touch.call(b.p, Tune.BEASTS[b.k].r * g.deep.scale()):
			g.deep.harm(b, d)
			dead += int(b.hp <= 0)
	for f in g.foes.duplicate():
		if f.hp > 0 and touch.call(f.p + Vector2(0, -8 if f.k != "drone" else 0), 14.0 * g.wrath.big(f)):
			g.hurt(f, d)
			dead += int(f.hp <= 0)
	g.lands.hurt(touch, d)
	for c in g.events.cars.duplicate():
		if touch.call(c.p + Vector2(0, -14), 20.0):
			g.events.bite(c.p + Vector2(0, -14), 4.0, d)
	if g.boss.on and g.boss.sore <= 0:
		for i in range(g.boss.segs.size() - 1, -1, -1):
			if touch.call(g.boss.segs[i], 16.0 * g.boss.z):
				g.boss.bite(g.boss.segs[i], 2.0, d)
				break
	return dead

## Люди и машинки, которых коснулось, идут в корм.
func gather(touch: Callable, more := 1.0) -> void:
	for i in range(g.folk.size() - 1, -1, -1):
		var f: Dictionary = g.folk[i]
		var at := Vector2(f.x, g.stand_at(f.x) - 8)
		if touch.call(at, 8.0):
			g.folk.remove_at(i)
			g.tally.folk += 1
			g.maws.ate("folk")
			g.swallow(at, (2.0 if f.car else 1.0) * more, f.c)

# ---------- Шипы ----------
func thorns(dt: float) -> void:
	thorn_cd -= dt
	if thorn_cd > 0 or g.segs.size() < 3:
		return
	thorn_cd = 0.12
	var n: int = g.up("thorn")
	var wild := evolved("thorn")
	var r: float = thorn_r()
	var d: float = g.power() * (0.22 + 0.1 * n) * (2.0 if wild else 1.0)
	var pts: Array = []
	var box := Rect2(g.segs[1], Vector2.ZERO)
	for i in range(1, g.segs.size() - 1, 1 if n >= 3 or wild else 2):
		var q: Vector2 = g.segs[i]
		pts.append(q)
		box = box.expand(q)
		if g.map.sand or q.y < g.line_at(q.x) + r:
			g.city.bite(q, r, d * 0.8, 0.7, 0.3)
	box = box.grow(r + 40.0)
	var touch := func(p: Vector2, pad: float) -> bool:
		if not box.has_point(p):
			return false
		var far := (r + pad) * (r + pad)
		for q in pts:
			if q.distance_squared_to(p) < far:
				return true
		return false
	if wild:
		grind(pts, 170.0 * sqrt(g.size()))
	sweep(touch, d)
	gather(touch)

func thorn_r() -> float:
	return (15.0 + 2.0 * g.up("thorn")) * g.size() * (1.35 if evolved("thorn") else 1.0) * area()

## Мясорубка тянет врагов к ближайшему боку.
func grind(pts: Array, r: float) -> void:
	for list in [g.wrath.hunters, g.foes, g.deep.beasts]:
		for f in list:
			if f.has("champ") or f.get("k", "") == "bunker":
				continue
			var best = null
			var bd := r
			for q in pts:
				var far: float = q.distance_to(f.p)
				if far < bd:
					bd = far
					best = q
			if best == null:
				continue
			if list == g.foes and f.k != "drone":
				f.p.x = move_toward(f.p.x, best.x, 24.0)
			else:
				f.p = f.p.move_toward(best, 16.0)

# ---------- Язык ----------
func tongue_far() -> float:
	return (230.0 + 35.0 * g.up("tongue")) * sqrt(g.size()) * (1.0 + 0.1 * g.up("lode")) * area()

func tongue(dt: float) -> void:
	tongue_cd -= dt
	var n: int = g.up("tongue")
	if tongue_cd <= 0:
		var prey := find(5 if evolved("tongue") else 2 if n >= 4 else 1)
		tongue_cd = 0.25
		if not prey.is_empty():
			tongue_cd = (3.0 - 0.35 * n) * quick()
			for q in prey:
				tongues.append({"k": q.k, "o": q.o, "t": 0.0, "tip": g.pos, "held": false, "c": Color.WHITE, "car": false, "n": 0})
			g.snd.play("dash", 0.0, 1.5)
	for i in range(tongues.size() - 1, -1, -1):
		if lick(tongues[i], dt):
			tongues.remove_at(i)

## Добыча по важности: кто нападает под землёй, дроны, жители лакун, машины и толпа, самородки, прохожие.
func find(n: int) -> Array:
	var far := tongue_far()
	var all: Array = []
	var busy: Array = tongues.map(func(q): return q.o)
	var add := func(k: String, o: Dictionary, p: Vector2, turn: int) -> void:
		var d: float = p.distance_to(g.pos)
		if d < far and d > g.bite_r() * 0.8 and not busy.any(func(q): return is_same(q, o)):
			all.append({"k": k, "o": o, "v": d + turn * 10000.0})
	for h in g.wrath.hunters:
		add.call("hunter", h, h.p, 0)
	for b in g.deep.beasts:
		add.call("beast", b, b.p, 0 if awake(b) else 2)
	for f in g.foes:
		if f.k != "bunker":
			add.call("foe", f, f.p, 1 if f.k == "drone" else 3)
	if g.up("tongue") >= 3:
		for q in g.deep.gems:
			if not q.k in ["cocoon", "node", "relic"]:
				add.call("gem", q, q.p, 4)
	if all.is_empty():
		for f in g.folk:
			add.call("folk", f, Vector2(f.x, g.stand_at(f.x) - 8), 5)
	all.sort_custom(func(a, b): return a.v < b.v)
	return all.slice(0, n)

func awake(b: Dictionary) -> bool:
	return not b.mode in ["sleep", "home"]

## Где сейчас добыча; null — уже исчезла.
func spot(q: Dictionary):
	match q.k:
		"folk": return Vector2(q.o.x, g.stand_at(q.o.x) - 8) if g.folk.any(func(f): return is_same(f, q.o)) else null
		"gem": return q.o.p if g.deep.gems.any(func(f): return is_same(f, q.o)) else null
	return q.o.p if q.o.hp > 0 else null

const OUT := 0.13
const BACK := 0.26

## Один язык: вылетел, схватил, притащил. Возвращает, закончил ли.
func lick(q: Dictionary, dt: float) -> bool:
	q.t += dt
	if not q.held:
		var at = spot(q)
		if at == null:
			return true
		q.tip = g.pos.lerp(at, minf(1.0, q.t / OUT))
		if q.t < OUT:
			return false
		q.held = true
		q.from = at
		if q.k == "folk":   # человек уже на языке: на улице его нет
			for i in g.folk.size():
				if is_same(g.folk[i], q.o):
					g.folk.remove_at(i)
					break
		elif q.o.has("champ"):   # вожака не утащить, только укусить
			if q.k == "foe":
				g.hurt(q.o, bite())
			else:
				g.wrath.harm(q.o, bite())
			return true
		elif q.k == "beast" and q.o.k == "guard":   # сторож тяжёлый: ранит и оглушает
			g.deep.harm(q.o, bite())
			q.o.mode = "rest"
			q.o.mt = 1.0
			g.say(q.o.p + Vector2(0, -50), "оглушён", GOLD)
			return true
		elif q.k == "foe":
			q.o.drag = true
		return false
	var k := clampf((q.t - OUT) / BACK, 0.0, 1.0)
	q.tip = q.from.lerp(g.pos, k)
	if q.k != "folk":
		if spot(q) == null:
			return true
		q.o.p = q.tip
	if k < 1.0:
		return false
	match q.k:
		"folk":
			g.tally.folk += 1
			g.swallow(g.pos, 2.0 if q.o.car else 1.0, q.o.c)
		"foe":
			q.o.erase("drag")
			g.hurt(q.o, bite())
		"hunter": g.wrath.harm(q.o, bite())
		"beast": g.deep.harm(q.o, bite())
	return true

func bite() -> float:
	return g.power() * (1.6 + 0.5 * g.up("tongue"))

# ---------- Шлейф ----------
func slime_r() -> float:
	return (16.0 + 2.0 * g.up("slime")) * sqrt(g.size()) * (1.4 if evolved("slime") else 1.0) * area()

func trail(dt: float) -> void:
	var n: int = g.up("slime")
	var river := evolved("slime")
	var r := slime_r()
	if n > 0 and not g.segs.is_empty():
		var at: Vector2 = g.segs[-1]
		if at.y > g.line_at(at.x) - 6 and at.distance_to(last_drop) > r * 1.1:
			last_drop = at
			var l: float = (3.0 + 0.6 * n) * longer()
			slime.append({"p": at, "l": l, "full": l, "fire": false})
			if slime.size() > (160 if river else 80):
				slime.pop_front()
	var still: bool = river and not g.air
	for i in range(slime.size() - 1, -1, -1):
		var q: Dictionary = slime[i]
		if q.fire or not still:
			q.l -= dt
			if q.l <= 0:
				slime.remove_at(i)
	# огонь бежит по слизи от лужи к луже
	spread_cd -= dt
	if spread_cd <= 0:
		spread_cd = 0.05
		var lit: Array = []
		for i in slime.size():
			if slime[i].fire:
				lit.append(i)
		for i in lit:
			for j in [i - 1, i + 1]:
				if j >= 0 and j < slime.size() and slime[j].p.distance_to(slime[i].p) < r * 3.0:
					ignite(slime[j])
	slime_cd -= dt
	if slime_cd > 0 or slime.is_empty():
		return
	slime_cd = 0.25
	var d: float = g.power() * (0.3 + 0.12 * n)
	for fire in [false, true]:
		var mine: Array = slime.filter(func(q): return q.fire == fire).map(func(q): return q.p)
		if not mine.is_empty():
			var touch := near_any(mine, r)
			sweep(touch, d * (2.5 if fire else 1.0))
			gather(touch)

func ignite(q: Dictionary) -> void:
	if not q.fire:
		q.fire = true
		q.l = minf(q.l, 2.2 * longer())

## Проверка «рядом ли точка с любой из многих»: точки разложены по клеткам, иначе длинный шлейф тормозит.
func near_any(pts: Array, r: float) -> Callable:
	var cell := r + 40.0
	var at := {}
	for p in pts:
		var c := Vector2i(floori(p.x / cell), floori(p.y / cell))
		if not at.has(c):
			at[c] = []
		at[c].append(p)
	return func(p: Vector2, pad: float) -> bool:
		var c := Vector2i(floori(p.x / cell), floori(p.y / cell))
		var far := (r + pad) * (r + pad)
		for y in [0, -1, 1]:
			for x in [0, -1, 1]:
				for q in at.get(c + Vector2i(x, y), []):
					if q.distance_squared_to(p) < far:
						return true
		return false

# ---------- Огнемёт ----------
func flame_far() -> float:
	return (150.0 + 22.0 * g.up("flame")) * sqrt(g.size()) * area()

## Откуда и куда бьёт огонь: пасть, а у дракона ещё и хвост.
func jets() -> Array:
	var out := [[g.pos + Vector2.from_angle(g.ang) * 20.0 * g.size(), g.ang]]
	if evolved("flame") and g.segs.size() > 2:
		out.append([g.segs[-1], (g.segs[-1] - g.segs[-3]).angle()])
	return out

## Огонь под самой землёй вырывается наверх столбом.
func breaks(o: Vector2) -> bool:
	return o.y > g.line_at(o.x) and o.y - g.line_at(o.x) < flame_far() * 0.9

func flame(dt: float) -> void:
	var n: int = g.up("flame")
	var dragon := evolved("flame")
	if flame_on > 0:
		flame_on -= dt
		if flame_on <= 0 and not dragon:
			flame_cd = (2.6 - 0.3 * n) * quick()
	else:
		flame_cd -= dt
		if flame_cd <= 0 or dragon:
			flame_on = (1.2 + 0.2 * n) * longer()
			g.snd.play("steam", 0.0, 0.8)
	if flame_on <= 0:
		return
	flame_hit -= dt
	if flame_hit > 0:
		return
	flame_hit = 0.14
	var far := flame_far()
	var wide: float = 34.0 * sqrt(g.size())
	var d: float = g.power() * (0.35 + 0.12 * n)
	var all := jets()
	var touch := func(p: Vector2, pad: float) -> bool:
		for j in all:
			var v: Vector2 = p - j[0]
			var l := v.length()
			if l < far + pad and (l < pad + 12.0 or absf(wrapf(v.angle() - j[1], -PI, PI)) < 0.34 + pad / maxf(l, 1.0)):
				return true
			if breaks(j[0]) and absf(v.x) < wide + pad and v.y < 0 and p.y > g.line_at(j[0].x) - far * 0.6:
				return true
		return false
	g.roast = 2.0 if dragon else 1.0
	sweep(touch, d)
	gather(touch)
	for j in all:
		var dir := Vector2.from_angle(j[1])
		for k in [0.35, 0.75]:
			var at: Vector2 = j[0] + dir * far * k
			if at.y < g.line_at(at.x) + 30:
				g.city.bite(at, far * 0.2, d * 1.2, 0.8, 0.12)
		if breaks(j[0]):
			g.city.bite(Vector2(j[0].x, g.line_at(j[0].x) - 14), wide, d, 0.8, 0.12)
	g.roast = 1.0
	more.scorch(touch)
	for q in slime:
		if not q.fire and touch.call(q.p, 10.0):
			ignite(q)

# ---------- Турели ----------
## Стволы на спине: откуда стреляет каждый.
func muzzles() -> Array:
	var out: Array = []
	var n: int = g.up("turret") + 1 + g.extra()
	for i in range(1, g.segs.size() - 1, 2):
		if out.size() >= n:
			break
		var back: Vector2 = (g.segs[i - 1] - g.segs[i]).normalized().orthogonal()
		if back.y > 0:
			back = -back
		out.append(g.segs[i] + back * 13.0 * g.size())
	return out

const BULLET := 720.0

func gun_far() -> float:
	return 430.0 * sqrt(g.size())

func turrets(dt: float) -> void:
	var battery := evolved("turret")
	var all := muzzles()
	# стволы плавно ведут цель, без неё смотрят вдоль тела
	aim_t -= dt
	for i in all.size():
		var want: float = (aim_at - all[i]).angle() if aim_t > 0 else g.ang
		gun_a[i] = lerp_angle(gun_a.get(i, want), want, minf(1.0, 12.0 * dt))
	gun_cd -= dt
	hot -= dt
	if hot > 0 or gun_cd > 0 or all.is_empty():
		return
	gun_i = (gun_i + 1) % all.size()
	var from: Vector2 = all[gun_i]
	var prey: Dictionary = target(from, gun_far())
	if prey.is_empty():
		gun_cd = 0.1
		heat = maxf(0.0, heat - 0.05)
		return
	var to: Vector2 = prey.p
	aim_at = to
	aim_t = 0.6
	var n: int = g.up("turret")
	gun_cd = 0.9 / (n + 1 + g.extra()) / (1.0 + 3.0 * heat) * quick()
	if battery:
		heat += gun_cd / 3.0
		if heat >= 1.0:
			heat = 0.0
			hot = 1.5
			g.say(from + Vector2(0, -20), "перегрев", FIRE)
			g.snd.play("steam")
	var dir: Vector2 = (to - from).normalized()
	gun_a[gun_i] = dir.angle()
	g.shots.append({"p": from + dir * 12, "v": dir * BULLET, "l": gun_far() / BULLET + 0.15, "d": g.power() * (0.4 + 0.08 * (n - 1)), "mine": true, "arm": true, "to": prey.o})
	flashes.append({"i": gun_i, "l": 0.07})
	g.snd.play("gun", from.distance_to(g.pos))

## Кого бить: сначала тех, кто уже нападает, потом машины, дронов и толпу, потом спящих в лакунах. Прохожих не трогает.
## Возвращает {o — кто, p — где}; пусто — некого.
func target(from: Vector2, far: float) -> Dictionary:
	var first: Array = g.wrath.hunters + g.deep.beasts.filter(awake)
	if g.boss.on:
		first = first + [{"boss": true}]
	for list in [first, g.foes, g.deep.beasts.filter(func(b): return not awake(b))]:
		var best := {}
		var bd := far
		for o in list:
			var p := where(o)
			var d: float = p.distance_to(from)
			if d < bd:
				bd = d
				best = {"o": o, "p": p}
		if not best.is_empty():
			return best
	return {}

func where(o: Dictionary) -> Vector2:
	return g.boss.weak() if o.has("boss") else o.p + Vector2(0, -8 if o.get("k", "") in ["tank", "mob", "bunker"] else 0)

## Пуля доворачивает на цель: охотник быстрый, по прямой в него не попасть.
func steer(b: Dictionary) -> void:
	var gone: bool = not g.boss.on if b.to.has("boss") else b.to.hp <= 0
	if not gone:
		var want: float = (where(b.to) - b.p).angle()
		var a: float = b.v.angle()
		b.v = Vector2.from_angle(a + clampf(wrapf(want - a, -PI, PI), -0.14, 0.14)) * BULLET

## Попала ли пуля: первый, кого коснулась, получает урон.
func struck(p: Vector2, d: float) -> bool:
	for h in g.wrath.hunters:
		var b: float = g.wrath.big(h)
		if h.p.distance_to(p) < 20.0 * b or h.segs.any(func(q): return q.distance_to(p) < 14.0 * b):
			g.wrath.harm(h, d)
			return true
	for b in g.deep.beasts:
		if b.p.distance_to(p) < Tune.BEASTS[b.k].r * g.deep.scale() + 8.0:
			g.deep.harm(b, d)
			return true
	for f in g.foes:
		if f.hp > 0 and f.p.distance_to(p + Vector2(0, 8)) < 22.0 * g.wrath.big(f):
			g.hurt(f, d)
			return true
	if g.boss.on:
		for i in range(g.boss.segs.size() - 1, -1, -1):
			if g.boss.segs[i].distance_to(p) < 24.0 * g.boss.z:
				g.boss.bite(g.boss.segs[i], 2.0, d)
				return true
	return false

# ---------- отрисовка ----------
## Слизь лежит под червём.
func draw_under(x0: float, x1: float) -> void:
	more.draw_under(x0, x1)
	if slime.is_empty():
		return
	var r := slime_r()
	for i in slime.size():
		var q: Dictionary = slime[i]
		if q.p.x < x0 - r or q.p.x > x1 + r:
			continue
		var k := clampf(q.l / 0.8, 0.0, 1.0)
		var wob: float = 1.0 + 0.1 * sin(g.now * 5 + i)
		if q.fire:
			g.draw_circle(q.p, r * 1.25 * wob, Color(1.0, 0.45, 0.2, 0.3 * k))
			g.draw_circle(q.p + Vector2(0, -4 * wob), r * 0.8 * wob, Color(1.0, 0.65, 0.25, 0.75 * k))
			g.draw_circle(q.p + Vector2(0, -2), r * 0.4, Color(1.0, 0.92, 0.65, 0.9 * k))
		else:
			g.draw_circle(q.p, r * wob, Color(0.45, 0.85, 0.35, 0.34 * k))
			g.draw_circle(q.p + Vector2(r * 0.3 * sin(i * 2.1), r * 0.25 * cos(i * 1.7)), r * 0.35, Color(0.8, 1.0, 0.6, 0.55 * k))

func draw() -> void:
	if g.classic or not g.running:
		return
	if g.up("turret") > 0:
		draw_guns()
	if g.up("thorn") > 0:
		draw_thorns()
	if flame_on > 0:
		for j in jets():
			draw_jet(j[0], j[1])
	draw_tongues()
	more.draw()

func draw_thorns() -> void:
	var n: int = g.up("thorn")
	var wild := evolved("thorn")
	var s: float = g.size()
	var r := thorn_r()
	for i in range(1, g.segs.size() - 1, 1 if n >= 3 or wild else 2):
		var q: Vector2 = g.segs[i]
		var dir: Vector2 = (g.segs[i - 1] - q).normalized()
		if wild:   # крутящийся диск
			for k in 6:
				var a: float = g.now * 14.0 + TAU * k / 6.0
				tooth(q + Vector2.from_angle(a) * r * 0.62, Vector2.from_angle(a + 0.6), 11.0 * s, 4.5 * s)
			continue
		for side in [-1, 1]:
			var out: Vector2 = dir.orthogonal() * side
			tooth(q + out * 11.0 * s, (out - dir * 0.35).normalized(), (7.0 + 1.6 * n) * s, 4.0 * s)

func tooth(at: Vector2, dir: Vector2, l: float, w: float) -> void:
	var o := dir.orthogonal()
	g.draw_colored_polygon(PackedVector2Array([at + o * (w + 1.5), at - o * (w + 1.5), at + dir * (l + 3.0)]), INK)
	g.draw_colored_polygon(PackedVector2Array([at + o * w, at - o * w, at + dir * l]), STEEL)

func draw_jet(o: Vector2, a: float) -> void:
	var far := flame_far()
	var dir := Vector2.from_angle(a)
	var side := dir.orthogonal()
	for i in 16:
		var k: float = fmod(g.now * 2.6 + i / 16.0, 1.0)
		var p: Vector2 = o + dir * far * k + side * far * 0.26 * k * sin(i * 2.3 + g.now * 9)
		var c := Color(1.0, 0.92, 0.6).lerp(Color(1.0, 0.35, 0.15), k)
		g.draw_circle(p, far * (0.045 + 0.13 * k), Color(c, 0.75 * (1.0 - k * 0.8)))
	if breaks(o):
		var line: float = g.line_at(o.x)
		var tall := far * 0.6
		for i in 9:
			var k: float = fmod(g.now * 2.2 + i / 9.0, 1.0)
			g.draw_circle(Vector2(o.x + sin(i * 2.1 + g.now * 8) * 20.0 * k, line - tall * k), far * (0.05 + 0.08 * (1.0 - k)), Color(1.0, 0.8 - 0.4 * k, 0.3, 0.75 * (1.0 - k)))

func draw_guns() -> void:
	var s: float = g.size()
	var all := muzzles()
	for i in all.size():
		var at: Vector2 = all[i]
		var dir := Vector2.from_angle(gun_a.get(i, g.ang))
		var tip: Vector2 = at + dir * 15.0 * s
		g.draw_line(at, tip, INK, 8.0 * s)
		g.draw_line(at, tip, FIRE.lerp(Color("#a7aecf"), 0.0 if hot > 0 else 1.0 - heat * 0.8), 5.0 * s)
		g.draw_circle(at, 7.0 * s, INK)
		g.draw_circle(at, 5.2 * s, Color("#a7aecf"))
		g.draw_circle(at, 2.0 * s, INK)
		if flashes.any(func(f): return f.i == i):
			g.draw_circle(tip + dir * 5.0 * s, 6.0 * s, Color(1.0, 0.9, 0.55, 0.9))

func draw_tongues() -> void:
	var s: float = sqrt(g.size())
	for q in tongues:
		var mid: Vector2 = (g.pos + q.tip) / 2 + (q.tip - g.pos).orthogonal() * 0.06 * sin(q.t * 30)
		for w in [[9.0, INK], [6.0, Color("#ed8fb4")]]:
			g.draw_polyline(PackedVector2Array([g.pos, g.pos.lerp(mid, 0.5), mid, mid.lerp(q.tip, 0.5), q.tip]), w[1], w[0] * s)
			g.draw_circle(q.tip, (w[0] + 2.0) * s, w[1])
		if q.held and q.k == "folk":
			g.part("car_%d" % q.o.n if q.o.car else "folk_%d" % q.o.n, q.tip, 34.0 if q.o.car else 22.0, g.now * 12)
