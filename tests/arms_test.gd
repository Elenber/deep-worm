extends SceneTree
## Проверка большого города: ширина, рост, оружие, хлам, эволюции, открытие хлама, индикация урона.
## godot --headless --path . -s tests/arms_test.gd

const Tune := preload("res://scripts/hungry/tune.gd")
const Kit := preload("res://scripts/hungry/kit.gd")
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

## Пустой город: никто не мешает и сам червь ничего, кроме проверяемого, не носит.
func fresh(kit := {}) -> void:
	game.begin(0)
	game.perks = kit.duplicate()
	game.arms.new_town()
	game.foes = []
	game.folk = []
	game.wrath.wave_cd = 9999.0
	game.wrath.pack_cd = 9999.0
	game.wrath.champ_cd = 9999.0
	game.events.next_t = 9999.0
	game.tide.left = 9999.0
	game.goals.key = ""
	game.goals.rest = 9999.0
	game.deep.lava = []
	game.deep.beasts = []
	game.deep.gems = []

func steps(n: int) -> void:
	for i in n:
		if game.running:
			game.step(1.0 / 60.0)

## Червь ползёт вправо на этой глубине.
func crawl(deep: float, n: int) -> void:
	for i in n:
		game.aim_override = Vector2(game.pos.x + 400, game.line_at(game.pos.x) + deep)
		steps(1)

func hunter(p: Vector2, hp := 1000.0) -> Dictionary:
	game.wrath.hatch(p.x)
	var h: Dictionary = game.wrath.hunters[-1]
	h.p = p
	h.hp = hp
	h.max = hp
	h.cd = 9999.0
	for i in h.segs.size():
		h.segs[i] = p
	return h

