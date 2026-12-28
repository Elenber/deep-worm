extends SceneTree
## Насос, новые осколки, сплавы и модули.
## godot --headless --path . -s tests/pump_test.gd

const Pump := preload("res://scripts/pump.gd")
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

func arena(shaft: String, segs: Array, shards: Array = []) -> Dictionary:
	seed(7)
	game.pick_shaft = shaft
	game.begin()
	game.layer = game.run_layers - 1
	game.choose_route("boss")
	game.worm.segs = segs.map(func(t): return game.mk_seg(t))
	game.shards = shards
	return game.enemies.filter(func(e): return e.k == "boss")[0]

func put(x: float, y: float, a: float) -> void:
	var w: Dictionary = game.worm
	w.x = x
	w.y = y
	w.a = a
	w.vx = cos(a) * 200
	w.vy = sin(a) * 200

func foe(kind: String, x: float, y: float) -> Dictionary:
	return game.mk_enemy(kind, x, y, 9999.0, {"cd": 99.0, "spawn": 99.0, "elite": false, "a": 0.0, "ph": 0.0})

## Простой игрок: грызёт ближайшую целую трубу, уходит от выброса, бьёт снизу в открытое днище.
func bot(limit: float) -> Dictionary:
	var t := 0.0
	var res := {"t": 0.0, "opens": 0, "left": 1.0}
	var was := false
	var goal := 1.0
	while t < limit and game.running and not game.won:
		var w: Dictionary = game.worm
		var e: Dictionary = game.enemies.filter(func(q): return q.k == "boss")[0]
		if e.open and not was:
			res.opens += 1
		was = e.open
		res.left = e.hp / e.max
		var to: Vector2
		game.boost = false
		if e.open:
			var under: bool = absf(w.x - e.x) < 40 and w.y > e.y + 120
			to = Vector2(e.x, e.y - 200) if under or (absf(w.x - e.x) < 60 and w.vy < -100) else Vector2(e.x, e.y + 320)
			game.boost = under and w.heat < 80
		else:
			var live: Array = e.pipes.filter(func(p): return p.cut <= 0)
			live.sort_custom(func(a, b): return absf(e.x + a.off - w.x) < absf(e.x + b.off - w.x))
			var x: float = e.x + live[0].off
			if absf(w.x - (x + goal * 110)) < 40:
				goal = -goal
			to = Vector2(x + goal * 110, e.y + 280)
			if e.st == "drill":
				to.x = e.x + live[0].off + (85.0 if w.x > x else -85.0)
			game.boost = w.heat < 60 and absf(w.x - x) < 90 and e.st != "drill"
		game.mouse = to - game.cam
		game.update(DT)
		t += DT
	res.t = t
	return res

