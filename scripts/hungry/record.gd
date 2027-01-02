extends RefCounted
## Запись плейтеста: один файл на заход в user://playtest, строка — одно событие (JSON).
## Никуда не отправляется. Разбор: py tools/playtest.py

const Tune := preload("res://scripts/hungry/tune.gd")
const DIR := "user://playtest"
const EVERY := 5.0       # секунд игры между снимками

var g
var file: FileAccess = null
var next := 0.0
var asked := 0           # когда открылся выбор, мс
var acc := {}            # накоплено с прошлого снимка

func _init(game) -> void:
	g = game

func on() -> bool:
	return file != null

func clear() -> void:
	acc = {"floors": [0, 0, 0, 0, 0, 0], "hurt": {}, "air": 0.0, "grind": 0.0, "up": 0.0, "dash": 0, "gems": 0, "beasts": 0, "ore": 0.0, "deep": 0.0, "food": g.food, "fps": 999.0}

func start(from: int) -> void:
	file = null
	if g.opt("test") <= 0:
		return
	DirAccess.make_dir_recursive_absolute(DIR)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var path := "%s/%s_%03d.jsonl" % [DIR, stamp, Time.get_ticks_msec() % 1000]
	file = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("Плейтест: не открыть " + path)
		return
	next = 0.0
	clear()
	note("start", {"build": Tune.BUILD, "classic": g.classic, "worm": g.worm, "date": stamp, "run": int(g.save.runs), "from": from, "den": g.save.den, "bot": g.aim_override != null})
	town()

func note(what: String, more := {}) -> void:
	if file == null:
		return
	var row := {"e": what, "t": snappedf(g.clock, 0.1)}
	row.merge(more)
	file.store_line(JSON.stringify(row))
	file.flush()   # запись цела, даже если игру закроют

func town() -> void:
	note("town", {"town": g.town, "n": g.map.n, "left": left()})

## Сколько этажей каждого вида ещё стоит.
func left() -> Array:
	var n := [0, 0, 0, 0, 0, 0]
	for c in g.city.cols:
		for b in c.list:
			n[b.k] += 1
	return n

func step(dt: float) -> void:
	if file == null:
		return
	if g.air:
		acc.air += dt
		acc.up = maxf(acc.up, g.line_at(g.pos.x) - g.pos.y)
	elif g.deep.depth() > 200:
		acc.deep += dt
	next -= dt
	if next <= 0:
		next = EVERY
		snap()

func frame(dt: float) -> void:
	if file != null and dt > 0:
		acc.fps = minf(acc.fps, 1.0 / dt)

func snap() -> void:
	if file == null:
		return
	note("tick", {"town": g.town, "tt": snappedf(g.town_time, 0.1), "share": snappedf(g.city.share(), 0.001), "goal": g.map.get("win", 99.0), "need": roundi(g.need()), "hp": roundi(g.hp), "max": roundi(g.hp_max()),
		"lvl": g.level, "mass": roundi(g.mass), "stage": g.stage, "anger": snappedf(g.wrath.anger, 0.01), "x": roundi(g.pos.x), "food": snappedf(g.food - acc.food, 0.1),
		"floors": acc.floors, "left": left(), "hurt": acc.hurt, "air": snappedf(acc.air, 0.1), "grind": snappedf(acc.grind, 0.1), "up": roundi(acc.up), "dash": acc.dash, "gems": acc.gems, "ore": roundi(acc.ore), "lies": g.ore.list.size(), "fell": roundi(g.ore.fell), "took": roundi(g.ore.took), "got": roundi(g.ore.got), "beasts": acc.beasts, "deep": snappedf(acc.deep, 0.1), "tide": g.tide.phase,
		"foes": g.foes.size(), "hunters": g.wrath.hunters.size(), "event": g.events.cur.get("k", ""), "boss": roundi(g.boss.hp) if g.boss.on else 0, "fps": roundi(acc.fps)})
	clear()

func floor_gone(kind: int) -> void:
	if file != null:
		acc.floors[kind] += 1

func hurt(by: String, d: float) -> void:
	if file != null:
		acc.hurt[by] = snappedf(acc.hurt.get(by, 0.0) + d, 0.1)

func asking() -> void:
	asked = Time.get_ticks_msec()

func picked(k: String) -> void:
	note("pick", {"k": k, "of": g.offer, "lvl": g.level, "sec": snappedf((Time.get_ticks_msec() - asked) / 1000.0, 0.1)})

func end(how: String) -> void:
	if file == null:
		return
	snap()
	note("end", {"how": how, "hard": g.hard, "by": g.hurt_by if how == "death" else "", "town": g.town, "lvl": g.level, "hits": g.hits, "events": g.events.done, "killed": g.killed,
		"goals": g.goals.done, "form": g.form.kind, "path": g.form.path, "perks": g.perks, "evo": g.arms.evo.keys(), "tail": g.maws.tail, "maw": g.maws.ups.keys(), "fused": g.maws.fused, "agony": g.agony.used, "food": roundi(g.food), "got": roundi(g.ore.got), "fell": roundi(g.ore.fell), "took": roundi(g.ore.took), "pay": g.pay()})
	file = null

func folder() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	OS.shell_open(ProjectSettings.globalize_path(DIR))
