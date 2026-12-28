extends SceneTree
## Особые цели слоёв: трубопровод, конвой, застывшая песня.
## godot --headless --path . -s tests/goals_test.gd

const Goals := preload("res://scripts/goals.gd")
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

## Второй слой песчаного ствола с нужной целью.
func arena(id: String, route := "ore") -> Dictionary:
	seed(5)
	game.pick_shaft = "sand"
	game.begin()
	game.goal_next = id
	game.choose_route(route)
	return game.quest

func bases() -> int:
	return game.enemies.filter(func(e): return e.k == "base").size()

func cargo() -> Array:
	return game.enemies.filter(func(e): return e.has("cargo"))

func finish() -> void:
	for i in 200:
		if game.running:
			game.worm.hp = game.worm.max
			game.update(DT)

func _process(_dt: float) -> bool:
	frame += 1
	if frame != 3:
		return false
	game.set_process(false)
	game.mouse = Vector2(900, 500)
	game.meta.merge({"tokens": 0, "tut": 1, "act": 1, "closed": {}, "best": {}, "seen": {}, "log": [], "wake": 0, "feats": {},
		"opts": {"sfx": 0.0, "amb": 0.0, "shake": 1.0, "pop": 1}}, true)

	# когда цели появляются
	game.begin()
	check(range(50).all(func(_i): return Goals.pick(game, 2) == ""), "в самом первом забеге только базы")
	game.meta.log = [{}]
	check(range(50).all(func(_i): return Goals.pick(game, 2) != ""), "потом второй слой скважины с целью")
	check(Goals.pick(game, 3) == "" and Goals.pick(game, 1) == "", "на первом слое и у босса целей нет")
	game.meta.act = 4
	game.meta.wake = 5
	for step in [0, 4]:
		game.pick_shaft = "deep"
		game.pick_wake = step
		var few := 9
		for i in 60:
			game.begin()
			for n in range(2, 6):
				var id := Goals.pick(game, n)
				if id != "":
					check(not game.tally.goals.has(id), "цель не повторяется") if game.tally.goals.has(id) else null
					game.tally.goals.append(id)
				if n == 5 or (n == 4 and step == 4):
					if id != "":
						check(false, "цель на слое с боссом")
			few = mini(few, game.tally.goals.size())
		check(few >= 1, "спуск, ступень %d: хотя бы одна цель за забег" % step)

	# линька показывает цель
	arena("")
	check(game.quest.is_empty() and bases() == 3, "без цели слой обычный")
	game.goal_next = ""
	game.tally.goals = ["pipes", "song"]
	while game.goal_next == "":
		game.open_molt()
	check(game.goal_next == "convoy" and game.ui.molt_goal.visible and game.ui.molt_goal.text.contains("Конвой"), "цель видно на линьке")

	# трубопровод
	var q := arena("pipes")
	var w: Dictionary = game.worm
	check(q.pipes.size() == 4 and bases() == 1 and game.ui.bossbar.visible, "четыре трубы и одна база")
	var cross := func(p: Dictionary, dash: bool) -> void:
		p.cd = 0.0
		p.side = -1.0
		w.x = p.x + 5
		w.y = game.surface_at(p.x) + 250
		game.was_boost = dash
		Goals.update(game, DT)
	cross.call(q.pipes[0], false)
	check(q.done == 0, "укус без рывка трубу не рвёт")
	cross.call(q.pipes[0], false)
	check(q.done == 1, "второй рвёт")
	q.pipes[0].cut = 0.01
	w.x = q.pipes[2].x + 200
	Goals.update(game, DT)
	check(q.done == 0, "трубу чинят")
	for line in 3:
		check(q.line == line, "ветка %d" % (line + 1))
		for p in q.pipes:
			cross.call(p, true)
	check(Goals.left(q) == 0, "все три ветки перекрыты")
	q.line = 2
	Goals.lay(q)
	w.hp = w.max
	w.x = q.pipes[0].x
	Goals.blow(game, q)
	check(w.hp < w.max, "со второй ветки выброс бьёт у трубы")
	q.done = q.need
	game.update(DT)
	check(game.running and game.clear_t == 0.0, "база держит слой")
	for b in game.enemies:
		if b.k == "base":
			b.hp = 0.0
	var tokens: int = game.run_tokens
	var feats: int = game.run_feats.size()
	finish()
	check(game.ui.ov_molt.visible and game.run_tokens - tokens - 2 * (game.run_feats.size() - feats) == 2, "цель даёт два жетона и линьку")

	# конвой
	q = arena("convoy")
	for i in 60 * 70:
		game.worm.hp = game.worm.max
		Goals.update(game, DT)
	check(cargo().size() == 12 and q.left == 0 and cargo()[0].dir == -cargo()[11].dir, "двенадцать машин с двух сторон")
	var e: Dictionary = cargo()[0]
	var x: float = e.x
	Goals.drive(game, e, 1.0)
	check((e.x - x) * e.dir > 40, "машина едет к краю")
	w = game.worm
	w.x = e.x
	w.y = e.y + 10
	w.vy = -400.0
	game.breach_strike(false)
	check(e.hp <= 0, "удар снизу останавливает машину")
	game.enemies = cargo()
	w.x = 1800.0
	w.y = 900.0
	game.update(DT)
	check(q.done == 1, "остановка засчитана")
	for c in cargo().slice(0, 4):
		c.gone = true
	Goals.update(game, DT)
	check(game.quest.is_empty() and bases() == 2 and cargo().is_empty(), "упустил четверых: пришли две базы")
	game.update(DT)
	check(game.running and game.clear_t == 0.0, "слой не засчитан сам собой")
	for b in game.enemies:
		if b.k == "base":
			b.hp = 0.0
	tokens = game.run_tokens
	feats = game.run_feats.size()
	finish()
	check(game.ui.ov_molt.visible and game.run_tokens - tokens - 2 * (game.run_feats.size() - feats) == 1, "после провала обычная награда")

	# песня
	q = arena("song")
	w = game.worm
	check(q.notes.size() == 2 and q.notes.all(func(n): return Vector2(n.x - w.x, n.y - w.y).length() > 800), "две ноты вдалеке")
	check(q.notes.all(func(n): return n.y > game.surface_at(n.x) + 100), "ноты под землёй")
	for i in Goals.NOTES:
		w.x = q.notes[0].x
		w.y = q.notes[0].y
		Goals.update(game, DT)
	check(q.done == 11 and Goals.left(q) == 0, "одиннадцать нот собраны")
	q = arena("song")
	for i in 60 * 110:
		if game.quest.is_empty():
			break
		w.x = 100.0
		w.y = 1200.0
		Goals.update(game, DT)
		for d in game.enemies:
			if d.has("thief"):
				Goals.thief(game, d, DT)
	check(game.quest.is_empty() and bases() == 3, "копатели без присмотра разбивают песню")
	q = arena("song", "elite")
	check(game.enemies.any(func(b): return b.k == "base" and b.elite), "элита остаётся на слое с целью")

	# ступени: базы после провала тоже с плитами
	game.wake = 2
	game.enemies = []
	Goals.fail(game, "Проверка.")
	check(bases() == 2 and game.enemies.all(func(b): return b.plate), "плиты есть и на базах после провала")
	print("ошибок: ", failures)
	quit(1 if failures > 0 else 0)
	return true
