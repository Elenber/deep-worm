extends Node2D
## Симуляция и отрисовка забега. Порт логики из prototypes/worm/index.html.

const C := Data.C
const GW := Data.GW
const GH := Data.GH
const WW := Data.WW
const WH := Data.WH
const SP := Data.SP
const META_PATH := "user://deepworm-meta.json"

@onready var ui = $UI

const Gas := preload("res://scripts/gas.gd")
const Goals := preload("res://scripts/goals.gd")
const Wake := preload("res://scripts/wake.gd")
const Sleeper := preload("res://scripts/sleeper.gd")
const Pump := preload("res://scripts/pump.gd")
const Art := preload("res://scripts/art.gd")

var font_title: Font = preload("res://assets/fonts/RussoOne-Regular.ttf")
var font_body: Font = preload("res://assets/fonts/Rubik.ttf")

# ---------- мир ----------
var grid := PackedByteArray()
var surf := PackedInt32Array()
var terrain_tex: ImageTexture
var ground: Node2D        # земля: рисует scripts/ground.gdshader по сетке клеток
var bg: Node2D            # небо и дальний план, под землёй
var view_off := Vector2.ZERO
var dirty := true
var seed_v := 1
var biome: Dictionary = Data.BIOMES[0]
var sand_active := {}   # колонка -> сколько ещё кадров её проверять

# ---------- состояние ----------
var meta := {"tokens": 0, "heads": {"drill": 1}, "mods": {"gun": 1, "flak": 1, "rocket": 1, "gen": 1, "armor": 1, "magnet": 1}, "tut": 0,
	"wake": 0, "feats": {}, "faces": {},
	"act": 1, "closed": {}, "frag": 0, "forms": {}, "form": {}, "shards": {"ambush": 1, "chill": 1}, "log": [],
	"opts": {"sfx": 0.8, "amb": 0.6, "shake": 1.0, "pop": 1}}
var texts: Array = []
var tails: Array = []
var warns: Array = []
var enemies: Array = []
var bullets: Array = []
var parts: Array = []
var layer := 1
var worm: Dictionary = {}
var shake := 0.0
var mouse := Vector2.ZERO
var boost := false
var running := false
var paused := false
var cam := Vector2.ZERO
var stats := {"eaten": 0, "bases": 0}
var shaft := ""          # ствол второго акта; пусто — скважина из первого
var pick_shaft := ""     # выбранный в меню
var run_layers := Data.RUN_LAYERS
var wake := 0            # ступень Пробуждения в этом забеге
var pick_wake := -1      # выбранная в меню; -1 — следующая непройденная
var quake: Dictionary = Wake.fresh()
var gas: Array = []       # карманы Газового ствола
var quest := {}          # особая цель слоя, пусто — разрушить базы
var goal_next := ""       # цель следующего слоя: её видно на линьке
var tally := {}          # счётчики забега для подвигов
var run_feats: Array = []
var shards: Array = []   # осколки этого забега
var shard_due := false   # за элитную базу: выдать на линьке
var under_t := 0.0       # сколько червь копит удар под землёй
var beams: Array = []    # следы рельсы
var decoys: Array = []   # стук приманок: {x, y, t}
var heart_used := false
var spit := 0            # проглоченные танки в Глотке
var ghost := false       # полёт после удара Клина
var hidden_mod := ""     # модуль, который на линьке показан закрытым
var radio_t := -99.0
var radio_last := ""
var said := {}           # что уже сказано в этом бою с боссом
var clear_t := 0.0
var boss_time := 0.0     # сколько длится бой с комбайном
var boss_strikes := 0    # удары снизу по комбайну
var boss_hits := 0       # из них точные, в открытое ядро
var won := false
var welds_left := 0      # сколько сварок осталось на этой линьке
var route := "ore"
var head_kind := "drill"
var run_tokens := 0
var run_time := 0.0
var hurt_by := ""         # от чего голова получила последний урон, для экрана итогов
var rings: Array = []    # круги от удара снизу
var snd: Node
var was_boost := false
var tutor               # обучение и подсказки первой встречи, scripts/tutor.gd
var tri_cache: Array = []
var hud_t := 0.0
var now := 0.0           # секунды с запуска, для анимаций
var mouse_override = null # для автотестов: Vector2 в координатах экрана


func _ready() -> void:
	randomize()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	grid.resize(GW * GH)
	surf.resize(GW)
	bg = Node2D.new()
	ground = Node2D.new()
	for n in [bg, ground]:
		n.show_behind_parent = true
		add_child(n)
	bg.draw.connect(draw_sky)
	ground.draw.connect(func(): if terrain_tex: ground.draw_texture_rect(terrain_tex, Rect2(0, 0, WW, WH), false))
	ground.material = ShaderMaterial.new()
	ground.material.shader = preload("res://scripts/ground.gdshader")
	load_meta()
	snd = preload("res://scripts/sound.gd").new()
	add_child(snd)
	apply_opts()
	# интерфейс и мир рассчитаны на 1280×720 и растягиваются вместе с окном; мельче этого текст уже не прочесть
	get_window().min_size = Vector2i(960, 540)
	if int(meta.opts.get("full", 0)):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	tutor = preload("res://scripts/tutor.gd").new(self)
	worm = new_worm()
	gen_world(false)
	worm.y = surface_at(WW / 2.0) + 140
	var vs := get_viewport_rect().size
	cam = Vector2(WW / 2.0 - vs.x / 2.0, 200)
	ui.setup(self)
	ui.show_menu()


# ---------- мета ----------
func load_meta() -> void:
	if not FileAccess.file_exists(META_PATH):
		return
	var f := FileAccess.open(META_PATH, FileAccess.READ)
	if f == null:
		return
	var s = JSON.parse_string(f.get_as_text())
	if s is Dictionary:
		for k in s:
			if k == "opts" and s[k] is Dictionary:
				meta.opts.merge(s[k], true)
			else:
				meta[k] = s[k]
		# сохранения до актов: комбайн уже побеждён — значит, первый акт пройден
		if not s.has("act") and s.get("best", {}).has("boss"):
			meta.act = 2

func apply_opts() -> void:
	snd.sfx = float(meta.opts.sfx)
	snd.amb = float(meta.opts.amb)

## Как далеко точка от центра экрана: для громкости.
func far(x: float, y: float) -> float:
	return (Vector2(x, y) - cam - get_viewport_rect().size / 2).length()

func save_meta() -> void:
	var f := FileAccess.open(META_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(meta))

func add_tokens(n: int) -> void:
	meta.tokens = int(meta.tokens) + n
	run_tokens += n
	save_meta()
	ui.set_tokens(int(meta.tokens))

func has_mod(k: String) -> bool:
	return meta.mods.has(k) and meta.mods[k]

func has_head(k: String) -> bool:
	return meta.heads.has(k) and meta.heads[k]


## Модули, которые попадаются сами: открытые и не сплавы.
func own_mods() -> Array:
	return Data.MODS.keys().filter(func(k): return has_mod(k) and not Data.MODS[k].has("mix"))

func has_shard(k: String) -> bool:
	return shards.has(k)

## Два осколка на выбор из открытых, которых ещё нет в этом забеге.
func shard_offer() -> Array:
	var keys: Array = Data.SHARDS.keys().filter(func(k): return meta.shards.has(k) and not shards.has(k))
	keys.shuffle()
	return keys.slice(0, 2)

## Описание текущего ствола; дно — тоже ствол, но в списке трёх его нет.
func shaft_info() -> Dictionary:
	return Data.DEEP if shaft == "deep" else Data.SHAFTS.get(shaft, {})

func pump_boss() -> bool:
	return shaft_info().get("boss", "") == "pump"

## Последний слой спуска: бой со Спящим, без людей и поверхности.
func at_bottom() -> bool:
	return shaft == "deep" and layer >= run_layers

## Облик текущей головы или пустая строка.
func form() -> String:
	var k: String = meta.form.get(head_kind, "")
	return k if meta.forms.has(k) else ""

func boss_name(e := {}) -> String:
	if e.has("deep") or (e.is_empty() and shaft == "deep"):
		return "Отросток Спящего"
	return "Насос" if e.get("pump", pump_boss()) else "Бур-комбайн"

## Какой набор реплик у боя: скважина, стволы с комбайном, Насос.
func story_id(e := {}) -> int:
	return 2 if e.get("pump", pump_boss()) else int(shaft != "")

## Четвёртая ступень: последний слой с поверхностью держат обе машины.
func duo() -> bool:
	return wake >= 4 and shaft == "deep" and layer == run_layers - 1

## Ступени открываются по одной, после развязки.
func wake_open() -> int:
	return mini(Data.WAKE.size(), int(meta.wake) + 1) if int(meta.act) >= 4 else 0

func wake_choice() -> int:
	if shaft_choice() != "deep":
		return 0
	return wake_open() if pick_wake < 0 else mini(pick_wake, wake_open())

## Подвиг засчитывается один раз за всю игру.
func feat(k: String) -> void:
	if tutor.on or meta.feats.has(k):
		return
	meta.feats[k] = 1
	run_feats.append(k)
	add_tokens(Data.FEAT_TOKENS)
	snd.play("unlock")
	ui.note("Подвиг «%s»: +%d жетона" % [Data.FEATS[k].n, Data.FEAT_TOKENS])

func boss_feats(e: Dictionary) -> void:
	var w := worm
	if not e.has("deep") and boss_strikes == boss_hits and boss_hits > 0:
		feat("core")
	if w.segs.size() <= 5:
		feat("slim")
	if not w.segs.any(func(s): return Data.WEAP.has(s.t)):
		feat("bare")
	if w.hp < 15:
		feat("edge")
	if boss_time <= 40.0:
		feat("swift")

func layer_feats() -> void:
	if tally.outs <= 6 and quest.is_empty():
		feat("hidden")
	if layer >= 2 and not tally.hurt:
		feat("whole")

func biome_id() -> int:
	return shaft_info().biomes[(layer - 1) % run_layers] if shaft != "" else (layer - 1) % Data.RUN_LAYERS

## Одна реплика людей: не чаще раза в 20 секунд, события боя с боссом — вне очереди, но по разу.
func radio(ev: String) -> void:
	if tutor.on or at_bottom() or int(meta.opts.pop) == 0:
		return
	var solo := ev == "boss" or ev == "drill"
	if (solo and said.has(ev)) or (not solo and now - radio_t < 20.0):
		return
	said[ev] = true
	var from := ev + "_pump" if solo and pump_boss() else ev
	var pool: Array = Story.RADIO[from][int(shaft != "")].filter(func(t): return t != radio_last)
	if pool.is_empty():
		return
	radio_t = now
	radio_last = pool.pick_random()
	ui.radio(radio_last)


# ---------- земля ----------
func idx(x: int, y: int) -> int:
	return y * GW + x

func get_cell(x: int, y: int) -> int:
	if x < 0 or x >= GW or y >= GH:
		return 5
	if y < 0:
		return 0
	return grid[y * GW + x]

func setc(x: int, y: int, m: int) -> void:
	if x < 0 or y < 0 or x >= GW or y >= GH:
		return
	grid[y * GW + x] = m
	dirty = true
	for cx in [x - 1, x, x + 1]:
		sand_active[cx] = 90

func gen_world(ore_boost: bool) -> void:
	seed_v = randi() % 1000000
	biome = Data.BIOMES[biome_id()]
	var ore_t := 0.66 if ore_boost else 0.73
	for x in GW:
		surf[x] = floori(58 + Data.fbm(x / 60.0, 0, seed_v) * 40 - 20) if not at_bottom() else 6
	# строки независимы: считаем их на всех ядрах, иначе перед слоем заметная пауза
	var rows: Array = []
	rows.resize(GH)
	var job := WorkerThreadPool.add_group_task(func(y: int): rows[y] = gen_row(y, ore_t), GH, -1, true)
	WorkerThreadPool.wait_for_group_task_completion(job)
	grid.clear()
	for r in rows:
		grid.append_array(r)
	if shaft == "crystal":
		grow_crystals()
	var tops := PackedFloat32Array()
	for x in GW:
		tops.append(surf[x])
	ground.material.set_shader_parameter("surface", ImageTexture.create_from_image(Image.create_from_data(GW, 1, false, Image.FORMAT_RF, tops.to_byte_array())))
	ground.material.set_shader_parameter("cols", PackedVector3Array(biome.m.map(func(c): return Vector3(c.r, c.g, c.b))))
	sand_active.clear()
	for x in GW:
		sand_active[x] = 30
	dirty = true

func gen_row(y: int, ore_t: float) -> PackedByteArray:
	var row := PackedByteArray()
	row.resize(GW)
	for x in GW:
		var d := y - surf[x]
		var m := 0
		if y >= GH - 3:
			m = 5
		elif d < 0 or (d > 25 and Data.fbm(x / 34.0, y / 18.0, seed_v + 13) > 0.68):
			m = 0
		elif d > 4 and Data.fbm(x / 9.0, y / 9.0, seed_v + 9) > ore_t:
			m = 4
		elif d > 6 and Data.fbm(x / 26.0, y / 26.0, seed_v + 5) > 0.62:
			m = 3
		else:
			m = 1 if d < 10 + Data.fbm(x / 20.0, 1, seed_v) * 8 else 2
		row[x] = m
	return row

## Кристальный ствол: друзы торчат на поверхности и служат то укрытием, то миной.
func grow_crystals() -> void:
	for i in 30:
		var x := 20 + randi() % (GW - 40)
		var h := 4 + randi() % 4
		for dy in range(0, h + 2):
			for dx in range(-(dy + 1) / 2, (dy + 1) / 2 + 1):
				var y := surf[x] - h + dy
				if y >= 0 and get_cell(x + dx, y) == 0:
					grid[y * GW + x + dx] = 4

func crystal_boom(x: float, y: float) -> void:
	explode(x, y, 50, 14, true)
	burst(x, y, 12, Color("#a6ed91"), 260, 0.5)
	damage_near(x, y, 50, 4)

