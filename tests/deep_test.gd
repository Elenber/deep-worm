extends SceneTree
## Третий акт: спуск на дно, отростки Спящего, облики голов и развязка.
## godot --headless --path . -s tests/deep_test.gd

const Sleeper := preload("res://scripts/sleeper.gd")
const DT := 1.0 / 60.0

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

func bottom(rnd := 7) -> Dictionary:
	seed(rnd)
	game.pick_shaft = "deep"
	game.pick_wake = 0
	game.begin()
	game.layer = game.run_layers - 1
	game.choose_route("boss")
	return game.enemies[0]

func foe(kind: String, x: float, y: float, hp := 9999.0) -> Dictionary:
	return game.mk_enemy(kind, x, y, hp, {"cd": 99.0, "spawn": 99.0, "elite": false, "a": 0.0, "ph": 0.0, "dir": 1.0, "vy": 0.0})

func with_form(head: String, k: String) -> void:
	game.head_kind = head
	game.meta.heads[head] = 1
	game.meta.forms[k] = 1
	game.meta.form[head] = k
	game.pick_shaft = "crystal"
	game.begin()
	game.enemies = [foe("base", 200, 0)]

## Простой игрок: держится за ближайшим валуном, а застрявший отросток кусает рывком.
func bot(limit: float) -> Dictionary:
	var t := 0.0
	var res := {"t": 0.0, "bites": 0, "left": 1.0, "stuck": 0}
	var was := false
	while t < limit and game.running and not game.won:
		var w: Dictionary = game.worm
		var e: Dictionary = game.enemies.filter(func(q): return q.k == "boss")[0]
		if e.open and not was:
			res.stuck += 1
		was = e.open
		var at := Vector2(w.x, w.y)
		var to := at + Vector2.from_angle(w.a) * 200
		game.boost = false
		var hunter = null
		for m in e.arms:
			if m.st == "stuck" and m.pts.size() > 8:
				to = m.pts[mini(9, m.pts.size() - 1)]
				game.boost = w.heat < 70
				hunter = null
				break
			if m.st != "rest" and (hunter == null or Vector2(m.x, m.y).distance_to(at) < Vector2(hunter.x, hunter.y).distance_to(at)):
				hunter = m
		if hunter and not e.open:
			var from := Vector2(hunter.x, hunter.y)
			var best := 1e9
			for i in 24:
				var p := at + Vector2.from_angle(i * TAU / 24) * 150
				if p.x < 100 or p.x > Data.WW - 100 or p.y < 140 or p.y > Data.WH - 100:
					continue
				# чем больше камня между точкой и отростком, тем лучше
				var rock := 0
				for k in range(1, 12):
					rock += int(Sleeper.rock_at(game, lerpf(p.x, from.x, k / 12.0), lerpf(p.y, from.y, k / 12.0)) >= 14)
				var cost: float = -rock * 60.0 + absf(p.distance_to(from) - 330) + absf(Data.wrap_angle(i * TAU / 24 - w.a)) * 30
				if cost < best:
					best = cost
					to = p
			game.boost = hunter.st == "lunge" and w.heat < 60
		game.mouse = to - game.cam
		game.update(DT)
		t += DT
		res.left = e.hp / e.max
	res.t = t
	res.bites = game.boss_hits
	return res

