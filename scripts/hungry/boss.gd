extends RefCounted
## Матка охотников: голова и тело в броне, уязвим хвост; теряя здоровье, становится короче. В прежней игре она же в каждом городе,
## а Царь-червь — в Столице. Боссы остальных городов наследуют этот файл и лежат в bosses/: у каждого свой бой.

const Tune := preload("res://scripts/hungry/tune.gd")
const GOLD := Color("#ffd58a")
const RED := Color("#ed629f")

var g
var kind := "queen"
var on := false
var dead := false
var p := Vector2.ZERO
var v := Vector2.ZERO
var a := 0.0
var hp := 0.0
var top := 1.0
var segs: Array = []
var mode := "hunt"
var again := false
var t := 0.0
var cd := 0.0            # до следующего укуса
var sore := 0.0          # до следующей раны
var hit := 0.0
var shield_say := 0.0
var wakes := 0           # сколько раз вылезал в этом городе
var slain := 0
var warned := 0         # о скольких уже предупредили
var parts := 0           # сколько частей здоровья уже съедено
var z := 1.0             # во сколько раз он крупнее: к концу захода червь вырастает, и босс должен быть под стать
var mad := false         # осталось меньше половины здоровья

func _init(game) -> void:
	g = game

func reset() -> void:
	on = false
	dead = false
	segs = []
	wakes = 0
	parts = 0
	warned = 0
	slain = 0

func royal() -> bool:
	return g.map.has("capital") if g.classic else kind == "king"

func title() -> String:
	return "Царь-червь" if royal() else "Матка охотников"

## Винительный падеж — для цели, подсказка — куда бить, примета — что видно за 15 секунд до выхода.
func whom() -> String:
	return "Матку охотников"

func advice() -> String:
	return "бей в хвост"

func omen() -> String:
	return "Земля дрожит: близко Матка! Подлечись"

func state() -> String:
	return "выдохся, грызи!" if mode == "tired" else advice()

## Куда целиться боту, пулям и стрелке у края экрана.
func weak() -> Vector2:
	return tail()

func hold() -> float:
	if g.classic or g.map.has("calm"):
		return 1.0
	var n: float = g.Kit.TOWNS[g.town].hold
	if g.lands.parade():   # чужой босс в гостях: своя живучесть, помноженная на ту, что у уровня
		for t in g.Kit.LINE:
			if g.Kit.TOWNS[t].boss == kind:
				n *= g.Kit.TOWNS[t].hold
	return n * g.lands.stout() * g.hard_k("boss")

## За каждую съеденную четверть босса червь подлечивается, а вокруг сыплется руда.
func reward() -> void:
	if g.classic or g.map.has("calm"):
		return
	var n := int((1.0 - hp / top) * g.Kit.DUEL.parts)
	if n <= parts or hp <= 0:
		return
	parts = n
	g.mend(g.hp_max() * g.Kit.DUEL.heal)
	for i in 6:
		g.ore.throw(p, g.need() * 0.02)
	g.say(g.pos + Vector2(0, -60), "+%d здоровья" % roundi(g.hp_max() * g.Kit.DUEL.heal), GOLD, true)
	g.snd.play("unlock")

func grand() -> float:
	return 1.0 if g.classic else clampf(g.size() * 0.8, 1.2, 2.1)

## Вспышка от удара: мигает, а не заливает белым.
func flare(tint: Color) -> Color:
	return tint.lerp(Color(2.2, 2.2, 2.2), 0.6) if hit > 0 and int(g.now * 18) % 2 == 0 else tint

## Общее начало боя для всех боссов.
func rise() -> void:
	on = true
	dead = false
	z = grand()
	top = Tune.BOSS.hp * g.num("boss_hp", 1.0) * (1.0 + Tune.BOSS_MORE * wakes)
	wakes += 1
	hp = top
	mad = false
	mode = "hunt"
	t = 3.0
	cd = 2.0
	sore = 0.0
	g.wrath.clear_for_boss()
	g.hud.flash("%s! %s" % [title(), advice()[0].to_upper() + advice().substr(1)], RED)
	g.shake = 18
	g.snd.play("bigboom")

## Снять здоровье: k — насколько уязвимо место, open — босс открыт, укус вдвое глубже.
func lose(d: float, k: float, open := false) -> void:
	sore = 0.1
	hit = 0.1
	hp -= minf(d * k * (1.6 if open else 1.0), top * Tune.BOSS.chunk * g.num("boss_chunk", 1.0) / hold() * (1.4 if open else 1.0) * minf(1.0, k * 2.0))
	if not mad and hp > 0 and hp < top * 0.5:
		mad = true
		g.hud.flash("%s в ярости!" % title(), RED)
		g.shake = 18
		g.snd.play("alarm")
	if hp <= 0:
		die()

