extends Node2D
## «Прожорливый»: вылазка на 90 секунд, червь ест город и растёт на глазах.
## Самостоятельная пробная версия: от большой игры взяты земля, картинки и звук.

const Tune := preload("res://scripts/hungry/tune.gd")
const Events := preload("res://scripts/hungry/events.gd")
const City := preload("res://scripts/hungry/city.gd")
const Art := preload("res://scripts/art.gd")
const C := 5
const GW := 720
const GH := 260
const WW := GW * C
const WH := GH * C
const SAVE := "user://hungry.json"

var grid := PackedByteArray()
var surf := PackedInt32Array()     # исходная поверхность, в клетках
var top := PackedInt32Array()      # первая твёрдая клетка сверху сейчас
var seed_v := 1
var tex: ImageTexture
var dirty := true
var scars: Array = []              # выеденное: {t, at: клетки, m: чем были}
var ground: Node2D
var sky: Node2D
var cam: Camera2D
var snd: Node
var hud
var city
var events
var font: Font = preload("res://assets/fonts/RussoOne-Regular.ttf")

var save := {"food": 0, "ups": {}, "runs": 0, "best": 0.0, "won": 0, "mute": 0}

# ---------- вылазка ----------
var running := false
var paused := false
var clock := 0.0          # время вылазки
var left := 0.0           # сколько осталось
var span := 0.0           # сколько было дано
var mass := 0.0
var food := 0.0
var stage := 0
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var ang := 0.0
var air := false
var dashes := 0
var combo := 0
var leaps := 0            # рывков в этом полёте
var meals := 0            # съедено с прошлого рывка
var best_combo := 0
var was_boost := false
var trail: Array = []
var segs: Array = []      # точки сегментов
var foes: Array = []
var folk: Array = []
var shots: Array = []
var bits: Array = []
var pops: Array = []
var rings: Array = []
var shake := 0.0
var slow := 0.0
var safe := 0.0           # пауза между попаданиями
var gun_cd := 0.0
var spawn_cd := 0.0
var spikes_cd := 0.0
var hits := 0
var won_now := false
var new_best := false
var now := 0.0

var aim_override = null   # для бота и снимков: точка мира
var boost_override = null

func _ready() -> void:
	randomize()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	grid.resize(GW * GH)
	surf.resize(GW)
	top.resize(GW)
	load_save()
	var back := CanvasLayer.new()
	back.layer = -10
	add_child(back)
	sky = Node2D.new()
	sky.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	back.add_child(sky)
	sky.draw.connect(draw_sky)
	ground = Node2D.new()
	ground.show_behind_parent = true
	add_child(ground)
	ground.material = ShaderMaterial.new()
	ground.material.shader = preload("res://scripts/ground.gdshader")
	ground.draw.connect(func(): if tex: ground.draw_texture_rect(tex, Rect2(0, 0, WW, WH), false))
	cam = Camera2D.new()
	add_child(cam)
	snd = preload("res://scripts/sound.gd").new()
	add_child(snd)
	apply_mute()
	get_window().min_size = Vector2i(960, 540)
	city = City.new(self)
	events = Events.new(self)
	hud = preload("res://scripts/hungry/hud.gd").new()
	add_child(hud)
	reset()
	hud.setup(self)
	hud.show_den()

func apply_mute() -> void:
	snd.sfx = 0.0 if save.mute else 0.8
	snd.amb = 0.0 if save.mute else 0.6

func load_save() -> void:
	if FileAccess.file_exists(SAVE):
		var s = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if s is Dictionary:
			save.merge(s, true)

func store() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(save))

func up(k: String) -> int:
	return int(save.ups.get(k, 0))

func price(k: String) -> int:
	return Tune.cost(k, up(k))

func can_buy(k: String) -> bool:
	return up(k) < Tune.UPS[k].max and int(save.food) >= price(k)

func buy(k: String) -> bool:
	if not can_buy(k):
		return false
	save.food = int(save.food) - price(k)
	save.ups[k] = up(k) + 1
	store()
	snd.play("install")
	return true

# ---------- числа червя ----------
func size() -> float:
	return 1.0 + Tune.BIG * (1.0 - exp(-mass / Tune.GROW))

func bite_r() -> float:
	return 24.0 * size() * (1.0 + 0.18 * up("maw"))

func power() -> float:
	return Tune.POWER[stage] * (1.0 + 0.3 * up("teeth"))

func pace() -> float:
	return 330.0 * pow(size(), 0.45) * (1.0 + 0.08 * up("speed"))

func dash_max() -> int:
	return 1 + up("leap")

