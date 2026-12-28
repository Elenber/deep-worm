extends SceneTree
## Бот проходит обучение так, как его просят карточки, до второго слоя.
## godot --headless --path . -s tests/tutor_test.gd

var game
var frame := 0
var failures := 0
var phase := 0

func check(cond: bool, what: String) -> void:
	print(("ok: " if cond else "ОШИБКА: ") + what)
	if not cond:
		failures += 1

func _initialize() -> void:
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)

func aim(p: Vector2, boost: bool) -> void:
	game.mouse = p - game.cam
	game.boost = boost

## Одно решение бота: куда вести голову.
func bot() -> void:
	var w: Dictionary = game.worm
	var t = game.tutor.target()
	match game.tutor.id():
		"strike", "kill":
			if t == null:
				aim(Vector2(w.x, w.y + 200), false)
				return
			var low := Vector2(t.x, t.y + 170)
			if phase == 0:
				aim(low, false)
				if Vector2(w.x, w.y).distance_to(low) < 40:
					phase = 1
			else:
				aim(Vector2(t.x, t.y - 400), true)
				if w.air:
					phase = 2
				if phase == 2 and not w.air:
					phase = 0
		"jump":
			aim(t if t != null else Vector2(w.x + 60, w.y + 300), t != null)
		_:
			aim(t if t != null else Vector2(w.x + 100, w.y + 100), game.tutor.id() == "dash")

func _process(_dt: float) -> bool:
	frame += 1
	if frame != 3:
		return false
	game.mouse_override = Vector2(640, 360)
	var fail_runs := 0
	for run in 10:
		phase = 0
		game.meta.tokens = 0
		game.teach()
		check(game.tutor.on and game.enemies.is_empty(), "забег %d: обучение началось без врагов" % run)
		var seen := {}
		var t := 0.0
		while game.running and t < 150:
			bot()
			game.update(1.0 / 60.0)
			t += 1.0 / 60.0
			if game.tutor.id() != "":
				seen[game.tutor.id()] = snappedf(t, 0.1)
		if not game.ui.ov_molt.visible:
			fail_runs += 1
			printerr("застрял на шаге ", game.tutor.id(), " время ", seen)
			continue
		print("  шаги закончились на секундах: ", seen)
		check(seen.size() >= 6, "все шаги показаны")
		check(int(game.meta.tut) == 1, "обучение отмечено пройденным")
		check(game.ui.guide_box.visible, "первая линька с пояснениями")
		game.ui._on_pick(game.ui.picks_box.get_child(0))
		game.ui._on_body(-1)
		game.ui._on_route("ore")
		check(game.running and game.layer == 2 and not game.tutor.molt, "второй слой обычный")
	check(fail_runs == 0, "бот прошёл обучение во всех забегах")

	# базу сносит первым ударом: лишней базы и зависания нет
	game.teach()
	game.tutor.step = 4
	game.tutor.advance()
	game.tutor.time = 9.0
	for e in game.enemies:
		e.hp = 1.0
		if e.k == "base":
			game.dmg_enemy(e, 99, "breach")
			game.strike_fx(e, 99, true)
	for k in 400:
		if game.running:
			game.update(1.0 / 60.0)
	check(game.ui.ov_molt.visible, "база с одного удара тоже ведёт к линьке")

	# безопасность и пропуск
	game.teach()
	game.hit_head(9999)
	check(game.running and game.worm.hp > 0, "в обучении нельзя погибнуть")
	game.set_paused(true)
	check(game.ui.skip_btn.visible, "в паузе есть пропуск")
	game.skip_tutorial()
	check(game.running and not game.tutor.on and game.enemies.size() > 1, "после пропуска обычный забег")
	# подсказки первой встречи
	game.tutor.hint("heat")
	check(game.ui.tip_panel.visible, "подсказка при первой встрече")
	game.tutor.hint_t = 0.01
	game.tutor.update(0.1)
	game.tutor.hint("heat")
	check(not game.ui.tip_panel.visible, "второй раз не повторяется")
	print("ошибок: ", failures)
	quit(1 if failures > 0 else 0)
	return true
