extends RefCounted
## Злость города. Растёт от разрушений и от времени и не падает: сначала прячутся, потом идут толпой,
## потом армия, потом выпускают червяков-охотников, которые достают и под землёй.

const Tune := preload("res://scripts/hungry/tune.gd")
const INK := Color("#191b32")
const RED := Color("#ed629f")

var g
var anger := 0.0
var base := 0.0          # с чем червь пришёл из прошлого города
var soft := 0.0          # часть злости, от которой дома не крепче
var chase := false       # приполз злодеем: город ждёт с порога
var star := 0
var wave_cd := 6.0
var wave := 0
var pack_cd := 0.0       # до следующей стаи
var champ_cd := 0.0      # до следующего вожака
var champ_was := ""
var met := false         # своего врага города уже представили
var high := 0.0          # сколько секунд червь висит высоко в небе
var sky_cd := 0.0
var hunters: Array = []  # {p, v, a, hp, max, segs, cd, rest, t, hit, air}

func _init(game) -> void:
	g = game

## from — с чем встречает город, was — злость прошлого города.
func reset(from := 0.0, was := 0.0) -> void:
	chase = was >= Tune.CHASE.from
	base = from + was * Tune.ANGER_KEEP
	soft = was * (Tune.ANGER_KEEP - Tune.ANGER_KEEP_WALL)
	anger = base
	star = int(base)
	wave_cd = Tune.CHASE.wave if chase else 7.0
	pack_cd = Tune.CHASE.pack if chase else Tune.PACK.first
	champ_cd = Tune.CHASE.champ if chase else Tune.CHAMP.first
	champ_was = ""
	high = 0.0
	met = false
	hunters = []

## Во сколько раз больнее и живучее люди при нынешней злости.
func hard() -> float:
	return 1.0 + anger * Tune.ANGER_DAMAGE + anger * anger * Tune.ANGER_RAGE

## Во сколько раз крепче дома.
func wall() -> float:
	var a := anger - soft - local()
	return 1.0 + minf(a, 5.0 + a * 0.35) * Tune.ANGER_WALL * g.map.get("wall", 1.0)

func tough() -> float:
	return (1.0 + anger * Tune.ANGER_HP) * g.hard_k("foe")

## Прибавка за долгую осаду.
func late() -> float:
	var q: Array = g.map.get("late", [Tune.ANGER_LATE, Tune.ANGER_LATE_TIME])
	return maxf(0.0, g.town_time - q[0]) / q[1]

## Прибавка за осаду, которая живёт только в этом городе: дома от неё не крепче, и дальше она не ползёт.
func local() -> float:
	return late() if g.map.get("late_stays", false) else 0.0

func leave() -> void:
	anger -= local()

## Насколько подросли стаи и вожаки: 0 — как в начале, 1 — в полную силу.
func grown() -> float:
	return 1.0 if chase else clampf((g.town_time * g.hard_k("anger") / g.num("drag_out", 1.0) - Tune.GROWN.at) / Tune.GROWN.time, 0.0, 1.0)

func step(dt: float) -> void:
	if g.map.has("calm"):
		return
	if g.lands.on("arena"):   # на арене только босс и те, кого он позвал
		for i in range(hunters.size() - 1, -1, -1):
			crawl(hunters[i], dt)
		anger = 2.0 + g.lands.round
		return
	anger = base + g.city.share() * g.num("anger_city", Tune.ANGER_CITY) + g.town_time * g.hard_k("anger") / g.num("anger_time", Tune.ANGER_TIME) + late()
	if int(anger) > star:
		star = int(anger)
		if star < Tune.ANGER_SAY.size():
			g.hud.flash(Tune.ANGER_SAY[star], RED)
			wave_cd = minf(wave_cd, 1.0)
		g.snd.play("alarm")
	if not g.boss.on:
		pack_cd -= dt
	if pack_cd <= 0:
		pack_cd = Tune.PACK.every
		pack()
	var big := champ()
	if not big.is_empty():
		if g.clock > big.leave:
			hunters.erase(big)
			g.foes.erase(big)
			g.hud.flash(Tune.CHAMPS[big.champ].n + ": ушёл")
			g.rec.note("champ", {"k": "gone", "who": big.champ})
	elif not g.boss.on or not g.map.has("capital"):   # при Матке вожаки тоже ходят, Царь-червь дерётся один
		champ_cd -= dt
		if champ_cd <= 0:
			champ_cd = Tune.CHAMP.every
			call_champ()
			if last_stand():
				call_champ()
	watch_sky(dt)
	wave_cd -= dt
	if wave_cd <= 0:
		wave_cd = maxf(4.5, 10.0 - anger * 0.5) * ((1.6 if g.classic else 2.6) if g.boss.on else 1.0) * g.hard_k("wave")
		wave += 1
		send()
	for i in range(hunters.size() - 1, -1, -1):
		crawl(hunters[i], dt)

