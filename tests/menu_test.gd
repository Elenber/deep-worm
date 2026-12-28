extends SceneTree
## Главное меню и масштаб интерфейса на разных размерах окна.
## godot --headless --path . -s tests/menu_test.gd

const SIZES := [Vector2i(1280, 720), Vector2i(960, 540), Vector2i(1024, 768), Vector2i(1280, 800), Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(3840, 2160)]

var game
var ui
var frame := 0
var failures := 0

func check(cond: bool, what: String) -> void:
	print(("ok: " if cond else "ОШИБКА: ") + what)
	if not cond:
		failures += 1

func _initialize() -> void:
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	run()

func esc() -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_ESCAPE
	e.pressed = true
	game._unhandled_key_input(e)

## Видимые подписи и кнопки, которые вылезли за экран или за свою прокрутку по ширине.
func outside(n: Node, view: Rect2) -> Array:
	var bad := []
	for c in n.get_children():
		if c is Control and not c.visible:
			continue
		if c is ScrollContainer:
			if not view.encloses(c.get_global_rect()):
				bad.append(c.name)
			continue
		if (c is Label or c is Button) and c.size.x > 0 and not view.grow(1).encloses(c.get_global_rect()):
			bad.append("%s %s" % [c.text, c.get_global_rect()])
		bad += outside(c, view)
	return bad

func run() -> void:
	for i in 3:
		await process_frame
	ui = game.ui
	game.set_process(false)
	game.meta.merge({"tokens": 12, "tut": 0, "act": 1, "closed": {}, "best": {}, "seen": {}, "log": [{}], "wake": 0, "feats": {},
		"opts": {"sfx": 0.0, "amb": 0.0, "shake": 1.0, "pop": 1}}, true)

	# новичок
	ui.show_menu()
	check(ui.ov_title.visible and ui.menu_bg.visible and not ui.hud.visible, "главное меню без полосок боя")
	check(not ui.core_btn.visible and not ui.feats_btn.visible, "новичку лишнего не показываем")
	ui.play_btn.pressed.emit()
	check(game.running and game.tutor.on and ui.hud.visible and not ui.menu_bg.visible, "новичок сразу попадает в обучение")
	game.leave_run()
	check(ui.ov_title.visible and not ui.hud.visible, "выход из забега ведёт в главное меню")

	# опытный игрок
	game.meta.merge({"tut": 1, "act": 4, "wake": 4, "closed": {"sand": 1}}, true)
	ui.show_menu()
	ui.play_btn.pressed.emit()
	check(ui.ov_start.visible and not ui.ov_title.visible and not game.running, "«Играть» ведёт к подготовке")
	ui.show_mods()
	esc()
	check(ui.ov_start.visible and not ui.ov_mods.visible, "из памяти ядра назад к подготовке")
	esc()
	check(ui.ov_title.visible and not ui.ov_start.visible, "Esc из подготовки ведёт в главное меню")
	for go in [ui.show_feats, ui.show_mods, ui.open_settings]:
		go.call()
		check(not ui.ov_title.visible, "экран закрыл меню")
		esc()
		check(ui.ov_title.visible and not ui.ov_set.visible, "и вернулся в него")
	ui.show_prep()
	ui.start_run()
	check(ui.ov_shard.visible, "перед забегом осколок")
	esc()
	check(ui.ov_start.visible and not ui.ov_shard.visible, "Esc от осколков назад к подготовке")

	# размеры
	for s in SIZES:
		root.size = s
		await process_frame
		var view: Rect2 = game.get_viewport_rect()
		check(view.size.x >= 1279 and view.size.y >= 719 and minf(view.size.x - 1280, view.size.y - 720) < 1, "%s: расчётный экран %s" % [s, view.size])
		for part in ["title", "prep", "mods", "feats", "set", "hud", "molt", "over"]:
			game.running = false
			game.paused = false
			match part:
				"title": ui.show_menu()
				"prep":
					game.pick_shaft = "deep"
					ui.show_prep()
				"mods":
					ui.show_menu()
					ui.show_mods()
				"feats":
					ui.show_menu()
					ui.show_feats()
				"set":
					ui.show_menu()
					ui.open_settings()
				"hud":
					game.pick_wake = 5
					game.begin("chill")
					game.worm.hp = 40.0
					ui.update_hud(game.worm, [])
					ui.show_bossbar(true)
					ui.show_card("Проверка", "Длинная подсказка, которая занимает почти всю отведённую ей ширину карточки и две строки.", "warn")
				"molt": game.open_molt()
				"over": game.game_over()
			for i in 3:
				await process_frame
			var bad := outside(ui, view)
			check(bad.is_empty(), "%s %s: всё на экране %s" % [s, part, bad])
	print("ошибок: ", failures)
	quit(1 if failures > 0 else 0)
