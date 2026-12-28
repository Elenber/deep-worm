extends SceneTree
## Замер, а не тест: бот проходит забеги целиком. По нему сверяем длину слоёв и сложность ступеней.
## Бот решает раз в LAG секунд и целится с промахом, но усталости и азарта у него нет.
## godot --headless --path . -s tests/run_bot.gd -- <ствол или main> <ступень> <первый забег> <забегов> [голова]

const Sleeper := preload("res://scripts/sleeper.gd")
const Goals := preload("res://scripts/goals.gd")
const DT := 1.0 / 60.0
const LAG := 0.25
const MISS := 28.0
const LIMIT := 700.0   # дольше — бот застрял, забег не засчитан

var game
var frame := 0
var think := 0.0
var aim := Vector2.ZERO
var side := 1.0

func _initialize() -> void:
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)

func near(list: Array):
	var best = null
	for e in list:
		if best == null or absf(e.x - game.worm.x) < absf(best.x - game.worm.x):
			best = e
	return best

func decide() -> void:
	var w: Dictionary = game.worm
	var at := Vector2(w.x, w.y)
	game.boost = false
	# круги артиллерии и свода: в сторону
	for q in game.warns:
		if at.distance_to(Vector2(q.x, q.y)) < 90:
			aim = at + Vector2(signf(w.vx + 0.1) * 200, 60)
			game.boost = w.heat < 70
			return
	for T in game.tails:
		var q := Vector2(T.segs[0].fx, T.segs[0].fy)
		if at.distance_to(q) < 420 and not game.at_bottom():
			aim = q
			game.boost = w.heat < 60
			return
	if not game.quest.is_empty() and Goals.left(game.quest) > 0:
		return quest(at)
	var boss = game.shown_boss()
	if boss and boss.has("deep"):
		return deep(boss, at)
	if boss and boss.pump and not boss.open:
		return pump(boss)
	var e = boss if boss else near(game.enemies.filter(func(q): return q.k == "base"))
	if e == null:
		aim = at + Vector2(200, 100)
		return
	if boss and not e.open:
		# ждать сбоку под землёй
		aim = Vector2(e.x + side * 230, e.y + 260)
		if absf(w.x - aim.x) < 50:
			side = -side if e.st != "drill" else side
		return
	if e.get("plate", false):
		aim = Vector2(e.x + side * 220, e.y + 62)
		if (aim.x - w.x) * side < 40:
			side = -side
		return
	var under: bool = absf(w.x - e.x) < 34 and w.y > e.y + 110
	var rising: bool = absf(w.x - e.x) < 60 and w.vy < -150
	if w.heat > 75 and not boss:
		aim = Vector2(e.x + side * 260, e.y + 330)
	elif under or rising:
		aim = Vector2(e.x, e.y - 220)
		game.boost = w.heat < 85
	else:
		aim = Vector2(e.x, e.y + 300)

## Особые цели: ближайшая труба, ближайшая машина с упреждением, ближайшая нота.
func quest(at: Vector2) -> void:
	var w: Dictionary = game.worm
	var q: Dictionary = game.quest
	match q.id:
		"pipes":
			var p = near(q.pipes.filter(func(p): return p.cut <= 0))
			if p == null:
				return
			if (p.x + side * 110 - w.x) * side < 30:
				side = -side
			aim = Vector2(p.x + side * 110, game.surface_at(p.x) + 270)
			if Goals.hot(q):
				aim.x = p.x + (120.0 if w.x > p.x else -120.0)
			game.boost = w.heat < 60 and absf(w.x - p.x) < 200 and not Goals.hot(q)
		"convoy":
			var e = near(game.enemies.filter(func(e): return e.has("cargo")))
			if e == null:
				aim = Vector2(Data.WW / 2.0 - q.dir * 1000 + side * 120, 700)
				if absf(w.x - aim.x) < 50:
					side = -side
				return
			var x: float = e.x + e.dir * 40
			var under: bool = absf(w.x - x) < 40 and w.y > e.y + 110
			if under or (absf(w.x - e.x) < 60 and w.vy < -150):
				aim = Vector2(x, e.y - 200)
				game.boost = w.heat < 85
			else:
				aim = Vector2(x + e.dir * 30, e.y + 260)
				game.boost = w.heat < 60 and absf(w.x - x) > 500
		"song":
			var best: Vector2 = at
			var bd := 1e9
			for n in q.notes:
				var d := at.distance_to(Vector2(n.x, n.y))
				if d < bd:
					bd = d
					best = Vector2(n.x, n.y)
			aim = best
			game.boost = w.heat < 60 and bd > 150