## Песчаный ствол: порода над ходом превращается в песок и сыплется в нору.
func loosen(px: float, py: float) -> void:
	var cx := floori(px / C)
	var cy := floori(py / C)
	for y in range(cy - 9, cy - 3):
		for x in range(cx - 4, cx + 5):
			if get_cell(x, y) == 2:
				setc(x, y, 1)

func sand_step(x0: int, x1: int) -> void:
	# Песок осыпается только в «активных» колонках, где недавно что-то менялось.
	var cols: Array = []
	for x in sand_active.keys():
		var t: int = sand_active[x] - 1
		if t <= 0:
			sand_active.erase(x)
		else:
			sand_active[x] = t
		if x >= x0 and x < x1:
			cols.append(x)
	if cols.is_empty():
		return
	cols.sort()
	for y in range(GH - 2, -1, -1):
		for x in cols:
			if grid[y * GW + x] != 1:
				continue
			if get_cell(x, y + 1) == 0:
				setc(x, y, 0)
				setc(x, y + 1, 1)
			else:
				var dx := -1 if randf() < 0.5 else 1
				if get_cell(x + dx, y + 1) == 0 and get_cell(x + dx, y) == 0:
					setc(x, y, 0)
					setc(x + dx, y + 1, 1)

func surface_at(px: float) -> float:
	var x := clampi(floori(px / C), 0, GW - 1)
	for y in GH:
		if grid[y * GW + x] != 0:
			return y * C
	return WH

func solid_at(px: float, py: float) -> bool:
	return get_cell(floori(px / C), floori(py / C)) != 0


# ---------- создание ----------
func mk_seg(t: String) -> Dictionary:
	var mx := 90.0 if Data.ARMOR.has(t) else 30.0
	return {"t": t, "pw": 1.0, "hp": mx, "max": mx, "cd": randf(), "x": 0.0, "y": 0.0, "air": false,
		"ch": 0.0, "save": 0, "sh": 40.0 if t == "shield" or t == "mirror" else 0.0, "shT": 0.0, "beam": null, "fx": 0.0, "fy": 0.0}

func can_weld(i: int, j: int) -> bool:
	var a = seg_at(i)
	var b = seg_at(j)
	return welds_left > 0 and i != j and a != null and b != null and a.t == b.t and a.pw == 1.0 and b.pw == 1.0

## Сегмент i вваривается в j: на месте j остаётся один усиленный.
func weld(i: int, j: int) -> bool:
	if not can_weld(i, j):
		return false
	var s := mk_seg(worm.segs[j].t)
	s.pw = Data.WELD_POWER
	s.max *= s.pw
	s.hp = s.max
	s.sh *= s.pw
	worm.segs[j] = s
	worm.segs.remove_at(i)
	welds_left -= 1
	return true

## Пары разных модулей, из которых сейчас можно выплавить открытый сплав: [[сплав, i, j], ...].
func alloy_pairs() -> Array:
	var res: Array = []
	if welds_left <= 0:
		return res
	var seen := {}
	var s: Array = worm.segs
	for gap in range(1, s.size()):  # ближние пары раньше дальних
		for i in s.size() - gap:
			var j: int = i + gap
			var k := Data.alloy_of(s[i].t, s[j].t)
			if k != "" and has_mod(k) and not seen.has(k) and s[i].pw == 1.0 and s[j].pw == 1.0:
				seen[k] = true
				res.append([k, i, j])
	return res

## Сплав встаёт на место первого модуля пары, второй уходит.
func smelt(k: String, i: int, j: int) -> bool:
	if not alloy_pairs().has([k, i, j]):
		return false
	tally.alloys += 1
	if tally.alloys >= 3:
		feat("smelter")
	worm.segs[i] = mk_seg(k)
	worm.segs.remove_at(j)
	welds_left -= 1
	return true

func new_worm() -> Dictionary:
	var h: Dictionary = Data.HEADS[head_kind]
	var hp: float = h.hp - (25.0 if form() == "echo" else 0.0)
	var segs: Array = []
	for t in ["gun", "gun", "gen", "gun", "armor"]:
		segs.append(mk_seg(t))
	return {"x": WW / 2.0, "y": 0.0, "a": -PI / 2, "vx": 0.0, "vy": 0.0, "air": false,
		"hp": hp, "max": hp, "heat": 0.0, "oh": false, "ore": 0.0, "need": 18.0,
		"trail": [], "segs": segs}

func hb(e: Dictionary) -> Array:
	return Data.HITBOX.digger if e.has("deep") else Data.HITBOX[e.k]

func mk_enemy(k: String, x: float, y: float, hp: float, extra := {}) -> Dictionary:
	var e := {"k": k, "x": x, "y": y, "hp": hp, "max": hp, "cd": 0.0, "hit": 0.0, "eaten": false}
	e.merge(extra, true)
	return e

func start_layer() -> void:
	gen_world(route == "ore")
	enemies = []; bullets = []; parts = []; texts = []; tails = []; warns = []; rings = []; beams = []; decoys = []
	said = {}
	under_t = 0.0
	tally.outs = 0
	tally.hurt = false
	quake.row = -1
	quest = {}
	if shards.size() >= 3:
		feat("memory")
	var w := worm
	w.x = WW / 2.0
	w.y = surface_at(WW / 2.0) + 140 if not at_bottom() else WH * 0.5
	w.a = -PI / 2
	w.air = false
	w.vx = 0.0
	w.vy = -100.0
	w.trail = []
	for i in 200:
		w.trail.append(Vector2(w.x, w.y + i * 2))
	var boss_l := layer >= run_layers
	var tut_l: bool = layer == 1 and not meta.tut
	var place := func() -> float:
		var x := 0.0
		while true:
			x = 200 + randf() * (WW - 400)
			if absf(x - WW / 2.0) >= 260:
				break
		return x
	# в обучении врагов по одному приводит сам урок
	var nb := 0 if tut_l else (0 if boss_l or duo() else layer - 1 if goal_next != "" else 1 + mini(layer, 4))
	for i in nb:
		add_base(place.call(), route == "elite" and i == 0)
	if at_bottom():
		enemies.append(Sleeper.make(self, 1500.0))
	elif boss_l:
		var x := WW / 2.0 + 600
		var hp := 900.0 + layer * 150
		enemies.append(Pump.make(self, x, hp) if pump_boss() else mk_harvester(x, hp))
	elif duo():
		enemies.append(Pump.make(self, WW / 2.0 - 600, 1200.0))
		enemies.append(mk_harvester(WW / 2.0 + 600, 1200.0))
		enemies[0].spawn = 1e9  # танки выпускает только Комбайн
		enemies[1].lo = WW / 2.0 - 60
	for i in (0 if tut_l or at_bottom() else 2 + layer):
		enemies.append(mk_tank(place.call()))
	if not tut_l and not at_bottom():
		for i in 1 + layer / 2:
			var x: float = place.call()
			enemies.append(mk_enemy("sensor", x, surface_at(x), 20))
	if layer >= 2 and not at_bottom():
		for i in layer / 2:
			var x: float = place.call()
			enemies.append(mk_enemy("bunker", x, surface_at(x), 60.0 + layer * 10, {"cd": 3.0}))
		for i in layer - 1:
			var x: float = place.call()
			enemies.append(mk_enemy("digger", x, surface_at(x) + 400 + randf() * 300, 40.0 + layer * 8, {"a": 0.0}))
	quest = Goals.make(self, goal_next)
	goal_next = ""
	Gas.fill(self)
	if route == "chest" and not boss_l:
		var x: float = place.call()
		var y := surface_at(x) + 300 + randf() * 250
		enemies.append(mk_enemy("chest", x, y, 1))
		carve(x, y, 4, false)
	tutor.stop()
	var place_name: String = shaft_info().n if shaft != "" else "цель: Бур-комбайн"
	var known: bool = meta.get("seen", {}).has("pump_work" if pump_boss() else "boss_move")
	var how := "Перегрызи три трубы под землёй, потом бей снизу" if pump_boss() else "Дождись, пока он застрянет, и бей в днище снизу"
	if wake > 0:
		place_name += " · ступень %d" % wake
	ui.set_layer_text("обучение" if tut_l else "%d/%d · %s" % [layer, run_layers, place_name])
	if tut_l:
		tutor.start()
	elif at_bottom():
		ui.flash(Story.DEEP_START, 4.0)
	elif boss_l:
		ui.flash(boss_name() + "! " + (how if known else ""), 3.5)
		radio("boss")
	elif duo():
		ui.flash(Story.DUO, 3.5)
		radio("boss")
	else:
		if not quest.is_empty():
			ui.flash("Слой %d/%d: %s\n%s" % [layer, run_layers, Data.GOALS[quest.id].n, Story.GOAL[quest.id]], 3.5)
		else:
			ui.flash("Слой %d/%d: %s\n%s" % [layer, run_layers, biome.name, Story.LAYER[biome_id()]], 3.5)
		radio("layer")
	clear_t = 0.0
	boss_time = 0.0
	boss_strikes = 0
	boss_hits = 0
	won = false
	ui.show_bossbar(boss_l or duo() or not quest.is_empty())

func add_base(x: float, elite: bool) -> void:
	var hp := (140.0 + layer * 40) * (2.0 if elite else 1.0)
	var e := mk_enemy("base", x, 0, hp, {"cd": 3.0, "spawn": 4.0, "elite": elite, "plate": wake >= 2})
	carve_base(e)
	enemies.append(e)

func mk_harvester(x: float, hp: float) -> Dictionary:
	return mk_enemy("boss", x, surface_at(x), hp, {"dir": -1.0, "st": "move", "t": Data.BOSS_FIRST_MOVE, "cd": 2.0, "spawn": 6.0, "open": false,
		"ramT": 0.0, "fall": 0.0, "pump": false, "lo": 150.0})

func carve_base(e: Dictionary) -> void:
	var cx := floori(e.x / C)
	var s := surf[clampi(cx, 0, GW - 1)]
	for x in range(cx - 7, cx + 8):
		for y in GH:
			if y < s:
				setc(x, y, 0)
			elif y < s + 3:
				setc(x, y, 3)
	e.y = float(s * C)

func mk_tank(x: float) -> Dictionary:
	var hp := 14.0 + layer * 4
	return mk_enemy("tank", x, surface_at(x), hp, {"vy": 0.0, "cd": 1.0 + randf() * 2, "dir": -1.0 if randf() < 0.5 else 1.0})

func mk_drone() -> Dictionary:
	var vs := get_viewport_rect().size
	var x := cam.x - 60 if randf() < 0.5 else cam.x + vs.x + 60
	var hp := 10.0 + layer * 3
	return mk_enemy("drone", x, surface_at(x) - 200 - randf() * 120, hp, {"cd": 1.5, "ph": randf() * 6})


# ---------- эффекты ----------
func burst(x: float, y: float, n: int, col: Color, sp := 180.0, life := 0.6) -> void:
	if parts.size() > 900:
		return
	for i in n:
		var a := randf() * TAU
		var s := randf() * sp
		parts.append({"x": x, "y": y, "vx": cos(a) * s, "vy": sin(a) * s - 60, "l": life * (0.5 + randf() * 0.5), "c": col, "g": 1.0})

func dirt_color() -> Color:
	return biome.m[1]

## Надпись над полем боя. Надписи с одним ключом не копятся: новая сменяет старую,
## а числа складываются (add). Уровень: 1 — главное, 2 — урон от каждого выстрела.
func say(x: float, y: float, s: String, big := false, col = null, key = null, add := 0.0, level := 1) -> void:
	if int(meta.opts.pop) < level:
		return
	var c: Color = col if col != null else (Color("#a6ed91") if big else Color.WHITE)
	var long := 1.1 if big else 0.8
	for q in texts:
		if key != null and is_same(q.key, key) and q.level == level:
			q.v += add
			q.s = s % roundi(q.v) if add > 0 else s
			q.l = long
			q.c = c
			q.big = big
			return
	if texts.size() > 12:
		texts.pop_front()
	# рядом уже есть надпись — встаём над ней, а не поверх
	for q in texts:
		if absf(q.x - x) < 80 and absf(q.y - y) < 20:
			y = q.y - 22
	texts.append({"x": x, "y": y, "s": s % roundi(add) if add > 0 else s, "l": long, "big": big, "c": c,
		"key": key, "v": add, "level": level, "t": 0.0})

func ore_mult() -> float:
	var m := 1.0
	var tri := runs()
	var triple := false
	for i in worm.segs.size():
		var s: Dictionary = worm.segs[i]
		match s.t:
			"magnet":
				m += 0.4 * s.pw
				triple = triple or tri[i]
			"living": m += 0.4
			"sonar": m += 0.25 * s.pw
			"depth": m += 0.25
	if triple:
		m += 0.4
	return m * (0.7 if has_shard("mend") else 1.0)

func carve(px: float, py: float, r: int, collect: bool) -> int:
	var cx := floori(px / C)
	var cy := floori(py / C)
	var rock := 0
	var ore := 0
	for y in range(cy - r, cy + r + 1):
		for x in range(cx - r, cx + r + 1):
			if (x - cx) * (x - cx) + (y - cy) * (y - cy) > r * r:
				continue
			var m := get_cell(x, y)
			if m == 0 or m == 5:
				continue
			if m == 3:
				rock += 1
				if randf() < 0.5:
					continue
			if m == 4:
				ore += 1
			setc(x, y, 0)
	if collect and ore > 0:
		worm.ore += ore * 0.25 * ore_mult()
		for s in worm.segs:
			if has_shard("mend"):
				s.hp = minf(s.max, s.hp + ore * 0.2)
			if s.t == "living":
				var add := minf(ore * 0.12, Data.LIVING_MAX - s.max)
				s.max += add
				s.hp = minf(s.max, s.hp + add)
		if randf() < 0.5:
			burst(px, py, 2, Color("#ed629f"), 120, 0.4)
	return rock