func die() -> void:
	on = false
	dead = true
	slain += 1
	for q in segs + [p]:
		g.rings.append({"p": q, "l": 1.0, "r": 90.0})
		g.burst(q, 6, GOLD, 360)
	g.shake = 24
	g.snd.play("bigboom")

## Ранит червя, если его касается круг. Возвращает, задел ли.
func touch_worm(at: Vector2, r: float, d: float) -> bool:
	for i in range(-1, g.segs.size()):
		var q: Vector2 = g.pos if i < 0 else g.segs[i]
		if q.distance_to(at) < r + 11.0 * g.size():
			g.wound(d, q, title(), at)
			return true
	return false

func bar(at: Vector2, w: float, k: float, col := RED) -> void:
	g.draw_rect(Rect2(at - Vector2(w / 2 + 2, 2), Vector2(w + 4, 9)), Color("#191b32"))
	g.draw_rect(Rect2(at - Vector2(w / 2, 0), Vector2(w * clampf(k, 0, 1), 5)), col)

func wake(x: float) -> void:
	z = grand()
	on = true
	dead = false
	p = Vector2(x, g.line_at(x) + 620)
	v = Vector2(0, -200)
	a = -PI / 2
	top = Tune.BOSS.hp * g.num("boss_hp", 1.0) * (1.0 + Tune.BOSS_MORE * wakes) * (4.0 if royal() else 1.0)
	wakes += 1
	hp = top
	mad = false
	segs = []
	for i in 18:
		segs.append(p + Vector2(0, 30 * (i + 1)))
	mode = "hunt"
	again = false
	t = 3.5
	cd = 2.5
	g.wrath.clear_for_boss()
	g.hud.flash(title() + "! Бей в хвост!", RED)
	g.shake = 18
	g.snd.play("bigboom")

## Злость усиливает её удары только до предела: больно, но не насмерть с порога.
func hard() -> float:
	return (1.0 if g.classic or g.map.has("calm") else float(g.Kit.TOWNS[g.town].get("sting", 1.0))) * minf(g.wrath.hard(), (Tune.DUEL.king if royal() else Tune.DUEL.hard) + maxi(0, wakes - 1))

## Рядом прозвенел и рассыпался дом: важно только Звонарю.
func heard(_at: Vector2) -> void:
	pass

func tail() -> Vector2:
	return segs[-1] if not segs.is_empty() else p

func step(dt: float) -> void:
	if not on:
		return
	reward()
	t -= dt
	cd -= dt
	sore -= dt
	hit -= dt
	var deep: bool = p.y > g.line_at(p.x)
	if t <= 0:
		next()
	var want := a
	var fast: float = Tune.BOSS.speed
	match mode:
		"hunt":
			# метит в тело, вокруг головы не вьётся
			want = (g.segs[g.segs.size() / 2] - p).angle()
		"mark":
			want = (g.pos - p).angle()
			fast = 60.0
		"rush":
			fast = 1000.0
		"tired":
			fast = 70.0
		"spit":
			want = -PI / 2
			fast = 620.0
			if not deep:
				spit()
				mode = "hunt"
				t = randf_range(3.0, 4.5)
	if mode == "rush":
		v = Vector2.from_angle(a) * fast
	elif deep:
		a += clampf(wrapf(want - a, -PI, PI), -2.6 * dt, 2.6 * dt)
		v = v.lerp(Vector2.from_angle(a) * fast, minf(1.0, 6 * dt))
	else:
		v.y += 780 * dt
		a = v.angle()
	p += v * dt
	p.x = clampf(p.x, 40, g.right() - 40)
	if p.y > g.WH - 60:
		p.y = g.WH - 60
		a = -absf(a)
	if deep:
		g.carve(p, int(7 * z))
	var lead := p
	for i in segs.size():
		var q: Vector2 = segs[i]
		if q.distance_to(lead) > 32 * z:
			q = lead + (q - lead).normalized() * 32 * z
		segs[i] = q
		lead = q
	if cd <= 0 and mode != "tired":
		var r: float = 30.0 * z + 14.0 * g.size()
		for i in range(-1, g.segs.size()):
			var q: Vector2 = g.pos if i < 0 else g.segs[i]
			if q.distance_to(p) < r:
				cd = 1.0
				g.wound(Tune.BOSS.rush if mode == "rush" else Tune.BOSS.bite, q, title(), p)
				break