## Высоко в небе с земли не достать, поэтому за засидевшимся там червём поднимаются дроны.
func watch_sky(dt: float) -> void:
	if not g.air or g.line_at(g.pos.x) - g.pos.y < Tune.SKY.from:
		high = maxf(0.0, high - dt * 2.0)
		return
	var was := high
	high = minf(high + dt, Tune.SKY.wait + 1.5)
	if high < Tune.SKY.wait:
		return
	if was < Tune.SKY.wait:
		sky_cd = 0.0
		g.hud.flash("Высоко! За тобой поднялись дроны", RED)
		g.rec.note("sky", {"up": roundi(g.line_at(g.pos.x) - g.pos.y)})
	sky_cd -= dt
	if sky_cd > 0:
		return
	sky_cd = Tune.SKY.every
	var far: float = 640.0 / g.cam.zoom.x + 80.0
	var ahead: float = g.vel.angle()
	var have: int = g.foes.filter(func(f): return f.has("sky")).size()
	for i in mini(1 + int(anger * Tune.SKY.n), Tune.SKY.most - have):
		var p: Vector2 = g.pos + Vector2.from_angle(ahead + randf_range(-0.7, 0.7)) * far
		g.add_foe("drone", clampf(p.x, 40, g.right() - 40), minf(p.y, g.line_at(p.x) - 200))
		g.foes[-1].sky = Vector2.from_angle(randf() * TAU) * randf_range(200, 320)
		g.foes[-1].cd = randf_range(0.8, 1.6)

func count(k: String) -> int:
	return g.foes.filter(func(f): return f.k == k).size()

func send() -> void:
	# карта большая: отставшие не держат место новых
	g.foes = g.foes.filter(func(f): return f.k == "bunker" or f.has("champ") or absf(f.p.x - g.pos.x) < 3200)
	var side := 1.0 if randf() < 0.5 else -1.0
	var k: float = g.num("crowd", 1.0) * (g.Kit.RUSH.crowd if last_stand() else 1.0)
	if anger >= 1:
		var n := mini(int((5 + int(anger * 2.5)) * k), int(60 * k) - count("mob"))
		var both := anger >= 3 and wave % 3 == 0    # орава: сразу с двух сторон
		for i in n * (2 if both else 1):
			g.add_foe("mob", edge(side if not both or i % 2 == 0 else -side, i * 13.0), 0.0)
	if anger >= 2:
		for i in mini(int((1 + int(anger * 0.3)) * k), int((3 + int(anger * 0.7)) * k) - count("tank")):
			g.add_foe("tank", edge(-side, i * 80.0), 0.0)
		if wave % 2 == 0:
			for i in mini(int((1 + int(anger * 0.35)) * k), int((2 + int(anger * 0.7)) * k) - count("drone")):
				var x := edge(side, i * 60.0)
				g.add_foe("drone", x, g.line_at(x) - randf_range(180, 360))
	if not g.classic and anger >= 1.6 and wave % 2 == 1:
		own_foe(side)
	if anger >= 4 and wave % 2 == 1:
		for i in mini(int((1 + int((anger - 4) * 0.35)) * k), (Tune.DUEL.pack if g.boss.on else int((2 + int((anger - 4) * 0.6)) * k)) - hunters.size()):
			hatch(edge(side if i % 2 == 0 else -side, i * 70.0))