func explode(x: float, y: float, r: float, dmg: float, friendly := false) -> void:
	carve(x, y, roundi(r / C), false)
	Gas.spark(self, x, y, r)
	if r < 60:
		snd.play("boom", far(x, y))
	burst(x, y, 18, Color("#ffb347"), 260, 0.5)
	shake = maxf(shake, 6)
	if friendly:
		for e in enemies.duplicate():
			if e.k != "chest" and Vector2(e.x - x, e.y - hb(e)[2] - y).length() < r + hb(e)[0] * 0.5:
				dmg_enemy(e, dmg)
	else:
		damage_near(x, y, r, dmg)


# ---------- тело ----------
func runs() -> Array:
	return runs_of(worm.segs)

## С осколком «Через одного» в тройку входят и модули, стоящие через один чужой.
func runs_of(s: Array) -> Array:
	var reach := 2 if has_shard("weave") else 1
	var res: Array = []
	res.resize(s.size())
	res.fill(false)
	var used := {}
	for i in s.size():
		if used.has(i):
			continue
		var group := [i]
		for j in range(i + 1, s.size()):
			if s[j].t == s[i].t:
				group.append(j)
			elif j - group[-1] >= reach:
				break
		for k in group:
			used[k] = true
			res[k] = group.size() >= 3
	return res

func seg_at(i: int):
	var s: Array = worm.segs
	return s[i] if i >= 0 and i < s.size() else null

func seg_dr(i: int) -> float:
	var dr := 1.0
	var a = seg_at(i - 1)
	var b = seg_at(i + 1)
	if a and Data.ARMOR.has(a.t):
		dr *= 1.0 - 0.3 * a.pw
	if b and Data.ARMOR.has(b.t):
		dr *= 1.0 - 0.3 * b.pw
	for q in [a, b]:
		if q and q.t == "saver":
			dr *= 1.0 - 0.1 * q.save
	if worm.segs[i].t == "armor" and i < tri_cache.size() and tri_cache[i]:
		dr *= 0.5
	return dr

func shield_for(i: int):
	for k in [i, i - 1, i + 1]:
		var q = seg_at(k)
		if q and (q.t == "shield" or q.t == "mirror") and q.sh > 0:
			return q
	return null

func hit_seg(i: int, d: float) -> void:
	if i >= worm.segs.size():
		return
	var s: Dictionary = worm.segs[i]
	if s.t == "spikes" and s.cd <= 0:
		s.cd = 0.5
		snd.play("flak", far(s.x, s.y))
		for k in 10:
			var v := Vector2.from_angle(k * TAU / 10 + randf() * 0.4) * 560
			bullets.append(mk_bullet(s.x, s.y, v.x, v.y, true, 5, 0.45))
	d *= seg_dr(i)
	var sh = shield_for(i)
	if sh:
		var a := minf(sh.sh, d)
		sh.sh -= a
		sh.ch += a
		sh.shT = 2.0
		d -= a
		burst(s.x, s.y, 3, Color("#8fe9ff"), 100, 0.25)
		if d <= 0:
			return
	s.hp -= d
	if tutor.on:
		s.hp = maxf(s.hp, 5.0)
	snd.play("hurt", 400.0, 1.25)
	burst(s.x, s.y, 4, Color("#ed629f"), 120, 0.3)
	if s.hp <= 0:
		burst(s.x, s.y, 24, Data.MODS[s.t].c, 260, 0.8)
		shake = 10
		snd.play("lost")
		var rest: Array = worm.segs.slice(i + 1)
		worm.segs.resize(i)
		if rest.size() > 0:
			for q in rest:
				q.fx = q.x
				q.fy = q.y
			tails.append({"segs": rest, "t": 6.0})
			ui.flash("Хвост оторван! Подбери его головой")
			tutor.hint("tail")
			radio("tail")
		else:
			ui.note("Сегмент потерян", RED_NOTE)

func hit_head(d: float, by := "огонь врагов") -> void:
	if ghost and by == "огонь врагов":
		return
	worm.hp -= d
	tally.hurt = true
	if tutor.on:
		worm.hp = maxf(worm.hp, 25.0)
	hurt_by = by
	if worm.hp <= 0 and has_shard("heart") and not heart_used and worm.segs.size() >= 2:
		heart_used = true
		worm.segs.resize(worm.segs.size() / 2)
		worm.hp = worm.max * 0.35
		snd.play("lost")
		ui.flash("Второе сердце: хвост отдан, червь жив", 2.5)
	snd.play("hurt")
	shake = maxf(shake, 5)
	burst(worm.x, worm.y, 5, Color("#ed629f"), 140, 0.3)
	if worm.hp <= 0:
		game_over()

const RED_NOTE := Color("#ed629f")

func damage_near(x: float, y: float, r: float, d: float) -> void:
	if Vector2(worm.x - x, worm.y - y).length() < r:
		hit_head(d, "взрыв")
	for i in range(worm.segs.size() - 1, -1, -1):
		if i >= worm.segs.size():
			continue
		var s: Dictionary = worm.segs[i]
		if Vector2(s.x - x, s.y - y).length() < r:
			hit_seg(i, d)

func dmg_enemy(e: Dictionary, d: float, src := "") -> void:
	if e.k == "chest":
		return
	if e.k == "boss" and src != "core":
		if not e.open and src != "breach":
			d *= 0.2
		# добить комбайн может только точный удар снизу
		e.hp = maxf(minf(e.hp, e.max * Data.BOSS_FLOOR), e.hp - d)
	else:
		e.hp -= d
	e.hit = 0.1
	# удар снизу показывает своё число сам, выстрелы видны по полоске прочности
	if src != "breach" and src != "core":
		var grey = Color("#b9bfd9") if e.k == "boss" and not e.open else null
		say(e.x, e.y - hb(e)[2] - hb(e)[1] - 28, "%d", false, grey, e, maxf(d, 0.01), 2)


# ---------- обновление ----------
func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	match (event as InputEventKey).keycode:
		KEY_ESCAPE, KEY_P:
			if ui.ov_shard.visible:
				ui.shard_back()
			elif ui.ov_set.visible:
				ui.close_settings()
			elif ui.ov_mods.visible or ui.ov_feats.visible:
				ui.go_home()
			elif ui.ov_start.visible:
				ui.show_menu()
			elif running or paused:
				set_paused(not paused)
		KEY_F11:
			toggle_full()

func toggle_full() -> void:
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	meta.opts["full"] = int(not full)
	save_meta()
	ui.render_settings()

func _notification(what: int) -> void:
	# ушёл в другое окно — червь не должен погибнуть сам; автотесты водят мышь сами и паузы не ждут
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and running and mouse_override == null:
		set_paused(true)

func set_paused(on: bool) -> void:
	if on and not running:
		return
	paused = on
	running = not on
	ui.show_pause(on)

## Пройти обучение ещё раз: подсказки первой встречи тоже вернутся.
func teach() -> void:
	meta.tut = 0
	meta["seen"] = {}
	begin()

func skip_tutorial() -> void:
	meta.tut = 1
	save_meta()
	begin()

func leave_run() -> void:
	tutor.stop()
	paused = false
	running = false
	ui.show_menu()

func _process(delta: float) -> void:
	now += delta
	mouse = mouse_override if mouse_override != null else get_viewport().get_mouse_position()
	if running:
		boost = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_SHIFT)
		update(minf(0.033, delta))
		hud_t -= delta
		if hud_t <= 0:
			ui.update_hud(worm, tri_cache)
			hud_t = 0.1
	loop_sounds(delta)
	update_view()

## Гул земли под червём, ветер наверху, бур комбайна. В меню остаётся только тихий ветер.
func loop_sounds(dt: float) -> void:
	var under: bool = running and not worm.air
	snd.loop("dig", minf(1.0, Vector2(worm.vx, worm.vy).length() / 430.0) if under else 0.0, dt)
	snd.loop("wind", (0.35 if under else 1.0) if running else 0.4, dt)
	var bur := 0.0
	if running:
		for e in enemies:
			if e.k == "boss" and e.st == "drill":
				bur = clampf(1.3 - far(e.x, e.y) / 1100.0, 0.0, 1.0)
	snd.loop("drill", bur, dt)