func run() -> void:
	await process_frame
	await process_frame
	game.set_process(false)
	game.save = {"food": 0, "den": {}, "runs": 3, "bests": {}, "wins": {}, "times": {}, "set": {"sfx": 0.0, "amb": 0.0}}
	game.boost_override = false
	game.aim_override = Vector2(9000, 900)

	# город и старт
	check(not Kit.CLASSIC and not game.classic, "по умолчанию новая игра")
	game.hunt()
	check(game.town == 0 and not game.lesson.on, "без Деревень: сразу Окраина")
	check(game.WW == 14400 and game.right() == 14400.0, "город вдвое шире")
	check(absf(game.pos.x - 7200) < 50, "червь начинает посередине")
	var xs: Array = game.city.cols.map(func(c): return c.x)
	check(xs.max() > 13000 and xs.max() < 14300 and xs.min() < 400, "дома стоят от края до края: %d–%d" % [xs.min(), xs.max()])
	check(game.perks == {"thorn": 1}, "Живоглот начинает с Шипов")
	for t in range(1, 5):
		game.town = t
		game.enter_town()
		check(game.city.cols.all(func(c): return c.x < game.right() - 30), "%s помещается на карту" % game.map.n)
	check(game.right() == 7200.0 and game.city.gens() == 3, "Столица прежней ширины, генераторов три")

	# рост
	fresh({"thorn": 1})
	var long: Array = []
	for m in [0.0, 1500.0, 7000.0, 28000.0, 200000.0]:
		game.mass = m
		long.append(game.want_segs())
	check(long == [6, 9, 12, 19, 24], "длина растёт медленно: %s" % [long])

	# выбор
	var seen := {}
	fresh({"thorn": 1})
	for i in 300:
		game.picks = 1
		game.make_offer()
		for k in game.offer:
			seen[k] = true
		if game.offer.size() != 3 or game.offer[0] == game.offer[1] or game.offer[1] == game.offer[2] or game.offer[0] == game.offer[2]:
			check(false, "три разные карточки: %s" % [game.offer])
			break
	check(seen.has("tongue") and seen.has("weight") and seen.has("thorn"), "предлагает и новое, и рост своего")
	check(not seen.has("turbine") and not seen.has("till"), "закрытый хлам не выпадает")
	game.ask()
	check(game.choosing and game.hud.choice_row.get_child_count() == 3, "карточки на экране")
	game.take(0)
	check(not game.choosing and game.perks.size() + game.up("thorn") == 3, "взял карточку")

	# хлам открывается сам и остаётся открытым
	game.clock = Kit.JUNK.turbine.lock.n + 1
	game.level = Kit.JUNK.till.lock.n
	game.arms.watch_cd = 0.0
	steps(1)
	check(game.arms.unlocked("turbine") and game.arms.unlocked("till") and game.save.kit.size() == 2, "Турбина и Касса открылись")
	fresh({"thorn": 1})
	seen = {}
	for i in 300:
		game.make_offer()
		for k in game.offer: seen[k] = true
	check(seen.has("turbine") and seen.has("till"), "и выпадают в следующем заходе")

	# всё выращено — выбор не зависает
	var full := {}
	for k in Kit.WEAPONS: full[k] = Kit.RANKS
	for k in Kit.JUNK: full[k] = Kit.JUNK_RANKS
	fresh(full)
	game.picks = 2
	game.ask()
	check(not game.choosing and game.picks == 0, "всё собрано: уровень просто лечит")

	# эволюция
	fresh({"thorn": 5})
	game.prize = 1; game.picks = 1
	game.make_offer()
	check(not game.offer[0].begins_with("evo_"), "без пары эволюции нет")
	for w in Kit.WEAPONS:
		fresh({w: 4, Kit.WEAPONS[w].key: 1})
		check(game.arms.ready().is_empty(), "%s: на четвёртом ранге рано" % Kit.WEAPONS[w].n)
		game.perks[w] = 5
		game.picks = 1
		game.make_offer()
		check(not game.offer.any(func(k): return k.begins_with("evo_")), "%s: без вожака не эволюционирует" % Kit.WEAPONS[w].n)
		game.prize = 1
		game.ask()
		check(game.offer == ["evo_" + w], "%s: вожак даёт эволюцию" % Kit.WEAPONS[w].n)
		game.take(0)
		check(game.arms.evolved(w) and game.prize == 0 and game.picks == 0 and game.arms.look(w).n == Kit.WEAPONS[w].evo.n, "%s → %s" % [Kit.WEAPONS[w].n, Kit.WEAPONS[w].evo.n])
		steps(90)
		check(game.running, "%s работает" % Kit.WEAPONS[w].evo.n)
	fresh({"thorn": 2, "fridge": 1})
	game.prize = 1; game.picks = 1
	game.make_offer()
	game.choosing = true
	var i0: int = game.offer.find("thorn")
	game.take(i0)
	check(game.up("thorn") == 4, "добыча вожака: сразу два ранга")

	# каждое оружие ранит
	fresh({"thorn": 1})
	crawl(300, 60)
	var h := hunter(game.segs[3])
	steps(20)
	check(h.hp < 1000.0, "Шипы ранят охотника под землёй")

	fresh({"tongue": 1})
	crawl(120, 30)
	game.add_foe("mob", game.pos.x + 160, 0.0)
	game.foes[0].cd = 99.0
	var ate: float = game.food
	crawl(120, 120)
	check(game.foes.is_empty() and game.food > ate, "Язык утащил человека сквозь землю")
	game.add_folk(game.pos.x + 200, false)
	crawl(120, 200)
	check(game.folk.is_empty(), "и прохожего тоже")
	fresh({"tongue": 3})
	crawl(400, 30)
	game.deep.gems = [{"p": game.pos + Vector2(200, 0), "k": "ore", "cave": {}}]
	var got: int = game.deep.got
	crawl(400, 60)
	check(game.deep.got == got + 1, "третий ранг достаёт самородки")

	fresh({"slime": 1})
	crawl(300, 90)
	check(game.arms.slime.size() > 5, "Шлейф остаётся в норе: %d" % game.arms.slime.size())
	h = hunter(game.arms.slime[-3].p)
	h.v = Vector2.ZERO
	for i in 20:
		h.p = game.arms.slime[-3].p
		crawl(300, 1)
	check(h.hp < 1000.0, "слизь ранит охотника")
	var cold: float = 1000.0 - h.hp
	for q in game.arms.slime: game.arms.ignite(q)
	h.hp = 1000.0
	for i in 20:
		h.p = game.arms.slime[-3].p
		crawl(300, 1)
	check(1000.0 - h.hp > cold * 1.5, "горящая слизь ранит сильнее: %.1f против %.1f" % [1000.0 - h.hp, cold])
	fresh({"slime": 5})
	crawl(300, 120)
	game.arms.slime = game.arms.slime.slice(0, 20)
	for q in game.arms.slime: q.l = 9.0
	game.arms.ignite(game.arms.slime[0])
	game.arms.last_drop = game.segs[-1]
	for i in 30: game.arms.trail(1.0 / 60.0)
	check(game.arms.slime.filter(func(q): return q.fire).size() >= 8, "огонь бежит по норе")
	game.arms.evo = {"slime": true}
	var life: float = game.arms.slime[-1].l
	game.arms.slime[-1].fire = false
	crawl(300, 30)
	check(game.arms.slime.any(func(q): return q.l == life), "Подземная река не сохнет под землёй")

	fresh({"flame": 1})
	crawl(300, 30)
	h = hunter(game.pos + Vector2(110, 0))
	for i in 150:
		h.p = game.pos + Vector2(110, 0)
		crawl(300, 1)
	check(h.hp < 1000.0, "Огнемёт жжёт вперёд")
	fresh({"flame": 1})
	crawl(80, 40)
	game.add_foe("tank", game.pos.x, 0.0)
	var tank: Dictionary = game.foes[0]
	tank.hp = 1000.0; tank.cd = 99.0
	for i in 150:
		tank.p.x = game.pos.x
		crawl(80, 1)
	check(tank.hp < 1000.0, "у поверхности огонь вырывается наверх")

	# Турели: со спины, сквозь землю, сначала по тем, кто нападает
	fresh({"turret": 1})
	crawl(300, 60)
	check(game.arms.muzzles().size() == 2 and game.arms.muzzles().all(func(q): return q.y > game.line_at(q.x)), "стволы на спине, под землёй вместе с червём")
	game.add_foe("tank", game.pos.x + 200, 0.0)
	tank = game.foes[0]
	tank.hp = 1000.0; tank.cd = 99.0
	for i in 120:
		tank.p.x = game.pos.x + 150
		crawl(300, 1)
	check(tank.hp < 1000.0, "Турели бьют танк сквозь землю")
	h = hunter(game.pos + Vector2(0, 200))
	game.shots = []
	var was: float = tank.hp
	for i in 90:
		h.p = game.pos + Vector2(-60, 200); h.segs.fill(h.p)
		tank.p.x = game.pos.x + 150
		crawl(300, 1)
	check(h.hp < 1000.0 and was - tank.hp < 1000.0 - h.hp, "охотник важнее танка")
	fresh({"turret": 3})
	crawl(200, 30)
	for i in 30: game.add_folk(game.pos.x + randf_range(-150, 150), false)
	crawl(200, 60)
	check(game.shots.is_empty(), "в прохожих не стреляют")
	game.folk = []
	var cave: Dictionary = {"p": game.pos + Vector2(200, 60), "r": 90.0, "kind": "nest", "left": 9, "back": -1.0}
	game.deep.beast("grub", cave, game.pos + Vector2(150, 60))
	game.deep.beasts[0].hp = 1000.0
	game.deep.beasts[0].mode = "sleep"
	crawl(200, 40)
	check(game.deep.beasts[0].hp < 1000.0, "спящих в лакуне тоже бьют")

	# Язык: порядок добычи
	fresh({"tongue": 1})
	crawl(300, 20)
	game.add_foe("mob", game.pos.x + 60, 0.0)
	game.add_foe("drone", game.pos.x + 90, game.line_at(game.pos.x) + 20)
	game.add_folk(game.pos.x + 50, false)
	h = hunter(game.pos + Vector2(200, 120))
	check(game.arms.find(1)[0].k == "hunter", "Язык сначала хватает охотника")
	game.wrath.hunters = []
	check(game.arms.find(1)[0].o.k == "drone", "потом дрона")
	game.deep.beast("grub", cave, game.pos + Vector2(150, 60))
	check(game.arms.find(2)[1].o.k == "grub", "потом личинку, с первого ранга")
	check(game.arms.find(9).all(func(q): return q.k != "folk"), "прохожих — только если больше никого")
	fresh({"tongue": 1})
	crawl(300, 20)
	cave.p = game.pos + Vector2(180, 0)
	game.deep.beast("guard", cave, cave.p)
	var guard: Dictionary = game.deep.beasts[0]
	guard.hp = 1000.0
	game.arms.tongue_cd = 0.0
	crawl(300, 12)
	check(guard.hp < 1000.0 and guard.mode == "rest", "сторожа Язык ранит и оглушает")

	# опыт идёт за врагов, а не за находки
	fresh({"thorn": 1})
	game.xp = 0.0
	game.deep.gems = [{"p": game.pos, "k": "cocoon", "cave": {}}]
	game.deep.step(0.01)
	check(game.level == 1 and absf(game.xp - game.need() * 0.25 / 1.5) < 1.0, "кокон — шестая часть уровня")
	game.xp = 0.0
	game.add_foe("tank", game.pos.x, 0.0)
	game.hurt(game.foes[0], 99.0)
	check(game.ore.worth() > Tune.FOES.tank.food * 5.0, "за убитый танк хорошо платят рудой: %.0f" % game.ore.worth())

	# Агония
	fresh({"thorn": 1})
	steps(5)
	game.safe = 0.0
	game.wound(9999.0, game.pos, "проверка")
	check(game.agony.on and game.running and game.hp <= 0, "вместо смерти агония")
	var t0: float = game.agony.left
	game.safe = 0.0
	game.wound(9999.0, game.pos, "проверка")
	check(game.agony.on and absf(game.agony.left - t0 + 0.5) < 0.01, "удар отнимает полсекунды")
	game.add_foe("mob", game.pos.x, 0.0)
	game.hurt(game.foes[0], 99.0)
	check(game.agony.got == 3, "враг считается за троих")
	game.picks = 1
	game._process(0.016)
	check(not game.choosing, "выбор оружия ждёт конца агонии")
	game.picks = 0
	for i in game.agony.need: game.swallow(game.pos, 1.0, Color.WHITE)
	steps(1)
	check(not game.agony.on and game.running and absf(game.hp - game.hp_max() * 0.25) < 3.0, "наелся — выжил с четвертью здоровья")
	game.safe = 0.0
	game.wound(9999.0, game.pos, "проверка")
	steps(1)
	check(not game.running and game.hurt_by == "проверка", "второй раз агонии нет")
	fresh({"thorn": 1})
	check(not game.agony.used, "в новом заходе она снова есть")
	crawl(500, 20)
	game.safe = 0.0
	game.wound(9999.0, game.pos, "проверка")
	for i in 330: crawl(500, 1)
	check(not game.running, "не наелся — конец")

	# ---------- оружие, которое открывается ----------
	fresh({"laser": 1})
	crawl(300, 60)
	check(game.arms.more.beams().size() == 1, "Лазер: один луч")
	h = hunter((game.pos + game.segs[-1]) / 2 + Vector2(0, 2))
	steps(15)
	check(h.hp < 1000.0, "луч ранит того, кто на нём")
	game.arms.evo = {"laser": true}
	game.mass = 20000.0
	steps(60)
	check(game.arms.more.beams().size() > 2, "Паутина: лучей много: %d" % game.arms.more.beams().size())
	fresh({"laser": 3})
	crawl(300, 40)
	check(game.arms.more.beams().size() == 3, "третий ранг: луч торчит из пасти и хвоста")
	var col: Dictionary = game.city.cols.filter(func(c): return c.list.size() > 2)[0]
	var stood: float = col.list[1].hp
	game.city.cut(Vector2(col.x - 60, col.list[1].y - 12), Vector2(col.x + 60, col.list[1].y - 12), 6.0, 0.05, 0.1)
	check(col.list[1].hp < stood and col.list[0].hp == stood, "луч режет только свой этаж")

	fresh({"mine": 1})
	crawl(300, 260)
	var far_mine: int = game.arms.more.mines.size()
	check(far_mine >= 1, "Мины остаются в норе")
	var m: Dictionary = game.arms.more.mines[0]
	h = hunter(m.p)
	crawl(300, 2)
	check(h.hp < 1000.0 and not game.arms.more.mines.has(m), "Мина взорвалась под охотником")
	fresh({"mine": 5})
	game.arms.evo = {"mine": true}
	crawl(300, 90)
	m = game.arms.more.mines[0]; m.t = 0.0
	var laid: int = game.arms.more.mines.size()
	game.arms.more.explode(m)
	check(game.arms.more.mines.size() == laid + 2, "Цепная реакция: вместо одной три")
	game.arms.more.explode(game.arms.more.mines[-1])
	check(game.arms.more.mines.size() == laid + 1, "малые мины дальше не делятся")

	fresh({"sonar": 1})
	crawl(300, 30)
	h = hunter(game.pos + Vector2(120, 60))
	for i in 130:
		h.p = game.pos + Vector2(140, 90)
		h.segs.fill(h.p)
		crawl(300, 1)
	check(h.hp < 1000.0, "Эхолот достаёт сквозь землю")
	var once: float = 1000.0 - h.hp
	check(once < game.power() * 1.3 * 2.5, "одна волна бьёт один раз: %.1f" % once)
	fresh({"sonar": 2, "mine": 1})
	crawl(300, 30)
	game.arms.more.mines = []
	game.arms.more.lay(game.pos + Vector2(100, 0), false)
	game.arms.more.mines[0].t = 0.0
	m = game.arms.more.mines[0]
	game.arms.more.mine_cd = 99.0
	game.arms.more.ping()
	crawl(300, 45)
	check(not game.arms.more.mines.has(m), "Эхолот подрывает Мины")
	var house: int = game.city.cols.filter(func(c): return c.was < 3 and c.list.size() > 2)[0].house
	game.city.collapse(house, Vector2.ZERO)
	for i in 400: game.city.crumble_step(0.02)
	check(game.city.cols.filter(func(c): return c.house == house).all(func(c): return c.list.is_empty()), "Резонанс рассыпает дом целиком")

	fresh({"spark": 1, "slime": 2})
	crawl(300, 60)
	h = hunter(game.pos + Vector2(100, 0))
	var h2 := hunter(game.pos + Vector2(200, 60))
	var h3 := hunter(game.arms.slime[2].p if game.arms.slime.size() > 2 else game.pos)
	game.arms.more.charge = 1.0
	game.arms.slime_cd = 99.0
	game.arms.more.spark(0.01)
	check(h.hp < 1000.0 and h2.hp < 1000.0 and game.arms.more.charge == 0.0, "Разряд скачет по цепочке")
	check(h3.hp < 1000.0, "и бежит по слизи")
	fresh({"spark": 5})
	game.arms.evo = {"spark": true}
	crawl(200, 10)
	h = hunter(game.pos + Vector2(100, 0))
	game.arms.more.charge = 1.0
	game.arms.more.spark(0.01)
	check(game.arms.more.storm.size() == 6, "Гроза: шесть молний с неба")
	crawl(200, 60)
	check(game.arms.more.storm.is_empty(), "все ударили")

	fresh({"spore": 5})
	crawl(200, 20)
	for i in 4:
		game.add_foe("tank", game.pos.x + 60 + 40 * i, 0.0)
		game.foes[-1].hp = 1000.0; game.foes[-1].cd = 99.0
	game.arms.more.spore_cd = 0.0
	crawl(200, 75)
	check(game.foes.any(func(f): return f.has("rot")) and game.foes.any(func(f): return f.hp < 1000.0), "Споры заражают и точат")
	check(game.foes.filter(func(f): return f.hp < 999.0).size() >= 2, "заражённый танк стреляет по своим")
	var ill: int = game.arms.more.sick.size()
	game.arms.more.scorch(func(_p, _r): return true)
	check(ill > 0 and not game.arms.more.clouds.is_empty(), "огонь взрывает заражённых")
	h = hunter(game.pos + Vector2(150, 0))
	game.arms.more.infect({"k": "hunter", "o": h, "p": h.p})
	h.rest = 0.0
	game.arms.more.sick_cd = 0.0
	game.arms.more.spores(0.01)
	check(h.rest > 0.0, "заражённый охотник не нападает")

	fresh({"brood": 1})
	crawl(200, 260)
	check(game.form.kids.size() == 1, "из яйца вылупился детёныш")
	game.arms.evo = {"brood": true}
	game.form.kids[0].l = 1.0
	crawl(200, 2)
	check(game.form.kids.size() == 2, "Рой делится")
	crawl(200, 1400)
	check(game.form.kids.size() <= 10, "детёныши не копятся без конца: %d" % game.form.kids.size())

	fresh({"aura": 1})
	crawl(300, 20)
	h = hunter(game.pos + Vector2(50, 0))
	for i in 30:
		h.p = game.pos + Vector2(50, 0)
		crawl(300, 1)
	check(h.hp < 1000.0, "Жар жжёт вокруг головы")
	game.arms.evo = {"aura": true}
	game.hp = 50.0
	game.add_foe("mob", game.pos.x, 0.0)
	game.foes[0].p = game.pos
	game.foes[0].hp = 0.1
	game.arms.more.aura_cd = 0.0
	game.arms.more.aura(0.01)
	check(game.hp > 50.0, "Домна лечит за сгоревших")

	# открытие: счёт копится, подсказка есть
	game.save.kit = {}
	game.save.stat = {}
	fresh({"thorn": 1})
	check(not game.arms.unlocked("aura") and game.arms.have("aura") == 0, "Жар закрыт")
	game.save.stat.with_sala = 300.0
	game.arms.watch_cd = 0.0
	game.arms.watch(0.1)
	check(game.arms.unlocked("aura"), "пять минут Саламандрой открывают Жар")
	game.save.stat.with_hen = 300.0
	game.town = 4
	game.perks.brood = 3
	game.arms.watch_cd = 0.0
	game.arms.watch(0.1)
	check(game.arms.unlocked("brood") and game.arms.unlocked("doll"), "пять минут Наседкой открывают Кладку, третий ранг — Матрёшку")
	game.town = 0
	check(game.arms.next_lock() != "", "видно, что открыть дальше: " + game.arms.next_lock())
	check(Kit.pairs("doll") == ["mine", "brood"] and game.arms.mates("mine") == ["doll"], "у Матрёшки две пары")
	for w in Kit.WEAPONS: check(Kit.JUNK.has(Kit.WEAPONS[w].key) and Kit.WEAPONS[w].r.size() == 4, "у оружия есть пара и тексты рангов: " + Kit.WEAPONS[w].n)

	# хлам
	fresh()
	var base: Array = [game.power(), game.hp_max(), game.pace(), game.arms.longer(), game.ore.radius()]
	game.perks = {"weight": 1, "fridge": 1, "turbine": 1, "hydrant": 1, "lode": 1, "till": 1}
	game.perks.merge({"bell": 1, "battery": 1, "rail": 1, "hose": 1, "doll": 1})
	check(game.arms.area() > 1.0 and game.arms.quick() < 1.0 and game.want_segs() == 9, "Колокол, Аккумулятор и Шланг работают")
	var more: Array = [game.power(), game.hp_max(), game.pace(), game.arms.longer(), game.ore.radius()]
	check(range(5).all(func(i): return more[i] > base[i]), "каждый хлам что-то даёт")
	game.xp = 0.0; game.learn(100.0)
	check(is_equal_approx(game.xp, 72.0), "Касса: +8% опыта")

	# индикация
	fresh({"thorn": 1})
	steps(5)
	game.hp = game.hp_max()
	game.safe = 0.0
	game.hud.ghost = game.hp
	game.wound(8.0, game.segs[3], "проверка", game.segs[3] + Vector2(-500, 0))
	check(game.sore.has(3) and not game.hud.hits.is_empty(), "раненый сегмент и край экрана светятся")
	check(game.hud.hits.has("left"), "удар слева — краснеет левый край")
	game.hud.tick(0.016)
	check(game.hud.ghost > game.hp, "на полоске видна потеря")
	check(not game.low(), "после одного удара ещё не при смерти")
	game.hp = game.hp_max() * 0.25
	steps(1)
	check(game.low() and game.dying, "ниже 30% — при смерти")
	game.hp = game.hp_max()
	steps(1)
	check(not game.dying, "вылечился — тревога снята")

	game.finish()
	print("Готово, ошибок: %d" % bad)
	quit(1 if bad else 0)
