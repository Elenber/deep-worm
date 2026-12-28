extends SceneTree
## Тест сварки сегментов на линьке.
## godot --headless --path . -s tests/weld_test.gd

var game
var frame := 0
var failures: Array = []

func check(cond: bool, what: String) -> void:
	if not cond:
		failures.append(what)
		printerr("FAIL: ", what)
	else:
		print("ok: ", what)

func body(kinds: Array) -> void:
	game.worm.segs = kinds.map(func(k): return game.mk_seg(k))
	game.open_molt()

func kinds() -> Array:
	return game.worm.segs.map(func(s): return game.seg_letter(s))

func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.01

## Один выстрел сегмента i по танку рядом: [сумма урона пуль, нагрев].
func fire(i: int) -> Array:
	var w: Dictionary = game.worm
	var e: Dictionary = game.mk_tank(w.x + 150)
	e.y = 60.0
	e.hp = 9999.0
	e.cd = 999.0
	game.enemies = [e]
	game.bullets = []
	w.x = e.x - 150
	w.y = 60.0
	w.vx = 0.0
	w.vy = 0.0
	w.air = true
	w.oh = false
	w.heat = 50.0
	w.trail = [Vector2(w.x, w.y), Vector2(w.x - 400, w.y)]
	for s in w.segs:
		s.cd = 99.0
	w.segs[i].cd = 0.0
	game.update(0.001)
	var d := 0.0
	for b in game.bullets:
		d += b.d
	return [d, w.heat - 50.0, e]

func weld_checks() -> void:
	game.set_process(false)
	game.meta.tut = 1
	game.meta.act = 1
	game.begin()
	# клики на линьке
	body(["gun", "gen", "gun", "gun", "armor"])
	check(game.ui.weld_lbl.text.contains("Пушка"), "подсказка называет пару")
	game.ui._on_body(0)
	game.ui._on_body(1)
	check(kinds() == ["Г", "П", "П", "П", "Б"], "разные сегменты меняются местами")
	check(game.runs()[1], "до сварки тройка есть")
	game.ui._on_body(1)
	game.ui._on_body(3)
	check(kinds() == ["Г", "П", "П+", "Б"], "пара сварена на месте второго клика: %s" % [kinds()])
	check(not game.runs().has(true), "сваренный — одно звено, тройка пропала")
	check(near(game.worm.segs[2].max, 45) and near(game.worm.segs[2].hp, 45), "прочность 45")
	game.ui._on_body(1)
	game.ui._on_body(2)
	check(kinds() == ["Г", "П+", "П", "Б"], "вторая сварка за линьку не срабатывает, сегменты меняются")
	game.open_molt()
	check(not game.can_weld(1, 2), "сваренный с обычным не варится")
	game.worm.segs[2].pw = Data.WELD_POWER
	check(not game.can_weld(1, 2), "два сваренных не варятся")
	check(not game.can_weld(0, 0) and not game.can_weld(0, 9), "сам с собой и за краем не варится")
	# тройка со сваренным звеном
	body(["gun", "gun", "gun", "gun"])
	game.weld(0, 1)
	check(game.runs() == [true, true, true], "П+ П П — тройка")
	# оружие: урон и жар
	for k in ["gun", "flak", "rocket", "mines"]:
		body([k, "sonar"])
		var a := fire(0)
		body([k, k, "sonar"])
		game.weld(1, 0)
		var b := fire(0)
		check(a[0] > 0 and near(b[0] / a[0], 1.5), "%s: урон ×1.5 (%.1f -> %.1f)" % [k, a[0], b[0]])
		check(absf((b[1] + 0.006) / (a[1] + 0.006) - 1.5) < 0.02, "%s: жар ×1.5" % k)
	body(["laser", "sonar"])
	var la := 9999.0 - float(fire(0)[2].hp)
	body(["laser", "laser", "sonar"])
	game.weld(1, 0)
	var lb := 9999.0 - float(fire(0)[2].hp)
	check(la > 0 and absf(lb / la - 1.5) < 0.1, "laser: урон ×1.5")
	# пассивные модули
	body(["gun", "armor", "armor"])
	game.weld(2, 1)
	check(near(game.seg_dr(0), 0.55) and near(game.worm.segs[1].max, 135), "броня: сосед −45%, прочность 135")
	body(["magnet", "magnet"])
	game.weld(1, 0)
	check(near(game.ore_mult(), 1.6), "магнит: +60% руды")
	body(["sonar", "sonar"])
	game.weld(1, 0)
	check(near(game.ore_mult(), 1.375), "сонар: +37.5% руды")
	body(["shield", "shield"])
	game.weld(1, 0)
	game.hit_seg(0, 50)
	check(near(game.worm.segs[0].sh, 10) and near(game.worm.segs[0].hp, 45), "щит поглощает 60")
	body(["gun", "gen", "gen"])
	game.weld(2, 1)
	fire(1)
	check(absf(99.0 - game.worm.segs[0].cd - 0.0019) < 0.0002, "генератор: сосед чаще на 90%")
	body(["gun", "cooler", "cooler"])
	game.weld(2, 1)
	var c := fire(0)
	check(absf(c[1] - 0.5) < 0.02, "охладитель: сосед греет вчетверо меньше: %.3f" % c[1])
	# отрыв и подбор хвоста
	body(["gen", "armor", "gun", "gun"])
	game.weld(2, 3)
	game.enemies = []
	game.tails = []
	game.hit_seg(1, 9999)
	check(game.tails.size() == 1 and game.worm.segs.size() == 1, "хвост со сваренным сегментом оторван")
	var q: Dictionary = game.tails[0].segs[0]
	q.fx = game.worm.x
	q.fy = game.worm.y
	game.update(0.001)
	check(kinds() == ["Г", "П+"] and near(game.worm.segs[1].max, 45), "подобранный сегмент остался сваренным")
	game.meta.act = 1
	game.begin()
	check(game.worm.segs.all(func(s): return s.pw == 1.0), "новый забег без сварки")

func _initialize() -> void:
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)

func _process(_dt: float) -> bool:
	frame += 1
	if frame == 2:
		weld_checks()
		print("Ошибок: ", failures.size())
		quit(1 if failures.size() > 0 else 0)
	return false
