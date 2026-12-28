extends SceneTree
## Проверка «Прожорливого»: рост, рывок, город, магазин, сохранение, экраны.
## godot --headless --path . -s tests/hungry_test.gd

const Tune := preload("res://scripts/hungry/tune.gd")
var game
var bad := 0

func check(ok: bool, what: String) -> void:
	print(("ok: " if ok else "ОШИБКА: ") + what)
	if not ok:
		bad += 1

func _initialize() -> void:
	game = (load("res://scenes/hungry.tscn") as PackedScene).instantiate()
	root.add_child(game)
	run()

func fresh() -> void:
	game.begin()
	game.foes = []
	game.folk = []
	game.spawn_cd = 999.0
	game.events.plan = []

func steps(n: int) -> void:
	for i in n:
		if game.running:
			game.step(1.0 / 60.0)

func run() -> void:
	await process_frame
	await process_frame
	game.set_process(false)
	game.save = {"food": 0, "ups": {}, "runs": 0, "best": 0.0, "won": 0, "mute": 1}
	game.apply_mute()
	game.hud.show_den()
	check(game.hud.how.visible and not game.hud.grid.visible, "новичок видит правила, а не магазин")
	game.aim_override = Vector2(3000, 900)
	game.boost_override = false
	fresh()
	check(game.running and game.hud.run.visible and not game.hud.den.visible, "вылазка началась")

	# разгон под землёй не ограничен
	game.boost_override = true
	steps(300)
	check(not game.air and game.vel.length() > game.pace() * 1.4, "под землёй разгон не кончается")

	# рывок в воздухе: один заряд, возвращается после еды и на земле
	game.pos = Vector2(400, 100); game.vel = Vector2(100, 0); game.air = true
	game.boost_override = false; steps(1)
	game.aim_override = Vector2(2000, 100); game.boost_override = true; steps(1)
	check(game.dashes == 0 and game.vel.length() > game.pace() * 1.5, "рывок в воздухе тратит заряд")
	var sp: float = game.vel.length()
	game.boost_override = false; steps(1); game.boost_override = true; steps(1)
	check(game.dashes == 0 and game.vel.length() < sp * 1.05, "без заряда рывка нет")
	for i in game.meals_need():
		game.swallow(game.pos, 1.0, Color.WHITE)
	check(game.dashes == 1, "наелся в полёте — рывок вернулся")
	check(game.combo == Tune.MEALS[0] + Tune.TIRED, "серия растёт в воздухе")
	check(game.meals_need() > Tune.MEALS[0], "следующий рывок в полёте дороже")
	game.dashes = 0
	game.aim_override = Vector2(500, 1200); game.boost_override = false
	steps(240)
	check(not game.air and game.dashes == 1 and game.combo == 0, "в земле заряд полный, серия сброшена")

	# дом теряет нижний этаж и оседает
	fresh()
	var c: Dictionary = game.city.cols[0]
	for i in 30: game.city.step(1.0 / 60.0)
	var n: int = c.list.size()
	var y: float = c.list[1].y
	game.city.drop(c, 0, 0.0)
	for i in 60: game.city.step(1.0 / 60.0)
	check(c.list.size() == n - 1 and absf(c.list[0].y - y - 24.0) < 1.0, "верхние этажи упали на место выбитого")
	c = game.city.cols[4]
	y = c.list[0].y
	game.carve(Vector2(c.x, y + 10), 9)
	for i in 60: game.city.step(1.0 / 60.0)
	check(c.list.is_empty() or c.list[0].y > y + 20, "подкопанный столбик просел")

	# размеры
	game.mass = 0.0; game.stage = 0
	var s0: float = game.size()
	var z0: float = game.zoom_want()
	game.gain(3000)
	check(game.stage == 2 and game.size() > s0 * 2 and game.zoom_want() < z0 * 0.6, "три размера, камера отъезжает")

	# попадание отнимает время, но не чаще паузы
	game.slow = 0.0; game.safe = 0.0
	var t: float = game.left
	game.wound(1.0, game.pos); game.wound(1.0, game.pos)
	check(absf(t - game.left - 1.0) < 0.01, "попадание отняло секунду один раз")

	# события
	fresh()
	check(Tune.MEALS[0] < Tune.MEALS[2], "крупному червю рывок возвращается реже")
	game.left = 40.0
	game.events.start("train")
	check(game.events.cars.size() == 7 and game.events.mark() != null, "поезд выехал")
	game.events.eat(game.events.cars[0])
	check(game.events.cars[0].v == 0.0, "без паровоза поезд стоит")
	t = game.left
	while not game.events.cars.is_empty(): game.events.eat(game.events.cars[0])
	check(game.events.done == 1 and absf(game.left - t - 8.0) < 0.01, "целый поезд дал время")
	game.events.start("convoy")
	var x: float = game.city.cols[10].x
	var before: float = game.city.gone
	game.events.cars[2].p = Vector2(x, game.line_at(x))
	game.events.eat(game.events.cars[2])
	check(game.city.gone > before, "цистерна рушит дома рядом")
	for i in 60 * 40: game.events.step(1.0 / 60.0)
	check(game.events.cars.is_empty() and game.events.cur.is_empty(), "колонна уехала, событие закрылось")
	game.foes = []
	game.events.start("siren")
	check(game.foes.size() >= 5 and game.events.siren > 0, "сирена зовёт армию")
	t = game.left
	game.hurt(game.foes[0], 999.0)
	check(absf(game.left - t - Tune.SIREN_TIME) < 0.01, "под сирену машина даёт время")
	game.left = 9999.0; game.add_time(5)
	check(game.left <= game.span, "время не растёт выше полной полоски")

	# конец по времени и магазин
	game.left = 0.01; steps(2)
	check(not game.running and game.hud.den.visible and game.hud.grid.visible, "время вышло — логово с улучшениями")
	check(int(game.save.food) > 0, "корм сохранён")
	game.save.food = Tune.cost("maw", 0)
	check(game.buy("maw") and game.up("maw") == 1 and int(game.save.food) == 0, "улучшение куплено")
	check(not game.buy("maw"), "без корма не продаётся")
	game.load_save()
	check(game.up("maw") == 1, "покупка пережила перезагрузку")

	# победа
	fresh()
	game.city.gone = game.city.total * 0.95
	steps(1)
	check(not game.running and game.won_now and int(game.save.won) == 1, "город съеден — победа")
	for size in [Vector2i(960, 540), Vector2i(1024, 768), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
		root.size = size
		await process_frame
		await process_frame
		var view := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1)
		check(view.encloses(game.hud.go.get_global_rect()) and view.encloses(game.hud.title.get_global_rect()), "логово помещается: %s" % size)
	print("Готово, ошибок: %d" % bad)
	quit(1 if bad else 0)
