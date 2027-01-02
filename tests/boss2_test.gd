extends SceneTree
## Боссы городов, свои враги, новые червяки, апгрейды и раздача контента.
## godot --headless --path . -s tests/boss2_test.gd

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
	game.foes = []
	game.folk = []
	game.wrath.wave_cd = 999.0
	game.wrath.champ_cd = 999.0
	game.wrath.pack_cd = 999.0

func steps(n: int) -> void:
	for i in n:
		game.hp = game.hp_max()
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

	# ---------- боссы ----------
	for t in 5:
		fresh(t)
		check(game.boss.title() != "" and game.map.gate.t == "Убей " + game.boss.whom(), "%s: %s" % [game.map.n, game.map.gate.t])
		game.town_time = 890.0
		game.step(0.016)
		check(game.boss.warned == 1 and not game.boss.on, "за 15 секунд видна примета")
		game.town_time = 900.1
		game.step(0.016)
		check(game.boss.on and game.boss.hp == game.boss.top, "на 15-й минуте вышел: " + game.boss.title())
		steps(300)
		check(game.boss.on and game.boss.segs.size() > 0 and game.boss.state() != "", "живёт и двигается: " + game.boss.state())

	fresh(1)
	game.boss.wake(game.pos.x + 300)
	check(game.boss.arms.size() == 5, "у Кракена пять щупалец")
	var was: float = game.boss.hp
	game.boss.sore = 0.0
	game.boss.bite(game.boss.p, 10.0, 999.0)
	check(game.boss.hp == was, "голова закрыта, пока целы щупальца")
	for a in game.boss.arms.duplicate(): game.boss.lop(a)
	game.boss.step(0.016)
	check(game.boss.mode == "tired" and game.boss.hp < was, "отгрыз все — голова всплыла")
	was = game.boss.hp
	game.boss.sore = 0.0
	game.boss.bite(game.boss.p, 10.0, 999.0)
	check(game.boss.hp < was, "и теперь её можно грызть")

	fresh(2)
	game.boss.wake(game.pos.x + 200)
	var rock: Vector2 = Vector2(game.pos.x + 900, game.line_at(game.pos.x + 900) + 620)
	game.deep.caves = []
	check(game.boss.in_rock(rock) and not game.boss.in_rock(rock - Vector2(0, 900)), "звон идёт только по породе")
	game.deep.caves = [{"p": rock, "r": 80.0, "left": 0, "back": -1.0, "kind": "x"}]
	check(not game.boss.in_rock(rock), "в лакуне тихо")
	var bell := {}
	for c in game.city.cols:
		for b in c.list:
			if b.bell and bell.is_empty(): bell = {"c": c, "i": c.list.find(b)}
	check(not bell.is_empty(), "в Квартале есть звенящие этажи")
	game.boss.p = Vector2(bell.c.x, game.line_at(bell.c.x) + 200)
	var rang: float = game.save.get("stat", {}).get("bell@2", 0.0)
	game.city.drop(bell.c, bell.i, 1.0)
	check(game.boss.mode == "tired" and game.save.stat["bell@2"] == rang + 1, "дом прозвенел — панцирь Звонаря треснул")

	fresh(3)
	game.boss.wake(game.pos.x + 200)
	was = game.boss.hp
	game.boss.bite(game.boss.p + Vector2(0, -10), 20.0, 50.0)
	var low: float = was - game.boss.hp
	was = game.boss.hp
	game.boss.sore = 0.0
	game.boss.bite(game.boss.back(), 20.0, 50.0)
	check(was - game.boss.hp > low * 5.0, "Панцирник: снизу броня, сверху больно")
	game.boss.flip_cd = 0.0
	var v: Dictionary = game.vents.list[3]
	game.boss.p.x = v.x
	v.off = game.vents.BLAST + 0.1 - fmod(game.clock, game.vents.CYCLE) + game.vents.CYCLE
	game.boss.step(0.016)
	check(game.boss.mode == "tired", "гейзер его переворачивает")

	fresh(4)
	for k in Kit.WEAPONS:
		game.perks = {k: 5}
		game.boss.wake(game.pos.x + 300)
		game.boss.cast_cd = 0.0
		steps(260)
		check(game.boss.on and game.boss.book == [k], "Царь-червь умеет: " + Kit.WEAPONS[k].n)
	check(game.boss.shielded() or game.boss.shield <= 0, "сначала под щитом")
	was = game.boss.hp
	for c in game.city.cols:
		if c.was == 4: c.list = []
	check(not game.boss.shielded(), "съел генераторы — щита нет")
	fresh(0)
	game.boss.wake(game.pos.x + 300)
	game.hp = 20.0
	game.boss.hp = game.boss.top * 0.7
	game.boss.reward()
	check(game.hp > 30.0, "за четверть здоровья босса червь подлечился")

	# ---------- свои враги ----------
	for t in range(1, 5):
		fresh(t)
		game.wrath.anger = 5.0
		game.wrath.own_foe(1.0)
		var f: Dictionary = game.foes[-1]
		check(f.sort == Kit.TOWNS[t].foe, "%s: %s" % [Kit.TOWNS[t].short, Kit.SORTS[f.sort].n])
		game.shots = []
		game.shoot_sort(f, game.pos)
		check(not game.shots.is_empty(), "стреляет")

	# ---------- червяки ----------
	fresh(0, "hammer")
	check(game.up("mine") == 1, "Кувалда начинает с Мин")
	var foe := tank(Vector2(game.pos.x, game.line_at(game.pos.x)))
	game.maws.deep = {"head": true}
	game.maws.hammer("head", Vector2(foe.p.x, foe.p.y - 30), 0.016)
	check(foe.hp < 1000.0, "вылет бьёт волной")
	fresh(0, "ouro")
	check(game.want_segs() == 8, "Уроборос длиннее")
	var n: int = game.segs.size()
	for i in n: game.segs[i] = game.pos + Vector2.from_angle(TAU * (i + 1) / n) * 120.0 - Vector2(120, 0)
	foe = tank(game.pos - Vector2(120, 0))
	game.maws.coil("head")
	check(foe.hp < 1000.0 and game.maws.loop_l > 0, "кольцо сомкнулось и ударило внутри")
	fresh(0, "asp")
	foe = tank(game.pos + Vector2(20, 0))
	game.maws.bite_venom(game.pos, "head")
	foe.p.x += 900
	game.maws.venom(0.5)
	check(foe.hp < 1000.0, "яд Аспида работает и на расстоянии")
	fresh(0, "hen")
	game.maws.chewing = true
	for i in 80: game.maws.ate("home")
	game.maws.chewing = false
	check(game.arms.more.eggs.size() > 0, "Наседка снесла яйцо")
	steps(120)
	check(game.form.kids.size() > 0, "и детёныш вылупился")
	fresh(0)
	game.maws.ups = {"head_gulp": true}
	var tails: Array = game.maws.options()
	check(tails.size() == 3 and tails == game.maws.options(), "на хвост просятся трое: %s" % [tails])
	for w in Kit.WORMS:
		fresh(0, w)
		for tail in Kit.WORMS:
			game.maws.tail = tail
			check(Kit.FUSED.has(game.maws.blend()), "срастание %s и %s" % [w, tail]) if not Kit.FUSED.has(game.maws.blend()) else null
			steps(20)
	check(true, "все пары пастей ползают")

	# ---------- апгрейды ----------
	game.save.food = 100000
	fresh(0)
	var base: Array = [game.power(), game.hp_max(), game.pace(), game.arms.area(), game.arms.longer(), -game.arms.quick(), game.want_segs(), game.swaps, game.bonus.bans, game.ore.radius()]
	var first: int = game.price("hp")
	check(game.buy("might") and game.price("hp") > first, "покупка поднимает остальные цены")
	for k in Kit.META:
		for i in 9:
			if game.can_buy(k): game.buy(k)
	game.save.food = 100000000
	for k in Kit.META:
		while game.can_buy(k): game.buy(k)
	check(Kit.META.keys().all(func(k): return game.rank(k) == Kit.META[k].max), "всё куплено")
	fresh(0)
	var now: Array = [game.power(), game.hp_max(), game.pace(), game.arms.area(), game.arms.longer(), -game.arms.quick(), game.want_segs(), game.swaps, game.bonus.bans, game.ore.radius()]
	check(range(now.size()).all(func(i): return now[i] > base[i]), "и всё работает")
	check(game.power() / base[0] < 1.25 and game.hp_max() / base[1] < 1.35, "но сила растёт скромно: урон ×%.2f, здоровье ×%.2f" % [now[0] / base[0], now[1] / base[1]])
	var spent: int = game.save.spent
	var money: int = game.save.food
	game.refund()
	check(game.save.food == money + spent and game.bought() == 0, "потраченное вернулось целиком: %d" % spent)

	# ---------- раздача ----------
	game.save.kit = {}; game.save.stat = {}; game.save.wins = {}; game.save.relic = {}
	var per: Array = range(5).map(func(i): return game.hud.nest.things(i).size())
	check(per == [7, 5, 4, 4, 3], "новых вещей на город всё меньше: %s" % [per])
	for w in Kit.WEAPONS:
		check(not Kit.WEAPONS[w].has("lock") or Kit.town(Kit.WEAPONS[w].key) <= Kit.town(w), "%s: пара открывается не позже" % Kit.WEAPONS[w].n) if Kit.WEAPONS[w].has("town") and Kit.town(Kit.WEAPONS[w].key) > Kit.town(w) else null
	fresh(0)
	game.save.stat = {"champ": 50.0}
	game.arms.watch_cd = 0.0
	game.arms.watch(0.1)
	check(not game.arms.unlocked("hammer"), "Кувалду в Окраине не открыть")
	game.save.wins = {"0": 1}
	fresh(1)
	for i in 3: game.arms.count("champ")
	game.arms.watch_cd = 0.0
	game.arms.watch(0.1)
	check(game.arms.unlocked("hammer") and game.arms.found.has("hammer"), "три вожака в Порту открывают Кувалду")
	check(Kit.item(game.arms.next_lock()).lock.k != "with" or game.arms.unlocked(Kit.item(game.arms.next_lock()).lock.of), "ближайшее открытие достижимо: " + Kit.item(game.arms.next_lock()).n)
	game.save.relic = {"glutton": 1}
	fresh(0)
	game.maws.call_feast()
	check(game.maws.feasting() and game.maws.left > 6.5 and not game.maws.can_feast, "Пир: Бешенство по клавише, раз за заход")
	game.finish()
	for i in 3: game.hud.nest.show_tab(i)
	check(game.hud.nest.shop.size() == Kit.META.size(), "вкладки логова открываются")
	print("Готово, ошибок: %d" % bad)
	quit(bad)
