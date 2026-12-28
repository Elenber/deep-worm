extends SceneTree
## Акты, стволы, осколки, сплавы и история.
## godot --headless --path . -s tests/progress_test.gd

var game
var frame := 0
var failures := 0

func check(cond: bool, what: String) -> void:
	print(("ok: " if cond else "ОШИБКА: ") + what)
	if not cond:
		failures += 1

func _initialize() -> void:
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)

func fresh(act: int) -> void:
	game.meta.merge({"tokens": 50, "tut": 1, "act": act, "closed": {}, "frag": 0, "log": [], "best": {}, "seen": {},
		"shards": {"ambush": 1, "chill": 1}, "opts": {"sfx": 0.0, "amb": 0.0, "shake": 1.0, "pop": 1}}, true)
	game.pick_shaft = ""
	game.shards = []

func tick(n: int) -> void:
	for i in n:
		if game.running:
			game.worm.hp = game.worm.max
			game.update(1.0 / 60.0)

func _process(_dt: float) -> bool:
	frame += 1
	if frame != 3:
		return false
	game.mouse_override = Vector2(700, 600)

	# акт 1
	fresh(1)
	game.begin()
	check(game.run_layers == 3 and game.shaft == "", "акт 1: скважина из трёх слоёв")
	game.victory()
	check(int(game.meta.act) == 2 and game.ui.over_story.text == Story.WIN.act1, "победа открывает второй акт и рассказывает историю")
	game.ui.show_menu()
	check(game.ui.shaft_box.visible and game.ui.shaft_box.get_child_count() == 4, "в меню четыре ствола")

	# стволы
	for k in Data.SHAFTS:
		game.pick_shaft = k
		game.begin()
		check(game.shaft == k and game.run_layers == 4, "ствол %s: четыре слоя" % k)
		tick(120)
		for i in 3:
			game.running = false
			game.open_molt()
			game.choose_route("boss" if i == 2 else "ore")
			tick(60)
		check(game.enemies.any(func(e): return e.k == "boss"), "ствол %s: босс на четвёртом слое" % k)
		for e in game.enemies:
			if e.k == "boss":
				e.t = 0.0
		tick(400)
		game.victory()
	check(int(game.meta.act) == 3 and game.meta.closed.size() == 4, "четыре ствола закрывают второй акт")
	check(game.ui.over_story.text == Story.WIN.shaft4, "у четвёртого ствола своя развязка")
	game.pick_shaft = "sand"
	game.begin()
	game.victory()
	check(game.ui.over_story.text == Story.WIN.again, "повторная победа не открывает ничего лишнего")

	# поражения рассказывают по кусочку
	for i in 11:
		game.begin()
		game.game_over()
		check((game.ui.over_story.text == Story.LOSS[i]) if i < 10 else not game.ui.over_story.visible, "поражение %d" % (i + 1))
	check(game.meta.log.size() == 17, "журнал забегов ведётся")

	# осколки
	fresh(1)
	game.ui.start_run()
	check(game.ui.ov_shard.visible and game.ui.shard_box.get_child_count() == 2, "перед забегом два осколка на выбор")
	game.ui.shard_box.get_child(0).pressed.emit()
	check(game.running and game.shards.size() == 1 and not game.ui.ov_shard.visible, "выбор осколка начинает забег")
	game.shards = ["ambush"]
	game.under_t = 25.0
	var base: Dictionary = game.mk_enemy("base", game.worm.x, game.worm.y, 1000.0, {"cd": 9.0, "spawn": 9.0, "elite": false})
	game.enemies = [base]
	game.worm.vy = -300.0
	game.breach_strike(false)
	check(is_equal_approx(base.hp, 300.0), "«Затаись» удваивает удар снизу")
	game.worm.vy = -300.0
	game.breach_strike(false)
	check(base.hp < 0.0 and base.hp > -60.0, "второй удар уже обычный")

	# остывание
	fresh(1)
	game.begin()
	game.enemies = [game.mk_enemy("base", 200, 0, 9999.0, {"cd": 99.0, "spawn": 99.0, "elite": false})]
	game.worm.heat = 90.0
	# сразу под землёй: на старте червь ещё в воздухе и остывает медленно
	game.worm.y = game.surface_at(game.worm.x) + 250
	game.worm.a = 0.0
	game.worm.air = false
	game.mouse = Vector2(1200, 560)
	tick(60)
	check(game.worm.heat < 56.0, "под землёй червь остывает быстро")

	# сплавы
	game.welds_left = 1
	game.worm.segs = ["rocket", "gun", "flak"].map(func(t): return game.mk_seg(t))
	game.meta.mods.erase("swarm")
	check(game.alloy_pairs().is_empty(), "закрытый сплав не предлагается")
	game.meta.mods["swarm"] = 1
	var p: Array = game.alloy_pairs()
	check(p.size() == 1 and game.smelt(p[0][0], p[0][1], p[0][2]), "ракеты и дробь сплавляются")
	check(game.worm.segs.map(func(s): return s.t) == ["swarm", "gun"] and game.welds_left == 0, "сплав занял одно место")
	check(not game.own_mods().has("swarm"), "сплав не попадается сам")
	for k in ["swarm", "reactor", "rail", "living"]:
		game.meta.mods[k] = 1
	game.worm.segs = ["swarm", "reactor", "rail", "living"].map(func(t): return game.mk_seg(t))
	var foe: Dictionary = game.mk_enemy("base", game.worm.x + 150, 0, 9999.0, {"cd": 99.0, "spawn": 99.0, "elite": false})
	game.enemies = [foe]
	tick(300)
	check(foe.hp < 9999.0, "сплавы стреляют")
	var rail: float = foe.hp
	game.fire_rail(Vector2(foe.x - 100, foe.y - 20), 0.0, 40)
	check(is_equal_approx(foe.hp, rail - 40), "рельса бьёт по линии")

	# сохранение до актов
	var f := FileAccess.open(game.META_PATH, FileAccess.WRITE)
	f.store_string('{"tokens":3,"tut":1,"best":{"boss":9.5}}')
	f.close()
	game.meta.act = 1
	game.load_meta()
	check(int(game.meta.act) == 2, "старое сохранение с победой попадает во второй акт")
	print("ошибок: ", failures)
	quit(1 if failures > 0 else 0)
	return true
