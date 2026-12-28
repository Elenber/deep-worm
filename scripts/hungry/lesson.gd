extends RefCounted
## Уроки в деревнях. Каждый закрывается действием игрока, а не временем.

const STEPS := [
	["dive", "Веди червя мышью. Держи левую кнопку под землёй, разгонись и вылети прямо под домом"],
	["dash", "В полёте нажми ещё раз: рывок к курсору. Поешь в воздухе, и рывок вернётся"],
	["level", "Ешь людей и дома: полоса под здоровьем даст уровень, а с ним способность на выбор"],
	["mob", "Люди взялись за вилы! Стреляют только по тому, что над землёй. Нырни и съешь их снизу"],
	["rest", "Доедай деревни. Дальше город побольше"],
]

var g
var at := 0
var n := 0
var on := false
var called := false
var last := 0.0          # вылеты считаем по одному, а не по этажам

func _init(game) -> void:
	g = game

func reset() -> void:
	on = g.map.has("calm")
	at = 0
	n = 0
	called = false
	last = 0.0

func key() -> String:
	return STEPS[at][0] if on else ""

func text() -> String:
	var more := ""
	match key():
		"dive": more = "  (%d из 3)" % n
		"dash": more = "  (%d из 3)" % n
		"mob": more = "  (%d из 10)" % n
	return STEPS[at][1] + more

func ready_to_go() -> bool:
	return not on or key() == "rest" or g.city.share() >= 0.97 and key() == "dive"

func did(what: String) -> void:
	if not on or what != key():
		return
	if what == "dive":
		if g.clock < last + 1.0:
			return
		last = g.clock
	n += 1
	if n >= {"dive": 3, "dash": 3, "mob": 10}[what]:
		forward()

func forward() -> void:
	g.rec.note("lesson", {"k": key()})
	at += 1
	n = 0
	g.snd.play("unlock")

func step() -> void:
	if not on:
		return
	if key() == "level" and g.level > 1 and g.picks == 0:
		forward()
	if key() == "mob" and g.foes.is_empty():
		# пришли с вилами; если разбежались или съедены, а урок не закрыт — придут ещё
		for i in 6:
			g.add_foe("mob", clampf(g.pos.x + (520 + i * 22) * (1 if g.pos.x < g.right() / 2 else -1), 60, g.right() - 60), 0.0)
		if not called:
			called = true
			g.snd.play("alarm")
