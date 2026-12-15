class_name Satellite
extends Node3D
## Constelación Vigía: cada tanto un satélite barre el territorio con una franja de luz que cruza el
## mapa de lado a lado. Si la franja te pasa por encima a cielo abierto, te registra. Hay un aviso
## previo: es tiempo de buscar un techo, un tinglado o el follaje.

enum Phase { IDLE, WARN, SWEEP }

const WARN_TIME := 9.0
const SWEEP_TIME := 11.0
const SPAN := 100.0          # la franja recorre de -100 a +100 en X
const BAND := 6.0            # semiancho de la franja

var phase := Phase.IDLE
var timer := 35.0
var beam_x := -SPAN
var dir := 1.0
var exposure := 0.0
var _beam: MeshInstance3D
var _core: MeshInstance3D


func _ready() -> void:
	_beam = Mk.box(self, Vector3(BAND * 2.0, 30.0, 210.0), Vector3(0, 15.0, 0), Mk.glow(Color(0.35, 0.9, 1.0), 0.13))
	_core = Mk.box(self, Vector3(0.5, 30.0, 210.0), Vector3(0, 15.0, 0), Mk.glow(Color(0.8, 1.0, 1.0), 0.45))
	_beam.visible = false
	_core.visible = false


func _process(delta: float) -> void:
	if not Game.running or Game.ui_open:
		return
	timer -= delta
	match phase:
		Phase.IDLE:
			if timer <= 0.0:
				phase = Phase.WARN
				timer = WARN_TIME
				dir = 1.0 if randf() < 0.5 else -1.0
				beam_x = -SPAN * dir
				Sfx.play("satwarn", -4.0)
				Game.say(Content.bark("satellite_warn"), "Constelación Vigía")
		Phase.WARN:
			if timer <= 0.0:
				phase = Phase.SWEEP
				timer = SWEEP_TIME
				Sfx.play("beam", -3.0)
				Game.say(Content.bark("satellite_sweep"), "Constelación Vigía")
				_beam.visible = true
				_core.visible = true
		Phase.SWEEP:
			var k := 1.0 - timer / SWEEP_TIME
			beam_x = lerpf(-SPAN * dir, SPAN * dir, clampf(k, 0.0, 1.0))
			_beam.position.x = beam_x
			_core.position.x = beam_x
			_check_exposure(delta)
			if timer <= 0.0:
				phase = Phase.IDLE
				timer = randf_range(55.0, 85.0)
				_beam.visible = false
				_core.visible = false
				exposure = 0.0


func _check_exposure(delta: float) -> void:
	var p: Node3D = Game.player
	if p == null:
		return
	var inside := absf(p.global_position.x - beam_x) < BAND and not Game.player_hidden \
		and not Game.is_covered(p.global_position)
	if inside:
		var mult: float = [1.0, 0.55, 1.8][Game.player_stance]
		exposure = minf(1.0, exposure + 2.2 * mult * delta)
		if exposure >= 1.0:
			exposure = 0.0
			Game.raise_alert(p.global_position, "Satélite", 10.0)
			Game.say("Sujeto sin Sello localizado desde órbita.", "Constelación Vigía")
			Sfx.play("alert", -6.0)
	else:
		exposure = maxf(0.0, exposure - delta * 0.6)


func status_text() -> String:
	match phase:
		Phase.WARN:
			return "BARRIDO EN %d s — BUSCÁ TECHO" % int(ceil(timer))
		Phase.SWEEP:
			return "BARRIDO ACTIVO"
	return "Constelación Vigía: en espera"
