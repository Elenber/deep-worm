extends SceneTree
## Снимки экрана для визуальной проверки (нужен дисплей, например xvfb-run).
## godot --path . -s tests/screenshot.gd -- <папка>

var game
var frame := 0
var out := "user://"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)

func shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))

func _process(_dt: float) -> bool:
	frame += 1
	if frame == 10:
		shot("1_menu")
		game.meta.tut = 1
		game.meta.act = 1
		game.begin()
	if frame > 10:
		var t := frame * 0.03
		var head: Vector2 = Vector2(game.worm.x, game.worm.y) - game.cam
		game.mouse_override = head + Vector2(cos(t) * 0.6 + 0.8, sin(t) * 1.2 - 0.4) * 260
		game.worm.hp = game.worm.max
	if frame == 90:
		shot("2_run")
	if frame == 200:
		shot("3_run")
	if frame == 230:
		for e in game.enemies:
			if e.k == "base":
				e.hp = 0
		for k in 90:
			game.update(1.0 / 30.0)
	if frame == 240:
		shot("4_molt")
		game.choose_route("chest")
		game.layer = 2
		game.open_molt()
		game.choose_route("boss")
	if frame == 330:
		shot("5_boss")
	if frame > 330 and frame < 400:
		for e in game.enemies:
			if e.k == "boss":
				# стоим сбоку под землёй и ждём, пока бур застрянет
				game.worm.x = e.x + 200
				game.worm.y = e.y + 150
				if frame == 350:
					e.st = "move"
					e.open = false
					e.t = 0.0
				if frame == 372:
					e.t = minf(e.t, 0.7)
					shot("6_boss_drill")
				if frame == 373 and e.st == "drill":
					e.t = 0.0
	if frame == 398:
		shot("7_boss_open")
		for e in game.enemies:
			if e.k == "boss":
				game.dmg_enemy(e, 99999, "core")
		for k in 120:
			if game.running:
				game.update(1.0 / 60.0)
	if frame == 410:
		shot("8_victory")
		quit()
	return false