func want_segs() -> int:
	return mini(26, 6 + int(mass / 45.0))

# ---------- земля ----------
func cell(x: int, y: int) -> int:
	if x < 0 or x >= GW or y >= GH:
		return 5
	return 0 if y < 0 else grid[y * GW + x]

func top_at(px: float) -> float:
	return top[clampi(floori(px / C), 0, GW - 1)] * C

## На чём стоят дома, люди и машины: в глубокую нору они не проваливаются.
func stand_at(px: float) -> float:
	return minf(top_at(px), line_at(px) + Tune.SINK)

func line_at(px: float) -> float:
	return surf[clampi(floori(px / C), 0, GW - 1)] * C

func solid(p: Vector2) -> bool:
	return cell(floori(p.x / C), floori(p.y / C)) != 0

func gen_ground() -> void:
	seed_v = randi() % 1000000
	for x in GW:
		surf[x] = floori(112 + Data.fbm(x / 90.0, 0, seed_v) * 16 - 8)
		top[x] = surf[x]
	var rows: Array = []
	rows.resize(GH)
	var job := WorkerThreadPool.add_group_task(func(y: int): rows[y] = gen_row(y), GH, -1, true)
	WorkerThreadPool.wait_for_group_task_completion(job)
	grid.clear()
	for r in rows:
		grid.append_array(r)
	var tops := PackedFloat32Array()
	for x in GW:
		tops.append(surf[x])
	ground.material.set_shader_parameter("surface", ImageTexture.create_from_image(Image.create_from_data(GW, 1, false, Image.FORMAT_RF, tops.to_byte_array())))
	ground.material.set_shader_parameter("cols", PackedVector3Array(Data.BIOMES[0].m.map(func(c): return Vector3(c.r, c.g, c.b))))
	dirty = true

func gen_row(y: int) -> PackedByteArray:
	var row := PackedByteArray()
	row.resize(GW)
	for x in GW:
		var d := y - surf[x]
		var m := 0
		if y >= GH - 3:
			m = 5
		elif d < 0:
			m = 0
		elif d > 8 and Data.fbm(x / 9.0, y / 9.0, seed_v + 9) > 0.7:
			m = 4
		else:
			m = 1 if d < 5 else 2
		row[x] = m
	return row

## Выедает круг. Возвращает, сколько клеток руды попалось.
func carve(p: Vector2, r: int) -> int:
	var cx := floori(p.x / C)
	var cy := floori(p.y / C)
	var ore := 0
	var at := PackedInt32Array()
	var was := PackedByteArray()
	for y in range(maxi(0, cy - r), mini(GH, cy + r + 1)):
		for x in range(maxi(0, cx - r), mini(GW, cx + r + 1)):
			if (x - cx) * (x - cx) + (y - cy) * (y - cy) > r * r:
				continue
			var i := y * GW + x
			var m := grid[i]
			if m == 0 or m == 5:
				continue
			if m == 4:
				ore += 1
			grid[i] = 0
			at.append(i)
			was.append(2 if m == 4 else m)
			dirty = true
			if y == top[x]:
				var t := y
				while t < GH and grid[t * GW + x] == 0:
					t += 1
				top[x] = t
	if at.size() > 0:
		scars.append({"t": clock + Tune.HEAL, "at": at, "m": was})
	return ore

## Земля затягивает старые ходы: город остаётся на поверхности, а червю всегда есть откуда разогнаться.
func heal() -> void:
	while not scars.is_empty() and scars[0].t <= clock:
		var q: Dictionary = scars.pop_front()
		for k in q.at.size():
			var i: int = q.at[k]
			grid[i] = q.m[k]
			var x := i % GW
			top[x] = mini(top[x], i / GW)
		dirty = true

# ---------- начало и конец ----------
func reset() -> void:
	scars = []
	gen_ground()
	city.build()
	events.reset()
	foes = []; folk = []; shots = []; bits = []; pops = []; rings = []
	clock = 0.0
	span = Tune.TIME + 8.0 * up("belly")
	left = span
	mass = 45.0 * up("start")
	food = 0.0
	stage = stage_of(size())
	pos = Vector2(130, line_at(130) + 150)
	ang = -0.35
	vel = Vector2.from_angle(ang) * pace()
	air = false
	dashes = dash_max()
	combo = 0
	leaps = 0
	meals = 0
	best_combo = 0
	trail = [pos]
	for i in 60:
		trail.append(pos - Vector2.from_angle(ang) * (i + 1) * 12.0)
	segs = []
	hits = 0
	won_now = false
	new_best = false
	slow = 0.0
	spawn_cd = 6.0
	for i in 70:
		var x := randf_range(320, WW - 150)
		add_folk(x, randf() < 0.3)
	for x in [980.0, 1500.0, 2100.0, 2640.0]:
		add_foe("bunker", x + randf_range(-40, 40), 0.0)
	place_body()
	cam.zoom = Vector2.ONE * zoom_want()
	cam.position = cam_goal()
	cam.reset_smoothing()

