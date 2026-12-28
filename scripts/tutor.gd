extends RefCounted
## Обучение: первый слой первого забега разбит на шаги. Один шаг — одно действие,
## следующий открывается, когда игрок сделал текущий. Погибнуть здесь нельзя.
## Плюс короткие подсказки при первой встрече с опасностью в обычной игре.

const Data := preload("res://scripts/data.gd")

const STEPS := [
	{"id": "move", "t": "Ты — Глубинный змей", "d": "Веди мышь: голова плывёт за курсором. Пройди через три кольца.", "icon": "move"},
	{"id": "ore", "t": "Ешь руду", "d": "Зелёная руда наполняет полосу «Руда». Полная полоса — новый сегмент тела.", "icon": "move", "bar": "ore"},
	{"id": "dash", "t": "Рывок", "d": "Держи левую кнопку мыши или Shift и домчись до кольца. Рывок греет червя — следи за полосой «Жар».", "icon": "hold", "bar": "heat"},
	{"id": "jump", "t": "Вынырни", "d": "Разгонись и выскочи на поверхность, а потом нырни обратно. Наверху сегменты стреляют, под землёй ты остываешь.", "icon": "hold"},
	{"id": "eat", "t": "Проглоти танк", "d": "Налети на танк головой: это лечит и даёт руду.", "icon": "move", "bar": "hp"},
	{"id": "strike", "t": "Удар снизу", "d": "Главный приём. Нырни под базу, встань под меткой и рывком вверх пробей её насквозь.", "icon": "hold"},
	{"id": "kill", "t": "Добей базу", "d": "Повтори удар снизу. Турели червя помогают, пока он на поверхности.", "icon": "hold"},
]

const HINTS := {
	"heat": ["Перегрев", "Оружие и рывок молчат. Уйди под землю и отпусти рывок — там червь остывает в шесть раз быстрее."],
	"shaft_sand": ["Песчаный ствол", "Норы заваливает за тобой, назад тем же ходом не уйти. Когда комбайн бурит, меняй направление: свод падает туда, куда ты плывёшь."],
	"shaft_crystal": ["Кристальный ствол", "Зелёные кристаллы взрываются от любого выстрела. Держись от них подальше наверху или замани к ним врагов."],
	"shaft_ash": ["Пепельный ствол", "Здесь остываешь вдвое медленнее. Береги рывок для удара снизу."],
	"shaft_deep": ["Спуск на дно", "Пять слоёв подряд, и на последнем не будет ни баз, ни поверхности. Собирай тело, которое держит удар под землёй."],
	"deep_creep": ["Отросток", "Он ползёт за тобой, потом замирает и бросается по прямой. Встань так, чтобы между вами был светлый валун."],
	"deep_aim": ["Сейчас бросится", "Пунктир показывает, куда. Уйди в сторону или за камень."],
	"deep_stuck": ["Застрял!", "Перекуси светящуюся шею головой. С рывком укус сильнее."],
	"wake_quake": ["Спящий ворочается", "Сейчас будет толчок: часть нор завалит камнем, а свод посыплется рядом с тобой. Уходи из кругов."],
	"wake_big": ["Он слышит, как ты растёшь", "Чем длиннее червь, тем чаще толчки. Лишний сегмент теперь не только сила."],
	"wake_plate": ["Плита под базой", "Снизу базу закрыли сталью. Пройди сквозь плиту сбоку, по стрелкам, и только потом бей снизу."],
	"goal_pipes": ["Трубопровод", "Перегрызи все трубы ветки под землёй: рывком — с одного раза. Не тяни, трубы чинят. Веток три."],
	"goal_convoy": ["Конвой", "Машины с грузом едут к краю карты. Бей их снизу: хватит одного удара. Уйдут четыре — придут ещё две базы."],
	"goal_song": ["Застывшая песня", "Плыви к светлым нотам под землёй, стрелки покажут путь. Копателей, которые их грызут, можно проглотить."],
	"shaft_gas": ["Газ", "Плыви сквозь него спокойно. Рывок поджигает: проскочи и уходи, взрыв бьёт вверх. База или Комбайн над газом получат своё."],
	"tail": ["Хвост оторван", "Коснись его головой, пока не вышло время, и сегменты вернутся."],
	"sensor": ["Тебя засекли", "Сенсор слышит червя под землёй. Сейчас сюда ударит артиллерия — уходи в сторону. Сам сенсор можно проглотить."],
	"digger": ["Копатель", "Этот враг грызёт хвост под землёй. Развернись и проглоти его головой."],
	"pump_work": ["Насос", "Он стоит на месте и качает руду. Перегрызи все три трубы под землёй: рывком — с одного раза, без рывка — за два."],
	"pump_blow": ["Выброс", "Трубы краснеют перед выбросом давления. Отплыви от них в сторону."],
	"pump_open": ["Трубы пусты!", "Днище открыто на 6 секунд. Бей рывком снизу, точно в мигающее ядро."],
	"boss_move": ["Бур-комбайн", "Борта ему не пробить. Держись под землёй сбоку и жди, когда он начнёт бурить."],
	"boss_drill": ["Он бурит", "Под буром опасно. Отойди в сторону и готовь разгон."],
	"boss_stuck": ["Застрял!", "Днище открыто. Бей рывком снизу, точно в мигающее ядро."],
}

