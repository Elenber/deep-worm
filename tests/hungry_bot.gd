extends SceneTree
## Бот «Прожорливого»: играет вылазки подряд и покупает улучшения, пока не съест город.
## godot --headless --path . -s tests/hungry_bot.gd -- <сколько вылазок>

const Tune := preload("res://scripts/hungry/tune.gd")
var game

func _initialize() -> void:
	game = (load("res://scenes/hungry.tscn") as PackedScene).instantiate()
	root.add_child(game)
	run()

func run() -> void:
	await process_frame
	await process_frame
	game.set_process(false)
	var args := OS.get_cmdline_user_args()
	game.save = {"food": 0, "ups": {}, "runs": 0, "best": 0.0, "won": 0, "mute": 1}
	game.apply_mute()
	for n in int(args[0]) if args.size() > 0 else 12:
		var t0 := Time.get_ticks_msec()
		var worst := 0
		game.aim_override = Vector2.ZERO
		game.begin()
		var goal = null
		var steps := 0
		while game.running and steps < 60 * 200:
			steps += 1
			if steps % 12 == 1:
				goal = pick()
			think(goal, steps)
			var a := Time.get_ticks_usec()
			game.step(1.0 / 60.0)
			worst = maxi(worst, Time.get_ticks_usec() - a)
		var spent := []
		while true:
			var can: Array = Tune.UPS.keys().filter(func(k): return game.can_buy(k))
			if can.is_empty():
				break
			can.sort_custom(func(x, y): return game.price(x) < game.price(y))
			game.buy(can[0])
			spent.append(can[0])
		print("вылазка %d: %d с, город %d%%, корм %d, %s, событий %d, попаданий %d, полёт %d, шаг ср %.1f макс %.1f мс, куплено %s" % [n + 1, game.clock, game.city.share() * 100, game.food, Tune.NAMES[game.stage], game.events.done, game.hits, game.best_combo, float(Time.get_ticks_msec() - t0) / steps, worst / 1000.0, spent])
		if game.won_now:
			break
	quit()

## Ближайший дом, до которого стоит ползти: чем больше корма, тем лучше.
func pick():
	var best = null
	var bv := 0.0
	# событие рядом важнее домов
	var at = game.events.mark()
	if at != null and at.x > 60 and at.x < game.WW - 60 and absf(at.x - game.pos.x) < 800:
		return {"x": at.x + game.events.cars[0].dir * game.events.cars[0].v * 0.4, "list": [{"y": at.y}]}
	for c in game.city.cols:
		if c.list.is_empty():
			continue
		var b: Dictionary = c.list[-1]
		var worth: float = c.list.size() * Tune.BLOCKS[b.k].food / maxf(1.0, b.max / game.power())
		var v: float = worth / (200.0 + absf(c.x - game.pos.x))
		if v > bv:
			bv = v
			best = c
	return best

func think(c, n: int) -> void:
	if c == null:
		return
	var p: Vector2 = game.pos
	var line: float = game.line_at(c.x)
	if game.air:
		var b: Dictionary = c.list[c.list.size() / 2] if not c.list.is_empty() else {"y": line}
		game.aim_override = Vector2(c.x, b.y - 12)
		# человек жмёт рывок не каждый кадр
		game.boost_override = n % 24 < 3
	elif absf(c.x - p.x) > 70 * game.size() or p.y < line + 110 * game.size():
		game.aim_override = Vector2(c.x, line + 190 * game.size())
		game.boost_override = false
		if absf(c.x - p.x) < 60 and p.y > line + 90 * game.size():
			game.aim_override = Vector2(c.x, line - 300)
	else:
		game.aim_override = Vector2(c.x, line - 300)
		game.boost_override = true