func add_folk(x: float, car: bool) -> void:
	folk.append({"x": x, "dir": 1.0 if randf() < 0.5 else -1.0, "v": randf_range(28, 60), "c": [Color("#ed8fb4"), Color("#ffd58a"), Color("#a8e6f0"), Color("#f1f0e8")].pick_random(), "t": randf() * 9, "car": car})

func begin() -> void:
	reset()
	running = true
	paused = false
	was_boost = true
	save.runs = int(save.runs) + 1
	hud.show_run()
	snd.play("breach")

func finish(win := false) -> void:
	running = false
	won_now = win
	if win:
		save.won = int(save.won) + 1
	new_best = city.share() > float(save.best) + 0.001
	save.best = maxf(float(save.best), city.share())
	save.food = int(save.food) + roundi(food)
	store()
	snd.play("win" if win else "clear")
	hud.show_den()

func stage_of(s: float) -> int:
	var n := 0
	for i in Tune.STAGES.size():
		if s >= Tune.STAGES[i]:
			n = i
	return n

# ---------- кадр ----------
func _process(dt: float) -> void:
	now += dt
	dt = minf(dt, 1.0 / 30.0)
	if running and not paused:
		var k := 1.0
		if slow > 0:
			slow -= dt
			k = 0.3
		step(dt * k)
	var going: bool = running and not paused
	snd.loop("dig", minf(1.0, vel.length() / 600.0) if going and not air else 0.0, dt)
	snd.loop("wind", (0.35 if not air else 1.0) if going else 0.3, dt)
	view(dt)

func view(dt: float) -> void:
	shake = move_toward(shake, 0.0, dt * 30)
	var z := lerpf(cam.zoom.x, zoom_want(), minf(1.0, dt * 1.6))
	cam.zoom = Vector2(z, z)
	cam.position = cam.position.lerp(cam_goal(), minf(1.0, dt * 6))
	cam.offset = Vector2(randf() - 0.5, randf() - 0.5) * shake / z
	if dirty or tex == null:
		var image := Image.create_from_data(GW, GH, false, Image.FORMAT_R8, grid)
		if tex == null:
			tex = ImageTexture.create_from_image(image)
			ground.material.set_shader_parameter("cells", tex)
			ground.queue_redraw()
		else:
			tex.update(image)
		dirty = false
	sky.queue_redraw()
	queue_redraw()
	hud.tick(dt)

## Куда смотреть: чуть вперёд по ходу, но не за края мира.
func cam_goal() -> Vector2:
	var half := get_viewport_rect().size / cam.zoom.x / 2.0
	var to := pos + vel * 0.22
	to.x = clampf(to.x, half.x, WW - half.x) if half.x * 2 < WW else WW / 2.0
	# под землёй город остаётся в кадре: видно, куда вылетать
	to.y = maxf(minf(to.y, line_at(pos.x) + half.y * 0.3), pos.y - half.y * 0.72)
	to.y = minf(to.y, WH - half.y)
	return to

func zoom_want() -> float:
	return 1.15 / pow(size(), 0.85)

func step(dt: float) -> void:
	clock += dt
	left -= dt
	safe -= dt
	if left <= 0:
		left = 0.0
		finish()
		return
	heal()
	move(dt)
	eat(dt)
	city.step(dt)
	events.step(dt)
	step_foes(dt)
	step_folk(dt)
	step_shots(dt)
	step_guns(dt)
	for list in [bits, pops, rings]:
		for i in range(list.size() - 1, -1, -1):
			list[i].l -= dt * (2.0 if list == rings else 1.0)
			if list[i].l <= 0:
				list.remove_at(i)
	for b in bits:
		b.v.y += 620 * dt
		if b.pull and b.l < b.full - 0.22:
			b.v = (pos - b.p).normalized() * 900
		b.p += b.v * dt
	if city.share() >= Tune.WIN:
		finish(true)

