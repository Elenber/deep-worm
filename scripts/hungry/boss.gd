extends RefCounted
## Матка охотников приходит в каждый город, Царь-червь — последняя защита Столицы. Голова и тело в броне, уязвим хвост; теряя здоровье, становится короче.

const Tune := preload("res://scripts/hungry/tune.gd")
const GOLD := Color("#ffd58a")
const RED := Color("#ed629f")

var g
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
var mad := false         # осталось меньше половины здоровья

func _init(game) -> void:
	g = game

func reset() -> void:
	on = false
	dead = false
	segs = []
	wakes = 0
	warned = 0
	slain = 0

func title() -> String:
	return "Царь-червь" if g.map.has("capital") else "Матка охотников"

func wake(x: float) -> void:
	on = true
	dead = false
	p = Vector2(x, g.line_at(x) + 620)
	v = Vector2(0, -200)
	a = -PI / 2
	top = Tune.BOSS.hp * g.num("boss_hp", 1.0) * (1.0 + Tune.BOSS_MORE * wakes) * (4.0 if g.map.has("capital") else 1.0)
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
	return minf(g.wrath.hard(), (Tune.DUEL.king if g.map.has("capital") else Tune.DUEL.hard) + maxi(0, wakes - 1))

func tail() -> Vector2:
	return segs[-1] if not segs.is_empty() else p

func step(dt: float) -> void:
	if not on:
		return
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
		g.carve(p, 7)
	var lead := p
	for i in segs.size():
		var q: Vector2 = segs[i]
		if q.distance_to(lead) > 32:
			q = lead + (q - lead).normalized() * 32
		segs[i] = q
		lead = q
	if cd <= 0 and mode != "tired":
		var r: float = 30.0 + 14.0 * g.size()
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
	if p.distance_to(at) < r + 26:
		k = 0.12
	for i in segs.size():
		if segs[i].distance_to(at) < r + 18:
			k = maxf(k, 1.0 if i >= segs.size() - 3 else Tune.BOSS.body)
	if k == 0:
		return
	sore = 0.1
	hit = 0.1
	# за один укус не больше CHUNK: даже переросший червь не съест его за пять секунд
	# выдохшийся открыт: укус вдвое глубже
	var chunk: float = Tune.BOSS.king if g.map.has("capital") else Tune.BOSS.chunk * g.num("boss_chunk", 1.0)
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
	var king: bool = g.map.has("capital")
	var white := Color(2.4, 2.4, 2.4)
	var body := white if hit > 0 else Color(1.5, 1.3, 1.0) if king else Color(1.3, 1.2, 1.5)
	for i in range(segs.size() - 1, -1, -1):
		var ahead: Vector2 = p if i == 0 else segs[i - 1]
		var q: float = (ahead - segs[i]).angle()
		var flip := Vector2(1, -1.0 if cos(q) < 0 else 1.0)
		var weak := i >= segs.size() - 3
		if weak:
			g.draw_circle(segs[i], 30 + 4 * sin(g.now * 9 + i), Color(GOLD, 0.35))
		var art := "queen_tail" if i == segs.size() - 1 else "queen_weak" if weak else "queen_seg"
		g.part(art, segs[i], 60, q, false, white if hit > 0 else Color(1.25, 1.2, 1.2) if weak else body, flip, 36)
	g.part("king" if king else "queen", p + Vector2.from_angle(a) * 12, 108, a, false, white if hit > 0 else Color(1.15, 1.15, 1.15), Vector2(1, -1.0 if cos(a) < 0 else 1.0), 80)
