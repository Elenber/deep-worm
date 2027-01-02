extends "res://tests/arms_test.gd"
## Проверка пасти, Бура, узлов и реликвий.
## godot --headless --path . -s tests/maws_test.gd

## Набрать обжорство и отбеситься.
func feast() -> void:
	sate()
	eat("home", 1)
	game.maws.step(game.maws.sec() + 0.1)

## Дать пасти опыта и выбрать карточку; пусто — выбирать не из чего.
func grow(k := "") -> void:
	game.maws.lore = game.maws.grow_need()
	game.picks = 0
	game._process(0.001)
	if k != "":
		game.take(game.offer.find("maw_" + k))

func sate() -> void:
	game.maws.full = game.maws.need()
	game.maws.step(0.001)

func eat(food: String, n: int) -> void:
	game.maws.chewing = true
	for i in n: game.maws.ate(food)
	game.maws.chewing = false

func run() -> void:
	await process_frame
	await process_frame
	game.set_process(false)
	game.save = {"food": 0, "den": {}, "runs": 3, "bests": {}, "wins": {}, "times": {}, "set": {"sfx": 0.0, "amb": 0.0}}
	game.boost_override = false
	game.aim_override = Vector2(9000, 900)

	# ---------- обжорство ----------
	fresh({"thorn": 1})
	game.level = 30; game.picks = 1
	game.make_offer()
	check(game.offer.all(func(k): return Kit.WEAPONS.has(k) or Kit.JUNK.has(k)), "на уровнях только оружие и хлам")
	game.picks = 0
	game.maws.ate("home")
	check(game.maws.full == 0.0, "оружие обжорства не даёт")
	eat("home", 3); eat("folk", 1); eat("foe", 1)
	check(game.maws.full == 14.0 and game.maws.lore == 14.0, "этаж 1, человек 8, враг 3 — и в опыт пасти, и в обжорство")
	var col0: Dictionary = game.city.cols.filter(func(c): return c.list.size() > 2)[0]
	game.maws.full = 0.0
	game.pos = Vector2(col0.x, col0.list[1].y - 10)
	for i in 30:
		game.clock += 0.2
		game.eat(0.016)
	check(game.maws.full > 0.0, "укус дома копит обжорство")
	check(not game.maws.ready and game.maws.hint() == "", "пока не наелся — тихо")

	# ---------- Бешенство ----------
	fresh({"thorn": 1})
	sate()
	check(game.maws.ready and not game.maws.feasting() and game.maws.hint().contains("Укуси"), "обжорство полно: ждём укуса")
	var narrow: float = game.bite_r()
	eat("home", 1)
	check(game.maws.feasting() and game.bite_r() > narrow * 1.4, "укусил — пасть раздулась")
	check(game.maws.full == 0.0 and game.maws.ups.is_empty(), "Бешенство само пасть не растит")
	game.picks = 1
	game._process(0.016)
	check(not game.choosing, "карточки уровня ждут конца Бешенства")
	game.picks = 0
	check(game.maws.left <= 5.0 and game.maws.left > 4.5, "длится пять секунд")
	game.maws.step(Kit.FEAST.sec)
	check(not game.maws.feasting(), "отпустило")
	check(absf(game.bite_r() / narrow - 1.0) < 0.1, "пасть снова обычной ширины")
	check(game.maws.need() == Kit.FEAST.need[1], "дальше нужно больше")
	# опыт пасти: карточки
	sate()
	eat("home", 1)
	game.maws.lore = game.maws.grow_need()
	game._process(0.001)
	check(not game.choosing, "и улучшение пасти ждёт конца Бешенства")
	game.maws.step(Kit.FEAST.sec)
	game.picks = 1
	game._process(0.001)
	check(game.choosing and not game.maw_offer(), "сначала карточки уровня")
	game.take(0)
	var wait: int = game.picks
	game.picks = 0
	game._process(0.001)
	check(wait == 0 and game.choosing and game.offer == ["maw_gulp", "maw_mill"], "потом пасть: выбор из двух")
	check(not game.can_swap() and not game.can_melt() and not game.bonus.can_ban(), "их не перевыбрать и не сдать за руду")
	var lvl_was: int = game.level
	game.take(1)
	check(game.maws.has("head", "mill") and game.maws.fresh.k == "mill" and not game.choosing and game.picks == 0 and game.level == lvl_was, "выросли Жернова")
	check(game.maws.lore < 1.0 and game.maws.grow_need() == Kit.GROWTH[1] and game.maws.bite_k("head") == 1.5, "счёт начат заново, укус сильнее")
	check(game.maws.badge(0, 20) == Kit.MAWS.gulper.mill.art and game.maws.badge(1, 20) == "", "улучшение видно на теле")
	grow()
	check(not game.choosing and game.maws.has("head", "gulp") and game.maws.options().is_empty(), "один вариант вырастает сам")
	grow()
	check(not game.choosing and not game.maws.ripe() and game.maws.ups.size() == 2, "пасть выросла целиком, выбора больше нет")
	feast()
	check(game.maws.feasts == 3, "а Бешенство всё равно приходит")
	fresh({"thorn": 1})
	sate()
	game.boss.on = true
	eat("home", 1)
	check(game.maws.feasting(), "против Матки Бешенство тоже можно")
	game.boss.on = false
	game.safe = 0.0
	game.wound(99999.0, game.pos, "проверка")
	check(game.hp > 0 and not game.agony.on, "в Бешенстве не ранить")
	var run: float = game.maws.speed()
	check(run > 1.3, "и ползёт быстрее")
	var foe := hunter(game.segs[4])
	game.maws.rave_cd = 0.0
	game.maws.rave(0.016)
	check(foe.hp < 1000.0, "кусает всё тело")
	game.maws.left = 0.0
	sate()
	game.wound(99999.0, game.pos, "проверка")
	check(game.agony.on and not game.maws.feasting() and game.maws.ready, "Агония перебивает, обжорство не пропадает")
	game.agony.win()
	game.hp = game.hp_max()

	fresh()
	game.maws.ups = {"head_gulp": true}
	crawl(20, 200)
	for i in 5: game.add_folk(game.pos.x + 100 + 8 * i, false)
	crawl(20, 20)
	check(game.folk.is_empty(), "Вдох собирает людей")

	# ---------- Бур ----------
	check(not game.arms.unlocked("drill") and game.arms.have("drill") == 0, "Бур закрыт")
	game.save.worm = "drill"
	fresh()
	check(game.worm == "gulper", "закрытым червяком не начать")
	for i in 100:
		game.deep.gems = [{"p": game.pos, "k": "ore", "cave": {}}]
		game.deep.step(0.001)
	game.arms.watch_cd = 0.0
	game.arms.watch(0.1)
	check(game.arms.unlocked("drill"), "сто самородков открывают Бура")
	game.begin(0)
	check(game.worm == "drill" and game.perks == {"sonar": 1}, "Бур начинает с Эхолота")
	check(game.maws.speed() > 1.0 and game.maws.prey_k("head") > 1.0, "под землёй быстрее, охотникам больнее")
	fresh()
	var col: Dictionary = game.city.cols.filter(func(c): return c.list.size() > 2 and c.x > 7600)[0]
	game.pos = Vector2(col.x, game.line_at(col.x) + 60)
	game.air = false
	var stand: int = game.city.left
	for i in 60:
		game.pos = Vector2(col.x, game.line_at(col.x) + 60)
		game.maws.step(0.1)
		game.clock += 0.1
	check(game.city.left < stand, "Бур грызёт дом снизу")

	# ---------- вторая пасть ----------
	game.save.worm = "gulper"
	fresh({"thorn": 1})
	grow("gulp")
	check(game.maws.has("head", "gulp"), "первое: своя пасть")
	var who: Array = game.maws.options().duplicate()
	who.sort()
	check(who == ["tail_drill", "tail_gulper"], "второе: пасть на хвост")
	grow("tail_drill")
	check(game.maws.tail == "drill", "на хвосте Бур")
	var h := hunter(game.segs[-1])
	steps(20)
	check(h.hp < 1000.0, "хвост кусает")
	grow("fang")
	check(game.maws.has("tail", "fang") and not game.maws.has("head", "fang") and game.maws.prey_k("tail") > 3.0, "третье: растёт именно хвост")
	check(game.maws.options() == ["fuse_vacuum"], "четвёртое: срастание без выбора")
	grow()
	check(game.maws.fused == "vacuum" and game.maws.options().is_empty(), "пасти срослись")
	crawl(150, 30)
	for i in 4: game.add_folk(game.pos.x + 60, false)
	crawl(150, 15)
	check(game.folk.is_empty(), "Пылесос тянет людей сквозь землю")
	fresh()
	game.maws.tail = "gulper"
	check(game.maws.blend() == "twin", "две пасти Живоглота — Двуглавый")
	game.maws.ups = {"head_gulp": true}
	grow("gulp")
	check(game.maws.has("tail", "gulp") and not game.maws.has("head", "mill"), "одинаковые пасти: улучшение ушло хвосту")
	fresh()
	check(not game.maws.ups.has("head_gulp"), "в новом заходе пасть снова простая")

	# ---------- узлы ----------
	game.begin(0)
	var nodes: Array = game.bonus.nodes()
	check(nodes.size() == 4, "в городе четыре узла")
	check(nodes.all(func(q): return q.cave.left == 3 and game.arms.unlocked(q.item) and game.up(q.item) == 0), "под охраной лежит открытое и новое")
	check(nodes.map(func(q): return q.item).all(func(k): return nodes.filter(func(q): return q.item == k).size() == 1), "предметы разные")
	check(nodes.all(func(q): return not game.deep.lava.any(func(v): return v.p.distance_to(q.p) < 200)), "вулканов рядом нет")
	var q: Dictionary = nodes[0]
	game.deep.beasts = game.deep.beasts.filter(func(b): return is_same(b.cave, q.cave))
	game.pos = q.p
	game.deep.step(0.01)
	check(game.bonus.nodes().size() == 4, "пока сторож жив, не взять")
	for b in game.deep.beasts.duplicate(): game.deep.harm(b, 9999.0)
	game.pos = q.p
	game.deep.step(0.01)
	check(game.bonus.nodes().size() == 3 and game.up(q.item) == 1, "сторож съеден — предмет твой: " + Kit.item(q.item).n)
	game.deep.step(999.0)
	check(game.bonus.nodes().size() == 3, "узел не вырастает снова")
	fresh({"thorn": 2, "slime": 1, "flame": 1, "turret": 1, "tongue": 1, "mine": 1})
	game.bonus.grab({"item": "laser", "p": game.pos})
	check(game.up("laser") == 0 and range(1).all(func(_i): return game.up("thorn") + game.up("slime") + game.up("flame") + game.up("turret") + game.up("tongue") + game.up("mine") == 8), "мест нет — растёт то, что есть")

	# ---------- реликвии ----------
	game.begin(0)
	var relics: Array = game.deep.gems.filter(func(g2): return g2.k == "relic")
	check(relics.size() == 2, "в Окраине две реликвии")
	check(relics.all(func(g2): return g2.p.y < game.WH - 60 and g2.p.x > 200 and g2.p.x < game.right() - 200), "до всех можно доползти")
	check(not game.bonus.has("banish") and game.bonus.bans == 0 and game.bonus.holes.is_empty(), "пока ничего не открыто")
	for g2 in relics: game.bonus.relic(g2)
	game.bonus.relic({"id": "burrow", "p": game.pos})
	check(game.bonus.has("sense") and game.bonus.has("banish") and game.bonus.has("burrow") and game.bonus.bans == 3, "взяты и работают")
	game.begin(0)
	check(game.deep.gems.all(func(g2): return g2.k != "relic") and game.bonus.holes.size() == 3, "второй раз не лежат, норы открыты")
	game.wrath.wave_cd = 999.0
	game.pos = game.bonus.holes[1]
	game.vel = Vector2(300, 0); game.air = false
	game.bonus.hole_cd = 0.0
	game.bonus.step(0.01)
	check(game.pos.distance_to(game.bonus.holes[2]) < 5 and game.segs.all(func(p): return p.distance_to(game.pos) < 60), "нора вывела из соседней целиком")
	game.bonus.step(0.01)
	check(game.pos.distance_to(game.bonus.holes[2]) < 5, "и не затягивает обратно")
	fresh({"thorn": 1})
	game.bonus.bans = 3
	game.picks = 1
	game.ask()
	var gone: String = game.offer[0]
	game.bonus.ban(0)
	check(game.bonus.bans == 2 and game.choosing and not game.offer.has(gone), "Изгнание меняет карточки")
	var again := false
	for i in 200:
		game.make_offer()
		again = again or game.offer.has(gone)
	check(not again, "изгнанное больше не выпадает")
	game.choosing = false; game.picks = 0
	check(not game.bonus.can_call(), "без реликвии вожака не позвать")
	game.save.relic.call = 1
	game.bonus.call_cd = 0.0
	game.bonus.summon()
	check(not game.wrath.champ().is_empty() and game.bonus.call_cd > 0.0, "Вызов приводит вожака")
	game.hud.show_den()
	check(game.hud.nest.worm_box.visible and game.hud.nest.worm_box.get_child_count() == Kit.WORMS.size(), "в логове выбор червяка")
	game.hud.tick(0.016)

	game.finish()

	# ---------- экраны ----------
	fresh({"thorn": 2, "turret": 5, "weight": 1})
	var nest = game.hud.nest
	game.picks = 1
	game.ask()
	check(game.hud.choice.visible and game.hud.run.modulate.a == 0.0 and game.hud.picks.below.get_child_count() == 1, "на выборе полоски спрятаны, внизу своё")
	game.take(0)
	check(game.hud.run.modulate.a == 1.0, "после выбора полоски вернулись")
	game.hud.show_pause(true)
	check(game.hud.rest.guns.get_child_count() >= 2 and game.hud.pause.visible, "на паузе видно собранное")
	game.hud.show_pause(false)
	game.save.food = 5000
	game.clock = 100.0
	game.finish()
	check(nest.tally.visible and game.hud.den.visible, "после захода — итоги")
	nest.tally.shop_b.pressed.emit()
	check(not nest.tally.visible and nest.tab == 1, "из итогов — в апгрейды")
	nest.deal = "xp"
	nest.fill_shop()
	var had: int = game.rank("xp")
	nest.offer.get_child(nest.offer.get_child_count() - 1).pressed.emit()
	check(game.rank("xp") == had + 1, "апгрейд куплен кнопкой справа: " + nest.gives("xp", had + 1))
	for k in Kit.META:
		for n in Kit.META[k].max + 1:
			check(nest.gives(k, n) != "", "%s, ранг %d" % [k, n]) if nest.gives(k, n) == "" or "%" in nest.gives(k, n).replace("% ", "").trim_suffix("%") and k != "fury" else null
	game.hud.show_den()
	check(not nest.tally.visible, "второй раз итоги не показываются")
	for w in Kit.WORMS: nest.tell_worm(w)
	for t in Kit.LINE + Kit.SECRETS: nest.tell_town(t)
	nest.show_tab(2)
	for k in Kit.WEAPONS.keys() + Kit.JUNK.keys() + Kit.WORMS.keys() + Kit.RELICS.keys(): nest.tell(k)
	game.save.runs = 0
	nest.show_tab(0)
	check(nest.hello.visible and not nest.hunt.visible, "в первый раз — правила вместо выбора")
	game.save.runs = 5
	for sz in [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 800)]:
		root.size = sz
		for i in 3:
			nest.show_tab(i)
			await process_frame
			await process_frame
			var view: Rect2 = Rect2(Vector2.ZERO, root.get_visible_rect().size)
			check(view.grow(1).encloses(nest.pages[i].get_child(0).get_global_rect()), "вкладка %d помещается в %s" % [i, sz])
	print("Готово, ошибок: %d" % bad)
	quit(1 if bad else 0)