func move(dt: float) -> void:
	var aim: Vector2 = aim_override if aim_override != null else get_global_mouse_position()
	var boost: bool = boost_override if boost_override != null else Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_SPACE)
	var press := boost and not was_boost
	was_boost = boost
	var s := size()
	var run := pace()
	var want := (aim - pos).angle()
	if not air:
		var fast := run * (1.6 if boost else 1.0)
		var turn := (3.4 if boost else 4.4) / pow(s, 0.25)
		ang += clampf(wrapf(want - ang, -PI, PI), -turn * dt, turn * dt)
		vel = vel.lerp(Vector2.from_angle(ang) * fast, minf(1.0, 9 * dt))
		var ore := carve(pos + Vector2.from_angle(ang) * 10 * s, ceili(4.0 * s))
		if ore > 0:
			gain(ore * 0.05)
		if randf() < 0.5:
			burst(pos, 1, Data.BIOMES[0].m[1], 130)
		if pos.y < line_at(pos.x) - 4:
			leave_ground(boost)
	else:
		vel.y += 780 * dt
		var sp := vel.length()
		var dir := vel.angle()
		dir += clampf(wrapf(want - dir, -PI, PI), -1.5 * dt, 1.5 * dt)
		vel = Vector2.from_angle(dir) * sp
		ang = dir
		if press and dashes > 0:
			dashes -= 1
			leaps += 1
			meals = 0
			ang = want
			vel = Vector2.from_angle(want) * maxf(run * 1.75, sp)
			rings.append({"p": pos, "l": 1.0, "r": 70.0 * s})
			burst(pos, 10, Color("#a6ed91"), 260)
			snd.play("dash")
		if pos.y > line_at(pos.x) + 6:
			air = false
			leaps = 0
			meals = 0
			dashes = dash_max()
			end_combo()
			shake = maxf(shake, 5 * s)
			snd.play("dirt", 0.0, 1.0 / sqrt(s))
			burst(pos, 14, Data.BIOMES[0].m[1], 260 * sqrt(s))
	pos += vel * dt
	if pos.x < 30 or pos.x > WW - 30:
		pos.x = clampf(pos.x, 30, WW - 30)
		vel.x = -vel.x
		ang = vel.angle()
	if pos.y > WH - 40:
		pos.y = WH - 40
		ang = -absf(ang)
		vel.y = -absf(vel.y)
	place_body()

func leave_ground(boost: bool) -> void:
	air = true
	var s := size()
	shake = maxf(shake, (9 if boost else 6) * s)
	snd.play("breach" if boost else "dirt", 0.0, 1.1 / sqrt(s))
	burst(pos, 22, Data.BIOMES[0].m[1], 340 * sqrt(s))
	# удар снизу: чем сильнее разгон, тем шире
	var r := (46.0 + 26.0 * up("slam")) * s * (1.35 if boost else 1.0)
	rings.append({"p": pos, "l": 1.0, "r": r})
	city.bite(pos, r, power() * (1.5 if boost else 1.0), 0.6, 0.15)
	events.bite(pos, r, power() * 2)
	for f in foes.duplicate():
		if f.p.distance_to(pos) < r + 20:
			hurt(f, power() * 2)

func place_body() -> void:
	if trail.is_empty() or trail[0].distance_to(pos) > 3:
		trail.push_front(pos)
	var gap := 25.0 * size()
	var n := want_segs() + 1    # последняя точка — хвост
	segs.resize(n)
	var acc := 0.0
	var j := 0
	var p := pos
	for i in n:
		var need := gap * (i + 1.0)
		while j < trail.size():
			var q: Vector2 = trail[j]
			var d := p.distance_to(q)
			if acc + d >= need:
				p = p.lerp(q, (need - acc) / d if d > 0 else 0.0)
				acc = need
				break
			acc += d
			p = q
			j += 1
		segs[i] = p
	if trail.size() > j + 80:
		trail.resize(j + 80)

# ---------- еда ----------
func eat(dt: float) -> void:
	var r := bite_r()
	var res: Vector2i = city.bite(pos + Vector2.from_angle(ang) * 8 * size(), r, power(), 1.0, 0.15)
	if res.x > 0:
		# прочный этаж тормозит, мелочь пролетаем насквозь
		vel *= 0.72 if res.y > 0 else 0.965
		shake = maxf(shake, 3.0 + res.y)
	events.bite(pos, r, power())
	for f in foes.duplicate():
		if f.t < clock and f.p.distance_to(pos) < r + 16:
			f.t = clock + 0.12
			hurt(f, power() * 1.5)
	for i in range(folk.size() - 1, -1, -1):
		var f: Dictionary = folk[i]
		if absf(f.x - pos.x) < r + 8 and absf(stand_at(f.x) - 8 - pos.y) < r + 10:
			folk.remove_at(i)
			swallow(Vector2(f.x, stand_at(f.x) - 8), 2.0 if f.car else 1.0, f.c)
	spikes_cd -= dt
	if up("spikes") > 0 and spikes_cd <= 0:
		spikes_cd = 0.12
		for i in range(1, segs.size() - 1, 2):
			if segs[i].y < line_at(segs[i].x):
				city.bite(segs[i], 15.0 * size(), power() * 0.25 * up("spikes"), 0.7, 0.3)