## Последние минуты перед боссом.
func last_stand() -> bool:
	return not g.classic and not g.boss.on and g.town_time > g.boss_at() - g.Kit.RUSH.last

## Свой враг города.
func own_foe(side: float) -> void:
	var k: String = g.Kit.TOWNS[g.town].get("foe", "") if g.Kit.known(g.town) else ""
	if k == "":
		return
	var u: Dictionary = g.Kit.SORTS[k]
	var have: int = g.foes.filter(func(f): return f.has("sort")).size()
	for i in mini((1 + int(anger * 0.35)) * int(u.get("n2", 1)), (2 + int(anger * 0.6)) * int(u.get("n2", 1)) - have):
		var x := edge(-side, i * 90.0)
		if u.base == "hunter":
			if hunters.filter(func(h): return h.has("sort")).size() > 1 + int(anger * 0.3):
				break
			hatch(x)
			var h: Dictionary = hunters[-1]
			h.sort = k
			h.hp *= u.hp
			h.max = h.hp
			h.bite = u.bite
			continue
		g.add_foe(u.base, x, g.line_at(x) - randf_range(200, 340) if u.base == "drone" else 0.0)
		var f: Dictionary = g.foes[-1]
		f.sort = k
		f.hp *= u.hp
		f.max = f.hp
		if u.has("cap"):
			f.cap = u.cap
	if not met:
		met = true
		g.hud.flash(u.say, RED)

## Матка гонит мелочь прочь и дерётся сама; вожаки возвращаются не сразу.
func clear_for_boss() -> void:
	for h in hunters:
		g.burst(h.p, 8, RED, 200)
		h.hp = 0.0   # чтобы Язык и пули не тянулись за ушедшими
	hunters = []
	champ_cd = maxf(champ_cd, Tune.DUEL.rest)
	wave_cd = maxf(wave_cd, 6.0)

## Вожак, который сейчас в городе; пусто — никого.
func champ() -> Dictionary:
	for list in [hunters, g.foes]:
		for q in list:
			if q.has("champ"):
				return q
	return {}

func call_champ(who := "") -> void:
	if who == "":
		who = Tune.CHAMPS.keys().filter(func(k): return k != champ_was).pick_random()
	champ_was = who
	var u: Dictionary = Tune.CHAMPS[who]
	var x := edge(1.0 if randf() < 0.5 else -1.0, 0.0)
	var q: Dictionary
	if who == "alpha":
		hatch(x)
		q = hunters[-1]
	else:
		g.add_foe(who, x, g.line_at(x) - 260 if who == "drone" else 0.0)
		q = g.foes[-1]
	q.champ = who
	q.hp *= u.hp * (1.0 if g.classic else g.Kit.CHAMP.hp)
	q.max = q.hp
	q.cap = lerpf(Tune.CHAMP.cap, Tune.GROWN.cap, grown())
	q.bite = lerpf(1.0, Tune.GROWN.bite, grown()) * (1.0 if g.classic else g.Kit.CHAMP.bite)
	q.leave = g.clock + (Tune.CHAMP.stay if g.classic else g.Kit.CHAMP.stay)
	if not g.classic:
		q.melt = lerpf(g.Kit.CHAMP.melt[0], g.Kit.CHAMP.melt[1], grown())
		q.pool = 0.0
		q.seen = g.clock
	g.hud.flash(u.say, RED)
	g.snd.play("alarm")
	g.rec.note("champ", {"k": "come", "who": who})

## Вожак съеден: редкий выбор вне уровня.
func champ_done(q: Dictionary) -> void:
	g.arms.count("champ")
	g.arms.count(q.champ)
	g.prize += 1
	g.picks += 1
	g.mend(g.hp_max() * Tune.CHAMP.heal)
	g.slow = 0.35
	g.shake = 16.0
	g.rings.append({"p": q.p, "l": 1.4, "r": 320.0})
	g.hud.flash(Tune.CHAMPS[q.champ].n + ": съеден!", Color("#ffd58a"))
	g.snd.play("bigboom")
	g.rec.note("champ", {"k": "eaten", "who": q.champ})