const READ_TIME := 3.0

var g
var on := false
var step := 0
var count := 0        # сделано внутри шага
var need := 1
var rings: Array = []
var done_t := -1.0    # пауза «Готово» между шагами
var pending := false  # сделано раньше, чем игрок успел прочитать карточку
var air := false
var time := 0.0       # сколько идёт шаг
var hint_t := 0.0
var molt := false     # ведём игрока через первую линьку

func _init(game) -> void:
	g = game

func start() -> void:
	on = true
	step = -1
	advance()

func stop() -> void:
	on = false
	molt = false
	hint_t = 0.0
	g.ui.hide_card()

func id() -> String:
	return STEPS[step].id if on and step < STEPS.size() else ""

func advance() -> void:
	step += 1
	done_t = -1.0
	count = 0
	need = 1
	time = 0.0
	air = false
	pending = false
	rings = []
	var w: Dictionary = g.worm
	# цели ставим впереди, а у края мира разворачиваем игрока к середине
	var dir := -1.0 if w.x > Data.WW * 0.62 else 1.0
	match id():
		"move":
			need = 3
			for k in 3:
				rings.append(spot(w.x + dir * 230 * (k + 1), [220.0, 120.0, 240.0][k]))
		"ore":
			count = w.segs.size()
			w.ore = minf(w.ore, w.need * 0.35)
			var at := spot(w.x + dir * 300, 190)
			rings.append(at)
			var cx := floori(at.x / Data.C)
			var cy := floori(at.y / Data.C)
			for y in range(-9, 10):
				for x in range(-24, 25):
					if x * x / 576.0 + y * y / 81.0 <= 1.0 and g.get_cell(cx + x, cy + y) != 5:
						g.setc(cx + x, cy + y, 4)
		"dash":
			rings.append(spot(w.x + dir * 620, 180))
		"jump":
			rings.append(spot(w.x + dir * 320, -70))
		"eat":
			count = g.stats.eaten
			tank()
		"strike", "kill":
			if not g.enemies.any(func(e): return e.k == "base"):
				var e: Dictionary = g.mk_enemy("base", clampf(w.x + dir * 420, 300, Data.WW - 300), 0, 150.0, {"cd": 3.0, "spawn": 9.0, "elite": false})
				g.carve_base(e)
				g.enemies.append(e)
	show()

func spot(x: float, deep: float) -> Vector2:
	x = clampf(x, 160, Data.WW - 160)
	return Vector2(x, g.surface_at(x) + deep)

func tank() -> void:
	var dir := -1.0 if g.worm.x > Data.WW * 0.62 else 1.0
	var e: Dictionary = g.mk_tank(clampf(g.worm.x + dir * 360, 200, Data.WW - 200))
	e.hp = 400.0
	e.max = 400.0
	g.enemies.append(e)

func show() -> void:
	var s: Dictionary = STEPS[step]
	var d: String = s.d
	if s.id == "move" and count > 0:
		d = "Колец пройдено: %d из %d." % [count, need]
	elif s.id == "jump" and air:
		d = "Отлично. Теперь направь голову вниз и нырни обратно."
	g.ui.show_card(s.t, d, s.icon, step + 1, STEPS.size(), s.get("bar", ""))

func done() -> void:
	if done_t >= 0:
		return
	if time < READ_TIME:
		pending = true
		return
	done_t = 1.0
	g.snd.play("install")
	g.ui.show_card("Готово!", STEPS[step].t, "ok", step + 1, STEPS.size(), "")