func _process(_dt: float) -> bool:
	frame += 1
	if frame != 3:
		return false
	game.set_process(false)
	game.meta.merge({"tut": 1, "act": 2, "closed": {}, "best": {}, "seen": {}, "log": [],
		"opts": {"sfx": 0.0, "amb": 0.0, "shake": 1.0, "pop": 1}}, true)

	# какой босс где
	check(not arena("sand", []).pump, "в песчаном стволе комбайн")
	check(arena("ash", []).pump, "в пепельном стволе Насос")
	var e := arena("crystal", [])
	check(e.pump and Pump.alive(e) == 3, "в кристальном стволе Насос с тремя трубами")

	# укусы: без рывка два, с рывком один
	var w: Dictionary = game.worm
	var y: float = e.y + 250
	for i in 2:
		e.pulse = 9.0
		put(e.x + 170 - 14, y, 0.0)
		e.pipes[2].cd = 0.0
		e.pipes[2].side = -1.0
		w.x = e.x + 175
		game.was_boost = false
		Pump.update(game, e, DT)
		check((e.pipes[2].cut > 0) == (i == 1), "укус %d" % (i + 1))
	for k in 2:
		w.x = e.x + e.pipes[k].off + 5
		e.pipes[k].side = -1.0
		game.was_boost = true
		Pump.update(game, e, DT)
	check(e.open, "три трубы открывают днище")
	var hp: float = e.hp
	put(e.x, e.y + 60, -PI / 2)
	w.vy = -500.0
	w.y = e.y - 2
	game.belly_strike(e.y + 30, true)
	check(e.hp < hp, "удар снизу бьёт Насос")
	e.t = 0.0
	Pump.update(game, e, DT)
	check(not e.open and Pump.alive(e) == 3, "после окна трубы целы")
	e.pipes[0].cut = 0.01
	Pump.update(game, e, DT)
	check(e.pipes[0].cut <= 0 and e.pipes[0].hp == Pump.PIPE_HP, "труба чинится")

	# выброс
	w.hp = w.max
	w.x = e.x + 170
	w.y = y
	Pump.blow(game, e)
	check(w.hp < w.max, "выброс бьёт у целой трубы")
	w.hp = w.max
	w.x = e.x + 85
	Pump.blow(game, e)
	check(w.hp == w.max, "между трубами безопасно")
	w.x = e.x + 170
	e.pipes[2].cut = 5.0
	Pump.blow(game, e)
	check(w.hp == w.max, "перегрызенная труба молчит")
	arena("ash", [])
	for i in 900:
		game.worm.hp = game.worm.max
		game.mouse = Vector2(700, 600)
		game.update(DT)
	check(game.enemies.any(func(q): return q.k == "digger"), "Насос в пепельном стволе зовёт копателей")

	# бой целиком
	for sh in ["crystal", "ash"]:
		arena(sh, ["gun", "rocket", "gun", "armor", "cooler", "flak"])
		var r := bot(150.0)
		print("бой %s: %.0f с, окон %d, победа %s, у босса %d%%, жизнь %d, добил %s, точных %d из %d" % [sh, r.t, r.opens, game.won, roundi(r.left * 100), game.worm.hp, game.hurt_by, game.boss_hits, game.boss_strikes])
		check(r.opens > 0, "простой игрок открывает днище (%s)" % sh)

	# осколки
	e = arena("crystal", ["gun", "gun", "rocket", "gun"], ["heart", "weave", "mend", "vein", "flare"])
	check(game.runs() == [true, true, false, true], "«Через одного» собирает тройку")
	game.shards = []
	check(not game.runs().has(true), "без осколка тройки нет")
	game.shards = ["heart"]
	game.heart_used = false
	game.hit_head(9999)
	check(game.running and game.worm.segs.size() == 2 and game.worm.hp > 0, "второе сердце спасает один раз")
	game.hit_head(9999)
	check(not game.running, "второй раз не спасает")
	arena("crystal", ["gun"], ["mend"])
	game.enemies = [foe("base", 200, 0)]
	check(is_equal_approx(game.ore_mult(), 0.7), "«Затянуть раны» замедляет рост")
	arena("crystal", ["gun"], ["flare"])
	w = game.worm
	var b := foe("base", w.x + 60, w.y)
	game.enemies = [b]
	w.heat = 105.0
	w.oh = false
	game.boost = true
	w.air = true
	game.update(DT)
	check(b.hp < 9999.0, "выброс при перегреве бьёт рядом")
	game.boost = false
	game.shards = ["choice"]
	game.open_molt()
	check(game.hidden_mod != "" and game.ui.ov_molt.visible, "на линьке есть скрытый модуль")
	game.hidden_mod = ""

	# модули
	arena("crystal", ["spikes", "saver", "gun"], [])
	w = game.worm
	game.enemies = [foe("base", 200, 0)]
	var n: int = game.bullets.size()
	w.segs[0].cd = 0.0
	game.hit_seg(0, 5)
	check(game.bullets.size() >= n + 10, "шипы отвечают дробью")
	var before: float = game.seg_dr(2)
	w.segs[1].save = 4
	check(game.seg_dr(2) < before, "копилка защищает соседа")
	w.segs = ["mirror", "hive", "cutter", "decoy", "depth", "anchor"].map(func(t): return game.mk_seg(t))
	game.hit_seg(1, 20)
	check(w.segs[0].ch > 0, "зеркало запасает урон")
	var near := foe("bunker", w.x + 120, w.y - 60)
	game.enemies = [near]
	for i in 240:
		w.hp = w.max
		game.mouse = Vector2(near.x, near.y + 260) - game.cam
		game.update(DT)
	check(w.segs[1].ch > 1.0, "улей копит ракеты под землёй")
	check(near.hp < 9999.0, "зеркало возвращает урон")
	check(not game.decoys.is_empty(), "приманка стучит")
	var mole := foe("digger", w.x + 150, w.y)
	game.enemies = [mole]
	for i in 240:
		w.hp = w.max
		game.update(DT)
	check(mole.hp < 9999.0, "глубинные бомбы находят копателя")
	for k in Data.MODS:
		check(game.Art.tex("seg_" + k) != null, "есть картинка для %s" % k)
	print("ошибок: ", failures)
	quit(1 if failures > 0 else 0)
	return true
