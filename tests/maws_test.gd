extends "res://tests/arms_test.gd"
## Проверка пасти, Бура, узлов и реликвий.
## godot --headless --path . -s tests/maws_test.gd

func pick(k: String) -> void:
	game.take(game.offer.find(k))

func run() -> void:
	await process_frame
	await process_frame
	game.set_process(false)
	game.save = {"food": 0, "den": {}, "runs": 3, "bests": {}, "wins": {}, "times": {}, "set": {"sfx": 0.0, "amb": 0.0}}
	game.boost_override = false
	game.aim_override = Vector2(9000, 900)

	# ---------- пасть без второго червяка ----------
	fresh({"thorn": 1})
	game.level = 5; game.picks = 1
	game.ask()
	check(game.offer == ["maw_gulp", "maw_mill"], "5 уровень: улучшение пасти")
	pick("maw_mill")
	check(game.picks == 1 and game.maws.has("head", "mill") and game.maws.bite_k("head") == 1.5, "пасть выросла, обычный выбор остался")
	game.ask()
	check(not game.offer[0].begins_with("maw_"), "следом обычные карточки")
	game.choosing = false
	game.level = 10
	game.make_offer()
	check(not game.offer[0].begins_with("maw_") and game.maws.done == 2, "10 уровень: второго червяка нет, ступень пропущена")
	game.level = 15
	game.ask()
	check(game.offer == ["maw_gulp"], "15 уровень: второе улучшение своей пасти")
	pick("maw_gulp")
	game.level = 25
	game.make_offer()
	check(game.maws.fused == "" and not game.offer[0].begins_with("maw_"), "срастаться не с чем")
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
	game.level = 10; game.picks = 1
	game.ask(); pick("maw_gulp")
	game.ask()
	check(game.offer == ["maw_tail_gulper", "maw_tail_drill"], "10 уровень: вторая пасть от любого червяка: %s" % [game.offer])
	pick("maw_tail_drill")
	check(game.maws.tail == "drill", "на хвосте Бур")
	var h := hunter(game.segs[-1])
	steps(20)
	check(h.hp < 1000.0, "хвост кусает")
	game.level = 15
	game.ask()
	check(game.offer == ["maw_wide", "maw_fang"], "15 уровень: улучшение хвоста")
	pick("maw_fang")
	check(game.maws.has("tail", "fang") and not game.maws.has("head", "fang") and game.maws.prey_k("tail") > 3.0, "растёт именно хвост")
	game.level = 25
	game.ask()
	check(game.offer == ["maw_fuse_vacuum"], "25 уровень: пасти срастаются")
	pick("maw_fuse_vacuum")
	crawl(150, 30)
	for i in 4: game.add_folk(game.pos.x + 60, false)
	crawl(150, 15)
	check(game.folk.is_empty(), "Пылесос тянет людей сквозь землю")
	fresh()
	game.maws.tail = "gulper"
	check(game.maws.blend() == "twin", "две пасти Живоглота — Двуглавый")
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
	check(relics.size() == 3, "в Окраине три реликвии")
	check(relics.all(func(g2): return g2.p.y < game.WH - 60 and g2.p.x > 200 and g2.p.x < game.right() - 200), "до всех можно доползти")
	check(not game.bonus.has("banish") and game.bonus.bans == 0 and game.bonus.holes.is_empty(), "пока ничего не открыто")
	for g2 in relics: game.bonus.relic(g2)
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
	check(game.hud.worm_box.visible and game.hud.worm_box.get_child_count() == 2, "в логове выбор червяка")
	game.hud.tick(0.016)

	game.finish()
	print("Готово, ошибок: %d" % bad)
	quit(1 if bad else 0)
