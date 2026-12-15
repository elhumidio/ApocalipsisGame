class_name Screens
extends CanvasLayer
## Pantallas a pantalla completa: título con efecto «glitch», diapositivas de introducción y finales.

const ENDING_COLOR := {
	"perdicion": Color(1.0, 0.25, 0.2), "testimonio": Color(1.0, 0.85, 0.4), "muerte": Color(0.7, 0.72, 0.78),
	"tarde": Color(0.7, 0.72, 0.78), "fuga": Color(0.45, 1.0, 0.7),
}

signal _pressed

var _root: Control
var _jitter: Array[Label] = []
var _glitch_t := 0.0
var _waiting := false


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS


func _new_root(bg: Color) -> Control:
	if _root != null:
		_root.queue_free()
	_jitter.clear()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var bgr := ColorRect.new()
	bgr.set_anchors_preset(Control.PRESET_FULL_RECT)
	bgr.color = bg
	_root.add_child(bgr)
	return _root


func _input(event: InputEvent) -> void:
	if _waiting and (event.is_action_pressed("start") or event.is_action_pressed("interact") \
			or (event is InputEventMouseButton and event.pressed)):
		_pressed.emit()
		get_viewport().set_input_as_handled()


func _wait_press() -> void:
	_waiting = true
	await _pressed
	_waiting = false


func _process(delta: float) -> void:
	_glitch_t -= delta
	if _glitch_t <= 0.0 and not _jitter.is_empty():
		_glitch_t = randf_range(0.05, 0.14)
		var big := randf() < 0.12
		var amp := 14.0 if big else 3.0
		_jitter[0].position.x = -randf_range(0.0, amp)
		_jitter[1].position.x = randf_range(0.0, amp)
		_jitter[0].position.y = randf_range(-1.0, 1.0) * amp * 0.3
		_jitter[1].position.y = randf_range(-1.0, 1.0) * amp * 0.3


func _typed(text: String, size: int, color: Color) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = text
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_color_override("default_color", color)
	r.visible_ratio = 0.0
	return r


# ───────────────────────── título ─────────────────────────

func title() -> void:
	var root := _new_root(Color(0.01, 0.015, 0.025))
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	center.add_child(v)
	var stack := Control.new()
	stack.custom_minimum_size = Vector2(900, 130)
	v.add_child(stack)
	for spec in [[Color(0.1, 0.9, 1.0, 0.7)], [Color(1.0, 0.15, 0.15, 0.7)], [Color(1, 1, 1, 1)]]:
		var l := Ui.label("TRIBULATION GAME", 84, spec[0])
		l.add_theme_constant_override("outline_size", 0)
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stack.add_child(l)
		if spec[0].a < 1.0:
			_jitter.append(l)
	var sub := Ui.label("CAPÍTULO 1  ·  BUENOS AIRES  ·  2037", 20, Color(0.7, 0.8, 0.9), true)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var quote := Content.verse_text("ap_13_16_17")
	if quote != "":
		var q := Ui.label(quote, 16, Color(1.0, 0.85, 0.45))
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		q.custom_minimum_size = Vector2(760, 0)
		v.add_child(q)
	var prompt := Ui.label("[ESPACIO] para comenzar", 20, Color(1, 1, 1), true)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(prompt)
	var tw := prompt.create_tween().set_loops()
	tw.tween_property(prompt, "modulate:a", 0.25, 0.8)
	tw.tween_property(prompt, "modulate:a", 1.0, 0.8)
	root.modulate.a = 0.0
	create_tween().tween_property(root, "modulate:a", 1.0, 0.8)
	await _wait_press()
	Sfx.play("select")
	await _fade_out(0.4)


# ───────────────────────── introducción ─────────────────────────

func intro(slides: Array) -> void:
	for s in slides:
		var root := _new_root(Color(0, 0, 0))
		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.add_child(center)
		var t := _typed(str(s), 24, Color(0.88, 0.9, 0.95))
		t.custom_minimum_size = Vector2(880, 0)
		center.add_child(t)
		var hint := Ui.label("[ESPACIO] continuar", 13, Color(0.5, 0.55, 0.6), true)
		hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		hint.position = Vector2(-220, -36)
		root.add_child(hint)
		var tw := create_tween()
		tw.tween_property(t, "visible_ratio", 1.0, clampf(float(str(s).length()) * 0.03, 1.5, 6.0))
		Voice.speak(str(s), "narrador")
		await _wait_press()
		if tw.is_running():
			tw.kill()
			t.visible_ratio = 1.0
			await _wait_press()
		Voice.stop()
		await _fade_out(0.3)


# ───────────────────────── finales ─────────────────────────

## Devuelve "retry" o "quit".
func ending(id: String) -> String:
	var e := Content.ending(id)
	var col: Color = ENDING_COLOR.get(id, Color.WHITE)
	var root := _new_root(Color(0.01, 0.01, 0.015))
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	center.add_child(v)
	var title_l := Ui.label(str(e.get("title", id)).to_upper(), 54, col)
	title_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title_l)
	var body := _typed(str(e.get("body", "")), 19, Color(0.85, 0.87, 0.92))
	body.custom_minimum_size = Vector2(800, 0)
	v.add_child(body)
	var vt := Content.verse_text(str(e.get("verse_id", "")))
	var vl := Ui.label(vt, 17, Color(1.0, 0.85, 0.45))
	vl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vl.custom_minimum_size = Vector2(800, 0)
	vl.modulate.a = 0.0
	vl.visible = vt != ""
	v.add_child(vl)
	var stats := Ui.label("Días: %d  ·  Capturas: %d  ·  Páginas de la Biblia: %d  ·  Medicinas entregadas: %d/%d" % [
		Game.day, Game.captures, Game.pages_found, Game.meds_delivered, Game.MEDS_NEEDED], 14, Color(0.6, 0.65, 0.72), true)
	stats.modulate.a = 0.0
	v.add_child(stats)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.modulate.a = 0.0
	v.add_child(row)
	var result := [""]
	for spec in [["Reintentar", "retry"], ["Salir", "quit"]]:
		var b := Ui.choice_button(col)
		b.text = spec[0]
		b.custom_minimum_size = Vector2(190, 46)
		b.pressed.connect(func() -> void: result[0] = spec[1]; _pressed.emit())
		row.add_child(b)
	root.modulate.a = 0.0
	root.create_tween().tween_property(root, "modulate:a", 1.0, 1.2)
	var tw := root.create_tween()
	tw.tween_property(body, "visible_ratio", 1.0, clampf(float(str(e.get("body", "")).length()) * 0.02, 1.5, 9.0))
	tw.tween_property(vl, "modulate:a", 1.0, 0.8)
	tw.tween_property(stats, "modulate:a", 1.0, 0.5)
	tw.tween_property(row, "modulate:a", 1.0, 0.5)
	tw.finished.connect(func() -> void: (row.get_child(0) as Button).grab_focus())
	_waiting = false
	await _pressed
	return str(result[0])


func _fade_out(seconds: float) -> void:
	if _root == null:
		return
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, seconds)
	await tw.finished


func clear() -> void:
	if _root != null:
		_root.queue_free()
		_root = null
	_jitter.clear()