func update(dt: float) -> void:
	var w := worm
	var H: Dictionary = Data.HEADS[head_kind]
	var vs := get_viewport_rect().size
	tri_cache = runs()
	var tx := mouse.x + cam.x
	var ty := mouse.y + cam.y
	var ta := atan2(ty - w.y, tx - w.x)
	var da := Data.wrap_angle(ta - w.a)
	var in_solid := solid_at(w.x, w.y)
	# жар
	var cool := 1.0
	for s in w.segs:
		if s.t == "cooler" or s.t == "reactor":
			cool += 0.35 * s.pw
	var use_boost: bool = boost and not w.oh
	run_time += dt
	if use_boost and not was_boost:
		snd.play("dash")
		if spit > 0:
			spit_out()
	was_boost = use_boost
	if use_boost:
		w.heat += 30 * dt * ((2.0 if w.air else 0.0) if form() == "auger" else 1.0)
	# под землёй, в том числе в своей норе, червь быстро остывает; рывок остывать мешает
	var chill := 6.0 if w.air or use_boost else (19.0 if shaft == "ash" else 38.0)
	w.heat -= chill * cool * dt
	w.heat = maxf(0.0, w.heat)
	if w.heat >= 100:
		if not w.oh:
			w.oh = true
			tally.hot = true
			snd.play("steam")
			ui.flash("Перегрев! Ныряй остывать")
			tutor.hint("heat")
			if has_shard("flare"):
				rings.append({"x": w.x, "y": w.y, "l": 1.0, "r": 180.0})
				burst(w.x, w.y, 40, Color("#ffb347"), 420, 0.6)
				snd.play("boom")
				for e in enemies.duplicate():
					if e.k != "chest" and Vector2(e.x - w.x, e.y - w.y).length() < 180:
						dmg_enemy(e, 45)
				hit_head(5, "взрыв")
				if not running:
					return
		w.heat = 100.0
	if w.oh and w.heat < 40:
		w.oh = false
	if not w.air:
		var grip: bool = w.segs.any(func(s): return s.t == "anchor")
		var tr: float = H.turn * ((1.5 if grip else 0.75) if use_boost else 1.0)
		w.a += clampf(da, -tr * dt, tr * dt)
		var rock := carve(w.x + cos(w.a) * 10, w.y + sin(w.a) * 10, 4, true)
		if shaft == "sand":
			loosen(w.x, w.y)
		if has_shard("ambush"):
			if under_t < Data.AMBUSH_TIME and under_t + dt >= Data.AMBUSH_TIME:
				ui.note("Удар накоплен: бей снизу")
				snd.play("install")
			under_t = minf(under_t + dt, Data.AMBUSH_TIME + 8.0)
		var slow: bool = rock > 6 and not (use_boost and has_shard("rock"))
		var sp := (430.0 if use_boost else 270.0) * (0.55 if slow else 1.0)
		var k := minf(1.0, 8 * dt)
		w.vx += (cos(w.a) * sp - w.vx) * k
		w.vy += (sin(w.a) * sp - w.vy) * k
		if randf() < 0.4:
			burst(w.x, w.y, 1, dirt_color(), 90, 0.35)
		if not in_solid and w.y < surface_at(w.x) + C * 2:
			w.air = true
			tally.outs += 1
			shake = maxf(shake, 8)
			snd.play("dirt")
			burst(w.x, w.y, 26, dirt_color(), 300, 0.8)
			breach_strike(use_boost)
	else:
		under_t = maxf(0.0, under_t - 32 * dt)
		w.vy += 760 * dt
		var sp := Vector2(w.vx, w.vy).length()
		var va := atan2(w.vy, w.vx)
		var d2 := Data.wrap_angle(ta - va)
		var na := va + clampf(d2, -1.1 * dt, 1.1 * dt)
		w.vx = cos(na) * sp
		w.vy = sin(na) * sp
		w.a = na
		if in_solid:
			w.air = false
			ghost = false
			shake = maxf(shake, 5)
			snd.play("dirt", 200.0, 0.8)
			burst(w.x, w.y, 16, dirt_color(), 220, 0.6)
	var prev_y: float = w.y
	w.x += w.vx * dt
	w.y += w.vy * dt
	belly_strike(prev_y, use_boost)
	if w.x < 20:
		w.x = 20.0; w.vx = absf(w.vx); w.a = 0.0
	if w.x > WW - 20:
		w.x = WW - 20.0; w.vx = -absf(w.vx); w.a = PI
	if at_bottom() and w.y < 60:
		w.y = 60.0; w.vy = absf(w.vy); w.a = PI / 2; w.air = false
	if w.y > WH - 30:
		w.y = WH - 30.0; w.vy = -absf(w.vy); w.a = -PI / 2
	# сегменты по следу
	var trail: Array = w.trail
	var head := Vector2(w.x, w.y)
	if trail.is_empty() or trail[0].distance_to(head) > 2:
		trail.push_front(head)
	var acc := 0.0
	var j := 0
	var p := head
	for i in w.segs.size():
		var target: float = (i + 1) * SP
		while j < trail.size():
			var q: Vector2 = trail[j]
			var d := p.distance_to(q)
			if acc + d >= target:
				var kk: float = (target - acc) / d if d > 0 else 0.0
				p = p + (q - p) * kk
				acc = target
				break
			acc += d
			p = q
			j += 1
		var s: Dictionary = w.segs[i]
		s.x = p.x
		s.y = p.y
		s.air = not solid_at(p.x, p.y)
	var tl := 0.0
	var need: float = (w.segs.size() + 2) * SP
	for i in range(1, trail.size()):
		tl += trail[i].distance_to(trail[i - 1])
		if tl > need + 60:
			trail.resize(i)
			break
	# хвосты
	for i in range(tails.size() - 1, -1, -1):
		var T: Dictionary = tails[i]
		T.t -= dt
		if has_shard("crawl"):
			var lead := Vector2(w.x, w.y)
			for q in T.segs:
				var at := Vector2(q.fx, q.fy)
				if at.distance_to(lead) > SP:
					at = at.move_toward(lead, 210 * dt)
				q.fx = at.x
				q.fy = at.y
				lead = at
		var f: Dictionary = T.segs[0]
		if Vector2(f.fx - w.x, f.fy - w.y).length() < 34:
			for q in T.segs:
				w.segs.append(q)
			tails.remove_at(i)
			snd.play("install")
			ui.note("Хвост подобран")
			tally.back += 1
			if tally.back >= 5:
				feat("back")
			burst(w.x, w.y, 20, Color("#a6ed91"), 200, 0.6)
			continue
		if T.t <= 0:
			for q in T.segs:
				burst(q.fx, q.fy, 14, Data.MODS[q.t].c, 220, 0.6)
			w.ore += T.segs.size() * 2
			tails.remove_at(i)
	# рост
	if w.ore >= w.need:
		w.ore -= w.need
		w.need = float(roundi(w.need * 1.18))
		var pool: Array = own_mods().filter(func(k): return k != "shield")
		var t: String = pool.pick_random()
		w.segs.append(mk_seg(t))
		snd.play("grow")
		ui.note("Новый сегмент: " + Data.MODS[t].n)
		burst(w.x, w.y, 20, Color("#ed629f"), 200, 0.6)
	if w.segs.size() >= 25:
		feat("long")
	if tri_cache.has(true):
		feat("triple")
	# пассивки
	for i in w.segs.size():
		var s: Dictionary = w.segs[i]
		if s.t == "magnet":
			for n in [seg_at(i - 1), seg_at(i + 1)]:
				if n and n.t == "armor":
					n.hp = minf(n.max, n.hp + 4 * s.pw * dt)
		match s.t:
			"spikes": s.cd -= dt
			"decoy":
				s.cd -= dt
				if s.cd <= 0 and buried(s):
					s.cd = 9.0
					decoys.append({"x": s.x, "y": s.y, "t": 5.0})
			"cutter":
				if buried(s):
					for e in enemies:
						if e.k != "chest" and e.k != "boss" and Vector2(e.x - s.x, e.y - s.y).length() < 34:
							dmg_enemy(e, 70 * s.pw * dt)
			"mirror":
				if s.ch >= 8:
					var foe = foe_near(s.x, s.y, 420)
					if foe:
						dmg_enemy(foe, s.ch * 4 * s.pw)
						beams.append({"a": Vector2(s.x, s.y), "b": Vector2(foe.x, foe.y - hb(foe)[2]), "l": 1.0})
						snd.play("laser", far(s.x, s.y))
						s.ch = 0.0
		if s.t == "shield" or s.t == "mirror":
			s.shT -= dt
			if s.shT <= 0:
				s.sh = minf(40.0 * s.pw, s.sh + 8 * s.pw * dt)
	# стрельба
	for i in w.segs.size():
		var s: Dictionary = w.segs[i]
		s.beam = null
		if not Data.WEAP.has(s.t) or w.oh:
			continue
		var rate := 1.0
		var hm: float = s.pw  # сваренное оружие и бьёт, и греет сильнее
		for n in [seg_at(i - 1), seg_at(i + 1)]:
			if n and (n.t == "gen" or n.t == "reactor"):
				rate *= 1.0 + 0.6 * n.pw
			if n and (n.t == "cooler" or n.t == "reactor"):
				hm *= 1.0 - 0.5 * n.pw
			if n and n.t == "saver":
				rate *= 1.0 + 0.15 * n.save
		if i < tri_cache.size() and tri_cache[i]:
			rate *= 1.5
		if i == w.segs.size() - 1 and has_shard("sting"):
			rate *= 2.0
		s.cd -= dt * rate
		if s.t == "hive":
			if buried(s):
				s.ch = minf(6.0, s.ch + dt * rate)
			elif s.ch >= 1.0 and s.cd <= 0:
				var foe = foe_near(s.x, s.y, 620)
				if foe:
					s.ch -= 1.0
					s.cd = 0.1
					var up := Vector2.from_angle(-PI / 2 + (randf() - 0.5) * 1.6) * 300
					bullets.append(mk_bullet(s.x, s.y, up.x, up.y, true, 20 * s.pw, 3, {"hom": foe, "rk": true}))
					snd.play("rocket", far(s.x, s.y))
					w.heat += Data.MODS.hive.heat * hm
			continue
		if s.t == "depth" and buried(s):
			var mole = foe_near(s.x, s.y, 520, "digger")
			if mole and s.cd <= 0:
				s.cd = 1.6
				bullets.append(mk_bullet(s.x, s.y, 0, -200, true, 26 * s.pw, 3, {"hom": mole, "rk": true}))
				w.heat += Data.MODS.depth.heat * hm
			continue
		var deep: bool = s.t == "rocket" or s.t == "swarm"  # стреляет и из-под земли
		if not deep and not s.air:
			continue
		var rng := 400.0
		match s.t:
			"rocket", "swarm", "rail": rng = 620.0
			"flak": rng = 260.0
			"laser": rng = 300.0
			"mines", "depth": rng = 9999.0
		var best = null
		var bd := rng
		for e in enemies:
			if e.k == "chest" or (e.k == "digger" and not deep and s.t != "rail"):
				continue
			var d := Vector2(e.x - s.x, (e.y - hb(e)[2]) - s.y).length()
			if d < bd:
				bd = d
				best = e
		if s.t == "laser":
			if best:
				dmg_enemy(best, 22 * s.pw * rate * dt, "laser")
				s.beam = best
				snd.play("laser", far(s.x, s.y))
				w.heat += Data.MODS.laser.heat * hm * dt
			continue
		if s.cd > 0:
			continue
		if s.t == "mines" or s.t == "depth":
			bullets.append(mk_bullet(s.x, s.y, w.vx * 0.2, 40, true, 22 * s.pw, 3, {"bomb": true}))
			s.cd = 1.6
			w.heat += Data.MODS.mines.heat * hm
			continue
		if best == null:
			continue
		var ey: float = best.y - hb(best)[2]
		var a := atan2(ey - s.y, best.x - s.x)
		if s.t == "gun":
			bullets.append(mk_bullet(s.x, s.y, cos(a) * 720, sin(a) * 720, true, 7 * s.pw, 0.8))
			s.cd = 0.38
			snd.play("gun", far(s.x, s.y))
		elif s.t == "flak":
			for k in 6:
				var b := a + (randf() - 0.5) * 0.6
				var v := 500 + randf() * 200
				bullets.append(mk_bullet(s.x, s.y, cos(b) * v, sin(b) * v, true, 4 * s.pw, 0.45))
			s.cd = 0.9
			snd.play("flak", far(s.x, s.y))
		elif s.t == "rail":
			fire_rail(Vector2(s.x, s.y), a, 40 * s.pw)
			s.cd = 2.2
		elif s.t == "swarm":
			bullets.append(mk_bullet(s.x, s.y, cos(a) * 260, sin(a) * 260, true, 8 * s.pw, 3, {"hom": best, "rk": true, "split": true}))
			s.cd = 2.0
			snd.play("rocket", far(s.x, s.y))
		else:
			bullets.append(mk_bullet(s.x, s.y, cos(a) * 260, sin(a) * 260, true, 22 * s.pw, 3, {"hom": best, "rk": true}))
			s.cd = 1.5
			snd.play("rocket", far(s.x, s.y))
		w.heat += Data.MODS[s.t].heat * hm
	# враги
	var tanks := enemies.filter(func(e): return e.k == "tank").size()
	var ei := 0
	while ei < enemies.size():
		var e: Dictionary = enemies[ei]
		ei += 1
		if e.hit > 0:
			e.hit -= dt
		match e.k:
			"base":
				e.y = surface_at(e.x)
				e.spawn -= dt
				if e.spawn <= 0:
					e.spawn = maxf(3.0, 7 - layer * 0.6)
					if tanks < 10 + layer * 2:
						enemies.append(mk_tank(e.x + (randf() - 0.5) * 60))
				e.cd -= dt
				var tgt = nearest_exposed(e.x, e.y - 30, 520)
				if tgt and e.cd <= 0:
					e.cd = 1.1
					shoot_at(e.x, e.y - 34, tgt, 430, 8)
				if Vector2(w.x - e.x, w.y - (e.y - 16)).length() < 46:
					dmg_enemy(e, H.ram * dt, "ram")
					if randf() < 0.3:
						burst(e.x, e.y - 16, 2, Color("#ed629f"), 160, 0.4)
			"tank" when e.has("cargo"):
				Goals.drive(self, e, dt)
			"tank":
				var sy := surface_at(e.x)
				if e.y < sy:
					e.vy += 600 * dt
					e.y = minf(sy, e.y + e.vy * dt)
				else:
					e.y = sy
					e.vy = 0.0
				e.x += e.dir * (30 + layer * 4) * dt
				if e.x < 30 or e.x > WW - 30 or randf() < 0.003:
					e.dir *= -1
				e.cd -= dt
				var tgt = nearest_exposed(e.x, e.y - 8, 430)
				if tgt and e.cd <= 0:
					e.cd = 1.6
					shoot_at(e.x, e.y - 10, tgt, 380, 6)
				if Vector2(w.x - e.x, w.y - e.y).length() < 26:
					e.hp = 0.0
					e.eaten = true
			"bunker":
				e.y = surface_at(e.x)
				e.cd -= dt
				var lure = decoy_near(e.x, 420)
				var aim: Dictionary = lure if lure else w
				if (lure or not w.air) and e.cd <= 0 and absf(aim.x - e.x) < 420:
					e.cd = maxf(1.6, 3.2 - layer * 0.2)
					var T := 1.2
					var vx: float = (aim.x - e.x) / T
					var vy: float = (aim.y - (e.y - 14)) / T - 0.5 * 600 * T
					bullets.append(mk_bullet(e.x, e.y - 14, vx, vy, false, 12, 3, {"mortar": true}))
				if Vector2(w.x - e.x, w.y - (e.y - 10)).length() < 30:
					dmg_enemy(e, H.ram * dt, "ram")
			"sensor":
				e.y = surface_at(e.x)
				e.cd -= dt
				var dx := absf(w.x - e.x)
				var under: bool = not w.air and w.y > e.y
				var lure = decoy_near(e.x, 450)
				if lure and e.cd <= 0:
					e.cd = 4.0
					warns.append({"x": lure.x, "y": lure.y, "t": 1.3})
				var near: bool = dx < 90 and not has_shard("quiet")
				if e.cd <= 0 and under and (near or (dx < 200 and boost)):
					e.cd = 4.0
					warns.append({"x": w.x, "y": w.y, "t": 1.3})
					tally.heard = true
					snd.play("alarm")
					tutor.hint("sensor")
					radio("sensor")
					say(e.x, e.y - 54, "засёк!", true, RED_NOTE, e)
				if Vector2(w.x - e.x, w.y - (e.y - 12)).length() < 26:
					e.hp = 0.0
					e.eaten = true
			"digger" when e.has("thief"):
				Goals.thief(self, e, dt)
			"digger":
				var d := Vector2(w.x - e.x, w.y - e.y).length()
				e.cd -= dt
				if d < 260:
					tutor.hint("digger")
				if d < 700:
					var a := atan2(w.y - e.y, w.x - e.x)
					e.a += clampf(Data.wrap_angle(a - e.a), -2 * dt, 2 * dt)
					var sp := 150.0 + layer * 8 if solid_at(e.x, e.y) else 60.0
					e.x += cos(e.a) * sp * dt
					e.y += sin(e.a) * sp * dt
					if e.y < surface_at(e.x) + 10:
						e.y += 200 * dt
					carve(e.x, e.y, 3, false)
				if d < 26:
					e.hp = 0.0
					e.eaten = true
				elif e.cd <= 0:
					for k in w.segs.size():
						var s: Dictionary = w.segs[k]
						if Vector2(s.x - e.x, s.y - e.y).length() < 22:
							hit_seg(k, 10)
							e.cd = 0.6
							break
			"chest":
				if Vector2(w.x - e.x, w.y - e.y).length() < 28:
					e.hp = 0.0
					var pool: Array = own_mods()
					var t: String = pool.pick_random()
					w.segs.append(mk_seg(t))
					snd.play("unlock")
					ui.note("Тайник: " + Data.MODS[t].n)
			"boss":
				boss_update(e, dt)
			_:  # дрон
				e.ph += dt
				var tgt = null
				for s in w.segs:
					if s.air:
						tgt = s
						break
				if tgt == null and w.air:
					tgt = w
				var gx: float = tgt.x if tgt else w.x
				var gy: float = (tgt.y if tgt else surface_at(w.x)) - 160
				e.x += (gx - e.x + cos(e.ph) * 90) * dt * 0.8
				e.y += (gy - e.y + sin(e.ph * 1.3) * 40) * dt * 0.8
				e.cd -= dt
				var t2 = nearest_exposed(e.x, e.y, 360)
				if t2 and e.cd <= 0:
					e.cd = 1.3
					shoot_at(e.x, e.y, t2, 420, 5)
				if Vector2(w.x - e.x, w.y - e.y).length() < 30:
					e.hp = 0.0
					e.eaten = true
	if layer >= 2 and not at_bottom() and randf() < dt * (0.08 + layer * 0.03) and enemies.filter(func(e): return e.k == "drone").size() < 2 + layer:
		enemies.append(mk_drone())
	for i in range(enemies.size() - 1, -1, -1):
		var e: Dictionary = enemies[i]
		if e.hp > 0:
			continue
		if e.eaten:
			var heal: int = H.heal * (2 if form() == "hunger" else 1)
			w.hp = minf(w.max, w.hp + heal)
			if form() == "throat" and e.k == "tank" and spit < 3:
				spit += 1
				ui.note("Танк в глотке: рывок выплюнет")
			w.ore += 3
			stats.eaten += 1
			if stats.eaten >= 30:
				feat("glutton")
			if has_shard("chill"):
				w.heat = maxf(0.0, w.heat - 25.0)
			burst(e.x, e.y, 14, Color("#ed629f"), 200, 0.5)
			snd.play("eat")
			say(w.x, w.y - 44, "+%d", false, Color("#a6ed91"), w, heal)
		if e.k == "base":
			explode(e.x, e.y - 10, 70, 0, true)
			snd.play("bigboom", far(e.x, e.y) * 0.5)
			stats.bases += 1
			if run_time - tally.base <= 6.0:
				feat("double")
			tally.base = run_time
			ui.flash("Элитная база разрушена! +2 жетона и осколок на линьке" if e.elite else "База уничтожена!")
			shake = 16
			w.ore += 8
			if has_shard("vein"):
				lay_vein(e.x, e.y + 120)
			radio("base")
			if e.elite:
				add_tokens(2)
				shard_due = true
				tally.elites += 1
				if tally.elites >= 2:
					feat("hunter")
		elif e.k == "boss":
			explode(e.x, e.y - 20, 120, 0, true)
			snd.play("bigboom")
			shake = 30
			ui.flash(Story.DEEP_END if e.has("deep") else boss_name(e) + " уничтожен!", 3.0)
			# из двух машин награду даёт вторая
			if not enemies.any(func(q): return q.k == "boss" and not is_same(q, e)):
				won = layer >= run_layers
				ui.show_bossbar(false)
				add_tokens(6 if e.has("deep") else 4)
				boss_feats(e)
		elif e.k != "chest":
			burst(e.x, e.y, 12, Color("#ffb347"), 200, 0.5)
			if e.has("cargo"):
				Goals.stopped(self)
				w.ore += 4
		enemies.erase(e)
	# предупреждения артиллерии
	for i in range(warns.size() - 1, -1, -1):
		var q: Dictionary = warns[i]
		q.t -= dt
		if q.t <= 0:
			warns.remove_at(i)
			explode(q.x, q.y, 56, q.get("d", 16.0))
	# снаряды
	for i in range(bullets.size() - 1, -1, -1):
		if i >= bullets.size():
			continue
		var b: Dictionary = bullets[i]
		b.l -= dt
		if b.split and b.l < 2.55:
			split_rocket(b)
		if b.hom and b.hom.hp > 0:
			var a := atan2(b.hom.y - hb(b.hom)[2] - b.y, b.hom.x - b.x)
			var cur := atan2(b.vy, b.vx)
			var na := cur + clampf(Data.wrap_angle(a - cur), -4 * dt, 4 * dt)
			var sp := minf(520.0, Vector2(b.vx, b.vy).length() + 300 * dt)
			b.vx = cos(na) * sp
			b.vy = sin(na) * sp
			if randf() < 0.5:
				parts.append({"x": b.x, "y": b.y, "vx": 0.0, "vy": 0.0, "l": 0.3, "c": Color("#ffd0a0"), "g": 0.0})
		if b.mortar or b.bomb:
			b.vy += 600 * dt
		b.x += b.vx * dt
		b.y += b.vy * dt
		var dead: bool = b.l <= 0
		if not dead and solid_at(b.x, b.y):
			if shaft == "crystal" and get_cell(floori(b.x / C), floori(b.y / C)) == 4:
				crystal_boom(b.x, b.y)
				dead = true
			elif b.mortar:
				explode(b.x, b.y, 44, b.d)
				dead = true
			elif b.bomb:
				explode(b.x, b.y, 50, b.d, true)
				dead = true
			elif not b.rk:
				dead = true
				if randf() < 0.3:
					burst(b.x, b.y, 2, dirt_color(), 80, 0.3)
			else:
				carve(b.x, b.y, 1, false)
		if not dead and b.f:
			for e in enemies:
				if e.k == "chest":
					continue
				var z := hb(e)
				var ey: float = e.y - z[2]
				if absf(e.x - b.x) < z[0] and absf(ey - b.y) < z[1]:
					if b.bomb:
						explode(b.x, b.y, 50, b.d, true)
					else:
						dmg_enemy(e, b.d)
						if b.rk:
							burst(b.x, b.y, 10, Color("#ff9f43"), 200, 0.4)
							for o in enemies:
								if o != e and o.k != "chest" and Vector2(o.x - b.x, o.y - b.y).length() < 40:
									dmg_enemy(o, b.d * 8.0 / 22.0)
					dead = true
					break
		elif not dead and not b.mortar:
			if Vector2(w.x - b.x, w.y - b.y).length() < 16:
				hit_head(b.d)
				dead = true
			else:
				for k in w.segs.size():
					var s: Dictionary = w.segs[k]
					if Vector2(s.x - b.x, s.y - b.y).length() < 13:
						hit_seg(k, b.d)
						dead = true
						break
		if dead or b.x < 0 or b.x > WW or b.y > WH:
			bullets.erase(b)
	for i in range(texts.size() - 1, -1, -1):
		var q: Dictionary = texts[i]
		q.l -= dt
		q.t += dt
		q.y -= 16 * dt
		if q.l <= 0:
			texts.remove_at(i)
	for i in range(decoys.size() - 1, -1, -1):
		decoys[i].t -= dt
		if decoys[i].t <= 0:
			decoys.remove_at(i)
	for i in range(beams.size() - 1, -1, -1):
		beams[i].l -= dt * 4
		if beams[i].l <= 0:
			beams.remove_at(i)
	for i in range(rings.size() - 1, -1, -1):
		rings[i].l -= dt * 2.2
		if rings[i].l <= 0:
			rings.remove_at(i)
	for i in range(parts.size() - 1, -1, -1):
		var q: Dictionary = parts[i]
		q.l -= dt
		q.vy += 500 * dt * q.g
		q.x += q.vx * dt
		q.y += q.vy * dt
		if q.l <= 0:
			parts.remove_at(i)
	var x0 := maxi(0, floori(cam.x / C) - 10)
	var x1 := mini(GW, ceili((cam.x + vs.x) / C) + 10)
	sand_step(x0, x1)
	var ck := minf(1.0, 6 * dt)
	cam.x += (w.x - vs.x / 2 - cam.x) * ck
	cam.y += (w.y - vs.y / 2 - cam.y) * ck
	cam.x = clampf(cam.x, 0, maxf(0, WW - vs.x))
	cam.y = clampf(cam.y, 0.0 if at_bottom() else -300.0, maxf(-300, WH - vs.y))
	shake = maxf(0.0, shake - 30 * dt)
	Wake.update(self, dt)
	tutor.update(dt)
	if shaft != "":
		tutor.hint("shaft_" + shaft)
	Gas.update(self, dt)
	if not running:
		return
	Goals.update(self, dt)
	var left := enemies.filter(func(e): return e.k == "base" or e.k == "boss").size() + Goals.left(quest)
	ui.set_targets(left)
	var foe_boss = shown_boss()
	if foe_boss:
		var e: Dictionary = foe_boss
		boss_time += dt
		var hint := ""
		if e.has("deep"):
			tutor.hint("deep_stuck" if e.open else ("deep_aim" if e.st == "drill" else "deep_creep"))
			hint = "— застрял, перекуси шею" if e.open else ("— бросок! Уйди с пунктира" if e.st == "drill" else "— замани его в валун")
		elif e.pump:
			var left_p := Pump.alive(e)
			tutor.hint("pump_open" if e.open else ("pump_blow" if e.st == "drill" else "pump_work"))
			hint = "— трубы пусты! Бей в ядро снизу: %d с" % ceili(e.t) if e.open else "— целых труб: %d, перегрызи под землёй" % left_p
			if e.st == "drill":
				hint = "— выброс! Прочь от труб"
		else:
			tutor.hint("boss_stuck" if e.open else ("boss_drill" if e.st == "drill" else "boss_move"))
			hint = "— днище закрыто, готовь подкоп"
			if e.open:
				hint = "— ЗАСТРЯЛ! Бей в ядро снизу: %d с" % ceili(e.t)
			elif e.st == "drill":
				hint = "— бурит, не лезь под бур"
		ui.update_boss(maxf(0, e.hp / e.max), hint, boss_name(e))
	if left == 0 and running and not tutor.on:
		clear_t += dt
		if won:
			if clear_t > (3.0 if at_bottom() else 1.6):
				victory()
			return
		if clear_t > 0.1 and clear_t - dt <= 0.1:
			snd.play("clear")
			var special := not quest.is_empty()
			ui.flash("Цель выполнена! +2 жетона" if special else "Слой зачищен! +1 жетон")
			add_tokens(2 if special else 1)
			layer_feats()
		if clear_t > 2:
			open_molt()

