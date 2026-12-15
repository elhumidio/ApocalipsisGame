class_name Dialogue
extends CanvasLayer
## Conversación cara a cara: el jugador mira al personaje, la cámara se acerca a su cara y las líneas se dicen con
## su voz mientras su boca las acompaña. [E] / clic / ESPACIO: terminar de escribir la línea y pasar a la siguiente.
## Uso:  await dialogue.talk(person, "rosa", "Hermana Rosa", color, ["línea 1", "línea 2"])

signal _advance

const ZOOM_FOV := 42.0

var _root: Control
var _panel: PanelContainer
var _name: Label
var _text: RichTextLabel
var _hint: Label
var _tween: Tween
var _typing := false
var _open_clock := 0.0


func _ready() -> void:
	layer = 18
	visible = false
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -430
	_panel.offset_right = 430
	_panel.offset_top = -190
	_panel.offset_bottom = -34
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)
	_name = Ui.label("", 15, Color.WHITE, true)
	v.add_child(_name)
	_text = RichTextLabel.new()
	_text.fit_content = true
	_text.scroll_active = false
	_text.custom_minimum_size = Vector2(800, 0)
	_text.add_theme_font_size_override("normal_font_size", 22)
	_text.add_theme_color_override("default_color", Color(0.95, 0.96, 1.0))
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_text)
	_hint = Ui.label("", 13, Color(0.6, 0.64, 0.7), true)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(_hint)


## `person` es quien habla (su cara se enfoca); `who` es el perfil de voz.
func talk(person: Person, who: String, display_name: String, color: Color, lines: Array) -> void:
	Game.ui_open = true
	_panel.add_theme_stylebox_override("panel", Ui.style(Color(0.03, 0.035, 0.05, 0.94), color, 4, 2, 18))
	_name.text = display_name.to_upper()
	_name.add_theme_color_override("font_color", color)
	visible = true
	_open_clock = 0.35
	if person != null:
		person.talk_key = who
		person.face_player = true
	var rig := _rig()
	var pl := Game.player as Player
	if Game.first_person and person != null and pl != null:
		_approach(pl, person)
		_aim(pl, person)
		_zoom(rig, ZOOM_FOV)
	for i in lines.size():
		_say_line(str(lines[i]), who)
		_hint.text = "[E] siguiente" if i < lines.size() - 1 else "[E] despedirse"
		await _advance
	Voice.stop()
	if person != null:
		person.face_player = false
		person.talk_key = ""
	_zoom(rig, 0.0)
	visible = false
	Game.ui_open = false


func _say_line(line: String, who: String) -> void:
	_text.text = line
	_text.visible_ratio = 0.0
	var est := Voice.speak(line, who)
	# la escritura acompaña a la voz: termina cuando ella termina (con un mínimo para leer cómodo)
	var dur := clampf(maxf(est * 0.85, float(line.length()) * 0.02), 0.8, 12.0)
	if _tween != null:
		_tween.kill()
	_typing = true
	_tween = create_tween()
	_tween.tween_property(_text, "visible_ratio", 1.0, dur)
	_tween.finished.connect(func() -> void: _typing = false)


func _process(delta: float) -> void:
	_open_clock = maxf(0.0, _open_clock - delta)


func _input(event: InputEvent) -> void:
	if not visible or _open_clock > 0.0:
		return
	var go := event.is_action_pressed("interact") or event.is_action_pressed("start")
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		go = true
	if not go:
		return
	get_viewport().set_input_as_handled()
	if _typing:
		_tween.kill()
		_text.visible_ratio = 1.0
		_typing = false
	else:
		Voice.stop()
		_advance.emit()


func _rig() -> CameraRig:
	var m := get_parent()
	return m.get("cam_rig") as CameraRig if m != null else null


func _zoom(rig: CameraRig, fov: float) -> void:
	if rig != null:
		rig.fov_zoom = fov


## Se acerca hasta quedar a ~1,7 m, si el camino está libre.
func _approach(pl: Player, person: Person) -> void:
	var flat := Vector3(pl.global_position.x - person.global_position.x, 0.0, pl.global_position.z - person.global_position.z)
	var dist := flat.length()
	if dist < 1.9:
		return
	var step := -flat.normalized() * (dist - 1.7)
	if pl.test_move(pl.global_transform, step):
		return
	create_tween().tween_property(pl, "global_position", pl.global_position + step, 0.6).set_trans(Tween.TRANS_SINE)


## Gira la vista del jugador hacia la cara de la persona.
func _aim(pl: Player, person: Person) -> void:
	var head := person.global_position + Vector3(0, 1.62 * person.scale.y, 0)
	var eye := pl.global_position + Vector3(0, pl.eye_height(), 0)
	var d := head - eye
	var yaw := atan2(-d.x, -d.z)
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	var y0 := pl.look_yaw
	var p0 := pl.look_pitch
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		pl.look_yaw = lerp_angle(y0, yaw, t)
		pl.look_pitch = lerpf(p0, pitch, t), 0.0, 1.0, 0.5).set_trans(Tween.TRANS_SINE)
