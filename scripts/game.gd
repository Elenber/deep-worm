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

var font_title: Font = preload("res://assets/fonts/RussoOne-Regular.ttf")
var font_body: Font = preload("res://assets/fonts/Rubik.ttf")

# ---------- мир ----------
var grid := PackedByteArray()
var surf := PackedInt32Array()
var img_data := PackedByteArray()
var terrain_tex: ImageTexture
var dirty := true
var seed_v := 1
var biome: Dictionary = Data.BIOMES[0]
var sand_active := {}   # колонка -> сколько ещё кадров её проверять

# ---------- состояние ----------
var meta := {"tokens": 0, "heads": {"drill": 1}, "mods": {"gun": 1, "flak": 1, "rocket": 1, "gen": 1, "armor": 1, "magnet": 1}, "tut": 0}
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
var cam := Vector2.ZERO
var stats := {"eaten": 0, "bases": 0}
var clear_t := 0.0
var route := "ore"
var head_kind := "drill"
var run_tokens := 0
var tut = null          # null = обучения нет, иначе шаг 0..4
var tut_moved := 0.0
var tut_hide_t := -1.0
var tri_cache: Array = []
var hud_t := 0.0
var now := 0.0           # секунды с запуска, для анимаций
var mouse_override = null # для автотестов: Vector2 в координатах экрана


func _ready() -> void:
	randomize()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	grid.resize(GW * GH)
	surf.resize(GW)
	img_data.resize(GW * GH * 4)
	load_meta()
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
			meta[k] = s[k]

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


# ---------- земля ----------
func idx(x: int, y: int) -> int:
	return y * GW + x

func get_cell(x: int, y: int) -> int:
	if x < 0 or x >= GW or y >= GH:
		return 5
	if y < 0:
		return 0
	return grid[y * GW + x]

func paint(x: int, y: int) -> void:
	var i := y * GW + x
	var m := grid[i]
	var p := i * 4
	if m == 0:
		img_data[p + 3] = 0
		return
	var col: Color = biome.m[m]
	var j := (Data.h2(x, y, 7) - 0.5) * 26.0 * (0.4 if m == 4 else 1.0)
	img_data[p] = clampi(int(col.r8 + j), 0, 255)
	img_data[p + 1] = clampi(int(col.g8 + j), 0, 255)
	img_data[p + 2] = clampi(int(col.b8 + j), 0, 255)
	img_data[p + 3] = 255

func setc(x: int, y: int, m: int) -> void:
	if x < 0 or y < 0 or x >= GW or y >= GH:
		return
	grid[y * GW + x] = m
	paint(x, y)
	dirty = true
	for cx in [x - 1, x, x + 1]:
		sand_active[cx] = 90

func gen_world(ore_boost: bool) -> void:
	seed_v = randi() % 1000000
	biome = Data.BIOMES[(layer - 1) % Data.BIOMES.size()]
	var ore_t := 0.66 if ore_boost else 0.73
	for x in GW:
		surf[x] = floori(58 + Data.fbm(x / 60.0, 0, seed_v) * 40 - 20)
	for y in GH:
		for x in GW:
			var m := 0
			var s := surf[x]
			if y >= GH - 3:
				m = 5
			elif y >= s:
				var d := y - s
				m = 1 if d < 10 + Data.fbm(x / 20.0, 1, seed_v) * 8 else 2
				if Data.fbm(x / 26.0, y / 26.0, seed_v + 5) > 0.62 and d > 6:
					m = 3
				if Data.fbm(x / 9.0, y / 9.0, seed_v + 9) > ore_t and d > 4:
					m = 4
				if Data.fbm(x / 34.0, y / 18.0, seed_v + 13) > 0.68 and d > 25:
					m = 0
			grid[y * GW + x] = m
	for y in GH:
		for x in GW:
			paint(x, y)
	sand_active.clear()
	for x in GW:
		sand_active[x] = 30
	dirty = true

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
	var mx := 90.0 if t == "armor" else 30.0
	return {"t": t, "hp": mx, "max": mx, "cd": randf(), "x": 0.0, "y": 0.0, "air": false,
		"sh": 40.0 if t == "shield" else 0.0, "shT": 0.0, "beam": null, "fx": 0.0, "fy": 0.0}

func new_worm() -> Dictionary:
	var h: Dictionary = Data.HEADS[head_kind]
	var segs: Array = []
	for t in ["gun", "gun", "gen", "gun", "armor"]:
		segs.append(mk_seg(t))
	return {"x": WW / 2.0, "y": 0.0, "a": -PI / 2, "vx": 0.0, "vy": 0.0, "air": false,
		"hp": float(h.hp), "max": float(h.hp), "heat": 0.0, "oh": false, "ore": 0.0, "need": 18.0,
		"trail": [], "segs": segs}

func hb(e: Dictionary) -> Array:
	return Data.HITBOX[e.k]

func mk_enemy(k: String, x: float, y: float, hp: float, extra := {}) -> Dictionary:
	var e := {"k": k, "x": x, "y": y, "hp": hp, "max": hp, "cd": 0.0, "hit": 0.0, "eaten": false}
	e.merge(extra, true)
	return e

