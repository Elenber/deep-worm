extends SceneTree
## Тест финала: бой с Бур-комбайном и победа.
## godot --headless --path . -s tests/boss_test.gd

var game
var frame := 0
var failures: Array = []

func check(cond: bool, what: String) -> void:
	if not cond:
		failures.append(what)
		printerr("FAIL: ", what)
	else:
		print("ok: ", what)

## Бой с комбайном на пустой арене. Возвращает босса в нужной фазе.
func arena(st: String) -> Dictionary:
	game.meta.act = 1
	game.begin()
	game.layer = 3
	game.start_layer()
	var b: Dictionary = {}
	for e in game.enemies:
		if e.k == "boss":
			b = e
	game.enemies = [b]
	b.cd = 999.0
	b.spawn = 999.0
	game.worm.segs.clear()
	game.boost = false
	place(b, 300.0, 400.0)
	if st != "move":
		run_until(b, st)
	return b

func place(b: Dictionary, dx: float, depth: float) -> void:
	var w: Dictionary = game.worm
	w.x = b.x + dx
	w.y = b.y + depth
	w.vx = 0.0
	w.vy = -270.0
	w.a = -PI / 2
	w.air = false
	w.trail = []

func run_until(b: Dictionary, st: String) -> void:
	for i in 600:
		if b.st == st:
			return
		place(b, 300.0, 400.0)
		game.update(1.0 / 60.0)

## Заход снизу вверх со смещением dx от ядра; возвращает снятую долю прочности.
func strike(b: Dictionary, dx: float, boosted := false) -> float:
	var hp: float = b.hp
	place(b, dx, 180.0)
	game.boost = boosted
	for i in 60:
		game.mouse = Vector2(b.x + dx, b.y - 600) - game.cam
		game.worm.hp = game.worm.max
		game.update(1.0 / 60.0)
		if game.boss_strikes > 0:
			break
	game.boost = false
	return (hp - b.hp) / b.max

func boss_checks() -> void:
	game.set_process(false)
	game.head_kind = "drill"
	var b := arena("move")
	game.pack_ground(b)  # ровный грунт: рельеф под едущим боссом случайный
	var d := strike(b, 0.0)
	check(d < 0.05 and game.boss_strikes == 1, "закрытое днище держит удар: %.2f, ударов %d" % [d, game.boss_strikes])
	b = arena("drill")
	check(not b.open, "во время бурения днище закрыто")
	b = arena("stuck")
	check(b.open and game.boss_time < 5.0, "первое окно открывается раньше 5 с")
	d = strike(b, 0.0)
	check(d > 0.24 and d < 0.3 and game.boss_hits == 1, "точный удар снимает четверть: %.2f" % d)
	b = arena("stuck")
	d = strike(b, 0.0, true)
	check(d > 0.33 and d < 0.4, "с рывком — треть: %.2f" % d)
	b = arena("stuck")
	b.t = 1.0
	check(strike(b, 20.0) > 0.24, "удар засчитан и в конце окна, из ямы бура")
	b = arena("stuck")
	d = strike(b, 60.0)
	check(d < 0.1 and game.boss_hits == 0 and game.boss_strikes == 1, "удар по краю почти не ранит: %.2f" % d)
	game.dmg_enemy(b, 99999, "laser")
	check(b.hp > 0, "турели не добивают комбайн")
	game.boss_strikes = 0
	b.st = "stuck"; b.open = true; b.t = 4.0
	strike(b, 0.0)
	check(b.hp <= 0 and game.won, "точный удар добивает")
	game.hit_head(9999)
	check(game.running, "после победы червь уже не проигрывает")
	for i in 150:
		if game.running:
			game.update(1.0 / 60.0)
	check(not game.running and game.ui.ov_over.visible and not game.ui.ov_molt.visible, "победа завершает забег")
	check(game.ui.over_title.text.begins_with("Победа"), "экран победы: " + game.ui.over_text.text)
	# полный бой через настоящие фазы: по одному точному удару за окно
	b = arena("move")
	for n in 6:
		if game.won:
			break
		run_until(b, "move")
		run_until(b, "stuck")
		game.boss_strikes = 0
		strike(b, 0.0)
	check(game.won and game.boss_hits == 4, "четыре точных удара побеждают, бой %.0f с" % game.boss_time)
	game.set_process(true)

func _initialize() -> void:
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)

func _process(_dt: float) -> bool:
	frame += 1
	if frame == 2:
		game.meta.tut = 1
		boss_checks()
		print("Ошибок: ", failures.size())
		quit(1 if failures.size() > 0 else 0)
	return false
