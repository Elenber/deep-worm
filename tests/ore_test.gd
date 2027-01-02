extends SceneTree
## Руда, Магнит, Большой магнит и города по одному за заход.
## godot --headless --path . -s tests/ore_test.gd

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

func fresh(town := 0) -> void:
	game.boost_override = false
	game.aim_override = Vector2(game.pos.x + 4000, 5000)
	game.begin(town)
	game.foes = []
	game.folk = []
	game.ore.list = []

func piece(p: Vector2, n := 10.0) -> Dictionary:
	var q := {"p": p, "v": Vector2.ZERO, "n": n, "t": 1.0, "rest": true}
	game.ore.list.append(q)
	return q

func run() -> void:
	await process_frame
	await process_frame
	game.set_process(false)
	game.save = {"food": 0, "den": {}, "runs": 3, "bests": {}, "wins": {}, "times": {}, "set": {"sfx": 0.0, "amb": 0.0}}

	# ---------- откуда берётся ----------
	fresh()
	var unit: float = game.need() * Kit.ORE.unit
	game.ore.earn(game.pos + Vector2(0, -400), unit * 2.2, true)
	check(game.ore.list.size() == 2 and game.xp == 0.0, "убил оружием: вся руда отлетела, опыта пока нет")
	check(absf(game.ore.worth() - unit * 2.2) < 0.01, "и ничего не потерялось")
	game.ore.list = []
	game.maws.chewing = true
	game.ore.earn(game.pos, 100.0, true)
	game.maws.chewing = false
	check(absf(game.ore.got - 100.0 * Kit.ORE.bite) < 0.01 and absf(game.ore.worth() - 100.0 * (1.0 - Kit.ORE.bite)) < 0.01, "съел пастью: часть сразу, остальное в сторону")
	var was: Vector2 = game.ore.list[0].p
	for i in 60: game.ore.fly(game.ore.list[0], 1.0 / 60.0)
	check(game.ore.list[0].p.distance_to(was) > 30, "кусок отлетает")
	fresh()
	game.ore.list = []
	for i in Kit.ORE.most + 60:
		game.ore.throw(Vector2(500 + i * 20, 900), 1.0)
	check(game.ore.list.size() == Kit.ORE.most and absf(game.ore.worth() - Kit.ORE.most - 60) < 0.01, "лишние куски слипаются, руда цела")

	# ---------- магнит ----------
	fresh()
	var near: float = game.ore.radius() - game.ore.grab_r()
	check(near > 5.0 and near < 30.0, "без Магнита автосбор на один кристалл: %.0f" % near)
	game.deep.gems = []
	for k in ["ore", "heart", "core", "cocoon"]:
		game.deep.gems.append({"p": game.pos + Vector2(0, game.ore.grab_r() + 50), "k": k, "cave": {}, "vein": true})
	var spot: Vector2 = game.deep.gems[0].p
	game.ore.rush = 2.0
	game.deep.step(0.05)
	check(game.deep.gems.all(func(q): return q.p == spot), "Большой магнит не трогает ни самородки, ни коконы")
	game.ore.rush = 0.0
	game.perks.lode = 1
	game.deep.step(0.05)
	check(game.deep.gems.size() == 4 and game.deep.gems.all(func(q): return q.p != spot and q.p == game.deep.gems[0].p), "Магнит тянет всё одинаково")
	game.perks.erase("lode")
	game.deep.gems = []
	var far := piece(game.pos + Vector2(0, game.ore.grab_r() + 60))
	game.ore.step(0.1)
	check(far.p.distance_to(game.pos) > game.ore.grab_r() + 59, "лежит и ждёт")
	var xp: float = game.xp
	piece(game.pos)
	game.ore.step(0.016)
	check(game.xp > xp and game.ore.list.size() == 1, "в упор проглочена")
	var wide: Array = []
	for n in [1, 2, 3]:
		game.perks.lode = n
		wide.append(game.ore.radius())
	check(wide[0] > game.ore.grab_r() + 60 and wide[1] > wide[0] and wide[2] > wide[1], "Магнит тянет дальше с каждым рангом: %s" % [wide.map(func(x): return roundi(x))])
	for i in 60: game.ore.step(1.0 / 60.0)
	check(not game.ore.list.any(func(q): return is_same(q, far)), "сквозь землю притянул")
	var cells := 0
	for i in 400:
		var at: Vector2 = Vector2(randf_range(3000, 9000), randf_range(1200, 1900))
		cells = game.mine(at, 3)
		if cells > 0:
			check(game.mine(at, 3) == 0 and game.solid(at), "жила отдаёт руду, порода цела")
			break
	check(cells > 0, "жилы нашлись")

	# ---------- Большой магнит ----------
	fresh()
	game.ore.find_cd = 0.0
	game.ore.step(0.016)
	check(game.ore.find != null, "Большой магнит появился")
	for i in 30: piece(Vector2(300 + i * 450, 1000))
	game.ore.find = game.pos
	game.ore.step(0.016)
	check(game.ore.find == null and game.ore.rush > 3.0, "съел — руда полетела")
	for i in 240: game.ore.step(1.0 / 60.0)
	check(game.ore.list.is_empty(), "собрана вся руда города")

	# ---------- скорость роста ----------
	fresh()
	game.learn(30.0)
	check(absf(game.xp - 20.0) < 0.1, "уровни в полтора раза медленнее")

	# ---------- города ----------
	check(game.open(0) and not game.open(1) and not game.open(2), "сначала открыта одна Окраина")
	fresh()
	check(game.boss_at() == 900.0 and game.map.gate.k == "boss", "босс на 15-й минуте")
	game.boss.wake(game.pos.x + 900)
	game.boss.on = false
	game.boss.dead = true
	game.boss.slain = 1
	game.step(0.016)
	check(game.win_t > 0 and game.running and game.ore.list.size() > 0, "Матка мертва: руда слетается")
	for i in 240:
		if game.running: game.step(1.0 / 60.0)
	check(not game.running and game.won_now and not game.resting, "победа заканчивает заход")
	check(game.open(1) and game.goal_town() == 1 and game.news == Tune.CITIES[1].n, "открылся Порт и уже выбран")
	check(int(game.save.food) > 0, "руда осталась в логове: %d" % int(game.save.food))
	game.hunt()
	check(game.town == 1 and game.level == 1 and game.mass < 1.0, "Порт начинается с первого уровня")
	check(game.map.hp == Kit.TOWNS[1].hp and game.map.gate.k == "boss" and game.wrath.anger < 1.0, "и под такого червя")
	check(Tune.CITIES[1].hp == 2.0, "прежние числа не тронуты")
	game.level = 60
	game.finish()
	check(not game.open(2), "уровнем Квартал не открыть")
	for t in range(1, 4):
		fresh(t)
		game.boss.wake(game.pos.x + 900)
		game.boss.die()
		game.step(0.016)
		for i in 240:
			if game.running: game.step(1.0 / 60.0)
		check(game.won_now and game.open(t + 1) and (t == 3 or not game.open(t + 2)) and game.news == Tune.CITIES[t + 1].n, "%s: убит %s, открыт только следующий город" % [Kit.TOWNS[t].short, game.boss.title()])
	game.save.town = 0
	check(game.goal_town() == 0, "можно вернуться в Окраину")
	fresh(4)
	game.town_time = 901.0
	game.step(0.016)
	check(game.boss.on, "в Столице Царь-червь выходит сам")
	game.finish()
	check(game.hud.nest.town_box.get_child_count() == 10 and game.hud.nest.go_say.text.contains("→"), "в логове города и понятная кнопка: " + game.hud.nest.go_say.text)
	print("Готово, ошибок: %d" % bad)
	quit(bad)