## Вожака и подросшую стаю не снести одним ударом, как бы ни вырос червь.
func soak(q: Dictionary, d: float) -> float:
	if q.has("melt"):   # запас урона пополняется со временем: сто ударов разом не сильнее одного
		q.pool = minf(q.max * q.melt * 0.35, q.pool + q.max * q.melt * (g.clock - q.seen))
		q.seen = g.clock
		var n: float = minf(d, q.pool)
		q.pool -= n
		return n
	return minf(d, q.max * q.cap) if q.has("cap") else d

## Во сколько раз враг крупнее обычного.
static func big(q: Dictionary) -> float:
	return Tune.CHAMPS[q.champ].big if q.has("champ") else 1.5 if q.has("fly") else 1.0

## Стая: приходит сразу вся, с одной стороны. Съел всех — награда.
func pack() -> void:
	var side := 1.0 if randf() < 0.5 else -1.0
	var up := grown()
	for i in mini(Tune.PACK.n + int(maxf(0.0, anger - 4.0) * 0.4), Tune.PACK.most) + roundi(Tune.GROWN.n * up):
		hatch(edge(side, i * 60.0), true)
		if up > 0:
			hunters[-1].cap = lerpf(1.0, Tune.GROWN.pack, up)
			hunters[-1].bite = lerpf(1.0, Tune.GROWN.bite, up)
	g.hud.flash("Стая охотников! Съешь всю", RED)
	g.snd.play("alarm")
	g.rec.note("pack", {"k": "come", "n": hunters.size()})

func pack_done() -> void:
	g.learn(g.need() * g.num("pack", Tune.PACK.xp))
	g.mend(Tune.PACK.heal)
	g.hud.flash("Стая съедена! +%d здоровья" % Tune.PACK.heal, Color("#ffd58a"))
	g.snd.play("unlock")
	g.rec.note("pack", {"k": "eaten"})

## Точка за краем экрана с нужной стороны; у стены мира — с другой.
func edge(side: float, more: float) -> float:
	var far: float = 640.0 / g.cam.zoom.x + 120.0 + more
	var x: float = g.pos.x + side * far
	if x < 40 or x > g.right() - 40:
		x = g.pos.x - side * far
	return clampf(x, 40, g.right() - 40)

# ---------- охотники ----------
func hatch(x: float, pack := false) -> void:
	var p := Vector2(x, g.line_at(x) + randf_range(120, 380))
	var hp: float = Tune.HUNTER.hp * tough()
	var segs: Array = []
	for i in 6:
		segs.append(p)
	hunters.append({"p": p, "v": Vector2.ZERO, "a": (g.pos - p).angle(), "hp": hp, "max": hp, "segs": segs, "cd": 0.0, "rest": 0.0, "t": 0.0, "hit": 0.0, "dash": randf_range(1, 4), "pack": pack})

func crawl(h: Dictionary, dt: float) -> void:
	h.cd -= dt
	h.hit -= dt
	h.rest -= dt
	h.dash -= dt
	if h.dash < -0.7:
		h.dash = randf_range(2.5, 5.0)
	# метит в тело, а не в пасть
	var aim: Vector2 = g.pos
	var bd := 1e9
	for i in range(2, g.segs.size()):
		var d: float = g.segs[i].distance_to(h.p)
		if d < bd:
			bd = d
			aim = g.segs[i]
	var want: float = (aim - h.p).angle() + (PI if h.rest > 0 else 0.0)
	if h.p.y > g.line_at(h.p.x):
		var sp: float = (Tune.HUNTER.speed + anger * 7.0) * (1.7 if h.dash < 0 else 1.0) * (0.8 if h.has("sort") else 1.0) * g.hard_k("fast")
		h.a += clampf(wrapf(want - h.a, -PI, PI), -3.0 * dt, 3.0 * dt)
		h.v = h.v.lerp(Vector2.from_angle(h.a) * sp, minf(1.0, 8 * dt))
		g.carve(h.p + Vector2.from_angle(h.a) * 8, 3)
	else:
		h.v.y += 780 * dt
		h.a = h.v.angle()
	h.p += h.v * dt
	h.p.x = clampf(h.p.x, 20, g.right() - 20)
	h.p.y = minf(h.p.y, g.WH - 30)
	var lead: Vector2 = h.p
	var gap := 17.0 * big(h)
	for i in h.segs.size():
		var q: Vector2 = h.segs[i]
		if q.distance_to(lead) > gap:
			q = lead + (q - lead).normalized() * gap
		h.segs[i] = q
		lead = q
	if h.cd <= 0 and h.rest <= 0:
		var r: float = 13.0 * g.size() + 12 * big(h)
		for i in range(1, g.segs.size()):
			if g.segs[i].distance_to(h.p) < r:
				h.cd = 1.2
				h.rest = 0.9
				g.wound(Tune.HUNTER.bite * (Tune.CHAMP.bite if h.has("champ") else 1.0) * h.get("bite", 1.0), g.segs[i], "червяки-охотники", h.p)
				break