func start_layer() -> void:
	gen_world(route == "ore")
	enemies = []; bullets = []; parts = []; texts = []; tails = []; warns = []
	var w := worm
	w.x = WW / 2.0
	w.y = surface_at(WW / 2.0) + 140
	w.a = -PI / 2
	w.air = false
	w.vx = 0.0
	w.vy = -100.0
	w.trail = []
	for i in 200:
		w.trail.append(Vector2(w.x, w.y + i * 2))
	var boss_l := layer % 3 == 0
	var tut_l: bool = layer == 1 and not meta.tut
	var place := func() -> float:
		var x := 0.0
		while true:
			x = 200 + randf() * (WW - 400)
			if absf(x - WW / 2.0) >= 260:
				break
		return x
	var nb := 1 if tut_l else (0 if boss_l else 1 + mini(layer, 4))
	for i in nb:
		var elite: bool = route == "elite" and i == 0 and not tut_l
		var hp := (140.0 + layer * 40) * (2.0 if elite else 1.0)
		var e := mk_enemy("base", WW / 2.0 + 420 if tut_l else place.call(), 0, hp, {"cd": 3.0, "spawn": 4.0, "elite": elite})
		carve_base(e)
		enemies.append(e)
	if boss_l:
		var x := WW / 2.0 + 600
		var hp := 900.0 + layer * 150
		enemies.append(mk_enemy("boss", x, surface_at(x), hp, {"dir": -1.0, "st": "move", "t": 5.0, "cd": 2.0, "spawn": 6.0, "open": false, "ramT": 0.0}))
	for i in (1 if tut_l else 2 + layer):
		enemies.append(mk_tank(place.call()))
	if not tut_l:
		for i in 1 + layer / 2:
			var x: float = place.call()
			enemies.append(mk_enemy("sensor", x, surface_at(x), 20))
	if layer >= 2:
		for i in layer / 2:
			var x: float = place.call()
			enemies.append(mk_enemy("bunker", x, surface_at(x), 60.0 + layer * 10, {"cd": 3.0}))
		for i in layer - 1:
			var x: float = place.call()
			enemies.append(mk_enemy("digger", x, surface_at(x) + 400 + randf() * 300, 40.0 + layer * 8, {"a": 0.0}))
	if route == "chest" and not boss_l:
		var x: float = place.call()
		var y := surface_at(x) + 300 + randf() * 250
		enemies.append(mk_enemy("chest", x, y, 1))
		carve(x, y, 4, false)
	tut = 0 if tut_l else null
	tut_hide_t = -1.0
	ui.set_layer_text(str(layer) + " · " + biome.name + (" · БОСС" if boss_l else ""))
	ui.flash("Слой %d: Бур-комбайн!" % layer if boss_l else "Слой %d: %s" % [layer, biome.name])
	clear_t = 0.0
	ui.show_bossbar(boss_l)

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

func say(x: float, y: float, s: String, big := false, col = null) -> void:
	if texts.size() > 60:
		texts.pop_front()
	var c: Color = col if col != null else (Color("#ffc94a") if big else Color.WHITE)
	texts.append({"x": x + (randf() - 0.5) * 14, "y": y, "s": s, "l": 1.4 if big else 0.6, "big": big, "c": c})

func ore_mult() -> float:
	var m := 1.0
	var run := 0
	for s in worm.segs:
		if s.t == "magnet":
			m += 0.4
			run += 1
			if run == 3:
				m += 0.4
		else:
			run = 0
		if s.t == "sonar":
			m += 0.25
	return m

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
		if randf() < 0.5:
			burst(px, py, 2, Color("#ffd84a"), 120, 0.4)
	return rock

func explode(x: float, y: float, r: float, dmg: float, friendly := false) -> void:
	carve(x, y, roundi(r / C), false)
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
	var s: Array = worm.segs
	var res: Array = []
	res.resize(s.size())
	res.fill(false)
	var i := 0
	while i < s.size():
		var j := i
		while j + 1 < s.size() and s[j + 1].t == s[i].t:
			j += 1
		if j - i >= 2:
			for k in range(i, j + 1):
				res[k] = true
		i = j + 1
	return res

func seg_at(i: int):
	var s: Array = worm.segs
	return s[i] if i >= 0 and i < s.size() else null

func seg_dr(i: int) -> float:
	var dr := 1.0
	var a = seg_at(i - 1)
	var b = seg_at(i + 1)
	if a and a.t == "armor":
		dr *= 0.7
	if b and b.t == "armor":
		dr *= 0.7
	if worm.segs[i].t == "armor" and i < tri_cache.size() and tri_cache[i]:
		dr *= 0.5
	return dr

func shield_for(i: int):
	for k in [i, i - 1, i + 1]:
		var q = seg_at(k)
		if q and q.t == "shield" and q.sh > 0:
			return q
	return null