func next() -> void:
	match mode:
		"hunt":
			mode = ["mark", "mark", "spit", "call"].pick_random()
			t = 0.9
			if mode == "spit":
				t = 4.0
			elif mode == "call":
				for i in Tune.DUEL.pack - g.wrath.hunters.size():
					g.wrath.hatch(p.x + 80 * (i * 2 - 1))
				g.snd.play("alarm")
				mode = "hunt"
				t = 3.0
		"mark":
			mode = "rush"
			t = 1.0
			g.snd.play("dash")
		"rush":
			# промахнулся и выдохся: вот теперь его и грызть
			if mad and not again:   # в ярости бросается дважды
				again = true
				mode = "mark"
				t = 0.6
				return
			again = false
			mode = "tired"
			t = Tune.BOSS.tired
			g.say(p + Vector2(0, -70), "выдохся!", GOLD, true)
		_:
			mode = "hunt"
			t = randf_range(3.0, 4.5)

func spit() -> void:
	g.snd.play("boom")
	for i in 11:
		var dir := Vector2.from_angle(-PI + PI * (i + 0.5) / 11.0)
		g.shots.append({"p": p, "v": dir * 340, "l": 3.0, "d": Tune.BOSS.spit, "by": title(), "mine": false, "g": 260.0})

func bite(at: Vector2, r: float, d: float) -> void:
	if not on or sore > 0:
		return
	# хвост — три последних звена
	var k := 0.0
	if p.distance_to(at) < r + 26 * z:
		k = 0.12
	for i in segs.size():
		if segs[i].distance_to(at) < r + 18 * z:
			k = maxf(k, 1.0 if i >= segs.size() - 3 else Tune.BOSS.body)
	if k == 0:
		return
	sore = 0.1
	hit = 0.1
	# за один укус не больше CHUNK: даже переросший червь не съест его за пять секунд
	# выдохшийся открыт: укус вдвое глубже
	var chunk: float = Tune.BOSS.king * (1.0 if g.classic else 0.9 / hold()) if royal() else Tune.BOSS.chunk * g.num("boss_chunk", 1.0) / hold()
	hp -= minf(d * k * 1.6, top * chunk * 2.0) if mode == "tired" else minf(d * k, top * chunk)
	if not mad and hp > 0 and hp < top * 0.5:
		mad = true
		g.hud.flash(title() + " в ярости! Бросается дважды", RED)
		g.shake = 18
		g.snd.play("alarm")
	if k == 1.0:
		g.burst(tail(), 4, GOLD, 260)
	if hp <= 0:
		on = false
		dead = true
		slain += 1
		for q in segs + [p]:
			g.rings.append({"p": q, "l": 1.0, "r": 90.0})
			g.burst(q, 6, GOLD, 360)
		g.shake = 24
		g.snd.play("bigboom")
		return
	var left := 4 + ceili(14.0 * hp / top)
	while segs.size() > left:
		g.burst(segs[-1], 12, RED, 340)
		g.snd.play("boom")
		g.gain(12.0)
		g.mend(12.0)
		segs.pop_back()

func draw() -> void:
	if not on:
		return
	if mode == "tired":
		for i in 3:
			g.draw_circle(p + Vector2(34 * cos(g.now * 5 + i * TAU / 3), -52 + 9 * sin(g.now * 5 + i * TAU / 3)), 6, GOLD)
	if mode == "mark":
		var to := p + Vector2.from_angle(a) * 1000
		g.draw_line(p, to, Color(RED, 0.25 + 0.25 * sin(g.now * 30)), 26)
	var king: bool = royal()
	var white := Color(2.4, 2.4, 2.4) if g.classic else flare(Color(1.2, 1.2, 1.2))
	var body := white if hit > 0 else Color(1.5, 1.3, 1.0) if king else Color(1.3, 1.2, 1.5)
	for i in range(segs.size() - 1, -1, -1):
		var ahead: Vector2 = p if i == 0 else segs[i - 1]
		var q: float = (ahead - segs[i]).angle()
		var flip := Vector2(1, -1.0 if cos(q) < 0 else 1.0)
		var weak := i >= segs.size() - 3
		if weak:
			g.draw_circle(segs[i], (30 + 4 * sin(g.now * 9 + i)) * z, Color(GOLD, 0.35))
		var art := "queen_tail" if i == segs.size() - 1 else "queen_weak" if weak else "queen_seg"
		g.part(art, segs[i], 60 * z, q, false, white if hit > 0 else Color(1.25, 1.2, 1.2) if weak else body, flip, 36 * z)
	g.part("king" if king else "queen", p + Vector2.from_angle(a) * 12 * z, 108 * z, a, false, white if hit > 0 else Color(1.15, 1.15, 1.15), Vector2(1, -1.0 if cos(a) < 0 else 1.0), 80 * z)
