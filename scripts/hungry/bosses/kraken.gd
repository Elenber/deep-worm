extends "res://scripts/hungry/boss.gd"
## Кракен, Песчаный порт. Сидит в песке, наружу торчат щупальца: бьют червя, тащат к голове и утаскивают дома.
## Голова закрыта, пока живо хоть одно щупальце. Отгрыз все — она всплывает, и вот тогда её грызть.

const INK := Color("#191b32")
const ARMS := 5
const LONG := 640.0
const ARM_HP := 0.05     # здоровье щупальца — доля от здоровья Кракена
const ARM_LOSS := 0.06   # и сколько теряет он сам, когда щупальце отгрызли

var arms: Array = []     # {off, hp, top, tip, to, mode, t, pts, hit, house}
var own: Array = []      # чья точка в segs: номер щупальца или −1 для головы
var grab_cd := 6.0
var ink_cd := 0.0

func title() -> String:
	return "Кракен"

func whom() -> String:
	return "Кракена"

func advice() -> String:
	return "отгрызи щупальца" if mode != "tired" else "грызи голову"

func omen() -> String:
	return "Песок проседает: близко Кракен! Подлечись"

func state() -> String:
	return "голова всплыла, грызи!" if mode == "tired" else "щупалец: %d" % arms.size()

func reset() -> void:
	super()
	arms = []

func wake(x: float) -> void:
	p = Vector2(x, g.line_at(x) + 430)
	rise()
	grow(ARMS)

func grow(n: int) -> void:
	arms = []
	for i in n:
		var off: float = (i - (n - 1) / 2.0) * 150.0 * z
		var hp1: float = top * ARM_HP * g.num("boss_chunk", 1.0) * 3.0 * hold()
		arms.append({"off": off, "hp": hp1, "top": hp1, "tip": Vector2(p.x + off, p.y), "to": Vector2.ZERO, "mode": "rest", "t": 1.2 + 0.7 * i, "pts": [], "hit": 0.0, "house": -1})
	layout()

func weak() -> Vector2:
	if mode == "tired" or arms.is_empty():
		return p
	var best: Vector2 = p
	var bd := 1e9
	for a in arms:
		for q in a.pts.slice(3):
			var d: float = q.distance_to(g.pos)
			if d < bd:
				bd = d
				best = q
	return best

func tail() -> Vector2:
	return weak()

func step(dt: float) -> void:
	if not on:
		return
	reward()
	t -= dt
	cd -= dt
	sore -= dt
	hit -= dt
	var line: float = g.line_at(p.x)
	if mode == "tired":
		p.y = lerpf(p.y, line - 34 * z, 1.0 - exp(-3.0 * dt))
		ink_cd -= dt
		if ink_cd <= 0:
			ink_cd = 1.5 if not mad else 1.0
			spit()
		if t <= 0:
			mode = "hunt"
			grow(ARMS if mad else ARMS - 1)
			g.hud.flash("Кракен отрастил щупальца", RED)
			g.snd.play("alarm")
	else:
		# голова глубоко и медленно ползёт под червя
		p.x = clampf(move_toward(p.x, g.pos.x, (80.0 if mad else 55.0) * dt), 420, g.right() - 420)
		p.y = lerpf(p.y, line + 430, 1.0 - exp(-2.0 * dt))
		grab_cd -= dt
		for a in arms:
			swing(a, dt)
		if arms.is_empty():
			mode = "tired"
			t = 10.0
			ink_cd = 1.0
			g.hud.flash("Голова всплыла: грызи!", GOLD)
			g.shake = 16
			g.snd.play("bigboom")
	g.carve(p, int(17 * z))
	layout()
	if cd <= 0 and mode == "tired" and touch_worm(p, 50.0 * z, Tune.BOSS.bite * 0.7):
		cd = 1.6

func root(a: Dictionary) -> Vector2:
	var x: float = clampf(p.x + a.off, 60, g.right() - 60)
	return Vector2(x, g.line_at(x) + 150)

func swing(a: Dictionary, dt: float) -> void:
	a.t -= dt
	a.hit -= dt
	var b := root(a)
	match a.mode:
		"rest":
			var idle := Vector2(b.x + 70 * sin(g.now * 1.3 + a.off), g.line_at(b.x) - (190 + 40 * sin(g.now * 1.9 + a.off * 0.1)) * z)
			a.tip = a.tip.move_toward(idle, 420 * dt)
			if a.t <= 0:
				if grab_cd <= 0 and take_house(a, b):
					grab_cd = 6.0
				else:
					a.to = b + ((g.pos + g.vel * 0.35 if randf() < 0.5 else g.segs[g.segs.size() / 2]) - b).limit_length(LONG * z * 0.75)
					a.mode = "mark"
					a.t = 0.75 if not mad else 0.55
		"mark":
			a.tip = a.tip.move_toward(a.to + Vector2(0, -220), 500 * dt)
			if a.t <= 0:
				a.mode = "hit"
				a.t = 0.6
				g.snd.play("dash", a.tip.distance_to(g.pos))
		"hit":
			a.tip = a.tip.move_toward(a.to, 1700 * dt)
			if cd <= 0 and touch_worm(a.tip, 24.0 * z, Tune.BOSS.rush * 0.8):
				cd = 0.7
				g.vel += (p - g.pos).normalized() * 420   # тащит к себе
			if a.t <= 0:
				a.mode = "rest"
				a.t = randf_range(1.6, 3.2) * (0.7 if mad else 1.0)
		"grab":
			a.tip = a.tip.move_toward(a.to, 900 * dt)
			if a.tip.distance_to(a.to) < 12 or a.t <= 0:
				g.city.collapse(a.house, a.to)
				g.burst(a.to, 14, Color("#e2c6a4"), 300)
				a.mode = "rest"
				a.t = 2.4