func hit_seg(i: int, d: float) -> void:
	if i >= worm.segs.size():
		return
	var s: Dictionary = worm.segs[i]
	d *= seg_dr(i)
	var sh = shield_for(i)
	if sh:
		var a := minf(sh.sh, d)
		sh.sh -= a
		sh.shT = 2.0
		d -= a
		burst(s.x, s.y, 3, Color("#8fe9ff"), 100, 0.25)
		if d <= 0:
			return
	s.hp -= d
	burst(s.x, s.y, 4, Color("#ff5a3c"), 120, 0.3)
	if s.hp <= 0:
		burst(s.x, s.y, 24, Data.MODS[s.t].c, 260, 0.8)
		shake = 10
		var rest: Array = worm.segs.slice(i + 1)
		worm.segs.resize(i)
		if rest.size() > 0:
			for q in rest:
				q.fx = q.x
				q.fy = q.y
			tails.append({"segs": rest, "t": 6.0})
			ui.flash("Хвост оторван! Подбери его головой")
		else:
			ui.flash("Сегмент потерян!")

func hit_head(d: float) -> void:
	worm.hp -= d
	shake = maxf(shake, 5)
	burst(worm.x, worm.y, 5, Color("#ff5a3c"), 140, 0.3)
	if worm.hp <= 0:
		game_over()

func damage_near(x: float, y: float, r: float, d: float) -> void:
	if Vector2(worm.x - x, worm.y - y).length() < r:
		hit_head(d)
	for i in range(worm.segs.size() - 1, -1, -1):
		if i >= worm.segs.size():
			continue
		var s: Dictionary = worm.segs[i]
		if Vector2(s.x - x, s.y - y).length() < r:
			hit_seg(i, d)

func dmg_enemy(e: Dictionary, d: float, src := "") -> void:
	if e.k == "chest":
		return
	if e.k == "boss" and not e.open and src != "breach":
		d *= 0.2
	e.hp -= d
	e.hit = 0.1
	if d >= 3:
		var grey = Color("#999999") if e.k == "boss" and not e.open else null
		say(e.x, e.y - hb(e)[2] - hb(e)[1] - 6, str(roundi(d)), false, grey)


