class_name EventPanel
extends CanvasLayer
## Panel de eventos y decisiones. Muestra la escena con máquina de escribir, las opciones (con su
## costo/riesgo, no su recompensa), y después el resultado con un «recibo» de lo ganado y perdido.
## Uso:  var choice: Dictionary = await panel.ask(evento, "Farmacia")

signal _done(choice: Dictionary)

var accent := Color(0.35, 0.9, 1.0)

var _panel: PanelContainer
var _kicker: Label
var _title: Label
var _body: RichTextLabel
var _choices: VBoxContainer
var _receipt: HFlowContainer
var _verse: Label
var _next: Button
var _tween: Tween
var _buttons: Array[Button] = []
var _event_choices: Array = []
var _chosen: Dictionary = {}
var _deltas: Dictionary = {}
var _phase := 0           # 0 cerrado · 1 escribiendo escena · 2 eligiendo · 3 escribiendo resultado · 4 resultado listo


func _ready() -> void:
	layer = 20
	visible = false
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.72)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(820, 0)
	center.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_panel.add_child(v)
	_kicker = Ui.label("", 13, accent, true)
	v.add_child(_kicker)
	_title = Ui.label("", 28, Color(1, 1, 1))
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_title)
	_body = RichTextLabel.new()
	_body.bbcode_enabled = true
	_body.fit_content = true
	_body.scroll_active = false
	_body.custom_minimum_size = Vector2(760, 0)
	_body.add_theme_font_size_override("normal_font_size", 19)
	_body.add_theme_font_size_override("italics_font_size", 19)
	_body.add_theme_color_override("default_color", Color(0.9, 0.92, 0.96))
	v.add_child(_body)
	_receipt = HFlowContainer.new()
	_receipt.add_theme_constant_override("h_separation", 8)
	v.add_child(_receipt)
	_verse = Ui.label("", 17, Color(1.0, 0.85, 0.45))
	_verse.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_verse.custom_minimum_size = Vector2(760, 0)
	_verse.visible = false
	v.add_child(_verse)
	_choices = VBoxContainer.new()
	_choices.add_theme_constant_override("separation", 8)
	v.add_child(_choices)
	_next = Ui.choice_button(accent)
	_next.text = "Continuar  →"
	_next.visible = false
	_next.pressed.connect(func() -> void: _done.emit(_chosen))
	v.add_child(_next)


func ask(ev: Dictionary, kicker: String = "", color: Color = Color(0.35, 0.9, 1.0)) -> Dictionary:
	accent = color
	Game.ui_open = true
	_panel.add_theme_stylebox_override("panel", Ui.style(Color(0.035, 0.04, 0.055, 0.97), accent, 4, 2, 26))
	_kicker.text = kicker.to_upper()
	_kicker.add_theme_color_override("font_color", accent)
	_title.text = str(ev.get("title", ""))
	_title.visible = _title.text != ""
	_event_choices = ev.get("choices", [])
	_clear()
	_body.text = str(ev.get("text", ""))
	visible = true
	_phase = 1
	_type()
	Sfx.play("select", -8.0)
	Voice.speak(str(ev.get("text", "")), "narrador")
	var choice: Dictionary = await _done
	Voice.stop()
	visible = false
	_phase = 0
	Game.ui_open = false
	return choice


func _clear() -> void:
	for b in _buttons:
		b.queue_free()
	_buttons.clear()
	for c in _receipt.get_children():
		c.queue_free()
	_verse.visible = false
	_next.visible = false
	_next.add_theme_stylebox_override("normal", Ui.style(Color(0.07, 0.08, 0.1, 0.95), accent, 4, 1, 12))
	_next.add_theme_stylebox_override("hover", Ui.style(Color(0.1, 0.12, 0.15, 1.0), accent, 4, 2, 12))
	_next.add_theme_stylebox_override("focus", Ui.style(Color(0.1, 0.12, 0.15, 1.0), accent, 4, 2, 12))


func _type() -> void:
	_body.visible_ratio = 0.0
	var dur := clampf(float(_body.get_total_character_count()) * 0.016, 0.5, 4.0)
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_body, "visible_ratio", 1.0, dur)
	_tween.finished.connect(_on_typed)


