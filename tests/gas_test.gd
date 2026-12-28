extends SceneTree
## Газовый ствол: поджог, взрыв, цепочка, Комбайн, старые сохранения.
## godot --headless --path . -s tests/gas_test.gd

const Gas := preload("res://scripts/gas.gd")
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

func arena(layer: int) -> void:
	seed(4)
	game.pick_shaft = "gas"
	game.begin()
	for i in layer - 1:
		game.choose_route("ore")

## Один карман на глубине deep, червь далеко в стороне.
func pocket(deep: float, x := 1200.0) -> Dictionary:
	var q := {"x": x, "y": game.surface_at(x) + deep, "r": 55.0, "amt": 1.0, "fuse": 0.0, "ph": 0.0}
	game.gas = [q]
	game.enemies = []
	game.bullets = []
	game.worm.x = x + 900
	game.worm.y = 900.0
	game.was_boost = false
	return q

func burn(sec: float) -> void:
	for i in roundi(sec / DT):
		Gas.update(game, DT)

func _process(_dt: float) -> bool:
	frame += 1
	if frame != 3:
		return false
	game.set_process(false)
	game.mouse = Vector2(900, 500)
	game.meta.merge({"tokens": 0, "tut": 1, "act": 2, "closed": {}, "best": {}, "seen": {}, "log": [{}], "wake": 0, "feats": {},
		"opts": {"sfx": 0.0, "amb": 0.0, "shake": 1.0, "pop": 1}}, true)

	arena(1)
	check(game.gas.size() >= 10, "карманов хватает: %d" % game.gas.size())
	check(game.gas.all(func(q): return Vector2(q.x - game.worm.x, q.y - game.worm.y).length() > 250), "рядом со стартом газа нет")
	for b in game.enemies:
		if b.k == "base":
			check(game.gas.any(func(q): return absf(q.x - b.x) < 25 and Gas.vents(game, q)), "под базой карман")
	game.pick_shaft = "sand"
	game.begin()
	check(game.gas.is_empty(), "в других стволах газа нет")

	# поджог
	arena(1)
	var w: Dictionary = game.worm
	var q := pocket(200)
	w.x = q.x
	w.y = q.y
	burn(0.5)
	check(not Gas.lit(q) and q.amt == 1.0, "без рывка газ не горит")
	game.was_boost = true
	burn(0.1)
	check(Gas.lit(q), "рывок поджигает")
	w.x += 400
	game.was_boost = false
	w.hp = w.max
	for s in w.segs:
		s.x = w.x
		s.y = w.y
	burn(0.8)
	check(q.amt < 0.1 and w.hp == w.max, "кто проскочил, тот цел")
	Gas.light(game, q)
	check(not Gas.lit(q), "пустой карман не горит")
	burn(Gas.REFILL)
	check(q.amt == 1.0, "карман наполняется снова")
	w.x = q.x
	w.y = q.y
	Gas.light(game, q)
	burn(0.8)
	check(w.hp < w.max, "кто остался, того обожгло")

	# выстрел и струйка над карманом
	q = pocket(200)
	game.bullets = [game.mk_bullet(q.x, game.surface_at(q.x) - 12, 1.0, 0.0, false, 5, 1.0)]
	burn(DT)
	check(Gas.lit(q), "вражеский выстрел поджигает струйку")
	q = pocket(600)
	game.bullets = [game.mk_bullet(q.x, game.surface_at(q.x) - 12, 1.0, 0.0, false, 5, 1.0)]
	burn(DT)
	check(not Gas.lit(q), "глубокий карман с поверхности не поджечь")
	game.bullets = []

	# взрыв бьёт вверх
	q = pocket(200)
	game.add_base(q.x, false)
	var far: Dictionary = game.mk_enemy("tank", q.x + 300, game.surface_at(q.x + 300), 18.0)
	game.enemies.append(far)
	Gas.light(game, q)
	burn(0.8)
	var b: Dictionary = game.enemies[0]
	check(is_equal_approx(b.max - b.hp, Gas.DMG), "база над газом получила один удар: %d" % roundi(b.max - b.hp))
	check(far.hp == 18.0, "танк в стороне цел")

	# цепочка
	q = pocket(300)
	var near := {"x": q.x + 130, "y": q.y, "r": 55.0, "amt": 1.0, "fuse": 0.0, "ph": 0.0}
	game.gas.append(near)
	Gas.light(game, q)
	burn(0.8)
	check(Gas.lit(near), "соседний карман подхватывает")

	# Комбайн
	arena(4)
	check(game.enemies.any(func(e): return e.k == "boss" and not e.pump), "внизу Комбайн")
	q = pocket(200)
	var e: Dictionary = game.mk_harvester(q.x, 1000.0)
	game.enemies = [e]
	Gas.light(game, q)
	burn(0.8)
	check(e.st == "stuck" and e.open, "взрыв заклинил бур")
	e.st = "move"
	e.open = false
	q.amt = 1.0
	Gas.light(game, q)
	burn(0.8)
	check(e.st == "move", "второй раз подряд не клинит")
	e.hp = 1.0
	q.amt = 1.0
	Gas.light(game, q)
	burn(0.8)
	check(e.hp > 0, "добить Комбайн газом нельзя")

	# сохранение, где уже пройдено дно, а газового ствола не было
	game.meta.merge({"act": 4, "closed": {"sand": 1, "crystal": 1, "ash": 1}}, true)
	game.pick_shaft = ""
	check(game.shaft_choice() == "deep", "по умолчанию по-прежнему дно")
	arena(4)
	game.victory()
	check(int(game.meta.act) == 4 and game.meta.closed.size() == 4, "новый ствол не откатывает акт")
	check(game.ui.over_story.text == Story.WIN.late, "и рассказывает своё")
	print("ошибок: ", failures)
	quit(1 if failures > 0 else 0)
	return true