# ---------- обновление ----------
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
	queue_redraw()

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
		if s.t == "cooler":
			cool += 0.35
	var use_boost: bool = boost and not w.oh
	if use_boost:
		w.heat += 30 * dt
	w.heat -= (6.0 if (w.air or not in_solid) else 38.0) * cool * dt
	w.heat = maxf(0.0, w.heat)
	if w.heat >= 100:
		if not w.oh:
			w.oh = true
			ui.flash("Перегрев! Ныряй остывать")
		w.heat = 100.0
	if w.oh and w.heat < 40:
		w.oh = false
	if not w.air:
		var tr: float = H.turn * (0.75 if use_boost else 1.0)
		w.a += clampf(da, -tr * dt, tr * dt)
		var rock := carve(w.x + cos(w.a) * 10, w.y + sin(w.a) * 10, 4, true)
		var sp := (430.0 if use_boost else 270.0) * (0.55 if rock > 6 else 1.0)
		var k := minf(1.0, 8 * dt)
		w.vx += (cos(w.a) * sp - w.vx) * k
		w.vy += (sin(w.a) * sp - w.vy) * k
		if randf() < 0.4:
			burst(w.x, w.y, 1, dirt_color(), 90, 0.35)
		if not in_solid and w.y < surface_at(w.x) + C * 2:
			w.air = true
			shake = maxf(shake, 8)
			burst(w.x, w.y, 26, dirt_color(), 300, 0.8)
			breach_strike(use_boost)
	else:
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
			shake = maxf(shake, 5)
			burst(w.x, w.y, 16, dirt_color(), 220, 0.6)
	w.x += w.vx * dt
	w.y += w.vy * dt
	if w.x < 20:
		w.x = 20.0; w.vx = absf(w.vx); w.a = 0.0
	if w.x > WW - 20:
		w.x = WW - 20.0; w.vx = -absf(w.vx); w.a = PI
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
		var f: Dictionary = T.segs[0]
		if Vector2(f.fx - w.x, f.fy - w.y).length() < 34:
			for q in T.segs:
				w.segs.append(q)
			tails.remove_at(i)
			ui.flash("Хвост подобран!")
			burst(w.x, w.y, 20, Color("#3fd6c0"), 200, 0.6)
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
		var pool: Array = Data.MODS.keys().filter(func(k): return has_mod(k) and k != "shield")
		var t: String = pool.pick_random()
		w.segs.append(mk_seg(t))
		ui.flash("+ сегмент: " + Data.MODS[t].n)
		burst(w.x, w.y, 20, Color("#ffd84a"), 200, 0.6)
	# пассивки
	for i in w.segs.size():
		var s: Dictionary = w.segs[i]
		if s.t == "magnet":
			for n in [seg_at(i - 1), seg_at(i + 1)]:
				if n and n.t == "armor":
					n.hp = minf(n.max, n.hp + 4 * dt)
		if s.t == "shield":
			s.shT -= dt
			if s.shT <= 0:
				s.sh = minf(40.0, s.sh + 8 * dt)
	# стрельба
	for i in w.segs.size():
		var s: Dictionary = w.segs[i]
		s.beam = null
		if not Data.WEAP.has(s.t) or w.oh:
			continue
		var rate := 1.0
		var hm := 1.0
		for n in [seg_at(i - 1), seg_at(i + 1)]:
			if n and n.t == "gen":
				rate *= 1.6
			if n and n.t == "cooler":
				hm *= 0.5
		if i < tri_cache.size() and tri_cache[i]:
			rate *= 1.5
		s.cd -= dt * rate
		if s.t != "rocket" and not s.air:
			continue
		var rng := 400.0
		match s.t:
			"rocket": rng = 620.0
			"flak": rng = 260.0
			"laser": rng = 300.0
			"mines": rng = 9999.0
		var best = null
		var bd := rng
		for e in enemies:
			if e.k == "chest" or (e.k == "digger" and s.t != "rocket"):
				continue
			var d := Vector2(e.x - s.x, (e.y - hb(e)[2]) - s.y).length()
			if d < bd:
				bd = d
				best = e
		if s.t == "laser":
			if best:
				dmg_enemy(best, 22 * rate * dt, "laser")
				s.beam = best
				w.heat += Data.MODS.laser.heat * hm * dt
			continue
		if s.cd > 0:
			continue
		if s.t == "mines":
			bullets.append(mk_bullet(s.x, s.y, w.vx * 0.2, 40, true, 22, 3, {"bomb": true}))
			s.cd = 1.6
			w.heat += Data.MODS.mines.heat * hm
			continue
		if best == null:
			continue
		var ey: float = best.y - hb(best)[2]
		var a := atan2(ey - s.y, best.x - s.x)
		if s.t == "gun":
			bullets.append(mk_bullet(s.x, s.y, cos(a) * 720, sin(a) * 720, true, 7, 0.8))
			s.cd = 0.38
		elif s.t == "flak":
			for k in 6:
				var b := a + (randf() - 0.5) * 0.6
				var v := 500 + randf() * 200
				bullets.append(mk_bullet(s.x, s.y, cos(b) * v, sin(b) * v, true, 4, 0.45))
			s.cd = 0.9
		else:
			bullets.append(mk_bullet(s.x, s.y, cos(a) * 260, sin(a) * 260, true, 22, 3, {"hom": best, "rk": true}))
			s.cd = 1.5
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
						burst(e.x, e.y - 16, 2, Color("#ff5a3c"), 160, 0.4)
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
				if not w.air and e.cd <= 0 and absf(w.x - e.x) < 420:
					e.cd = maxf(1.6, 3.2 - layer * 0.2)
					var T := 1.2
					var vx: float = (w.x - e.x) / T
					var vy: float = (w.y - (e.y - 14)) / T - 0.5 * 600 * T
					bullets.append(mk_bullet(e.x, e.y - 14, vx, vy, false, 12, 3, {"mortar": true}))
				if Vector2(w.x - e.x, w.y - (e.y - 10)).length() < 30:
					dmg_enemy(e, H.ram * dt, "ram")
			"sensor":
				e.y = surface_at(e.x)
				e.cd -= dt
				var dx := absf(w.x - e.x)
				var under: bool = not w.air and w.y > e.y
				if e.cd <= 0 and under and (dx < 90 or (dx < 200 and boost)):
					e.cd = 4.0
					warns.append({"x": w.x, "y": w.y, "t": 1.3})
					say(e.x, e.y - 40, "ЗАСЕК!", true, Color("#ff5a3c"))
				if Vector2(w.x - e.x, w.y - (e.y - 12)).length() < 26:
					e.hp = 0.0
					e.eaten = true
			"digger":
				var d := Vector2(w.x - e.x, w.y - e.y).length()
				e.cd -= dt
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
					var pool: Array = Data.MODS.keys().filter(func(k): return has_mod(k))
					var t: String = pool.pick_random()
					w.segs.append(mk_seg(t))
					ui.flash("Тайник: " + Data.MODS[t].n + "!")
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
	if layer >= 2 and randf() < dt * (0.08 + layer * 0.03) and enemies.filter(func(e): return e.k == "drone").size() < 2 + layer:
		enemies.append(mk_drone())
	for i in range(enemies.size() - 1, -1, -1):
		var e: Dictionary = enemies[i]
		if e.hp > 0:
			continue
		if e.eaten:
			w.hp = minf(w.max, w.hp + H.heal)
			w.ore += 3
			stats.eaten += 1
			burst(e.x, e.y, 14, Color("#ff5a3c"), 200, 0.5)
			say(e.x, e.y - 30, "+%d HP" % H.heal, false, Color("#7ee07e"))
		if e.k == "base":
			explode(e.x, e.y - 10, 70, 0, true)
			stats.bases += 1
			ui.flash("Элитная база разрушена! +2 жетона" if e.elite else "База уничтожена!")
			shake = 16
			w.ore += 8
			if e.elite:
				add_tokens(2)
			if tut != null:
				tut = 3
		elif e.k == "boss":
			explode(e.x, e.y - 20, 120, 0, true)
			shake = 30
			ui.flash("Бур-комбайн уничтожен! +3 жетона")
			add_tokens(3)
			for k in 3:
				w.segs.append(mk_seg("armor"))
		elif e.k != "chest":
			burst(e.x, e.y, 12, Color("#ffb347"), 200, 0.5)
		enemies.erase(e)
	# предупреждения артиллерии
	for i in range(warns.size() - 1, -1, -1):
		var q: Dictionary = warns[i]
		q.t -= dt
		if q.t <= 0:
			warns.remove_at(i)
			explode(q.x, q.y, 56, 16)
	# снаряды
	for i in range(bullets.size() - 1, -1, -1):
		if i >= bullets.size():
			continue
		var b: Dictionary = bullets[i]
		b.l -= dt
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
			if b.mortar:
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
									dmg_enemy(o, 8)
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
		q.y -= 30 * dt
		if q.l <= 0:
			texts.remove_at(i)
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
	cam.y = clampf(cam.y, -300, maxf(-300, WH - vs.y))
	shake = maxf(0.0, shake - 30 * dt)
	tutorial(dt)
	var left := enemies.filter(func(e): return e.k == "base" or e.k == "boss").size()
	ui.set_targets(left)
	for e in enemies:
		if e.k == "boss":
			ui.update_boss(maxf(0, e.hp / e.max), "— ЯДРО ОТКРЫТО, бей снизу!" if e.open else "— броня: урон ×0.2")
			break
	if left == 0 and running:
		clear_t += dt
		if clear_t > 0.1 and clear_t - dt <= 0.1:
			ui.flash("Слой зачищен! +1 жетон")
			add_tokens(1)
		if clear_t > 2:
			open_molt()

