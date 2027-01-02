extends RefCounted
## Агония: один раз за заход смерть даёт несколько секунд, чтобы наесть себе жизнь.
## Норма считается от собственного темпа игрока: успеть трудно, но можно. Числа — в kit.gd.

const Kit := preload("res://scripts/hungry/kit.gd")
const GOLD := Color("#ffd58a")
const RED := Color("#ed629f")
const INK := Color("#191b32")

var g
var on := false
var used := false
var times := 0           # сколько раз уже спасала
var left := 0.0
var need := 0
var got := 0
var pace := 0.0          # сколько еды в секунду игрок съедал в последнее время
var fresh := 0           # съедено с прошлого кадра

func _init(game) -> void:
	g = game

func reset() -> void:
	on = false
	used = false
	times = 0
	pace = 0.0
	fresh = 0

## Здоровье кончилось. Возвращает, началась ли агония.
func begin() -> bool:
	if g.classic or used or on or g.map.has("calm"):
		return false
	on = true
	times += 1
	used = times > int(g.meta("agony"))
	left = Kit.AGONY.sec
	got = 0
	need = clampi(roundi(pace * Kit.AGONY.sec * Kit.AGONY.part), Kit.AGONY.least, Kit.AGONY.most)
	g.hp = 0.0
	g.maws.hold()
	g.slow = 0.6
	g.shake = 18
	g.safe = 0.8
	g.dashes = g.dash_max()
	g.hud.flash("АГОНИЯ! Ешь, чтобы выжить", RED)
	g.rings.append({"p": g.pos, "l": 1.4, "r": 340.0})
	g.snd.play("bigboom")
	g.snd.play("lost", 0.0, 0.7)
	g.rec.note("agony", {"k": "come", "need": need, "by": g.hurt_by})
	return true

## Съедено n: этаж и прохожий — один, враг — три.
func ate(n: int) -> void:
	fresh += n
	if on:
		got += n

## Удар не убивает, но отнимает время.
func hit() -> void:
	left -= Kit.AGONY.hit

func step(dt: float) -> void:
	if g.classic or dt <= 0:
		return
	if not on:
		pace = lerpf(pace, fresh / dt, minf(1.0, dt / 20.0))
		fresh = 0
		return
	fresh = 0
	left -= dt
	if got >= need:
		win()
	elif left <= 0:
		on = false   # дальше обычная смерть
		g.rec.note("agony", {"k": "lost", "got": got, "need": need})

func win() -> void:
	on = false
	g.hp = g.hp_max() * Kit.AGONY.heal
	g.hud.ghost = g.hp
	g.safe = 2.0
	g.slow = 0.35
	g.shake = 18
	g.rec.note("agony", {"k": "won", "got": got, "need": need, "left": snappedf(left, 0.1)})
	g.hud.flash("Выжил!", GOLD)
	g.snd.play("grow")
	g.snd.play("bigboom")
	# волна отбрасывает всех вокруг
	var far: float = 420.0 * sqrt(g.size())
	for r in [0.5, 0.8, 1.1]:
		g.rings.append({"p": g.pos, "l": 1.4, "r": far * r})
	g.shots = g.shots.filter(func(b): return b.mine or b.p.distance_to(g.pos) > far)
	for h in g.wrath.hunters:
		if h.p.distance_to(g.pos) < far:
			h.p += (h.p - g.pos).normalized() * 220.0
			h.rest = 2.0
	for b in g.deep.beasts:
		if b.p.distance_to(g.pos) < far:
			b.mode = "home"
	for f in g.foes:
		if f.k != "bunker" and f.p.distance_to(g.pos) < far:
			f.p.x = clampf(f.p.x + signf(f.p.x - g.pos.x) * 260.0, 40, g.right() - 40)
			f.cd = maxf(f.cd, 2.0)

## У головы: красное кольцо — сколько осталось, золотое — сколько съедено.
func draw() -> void:
	if not on:
		return
	var z: float = 1.0 / g.cam.zoom.x
	var r: float = 50.0 * g.size() + 14.0 * z
	g.draw_arc(g.pos, r, 0, TAU, 64, Color(INK, 0.75), 20.0 * z)
	g.draw_arc(g.pos, r + 5.0 * z, -PI / 2, -PI / 2 + TAU * clampf(left / Kit.AGONY.sec, 0, 1), 64, RED, 5.0 * z)
	g.draw_arc(g.pos, r - 4.0 * z, -PI / 2, -PI / 2 + TAU * clampf(float(got) / need, 0, 1), 64, GOLD, 8.0 * z)
	g.draw_set_transform(g.pos + Vector2(0, -r - 22.0 * z), 0, Vector2(z, z))
	var t := "ЕШЬ! %d%%" % mini(100, 100 * got / need)
	g.draw_string_outline(g.font, Vector2(-150, 0), t, HORIZONTAL_ALIGNMENT_CENTER, 300, 30, 9, INK)
	g.draw_string(g.font, Vector2(-150, 0), t, HORIZONTAL_ALIGNMENT_CENTER, 300, 30, GOLD)
	g.draw_set_transform(Vector2.ZERO)