## Дом в пределах щупальца уходит в песок: еды червю меньше.
func take_house(a: Dictionary, b: Vector2) -> bool:
	for c in g.city.cols:
		if c.list.size() > 3 and absf(c.x - b.x) < 330 and c.was < 4:
			a.house = c.house
			a.to = Vector2(c.x, c.list[c.list.size() / 2].y)
			a.mode = "grab"
			a.t = 1.2
			return true
	return false

## Точки щупалец: дуга от корня к кончику.
func layout() -> void:
	segs = []
	own = []
	for i in arms.size():
		var a: Dictionary = arms[i]
		var b := root(a)
		var mid: Vector2 = (b + a.tip) / 2 + Vector2(-60 if a.off < 0 else 60, -110) * z
		a.pts = []
		for k in 11:
			var u := k / 10.0
			var q: Vector2 = b.lerp(mid, u).lerp(mid.lerp(a.tip, u), u)
			a.pts.append(q)
			if k >= 2:
				segs.append(q)
				own.append(i)
	segs.append(p)
	own.append(-1)

func bite(at: Vector2, r: float, d: float) -> void:
	if not on or sore > 0:
		return
	if mode == "tired":
		if p.distance_to(at) < r + 62 * z:
			lose(d, 1.0, true)
			g.burst(p, 4, GOLD, 260)
		return
	for a in arms:
		if a.pts.slice(2).any(func(q): return q.distance_to(at) < r + 20 * z):
			sore = 0.1
			a.hit = 0.1
			a.hp -= minf(d, a.top * 0.06 / hold())
			if a.hp <= 0:
				lop(a)
			return

func lop(a: Dictionary) -> void:
	arms.erase(a)
	for q in a.pts:
		g.burst(q, 5, Color("#8a6fd0"), 300)
	for i in 6:
		g.ore.throw(a.pts[6], g.need() * 0.01)
	g.mend(6.0)
	g.shake = 12
	g.snd.play("bigboom")
	g.say(a.pts[6], "отгрыз!", GOLD, true)
	hp = maxf(top * 0.02, hp - top * ARM_LOSS)
	mad = mad or hp < top * 0.5

func spit() -> void:
	g.snd.play("boom")
	for i in 9:
		var dir := Vector2.from_angle(-PI + PI * (i + 0.5) / 9.0)
		g.shots.append({"p": p + Vector2(0, -40), "v": dir * 330, "l": 2.6, "d": Tune.BOSS.spit, "by": title(), "mine": false, "g": 240.0})

func draw() -> void:
	if not on:
		return
	for a in arms:
		if a.mode == "mark":
			g.draw_line(a.tip, a.to, Color(RED, 0.25 + 0.25 * sin(g.now * 30)), 16)
			g.draw_arc(a.to, 34, 0, TAU, 28, Color(RED, 0.7), 5)
		var n: int = a.pts.size()
		for k in range(1, n):
			g.draw_line(a.pts[k - 1], a.pts[k], INK, lerpf(50, 18, float(k) / n) * z)
		for k in range(0, n - 1):
			var dir: float = (a.pts[k + 1] - a.pts[k]).angle()
			var w: float = lerpf(58, 24, float(k) / n) * z
			g.part("queen_seg", a.pts[k].lerp(a.pts[k + 1], 0.5), w, dir, false, Color(1.9, 1.7, 2.2) if a.hit > 0 and int(g.now * 18) % 2 == 0 else Color(1.35, 1.1, 1.75), Vector2.ONE, w * 0.6)
		var end: float = (a.pts[n - 1] - a.pts[n - 2]).angle()
		g.part("queen_tail", a.pts[n - 1], 56 * z, end + PI, false, Color(1.3, 1.1, 1.5))
		if a.hp < a.top:
			bar(a.pts[6] + Vector2(0, -34), 60, a.hp / a.top)
	var open := mode == "tired"
	if open:
		g.draw_circle(p, (96 + 5 * sin(g.now * 8)) * z, Color(GOLD, 0.22))
	g.part("kraken", p, 190 * z, 0.05 * sin(g.now * 2), false, flare(Color(1.15, 1.15, 1.15)) if open else Color(0.6, 0.6, 0.75))