func mk_bullet(x: float, y: float, vx: float, vy: float, friendly: bool, d: float, l: float, extra := {}) -> Dictionary:
	var b := {"x": x, "y": y, "vx": vx, "vy": vy, "f": friendly, "d": d, "l": l,
		"hom": null, "rk": false, "bomb": false, "mortar": false}
	b.merge(extra, true)
	return b

func boss_update(e: Dictionary, dt: float) -> void:
	var w := worm
	e.t -= dt
	if e.st == "move":
		e.x += e.dir * (55 + layer * 3) * dt
		if e.x < 150 or e.x > WW - 150:
			e.dir *= -1
		e.y = surface_at(e.x)
		if e.t <= 0:
			e.st = "drill"
			e.t = 3.8
			e.open = true
			ui.flash("Комбайн бурит — ядро открыто!")
	else:
		carve(e.x, e.y + 20 + (3.8 - e.t) * 28, 5, false)
		if randf() < 0.5:
			burst(e.x, e.y + 10, 2, dirt_color(), 160, 0.4)
		if e.t <= 0:
			e.st = "move"
			e.t = 5.5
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
			hit_head(4)
			e.ramT = 0.5
	if e.ramT > 0:
		e.ramT -= dt

func breach_strike(boosted: bool) -> void:
	var w := worm
	var H: Dictionary = Data.HEADS[head_kind]
	if w.vy > -120:
		return
	for e in enemies.duplicate():
		if e.k == "base" and absf(w.x - e.x) < 60 and absf(w.y - e.y) < 90:
			var dmg := roundi(e.max * (0.55 if boosted else 0.35) * H.breach)
			dmg_enemy(e, dmg, "breach")
			strike_fx(e, dmg, boosted)
		if e.k == "boss" and absf(w.x - e.x) < 90 and absf(w.y - e.y) < 120:
			var dmg := roundi(e.max * ((0.2 if boosted else 0.13) if e.open else 0.03) * H.breach)
			dmg_enemy(e, dmg, "breach")
			strike_fx(e, dmg, boosted)
		if (e.k == "bunker" or e.k == "sensor" or e.k == "tank") and absf(w.x - e.x) < 50 and absf(w.y - e.y) < 80:
			dmg_enemy(e, 999, "breach")

func strike_fx(e: Dictionary, dmg: int, boosted: bool) -> void:
	shake = 20
	worm.vy -= 220
	burst(e.x, e.y - 10, 40, Color("#ff5a3c"), 340, 0.9)
	burst(e.x, e.y, 30, dirt_color(), 300, 0.8)
	say(e.x, e.y - 80, "УДАР СНИЗУ −%d%s" % [dmg, " (рывок!)" if boosted else ""], true)
	if tut == 1:
		tut = 2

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
	var a := atan2(t.y - y, t.x - x) + (randf() - 0.5) * 0.12
	bullets.append(mk_bullet(x, y, cos(a) * sp, sin(a) * sp, false, d, 1.6))


# ---------- обучение ----------
func tutorial(dt: float) -> void:
	if tut == null:
		ui.set_tip("")
		return
	if tut == 0:
		tut_moved += Vector2(worm.vx, worm.vy).length() / 60.0
		ui.set_tip("Веди курсор — голова плывёт за ним. Пройди под землёй вправо, к базе.")
		if tut_moved > 250:
			tut = 1
	elif tut == 1:
		ui.set_tip("Встань под мигающей меткой и рвани вверх (ЛКМ): удар снизу сносит треть базы, с рывком — половину.")
	elif tut == 2:
		ui.set_tip("Добей базу: турели стреляют, пока сегменты на воздухе, а голова таранит. Перегрелся — ныряй остывать.")
	elif tut == 3:
		ui.set_tip("Отлично! Дальше без подсказок. Глотай танки головой — это лечит.")
		if not meta.tut:
			meta.tut = 1
			save_meta()
		tut_hide_t = 3.5
		tut = 4
	else:
		tut_hide_t -= dt
		if tut_hide_t <= 0:
			tut = null


