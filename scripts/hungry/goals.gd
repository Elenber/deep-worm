extends RefCounted
## Цели захода: одна наверху, следующая внизу, и так по кругу. Каждая даёт опыт и здоровье.

const Tune := preload("res://scripts/hungry/tune.gd")

# n — сколько нужно, add — на сколько больше с каждым кругом
const LIST := {
	"floors": {"up": true, "t": "Съешь этажи", "n": 60, "add": 40},
	"fell": {"up": true, "t": "Обрушь дома", "n": 4, "add": 2},
	"folk": {"up": true, "t": "Съешь людей и машины", "n": 25, "add": 12},
	"combo": {"up": true, "t": "Набери серию в одном полёте", "n": 15, "add": 6},
	"gems": {"up": false, "t": "Собери самородки в глубине", "n": 4, "add": 1},
	"beasts": {"up": false, "t": "Съешь жителей лакун", "n": 4, "add": 2},
	"nest": {"up": false, "t": "Разори лакуну", "n": 1, "add": 0},
	"cocoon": {"up": false, "t": "Достань кокон из-под сторожа", "n": 1, "add": 0},
}

var g
var key := ""
var have := 0
var want := 0
var done := 0
var last := ""
var before := 0
var rest := 0.0

func _init(game) -> void:
	g = game

func reset() -> void:
	key = ""
	done = 0
	last = ""
	rest = 6.0

func next() -> void:
	var up := done % 2 == 0
	var pool: Array = LIST.keys().filter(func(k): return LIST[k].up == up and k != last)
	if done == 0:
		pool = ["floors"]
	elif done == 1:
		pool = ["gems"]
	key = pool.pick_random()
	last = key
	have = 0
	want = LIST[key].n + LIST[key].add * (done / 2)
	before = counter()
	g.snd.play("click")

## Верхние цели считаются по счёту города.
func counter() -> int:
	return int(g.tally[key]) if key in ["floors", "fell", "folk"] else 0

func did(what: String) -> void:
	if what == key:
		have += 1

func step(dt: float) -> void:
	if g.map.has("calm"):
		return
	if key == "":
		rest -= dt
		if rest <= 0:
			next()
		return
	if key in ["floors", "fell", "folk"]:
		have = counter() - before
	elif key == "combo":
		have = maxi(have, g.combo)
	if have >= want:
		win()

func win() -> void:
	done += 1
	g.rec.note("goal", {"k": key, "n": want})
	key = ""
	rest = 4.0
	g.learn(g.need() * Tune.GOAL.xp)
	g.mend(Tune.GOAL.heal)
	if done % 4 == 0:
		g.swaps += 1
	g.hud.flash("Цель выполнена! +%d здоровья" % Tune.GOAL.heal, Color("#ffd58a"))
	g.snd.play("unlock")

func label() -> String:
	return "" if key == "" else "%s: %d из %d" % [LIST[key].t, mini(have, want), want]

## Куда показывать стрелкой.
func mark():
	match key:
		"gems": return g.deep.nearest(["ore", "heart", "core", "cocoon"])
		"cocoon": return g.deep.nearest(["cocoon"])
		"beasts", "nest": return g.deep.lair()
	return null
