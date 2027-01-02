extends "res://scripts/hungry/boss.gd"
## Бронепоезд, Метро. Носится по улице и туннелям, вагоны в броне, и только последний слабый: грызи с хвоста.
## Раз в несколько секунд встаёт на станции, тогда открыт весь.

const GAP := 92.0
const STOP := 6.5

var trail: Array = []
var dir := 1.0
var deep := 0.0          # на какой глубине идёт
var to := 0.0
var fast := 0.0
var stop_cd := 14.0
var turn_cd := 4.0
var gun_cd := 2.0

func title() -> String:
	return "Бронепоезд"

func whom() -> String:
	return "Бронепоезд"

func advice() -> String:
	return "грызи последний вагон"

func omen() -> String:
	return "Рельсы гудят: близко Бронепоезд! Подлечись"

func state() -> String:
	return "стоит на станции, грызи весь!" if mode == "tired" else "броня, слабый только последний вагон"

func wake(x: float) -> void:
	dir = 1.0 if g.pos.x > x else -1.0
	p = Vector2(x, g.line_at(x) - 16)
	rise()
	deep = -16.0 * z
	to = deep
	stop_cd = 13.0
	turn_cd = 4.0
	trail = []
	for i in 400:
		trail.append(p - Vector2(dir * i * 8, 0))
	fast = 0.0
	layout()

func cars() -> int:
	return 2 + ceili(7.0 * hp / maxf(1.0, top))

func layout() -> void:
	segs = []
	var acc := 0.0
	var need := GAP * z
	var n := cars()
	for i in range(1, trail.size()):
		acc += trail[i].distance_to(trail[i - 1])
		if acc >= need:
			segs.append(trail[i])
			need += GAP * z
			if segs.size() >= n:
				break
	if segs.is_empty():
		segs.append(p - Vector2(dir * GAP * z, 0))

func step(dt: float) -> void:
	if not on:
		return
	reward()
	t -= dt
	cd -= dt
	sore -= dt
	hit -= dt
	gun_cd -= dt
	if mode == "tired":
		fast = move_toward(fast, 0.0, 900 * dt)
		if t <= 0:
			mode = "hunt"
			stop_cd = 13.0 if not mad else 15.0
			g.snd.play("alarm", 0.0, 0.6)
	else:
		fast = move_toward(fast, 520.0 if mad else 440.0, 420 * dt)
		stop_cd -= dt
		turn_cd -= dt
		if stop_cd <= 0 and absf(p.x - g.pos.x) < 900:
			mode = "tired"
			t = STOP
			g.hud.flash("Станция! Бронепоезд встал: грызи", GOLD)
			g.snd.play("steam")
		elif turn_cd <= 0 and (absf(p.x - g.pos.x) > 1100 and signf(g.pos.x - p.x) != dir or p.x < 200 and dir < 0 or p.x > g.right() - 200 and dir > 0):
			dir = -dir
			turn_cd = 3.5
			to = [-16.0 * z, 300.0, 640.0].pick_random() if randf() < 0.6 else (-16.0 * z if g.pos.y < g.line_at(g.pos.x) + 150 else 300.0)
	deep = move_toward(deep, to, fast * 0.6 * dt)
	p.x = clampf(p.x + dir * fast * dt, 60, g.right() - 60)
	p.y = lerpf(p.y, g.line_at(p.x) + deep, minf(1.0, 12 * dt))
	if fast > 5 and trail[0].distance_to(p) > 6:
		trail.push_front(p)
		if trail.size() > 520:
			trail.resize(520)
	if deep > 10:
		g.carve(p, int(8 * z))
	layout()
	if cd <= 0 and mode != "tired":
		if touch_worm(p, 34.0 * z, Tune.BOSS.rush):
			cd = 1.1
			g.vel += Vector2(dir * 420, -120)
		else:
			for i in segs.size() - 1:
				if touch_worm(segs[i], 16.0 * z, Tune.BOSS.bite * 0.6):
					cd = 1.0
					break
	if gun_cd <= 0 and mode != "tired":
		gun_cd = 1.5 if mad else 2.1
		for k in 3:
			var from: Vector2 = segs.pick_random() + Vector2(0, -26 * z)
			g.shots.append({"p": from, "v": (g.pos + g.vel * 0.25 - from).normalized().rotated(randf_range(-0.12, 0.12)) * 400, "l": 1.9, "d": Tune.BOSS.spit, "by": title(), "mine": false, "king": RED})
		g.snd.play("gun", p.distance_to(g.pos), 0.7)

func bite(at: Vector2, r: float, d: float) -> void:
	if not on or sore > 0:
		return
	var best := -1
	for i in segs.size():
		if segs[i].distance_to(at) < r + 34 * z:
			best = i
	if best < 0 and p.distance_to(at) >= r + 34 * z:
		return
	if mode == "tired":
		lose(d, 1.0, true)
		g.burst(at, 3, GOLD, 240)
	elif best == segs.size() - 1:
		lose(d, 0.8)
		g.burst(at, 3, GOLD, 240)
	else:
		lose(d, 0.05)
		if shield_say < g.clock:
			shield_say = g.clock + 2.0
			g.say(at + Vector2(0, -30), "броня", Color("#a7aecf"), true)
	if on and segs.size() > cars():
		var last: Vector2 = segs[-1]
		g.burst(last, 22, RED, 420)
		g.rings.append({"p": last, "l": 1.0, "r": 130.0 * z})
		g.snd.play("bigboom")
		g.mend(8.0)
		for i in 5:
			g.ore.throw(last, g.need() * 0.012)
		g.say(last, "вагон отцеплен!", GOLD, true)

func draw() -> void:
	if not on:
		return
	var open := mode == "tired"
	var all: Array = [p] + segs
	for i in range(all.size() - 1, -1, -1):
		var at: Vector2 = all[i]
		var ahead: Vector2 = all[i - 1] if i > 0 else at + Vector2(dir, 0)
		var a: float = (ahead - at).angle()
		var flip := Vector2(1, -1.0 if cos(a) < 0 else 1.0)
		var last := i == all.size() - 1
		if open or last:
			g.draw_circle(at, (48 + 4 * sin(g.now * 9 + i)) * z, Color(GOLD, 0.28))
		if i > 0:
			g.draw_line(at, ahead, Color("#191b32"), 9 * z)
		g.part("loco" if i == 0 else "wagon", at, 92 * z, a, false, flare(Color(1.2, 1.1, 1.0)) if open or last else Color(0.8, 0.78, 0.95), flip)
	if not open and int(g.now * 6) % 2 == 0 and g.pos.distance_to(p) < 900:
		g.draw_colored_polygon(PackedVector2Array([p + Vector2(40 * dir, 0) * z, p + Vector2(330 * dir, -60) * z, p + Vector2(330 * dir, 60) * z]), Color(RED, 0.12))
