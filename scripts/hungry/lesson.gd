extends RefCounted
## Уроки в деревнях. Каждый закрывается действием игрока, а не временем.

const STEPS := [
	["dive", "Веди червя мышью. Держи левую кнопку под землёй, разгонись и вылети прямо под домом"],
	["dash", "Рывок в воздухе: вылети и щёлкни левой кнопкой, червь прыгнет к курсору"],
	["level", "Ешь людей и дома: полоса под здоровьем даст уровень, а с ним орган на выбор"],
	["gem", "Внизу тоже есть еда: спустись глубже и собери светящиеся самородки"],
	["mob", "Люди взялись за вилы! Стреляют только по тому, что над землёй. Нырни и съешь их снизу"],
	["rest", "Доедай деревни. Дальше город побольше"],
]

const DASH_MAX := 25.0

var g
var at := 0
var n := 0
var on := false
var called := false
var since := 0.0         # когда начался урок: рывок не держит дольше DASH_MAX
var last := 0.0          # вылеты считаем по одному, а не по этажам

func _init(game) -> void:
	g = game

func reset() -> void:
	on = g.map.has("calm")
	at = 0
	n = 0
	called = false
	last = 0.0
	since = 0.0

func key() -> String:
	return STEPS[at][0] if on else ""

func text() -> String:
	var more := ""
	# рывок объясняем по тому, что игрок делает прямо сейчас
	if key() == "dash" and g.air:
		if g.dashes == 0:
			return ""
		return "Отпусти кнопку!" if g.was_boost else "Теперь нажми: рывок к курсору!"
	match key():
		"dive": more = "  (%d из 3)" % n
		"gem": more = "  (%d из 2)" % n
		"mob": more = "  (%d из 10)" % n
	return STEPS[at][1] + more

func ready_to_go() -> bool:
	return not on or key() == "rest"

func did(what: String) -> void:
	if not on or what != key():
		return
	if what == "dive":
		if g.clock < last + 1.0:
			return
		last = g.clock
	n += 1
	if n >= {"dive": 3, "dash": 1, "gem": 2, "mob": 10}[what]:
		forward()

func forward() -> void:
	g.rec.note("lesson", {"k": key()})
	at += 1
	n = 0
	since = g.clock
	g.snd.play("unlock")

## Пока идут уроки, еда не кончается: новые дома встают там, где их не видно.
func restock() -> void:
	var stand := 0
	for c in g.city.cols:
		stand += c.list.size()
	if stand >= 45:
		return
	var far: float = g.get_viewport_rect().size.x / g.cam.zoom.x / 2.0 + 160.0
	for k in 12:
		var x := randf_range(300, g.right() - 200)
		if absf(x - g.pos.x) < far or absf(x - g.cam.position.x) < far:
			continue
		if g.city.cols.any(func(c): return not c.list.is_empty() and c.x > x - 60 and c.x < x + 140):
			continue
		g.city.add_house(x, 0, 3, randi_range(2, 3))
		for i in 3:
			g.add_folk(x + randf_range(-60, 140), false)
		return

## Урок рывка идёт в замедлении: есть время понять, что нажать.
func slow() -> float:
	return 0.4 if on and key() == "dash" and g.air and g.dashes > 0 else 1.0

func step() -> void:
	if not on:
		return
	if key() != "rest":
		restock()
	if key() == "dash" and g.clock - since > DASH_MAX:
		forward()   # не вышло — подсказка ещё встретится
	if key() == "level" and g.level > 1 and g.picks == 0:
		forward()
	if key() == "mob" and g.foes.is_empty():
		# пришли с вилами; если разбежались или съедены, а урок не закрыт — придут ещё
		for i in 6:
			g.add_foe("mob", clampf(g.pos.x + (520 + i * 22) * (1 if g.pos.x < g.right() / 2 else -1), 60, g.right() - 60), 0.0)
		if not called:
			called = true
			g.snd.play("alarm")