func add_time(n: float) -> void:
	left = minf(span, left + n)

func gain(n: float) -> void:
	food += n
	mass += n
	var was := stage
	stage = stage_of(size())
	if stage > was:
		slow = 0.5
		shake = 16
		rings.append({"p": pos, "l": 1.0, "r": 300.0})
		rings.append({"p": pos, "l": 1.4, "r": 420.0})
		snd.play("bigboom")
		snd.play("grow")
		hud.flash(Tune.NAMES[stage] + "!")

## Проглотил целое: корм с надбавкой за серию, рывок возвращается.
func swallow(p: Vector2, n: float, col: Color) -> void:
	if air:
		combo += 1
		best_combo = maxi(best_combo, combo)
		meals += 1
		if meals >= meals_need() or n >= 3.0 and col == Color("#ed629f"):
			meals = 0
			dashes = mini(dash_max(), dashes + 1)
	gain(n * combo_k())
	burst(p, 5, col, 220, true)
	snd.play("eat", 0.0, minf(1.7, 0.9 + combo * 0.02) / pow(size(), 0.3))

## Чем дольше летишь, тем труднее вернуть рывок: рано или поздно придётся нырнуть.
func meals_need() -> int:
	return Tune.MEALS[stage] + Tune.TIRED * leaps

func combo_k() -> float:
	return minf(1.5, 1.0 + combo * 0.01)

func end_combo() -> void:
	if combo >= 8:
		say(pos + Vector2(0, -60 * size()), "полёт ×%d" % combo, Color("#a6ed91"), true)
	combo = 0

func ate_block(x: float, y: float, kind: int, part: float) -> void:
	var info: Dictionary = Tune.BLOCKS[kind]
	if part >= 1.0:
		swallow(Vector2(x, y), info.food, info.wall)
	else:
		gain(info.food * part)
		burst(Vector2(x, y), 5, info.wall, 240, true)
		snd.play("boom", pos.distance_to(Vector2(x, y)))

func chip(x: float, y: float, kind: int) -> void:
	burst(Vector2(x, y), 2, Tune.BLOCKS[kind].wall, 200)
	snd.play("hurt", 200.0, 1.4)

func dust(x: float, y: float) -> void:
	burst(Vector2(x, y), 2, Color("#c7c9e6"), 120)

# ---------- люди и машины ----------
func alarm() -> float:
	return minf(10.0, city.share() * 9.0 + clock / 28.0)

## Машины заходят с обеих сторон, но не из воздуха перед носом.
func call_army(tanks: int, drones: int) -> void:
	for i in tanks + drones:
		var side := 1.0 if i % 2 == 0 else -1.0
		var x := clampf(pos.x + side * (700 + 90 * i), 40, WW - 40)
		if absf(x - pos.x) < 400:
			x = clampf(pos.x - side * (700 + 90 * i), 40, WW - 40)
		add_foe("tank" if i < tanks else "drone", x, 0.0 if i < tanks else line_at(x) - randf_range(180, 340))

func add_foe(k: String, x: float, y: float) -> void:
	foes.append({"k": k, "p": Vector2(x, y), "hp": Tune.FOES[k].hp * (1.0 + stage * 0.6), "cd": randf_range(1, 2.5), "t": 0.0, "hit": 0.0, "side": 1.0})

func hurt(f: Dictionary, d: float) -> void:
	f.hp -= d
	f.hit = 0.1
	if f.hp <= 0 and foes.has(f):
		foes.erase(f)
		swallow(f.p, Tune.FOES[f.k].food, Color("#ed629f"))
		say(f.p + Vector2(0, -20), "+%d" % roundi(Tune.FOES[f.k].food * combo_k()), Color("#a6ed91"))
		if events.siren > 0:
			add_time(Tune.SIREN_TIME)
			say(f.p + Vector2(0, -44), "+%.1f с" % Tune.SIREN_TIME, Color("#ffd58a"))
		if f.k != "drone":
			snd.play("boom")

