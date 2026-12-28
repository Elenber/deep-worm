extends SceneTree
## Дымовой тест: headless-прогон забега.
## godot --headless --path . -s tests/smoke_test.gd

var game
var frame := 0
var failures: Array = []

func check(cond: bool, what: String) -> void:
	if not cond:
		failures.append(what)
		printerr("FAIL: ", what)
	else:
		print("ok: ", what)

func _initialize() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	game = scene.instantiate()
	root.add_child(game)

func _process(_dt: float) -> bool:
	frame += 1
	if frame == 2:
		game.meta.tut = 1
		game.meta.act = 1
		game.begin()
		check(game.running, "забег стартовал")
		check(game.enemies.size() > 0, "враги созданы")
		check(game.worm.segs.size() == 5, "у червя 5 сегментов")
	if frame > 2 and frame < 1000:
		# водим курсор кругами вокруг головы: червь ныряет и выныривает
		var vs: Vector2 = game.get_viewport_rect().size
		var t := frame * 0.02
		var head: Vector2 = Vector2(game.worm.x, game.worm.y) - game.cam
		game.mouse_override = head + Vector2(cos(t), sin(t) * 1.5 - 0.6) * 300
		if frame % 300 == 0:
			game.worm.hp = game.worm.max  # не умираем, проверяем стабильность
	if frame == 400:
		check(game.worm.trail.size() > 10, "след червя строится")
		game.worm.ore = game.worm.need + 1
	if frame == 402:
		check(game.worm.segs.size() >= 6, "руда отращивает сегмент")
		game.hit_seg(1, 9999)
		check(game.tails.size() == 1, "хвост отрывается")
	if frame == 500:
		for e in game.enemies:
			if e.k == "base":
				e.hp = 0
		for k in 120:
			if not game.running:
				break
			game.update(1.0 / 30.0)
	if frame == 640:
		check(not game.running and game.ui.ov_molt.visible, "после зачистки открывается линька")
		var picks = game.ui.picks_box.get_children()
		check(picks.size() > 0, "есть модули на выбор")
		picks[0].emit_signal("pressed")
		game.ui._on_body(-1)
		check(game.ui.picked, "модуль установлен")
		var syn: String = game.synergy_text()
		check(syn.length() > 0, "текст связок: " + syn)
		game.choose_route("boss" if (game.layer + 1) % 3 == 0 else "chest")
		check(game.running and game.layer == 2, "второй слой")
	if frame == 760:
		game.layer = 2
		game.open_molt()
		game.choose_route("boss")
		var has_boss := false
		for e in game.enemies:
			if e.k == "boss":
				has_boss = true
		check(has_boss, "на третьем слое босс")
	if frame == 1000:
		game.mouse_override = null
		game.hit_head(9999)
		check(not game.running and game.ui.ov_over.visible, "поражение показывает итоги")
		print(game.ui.over_text.text)
		print("FPS-независимый прогон завершён, ошибок: ", failures.size())
		quit(1 if failures.size() > 0 else 0)
	return false