## Чью полоску показывать: открытый для удара босс важнее, иначе ближний.
func shown_boss():
	var best = null
	var bd := 1e9
	for e in enemies:
		if e.k == "boss":
			var d := absf(e.x - worm.x) - (9999.0 if e.open else 0.0)
			if d < bd:
				bd = d
				best = e
	return best

## Сегмент ниже поверхности. Своя нора не считается воздухом, в отличие от s.air.
func buried(s: Dictionary) -> bool:
	return s.y > surface_at(clampf(s.x, 0, WW - 1.0)) + 20

func foe_near(x: float, y: float, r: float, kind := ""):
	var best = null
	for e in enemies:
		if e.k == "chest" or e.hp <= 0 or (kind != "" and e.k != kind):
			continue
		var d := Vector2(e.x - x, e.y - hb(e)[2] - y).length()
		if d < r:
			r = d
			best = e
	return best

func decoy_near(x: float, r: float):
	for q in decoys:
		if absf(q.x - x) < r:
			return q
	return null

func lay_vein(x: float, y: float) -> void:
	var cx := floori(x / C)
	var cy := floori(y / C)
	for dy in range(-5, 6):
		for dx in range(-14, 15):
			var m := get_cell(cx + dx, cy + dy)
			if dx * dx / 196.0 + dy * dy / 25.0 <= 1.0 and m != 5 and m != 0:
				setc(cx + dx, cy + dy, 4)

## Рельса пробивает землю и всех на линии.
func fire_rail(from: Vector2, a: float, dmg: float) -> void:
	var to := from + Vector2.from_angle(a) * 700
	beams.append({"a": from, "b": to, "l": 1.0})
	snd.play("laser", far(from.x, from.y), 0.6)
	for e in enemies.duplicate():
		var at := Vector2(e.x, e.y - hb(e)[2])
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, from, to)) < hb(e)[1] + 6:
			dmg_enemy(e, dmg)

## Глотка: танк летит из пасти вперёд и взрывается о первого врага.
func spit_out() -> void:
	spit -= 1
	var v := Vector2.from_angle(worm.a) * 620
	bullets.append(mk_bullet(worm.x + v.x * 0.05, worm.y + v.y * 0.05, v.x, v.y, true, 70, 1.6, {"rk": true}))
	burst(worm.x, worm.y, 12, Color("#ff9f43"), 240, 0.4)
	snd.play("flak")

func split_rocket(b: Dictionary) -> void:
	b.l = 0.0
	var foes := enemies.filter(func(e): return e.k != "chest" and Vector2(e.x - b.x, e.y - b.y).length() < 500)
	foes.sort_custom(func(p, q): return Vector2(p.x - b.x, p.y - b.y).length() < Vector2(q.x - b.x, q.y - b.y).length())
	var a := atan2(b.vy, b.vx)
	for i in 6:
		var v := Vector2.from_angle(a + (i - 2.5) * 0.35) * 300
		bullets.append(mk_bullet(b.x, b.y, v.x, v.y, true, b.d, 1.6, {"hom": foes[i % foes.size()] if foes.size() > 0 else null, "rk": true}))
	burst(b.x, b.y, 8, Color("#ff7a5c"), 160, 0.3)

func mk_bullet(x: float, y: float, vx: float, vy: float, friendly: bool, d: float, l: float, extra := {}) -> Dictionary:
	var b := {"x": x, "y": y, "vx": vx, "vy": vy, "f": friendly, "d": d, "l": l,
		"hom": null, "rk": false, "bomb": false, "mortar": false, "split": false}
	b.merge(extra, true)
	return b

func boss_update(e: Dictionary, dt: float) -> void:
	var w := worm
	if e.has("deep"):
		Sleeper.update(self, e, dt)
		return
	if not e.pump:
		e.t -= dt
	if e.pump:
		Pump.update(self, e, dt)
	elif e.st == "move":
		e.x += e.dir * (55 + layer * 3) * dt
		if e.x < e.lo:
			e.dir = 1.0
		elif e.x > WW - 150:
			e.dir = -1.0
		# опирается на гусеницы, а не проваливается в норы червя
		e.y = minf(surface_at(e.x), minf(surface_at(e.x - 30), surface_at(e.x + 30)))
		if e.t <= 0:
			e.st = "drill"
			e.t = Data.BOSS_DRILL
			pack_ground(e)
			radio("drill")
	elif e.st == "drill":
		carve(e.x, e.y + 5 + (Data.BOSS_DRILL - e.t) * 6, 3, false)
		if randf() < 0.5:
			burst(e.x, e.y + 10, 2, dirt_color(), 160, 0.4)
		e.fall -= dt
		if shaft == "sand" and e.fall <= 0 and not w.air:
			# свод рушится туда, куда плывёт червь: смени направление
			e.fall = 0.55
			warns.append({"x": w.x + w.vx * 0.5, "y": w.y + w.vy * 0.5, "t": 1.1, "d": 9.0})
		if e.ramT <= 0 and absf(w.x - e.x) < 40 and w.y > e.y and w.y < e.y + 80:
			hit_head(10, "бур")
			e.ramT = 0.5
		if e.t <= 0:
			e.st = "stuck"
			e.t = Data.BOSS_STUCK
			e.open = true
			snd.play("stuck")
			ui.flash(Story.STUCK[story_id(e)], 2.6)
	elif e.t <= 0:
		e.st = "move"
		e.t = Data.BOSS_MOVE
		e.open = false
	e.cd -= dt
	if e.cd <= 0:
		var tgt = nearest_exposed(e.x, e.y - 50, 560)
		if tgt:
			e.cd = 1.3
			for k in range(-2, 3):
				var a := atan2(tgt.y - (e.y - 50), tgt.x - e.x) + k * 0.14
				bullets.append(mk_bullet(e.x, e.y - 50, cos(a) * 400, sin(a) * 400, false, 7, 1.6))
	e.spawn -= dt
	if e.spawn <= 0:
		e.spawn = 7.0
		enemies.append(mk_tank(e.x - e.dir * 80))
	if Vector2(w.x - e.x, w.y - (e.y - 30)).length() < 70:
		dmg_enemy(e, Data.HEADS[head_kind].ram * 0.5 * dt, "ram")
		if e.ramT <= 0:
			hit_head(4, "броня")
			e.ramT = 0.5
	if e.ramT > 0:
		e.ramT -= dt

