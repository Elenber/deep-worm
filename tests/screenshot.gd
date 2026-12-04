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
		game.meta.tut = 0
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
		quit()
	return false