func _on_typed() -> void:
	if _phase == 1:
		_show_choices()
	elif _phase == 3:
		_show_result()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var skip := event.is_action_pressed("start") or event.is_action_pressed("interact")
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		skip = true
	if skip and (_phase == 1 or _phase == 3) and _tween != null and _tween.is_running():
		_tween.kill()
		_body.visible_ratio = 1.0
		_on_typed()
		get_viewport().set_input_as_handled()
		return
	if _phase == 2 and event is InputEventKey and event.pressed and not event.echo:
		var n := int(event.keycode) - int(KEY_1)
		if n >= 0 and n < _buttons.size() and not _buttons[n].disabled:
			_buttons[n].pressed.emit()
			get_viewport().set_input_as_handled()


func _show_choices() -> void:
	_phase = 2
	var i := 0
	var first: Button = null
	for c in _event_choices:
		var req: Dictionary = c.get("requires", {})
		var ok := Game.meets(req)
		var b := Ui.choice_button(accent)
		var line := "%d.  %s" % [i + 1, c.get("text", "")]
		var cost := _cost_text(c)
		if not ok:
			line += "\n      [Requiere: %s]" % Game.requirement_text(req)
		elif cost != "":
			line += "\n      %s" % cost
		b.text = line
		b.disabled = not ok
		b.modulate.a = 0.0
		b.pressed.connect(_choose.bind(c))
		b.mouse_entered.connect(func() -> void: Sfx.play("blip", -12.0))
		_choices.add_child(b)
		_buttons.append(b)
		create_tween().tween_property(b, "modulate:a", 1.0, 0.25).set_delay(0.08 * i)
		if ok and first == null:
			first = b
		i += 1
	if first != null:
		first.grab_focus()


## Lo que la opción te cuesta o arriesga (nunca lo que te da: eso se descubre).
func _cost_text(c: Dictionary) -> String:
	var parts: PackedStringArray = []
	var fx: Dictionary = c.get("effects", {})
	for k in fx:
		var v := float(fx[k])
		if k == "noise" and v > 0.0:
			parts.append("hace ruido")
		elif k == "heat" and v > 0.0:
			parts.append("sube tu peligrosidad")
		elif k != "heat" and k != "noise" and v < 0.0 and Game.RES_LABEL.has(k):
			parts.append("−%d %s" % [int(absf(v)), Game.RES_LABEL[k].to_lower()])
	return "Costo: " + " · ".join(parts) if not parts.is_empty() else ""


func _choose(c: Dictionary) -> void:
	if _phase != 2:
		return
	_phase = 3
	_chosen = c
	Sfx.play("select")
	_deltas = Game.apply_choice(c)
	for b in _buttons:
		b.queue_free()
	_buttons.clear()
	_body.text = str(c.get("outcome", ""))
	_type()
	Voice.speak(str(c.get("outcome", "")), "narrador")


func _show_result() -> void:
	_phase = 4
	for k in _deltas:
		var d := float(_deltas[k])
		var good := d < 0.0 if k == "heat" else d > 0.0
		var chip := Ui.panel(Color(0.05, 0.16, 0.08, 0.9) if good else Color(0.2, 0.06, 0.06, 0.9),
			Color(0.35, 0.8, 0.45) if good else Color(0.9, 0.35, 0.3), 6)
		chip.add_child(Ui.label("%s %+d" % [Game.RES_LABEL.get(k, k), int(d)], 15, Color(0.7, 1.0, 0.75) if good else Color(1.0, 0.7, 0.65)))
		chip.modulate.a = 0.0
		_receipt.add_child(chip)
		create_tween().tween_property(chip, "modulate:a", 1.0, 0.25).set_delay(0.07 * _receipt.get_child_count())
	var vt := Content.verse_text(str(_chosen.get("verse", "")))
	if vt != "":
		_verse.text = vt
		_verse.visible = true
		Sfx.play("bell", -10.0)
		var vid := str(_chosen.get("verse", ""))
		if not Game.verses_seen.has(vid):
			Game.verses_seen.append(vid)
	_next.visible = true
	_next.grab_focus()