## Пепельный ствол: босса охраняют копатели, не больше двух сразу.
func guard(e: Dictionary) -> void:
	if shaft != "ash" or enemies.filter(func(q): return q.k == "digger").size() >= 2:
		return
	var dx: float = clampf(e.x + (300 if worm.x < e.x else -300), 100, WW - 100)
	enemies.append(mk_enemy("digger", dx, surface_at(dx) + 260, 40.0 + layer * 8, {"a": 0.0}))

## Комбайн утрамбовывает землю под собой: старые норы не мешают разогнаться для удара.
func pack_ground(e: Dictionary) -> void:
	var cx := floori(e.x / C)
	var cy := floori(e.y / C)
	for y in range(cy, cy + 26):
		for x in range(cx - 13, cx + 14):
			if get_cell(x, y) != 5:
				setc(x, y, 2)

## Удар по днищу считается, когда голова пересекает его линию снизу вверх,
## а не в момент выхода из земли: иначе удар из-под бура терялся бы в яме.
func belly_strike(prev_y: float, boosted: bool) -> void:
	var w := worm
	if w.vy > -100:
		return
	for e in enemies:
		if e.k != "boss" or e.hp <= 0 or e.has("deep"):
			continue
		var line: float = e.y + 25
		var dx := absf(w.x - e.x)
		if prev_y <= line or w.y > line or dx > Data.BOSS_BELLY:
			continue
		boss_strikes += 1
		var core: bool = e.open and dx <= Data.BOSS_CORE
		var k := 0.02
		if core:
			k = 0.34 if boosted else 0.25
			boss_hits += 1
		elif e.open:
			k = 0.05
		if core and under_t >= Data.AMBUSH_TIME:
			feat("ambush")
			k *= 1.5
			under_t = 0.0
		var dmg := ceili(e.max * k * Data.HEADS[head_kind].breach)
		dmg_enemy(e, dmg, "core" if core else "breach")
		if core:
			strike_fx(e, dmg, boosted)
			ui.note(Story.CORE_HIT[story_id(e)])
		else:
			shake = maxf(shake, 8)
			snd.play("stuck", 500.0, 1.5)
			say(e.x, e.y - 84, "мимо ядра" if e.open else "броня", true, Color("#c7c9e6"), "strike")

func breach_strike(boosted: bool) -> void:
	var w := worm
	var H: Dictionary = Data.HEADS[head_kind]
	if w.vy > -120:
		return
	for e in enemies.duplicate():
		if e.k == "base" and e.get("plate", false) and absf(w.x - e.x) < 60 and absf(w.y - e.y) < 90:
			shake = maxf(shake, 8)
			snd.play("stuck", 300.0, 1.5)
			say(e.x, e.y - 84, "плита", true, Color("#c7c9e6"), "strike")
			tutor.hint("wake_plate")
		elif e.k == "base" and absf(w.x - e.x) < 60 and absf(w.y - e.y) < 90:
			var dmg := roundi(e.max * (0.55 if boosted else 0.35) * H.breach * (2.0 if under_t >= Data.AMBUSH_TIME else 1.0))
			under_t = 0.0
			dmg_enemy(e, dmg, "breach")
			strike_fx(e, dmg, boosted)
		if (e.k == "bunker" or e.k == "sensor" or e.k == "tank") and absf(w.x - e.x) < 50 and absf(w.y - e.y) < 80:
			dmg_enemy(e, 999, "breach")

func strike_fx(e: Dictionary, dmg: int, boosted: bool) -> void:
	shake = 20
	worm.vy -= 220
	if form() == "wedge":
		worm.vy -= 260
		ghost = true
	elif form() == "hammer":
		rings.append({"x": e.x, "y": e.y, "l": 1.0, "r": 260.0})
		for q in enemies.duplicate():
			if not is_same(q, e) and q.k != "chest" and Vector2(q.x - e.x, q.y - e.y).length() < 260:
				dmg_enemy(q, 90)
	burst(e.x, e.y - 10, 40, Color("#ed629f"), 340, 0.9)
	burst(e.x, e.y, 30, dirt_color(), 300, 0.8)
	snd.play("breach", 0.0, 0.85 if boosted else 1.0)
	rings.append({"x": e.x, "y": e.y, "l": 1.0, "r": 130.0 if boosted else 90.0})
	# слова нужны, пока игрок учится; дальше хватает числа и круга
	say(e.x, e.y - 84, ("удар снизу −%d" if tutor.on else "−%d") % dmg, true, null, "strike")
	tutor.struck()

func nearest_exposed(x: float, y: float, r: float):
	var best = null
	var bd := r
	var w := worm
	if w.air or not solid_at(w.x, w.y):
		var d := Vector2(w.x - x, w.y - y).length()
		if d < bd and los(x, y, w.x, w.y):
			bd = d
			best = w
	for s in w.segs:
		if not s.air:
			continue
		var d := Vector2(s.x - x, s.y - y).length()
		if d < bd and los(x, y, s.x, s.y):
			bd = d
			best = s
	return best

func los(x0: float, y0: float, x1: float, y1: float) -> bool:
	var n := ceili(Vector2(x1 - x0, y1 - y0).length() / (C * 2))
	for i in range(1, n):
		var k := float(i) / n
		if solid_at(x0 + (x1 - x0) * k, y0 + (y1 - y0) * k):
			return false
	return true

func shoot_at(x: float, y: float, t: Dictionary, sp: float, d: float) -> void:
	snd.play("gun", far(x, y) + 250.0, 0.7)
	var a := atan2(t.y - y, t.x - x) + (randf() - 0.5) * 0.12
	bullets.append(mk_bullet(x, y, cos(a) * sp, sin(a) * sp, false, d, 1.6))


# ---------- отрисовка ----------
func draw_sky() -> void:
	if worm.is_empty():
		return
	var vs := get_viewport_rect().size
	var W := vs.x
	var H := vs.y
	bg.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(W, 0), Vector2(W, H), Vector2(0, H)]),
		PackedColorArray([biome.sky[0], biome.sky[0], biome.sky[1], biome.sky[1]]))
	if draw_backdrop(W, H):
		return
	# нет картинки фона — холмы кодом
	bg.draw_set_transform_matrix(Transform2D(0, view_off))
	var hills := PackedVector2Array([Vector2(cam.x, WH)])
	var hx := cam.x
	while hx <= cam.x + W + 40:
		hills.append(Vector2(hx, surface_at(hx) - 80 - sin((hx + cam.x * 0.4) / 180.0) * 40))
		hx += 40
	hills.append(Vector2(cam.x + W + 40, WH))
	bg.draw_colored_polygon(hills, Color(0, 0, 0, 0.13))

## Сдвиг камеры с тряской, общий для всех слоёв, и свежая сетка для шейдера.
func update_view() -> void:
	var sh: float = shake * float(meta.opts.shake)
	view_off = Vector2(-roundf(cam.x) + (randf() - 0.5) * sh, -roundf(cam.y) + (randf() - 0.5) * sh)
	ground.position = view_off
	if dirty or terrain_tex == null:
		var image := Image.create_from_data(GW, GH, false, Image.FORMAT_R8, grid)
		if terrain_tex == null:
			terrain_tex = ImageTexture.create_from_image(image)
			ground.material.set_shader_parameter("cells", terrain_tex)
			ground.queue_redraw()
		else:
			terrain_tex.update(image)
		dirty = false
	bg.queue_redraw()
	queue_redraw()

func _draw() -> void:
	if worm.is_empty():
		return
	var vs := get_viewport_rect().size
	var W := vs.x
	var H := vs.y
	var w := worm
	var base_xf := Transform2D(0, view_off)
	draw_set_transform_matrix(base_xf)
	# предупреждения
	for q in warns:
		draw_arc(Vector2(q.x, q.y), 56 * (1 - q.t / 1.6) + 10, 0, TAU, 32, Color(0.93, 0.38, 0.62, 0.5 + 0.5 * sin(now * 1000 / 60.0)), 3)
	Gas.draw(self)
	Goals.draw(self)
	# враги
	for e in enemies:
		draw_enemy(e, w)
	# хвосты
	for T in tails:
		var bl: bool = T.t < 2 and int(now * 1000 / 120) % 2 == 1
		for i in T.segs.size():
			var q: Dictionary = T.segs[i]
			var near: Dictionary = T.segs[maxi(0, i - 1)]
			var back_one: Dictionary = T.segs[mini(T.segs.size() - 1, i + 1)]
			draw_seg(q.fx, q.fy, q, false, 0.35 if bl else 0.85, Vector2(near.fx - back_one.fx, near.fy - back_one.fy).angle())
		text(T.segs[0].fx, T.segs[0].fy - 26, "подбери: %d с" % ceili(T.t), 12, Color.WHITE, false)
	# червь
	draw_tail(w)
	for q in decoys:
		for k in 2:
			var r := fmod(now * 40 + k * 22, 44)
			draw_arc(Vector2(q.x, q.y), r, 0, TAU, 28, Color(1, 0.56, 0.72, 1.0 - r / 44), 3)
		draw_circle(Vector2(q.x, q.y), 7, Color("#ff8fb8"))
	for q in beams:
		draw_line(q.a, q.b, Color(1, 0.94, 0.48, 0.35 * q.l), 14 * q.l)
		draw_line(q.a, q.b, Color(1, 1, 0.85, q.l), 4 * q.l)
	for i in range(w.segs.size() - 1, -1, -1):
		var s: Dictionary = w.segs[i]
		var tri: bool = i < tri_cache.size() and tri_cache[i]
		var front := Vector2(w.x, w.y) if i == 0 else Vector2(w.segs[i - 1].x, w.segs[i - 1].y)
		draw_seg(s.x, s.y, s, tri, 1.0 if s.air else 0.8, (front - Vector2(s.x, s.y)).angle())
		if s.beam and s.beam.hp > 0:
			draw_line(Vector2(s.x, s.y), Vector2(s.beam.x, s.beam.y - hb(s.beam)[2]), Color("#ff4f8b"), 3 + sin(now * 1000 / 30.0))
		if shield_for(i):
			draw_arc(Vector2(s.x, s.y), 22, 0, TAU, 24, Color(0.56, 0.91, 1, 0.5), 2)
	draw_head(w, base_xf)
	draw_set_transform_matrix(base_xf)
	if ghost:
		draw_arc(Vector2(w.x, w.y), 26, 0, TAU, 24, Color(0.56, 0.91, 1, 0.8), 3)
	if form() == "echo" and not w.air:
		for e in enemies:
			if e.k == "base" and absf(e.x - w.x) < 500:
				draw_dashed_line(Vector2(e.x, e.y + 30), Vector2(e.x, e.y + 330), Color(0.65, 0.93, 0.57, 0.6), 3, 10)
	if w.heat > 60:
		draw_circle(Vector2(w.x, w.y), 24, Color(0.93, 0.38, 0.62, (w.heat - 60) / 80.0))
	for b in bullets:
		var col: Color
		if b.f:
			col = Color("#ff9f43") if b.rk else (Color("#9be36a") if b.bomb else Color("#bffff4"))
		else:
			col = Color("#222222") if b.mortar else Color("#ed629f")
		draw_circle(Vector2(b.x, b.y), 4.5 if (b.rk or b.mortar or b.bomb) else 2.5, col)
	tutor.draw()
	for p in parts:
		var c: Color = p.c
		c.a = clampf(p.l * 2, 0, 1)
		# осколки, а не квадраты
		var spin: float = p.l * 9.0 + p.vx
		var at := Vector2(p.x, p.y)
		draw_primitive(PackedVector2Array([at + Vector2.from_angle(spin) * 4.5, at + Vector2.from_angle(spin + 2.3) * 3.0, at + Vector2.from_angle(spin + 4.2) * 3.5]), PackedColorArray([c, c, c]), PackedVector2Array())
	for q in texts:
		var a := minf(1.0, q.l * 2.5)
		var c: Color = q.c
		c.a = a
		# появляется чуть крупнее и сразу садится в свой размер
		var size := (18 if q.big else 13) + roundi(6 * maxf(0.0, 1.0 - q.t * 8))
		draw_string_outline(font_title, Vector2(q.x - 200, q.y), q.s, HORIZONTAL_ALIGNMENT_CENTER, 400, size, 6, Color(0.1, 0.105, 0.2, a))
		text(q.x, q.y, q.s, size, c, true)
	for q in rings:
		draw_arc(Vector2(q.x, q.y), q.r * (1.0 - q.l * q.l), 0, TAU, 40, Color(0.65, 0.93, 0.57, q.l), 2 + 5 * q.l)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# метки за краем экрана
	var sonar := false
	var echo := form() == "echo"
	for s in w.segs:
		if s.t == "sonar" or s.t == "depth":
			sonar = true
	for e in Goals.marks(self) + enemies:
		if not (e.k == "base" or e.k == "goal" or e.k == "boss" or echo or (sonar and (e.k == "chest" or e.k == "digger"))):
			continue
		var x: float = e.x - cam.x
		var y: float = e.y - cam.y
		if x > 0 and x < W and y > 0 and y < H:
			continue
		var col := Color("#a6ed91") if e.k == "chest" or e.k == "goal" else (Color("#c7b2ff") if e.k == "digger" else Color("#ed629f"))
		# стрелка к цели и расстояние; отступы — под верхнюю и нижнюю панели
		var tip := Vector2(clampf(x, 26, W - 26), clampf(y, 66, H - 76))
		var dir := (Vector2(x, y) - tip).normalized()
		var r := 14.0 if e.k == "boss" else 10.0
		draw_colored_polygon(PackedVector2Array([tip + dir * r * 1.4, tip + dir.rotated(2.4) * r, tip + dir.rotated(-2.4) * r]), col)
		text(clampf(tip.x, 40, W - 40), tip.y + 28, "%d м" % roundi(Vector2(e.x - w.x, e.y - w.y).length() / 10.0), 12, Color.WHITE, false)
	if running and w.hp < w.max * 0.3:
		danger_edges(W, H, 0.28 + 0.12 * sin(now * 5))
	if running:
		draw_arc(mouse, 8, 0, TAU, 20, Color(1, 1, 1, 0.53), 2)