## Червь бьёт охотников в круге: по голове и по хвосту.
func bite(p: Vector2, r: float, dmg: float) -> void:
	for h in hunters.duplicate():
		if h.t > g.clock:
			continue
		var near: bool = h.p.distance_to(p) < r + 14 * big(h)
		for q in h.segs:
			near = near or q.distance_to(p) < r + 8 * big(h)
		if not near:
			continue
		h.t = g.clock + 0.12
		h.rest = maxf(h.rest, 0.35)
		harm(h, dmg)

func harm(h: Dictionary, dmg: float) -> void:
	if h.hp <= 0:
		return
	h.hp -= soak(h, dmg)
	h.hit = 0.1
	if h.hp <= 0:
		hunters.erase(h)
		g.killed += 1
		g.agony.ate(2)
		g.maws.ate("foe")
		g.ore.earn(h.p, Tune.HUNTER.food * g.num("kill", 0.0), true)
		g.swallow(h.p, Tune.HUNTER.food, RED, Tune.FOE_MEAL)
		g.say(h.p + Vector2(0, -24), "червяк съеден", Color("#a6ed91"))
		g.burst(h.p, 16, RED, 320)
		g.snd.play("boom")
		if h.has("champ"):
			champ_done(h)
		if h.pack and not hunters.any(func(q): return q.pack):
			pack_done()

func draw() -> void:
	var steel := Color(1.3, 1.25, 1.45)   # темнее под землёй их не видно
	for h in hunters:
		var tint: Color = Color(2.4, 2.4, 2.4) if h.hit > 0 else Color(0.8, 1.7, 0.7) if h.has("rot") else (Color(1.7, 1.35, 0.8) if h.pack else Color(1.9, 0.75, 0.8) if h.has("champ") else steel)   # стая золотистая
		var b := big(h)
		if h.has("sort"):
			g.part(g.Kit.SORTS[h.sort].art, h.p, g.Kit.SORTS[h.sort].w, h.a, false, Color(2.2, 2.2, 2.2) if h.hit > 0 else Color(1.25, 1.2, 1.35), Vector2(1, -1.0 if cos(h.a) < 0 else 1.0))
			continue
		for i in range(h.segs.size() - 1, -1, -1):
			var lead: Vector2 = h.p if i == 0 else h.segs[i - 1]
			var a: float = (lead - h.segs[i]).angle()
			g.part("hunter_tail" if i == h.segs.size() - 1 else "hunter_seg", h.segs[i], 34 * b, a, false, tint, Vector2(1, -1.0 if cos(a) < 0 else 1.0))
		g.part("hunter", h.p + Vector2.from_angle(h.a) * 8, 52 * b, h.a, false, tint, Vector2(1, -1.0 if cos(h.a) < 0 else 1.0))
		if h.hp < h.max:
			g.draw_rect(Rect2(h.p + Vector2(-17, -30) * b, Vector2(34, 5) * b), INK)
			g.draw_rect(Rect2(h.p + Vector2(-16, -29) * b, Vector2(32 * maxf(0.0, h.hp) / h.max, 3) * b), RED)
