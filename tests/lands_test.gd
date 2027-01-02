extends SceneTree
## Новые города и секретные уровни: правила, боссы, враги, условия открытия, новые вещи.
## godot --headless --path . -s tests/lands_test.gd

const Kit := preload("res://scripts/hungry/kit.gd")
const Tune := preload("res://scripts/hungry/tune.gd")
var game
var bad := 0

func check(ok: bool, t: String) -> void:
	print(("  ок  " if ok else "ОШИБКА ") + t)
	bad += int(not ok)

func _initialize() -> void:
	game = (load("res://scenes/hungry.tscn") as PackedScene).instantiate()
	root.add_child(game)
	run()

func fresh(town := 0, worm := "gulper") -> void:
	game.save.worm = worm
	game.boost_override = false
	game.begin(town)
	game.aim_override = game.pos + Vector2(4000, 0)
	game.wrath.wave_cd = 999.0
	game.wrath.champ_cd = 999.0
	game.wrath.pack_cd = 999.0

func steps(n: int) -> void:
	for i in n:
		game.hp = game.hp_max()
		if game.picks > 0: game.picks = 0
		game.step(1.0 / 60.0)

func tank(p: Vector2, hp := 1000.0) -> Dictionary:
	game.add_foe("tank", p.x, p.y)
	var f: Dictionary = game.foes[-1]
	f.hp = hp; f.max = hp; f.cd = 999.0
	return f

