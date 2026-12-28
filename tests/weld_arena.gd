extends SceneTree
## Замер, а не тест: одинаковые сборки со сваркой и без неё на арене с танками.
## Рельеф, танки и правило движения курсора в паре одинаковы. Голова не умирает, роста нет.
## godot --headless --path . -s tests/weld_arena.gd -- <сборка> <число арен> <первая арена> [plainhp]

const DT := 1.0 / 30.0
const LIMIT := 90.0
const TANKS := 5
const SPAN := 450.0   # полуширина арены
## сборка: [модули, пары для сварки по очереди]
const BUILDS := {
	"start": [["gun", "gun", "gen", "gun", "armor"], [[0, 1]]],
	"guns": [["gun", "gun", "gun", "gun", "gun", "gun"], [[0, 1]]],
	"long": [["gun", "gun", "gen", "gun", "gun", "armor", "flak", "flak"], [[0, 1], [5, 6]]],
	"mixed": [["gun", "armor", "flak", "gen", "gun", "flak"], [[4, 0]]],
}

var game
var frame := 0
var plain_hp := false  # вариант: сварка не добавляет прочности

func run(build: String, welded: bool, s: int) -> Dictionary:
	seed(s)
	game.layer = 2
	game.route = "ore"
	game.worm = game.new_worm()
	game.start_layer()
	game.enemies = []
	for i in TANKS:
		game.enemies.append(game.mk_tank(Data.WW / 2.0 - SPAN + 2 * SPAN * i / (TANKS - 1)))
	var w: Dictionary = game.worm
	w.segs = BUILDS[build][0].map(func(k): return game.mk_seg(k))
	if welded:
		for p in BUILDS[build][1]:
			game.welds_left = 1
			if not game.weld(p[0], p[1]):
				printerr("сварка не удалась: ", build, p)
		if plain_hp:
			for q in w.segs:
				q.max = game.mk_seg(q.t).max
				q.hp = q.max
	w.need = 1e9
	game.running = true
	game.boost = false
	game.cam = Vector2(w.x, w.y) - game.get_viewport_rect().size / 2
	seed(s + 100000)
	var full: int = w.segs.size()
	var t := 0.0
	var cuts := 0
	while t < LIMIT and not game.enemies.is_empty():
		# курсор волной проходит рядом с ближайшим танком: нырок, выход, нырок
		var goal: Dictionary = game.enemies[0]
		for e in game.enemies:
			if absf(e.x - w.x) < absf(goal.x - w.x):
				goal = e
		var x := clampf(goal.x + sin(t * 1.1) * 160, 50, Data.WW - 50)
		var y: float = game.surface_at(x) + 60 + sin(t * 1.9) * 260
		game.mouse = Vector2(x, y) - game.cam
		w.hp = w.max
		var n: int = w.segs.size()
		game.update(DT)
		if w.segs.size() < n:
			cuts += 1
		t += DT
	return {"t": t, "cuts": cuts, "kept": float(w.segs.size()) / full, "left": game.enemies.size()}

func mean_se(a: Array) -> Array:
	var m := 0.0
	for v in a:
		m += v
	m /= a.size()
	var q := 0.0
	for v in a:
		q += (v - m) * (v - m)
	return [m, sqrt(q / maxf(1, a.size() - 1) / a.size())]

func _initialize() -> void:
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)

func _process(_dt: float) -> bool:
	frame += 1
	if frame != 2:
		return false
	game.set_process(false)
	game.meta.tut = 1
	var args := OS.get_cmdline_user_args()
	var build: String = args[0] if args.size() > 0 else "start"
	var n := int(args[1]) if args.size() > 1 else 10
	var first := int(args[2]) if args.size() > 2 else 0
	plain_hp = args.has("plainhp")
	var rows := {false: [], true: []}
	for s in range(first, first + n):
		for welded in [false, true]:
			var r := run(build, welded, s)
			rows[welded].append(r)
			print("row,%s,%d,%d,%.2f,%d,%.3f,%d" % [build, s, int(welded), r.t, r.cuts, r.kept, r.left])
	for k in ["t", "cuts", "kept", "left"]:
		var a: Array = rows[false].map(func(r): return float(r[k]))
		var b: Array = rows[true].map(func(r): return float(r[k]))
		var d: Array = []
		for i in n:
			d.append(b[i] - a[i])
		var md := mean_se(d)
		print("%s %s: без %.2f, со сваркой %.2f, разница %+.2f ± %.2f" % [build, k, mean_se(a)[0], mean_se(b)[0], md[0], md[1]])
	quit()
	return false
