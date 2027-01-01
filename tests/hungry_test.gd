extends SceneTree
## Проверка прежней игры «Прожорливый» (переключатель classic, новое проверяет arms_test): рост, рывок, город, уровни, злость, охотники, логово, сохранение, экраны.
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
	game.classic = true
	root.add_child(game)
	run()

func fresh(from := 0) -> void:
	game.begin(from)
	game.foes = []
	game.folk = []
	game.wrath.wave_cd = 9999.0
	game.events.next_t = 9999.0
	game.wrath.base = 0.0
	game.wrath.anger = 0.0
	game.tide.left = 9999.0
	game.deep.lava = []
	game.deep.beasts = []

func steps(n: int) -> void:
	for i in n:
		if game.running:
			game.step(1.0 / 60.0)

## Город съеден: доползти до экрана итогов и пройти его.
func pass_on() -> void:
	for i in 200:
		if not game.resting: steps(1)
	check(game.resting and game.hud.recap.visible and game.hud.recap.body.get_child_count() == 3, "между городами экран итогов: " + game.map.done)
	game.go_on()
	check(not game.resting and not game.hud.recap.visible, "экран итогов закрылся")

func run() -> void:
	await process_frame
	await process_frame
	game.set_process(false)
	game.save = {"food": 0, "den": {}, "runs": 0, "bests": {}, "wins": {}, "times": {}, "set": {"sfx": 0.0, "amb": 0.0}}
	game.apply_opts()
	check(game.hud.menu.main.visible and not game.hud.den.visible, "игра открывается с меню")
	game.hud.menu.open_main()
	check(not game.hud.menu.play.visible, "без сохранения предлагается только новая игра")
	game.hud.menu.ask_new()
	check(game.hud.menu.sure.visible and not game.hud.menu.warn.visible, "новая игра предлагает плейтест, без пугалок о сбросе")
	game.hud.menu.start_new(true)
	check(game.hud.den.visible and not game.hud.menu.visible and game.opt("test") == 1, "плейтест включён")
	check(game.hud.how.visible and not game.hud.den_box.visible, "новичок видит правила, а не магазин")
	game.aim_override = Vector2(3000, 900)
	game.boost_override = false
	fresh()
	check(game.running and game.hud.run.visible and not game.hud.den.visible, "заход начался")

	# запись плейтеста
	check(game.rec.on(), "заход пишется")
	var path: String = game.rec.file.get_path()
	steps(330)
	game.wound(3.0, game.pos, "проверка")
	game.ask(); game.take(0)
	game.finish()
	var rows: Array = []
	for l in FileAccess.get_file_as_string(path).strip_edges().split("\n"):
		rows.append(JSON.parse_string(l))
	var kinds: Array = rows.map(func(q): return q.e)
	check(not game.rec.on() and kinds[0] == "start" and kinds[-1] == "end" and kinds.has("tick") and kinds.has("pick") and rows[-1].how == "stop", "в записи начало, снимки, выбор и конец")
	check(rows.any(func(q): return q.e == "tick" and q.hurt.has("проверка")), "урон записан")
	DirAccess.remove_absolute(path)
	fresh()
	path = game.rec.file.get_path()
	var key := InputEventKey.new()
	key.physical_keycode = KEY_B
	key.pressed = true
	game._unhandled_key_input(key)
	game.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var tail: String = FileAccess.get_file_as_string(path)
	check(tail.contains("\"mark\"") and tail.contains("\"closed\""), "отметка «скучно» и закрытие игры записаны")
	DirAccess.remove_absolute(path)
	game.set_opt("test", 0)
	fresh()
	check(not game.rec.on(), "без плейтеста ничего не пишется")
	game.save.runs = 1

	# деревни: пять уроков и переход на Окраину
	game.save.wins = {}
	game.hunt()
	check(game.town == Tune.VILLAGE and game.lesson.key() == "dive" and game.level == 1, "новичок начинает с деревень")
	for i in 3:
		game.clock += 2.0
		game.lesson.did("dive")
	# рывок: подсказка следит за кнопкой
	game.air = true; game.dashes = 1; game.was_boost = true
	check(game.lesson.text() == "Отпусти кнопку!", "в полёте с зажатой кнопкой просит отпустить")
	game.was_boost = false
	check(game.lesson.text().begins_with("Теперь нажми"), "отпустил — просит нажать")
	# дома не кончаются раньше уроков и встают за экраном
	for q in game.city.cols: q.list.clear()
	for i in 60: game.lesson.step()
	var up: Array = game.city.cols.filter(func(q): return not q.list.is_empty())
	var stand := 0
	for q in up: stand += q.list.size()
	check(stand >= 45 and up.all(func(q): return absf(q.x - game.pos.x) > 600), "пока идут уроки, дома достраиваются за экраном: %d" % stand)
	check(game.lesson.slow() < 1.0, "урок рывка идёт в замедлении")
	game.lesson.since = game.clock - 30.0; game.lesson.step()
	check(game.lesson.key() == "level", "рывок не вышел — урок отпускает")
	game.lesson.at = 1
	game.lesson.did("dash")
	check(game.lesson.key() == "level", "уроки закрываются действием")
	game.gain(game.need())
	game.ask(); game.take(0)
	steps(1)
	check(game.lesson.key() == "gem", "урок про глубину")
	check(game.deep.gems.size() > 4 and game.deep.lava.is_empty(), "в деревнях есть самородки и нет вулканов")
	for i in 2:
		game.deep.gems[0].p = game.pos
		game.deep.step(0.01)
	check(game.lesson.key() == "mob", "урок про способность закрыт выбором")
	steps(1)
	check(game.foes.size() == 6, "пришли люди с вилами")
	game.hp = 1; game.wound(50, game.pos, "вилы"); steps(1)
	check(game.running and game.hp >= 20, "в деревнях не умирают")
	for k in 2:
		for f in game.foes.duplicate(): game.hurt(f, 99)
		steps(1)
	check(game.lesson.key() == "rest", "последний урок")
	game.city.gone = game.city.total
	var lvl: int = game.level
	pass_on()
	check(game.town == 0 and game.running and game.level >= lvl and not game.lesson.on, "после деревень Окраина, уровень остался")
	game.finish()
	game.hunt()
	check(game.town == 0, "второй раз деревни не показывают")

	# подгрызенный дом рушится
	fresh()
	var big: Dictionary = game.city.cols.filter(func(q): return q.was == 3)[0]
	var home: Array = game.city.cols.filter(func(q): return q.house == big.house)
	var cut: int = ceili(game.city.tall[big.house] * Tune.CITIES[0].brittle)
	for q in home:
		while cut > 0 and not q.list.is_empty():
			game.city.drop(q, 0, 0.0)
			cut -= 1
	for i in 400: game.city.step(1.0 / 60.0)
	check(home.all(func(q): return q.list.is_empty()), "подгрызенная высотка рухнула целиком")
	game.save = {"food": 0, "den": {}, "runs": 0, "bests": {}, "wins": {}, "times": {}, "set": {"sfx": 0.0, "amb": 0.0}}
	fresh()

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
	game.gain(20000)
	check(game.stage == 3 and game.size() > s0 * 2.5 and game.zoom_want() < z0 * 0.5, "четыре размера, камера отъезжает")

	# попадание отнимает здоровье, но не чаще паузы
	fresh()
	game.safe = 0.0
	var t: float = game.hp
	game.wound(10.0, game.pos); game.wound(10.0, game.pos)
	check(absf(t - game.hp - 10.0) < 0.01, "попадание отняло здоровье один раз")
	t = game.hp
	game.gain(20.0)
	check(game.hp > t, "еда лечит")

	# события
	fresh()
	check(Tune.MEALS[0] < Tune.MEALS[2], "крупному червю рывок возвращается реже")
	game.events.start("train")
	check(game.events.cars.size() == 7 and game.events.mark() != null, "поезд выехал")
	game.events.eat(game.events.cars[0])
	check(game.events.cars[0].v == 0.0, "без паровоза поезд стоит")
	game.hp = 40.0
	while not game.events.cars.is_empty(): game.events.eat(game.events.cars[0])
	check(game.events.done == 1 and game.hp >= 60.0, "целый поезд вылечил")
	game.events.start("convoy")
	var x: float = game.city.cols[10].x
	var before: float = game.city.gone
	game.events.cars[2].p = Vector2(x, game.line_at(x))
	game.events.eat(game.events.cars[2])
	check(game.city.gone > before, "цистерна рушит дома рядом")
	for i in 60 * 40: game.events.step(1.0 / 60.0)
	check(game.events.cars.is_empty() and game.events.cur.is_empty(), "колонна уехала, событие закрылось")

	# уровни и выбор
	fresh()
	game.gain(Tune.LEVEL)
	check(game.level == 2 and game.picks == 1, "набрал корма — новый уровень")
	game.ask()
	check(game.choosing and game.offer.size() == 3 and game.hud.choice.visible, "предложены три способности")
	var k0: String = game.offer[0]
	game.take(0)
	check(game.up(k0) == 1 and not game.choosing and game.picks == 0, "способность взята")
	# мест сначала четыре, остальные открываются с уровнем
	game.perks = {}
	game.level = 4
	for k in Tune.UPS.keys().slice(0, 4): game.perks[k] = 1
	check(game.perk_open("maw") and not game.perk_open("ore") and game.slots() == 4, "мест четыре, пятый орган не взять")
	game.level = 15
	check(game.perk_open("ore") and game.slots() == 5, "на 15 уровне открылось пятое место")
	check(Tune.slots(22) == 6 and Tune.slots(60) == 7, "потом шестое и седьмое")
	game.level = 4
	for i in 30:
		game.make_offer()
		if game.offer.any(func(k): return game.up(k) == 0): check(false, "при полном теле предложен новый орган " + str(game.offer))
	game.perks = {"maw": 1, "guns": 2}
	var both := true
	for i in 30:
		game.make_offer()
		both = both and game.offer.size() == 3 and game.offer.any(func(k): return game.up(k) > 0) and game.offer.any(func(k): return game.up(k) == 0)
	check(both, "пока есть места, видны и свой орган, и новый")
	# развилка: после третьего ранга, одна из двух
	game.perks = {"maw": 3}
	game.picks = 1; game.ask()
	check(game.fork_offer() and game.offer == ["gulp", "jaws"] and not game.hud.reroll.visible, "после третьего ранга развилка")
	var p0: float = game.power()
	game.take(1)
	check(game.up("jaws") == 1 and game.fork_of("maw") == "jaws" and game.power() > p0 * 1.4, "развилка выбрана и работает")
	game.make_offer()
	check(not game.fork_offer() and game.organs().size() == 1, "развилка места не занимает и второй раз не выпадает")
	# гибрид: предложен, освобождает место, сила органов остаётся
	game.perks = {"maw": 4, "jaws": 1, "belly": 4, "feast": 1, "acid": 2, "guns": 1}
	game.level = 12
	game.form.kind = "gullet"
	check(not game.perk_open("ore") and game.fuse.ready() == ["glut"], "Прорва готова, места заняты")
	check(game.fuse.hint("guns") == "" and game.fuse.hint("bombs") != "" and game.fuse.hint("tail") != "", "рецепт подсказан там, где есть напарник")
	game.picks = 1; game.ask()
	check(game.offer.has("glut") and game.offer.size() == 3, "гибрид на столе")
	var hp_was: float = game.hp_max()
	game.take(game.offer.find("glut"))
	check(game.up("glut") == 1 and game.up("maw") == 4 and game.hp_max() == hp_was, "слились, сила осталась")
	check(game.fuse.cells().size() == 3 and game.perk_open("ore") and game.fuse.ready().is_empty() and game.fuse.hint("maw") == "" and game.fuse.match_for("tail")[0] == "sting", "место освободилось, второй раз Пасть не слить")
	var mated := {}
	for h in Tune.HYBRIDS:
		for k in Tune.HYBRIDS[h].of:
			check(Tune.UPS.has(k), "гибрид из настоящих органов: " + h)
			mated[k] = true
		check(not Tune.UPS.has(h) and not Tune.FORKS.has(h) and not Tune.FORMS.has(h) and not Tune.PATHS.has(h) and game.Art.tex(Tune.HYBRIDS[h].art) != null, "имя свободно, картинка есть: " + h)
	check(mated.size() == Tune.UPS.size(), "у каждого органа есть гибрид")
	game.perks = {}
	for k in Tune.UPS:
		game.perks[k] = Tune.RANKS
		game.perks[Tune.UPS[k].fork[0]] = 1
	for h in Tune.HYBRIDS: game.perks[h] = 1
	game.picks = 3
	game.ask()
	check(not game.choosing and game.picks == 0, "когда брать нечего, игра не встаёт")
	game.form.reset()
	game.level = 2

	# форма: выбор на своём уровне, развитие позже
	fresh()
	game.level = Tune.FORM_AT - 1; game.picks = 1; game.ask()
	check(not game.form_offer(), "до срока форму не предлагают")
	game.take(0)
	game.level = Tune.FORM_AT; game.picks = 1; game.ask()
	check(game.form_offer() and game.offer.size() == 3 and not game.hud.reroll.visible, "предложены три формы")
	var r0: float = game.bite_r()
	game.take(game.offer.find("gullet"))
	check(game.form.kind == "gullet" and game.bite_r() > r0 * 1.3, "Глотка кусает шире")
	game.level = Tune.PATH_AT; game.picks = 1; game.ask()
	check(game.offer == ["abyss", "frenzy"], "форма развивается двумя путями")
	game.take(1)
	for i in Tune.FRENZY_AT: game.form.ate_floor()
	check(game.form.frenzy > 0 and game.bite_r() > r0 * 1.9, "Безумие наступило")
	game.form.path = "abyss"
	game.foes = []
	game.add_foe("mob", game.pos.x + 150, game.pos.y)
	game.air = true; game.form.pull_cd = 0.0
	game.form.step(0.01, false)
	check(game.foes.is_empty(), "Бездна втянула человека")

	fresh()
	game.form.kind = "drill"
	var hc: Dictionary = game.city.cols[2]
	var tall: int = hc.list.size()
	var whole: float = hc.list[0].hp
	game.air = false; game.pos = Vector2(hc.x, game.line_at(hc.x) + 60)
	game.form.step(0.01, false)
	check(hc.list.size() < tall or hc.list[0].hp < whole, "Бур грызёт дом из-под земли")
	game.form.take("brood")
	check(game.form.kids.size() == 2, "Выводок вылупился")
	var gone: float = game.city.gone
	for i in 900:
		game.clock += 1.0 / 60.0
		for k in game.form.kids: game.form.crawl(k, 1.0 / 60.0)
	check(game.city.gone > gone, "малыши едят дома сами")
	game.town = 1; game.enter_town()
	check(game.form.kids.size() == 2 and game.form.kids[0].p.distance_to(game.pos) < 200, "малыши переползли в новый город")

	fresh()
	game.form.kind = "ram"
	game.air = false
	for i in 90: game.form.step(1.0 / 60.0, true)
	check(game.form.charge == 1.0 and game.form.slam_power() == 4.0, "Таран накопил удар")
	game.form.dashed()
	game.safe = 0.0
	t = game.hp
	game.wound(10.0, game.pos)
	check(game.hp == t, "в рывке Таран неуязвим")
	game.form.path = "shock"
	game.later = []
	game.form.landed(500.0)
	check(game.later.size() == 8, "Обвал пустил волны")
	game.begin()
	check(game.form.kind == "" and game.form.kids.is_empty(), "новый заход — форма заново")

	# злость, орава и охотники
	fresh()
	game.wrath.step(0.01)
	check(game.wrath.anger < 0.1, "вначале город спокоен")
	game.wrath.base = 4.0
	game.city.gone = game.city.total * 0.89
	game.wrath.wave_cd = 9999.0
	game.wrath.step(0.01)
	check(game.wrath.anger > 4.0, "разрушения злят город")
	game.wrath.wave = 1
	game.wrath.send()
	check(game.wrath.count("mob") >= 10 and game.wrath.count("tank") > 0 and game.wrath.hunters.size() > 0, "пришли толпа, армия и охотники")
	game.foes = []
	var h: Dictionary = game.wrath.hunters[0]
	game.wrath.hunters = [h]
	game.pos = Vector2(3000, game.line_at(3000) + 200); game.vel = Vector2.ZERO
	game.place_body()
	h.p = game.pos + Vector2(500, 60)
	t = game.hp
	for i in 420:
		game.safe -= 1.0 / 60.0
		game.clock += 1.0 / 60.0
		game.wrath.crawl(h, 1.0 / 60.0)
	check(game.hp < t, "охотник догнал и укусил под землёй")
	game.clock += 1.0
	game.strike(h.p, 30.0, 999.0)
	check(game.wrath.hunters.is_empty() and game.killed == 1, "охотника можно съесть")
	game.wrath.pack()
	var pack_n: int = game.wrath.hunters.size()
	var pack_was: float = game.level + game.xp / game.need()
	game.hp = 50.0
	for q in game.wrath.hunters.duplicate():
		game.clock += 1.0
		game.wrath.bite(q.p, 1.0, 9999.0)
		if game.wrath.hunters.size() == 1:
			game.hp = 50.0
	check(pack_n >= Tune.PACK.n and game.wrath.hunters.is_empty(), "стая из %d съедена" % pack_n)
	check(game.hp >= 50.0 + Tune.PACK.heal and game.level + game.xp / game.need() > pack_was + 0.4, "за стаю дали уровень и здоровье")
	game.picks = 0

	# смерть и логово
	game.hp = 0.0; steps(1)
	check(not game.running and game.hud.den.visible and game.hud.den_box.visible, "здоровье вышло — логово")
	check(int(game.save.food) > 0, "часть корма сохранена")
	game.save.food = Tune.cost("bite", 0)
	check(game.buy("bite") and game.den("bite") == 1 and int(game.save.food) == 0, "мелочь куплена")
	check(not game.buy("bite"), "без корма не продаётся")
	game.load_save()
	check(game.den("bite") == 1, "покупка пережила перезагрузку")
	for k in Tune.DEN: game.save.den[k] = Tune.DEN[k].max
	var strong: float = game.power()
	game.save.den = {}
	check(strong / game.power() < 1.35, "логово даёт только мелкую прибавку")

	# условия городов: Матка, уровень, время
	fresh()
	game.perks = {"maw": 2}
	game.form.kind = "ram"
	game.mass = 1000.0
	game.city.gone = game.city.total * 3.0
	steps(1)
	check(game.moving <= 0 and not game.passed, "съеденный город не кончается")
	game.town_time = Tune.BOSS_AT
	game.picks = 0
	steps(1)
	check(game.boss.on and game.boss.title() == "Матка охотников", "к сроку вылезла Матка")
	game.boss.sore = 0.0; game.boss.hp = game.boss.top * 0.501
	game.boss.mode = "tired"
	game.boss.bite(game.boss.segs[-1], 5.0, 9999.0)
	check(game.boss.mad and game.boss.hp < game.boss.top * 0.49, "выдохшуюся Матку кусаем вдвое глубже, она в ярости")
	game.boss.mode = "rush"; game.boss.next()
	check(game.boss.mode == "mark", "в ярости бросается второй раз")
	game.boss.mode = "rush"; game.boss.next()
	check(game.boss.mode == "tired", "и только потом выдыхается")
	game.wrath.hunters = []; game.foes = []; game.wrath.champ_cd = 0.0
	game.wrath.step(0.01)
	check(not game.wrath.champ().is_empty(), "вожак приходит и при Матке")
	game.wrath.hunters = []; game.foes = []
	game.boss.sore = 0.0; game.boss.hp = 1.0
	game.boss.bite(game.boss.segs[-1], 5.0, 10.0)
	steps(1)
	check(game.running and game.moving > 0 and game.passed and int(game.save.wins["0"]) == 1, "Матка мертва — условие выполнено")
	game.tally.floors = 812; game.tally.fell = 14
	for i in 200:
		if not game.resting: steps(1)
	check(game.resting, "экран итогов открыт")
	game.stay()
	game.picks = 0
	steps(5)
	check(game.town == 0 and game.running and not game.resting and game.moving <= 0, "можно остаться в пройденном городе")
	game.rest()
	var ev := InputEventKey.new()
	ev.keycode = KEY_ENTER
	ev.pressed = true
	game._unhandled_key_input(ev)
	check(game.resting, "экран итогов не пролистывается случайным нажатием")
	game.hud.recap.wait = 0.0
	game._unhandled_key_input(ev)
	check(not game.resting and game.town == 1 and game.map.sand and game.up("maw") == 2 and game.form.kind == "ram", "Enter ведёт в порт, способности с собой")
	check(game.port_open() and not game.open(2), "открыт только следующий город")
	game.tally.level = 35; game.level = 40; game.picks = 0
	steps(1)
	check(not game.passed, "приполз с 35 уровнем — порт просит больше сорока")
	game.level = 45; game.picks = 0
	steps(1)
	check(game.passed, "порт пускает дальше через десять уровней")
	game.travel(2)
	game.town_time = 599.0; game.picks = 0; steps(1)
	check(not game.passed and game.gate_have() == 599, "кристальный квартал ждёт 10 минут")
	game.town_time = 600.5; steps(1)
	check(game.passed, "продержался — пройден")
	game.finish()
	game.hunt()
	check(game.city_offer() and game.offer.size() == 4 and not game.running and game.hud.choice.visible, "в логове выбор из открытых городов")
	game.take(1)
	check(game.town == 1 and game.running and game.picks == Tune.HEAD_START[1], "начал с порта, часть уровней дана")
	game.town_time = 230.0
	check(game.wrath.late() == 0.0, "первые минуты порт злится как раньше")
	game.town_time = 480.0
	check(game.wrath.late() >= 3.0, "с пятой минуты порт звереет")
	game.wrath.anger = 16.0
	var firm: float = game.wrath.wall()
	game.wrath.anger = 16.0 - game.wrath.late(); game.town_time = 0.0
	check(is_equal_approx(firm, game.wrath.wall()), "дома порта от этого не крепче")
	game.wrath.anger = 16.0; game.town_time = 480.0
	var left_late: float = game.wrath.late()
	game.travel(2)
	check(is_equal_approx(game.wrath.anger, Tune.ANGER_START[2] + (16.0 - left_late) * Tune.ANGER_KEEP), "лишняя злость порта осталась в порту")
	game.travel(1)
	game.town_time = 0.0

	# город отстраивается
	fresh()
	var plot: Dictionary = game.city.plots[-1]
	for q in game.city.cols:
		if q.house == plot.house: q.list.clear()
	game.city.left = 10
	var kept: int = game.city.cols.size()
	for i in 1500:
		game.clock += 1.0 / 60.0
		game.city.rebuild(1.0 / 60.0)
	check(game.city.cols.filter(func(q): return q.house == plot.house).all(func(q): return not q.list.is_empty()) and game.city.cols.size() == kept, "съеденный дом отстроили")

	# глубина: лакуны, самородки, жители, вулканы
	game.begin()
	game.tide.left = 9999.0
	check(game.deep.caves.size() >= 8 and game.deep.lava.size() >= 4 and game.deep.beasts.size() > 10, "внизу лакуны, вулканы и жители")
	var cave: Dictionary = game.deep.caves[1]
	check(game.cell(int(cave.p.x / game.C), int(cave.p.y / game.C)) == 0, "лакуна пустая внутри")
	var guard: Dictionary = game.deep.beasts.filter(func(q): return q.k == "guard")[0]
	game.deep.beasts = [guard]
	game.pos = guard.p + Vector2(-150, 0); game.vel = Vector2.ZERO; game.air = false
	game.trail = []
	for i in 60: game.trail.append(game.pos - Vector2(i * 12, 0))
	game.place_body()
	game.hp = 100.0
	for i in 400:
		game.safe -= 1.0 / 60.0
		game.clock += 1.0 / 60.0
		game.deep.crawl(guard, 1.0 / 60.0)
	check(game.hp < 100.0 and guard.mode != "sleep", "сторож проснулся и укусил")
	# после укуса сторож стоит оглушённый
	guard.mode = "hunt"; guard.cd = 0.0; guard.mt = 9.0; guard.p = game.segs[2]; game.safe = 0.0
	game.deep.crawl(guard, 1.0 / 60.0)
	check(guard.mode == "rest", "укусив, сторож отдыхает")
	guard.cd = 0.0; game.safe = 0.0
	var spared: float = game.hp
	for i in 60: game.deep.crawl(guard, 1.0 / 60.0)
	check(game.hp == spared and guard.mode == "rest", "пока отдыхает, не кусает")
	# Бур с полной Бронёй не бессмертен, а цена уровня растёт без скачков
	var kind_was: String = game.form.kind
	var perks_was: Dictionary = game.perks.duplicate()
	game.form.kind = "drill"; game.perks = {"armor": Tune.RANKS}; game.shell = false; game.air = false; game.safe = 0.0; game.hp = 100.0
	game.wound(10.0, game.pos, "проба")
	check((100.0 - game.hp) / (10.0 * game.wrath.hard()) >= 0.55, "Бур с Бронёй получает не меньше 55%% урона: %.2f" % ((100.0 - game.hp) / (10.0 * game.wrath.hard())))
	game.form.kind = kind_was; game.perks = perks_was
	var lvl_was: int = game.level
	var cost := 0.0
	var smooth := true
	for i in range(1, 60):
		game.level = i
		smooth = smooth and game.need() > cost and (i < 11 or game.need() < cost * 1.2)
		cost = game.need()
	check(smooth, "цена уровня растёт ровно")
	game.level = lvl_was
	game.clock += 1.0
	game.deep.bite(guard.p, 20.0, 9999.0)
	check(game.deep.beasts.is_empty() and game.deep.slain == 1 and game.deep.raided == 1, "сторожа можно съесть, лакуна разорена")
	var was: int = game.level
	var coc: Dictionary = game.deep.gems.filter(func(q): return q.k == "cocoon")[0]
	game.deep.gems = [coc]
	coc.p = game.pos
	game.deep.step(0.01)
	check(game.level == was + 1, "кокон даёт уровень: %d → %d" % [was, game.level])
	var vol: Dictionary = game.deep.lava[0]
	game.pos = vol.p; game.safe = 0.0; game.deep.burn_cd = 0.0; game.hp = 100.0
	game.deep.boil(vol, 0.01)
	check(game.hp < 100.0 and game.hurt_by == "вулканы", "вулкан жжёт")

	# налёт и толчок
	game.tide.left = 0.0; game.tide.step(0.01)
	check(game.tide.phase == "raid", "налёт начался")
	game.pos = Vector2(3000, game.line_at(3000) - 40); game.air = true; game.place_body()
	game.hp = 100.0; game.safe = 0.0
	game.tide.land({"k": "shell", "p": Vector2(3000, game.line_at(3000)), "r": 85.0})
	check(game.hp < 100.0, "снаряд бьёт того, кто наверху")
	game.pos = Vector2(3000, game.line_at(3000) + 500); game.air = false
	game.trail = [game.pos]
	for i in 60: game.trail.append(game.pos + Vector2(-i * 12, 0))
	game.place_body()
	game.hp = 100.0; game.safe = 0.0
	game.tide.land({"k": "shell", "p": Vector2(3000, game.line_at(3000)), "r": 85.0})
	check(game.hp == 100.0, "внизу снаряды не достают")
	game.tide.turn(); game.tide.turn()
	check(game.tide.phase == "swarm", "за налётом рой")
	game.foes = []
	game.tide.bee()
	var bee: Dictionary = game.foes[0]
	var bee_x: float = bee.p.x
	game.shots = []; bee.cd = 0.0
	game.step_foes(0.1)
	check(bee.p.x != bee_x and game.shots.is_empty(), "дрон роя летит и не стреляет")
	game.air = true; game.dashes = 0
	game.hurt(bee, 999.0)
	check(game.dashes == 1, "дрон роя вернул рывок")
	# обычная машина рывок не дарит, а идёт в счёт
	var at_was: Vector2 = game.pos
	var anger_was: float = game.wrath.anger
	var aim_was = game.aim_override
	var boost_was = game.boost_override
	game.stage = 3; game.leaps = 6; game.dashes = 0; game.meals = 0
	game.add_foe("drone", game.pos.x, 0.0)
	game.hurt(game.foes[-1], 999.0)
	check(game.dashes == 0 and game.meals == Tune.FOE_MEAL, "сбитый дрон только приближает рывок")
	# в долгом полёте рывок слабеет
	game.boss.on = false
	game.aim_override = Vector2(game.pos.x + 900, game.line_at(game.pos.x) - 900)
	var dash := func(done: int) -> float:
		game.pos.y = game.line_at(game.pos.x) - 300; game.vel = Vector2(50, 0)
		game.air = true; game.leaps = done; game.dashes = 1; game.was_boost = false; game.boost_override = true
		game.move(0.001)
		return game.vel.length()
	check(dash.call(Tune.WEAK.from + 6) < dash.call(1) * 0.7, "двенадцатый рывок подряд слабее")
	# высоко в небе находят дроны, внизу — нет
	game.foes = []; game.boost_override = false
	game.wrath.anger = 10.0; game.wrath.high = 0.0
	game.pos.y = game.line_at(game.pos.x) - Tune.SKY.from + 100
	for i in 300: game.wrath.watch_sky(1.0 / 60.0)
	check(game.foes.is_empty(), "на обычной высоте перехватчиков нет")
	game.pos.y = game.line_at(game.pos.x) - Tune.SKY.from - 200; game.vel = Vector2(600, 0)
	for i in 240: game.wrath.watch_sky(1.0 / 60.0)
	check(game.foes.size() == 3 and game.foes.all(func(f): return f.has("sky")), "засиделся в небе — поднялись дроны")
	var was_far: float = game.foes[0].p.distance_to(game.pos)
	game.step_foes(0.5)
	check(game.foes[0].p.distance_to(game.pos) < was_far, "и догоняют")
	game.foes = []; game.shots = []; game.wrath.high = 0.0; game.leaps = 0; game.meals = 0; game.stage = 0; game.vel = Vector2.ZERO
	game.pos = at_was; game.wrath.anger = anger_was; game.aim_override = aim_was; game.boost_override = boost_was; game.place_body()
	game.air = false
	game.tide.turn(); game.tide.turn()
	check(game.tide.phase == "quake" and game.tide.soft() < 1.0, "в толчок дома держатся хуже")
	game.tide.land({"k": "crack", "p": game.pos, "r": 42.0})
	check(game.hp < 100.0, "трещина бьёт того, кто внизу")
	game.tide.turn(); game.tide.turn()
	check(game.tide.phase == "vein" and game.tide.gold().size() > 6 and game.tide.goal() != null, "жила легла")
	game.deep.gems = game.deep.gems.filter(func(q): return not q.has("vein"))
	var before_xp: float = game.level + game.xp / game.need()
	game.tide.step(0.01)
	check(game.tide.phase == "" and game.level + game.xp / game.need() > before_xp + 0.2, "целая жила дала опыт")
	game.tide.turn(); game.tide.turn()
	var twice := false
	for i in 40:
		var was_p: String = game.tide.last
		if game.tide.phase != "": game.tide.turn()
		game.tide.turn()
		twice = twice or was_p == game.tide.last
	check(not twice, "повороты не повторяются подряд")

	# вожаки
	for who in Tune.CHAMPS:
		fresh()
		game.perks = {"maw": 2, "guns": 5, "rockets": 1}
		game.picks = 0
		game.wrath.call_champ(who)
		var boss_q: Dictionary = game.wrath.champ()
		check(boss_q.champ == who and boss_q.hp > 10, "вожак пришёл: " + who)
		check(game.hud.aims.cards().any(func(q): return q.h == "ВОЖАК"), "вожак на панели")
		game.wrath.send()
		check(not game.wrath.champ().is_empty(), "вожак не теряется")
		game.clock += 1.0
		for i in 26:
			game.clock += 1.0
			if i == 20: check(not game.wrath.champ().is_empty(), "вожак держит двадцать ударов")
			if who == "alpha": game.wrath.bite(boss_q.p, 5.0, 9999.0)
			else: game.hurt(boss_q, 9999.0)
		check(game.wrath.champ().is_empty() and game.prize == 1 and game.picks == 1, "вожак съеден, есть редкий выбор")
		game.ask()
		check(game.offer.size() == 3 and game.offer.has("maw"), "редкий выбор: своё на столе")
		game.take(game.offer.find("maw"))
		check(game.up("maw") == 4 and game.prize == 0 and game.picks == 1, "плюс два ранга, дальше развилка")
		game.ask()
		check(game.fork_offer(), "развилка сразу")
		game.take(0)
		check(game.picks == 0 and not game.choosing, "выбор закончен")
	# следующий город ждёт с порога
	fresh()
	game.clock = 600.0; game.level = 43; game.goals.done = 20
	game.wrath.anger = 20.0
	game.travel(1)
	check(game.wrath.chase and absf(game.wrath.anger - 15.0) < 0.01 and game.wrath.grown() == 1.0 and game.goals.done == 20, "порт встречает злым, задания не мельчают")
	var walls: float = game.wrath.wall()
	game.wrath.reset(1.0 + 20.0 * Tune.ANGER_KEEP_WALL)
	check(absf(walls - game.wrath.wall()) < 0.01, "дома от этого не крепче")
	game.wrath.reset(1.0, 20.0)
	game.wrath.step(Tune.CHASE.champ + 0.1)
	check(not game.wrath.champ().is_empty(), "вожак приходит в первую минуту")
	fresh(1)
	check(not game.wrath.chase and game.wrath.pack_cd == Tune.PACK.first, "из логова порт начинается спокойно")
	game.level = 50
	var pay: float = game.need()
	game.level = 51
	check(absf(game.need() / pay - Tune.LEVEL_TOP_K) < 0.001, "поздние уровни почти не дорожают")

	# удар снизу: дома шире, людей ближе и слабее
	fresh()
	game.perks = {"slam": 5, "fault": 1}
	game.foes = []
	game.pos.y = game.line_at(game.pos.x)
	var near_r: float = 46.0 * game.size()
	game.add_foe("tank", game.pos.x + near_r, game.pos.y)
	game.add_foe("tank", game.pos.x + near_r * 2.6, game.pos.y)
	for f in game.foes: f.hp = 99999.0
	game.leave_ground(false)
	check(game.foes[0].hp < 99999.0 and game.foes[1].hp == 99999.0, "дальний танк удар снизу не достал")
	check(game.later.size() == 6 and game.later[0].foe < game.later[0].r, "волны Разлома людей достают ближе")

	# Матка: предупреждение, охотники уходят, удары злость усиливает только до предела
	fresh()
	game.town_time = Tune.BOSS_AT - 5.0
	steps(1)
	check(game.boss.warned == 1 and not game.boss.on, "о Матке предупредили заранее")
	for i in 9: game.wrath.hatch(game.pos.x + 900)
	game.wrath.champ_cd = 1.0
	game.town_time = Tune.BOSS_AT
	game.picks = 0
	steps(1)
	check(game.boss.on and game.wrath.hunters.is_empty() and game.wrath.champ_cd > 30.0, "перед Маткой охотники ушли, вожак не сразу")
	game.boss.mode = "hunt"
	for i in 12:
		game.boss.mode = "hunt"
		game.boss.next()
	check(game.wrath.hunters.size() <= Tune.DUEL.pack, "Матка зовёт не больше двух охотников")
	game.wrath.anger = 25.0
	check(game.wrath.hard() > 5.0 and game.boss.hard() == Tune.DUEL.hard, "злость усиливает Матку до предела")
	game.hp = game.hp_max(); game.safe = 0.0; game.shell = false; game.form.kind = ""
	game.wound(Tune.BOSS.rush, game.pos, game.boss.title())
	check(game.hp > game.hp_max() * 0.7, "бросок Матки снимает меньше трети здоровья")
	check(game.safe > Tune.SAFE.from and game.safe <= Tune.SAFE.most, "после тяжёлого удара пауза длиннее")

	# с четвёртой минуты стаи и вожаки крепче
	fresh()
	game.town_time = Tune.GROWN.at
	game.wrath.pack()
	var small: int = game.wrath.hunters.size()
	check(not game.wrath.hunters[0].has("cap"), "до срока стая обычная")
	game.wrath.hunters = []
	game.town_time = Tune.GROWN.at + Tune.GROWN.time
	game.wrath.pack()
	check(game.wrath.hunters.size() == small + Tune.GROWN.n, "подросшая стая больше")
	var wolf: Dictionary = game.wrath.hunters[0]
	game.wrath.hunters = [wolf]
	for i in 6:
		game.clock += 1.0
		game.wrath.bite(wolf.p, 1.0, 9999.0)
		if i == 2: check(game.wrath.hunters.size() == 1, "её охотник держит три удара")
	check(game.wrath.hunters.is_empty(), "и всё-таки съеден")
	game.wrath.call_champ("alpha")
	check(game.wrath.champ().cap < Tune.CHAMP.cap and game.wrath.champ().bite > 1.5, "вожак тоже подрос")
	fresh()
	game.wrath.call_champ("tank")
	game.clock += Tune.CHAMP.stay + 1.0
	game.wrath.step(0.01)
	check(game.wrath.champ().is_empty() and game.prize == 0, "вожак ушёл, если тянуть")

	# цели чередуются: верх, низ
	fresh()
	game.goals.next()
	check(game.goals.key == "floors", "первая цель наверху")
	game.tally.floors += 60
	game.goals.step(0.01)
	check(game.goals.done == 1 and game.goals.key == "", "цель засчитана")
	game.goals.next()
	check(game.goals.key == "gems" and game.goals.mark() != null, "вторая цель внизу, стрелка ведёт")
	var row := []
	for upper in [true, false]:
		for i in 12: row.append(game.goals.draw(upper))
	check(range(1, 24).all(func(i): return row[i] != row[i - 1]), "задания не повторяются подряд")
	game.goals.done = 20
	game.goals.pace = {"floors": 5.0, "fell": 0.01, "folk": 99.0}
	check(game.goals.amount("floors") == 100 and game.goals.amount("fell") == 2 and game.goals.amount("folk") == 145, "задание по темпу игрока")
	game.goals.pace.dash = 0.05
	check(game.goals.amount("dash") == 3, "меньше трёх рывков не просит")
	game.goals.done = 5; game.goals.passed = 0; game.goals.key = ""
	game.goals.next()
	var stuck: String = game.goals.key
	check(not game.goals.LIST[stuck].up, "очередь задания внизу")
	game.goals.age = Tune.GOAL.stale
	game.goals.step(0.01)
	check(game.goals.key == "" and game.goals.done == 5 and game.goals.passed == 1, "зависшее задание сменилось")
	game.goals.next()
	check(game.goals.LIST[game.goals.key].up, "после него — наверху")
	game.goals.have = game.goals.want; game.goals.age = 99.0; game.goals.step(0.01)
	fresh()
	game.goals.next()
	game.tally.floors += 60
	game.goals.step(0.01)
	game.goals.next()
	var shown: Array = game.hud.aims.cards()
	check(shown.size() == 2 and shown[0].t == Tune.CITIES[0].gate.t and shown[1].n == "0 / 4", "панель: главная цель и задание")
	game.cam.position = game.pos - Vector2(600, -300) / game.cam.zoom.x
	game.hud.aims.low = 260.0
	for i in 30: game.hud.aims.tick(0.02)
	check(game.hud.aims.pane.modulate.a < 0.5, "панель бледнеет, когда червь под ней")
	game.goals.have = game.goals.want
	game.goals.step(0.01)
	check(game.hud.aims.cards()[1].h == "ЗАДАНИЕ ВЫПОЛНЕНО", "панель хвалит за выполненное")
	game.wrath.pack()
	check(game.hud.aims.cards().any(func(q): return q.pic == "hunter"), "стая видна на панели")
	for k in game.goals.LIST:
		check(game.Art.tex(game.hud.aims.PICS[k]) != null, "у задания есть картинка: " + k)
	for i in Tune.CITIES.size():
		fresh(i)
		check(game.hud.aims.main().t != "", "главная цель есть: " + Tune.CITIES[i].n)

	# Кристальный квартал: звенящий этаж рушит дом
	fresh(2)
	var house: int = game.city.cols[0].house
	var tall2: Array = game.city.cols.filter(func(q): return q.house == house)
	for q in tall2:
		for i in range(q.list.size() - 1, -1, -1):
			if q.list[i].bell:
				game.city.drop(q, i, 1.0)
				break
	for i in 240: game.city.step(1.0 / 60.0)
	check(tall2.all(func(q): return q.list.is_empty()), "звенящий этаж обрушил весь дом")
	var bells := {}
	for q in game.city.cols:
		for b in q.list:
			if b.bell: bells[q.house] = true
	check(bells.size() == game.city.houses - 1, "в каждом доме есть звенящий этаж")

	# Пепельная крепость: броня и гейзер
	fresh(3)
	var ac: Dictionary = game.city.cols.filter(func(q): return q.list.size() >= 6)[0]
	check(ac.list[0].armor and not ac.list[-1].armor, "низ дома в броне")
	var ah: float = ac.list[0].hp
	game.city.bite(Vector2(ac.x, ac.list[0].y - 12), 4.0, 0.1, 1.0, 0.0)
	check(absf(ah - ac.list[0].hp - 0.1 * Tune.ARMOR / game.wrath.wall()) < 0.001, "броня держит удар")
	while not ac.list[-1].armor: game.city.drop(ac, ac.list.size() - 1, 0.0)
	game.city.bite(Vector2(ac.x, ac.list[-1].y - 12), 4.0, 0.01, 1.0, 0.0)
	check(ac.list.is_empty() or not ac.list[0].armor, "без верха броня лопнула")
	check(game.vents.list.size() >= 8, "гейзеры на месте")
	var vent: Dictionary = game.vents.list[3]
	game.pos = Vector2(vent.x, game.line_at(vent.x) + 90); game.air = false; game.vel = Vector2.ZERO
	vent.off = 5.0 - fmod(game.clock, 6.0)
	game.vents.step(0.01)
	check(game.air and game.vel.y < -800, "гейзер подбросил")

	# Столица: щит, генераторы, дворец, Царь-червь
	fresh(Tune.CAPITAL)
	check(game.city.gens() == 3 and game.city.palace > 60, "три генератора и дворец")
	for q in game.city.cols:
		if q.was == 4 and q.x < 2500:
			while not q.list.is_empty(): game.city.drop(q, 0, 0.0)
	check(game.city.gens() == 2, "один генератор съеден")
	for i in int(Tune.GEN_REST) + 20:
		game.clock += 1.0
		game.city.rebuild(1.0)
	check(game.city.gens() == 3, "генератор починили, пока остальные целы")
	var pc: Dictionary = game.city.cols.filter(func(q): return q.was == 5)[5]
	var ph: float = pc.list[0].hp
	game.city.bite(Vector2(pc.x, pc.list[0].y - 12), 4.0, 5.0, 1.0, 0.0)
	check(pc.list[0].hp == ph, "щит не пускает к дворцу")
	for q in game.city.cols:
		while q.was == 4 and not q.list.is_empty(): game.city.drop(q, 0, 0.0)
	check(game.city.gens() == 0, "генераторы съедены")
	game.city.bite(Vector2(pc.x, pc.list[0].y - 12), 4.0, 1.0, 1.0, 0.0)
	check(pc.list[0].hp < ph, "без щита дворец поддаётся")
	for q in game.city.cols:
		while q.was == 5 and not q.list.is_empty() and game.city.palace_gone() < 0.61: game.city.drop(q, 0, 0.0)
	steps(1)
	check(game.boss.on and game.running, "из-под дворца вылез Царь-червь")
	var bh: float = game.boss.hp
	game.boss.sore = 0.0
	game.boss.segs[-1] = game.boss.p + Vector2(0, 700)
	game.boss.bite(game.boss.segs[-1], 5.0, 10.0)
	check(absf(bh - game.boss.hp - 10.0) < 0.01, "хвост уязвим")
	game.boss.sore = 0.0
	bh = game.boss.hp
	game.boss.bite(game.boss.segs[-1], 5.0, 99999.0)
	check(bh - game.boss.hp < game.boss.top * 0.005, "за один укус босса не съесть")
	game.boss.sore = 0.0
	game.boss.hp = 1.0
	game.boss.bite(game.boss.segs[-1], 5.0, 10.0)
	steps(1)
	check(not game.running and game.won_now and int(game.save.wins["4"]) >= 1, "Царь-червь мёртв — финал")

	# дерево
	var seen := {}
	var arts := true
	for k in Tune.UPS:
		check(Tune.UPS[k].fork.size() == 2, "у органа две развилки: " + k)
		for f in Tune.UPS[k].fork:
			seen[f] = true
	for k in Tune.UPS.keys() + Tune.FORKS.keys():
		arts = arts and game.Art.tex(Tune.organ(k).art) != null
		check(not Tune.FORMS.has(k) and not Tune.PATHS.has(k), "имя свободно: " + k)
	check(seen.size() == Tune.FORKS.size() and seen.has_all(Tune.FORKS.keys()) and arts, "каждая развилка у одного органа, картинки на месте: %d" % seen.size())
	# песчаный порт: подрытый дом сползает и остаётся в песке, под землёй грызётся легко
	fresh(1)
	game.picks = 0
	check(game.map.sand and game.WW == 7200, "порт выбран, карта вдвое шире")
	c = game.city.cols[8]
	var line: float = game.line_at(c.x)
	for i in 5: game.city.step(1.0 / 60.0)
	check(absf(c.list[0].y - line) < 6, "нетронутый дом стоит")
	game.carve(Vector2(c.x, line + 40), 9)
	for i in 90: game.city.step(1.0 / 60.0)
	check(c.list[0].y > line + 50, "подрытый дом сполз в нору")
	var deep: float = c.list[0].y
	game.clock += 20.0
	game.heal()
	game.city.wake(0, 9999)
	for i in 30: game.city.step(1.0 / 60.0)
	check(absf(c.list[0].y - deep) < 6, "после затягивания этаж остался в песке")
	var hp: float = c.list[0].hp
	game.city.bite(Vector2(c.x, deep - 12), 5.0, 0.1, 1.0, 0.1)
	check(absf(hp - c.list[0].hp - 0.1 * Tune.SOFT / game.wrath.wall()) < 0.01, "под землёй этаж мягкий")
	game.events.start("ship")
	check(game.events.cars.size() == 5, "корабль вышел")

	# новые развилки делают то, что обещают
	fresh()
	game.picks = 0
	game.perks = {"roar": 3, "fear": 1}
	game.add_foe("tank", game.pos.x + 60, 0.0)
	game.foes[-1].p.y = game.pos.y
	game.foes[-1].hp = 9999.0
	game.foes[-1].cd = 0.1
	game.shots = [{"p": game.pos + Vector2(80, 0), "v": Vector2.ZERO, "l": 3.0, "d": 5.0, "mine": false, "by": "танки"}]
	game.roar_cd = 0.0
	game.step_roar(0.01)
	check(game.shots.is_empty() and game.foes[-1].cd >= 3.0 and game.roar_cd > 5.0, "Ужас сбил снаряд и напугал танк")
	game.perks = {"leap": 4}
	check(game.dash_max() == 3, "Крылья на четвёртом ранге дают второй лишний рывок")
	game.perks = {"spikes": 3, "quill": 1}
	game.later = []; game.safe = 0.0; game.shell = false; game.quill_cd = 0.0
	game.wound(5.0, game.pos)
	check(game.later.size() == 1, "Дикобраз ответил взрывом")
	game.perks = {"acid": 3, "melt": 1}
	var tower: Dictionary = game.city.cols.filter(func(q): return q.list.size() >= 3)[0]
	tower.list[1].hp = 0.01
	tower.list[1].acid = 9.0
	var above: Dictionary = tower.list[2]
	game.city.melt(tower, 1, tower.list[1], 0.1)
	check(above.acid > 5.0, "Разъедание перешло на соседа")
	game.perks = {"bombs": 3, "huge": 1}
	game.shots = []; game.bomb_cd = 0.0
	for i in game.segs.size(): game.segs[i] = Vector2(500, game.line_at(500) - 200)
	game.drop_bombs(0.01)
	check(game.shots.size() == 1 and game.shots[0].boom > 90.0 and game.bomb_cd > 1.0, "Фугас редкий и огромный")

	# гибриды делают то, что обещают
	fresh()
	game.picks = 0
	game.perks = {"rebirth": 1}
	game.hp = 5.0; game.safe = 0.0; game.shell = false
	game.wound(500.0, game.pos)
	check(absf(game.hp - game.hp_max() / 3.0) < 0.1, "Второе дыхание спасло")
	game.safe = 0.0
	game.wound(500.0, game.pos)
	check(game.hp <= 0, "но не дважды подряд")
	game.perks = {"plates": 1}; game.hp = 50.0; game.safe = 0.0
	for i in 5: game.fuse.gem()
	game.wound(10.0, game.pos)
	check(game.fuse.plates == Tune.PLATES - 1 and game.hp == 50.0, "пластина приняла удар")
	game.perks = {"glut": 1}; game.fuse.eaten = 0
	for i in Tune.GLUT.every: game.fuse.ate()
	check(game.hp > 50.0, "Прорва лечит")
	game.perks = {"dragon": 1, "salvo": 1}; game.later = []; game.shots = []
	game.fuse.roared(100.0)
	check(game.later.size() == 5 and game.shots.size() == 10, "Дракон жжёт, Канонада стреляет")
	game.perks = {"volcano": 1, "wave": 1}; game.later = []; game.shots = []
	game.pos.x = 3000.0
	game.fuse.breached()
	check(game.later.size() == 12 and game.shots.size() == 6, "Вулкан и Землетрясение на вылете")
	game.perks = {"flood": 1}
	var wet: Dictionary = game.city.cols.filter(func(q): return q.list.size() >= 4)[0]
	wet.list[3].hp = 9999.0
	game.smash(Vector2(wet.x, wet.list[3].y), 30.0, 0.1)
	check(wet.list[3].acid > 0, "Кислотный дождь облил дом")
	game.perks = {"sting": 1}; game.shots = []; game.fuse.sting = 0.0
	for i in game.segs.size(): game.segs[i] = Vector2(wet.x - 90, wet.list[3].y)
	game.fuse.step(0.01)
	check(game.shots.size() == 1, "Скорпион выстрелил")
	game.perks = {"magnet": 1}
	game.pos = Vector2(3000, game.line_at(3000) + 500)
	game.deep.beasts = []; game.deep.gems = [{"p": game.pos + Vector2(420, 0), "k": "ore", "cave": {}}]
	game.deep.step(0.1)
	check(game.deep.gems[0].p.x < game.pos.x + 400, "Магнит тянет самородок издалека")
	game.perks = {"swift": 1}; game.air = true; game.leaps = 0; game.dashes = 1; game.was_boost = false
	game.pos = Vector2(3000, game.line_at(3000) - 700)
	game.aim_override = game.pos + Vector2(300, -100); game.boost_override = true
	game.move(0.01)
	check(game.dashes == 1 and game.leaps == 1, "первый рывок Стрижа бесплатный")
	game.was_boost = false
	game.move(0.01)
	check(game.dashes == 0, "второй уже нет")
	game.boost_override = false; game.aim_override = Vector2.ZERO

	# все способности и злой город разом, полминуты без сбоев
	fresh(1)
	for k in Tune.UPS: game.perks[k] = Tune.RANKS
	for k in Tune.FORKS: game.perks[k] = 1
	for k in Tune.HYBRIDS: game.perks[k] = 1
	game.fuse.reset()
	game.hp = game.hp_max()
	game.shell = true
	game.safe = 0.0
	t = game.hp
	game.wound(10.0, game.pos)
	check(game.hp == t and not game.shell, "панцирь съел первое попадание")
	game.safe = 0.0
	game.wound(10.0, game.pos)
	check(game.rage > 0, "после попадания червь злится")
	game.wrath.base = 6.0
	game.wrath.wave_cd = 0.0
	game.events.next_t = 0.0
	for i in 1800:
		if i % 40 == 0:
			game.aim_override = Vector2(clampf(game.pos.x + randf_range(-500, 700), 100, 7000), game.line_at(game.pos.x) + randf_range(-400, 260))
			game.hp = maxf(game.hp, 60.0)
		game.boost_override = i % 40 < 30
		steps(1)
		if i % 300 == 0:
			var f2: String = Tune.FORMS.keys()[i / 300 % 3]
			game.form.kind = f2
			game.form.path = ""
			game.form.take(Tune.FORMS[f2].paths[i / 900])
	check(game.clock > 25 or not game.running, "полный набор и все формы не ломают заход")
	game.running = false
	game.hud.show_den()

	# старое сохранение
	var f := FileAccess.open(game.SAVE, FileAccess.WRITE)
	f.store_string('{"best":0.9,"won":1,"food":438,"runs":6,"mute":1,"ups":{"teeth":4}}')
	f.close()
	game.save = {"food": 0, "den": {}, "runs": 0, "bests": {}, "wins": {}, "times": {}, "set": {"sfx": 0.0, "amb": 0.0}}
	game.load_save()
	check(game.port_open() and int(game.save.food) == 438 and not game.save.has("ups"), "старое сохранение подхвачено")
	check(game.opt("sfx") == 0.0 and not game.save.has("mute"), "выключенный звук перенёсся в настройки")

	# меню, настройки, новая игра
	game.set_opt("shake", 0)
	game.hud.menu.open_main()
	check(game.hud.menu.play.visible, "с сохранением есть «Продолжить»")
	game.hud.menu.ask_new()
	check(game.hud.menu.sure.visible and int(game.save.food) == 438, "перед сбросом спрашивает")
	game.hud.menu.back()
	check(game.hud.menu.main.visible and int(game.save.runs) == 6, "отказ ничего не стирает")
	game.hud.menu.ask_new()
	game.hud.menu.start_new()
	check(int(game.save.food) == 0 and not game.port_open() and game.opt("shake") == 0, "новая игра стёрла прогресс, настройки целы")
	check(FileAccess.file_exists("user://hungry_old.json"), "прежнее сохранение отложено")
	game.begin()
	game.paused = true
	game.hud.show_pause(true)
	game.hud.menu.open_opts(true)
	game.hud.menu.back()
	check(game.hud.pause.visible and not game.hud.menu.visible and game.running, "из настроек вернулся в паузу")
	game.finish()
	for size in [Vector2i(960, 540), Vector2i(1024, 768), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
		root.size = size
		await process_frame
		await process_frame
		var view := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1)
		check(view.encloses(game.hud.go.get_global_rect()) and view.encloses(game.hud.title.get_global_rect()) and view.encloses(game.hud.den_box.get_global_rect()), "логово помещается: %s" % size)
		for pg in [game.hud.menu.main, game.hud.menu.opts, game.hud.menu.sure]:
			game.hud.menu.open_main()
			game.hud.menu.show_page(pg)
			await process_frame
			await process_frame
			var fits: bool = pg.size.is_equal_approx(root.get_visible_rect().size)
			for c2 in pg.get_child(0).get_children() + [game.hud.pause.get_child(0).get_child(0)]:
				fits = fits and view.encloses(c2.get_global_rect())
			check(fits, "страница меню помещается: %s" % size)
		game.begin()
		game.picks = 1
		game.ask()
		await process_frame
		await process_frame
		game.level = Tune.FORM_AT
		game.ask()
		await process_frame
		await process_frame
		var form_fits: bool = view.encloses(game.hud.choice_row.get_global_rect())
		game.rest()
		await process_frame
		await process_frame
		check(game.hud.recap.size.distance_to(view.size) < 4 and view.encloses(game.hud.recap.body.get_global_rect()), "экран итогов помещается: %s" % view.size)
		game.resting = false
		game.hud.recap.visible = false
		game.save.wins = {"0": 1, "1": 1, "2": 1, "3": 1}
		game.ask_city()
		await process_frame
		await process_frame
		check(form_fits and view.encloses(game.hud.choice_row.get_global_rect()) and view.encloses(game.hud.choice_title.get_global_rect()), "выбор формы помещается: %s" % size)
		game.finish()
	print("Готово, ошибок: %d" % bad)
	quit(1 if bad else 0)