## Розовые края экрана: здоровья меньше трети.
func danger_edges(W: float, H: float, a: float) -> void:
	var on := Color(0.93, 0.38, 0.62, a)
	var no := Color(on, 0)
	var d := 90.0
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(d, d), Vector2(d, H - d), Vector2(0, H)]), PackedColorArray([on, no, no, on]))
	draw_polygon(PackedVector2Array([Vector2(W, 0), Vector2(W - d, d), Vector2(W - d, H - d), Vector2(W, H)]), PackedColorArray([on, no, no, on]))
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(W, 0), Vector2(W - d, d), Vector2(d, d)]), PackedColorArray([on, on, no, no]))
	draw_polygon(PackedVector2Array([Vector2(0, H), Vector2(W, H), Vector2(W - d, H - d), Vector2(d, H - d)]), PackedColorArray([on, on, no, no]))

func text(x: float, y: float, s: String, size: int, col: Color, title := true) -> void:
	var f := font_title if title else font_body
	if not title:
		# подсказки читаются и на светлом песке
		draw_string(f, Vector2(x - 199, y + 1), s, HORIZONTAL_ALIGNMENT_CENTER, 400, size, Color(0.1, 0.105, 0.2, col.a))
	draw_string(f, Vector2(x - 200, y), s, HORIZONTAL_ALIGNMENT_CENTER, 400, size, col)

## Дальний план: картинка едет медленнее земли и повторяется зеркально, чтобы не было шва.
func draw_backdrop(W: float, H: float) -> bool:
	var tint: Color = biome.sky[0].lerp(Color.WHITE, biome.get("dim", 0.6))
	var t := Art.tex("backdrop")
	if biome.has("bg") and Art.tex(biome.bg) != null:
		t = Art.tex(biome.bg)
		tint = Color.WHITE
	if t == null:
		return false
	var size := Vector2(t.get_size()) * (H * 0.85 / t.get_height())
	var ground := surface_at(clampf(cam.x + W / 2, 0, WW - 1.0)) - cam.y
	var y := minf(0.0, ground - size.y * 0.8)
	var i := floori(cam.x * 0.25 / size.x)
	while i * size.x - cam.x * 0.25 < W:
		var x := i * size.x - cam.x * 0.25
		# отрицательная ширина отражает картинку на том же месте
		bg.draw_texture_rect(t, Rect2(x, y, -size.x if posmod(i, 2) == 1 else size.x, size.y), false, tint)
		i += 1
	return true

## Спрайт шириной wd. foot: точка p внизу по центру, иначе в середине. Возвращает false, если файла нет.
func sprite(name: String, p: Vector2, wd: float, foot := false, rot := 0.0, tint := Color.WHITE, mirror := Vector2.ONE) -> bool:
	var t := Art.tex(name)
	if t == null:
		return false
	var size := Vector2(wd, wd * t.get_height() / t.get_width())
	var xf := Transform2D(0, Vector2(-roundf(cam.x), -roundf(cam.y)))
	draw_set_transform_matrix(xf * Transform2D(rot, mirror, 0, p))
	draw_texture_rect(t, Rect2(Vector2(-size.x / 2, -size.y if foot else -size.y / 2), size), false, tint)
	draw_set_transform_matrix(xf)
	return true

## Деталь червя смотрит вправо; когда он ползёт влево, она переворачивается, и турель остаётся сверху.
## body — высота самого тела: турель торчит над ним и не сдвигает сегмент с линии червя.
func worm_part(name: String, p: Vector2, wd: float, ang: float, tint := Color.WHITE, body := 0.0) -> bool:
	var up := -1.0 if cos(ang) < 0 else 1.0
	var t := Art.tex(name)
	if t != null and body > 0.0:
		p += Vector2(0, -up * maxf(0.0, wd * t.get_height() / t.get_width() - body) / 2).rotated(ang)
	return sprite(name, p, wd, false, ang, tint, Vector2(1, up))

func draw_tail(w: Dictionary) -> void:
	var last := Vector2(w.x, w.y)
	var ang: float = w.a
	if not w.segs.is_empty():
		var s: Dictionary = w.segs[-1]
		var front := last if w.segs.size() == 1 else Vector2(w.segs[-2].x, w.segs[-2].y)
		last = Vector2(s.x, s.y)
		ang = (front - last).angle()
	worm_part("tail", last - Vector2(cos(ang), sin(ang)) * 28, 40, ang)