func pump(e: Dictionary) -> void:
	var w: Dictionary = game.worm
	var live = null
	for p in e.pipes:
		if p.cut <= 0 and (live == null or absf(e.x + p.off - w.x) < absf(e.x + live.off - w.x)):
			live = p
	var x: float = e.x + live.off
	if (x + side * 110 - w.x) * side < 30:
		side = -side
	aim = Vector2(x + side * 110, e.y + 280)
	if e.st == "drill":
		aim.x = x + (85.0 if w.x > x else -85.0)
	game.boost = w.heat < 60 and absf(w.x - x) < 90 and e.st != "drill"

func deep(e: Dictionary, at: Vector2) -> void:
	var w: Dictionary = game.worm
	var hunter = null
	for m in e.arms:
		if m.st == "stuck" and m.pts.size() > 8:
			aim = m.pts[mini(9, m.pts.size() - 1)]
			game.boost = w.heat < 70
			return
		if m.st != "rest" and (hunter == null or Vector2(m.x, m.y).distance_to(at) < Vector2(hunter.x, hunter.y).distance_to(at)):
			hunter = m
	aim = at + Vector2.from_angle(w.a) * 200
	if hunter == null:
		return
	var from := Vector2(hunter.x, hunter.y)
	var best := 1e9
	for i in 24:
		var p := at + Vector2.from_angle(i * TAU / 24) * 150
		if p.x < 100 or p.x > Data.WW - 100 or p.y < 140 or p.y > Data.WH - 100:
			continue
		var rock := 0
		for k in range(1, 12):
			rock += int(Sleeper.rock_at(game, lerpf(p.x, from.x, k / 12.0), lerpf(p.y, from.y, k / 12.0)) >= 14)
		var cost: float = -rock * 60.0 + absf(p.distance_to(from) - 330) + absf(Data.wrap_angle(i * TAU / 24 - w.a)) * 30
		if cost < best:
			best = cost
			aim = p
	game.boost = hunter.st == "lunge" and w.heat < 60

func molt() -> void:
	# лучший по связкам модуль в хвост, как подсказывает игра
	var opts: Array = game.own_mods()
	opts.shuffle()
	opts = opts.slice(0, 3)
	opts.sort_custom(func(a, b): return game.ui.best_gain(a) > game.ui.best_gain(b))
	game.worm.segs.append(game.mk_seg(opts[0]))

func play(shaft: String, step: int, s: int, head: String) -> void:
	seed(s)
	game.head_kind = head
	game.meta.act = 1 if shaft == "main" else 4
	game.meta.wake = 5
	game.meta.feats = {}
	game.meta.log = [{}]
	game.pick_shaft = shaft
	game.pick_wake = step
	game.begin("ambush")
	var t := 0.0
	var at := 0.0
	var secs: Array = []
	var hps: Array = []
	var lens: Array = []
	var kinds: Array = []
	var lost := false
	var kind := ""
	while t < LIMIT:
		if game.ui.ov_molt.visible or game.ui.ov_shard.visible:
			secs.append(roundi(t - at))
			hps.append(roundi(game.worm.hp))
			lens.append(game.worm.segs.size())
			kinds.append(kind + ("!" if lost else ""))
			kind = game.goal_next
			lost = false
			at = t
			molt()
			game.choose_route("boss" if game.layer + 1 == game.run_layers else "ore")
		if not game.running:
			break
		think -= DT
		if think <= 0:
			think = LAG
			decide()
			aim += Vector2(randf() - 0.5, randf() - 0.5) * MISS * 2
		game.mouse = aim - game.cam
		game.update(DT)
		lost = lost or (kind != "" and game.quest.is_empty())
		t += DT
	secs.append(roundi(t - at))
	print("row|%s|%d|%d|%s|%d|%s|%d|%s|%s|%s|%d|%s" % [shaft, step, s, head, int(game.won), game.layer, roundi(t), secs, hps, lens, game.run_tokens, "" if game.won else ("время" if t >= LIMIT else game.hurt_by)])
	print("goals|", "|".join(PackedStringArray(range(kinds.size()).filter(func(i): return kinds[i] != "").map(func(i): return "%s:%d" % [kinds[i], secs[i]]))))
	print("feats|", "|".join(PackedStringArray(game.run_feats)))

func _process(_dt: float) -> bool:
	frame += 1
	if frame != 3:
		return false
	game.set_process(false)
	game.mouse_override = Vector2.ZERO
	game.meta.merge({"tut": 1, "heads": {"drill": 1, "maw": 1, "ram": 1}, "closed": {"sand": 1, "crystal": 1, "ash": 1, "gas": 1}, "opts": {"sfx": 0.0, "amb": 0.0, "shake": 0.0, "pop": 0}}, true)
	var a := OS.get_cmdline_user_args()
	for i in int(a[3]):
		play(a[0], int(a[1]), int(a[2]) + i, a[4] if a.size() > 4 else "drill")
	quit()
	return true