func step_foes(dt: float) -> void:
	spawn_cd -= dt
	if spawn_cd <= 0:
		spawn_cd = 1.6
		var tanks := foes.filter(func(f): return f.k == "tank").size()
		var drones := foes.filter(func(f): return f.k == "drone").size()
		var x := pos.x + (900 if randf() < 0.5 else -900) / minf(1.0, cam.zoom.x)
		if x < 40 or x > WW - 40:
			x = 40.0 if x > WW - 40 and pos.x > 1200 else WW - 40.0
		if tanks < 1 + int(alarm() * 0.8):
			add_foe("tank", x, 0.0)
		if drones < int(alarm() * 0.8):
			add_foe("drone", x, line_at(x) - randf_range(180, 360))
	for f in foes:
		f.hit -= dt
		var d: float = pos.x - f.p.x
		f.side = signf(d) if d != 0 else 1.0
		if f.k == "drone":
			var to := Vector2(pos.x - f.side * 260, minf(line_at(pos.x) - 200, pos.y - 90))
			f.p = f.p.move_toward(to, 120 * dt) + Vector2(0, sin(now * 3 + f.p.x * 0.01) * 14 * dt)
		else:
			if f.k == "tank" and absf(d) > 260:
				f.p.x += f.side * 62 * dt
			f.p.y = move_toward(f.p.y, stand_at(f.p.x), 700 * dt) if f.p.y != 0 else stand_at(f.p.x)
		f.cd -= dt
		if f.cd <= 0:
			var aim = exposed(f.p)
			if aim == null:
				f.cd = 0.4
				continue
			f.cd = Tune.FOES[f.k].rate * randf_range(0.8, 1.2)
			var from: Vector2 = f.p + Vector2(f.side * 16, -16 if f.k != "drone" else 4)
			shots.append({"p": from, "v": (aim - from).normalized().rotated(randf_range(-0.07, 0.07)) * 330, "l": 2.4, "d": Tune.FOES[f.k].bite, "mine": false})
			snd.play("gun", from.distance_to(pos) + 250, 0.7)

## Ближайшая часть червя над землёй, по которой можно стрелять.
func exposed(from: Vector2):
	var best = null
	var bd := 760.0
	for i in range(-1, segs.size(), 2):
		var p: Vector2 = pos if i < 0 else segs[i]
		if p.y > line_at(p.x) - 4:
			continue
		var d := p.distance_to(from)
		if d < bd:
			bd = d
			best = p
	return best

func step_folk(dt: float) -> void:
	for f in folk:
		var scared: bool = absf(f.x - pos.x) < 340 * size() and pos.y < line_at(pos.x) + 160
		if scared:
			f.dir = signf(f.x - pos.x) if f.x != pos.x else 1.0
		f.x += f.dir * f.v * (2.4 if scared else 0.5) * (1.6 if f.car else 1.0) * dt
		f.t += dt * (3.0 if scared else 1.0)
		if f.x < 30 or f.x > WW - 30:
			f.x = clampf(f.x, 30, WW - 30)
			f.dir = -f.dir

func step_shots(dt: float) -> void:
	for i in range(shots.size() - 1, -1, -1):
		var b: Dictionary = shots[i]
		b.p += b.v * dt
		b.l -= dt
		var dead: bool = b.l <= 0 or solid(b.p)
		if not dead and b.mine:
			for f in foes:
				if f.p.distance_to(b.p + Vector2(0, 10)) < 26:
					hurt(f, power() * 0.5)
					dead = true
					break
			if not dead:
				for k in folk.size():
					if absf(folk[k].x - b.p.x) < 10 and absf(stand_at(folk[k].x) - 8 - b.p.y) < 14:
						swallow(b.p, 1.0, folk[k].c)
						folk.remove_at(k)
						dead = true
						break
		elif not dead:
			var r := 15.0 * size()
			for k in range(-1, segs.size()):
				var p: Vector2 = pos if k < 0 else segs[k]
				if absf(p.x - b.p.x) < r and p.distance_to(b.p) < r:
					wound(b.d, b.p)
					dead = true
					break
		if dead:
			shots.remove_at(i)

## Попадание отнимает время, а не здоровье: полоска на экране одна.
func wound(d: float, p: Vector2) -> void:
	burst(p, 5, Color("#ed629f"), 200)
	if safe > 0:
		return
	safe = 0.45
	d *= 1.0 - 0.2 * up("armor")
	if d <= 0:
		return
	left -= d
	hits += 1
	shake = maxf(shake, 6)
	say(p + Vector2(0, -24), "−%.1f с" % d, Color("#ed629f"))
	hud.pulse()
	snd.play("hurt")