func half_disc(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 17:
		var a := PI + PI * i / 16.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(pts, col)

func draw_enemy(e: Dictionary, w: Dictionary) -> void:
	var fl: bool = e.hit > 0
	var white := Color.WHITE
	var tint := Color(2.6, 2.6, 2.6) if fl else white
	var side := Vector2(-1.0 if w.x < e.x else 1.0, 1)
	var at := Vector2(e.x, e.y)
	match e.k:
		"base":
			var pt := now * 1000 / 300.0
			var wy: float = e.y + 70
			var col := Color(0.93, 0.38, 0.62, 0.45 + 0.35 * sin(pt))
			if e.get("plate", false):
				Wake.draw_plate(self, e)
			else:
				draw_dashed_line(Vector2(e.x, e.y + 6), Vector2(e.x, wy - 14), col, 3, 6)
				draw_circle(Vector2(e.x, wy), 12 + 3 * sin(pt), Color(0.93, 0.38, 0.62, 0.25))
				draw_arc(Vector2(e.x, wy), 12 + 3 * sin(pt), 0, TAU, 24, col, 3)
			if not w.air and tutor.on:
				text(e.x, wy + 30, "вынырни здесь ↑", 12, white, false)
			if not sprite("base_elite" if e.elite and Art.tex("base_elite") else "base", at + Vector2(0, 2), 80, true, 0, tint):
				draw_rect(Rect2(e.x - 32, e.y - 38, 64, 38), white if fl else Color("#39466b"))
				draw_rect(Rect2(e.x - 32, e.y - 38, 64, 6), Color("#a6ed91") if e.elite else Color("#ed629f"))
				draw_rect(Rect2(e.x - 6, e.y - 56, 12, 20), Color("#191b32"))
				draw_rect(Rect2(e.x - 22, e.y - 26, 8, 8), Color("#ed629f"))
				draw_rect(Rect2(e.x + 14, e.y - 26, 8, 8), Color("#ed629f"))
			hp_bar(e.x, e.y - 64, 60, e.hp / e.max)
		"tank":
			if e.has("cargo"):
				Goals.draw_cargo(self, e)
			if not sprite("tank", at + Vector2(0, 1), 54 if e.has("cargo") else 40, true, 0, tint, side):
				draw_rect(Rect2(e.x - 12, e.y - 10, 24, 10), white if fl else Color("#2b3152"))
				draw_rect(Rect2(e.x - 8, e.y - 16, 16, 6), Color("#ed629f"))
				draw_rect(Rect2(e.x - 12, e.y - 3, 24, 3), Color("#111111"))
			if e.hp < e.max:
				hp_bar(e.x, e.y - 22, 24, e.hp / e.max)
		"bunker":
			if not sprite("bunker", at + Vector2(0, 2), 46, true, 0, tint, side):
				half_disc(Vector2(e.x, e.y), 18, white if fl else Color("#39466b"))
				var rot := -PI / 2 + (0.5 if w.x > e.x else -0.5)
				var c := Vector2(e.x, e.y - 12)
				var dir := Vector2(cos(rot), sin(rot))
				draw_line(c, c + dir * 18, Color("#222222"), 6)
			if e.hp < e.max:
				hp_bar(e.x, e.y - 26, 30, e.hp / e.max)
		"sensor":
			if not sprite("sensor", at + Vector2(0, 2), 19, true, 0, tint if e.cd <= 0 or fl else Color(0.6, 0.6, 0.7)):
				draw_rect(Rect2(e.x - 2, e.y - 30, 4, 30), white if fl else Color("#2b3152"))
				draw_circle(Vector2(e.x, e.y - 32), 5, Color("#555555") if e.cd > 0 else Color(0.93, 0.38, 0.62, 0.6 + 0.4 * sin(now * 1000 / 120.0)))
			if not w.air and absf(w.x - e.x) < 260:
				draw_arc(Vector2(e.x, e.y), 90, 0, PI, 24, Color(0.93, 0.38, 0.62, 0.25), 2)
				dashed_arc(Vector2(e.x, e.y), 200, Color(0.93, 0.38, 0.62, 0.25))
		"digger":
			if not worm_part("digger", at, 42, e.a, tint):
				draw_circle(Vector2(e.x, e.y), 13, white if fl else Color("#6a4f8f"))
				var xf := Transform2D(e.a, Vector2(e.x, e.y))
				draw_colored_polygon(PackedVector2Array([xf * Vector2(10, -7), xf * Vector2(22, 0), xf * Vector2(10, 7)]), Color("#dddddd"))
			if e.hp < e.max:
				hp_bar(e.x, e.y - 20, 24, e.hp / e.max)
		"chest":
			draw_circle(Vector2(e.x, e.y), 26, Color(0.65, 0.93, 0.57, 0.25 + 0.2 * sin(now * 1000 / 200.0)))
			if not sprite("chest", at, 32):
				draw_rect(Rect2(e.x - 10, e.y - 8, 20, 16), Color("#a6ed91"))
				draw_rect(Rect2(e.x - 10, e.y - 8, 20, 16), Color("#5a3a10"), false, 2)
		"boss":
			if e.has("deep"):
				Sleeper.draw(self, e, fl)
				return
			if e.pump:
				Pump.draw(self, e, tint, fl)
				if e.open:
					aim_marks(e)
				return
			if not sprite("boss", at + Vector2(0, 4), 144, true, 0, tint):
				draw_rect(Rect2(e.x - 62, e.y - 60, 124, 52), white if fl else Color("#39466b"))
				draw_rect(Rect2(e.x - 66, e.y - 12, 132, 12), Color("#111111"))
				draw_rect(Rect2(e.x - 62, e.y - 60, 124, 7), Color("#ed629f"))
				draw_rect(Rect2(e.x - 10, e.y - 84, 20, 26), Color("#191b32"))
			var dr := 10.0
			if e.open:
				dr = 30.0
			elif e.st == "drill":
				dr = 10.0 + (Data.BOSS_DRILL - e.t) / Data.BOSS_DRILL * 20 + 3 * sin(now * 60)
			draw_colored_polygon(PackedVector2Array([Vector2(e.x - 14, e.y), Vector2(e.x, e.y + dr), Vector2(e.x + 14, e.y)]), Color("#999999"))
			if e.open:
				aim_marks(e)
			elif e.st == "drill":
				draw_arc(Vector2(e.x, e.y + 30), 44, 0, PI, 24, Color(0.93, 0.38, 0.62, 0.7), 3)
				text(e.x, e.y + 98, "бурит — опасно", 12, Color("#ed629f"), false)
		_:
			if not sprite("drone", at, 38, false, 0, tint, side):
				draw_circle(Vector2(e.x, e.y), 9, white if fl else Color("#ed629f"))
				draw_line(Vector2(e.x - 16, e.y - 8), Vector2(e.x + 16, e.y - 8), Color("#2b3152"), 3)

func dashed_arc(c: Vector2, r: float, col: Color) -> void:
	var n := 40
	for i in range(0, n, 2):
		draw_arc(c, r, PI * i / n, PI * (i + 1) / n, 3, col, 2)

func draw_head(w: Dictionary, base_xf: Transform2D) -> void:
	# перегрев виден по цвету головы, как и раньше
	if worm_part("head_" + head_kind, Vector2(w.x, w.y) + Vector2(cos(w.a), sin(w.a)) * 5, 58, w.a, Color(1.0, 0.62, 0.78) if w.oh else Color.WHITE):
		return
	draw_set_transform_matrix(base_xf * Transform2D(w.a, Vector2(w.x, w.y)))
	draw_circle(Vector2.ZERO, 19, Color("#191b32"))
	var hc := Color("#2fa897")
	if w.oh:
		hc = Color("#e0e0e0")
	elif head_kind == "maw":
		hc = Color("#b3405a")
	elif head_kind == "ram":
		hc = Color("#8a7a5a")
	draw_circle(Vector2.ZERO, 16, hc)
	var tc := Color("#d9e3e0")
	var t := now * 1000 / 90.0
	if head_kind == "ram":
		draw_rect(Rect2(12, -12, 10, 24), tc)
	elif head_kind == "maw":
		var o := absf(sin(now * 1000 / 200.0)) * 8
		draw_colored_polygon(PackedVector2Array([Vector2(12, -4 - o), Vector2(26, -2), Vector2(12, 0)]), tc)
		draw_colored_polygon(PackedVector2Array([Vector2(12, 4 + o), Vector2(26, 2), Vector2(12, 0)]), tc)
	else:
		for k in 5:
			var a := t + k * 1.256
			var pts := PackedVector2Array([Vector2(14, 0), Vector2(14 + cos(a) * 4 + 8, sin(a) * 12), Vector2(24, 0)])
			if absf(sin(a) * 12) > 0.5:
				draw_colored_polygon(pts, tc)
	draw_circle(Vector2(4, -7), 3, Color("#ed629f"))
	draw_circle(Vector2(4, 7), 3, Color("#ed629f"))

func seg_letter(s: Dictionary) -> String:
	return Data.MODS[s.t].l + ("+" if s.pw > 1.0 else "")

func draw_seg(x: float, y: float, s: Dictionary, tri: bool, alpha := 1.0, ang := 0.0) -> void:
	var m: Dictionary = Data.MODS[s.t]
	var p := Vector2(x, y)
	if tri:
		draw_circle(p, 17 if Art.tex("seg_" + s.t) == null else 21, Color(0.65, 0.93, 0.57, alpha))
	if worm_part("seg_" + s.t, p, 42, ang, Color(1, 1, 1, alpha), 22.0):
		if s.pw > 1.0:
			draw_arc(p, 21, 0, TAU, 24, Color(1, 1, 1, alpha), 2)
		if Art.borrowed("seg_" + s.t):
			draw_arc(p, 21, 0, TAU, 24, Color(m.c, alpha), 3.5)
		if s.hp < s.max:
			hp_bar(x, y - 30, 22, s.hp / s.max)
		return
	draw_circle(p, 15, Color(0.1, 0.105, 0.2, alpha))
	var c: Color = m.c
	c.a = alpha
	draw_circle(p, 12, c)
	draw_circle(p + Vector2(2, 3), 7, Color(0, 0, 0, 0.53 * alpha))
	if s.pw > 1.0:
		draw_arc(p, 14, 0, TAU, 24, Color(1, 1, 1, alpha), 2)
	text(x, y + 4, seg_letter(s), 11, Color(0.07, 0.07, 0.07, alpha), true)
	if s.hp < s.max:
		hp_bar(x, y - 19, 22, s.hp / s.max)

## Куда бить открытого босса: ширина между пунктирами равна ядру.
func aim_marks(e: Dictionary) -> void:
	draw_circle(Vector2(e.x, e.y - 6), 14, Color(0.93, 0.38, 0.62, 0.6 + 0.4 * sin(now * 1000 / 80.0)))
	# метка точного удара: ширина равна ядру
	var pt := now * 1000 / 150.0
	var col := Color(0.65, 0.93, 0.57, 0.65 + 0.35 * sin(pt))
	for sx in [-Data.BOSS_CORE, Data.BOSS_CORE]:
		draw_dashed_line(Vector2(e.x + sx, e.y + 6), Vector2(e.x + sx, e.y + 100), col, 3, 6)
	draw_arc(Vector2(e.x, e.y + 80), 14 + 3 * sin(pt), 0, TAU, 24, col, 3)
	text(e.x, e.y + 122, "бей снизу ↑", 14, Color.WHITE, false)

func hp_bar(x: float, y: float, wd: float, k: float) -> void:
	draw_rect(Rect2(x - wd / 2, y, wd, 4), Color(0, 0, 0, 0.67))
	draw_rect(Rect2(x - wd / 2, y, wd * maxf(0, k), 4), Color("#7ee07e") if k > 0.4 else Color("#ed629f"))


# ---------- забег, линька, конец ----------
func begin(first_shard := "") -> void:
	if not has_head(head_kind):
		head_kind = "drill"
	layer = 1
	# стволы открывает второй акт; обучение всегда идёт в скважине
	shaft = shaft_choice() if int(meta.act) >= 2 and meta.tut else ""
	run_layers = Data.DEEP_LAYERS if shaft == "deep" else Data.SHAFT_LAYERS if shaft != "" else Data.RUN_LAYERS
	shards = [first_shard] if first_shard != "" else []
	wake = wake_choice() if shaft == "deep" else 0
	quake = Wake.fresh()
	tally = {"outs": 0, "hurt": false, "hot": false, "heard": false, "back": 0, "alloys": 0, "elites": 0, "goals": [], "base": -99.0}
	run_feats = []
	goal_next = ""
	shard_due = false
	heart_used = false
	spit = 0
	ghost = false
	paused = false
	route = "ore"
	run_tokens = 0
	run_time = 0.0
	hurt_by = ""
	stats = {"eaten": 0, "bases": 0}
	worm = new_worm()
	start_layer()
	var vs := get_viewport_rect().size
	cam = Vector2(worm.x - vs.x / 2, worm.y - vs.y / 2)
	ui.hide_overlays()
	running = true

## Выбранный в меню ствол, а без выбора — первый незакрытый; с третьего акта ведёт на дно.
func shaft_choice() -> String:
	if Data.SHAFTS.has(pick_shaft) or (pick_shaft == "deep" and int(meta.act) >= 3):
		return pick_shaft
	if int(meta.act) >= 3:
		return "deep"
	for k in Data.SHAFTS:
		if not meta.closed.has(k):
			return k
	return Data.SHAFTS.keys()[0]

func open_molt() -> void:
	running = false
	var keys: Array = own_mods()
	keys.shuffle()
	var opts := keys.slice(0, mini(4 if has_shard("choice") else 3, keys.size()))
	hidden_mod = opts[3] if opts.size() > 3 else ""
	if tutor.molt:
		opts = ["gen", "rocket", "armor"]  # на первой линьке связка с пушками видна сразу
	if form() != "hunger":
		worm.hp = minf(worm.max, worm.hp + (15 if wake >= 5 else 30))
	for s in worm.segs:
		s.hp = s.max if wake < 5 else minf(s.max, s.hp + s.max / 2)
		if s.t == "saver":
			s.save = mini(4, s.save + 1)
	worm.heat = 0.0
	worm.oh = false
	welds_left = Data.WELDS_PER_MOLT
	var next_boss := layer + 1 >= run_layers
	goal_next = Goals.pick(self, layer + 1)
	var rs: Array = []
	if next_boss and shaft == "deep":
		rs = [["boss", "На самое дно", "Последний слой: ни машин, ни поверхности. Заманивай отростки в валуны и перекусывай."]]
	elif next_boss:
		rs = [["boss", "К боссу", "Финал забега: Насос. Перегрызи три трубы под землёй, потом бей в днище снизу." if pump_boss() else "Финал забега. Когда бур застрянет, бей в открытое днище снизу."]]
	elif wake >= 4 and layer + 1 == run_layers - 1:
		rs = [["duo", "Две машины", "Комбайн и Насос на одном слое. Начинай с того, кто открылся."]]
	else:
		var rk: Array = Data.ROUTES.keys()
		rk.shuffle()
		for k in rk.slice(0, 2):
			rs.append([k, Data.ROUTES[k].n, Data.ROUTES[k].d])
	ui.show_molt(opts, rs)
	if shard_due:
		shard_due = false
		var offer := shard_offer()
		if not offer.is_empty():
			ui.show_shards(offer, "Осколок с элитной базы", func(k): shards.append(k))

func choose_route(r: String) -> void:
	route = r
	layer += 1
	start_layer()
	ui.hide_overlays()
	running = true

func victory() -> void:
	running = false
	ui.update_hud(worm, tri_cache)
	snd.play("win")
	meta.faces[head_kind] = 1
	if meta.faces.size() >= Data.HEADS.size():
		feat("faces")
	if not tally.hot:
		feat("cold")
	if not tally.heard:
		feat("silent")
	if wake >= 5:
		feat("vigil")
	var r := run_result(true)
	r.merge(progress())
	save_meta()
	if r.get("finale", false):
		ui.show_finale(func(): ui.show_over(true, r))
	else:
		ui.show_over(true, r)

func game_over() -> void:
	if not running or won:
		return
	running = false
	snd.play("lose")
	var r := run_result(false)
	var n := int(meta.frag)
	if n < Story.LOSS.size():
		r["story"] = Story.LOSS[n]
		meta.frag = n + 1
	save_meta()
	ui.show_over(false, r)

## Что победа меняет в большой игре: {"story": строка истории, "news": что открылось}.
func progress() -> Dictionary:
	if shaft == "":
		if int(meta.act) >= 2:
			return {"story": Story.WIN.again, "news": ""}
		meta.act = 2
		return {"story": Story.WIN.act1, "news": "Открыт второй акт: четыре ствола со своими правилами и сплавы модулей."}
	if shaft == "deep":
		if int(meta.act) >= 4:
			return wake_progress()
		meta.act = 4
		return {"story": Story.WIN.deep, "news": "История пройдена. Открыто Пробуждение: пять ступеней спуска, на каждой новое правило.", "finale": true}
	if meta.closed.has(shaft):
		return {"story": Story.WIN.again, "news": ""}
	meta.closed[shaft] = 1
	pick_shaft = ""
	var n: int = meta.closed.size()
	# ствол мог появиться в обновлении, когда игрок уже спустился на дно
	if int(meta.act) >= 3:
		return {"story": Story.WIN.late, "news": "Закрыто стволов: %d из %d." % [n, Data.SHAFTS.size()]}
	if n < Data.SHAFTS.size():
		return {"story": Story.WIN["shaft%d" % n], "news": "Закрыто стволов: %d из %d." % [n, Data.SHAFTS.size()]}
	meta.act = 3
	return {"story": Story.WIN.shaft4, "news": "Открыт третий акт: спуск на дно и облики голов."}

## Победа на новой ступени открывает следующую.
func wake_progress() -> Dictionary:
	var story: String = Story.WIN.deep if wake == 0 else Story.WIN.vigil if wake >= Data.WAKE.size() else Story.WIN.wake
	if wake <= int(meta.wake):
		return {"story": story, "news": ""}
	meta.wake = wake
	pick_wake = -1
	if wake >= Data.WAKE.size():
		return {"story": story, "news": "Пройдены все пять ступеней Пробуждения."}
	return {"story": story, "news": "Ступень %d пройдена. Открыта ступень %d: «%s»." % [wake, wake + 1, Data.WAKE[wake].n]}

## Итоги забега и рекорды: "new" перечисляет побитые.
func run_result(win: bool) -> Dictionary:
	var best: Dictionary = meta.get("best", {})
	var fresh: Array = []
	var done := {"layer": layer if win else layer - 1, "bases": stats.bases, "eaten": stats.eaten}
	for k in done:
		if done[k] > int(best.get(k, 0)):
			best[k] = done[k]
			fresh.append(k)
	var key := "deep" if shaft == "deep" else "pump" if pump_boss() else "boss"
	if win and (not best.has(key) or boss_time < best[key]):
		best[key] = snappedf(boss_time, 0.1)
		fresh.append("boss")
	meta["best"] = best
	# журнал забегов: по нему сверяем расчётную длину игры с настоящей
	meta.log.append({"act": meta.act, "shaft": shaft, "layer": layer, "win": win, "sec": int(run_time), "tokens": run_tokens, "head": head_kind, "form": form(), "wake": wake, "goals": tally.goals, "by": "" if win else hurt_by})
	meta.log = meta.log.slice(-100)
	save_meta()
	return {"new": fresh, "best": best, "time": run_time, "by": hurt_by}

## Связки тела по порядку модулей: [[текст, вес], ...]. Вес нужен, чтобы подсказать лучшее место.
func links_of(segs: Array) -> Array:
	var res: Array = []
	var tri := runs_of(segs)
	for i in segs.size():
		var s: Dictionary = segs[i]
		var me: String = Data.MODS[s.t].n
		for j in [i - 1, i + 1]:
			if j < 0 or j >= segs.size():
				continue
			var o: String = segs[j].t
			var pair := "%s + %s: " % [me, Data.MODS[o].n]
			if s.t == "reactor" and Data.WEAP.has(o):
				res.append([pair + "чаще на 60%, жар вдвое меньше", 5.0])
			elif s.t == "gen" and Data.WEAP.has(o):
				res.append([pair + "стреляет на %d%% чаще" % roundi(60 * s.pw), 3.0])
			elif s.t == "cooler" and Data.WEAP.has(o):
				res.append([pair + "греет вдвое меньше", 2.0])
			elif s.t == "magnet" and o == "armor":
				res.append([pair + "чинит её в бою", 2.0])
			elif Data.ARMOR.has(s.t) and not Data.ARMOR.has(o):
				res.append([pair + "−%d%% урона соседу" % roundi(30 * s.pw), 1.0])
			elif s.t == "saver":
				res.append([pair + "крепнет с каждой линькой", 1.5])
			elif s.t == "shield" or s.t == "mirror":
				res.append([pair + "закрыт куполом", 1.0])
		# тройка считается один раз, по её первому сегменту
		var first: bool = not range(maxi(0, i - 2), i).any(func(k): return segs[k].t == s.t and tri[k])
		if tri[i] and first:
			var what := "звено из трёх без особого бонуса"
			if Data.WEAP.has(s.t):
				what = Data.TRIPLE.weapon
			elif Data.TRIPLE.has(s.t):
				what = Data.TRIPLE[s.t]
			else:
				continue
			res.append(["Тройка «%s»: %s" % [me, what], 4.0])
	return res

## Что изменится, если тело станет таким: {"plus": [...], "minus": [...], "gain": число}.
func links_change(after: Array) -> Dictionary:
	var a: Array = links_of(worm.segs)
	var b: Array = links_of(after)
	var gain := 0.0
	for x in b:
		gain += x[1]
	for x in a:
		gain -= x[1]
	var minus: Array = a.map(func(x): return x[0])
	var plus: Array = []
	for x in b:
		if minus.has(x[0]):
			minus.erase(x[0])
		else:
			plus.append(x[0])
	return {"plus": uniq_of(plus), "minus": uniq_of(minus), "gain": gain}

func uniq_of(list: Array) -> Array:
	var res: Array = []
	for x in list:
		if not res.has(x):
			res.append(x)
	return res

## Тело с новым модулем: at = -1 — в хвост, иначе вместо сегмента.
func body_with(t: String, at: int) -> Array:
	var segs: Array = worm.segs.duplicate()
	if at < 0:
		segs.append(mk_seg(t))
	else:
		segs[at] = mk_seg(t)
	return segs

func synergy_text() -> String:
	var uniq: Array = []
	for x in links_of(worm.segs):
		if not uniq.has(x[0]):
			uniq.append(x[0])
	if uniq.is_empty():
		return "Связок пока нет: они появляются между соседними модулями."
	return "Работает сейчас: " + "; ".join(PackedStringArray(uniq)) + "."