# ---------- отрисовка ----------
func _draw() -> void:
	if worm.is_empty():
		return
	var vs := get_viewport_rect().size
	var W := vs.x
	var H := vs.y
	var w := worm
	# небо
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(W, 0), Vector2(W, H), Vector2(0, H)]),
		PackedColorArray([biome.sky[0], biome.sky[0], biome.sky[1], biome.sky[1]]))
	var off := Vector2(-roundf(cam.x) + (randf() - 0.5) * shake, -roundf(cam.y) + (randf() - 0.5) * shake)
	var base_xf := Transform2D(0, off)
	draw_set_transform_matrix(base_xf)
	# дальние холмы
	var hills := PackedVector2Array([Vector2(cam.x, WH)])
	var hx := cam.x
	while hx <= cam.x + W + 40:
		hills.append(Vector2(hx, surface_at(hx) - 80 - sin((hx + cam.x * 0.4) / 180.0) * 40))
		hx += 40
	hills.append(Vector2(cam.x + W + 40, WH))
	draw_colored_polygon(hills, Color(0, 0, 0, 0.13))
	# тёмная подложка под землёй
	var back := PackedVector2Array([Vector2(0, WH)])
	for x in range(0, GW + 1, 4):
		back.append(Vector2(x * C, surf[mini(GW - 1, x)] * C + C * 3))
	back.append(Vector2(WW, WH))
	draw_colored_polygon(back, Color("#0b0706"))
	# земля
	if dirty or terrain_tex == null:
		var image := Image.create_from_data(GW, GH, false, Image.FORMAT_RGBA8, img_data)
		if terrain_tex == null:
			terrain_tex = ImageTexture.create_from_image(image)
		else:
			terrain_tex.update(image)
		dirty = false
	draw_texture_rect(terrain_tex, Rect2(0, 0, WW, WH), false)
	# предупреждения
	for q in warns:
		draw_arc(Vector2(q.x, q.y), 56 * (1 - q.t / 1.6) + 10, 0, TAU, 32, Color(1, 0.24, 0.16, 0.5 + 0.5 * sin(now * 1000 / 60.0)), 3)
	# враги
	for e in enemies:
		draw_enemy(e, w)
	# хвосты
	for T in tails:
		var bl: bool = T.t < 2 and int(now * 1000 / 120) % 2 == 1
		for q in T.segs:
			draw_seg(q.fx, q.fy, q, false, 0.35 if bl else 0.85)
		text(T.segs[0].fx, T.segs[0].fy - 26, "подбери: %d с" % ceili(T.t), 12, Color.WHITE, false)
	# червь
	for i in range(w.segs.size() - 1, -1, -1):
		var s: Dictionary = w.segs[i]
		var tri: bool = i < tri_cache.size() and tri_cache[i]
		draw_seg(s.x, s.y, s, tri, 1.0 if s.air else 0.8)
		if s.beam and s.beam.hp > 0:
			draw_line(Vector2(s.x, s.y), Vector2(s.beam.x, s.beam.y - hb(s.beam)[2]), Color("#ff4f8b"), 3 + sin(now * 1000 / 30.0))
		if shield_for(i):
			draw_arc(Vector2(s.x, s.y), 18, 0, TAU, 24, Color(0.56, 0.91, 1, 0.5), 2)
	draw_head(w, base_xf)
	draw_set_transform_matrix(base_xf)
	if w.heat > 60:
		draw_circle(Vector2(w.x, w.y), 24, Color(1, 0.54, 0.24, (w.heat - 60) / 80.0))
	for b in bullets:
		var col: Color
		if b.f:
			col = Color("#ff9f43") if b.rk else (Color("#9be36a") if b.bomb else Color("#bffff4"))
		else:
			col = Color("#222222") if b.mortar else Color("#ff5a3c")
		draw_circle(Vector2(b.x, b.y), 4.5 if (b.rk or b.mortar or b.bomb) else 2.5, col)
	for p in parts:
		var c: Color = p.c
		c.a = clampf(p.l * 2, 0, 1)
		draw_rect(Rect2(p.x - 2, p.y - 2, 4, 4), c)
	for q in texts:
		var a := minf(1.0, q.l * 2)
		var c: Color = q.c
		c.a = a
		text(q.x + 1.5, q.y + 1.5, q.s, 16 if q.big else 12, Color(0, 0, 0, a), true)
		text(q.x, q.y, q.s, 16 if q.big else 12, c, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# метки за краем экрана
	var sonar := false
	for s in w.segs:
		if s.t == "sonar":
			sonar = true
	for e in enemies:
		if not (e.k == "base" or e.k == "boss" or (sonar and (e.k == "chest" or e.k == "digger"))):
			continue
		var x: float = e.x - cam.x
		var y: float = e.y - cam.y
		if x > 0 and x < W and y > 0 and y < H:
			continue
		var col := Color("#ffc94a") if e.k == "chest" else (Color("#c7b2ff") if e.k == "digger" else Color("#ff5a3c"))
		draw_circle(Vector2(clampf(x, 14, W - 14), clampf(y, 14, H - 14)), 10 if e.k == "boss" else 7, col)
	if running:
		draw_arc(mouse, 8, 0, TAU, 20, Color(1, 1, 1, 0.53), 2)

func text(x: float, y: float, s: String, size: int, col: Color, title := true) -> void:
	var f := font_title if title else font_body
	draw_string(f, Vector2(x - 200, y), s, HORIZONTAL_ALIGNMENT_CENTER, 400, size, col)

func half_disc(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 17:
		var a := PI + PI * i / 16.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(pts, col)

func draw_enemy(e: Dictionary, w: Dictionary) -> void:
	var fl: bool = e.hit > 0
	var white := Color.WHITE
	match e.k:
		"base":
			var pt := now * 1000 / 300.0
			var wy: float = e.y + 70
			var col := Color(1, 0.35, 0.24, 0.45 + 0.35 * sin(pt))
			draw_dashed_line(Vector2(e.x, e.y + 6), Vector2(e.x, wy - 14), col, 3, 6)
			draw_circle(Vector2(e.x, wy), 12 + 3 * sin(pt), Color(1, 0.35, 0.24, 0.25))
			draw_arc(Vector2(e.x, wy), 12 + 3 * sin(pt), 0, TAU, 24, col, 3)
			if not w.air:
				text(e.x, wy + 30, "вынырни здесь ↑", 12, white, false)
			draw_rect(Rect2(e.x - 32, e.y - 38, 64, 38), white if fl else Color("#3a3f47"))
			draw_rect(Rect2(e.x - 32, e.y - 38, 64, 6), Color("#ffc94a") if e.elite else Color("#ff5a3c"))
			draw_rect(Rect2(e.x - 6, e.y - 56, 12, 20), Color("#22262b"))
			draw_rect(Rect2(e.x - 22, e.y - 26, 8, 8), Color("#ffd84a"))
			draw_rect(Rect2(e.x + 14, e.y - 26, 8, 8), Color("#ffd84a"))
			hp_bar(e.x, e.y - 64, 60, e.hp / e.max)
		"tank":
			draw_rect(Rect2(e.x - 12, e.y - 10, 24, 10), white if fl else Color("#2b2f35"))
			draw_rect(Rect2(e.x - 8, e.y - 16, 16, 6), Color("#ff5a3c"))
			draw_rect(Rect2(e.x - 12, e.y - 3, 24, 3), Color("#111111"))
			if e.hp < e.max:
				hp_bar(e.x, e.y - 22, 24, e.hp / e.max)
		"bunker":
			half_disc(Vector2(e.x, e.y), 18, white if fl else Color("#4a3f37"))
			var rot := -PI / 2 + (0.5 if w.x > e.x else -0.5)
			var c := Vector2(e.x, e.y - 12)
			var dir := Vector2(cos(rot), sin(rot))
			draw_line(c, c + dir * 18, Color("#222222"), 6)
			if e.hp < e.max:
				hp_bar(e.x, e.y - 26, 30, e.hp / e.max)
		"sensor":
			draw_rect(Rect2(e.x - 2, e.y - 30, 4, 30), white if fl else Color("#2b2f35"))
			draw_circle(Vector2(e.x, e.y - 32), 5, Color("#555555") if e.cd > 0 else Color(1, 0.24, 0.16, 0.6 + 0.4 * sin(now * 1000 / 120.0)))
			if not w.air and absf(w.x - e.x) < 260:
				draw_arc(Vector2(e.x, e.y), 90, 0, PI, 24, Color(1, 0.24, 0.16, 0.25), 2)
				dashed_arc(Vector2(e.x, e.y), 200, Color(1, 0.24, 0.16, 0.25))
		"digger":
			draw_circle(Vector2(e.x, e.y), 13, white if fl else Color("#a33b2a"))
			var xf := Transform2D(e.a, Vector2(e.x, e.y))
			draw_colored_polygon(PackedVector2Array([xf * Vector2(10, -7), xf * Vector2(22, 0), xf * Vector2(10, 7)]), Color("#dddddd"))
			if e.hp < e.max:
				hp_bar(e.x, e.y - 20, 24, e.hp / e.max)
		"chest":
			draw_circle(Vector2(e.x, e.y), 26, Color(1, 0.79, 0.29, 0.25 + 0.2 * sin(now * 1000 / 200.0)))
			draw_rect(Rect2(e.x - 10, e.y - 8, 20, 16), Color("#ffc94a"))
			draw_rect(Rect2(e.x - 10, e.y - 8, 20, 16), Color("#5a3a10"), false, 2)
		"boss":
			draw_rect(Rect2(e.x - 62, e.y - 60, 124, 52), white if fl else Color("#3a3f47"))
			draw_rect(Rect2(e.x - 66, e.y - 12, 132, 12), Color("#111111"))
			draw_rect(Rect2(e.x - 62, e.y - 60, 124, 7), Color("#ff5a3c"))
			draw_rect(Rect2(e.x - 10, e.y - 84, 20, 26), Color("#22262b"))
			var dr: float = (3.8 - e.t) * 28 + 20 if e.open else 10.0
			draw_colored_polygon(PackedVector2Array([Vector2(e.x - 14, e.y), Vector2(e.x, e.y + dr), Vector2(e.x + 14, e.y)]), Color("#999999"))
			if e.open:
				draw_circle(Vector2(e.x, e.y - 6), 14, Color(1, 0.24, 0.16, 0.6 + 0.4 * sin(now * 1000 / 80.0)))
				if not w.air:
					text(e.x, e.y + dr + 24, "ЯДРО — бей снизу ↑", 12, white, false)
		_:
			draw_circle(Vector2(e.x, e.y), 9, white if fl else Color("#ff5a3c"))
			draw_line(Vector2(e.x - 16, e.y - 8), Vector2(e.x + 16, e.y - 8), Color("#2b2f35"), 3)

func dashed_arc(c: Vector2, r: float, col: Color) -> void:
	var n := 40
	for i in range(0, n, 2):
		draw_arc(c, r, PI * i / n, PI * (i + 1) / n, 3, col, 2)

func draw_head(w: Dictionary, base_xf: Transform2D) -> void:
	draw_set_transform_matrix(base_xf * Transform2D(w.a, Vector2(w.x, w.y)))
	draw_circle(Vector2.ZERO, 19, Color("#14100d"))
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
	draw_circle(Vector2(4, -7), 3, Color("#ff5a3c"))
	draw_circle(Vector2(4, 7), 3, Color("#ff5a3c"))

func draw_seg(x: float, y: float, s: Dictionary, tri: bool, alpha := 1.0) -> void:
	var m: Dictionary = Data.MODS[s.t]
	var p := Vector2(x, y)
	if tri:
		draw_circle(p, 17, Color(1, 0.79, 0.29, alpha))
	draw_circle(p, 15, Color(0.08, 0.06, 0.05, alpha))
	var c: Color = m.c
	c.a = alpha
	draw_circle(p, 12, c)
	draw_circle(p + Vector2(2, 3), 7, Color(0, 0, 0, 0.53 * alpha))
	text(x, y + 4, m.l, 11, Color(0.07, 0.07, 0.07, alpha), true)
	if s.hp < s.max:
		hp_bar(x, y - 19, 22, s.hp / s.max)

func hp_bar(x: float, y: float, wd: float, k: float) -> void:
	draw_rect(Rect2(x - wd / 2, y, wd, 4), Color(0, 0, 0, 0.67))
	draw_rect(Rect2(x - wd / 2, y, wd * maxf(0, k), 4), Color("#7ee07e") if k > 0.4 else Color("#ff5a3c"))


# ---------- забег, линька, конец ----------
func begin() -> void:
	if not has_head(head_kind):
		head_kind = "drill"
	layer = 1
	route = "ore"
	run_tokens = 0
	tut_moved = 0.0
	stats = {"eaten": 0, "bases": 0}
	worm = new_worm()
	start_layer()
	var vs := get_viewport_rect().size
	cam = Vector2(worm.x - vs.x / 2, worm.y - vs.y / 2)
	ui.hide_overlays()
	running = true

func open_molt() -> void:
	running = false
	var keys: Array = Data.MODS.keys().filter(func(k): return has_mod(k))
	keys.shuffle()
	var opts := keys.slice(0, mini(3, keys.size()))
	worm.hp = minf(worm.max, worm.hp + 30)
	for s in worm.segs:
		s.hp = s.max
	worm.heat = 0.0
	worm.oh = false
	var next_boss := (layer + 1) % 3 == 0
	var rs: Array = []
	if next_boss:
		rs = [["boss", "К боссу", "Слой с бур-комбайном. Бей ядро снизу, когда он бурит."]]
	else:
		var rk: Array = Data.ROUTES.keys()
		rk.shuffle()
		for k in rk.slice(0, 2):
			rs.append([k, Data.ROUTES[k].n, Data.ROUTES[k].d])
	ui.show_molt(opts, rs)

func choose_route(r: String) -> void:
	route = r
	layer += 1
	start_layer()
	ui.hide_overlays()
	running = true

func game_over() -> void:
	if not running:
		return
	running = false
	ui.show_over("Червь уничтожен", "Голова: %s. Слой %d. Баз разрушено: %d. Проглочено врагов: %d. Жетонов за забег: %d (всего %d)." % [
		Data.HEADS[head_kind].n, layer, stats.bases, stats.eaten, run_tokens, int(meta.tokens)])

func synergy_text() -> String:
	var tri := runs()
	var syn: Array = []
	var segs: Array = worm.segs
	for i in segs.size():
		var s: Dictionary = segs[i]
		var n: Array = []
		for q in [seg_at(i - 1), seg_at(i + 1)]:
			if q:
				n.append(q.t)
		var has_weap := n.any(func(t): return Data.WEAP.has(t))
		if s.t == "gen" and has_weap:
			syn.append("генератор разгоняет оружие")
		if s.t == "magnet" and n.has("armor"):
			syn.append("магнит чинит броню")
		if s.t == "armor" and n.size() > 0:
			syn.append("броня прикрывает соседей")
		if s.t == "cooler" and has_weap:
			syn.append("охладитель снижает нагрев оружия")
		if s.t == "shield":
			syn.append("щит накрывает соседей")
		if tri[i]:
			if Data.WEAP.has(s.t):
				syn.append(Data.TRIPLE.weapon)
			elif Data.TRIPLE.has(s.t):
				syn.append(Data.TRIPLE[s.t])
			else:
				syn.append("тройка " + String(Data.MODS[s.t].n).to_lower())
	var uniq: Array = []
	for x in syn:
		if not uniq.has(x):
			uniq.append(x)
	if uniq.is_empty():
		return "Пока нет связок между соседними сегментами."
	return "Работают связки: " + ", ".join(PackedStringArray(uniq)) + "."
