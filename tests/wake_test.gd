extends SceneTree
## Пробуждение и подвиги.
## godot --headless --path . -s tests/wake_test.gd

const Sleeper := preload("res://scripts/sleeper.gd")
const Wake := preload("res://scripts/wake.gd")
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

func descend(step: int, layer := 1) -> void:
	seed(11)
	game.meta.wake = 5
	game.pick_shaft = "deep"
	game.pick_wake = step
	game.begin()
	if layer > 1:
		game.layer = layer - 1
		game.choose_route("ore")

func hollow() -> int:
	var n := 0
	for x in range(0, Data.GW, 3):
		for y in range(game.surf[x] + 9, Data.GH - 3):
			n += int(game.get_cell(x, y) == 0)
	return n

func _process(_dt: float) -> bool:
	frame += 1
	if frame != 3:
		return false
	game.set_process(false)
	game.mouse = Vector2(900, 500)
	game.meta.merge({"tokens": 0, "tut": 1, "act": 3, "closed": {"sand": 1, "crystal": 1, "ash": 1}, "best": {}, "seen": {}, "log": [],
		"wake": 0, "feats": {}, "faces": {}, "opts": {"sfx": 0.0, "amb": 0.0, "shake": 1.0, "pop": 1}}, true)

	# открытие ступеней
	game.pick_shaft = "deep"
	game.ui.show_menu()
	check(not game.ui.wake_row.visible and game.wake_choice() == 0, "до развязки Пробуждения нет")
	game.begin()
	check(game.wake == 0, "первый спуск без ступени")
	game.victory()
	game.ui.finale_step(9)
	game.ui.show_menu()
	check(game.ui.wake_row.visible and game.wake_choice() == 1, "после развязки открыта первая ступень")
	for n in range(1, 6):
		game.pick_shaft = "deep"
		game.begin()
		check(game.wake == n, "спуск на ступени %d" % n)
		game.victory()
		check(int(game.meta.wake) == n and not game.ui.ov_fin.visible, "ступень %d пройдена" % n)
	check(game.ui.over_story.text == Story.WIN.vigil, "у пятой ступени своя концовка")
	check(game.meta.feats.has("vigil"), "подвиг за пятую ступень")
	game.pick_wake = 2
	game.begin()
	game.victory()
	check(int(game.meta.wake) == 5, "повтор ступени ничего не откатывает")
	game.pick_shaft = "sand"
	game.begin()
	check(game.wake == 0, "в стволах Пробуждения нет")

	# 1: толчки
	descend(1)
	var w: Dictionary = game.worm
	for x in range(900, 2700, 5):
		game.carve(x, 900, 5, false)
	var before := hollow()
	game.quake.t = 0.01
	Wake.update(game, DT)
	check(game.warns.size() >= 3 or w.air, "толчок сыплет свод рядом с червём")
	for i in 25:
		Wake.update(game, DT)
	var after := hollow()
	check(after < before * 0.8 and after > before * 0.1, "завалена часть нор: было %d, стало %d" % [before, after])
	check(game.quake.count == 1 and game.quake.t > 50, "следующий толчок через минуту")
	check(not game.enemies.any(func(e): return e.get("plate", false)), "на первой ступени плит нет")
	var t0 := Time.get_ticks_usec()
	Wake.strike(game, game.quake)
	var costs: Array = []
	while game.quake.row >= 0:
		t0 = Time.get_ticks_usec()
		Wake.collapse(game, game.quake)
		costs.append(Time.get_ticks_usec() - t0)
	# середина, а не худший: тесты идут рядом с другими процессами
	costs.sort()
	print("обвал: кадр %.1f мс, худший %.1f мс" % [costs[costs.size() / 2] / 1000.0, costs[-1] / 1000.0])
	check(costs[costs.size() / 2] < 8000, "обвал не роняет кадры")

	# 2: плиты
	descend(2)
	w = game.worm
	var e: Dictionary = game.enemies.filter(func(q): return q.k == "base")[0]
	w.x = e.x
	w.y = e.y + 5
	w.vx = 0.0
	w.vy = -500.0
	game.breach_strike(true)
	check(e.hp == e.max and e.plate, "плита держит удар снизу")
	w.air = true
	w.y = e.y + Wake.PLATE_Y
	Wake.update(game, DT)
	check(e.plate, "проход вверх плиту не снимает")
	w.vx = 300.0
	w.vy = 20.0
	Wake.update(game, DT)
	check(not e.plate, "проход сбоку снимает плиту, даже в воронке")
	w.y = e.y + 5
	w.vy = -500.0
	game.breach_strike(true)
	check(e.hp < e.max, "без плиты удар проходит")

	# 3: длина ускоряет толчки
	descend(2)
	game.worm.segs = range(15).map(func(_i): return game.mk_seg("armor"))
	check(Wake.interval(game) == 60.0, "до третьей ступени длина не важна")
	game.wake = 3
	check(Wake.interval(game) < 45.0, "15 сегментов: толчок каждые %.0f с" % Wake.interval(game))
	game.worm.segs.resize(5)
	check(Wake.interval(game) == 60.0, "короткий червь толчков не ускоряет")

	# 4: две машины
	descend(4, 3)
	game.open_molt()
	check(game.ui.routes_box.get_child_count() == 1, "перед двумя машинами выбора пути нет")
	game.choose_route("duo")
	var boss: Array = game.enemies.filter(func(q): return q.k == "boss")
	check(boss.size() == 2 and boss[0].pump and not boss[1].pump, "на четвёртом слое Насос и Комбайн")
	check(not game.enemies.any(func(q): return q.k == "base"), "баз на этом слое нет")
	for i in 1500:
		game.worm.hp = game.worm.max
		game.update(DT)
	check(boss[1].x > boss[0].x + 200, "машины не налезают друг на друга")
	var tokens: int = game.run_tokens
	var feats: int = game.run_feats.size()
	boss[0].hp = 0.0
	game.update(DT)
	check(not game.won and game.run_tokens == tokens and game.running, "одна машина — ещё не всё")
	boss[1].hp = 0.0
	game.update(DT)
	check(not game.won and game.run_tokens - (game.run_feats.size() - feats) * 2 == tokens + 4, "вторая даёт награду, забег идёт дальше")
	for i in 200:
		if game.running:
			game.worm.hp = game.worm.max
			game.update(DT)
	check(game.ui.ov_molt.visible, "после двух машин линька")
	game.choose_route("boss")
	check(game.at_bottom(), "и дальше на дно")

	# 5: линька и вторая стадия
	descend(5)
	game.worm.hp = 40.0
	game.worm.segs[0].hp = 1.0
	game.open_molt()
	check(game.worm.hp == 55.0 and game.worm.segs[0].hp == 16.0, "линька лечит вдвое меньше")
	check(game.ui.molt_story.text == Story.WAKE_MOLT, "линька предупреждает")
	descend(5, 5)
	e = game.enemies[0]
	var m: Dictionary = e.arms[0]
	for pass_n in 2:
		e.hp = 1.0
		m.st = "stuck"
		m.pts = range(12).map(func(i): return Vector2(1000 + i * 14, 600))
		m["at"] = 5
		Sleeper.bite(game, e, m)
		if pass_n == 0:
			check(e.hp == e.max * Sleeper.SECOND and e.stage == 2 and Sleeper.want(e) == 3, "Спящий поднимается второй раз")
	check(e.hp <= 0, "второй раз — насовсем")

	# подвиги
	game.meta.feats = {}
	descend(0)
	tokens = int(game.meta.tokens)
	game.feat("long")
	game.feat("long")
	check(int(game.meta.tokens) == tokens + 2 and game.run_feats == ["long"], "подвиг даёт два жетона один раз")
	game.update(DT)
	check(not game.meta.feats.has("triple"), "стартовое тело тройкой не считается")
	game.worm.segs = ["armor", "armor", "armor"].map(func(t): return game.mk_seg(t))
	game.update(DT)
	check(game.meta.feats.has("triple"), "тройка")
	game.boss_time = 30.0
	game.worm.hp = 10.0
	game.boss_strikes = 2
	game.boss_hits = 2
	game.boss_feats({"k": "boss"})
	check(["core", "slim", "bare", "edge", "swift"].all(func(k): return game.meta.feats.has(k)), "пять подвигов за бой с боссом")
	game.tally.outs = 3
	game.tally.hurt = false
	game.layer = 2
	game.layer_feats()
	check(game.meta.feats.has("hidden") and game.meta.feats.has("whole"), "подвиги за слой")
	game.meta.faces = {"maw": 1, "ram": 1}
	game.victory()
	check(["faces", "cold", "silent"].all(func(k): return game.meta.feats.has(k)), "подвиги за победу")
	check(game.ui.over_feats.visible and Data.FEATS.size() == 20, "итоги перечисляют подвиги, всего их 20")
	game.ui.show_menu()
	game.ui.show_feats()
	check(game.ui.feats_box.get_child_count() == 20, "экран подвигов")

	# старое сохранение без новых полей
	var f := FileAccess.open(game.META_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"tokens": 3, "tut": 1, "act": 4, "closed": {"sand": 1, "crystal": 1, "ash": 1}}))
	f.close()
	var old = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	old.load_meta()
	check(old.meta.feats.is_empty() and int(old.meta.wake) == 0 and old.wake_open() == 1, "старое сохранение читается")
	old.free()
	print("ошибок: ", failures)
	quit(1 if failures > 0 else 0)
	return true