func step_guns(dt: float) -> void:
	gun_cd -= dt
	if up("guns") == 0 or gun_cd > 0:
		return
	gun_cd = 0.55
	for i in range(0, mini(segs.size() - 1, up("guns") * 4), 2):
		var from: Vector2 = segs[i]
		if from.y > line_at(from.x):
			continue
		var best = null
		var bd := 420.0 * sqrt(size())
		for f in foes:
			var d: float = f.p.distance_to(from)
			if d < bd:
				bd = d
				best = f.p + Vector2(0, -8)
		if best == null:
			for f in folk:
				if absf(f.x - from.x) < bd:
					bd = absf(f.x - from.x)
					best = Vector2(f.x, stand_at(f.x) - 8)
		if best != null:
			shots.append({"p": from, "v": (best - from).normalized() * 620, "l": 0.9, "d": 0.0, "mine": true})
			snd.play("gun", from.distance_to(pos))

# ---------- эффекты ----------
func burst(p: Vector2, n: int, col: Color, sp: float, pull := false) -> void:
	if bits.size() > 420:
		return
	for i in n:
		var l := randf_range(0.35, 0.75)
		bits.append({"p": p, "v": Vector2.from_angle(randf() * TAU) * randf() * sp + Vector2(0, -60), "l": l, "full": l, "c": col, "pull": pull})

func say(p: Vector2, t: String, col: Color, big := false) -> void:
	if pops.size() > 10:
		pops.pop_front()
	pops.append({"p": p, "s": t, "c": col, "l": 1.0, "big": big})

func _unhandled_key_input(e: InputEvent) -> void:
	if not e.pressed or e.echo:
		return
	if e.keycode == KEY_F11:
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif e.keycode == KEY_ESCAPE and running:
		paused = not paused
		hud.show_pause(paused)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and running and aim_override == null and hud:
		paused = true
		hud.show_pause(true)

# ---------- отрисовка ----------
func draw_sky() -> void:
	var vs := get_viewport_rect().size
	var a: Color = Data.BIOMES[0].sky[0]
	var b: Color = Data.BIOMES[0].sky[1]
	sky.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(vs.x, 0), vs, Vector2(0, vs.y)]), PackedColorArray([a, a, b, b]))
	var t := Art.tex("backdrop")
	if t == null or cam == null:
		return
	var k := 0.7 + 0.3 * cam.zoom.x
	var wd: float = vs.y * k * t.get_width() / t.get_height()
	var y := (line_at(cam.position.x) - cam.position.y) * cam.zoom.y + vs.y / 2 - vs.y * k * 0.86
	var x := cam.position.x * 0.12
	var i := floori(x / wd)
	while i * wd - x < vs.x:
		sky.draw_texture_rect(t, Rect2(i * wd - x, y, -wd if posmod(i, 2) == 1 else wd, vs.y * k), false, Color(0.92, 0.92, 1.0))
		i += 1

func part(name: String, p: Vector2, wd: float, rot := 0.0, foot := false, tint := Color.WHITE, flip := Vector2.ONE, body := 0.0) -> void:
	var t := Art.tex(name)
	if t == null:
		draw_circle(p, wd / 3, Color("#d9e3e0"))
		return
	var sz := Vector2(wd, wd * t.get_height() / t.get_width())
	if body > 0:
		p += Vector2(0, -flip.y * maxf(0.0, sz.y - body) / 2).rotated(rot)
	draw_set_transform_matrix(Transform2D(rot, flip, 0, p))
	draw_texture_rect(t, Rect2(Vector2(-sz.x / 2, -sz.y if foot else -sz.y / 2), sz), false, tint)
	draw_set_transform_matrix(Transform2D.IDENTITY)

## Купленное видно на теле: сегменты берут картинки улучшений по кругу.
func seg_art(i: int) -> String:
	if up("guns") > 0 and i % 2 == 0 and i < up("guns") * 4:
		return "seg_gun"
	var own := ["seg_living"]
	for k in ["teeth", "speed", "belly", "armor", "spikes", "leap"]:
		if up(k) > 0:
			own.append(Tune.UPS[k].art)
	return own[i % own.size()]