func _process(_dt: float) -> bool:
	frame += 1
	if frame != 3:
		return false
	game.set_process(false)
	game.meta.merge({"tokens": 50, "tut": 1, "act": 2, "closed": {"sand": 1, "ash": 1, "gas": 1}, "best": {}, "seen": {}, "log": [], "forms": {}, "form": {},
		"opts": {"sfx": 0.0, "amb": 0.0, "shake": 1.0, "pop": 1}}, true)

	# путь к третьему акту
	game.pick_shaft = "deep"
	check(game.shaft_choice() == "crystal", "во втором акте на дно не пускают")
	game.ui.show_menu()
	check(game.ui.shaft_box.get_child_count() == 4 and not game.ui.forms_box.visible, "во втором акте нет ни дна, ни обликов")
	game.pick_shaft = "crystal"
	game.begin()
	game.victory()
	check(int(game.meta.act) == 3, "последний ствол открывает третий акт")
	game.ui.show_menu()
	check(game.ui.shaft_box.get_child_count() == 5 and game.shaft_choice() == "deep", "в меню появилось дно")
	check(game.ui.forms_box.visible and game.ui.forms_box.get_child_count() == 3, "у головы три облика")

	# спуск
	game.begin()
	check(game.run_layers == 5 and game.shaft == "deep", "спуск из пяти слоёв")
	for i in 4:
		check(game.enemies.any(func(q): return q.k == "base"), "слой %d: есть базы" % (i + 1))
		for k in 60:
			game.worm.hp = game.worm.max
			game.update(DT)
		game.open_molt()
		check(game.ui.molt_story.text == Story.MOLT.deep[i], "линька %d говорит своё" % (i + 1))
		game.choose_route("boss" if i == 3 else "ore")
	check(game.at_bottom() and game.enemies.size() == 1 and game.enemies[0].has("deep"), "на дне только Спящий")

	# отросток: застревание и укус
	var e := bottom()
	var w: Dictionary = game.worm
	var m: Dictionary = e.arms[0]
	m.t = 0.0
	Sleeper.update(game, e, DT)
	check(m.st == "creep", "отросток вырастает")
	w.x = 2600.0
	w.y = 1000.0
	m.x = 900.0
	m.y = 600.0
	m.a = 0.0
	m.pts = [Vector2(900, 600)]
	Sleeper.boulder(game, Vector2(1160, 600), 50)
	for x in range(890, 1100, 5):
		game.carve(x, 600, 4, false)
	m.st = "lunge"
	m.t = 0.7
	for i in 40:
		if m.st == "lunge":
			Sleeper.update(game, e, DT)
	Sleeper.update(game, e, DT)
	check(m.st == "stuck" and e.open, "влетел в валун и застрял")
	var hp: float = e.hp
	for i in 8:
		m.pts.append(Vector2(m.x - 14 * (m.pts.size() + 1), m.y))
	w.x = m.pts[6].x
	w.y = m.pts[6].y
	game.was_boost = true
	Sleeper.update(game, e, DT)
	check(m.st == "rest" and is_equal_approx(e.hp, hp - ceili(e.max * Sleeper.CORE_DASH)), "укус рывком сильнее обычного")
	hp = w.hp
	m.st = "lunge"
	m.t = 0.5
	m.cd = 0.0
	m.pts = [Vector2(w.x, w.y)]
	m.x = w.x
	m.y = w.y
	Sleeper.touch(game, m, w)
	check(w.hp < hp, "бросок ранит голову")
	e.hp = e.max * 0.25
	Sleeper.update(game, e, DT)
	check(e.arms.size() == 3, "под конец отростков три")

	# бой целиком, несколько карт
	var wins := 0
	var stuck := 0
	for i in 6:
		bottom(20 + i)
		game.worm.segs = ["armor", "gun", "rocket", "gen", "gun", "armor", "cooler", "shield"].map(func(t): return game.mk_seg(t))
		var r := bot(120.0)
		wins += int(game.won)
		stuck += r.stuck
		print("бой %d: %.0f с, застрял %d, укусов %d, осталось %d%%, победа %s, жизнь %d, добил %s" % [i, r.t, r.stuck, r.bites, roundi(r.left * 100), game.won, game.worm.hp, game.hurt_by])
	check(stuck > 0, "простой игрок заманивает отростки в камень")
	check(wins > 0, "простой игрок побеждает хотя бы раз")

	# развязка
	e = bottom()
	e.hp = 0.0
	for i in 400:
		if game.running:
			game.worm.hp = game.worm.max
			game.update(DT)
	check(game.ui.ov_fin.visible and not game.ui.ov_over.visible, "после победы идёт развязка")
	for i in Story.FINALE.size():
		check(game.ui.fin_lbl.text == Story.FINALE[i], "развязка, фраза %d" % (i + 1))
		game.ui.fin_btn.pressed.emit()
	check(game.ui.ov_over.visible and int(game.meta.act) == 4, "потом итоги, история пройдена")
	bottom()
	game.victory()
	check(not game.ui.ov_fin.visible and game.ui.over_story.text == Story.WIN.deep, "повторная победа без развязки")

	# облики
	with_form("drill", "auger")
	w = game.worm
	w.heat = 50.0
	game.boost = true
	w.air = false
	w.y = 800.0
	game.mouse = Vector2(1200, 360)
	game.update(DT)
	check(w.heat <= 50.0, "Сверло: рывок под землёй не греет")
	w.air = true
	w.y = -200.0
	var h: float = w.heat
	game.update(DT)
	check(w.heat > h + 0.6, "Сверло: на воздухе греет вдвое")
	game.boost = false
	with_form("drill", "echo")
	check(game.worm.max == 75.0, "Эхо: прочность ниже")
	with_form("maw", "throat")
	var tank := foe("tank", 300, 0, 10.0)
	tank.eaten = true
	tank.hp = 0.0
	game.enemies.append(tank)
	game.update(DT)
	check(game.spit == 1, "Глотка запасает танк")
	game.boost = true
	game.was_boost = false
	var n: int = game.bullets.size()
	game.update(DT)
	check(game.spit == 0 and game.bullets.size() > n, "Глотка выплёвывает танк рывком")
	game.boost = false
	with_form("maw", "hunger")
	game.worm.hp = 40.0
	game.open_molt()
	check(game.worm.hp == 40.0, "Голод: линька не лечит")
	with_form("ram", "hammer")
	var near := foe("bunker", game.worm.x + 150, game.worm.y)
	game.enemies.append(near)
	game.strike_fx(foe("base", game.worm.x, game.worm.y), 10, true)
	check(near.hp == 9999.0 - 90, "Молот бьёт волной")
	with_form("ram", "wedge")
	game.strike_fx(game.enemies[0], 10, true)
	hp = game.worm.hp
	game.hit_head(10)
	check(game.ghost and game.worm.hp == hp, "Клин летит сквозь пули")
	game.hit_head(10, "взрыв")
	check(game.worm.hp < hp, "взрыв Клин всё же ранит")
	print("ошибок: ", failures)
	quit(1 if failures > 0 else 0)
	return true
