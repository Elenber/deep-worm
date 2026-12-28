extends Node
## Звуки из assets/sound. Нет файла — просто тишина. Варианты одного звука: имя_1.wav, имя_2.wav…
## Громкость берётся из настроек игрока (meta.opts), по умолчанию звук слышен.

const DIR := "res://assets/sound/"
const VOICES := 16

# [громкость в дБ, пауза между повторами в секундах, разброс высоты]
const MIX := {
	"click": [-8, 0.04, 0.03], "install": [-4, 0.05, 0.02], "weld": [-3, 0.1, 0.02], "unlock": [-4, 0.1, 0.0],
	"gun": [-17, 0.07, 0.08], "flak": [-14, 0.1, 0.06], "rocket": [-16, 0.15, 0.08], "laser": [-14, 0.5, 0.05],
	"boom": [-10, 0.09, 0.1], "bigboom": [-3, 0.3, 0.03], "breach": [-2, 0.15, 0.06], "dirt": [-7, 0.15, 0.1],
	"eat": [-6, 0.07, 0.1], "grow": [-9, 0.1, 0.0], "hurt": [-9, 0.12, 0.08], "lost": [-3, 0.2, 0.05],
	"steam": [-7, 1.0, 0.0], "dash": [-10, 0.3, 0.06], "alarm": [-5, 0.6, 0.0], "stuck": [-2, 0.5, 0.0],
	"clear": [-7, 1.0, 0.0], "win": [-5, 1.0, 0.0], "lose": [-7, 1.0, 0.0],
}
const LOOPS := {"dig": -20.0, "wind": -10.0, "drill": -17.0}

var takes := {}      # имя -> варианты записи
var last := {}       # имя -> когда звучал в последний раз
var loops := {}      # имя -> {"p": плеер, "k": текущая сила 0..1}
var pool: Array = []
var next := 0
var played := {}     # сколько раз звучало, для автотестов
var sfx := 0.8
var amb := 0.6

func _ready() -> void:
	for name in MIX:
		takes[name] = []
		for file in [name, name + "_1", name + "_2", name + "_3", name + "_4"]:
			if ResourceLoader.exists(DIR + file + ".wav"):
				takes[name].append(load(DIR + file + ".wav"))
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		pool.append(p)
	for name in LOOPS:
		if not ResourceLoader.exists(DIR + name + ".wav"):
			continue
		var s: AudioStreamWAV = load(DIR + name + ".wav").duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = roundi(s.get_length() * s.mix_rate)
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.volume_db = -80
		add_child(p)
		loops[name] = {"p": p, "k": 0.0}

## far — расстояние до центра экрана в пикселях: дальний бой тише, за двумя экранами не слышен.
func play(name: String, far := 0.0, pitch := 1.0) -> void:
	var near := clampf(1.3 - far / 1100.0, 0.0, 1.0)
	if sfx <= 0.0 or near <= 0.0 or takes[name].is_empty():
		return
	var mix: Array = MIX[name]
	var t := Time.get_ticks_msec() / 1000.0
	if t - last.get(name, -9.0) < mix[1]:
		return
	last[name] = t
	played[name] = played.get(name, 0) + 1
	var p: AudioStreamPlayer = pool[next]
	next = (next + 1) % VOICES
	p.stream = takes[name].pick_random()
	p.volume_db = mix[0] + linear_to_db(sfx * near)
	p.pitch_scale = pitch * (1.0 + randf_range(-mix[2], mix[2]))
	p.play()

## Плавно подводит фоновую петлю к силе k; на нуле плеер останавливается.
func loop(name: String, k: float, dt: float) -> void:
	if not loops.has(name):
		return
	var l: Dictionary = loops[name]
	l.k = move_toward(l.k, k, dt * 3.0)
	var p: AudioStreamPlayer = l.p
	var v: float = l.k * (sfx if name == "drill" else amb)
	if v <= 0.001:
		if p.playing:
			p.stop()
		return
	p.volume_db = LOOPS[name] + linear_to_db(v)
	if not p.playing:
		p.play()