func update(dt: float) -> void:
	if not on:
		if hint_t > 0:
			hint_t -= dt
			if hint_t <= 0:
				g.ui.hide_card()
		return
	if step >= STEPS.size():
		return
	time += dt
	if done_t >= 0:
		done_t -= dt
		if done_t < 0:
			# базу снесло первым же ударом — добивать нечего
			if step + 1 < STEPS.size() and g.stats.bases == 0:
				advance()
			else:
				finish()
		return
	if pending:
		if time >= READ_TIME:
			pending = false
			done()
		return
	var w: Dictionary = g.worm
	var head := Vector2(w.x, w.y)
	match id():
		"move":
			if head.distance_to(rings[0]) < 55:
				rings.pop_front()
				count += 1
				g.snd.play("grow")
				if count >= need:
					done()
				else:
					show()
		"ore":
			if w.segs.size() > count:
				done()
			elif time > 25 or (head.distance_to(rings[0]) < 70 and w.ore < w.need * 0.35):
				# руду съели мимо полосы — не держим игрока на шаге
				w.ore = maxf(w.ore, w.need)
		"dash":
			if g.was_boost and head.distance_to(rings[0]) < 70:
				done()
			elif head.distance_to(rings[0]) < 70 and not w.oh:
				# доплыл без рывка: кольцо переезжает, чтобы попробовать ещё раз
				var dir := -1.0 if w.x > Data.WW / 2.0 else 1.0
				rings[0] = spot(w.x + dir * 620, 180)
		"jump":
			if w.air and not air:
				air = true
				rings = []
				show()
			elif air and not w.air:
				done()
			elif not air and absf(w.x - rings[0].x) > 700:
				rings[0] = spot(w.x + (-320 if w.x > Data.WW / 2.0 else 320), -70)
		"eat":
			if g.stats.eaten > count:
				done()
			elif not g.enemies.any(func(e): return e.k == "tank"):
				tank()
		"strike", "kill":
			if g.stats.bases > 0:
				done()

func struck() -> void:
	if id() == "strike":
		done()

func finish() -> void:
	on = false
	molt = true
	g.meta.tut = 1
	g.save_meta()
	g.ui.hide_card()

func target():
	if done_t >= 0 or pending:
		return null
	if not rings.is_empty():
		return rings[0]
	for e in g.enemies:
		if (id() == "eat" and e.k == "tank") or (id() in ["strike", "kill"] and e.k == "base"):
			return Vector2(e.x, e.y + (70 if e.k == "base" else -8))
	return null

## Рисуется в координатах мира: кольца и стрелка от головы к цели.
func draw() -> void:
	if not on:
		return
	var t = target()
	if t == null:
		return
	var col := Color("#a6ed91")
	var beat := 0.5 + 0.5 * sin(g.now * 5)
	for i in rings.size():
		var c := Color(col, 1.0 if i == 0 else 0.35)
		if id() == "ore":
			g.draw_arc(rings[i], 130 + 6 * beat, 0, TAU, 48, Color("#f1f0e8"), 3)
			continue
		g.draw_circle(rings[i], 38, Color(col, 0.10 + 0.12 * beat if i == 0 else 0.05))
		g.draw_arc(rings[i], 38 + 4 * beat, 0, TAU, 40, Color("#191b32", c.a), 8)
		g.draw_arc(rings[i], 38 + 4 * beat, 0, TAU, 40, c, 4)
	if id() == "eat":
		g.draw_arc(t, 30 + 5 * beat, 0, TAU, 32, col, 3)
	var head := Vector2(g.worm.x, g.worm.y)
	if head.distance_to(t) > 130:
		var dir: Vector2 = (t - head).normalized()
		var p: Vector2 = head + dir * (70 + 8 * beat)
		for grow in [4.0, 0.0]:
			var r: float = 13.0 + grow
			g.draw_colored_polygon(PackedVector2Array([p + dir * r * 1.3, p + dir.rotated(2.4) * r, p + dir.rotated(-2.4) * r]),
				Color("#191b32") if grow > 0 else col)

## Подсказка при первой встрече: один раз за всё время, игру не останавливает.
func hint(key: String) -> void:
	if on or not g.running:
		return
	var seen: Dictionary = g.meta.get("seen", {})
	if seen.has(key):
		return
	seen[key] = 1
	g.meta["seen"] = seen
	g.save_meta()
	hint_t = 6.0
	g.ui.show_card(HINTS[key][0], HINTS[key][1], "warn")