func run() -> void:
	await process_frame
	await process_frame
	game.set_process(false)
	game.save = {"food": 0, "den": {}, "meta": {}, "runs": 3, "bests": {}, "wins": {}, "times": {}, "kit": {}, "set": {"sfx": 0.0, "amb": 0.0}}
	for k in Kit.locked(): game.save.kit[k] = 1

	# ---------- цепочка ----------
	check(Kit.LINE.size() == 10 and Kit.SECRETS.size() == 6, "десять городов и шесть секретных")
	for i in range(1, 10):
		game.save.wins = {}
		for k in i - 1: game.save.wins[str(Kit.LINE[k])] = 1
		var shut: bool = not game.open(Kit.LINE[i])
		game.save.wins[str(Kit.LINE[i - 1])] = 1
		check(shut and game.open(Kit.LINE[i]), "%s открывает только босс города «%s»" % [Kit.TOWNS[Kit.LINE[i]].short, Kit.TOWNS[Kit.LINE[i - 1]].short])
	check(game.goal_town() == 10, "дальше всех открыт Вулкан")
	check(not game.open(15), "Все боссы закрыты, пока не убит последний")
	game.save.wins["10"] = 1
	check(game.open(15), "десять побед открывают Всех боссов")
	check(not game.open(11) and not game.open(12) and not game.open(13) and not game.open(14) and not game.open(16), "остальные секретные закрыты")
	game.save.stat = {"under": 300.0, "train": 50.0, "evos": 6.0}
	game.save.relic = {}
	for k in Kit.RELICS: game.save.relic[k] = 1
	check(game.open(11) and game.open(12) and game.open(13) and game.open(14) and not game.open(16), "условия открывают Глубину, Депо, Ночь и Великана; Бесконечный ждёт тяжёлого режима")
	game.save.relic = {}

	# ---------- правила ----------
	for t in Kit.LINE.slice(5) + Kit.SECRETS:
		fresh(t)
		steps(240)
		check(game.running and game.map.n == Tune.CITIES[t].n and game.hud.aims.main().t != "", "%s живёт: %s" % [game.map.n, game.hud.aims.main().t])
	fresh(6)
	var house: int = game.city.cols[3].house
	game.lands.sinking[house] = true
	var c: Dictionary = game.city.cols.filter(func(q): return q.house == house)[0]
	var was: int = c.list.size()
	var xp: float = game.ore.got
	for i in 600: game.lands.bog(1.0 / 60.0); game.city.step(1.0 / 60.0)
	check(c.list.size() < was, "Болото: дом тонет, %d → %d этажей" % [was, c.list.size()])
	fresh(7)
	var plot: Dictionary = game.city.cols.filter(func(q): return q.list.size() > 4)[0]
	game.lands.breach(Vector2(plot.x, game.line_at(plot.x)))
	for i in 400: game.city.step(1.0 / 60.0)
	check(plot.list.is_empty() and game.save.stat.get("crack@7", 0) == 1, "Ледник: удар снизу расколол квартал")
	check(game.lands.grip() < 4.0, "и на льду заносит")
	fresh(8)
	check(not game.solid(Vector2(5000, game.line_at(5000) + 300)), "Метро: туннели прорыты")
	game.pos.y = 20.0
	game.lands.step(0.016)
	check(game.pos.y >= 149, "выше потолка не взлететь")
	game.lands.trains = []
	game.lands.send_train()
	var tr: Dictionary = game.lands.trains[0]
	tr.wait = 0.0
	var at: Vector2 = game.lands.car_at(tr, 0)
	for i in tr.cars.size():
		game.lands.bite(game.lands.car_at(tr, i), 30.0, 999.0)
		game.clock += 0.3
	check(game.lands.trains.is_empty() and game.save.stat.get("rail@8", 0) == 1, "поезд в туннеле съедобен")
	fresh(8)
	game.lands.step(0.016)
	game.town_time = 200.0
	game.lands.step(0.016)
	check(game.save.stat.under >= 200.0, "время без вылетов считается")
	game.air = true
	game.lands.step(0.016)
	check(not game.lands.dry, "вылетел — счёт кончился")
	fresh(9)
	check(game.lands.heaps.size() == Kit.LANDS.dump.n, "Свалка: кучи на местах")
	var q0: Dictionary = game.lands.heaps[0]
	game.ore.list = []
	game.lands.bite(game.lands.heap_at(q0), 20.0, 999.0)
	check(q0.hp <= 0 and game.ore.worth() > 0, "куча рассыпалась рудой: %d" % game.ore.worth())
	fresh(10)
	game.lands.lava(0.6)
	var low: float = game.lands.hot_y
	game.town_time = 600.0
	game.lands.lava(0.6)
	check(game.lands.hot_y < low - 400, "Вулкан: лава поднимается, %d → %d" % [low, game.lands.hot_y])
	check(game.deep.gems.all(func(w): return w.p.y < game.lands.hot_y + 21), "и сжигает глубину")
	fresh(11)
	game.hp = 100.0
	game.town_time = 400.0
	game.safe = 0.0
	game.pos.y = game.line_at(game.pos.x) - 200
	for i in 60: game.lands.abyss(1.0 / 60.0)
	check(game.hp < 100.0, "Глубина: наверху жжёт")
	fresh(12)
	check(game.lands.rails() and game.city.cols.size() < 260, "Депо: домов мало, поезда ходят")
	fresh(14)
	var fat: float = game.mass
	check(fat > 20000, "Великан начинает огромным")
	for i in 600: game.lands.thin(1.0 / 60.0)
	check(game.mass < fat * 0.95, "и худеет")
	game.mass = 800.0
	game.agony.used = true
	game.lands.thin(0.016)
	check(not game.running and game.hurt_by == "голод", "исхудал — конец")

	# ---------- боссы ----------
	for t in Kit.LINE.slice(5):
		fresh(t)
		game.town_time = 900.1
		game.step(0.016)
		check(game.boss.on and game.boss.kind == Kit.TOWNS[t].boss, "%s: вышел %s" % [Kit.TOWNS[t].short, game.boss.title()])
		var seen := {}
		for i in 1500:
			steps(1)
			seen[game.boss.mode] = true
			if not game.boss.on: break
		check((seen.size() > 1 or t == 9) and game.boss.state() != "", "двигается и меняет повадки: %s" % [seen.keys()])
		fresh(t)
		game.boss.wake(game.pos.x + 300)
		game.boss.mode = "tired"; game.boss.t = 99.0
		for i in 60: game.boss.step(1.0 / 60.0)
		var hp: float = game.boss.hp
		game.boss.sore = 0.0
		game.boss.bite(game.boss.weak(), 30.0, 999.0)
		var open: float = hp - game.boss.hp
		game.boss.mode = "hunt"; game.boss.sore = 0.0
		hp = game.boss.hp
		game.boss.bite(game.boss.p + Vector2(0, -40), 30.0, 999.0)
		check(open > 0 and open > (hp - game.boss.hp) * 4.0, "открытого грызть в разы выгоднее")
	fresh(7)
	game.boss.wake(game.pos.x)
	for i in 200:
		game.pos = game.boss.p + Vector2(0, 80)
		game.boss.step(1.0 / 60.0)
	check(game.boss.mode == "tired", "Мамонт проваливается, если подточить лёд")
	fresh(8)
	game.boss.wake(game.pos.x + 300)
	var cars: int = game.boss.cars()
	game.boss.hp = game.boss.top * 0.5
	check(game.boss.cars() < cars, "Бронепоезд теряет вагоны")
	fresh(9)
	game.boss.wake(game.pos.x + 300)
	for q in game.boss.parts_on.duplicate():
		q.hp = 0.1; game.boss.sore = 0.0
		game.boss.bite(game.boss.where(q), 5.0, 1.0)
	steps(5)
	check(game.boss.mode == "tired", "без хлама Старьёвщик падает")

	# ---------- боссы подряд ----------
	fresh(15)
	check(game.level == Kit.LANDS.arena.start and game.picks == game.level, "арена начинается с готовой сборки")
	var order: Array = []
	for n in 10:
		game.town_time = game.boss_at() + 0.1
		steps(2)
		if game.boss.on: order.append(game.boss.kind)
		game.boss.die()
		game.hp = game.hp_max()
		game.step(0.016)
	check(order == Kit.PARADE, "все десять вышли по порядку")
	check(game.win_t > 0, "и после десятого победа")
	fresh(16)
	for n in 3:
		game.town_time = game.boss_at() + 0.1
		steps(2)
		check(game.boss.on, "Бесконечный город: босс %d, %s" % [n + 1, game.boss.title()])
		game.boss.die()
		game.hp = game.hp_max()
		game.step(0.016)
	check(game.running and game.win_t <= 0 and game.lands.stout() > 1.5, "конца нет, и боссы крепнут")

	# ---------- враги ----------
	for t in Kit.LINE.slice(5):
		fresh(t)
		game.foes = []
		game.wrath.hunters = []
		game.wrath.anger = 5.0
		game.wrath.own_foe(1.0)
		var k: String = Kit.TOWNS[t].foe
		var all: Array = game.foes + game.wrath.hunters
		check(all.any(func(f): return f.get("sort", "") == k), "%s: %s" % [Kit.TOWNS[t].short, Kit.SORTS[k].n])
		if Kit.SORTS[k].base != "hunter": game.shoot_sort(game.foes[-1], game.pos)
		steps(120)
	fresh(9)
	game.foes = []
	game.wrath.anger = 5.0
	game.wrath.own_foe(1.0)
	var thief: Dictionary = game.foes[-1]
	game.foes = [thief]
	game.ore.list = [{"p": thief.p + Vector2(60, -10), "v": Vector2.ZERO, "n": 50.0, "t": 5.0, "rest": true}]
	for i in 60: game.lands.thieves(1.0 / 60.0)
	check(thief.get("loot", 0.0) == 50.0 and game.ore.list.is_empty(), "Магнит украл руду")
	game.hurt(thief, 999.0)
	check(game.ore.worth() > 50.0, "съел вора — вернулась с прибавкой")

	# ---------- новые вещи ----------
	fresh(0, "sala")
	var cold: float = game.power()
	game.maws.chewing = true
	for i in 300: game.maws.ate("home")
	game.maws.chewing = false
	check(game.power() > cold * 1.4, "Саламандра разогрелась: урон ×%.2f" % (game.power() / cold))
	game.safe = 0.0
	game.wound(1.0, game.pos, "проверка")
	check(game.maws.ember < 0.3, "удар остудил")
	fresh(0, "pixel")
	var n0: int = game.want_segs()
	for i in Kit.SNAKE.ore * 3: game.maws.bit()
	check(game.want_segs() == n0 + 3, "Пиксель растёт от руды")
	game.safe = 0.0
	game.wound(1.0, game.pos, "проверка")
	check(game.want_segs() == n0, "удар оторвал хвост")
	fresh(0)
	game.perks = {"vent": 5}
	var foe := tank(Vector2(game.pos.x + 60, game.line_at(game.pos.x + 60)))
	game.foes = [foe]
	game.arms.more.jet_cd = 0.0
	for i in 60: game.arms.more.vents(1.0 / 60.0)
	check(foe.hp < 1000.0, "Жерло бьёт из-под земли")
	game.arms.evo = {"vent": true}
	game.arms.more.jet_cd = 0.0
	game.arms.more.vents(0.016)
	check(game.arms.more.jets.size() >= 8, "Извержение бежит по улице")
	game.perks = {"thorn": 1}
	game.save.relic = {"fourth": 1, "melt": 1}
	fresh(0)
	game.picks = 1
	game.ask()
	check(game.offer.size() == 4, "Третий глаз: четыре карточки")
	var got: float = game.ore.got
	game.melt()
	check(game.ore.got > got and not game.choosing and game.picks == 0, "Переплавка: уровень сдан за руду")
	check(Kit.LINE.map(func(t): return game.hud.nest.things(t).size()) == [7, 5, 4, 4, 3, 2, 2, 1, 1, 1], "новых вещей всё меньше: %s" % [Kit.LINE.map(func(t): return game.hud.nest.things(t).size())])
	game.finish()
	game.hud.nest.show_tab(0)
	for i in 2:
		game.hud.nest.page = i
		game.hud.nest.fill_hunt()
		check(game.hud.nest.town_box.get_child_count() == [10, 6][i], "страница городов %d" % (i + 1))

	# ---------- тяжёлый режим ----------
	game.save.wins = {}
	game.save.hard = {}
	game.save.want_hard = true
	fresh(0)
	check(not game.hard, "пока босс жив, тяжёлого режима нет")
	var calm: Array = [game.pace(), game.boss_at(), game.boss.hold(), game.wrath.tough()]
	game.ore.got = 100000.0
	var pay: int = game.pay()
	game.save.wins = {"0": 1}
	fresh(0)
	check(game.hard, "босс убит — режим включился")
	check(game.pace() > calm[0] and game.boss_at() < calm[1] and game.boss.hold() > calm[2] and game.wrath.tough() > calm[3], "червь быстрее, босс раньше и крепче, враги живучее")
	game.ore.got = 100000.0
	check(absf(game.pay() / float(pay) - Kit.HARD.pay) < 0.05, "руда в логове дороже: %d против %d" % [game.pay(), pay])
	game.town_time = 300.0
	game.wrath.step(0.001)
	var wild: float = game.wrath.anger
	game.hard = false
	game.wrath.step(0.001)
	check(wild > game.wrath.anger + 0.5, "злость растёт быстрее: %.1f против %.1f" % [wild, game.wrath.anger])
	fresh(1)
	check(not game.hard, "в городе с живым боссом — обычный заход")
	fresh(int(Kit.SECRETS[0]))
	check(not game.hard, "в секретных уровнях тяжёлого режима нет")
	fresh(0)
	game.town_time = 700.0
	game.finish(true)
	check(game.hard_won(0) and game.best(0, true) == 700.0 and game.best(0) != 700.0, "победа и время записаны отдельно")
	var end_id: int = Kit.SECRETS.filter(func(i): return Kit.TOWNS[i].secret.k == "hard")[0]
	for i in Kit.LINE: game.save.wins[str(i)] = 1
	for i in Kit.LINE.slice(1, 9): game.save.hard[str(i)] = 1
	check(not game.open(end_id), "девять из десяти: Бесконечный закрыт")
	fresh(Kit.LINE[9])
	game.triumph()
	check(game.news == Tune.CITIES[end_id].n, "последняя победа объявляет Бесконечный город")
	game.finish(true)
	check(game.open(end_id) and game.goal_town() == end_id, "и открывает его")
	game.hud.nest.show_tab(0)
	check(not game.hud.nest.hard_b.visible, "для секретного переключателя нет")
	game.save.town = 0
	game.hud.nest.fill_hunt()
	check(game.hud.nest.hard_b.visible and game.hud.nest.go_say.text.contains("тяжёлый"), "для Окраины есть, и на кнопке видно")
	game.hud.nest.hard_b.pressed.emit()
	check(not game.want_hard(0), "выключается")
	print("Готово, ошибок: %d" % bad)
	quit(bad)