func _draw() -> void:
	var vs := get_viewport_rect().size / cam.zoom.x
	var x0 := cam.position.x - vs.x / 2
	var x1 := cam.position.x + vs.x / 2
	city.draw(self, x0, x1)
	for f in folk:
		if f.x > x0 and f.x < x1:
			draw_folk(f)
	for f in foes:
		var tint := Color(2.4, 2.4, 2.4) if f.hit > 0 else Color.WHITE
		part(f.k, f.p + Vector2(0, 2), Tune.FOES[f.k].w, 0, f.k != "drone", tint, Vector2(f.side, 1))
	events.draw(self)
	draw_worm()
	for b in shots:
		draw_circle(b.p, 5, Color("#191b32"))
		draw_circle(b.p, 3.5, Color("#bffff4") if b.mine else Color("#ed629f"))
	for b in bits:
		var c := Color(b.c, clampf(b.l * 3, 0, 1))
		var k: float = 1.0 + (size() - 1) * 0.6
		var spin: float = b.l * 9
		draw_primitive(PackedVector2Array([b.p + Vector2.from_angle(spin) * 5 * k, b.p + Vector2.from_angle(spin + 2.3) * 3.5 * k, b.p + Vector2.from_angle(spin + 4.2) * 4 * k]), PackedColorArray([c, c, c]), PackedVector2Array())
	for q in rings:
		var l := clampf(q.l, 0, 1)
		draw_arc(q.p, q.r * (1.0 - l * l), 0, TAU, 48, Color(0.65, 0.93, 0.57, l), (2 + 6 * l) / cam.zoom.x)
	var z := 1.0 / cam.zoom.x
	for q in pops:
		draw_set_transform(q.p + Vector2(0, -36 * (1.0 - q.l)), 0, Vector2(z, z))
		var sz := 30 if q.big else 18
		var a := minf(1.0, q.l * 2.5)
		draw_string_outline(font, Vector2(-200, 0), q.s, HORIZONTAL_ALIGNMENT_CENTER, 400, sz, 8, Color(0.1, 0.105, 0.2, a))
		draw_string(font, Vector2(-200, 0), q.s, HORIZONTAL_ALIGNMENT_CENTER, 400, sz, Color(q.c, a))
	draw_set_transform(Vector2.ZERO)
	if running and aim_override == null:
		draw_arc(get_global_mouse_position(), 9 * z, 0, TAU, 24, Color(1, 1, 1, 0.7), 2 * z)

func draw_worm() -> void:
	var s := size()
	var n := segs.size()
	if n == 0:
		return
	for i in range(n - 1, -1, -1):
		var p: Vector2 = segs[i]
		var a: float = ((pos if i == 0 else segs[i - 1]) - p).angle()
		var flip := Vector2(1, -1.0 if cos(a) < 0 else 1.0)
		if i == n - 1:
			part("tail", p - Vector2.from_angle(a) * 4 * s, 40 * s, a, false, Color.WHITE, flip)
		else:
			part(seg_art(i), p, 43 * s, a, false, Color.WHITE, flip, 23 * s)
	var bob := 1.0 + 0.06 * sin(now * 26) if running and combo > 0 else 1.0
	part("head_maw", pos + Vector2.from_angle(ang) * 6 * s, 62 * s * bob, ang, false, Color(1.0, 0.7, 0.8) if safe > 0.2 else Color.WHITE, Vector2(1, -1.0 if cos(ang) < 0 else 1.0))
	# заряды рывка видны только в воздухе: под землёй рывок свободный
	if air and running:
		for i in dash_max():
			var p := pos + Vector2((i - (dash_max() - 1) / 2.0) * 16 * s, -46 * s)
			draw_circle(p, 5.5 * s, Color("#191b32"))
			draw_circle(p, 4 * s, Color("#a6ed91") if i < dashes else Color("#4b5178"))
			if i == dashes and meals > 0:
				draw_arc(p, 4.6 * s, -PI / 2, -PI / 2 + TAU * minf(1.0, float(meals) / meals_need()), 20, Color("#ffd58a"), 2 * s)

func draw_folk(f: Dictionary) -> void:
	var p := Vector2(f.x, stand_at(f.x))
	if f.car:
		draw_rect(Rect2(p + Vector2(-14, -11), Vector2(28, 8)), Color("#191b32"))
		draw_rect(Rect2(p + Vector2(-12.5, -10), Vector2(25, 5.5)), f.c)
		draw_rect(Rect2(p + Vector2(-7, -16), Vector2(14, 6)), Color("#191b32"))
		draw_rect(Rect2(p + Vector2(-5.5, -15), Vector2(11, 4)), Color("#a8e6f0"))
		for k in [-8, 8]:
			draw_circle(p + Vector2(k, -3), 3.6, Color("#191b32"))
		return
	var leg: float = sin(f.t * 9) * 3
	draw_line(p + Vector2(0, -6), p + Vector2(leg, 0), Color("#191b32"), 2)
	draw_line(p + Vector2(0, -6), p + Vector2(-leg, 0), Color("#191b32"), 2)
	draw_line(p + Vector2(0, -12), p + Vector2(0, -5), Color("#191b32"), 6)
	draw_line(p + Vector2(0, -11), p + Vector2(0, -6), f.c, 4)
	draw_circle(p + Vector2(0, -15), 3.6, Color("#191b32"))
	draw_circle(p + Vector2(0, -15), 2.5, Color("#f1e4d8"))
