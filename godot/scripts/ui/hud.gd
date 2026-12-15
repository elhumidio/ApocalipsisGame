class_name Hud
extends CanvasLayer
## Interfaz de juego: barras vitales, ojo de detección, reloj y objetivo, estado del satélite,
## minimapa, subtítulos de las máquinas, avisos y las viñetas de peligro.

const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.9, 0.05, 0.05, 1.0);
void fragment() {
	float d = smoothstep(0.38, 0.98, length(UV - vec2(0.5)));
	COLOR = vec4(tint.rgb, d * strength);
}
"""

var builder: CityBuilder
var satellite: Satellite
var player: Player

var _vignette: ColorRect
var _vig_mat: ShaderMaterial
var _fade: ColorRect
var _bars: Array = []
var _chips: Label
var _clock: Label
var _objective: Label
var _eye: EyeMeter
var _heat_bar: StatBar
var _sat: Label
var _sub_panel: PanelContainer
var _sub_who: Label
var _sub_text: Label
var _sub_tween: Tween
var _prompt_panel: PanelContainer
var _prompt: Label
var _stance: Label
var _toasts: VBoxContainer
var _hint: Label
var _map: MiniMap
var _hb := 0.0
var _hint_t := 0.0


# ───────────────────────── piezas dibujadas ─────────────────────────

class StatBar extends Control:
	var title := ""
	var color := Color.WHITE
	var key := ""
	var shown := 0.0

	func _init(t: String, c: Color, k: String) -> void:
		title = t
		color = c
		key = k
		custom_minimum_size = Vector2(220, 21)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		var v := Game.heat if key == "heat" else Game.get_res(key)
		shown = lerpf(shown, v, clampf(8.0 * delta, 0.0, 1.0))
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0, 0, 0, 0.6))
		var w := (size.x - 2.0) * clampf(shown / 100.0, 0.0, 1.0)
		var danger := shown > 70.0 if key == "heat" else shown < 25.0
		var col := color
		if danger:
			col = color.lerp(Color(1.0, 0.15, 0.1), 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012))
		draw_rect(Rect2(1, 1, w, size.y - 2.0), col.darkened(0.3))
		draw_rect(Rect2(1, 1, w, (size.y - 2.0) * 0.45), col)
		draw_rect(r, Color(1, 1, 1, 0.2), false, 1.0)
		draw_string(Ui.font(), Vector2(8, size.y - 6), "%s  %d" % [title, int(shown)], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.95))


class EyeMeter extends Control:
	var aw := 0.0
	var chased := false

	func _init() -> void:
		custom_minimum_size = Vector2(130, 50)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y * 0.42)
		var col := Color(0.85, 0.92, 1.0).lerp(Color(1.0, 0.75, 0.2), clampf(aw * 2.0, 0.0, 1.0))
		col = col.lerp(Color(1.0, 0.15, 0.1), clampf((aw - 0.5) * 2.0, 0.0, 1.0))
		var open := 1.0 if chased else 0.12 + 0.88 * clampf(aw, 0.0, 1.0)
		if chased:
			col = Color(1.0, 0.15, 0.1)
		var top := PackedVector2Array()
		var bottom := PackedVector2Array()
		for i in 25:
			var t := float(i) / 24.0
			var x := lerpf(-44.0, 44.0, t)
			var y := sin(t * PI) * 17.0 * open
			top.append(c + Vector2(x, -y))
			bottom.append(c + Vector2(x, y))
		draw_polyline(top, col, 2.0, true)
		draw_polyline(bottom, col, 2.0, true)
		if open > 0.3:
			draw_circle(c, 8.5 * clampf(open, 0.5, 1.0), col)
			draw_circle(c, 3.5, Color(0, 0, 0))
		var txt := "PERSECUCIÓN" if chased else "DETECCIÓN"
		draw_string(Ui.font(), Vector2(0, size.y - 2), txt, HORIZONTAL_ALIGNMENT_CENTER, size.x, 11, Color(col.r, col.g, col.b, 0.9))


class MiniMap extends Control:
	const HALF := 90.0                       # radio que muestra el minimapa, centrado en el jugador
	var builder: CityBuilder
	var satellite: Satellite

	func _init() -> void:
		custom_minimum_size = Vector2(190, 190)
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _m(p: Vector3) -> Vector2:
		var c := Vector3.ZERO if Game.player == null else Game.player.global_position
		return Vector2((p.x - c.x + HALF) / (2.0 * HALF) * size.x, (p.z - c.z + HALF) / (2.0 * HALF) * size.y)

	func _poly(pts: PackedVector2Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for p in pts:
			out.append(_m(Vector3(p.x, 0.0, p.y)))
		return out

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.04, 0.85))
		if builder != null:
			for w in builder.water_polys:
				draw_colored_polygon(_poly(w), Color(0.08, 0.18, 0.26, 0.95))
			var here := Vector2.ZERO if Game.player == null else Vector2(Game.player.global_position.x, Game.player.global_position.z)
			for b in builder.building_polys:
				if b[0].distance_to(here) < HALF * 1.8:
					draw_colored_polygon(_poly(b), Color(0.32, 0.34, 0.38, 0.95))
			for p in builder.pois:
				if p.where != "scav" and p.where != "hide":
					draw_circle(_m(p.global_position), 3.2, p.tint)
		if satellite != null and satellite.phase == Satellite.Phase.SWEEP:
			var x := _m(Vector3(satellite.beam_x, 0, 0)).x
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0.4, 1.0, 1.0, 0.85), 2.0)
		var pl: Node3D = Game.player
		if pl != null:
			for u in Game.units:
				if not is_instance_valid(u) or u.global_position.distance_to(pl.global_position) > 60.0:
					continue
				if u is Enemy:
					var col := Color(1.0, 0.15, 0.1) if u.state == Enemy.State.CHASE else _kind_color(u.kind)
					draw_circle(_m(u.global_position), 3.0 if u.state != Enemy.State.CHASE else 4.2, col)
				else:
					draw_rect(Rect2(_m(u.global_position) - Vector2(2, 2), Vector2(4, 4)), Color(0.7, 0.7, 0.75))
			var pp := _m(pl.global_position)
			draw_circle(pp, 4.0, Color(1.0, 0.7, 0.25))
			draw_arc(pp, 6.5, 0.0, TAU, 20, Color(1, 1, 1, 0.5), 1.0)
			if Game.first_person:
				var yaw: float = (pl as Player).look_yaw
				draw_line(pp, pp + Vector2(-sin(yaw), -cos(yaw)) * 16.0, Color(1.0, 0.7, 0.25), 2.0)
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.25), false, 1.0)

	func _kind_color(kind: String) -> Color:
		match kind:
			"drone": return Color(0.3, 0.9, 1.0)
			"dog": return Color(1.0, 0.55, 0.15)
			"operario": return Color(1.0, 0.85, 0.3)
		return Color(0.7, 0.55, 1.0)


# ───────────────────────── construcción ─────────────────────────

func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = VIGNETTE_SHADER
	_vig_mat = ShaderMaterial.new()
	_vig_mat.shader = sh
	_vignette.material = _vig_mat
	root.add_child(_vignette)

	_build_left(root)
	_build_top(root)
	_build_bottom(root)

	_map = MiniMap.new()
	_map.builder = builder
	_map.satellite = satellite
	_map.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_map.offset_left = -206.0
	_map.offset_top = -206.0
	_map.offset_right = -16.0
	_map.offset_bottom = -16.0
	root.add_child(_map)

	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade)

	Game.subtitle.connect(_on_subtitle)
	Game.toast.connect(_on_toast)


func _build_left(root: Control) -> void:
	var box := VBoxContainer.new()
	box.position = Vector2(16, 16)
	box.add_theme_constant_override("separation", 4)
	root.add_child(box)
	_bars = [
		StatBar.new("SALUD", Color(0.9, 0.25, 0.25), "health"),
		StatBar.new("COMIDA", Color(0.95, 0.6, 0.2), "food"),
		StatBar.new("AGUA", Color(0.3, 0.65, 1.0), "water"),
		StatBar.new("FE", Color(1.0, 0.85, 0.35), "faith"),
	]
	for b in _bars:
		box.add_child(b)
	_chips = Ui.label("", 15, Color(0.9, 0.9, 0.95), true)
	box.add_child(_chips)
	_stance = Ui.label("", 13, Color(0.7, 0.75, 0.8), true)
	box.add_child(_stance)
	_toasts = VBoxContainer.new()
	_toasts.position = Vector2(16, 190)
	_toasts.add_theme_constant_override("separation", 4)
	root.add_child(_toasts)


func _build_top(root: Control) -> void:
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.offset_top = 12.0
	top.add_theme_constant_override("separation", 2)
	top.alignment = BoxContainer.ALIGNMENT_BEGIN
	root.add_child(top)
	_clock = Ui.label("", 24, Color(1, 1, 1), true)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_clock)
	_objective = Ui.label("", 14, Color(1.0, 0.85, 0.45), false)
	_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_objective)
	_eye = EyeMeter.new()
	_eye.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	top.add_child(_eye)

	var right := VBoxContainer.new()
	right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.offset_top = 16.0
	right.offset_right = -16.0
	right.add_theme_constant_override("separation", 4)
	root.add_child(right)
	_heat_bar = StatBar.new("PELIGROSIDAD", Color(1.0, 0.45, 0.2), "heat")
	right.add_child(_heat_bar)
	_sat = Ui.label("", 13, Color(0.5, 0.95, 1.0), true)
	_sat.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_sat)


func _build_bottom(root: Control) -> void:
	var bottom := VBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -44.0
	bottom.add_theme_constant_override("separation", 10)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)

	_sub_panel = Ui.panel(Color(0.02, 0.03, 0.05, 0.82), Color(0.35, 0.9, 1.0, 0.7), 12)
	_sub_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_sub_panel.custom_minimum_size = Vector2(420, 0)
	_sub_panel.modulate.a = 0.0
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 2)
	_sub_panel.add_child(sv)
	_sub_who = Ui.label("", 12, Color(0.4, 0.9, 1.0), true)
	sv.add_child(_sub_who)
	_sub_text = Ui.label("", 18, Color(1, 1, 1))
	_sub_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub_text.custom_minimum_size = Vector2(620, 0)
	sv.add_child(_sub_text)
	bottom.add_child(_sub_panel)

	_prompt_panel = Ui.panel(Color(0.04, 0.04, 0.06, 0.9), Color(1.0, 0.8, 0.3), 10)
	_prompt_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_prompt = Ui.label("", 18, Color(1.0, 0.9, 0.6))
	_prompt_panel.add_child(_prompt)
	_prompt_panel.visible = false
	bottom.add_child(_prompt_panel)

	_hint = Ui.label("WASD mover · RATÓN mirar · SHIFT correr · ESPACIO saltar · C agacharse · E interactuar · Q orar · G tirar chatarra · F linterna · V voces", 13, Color(0.75, 0.78, 0.85, 0.9), true)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hint.position = Vector2(16, -30)
	root.add_child(_hint)


# ───────────────────────── actualización ─────────────────────────

func _process(delta: float) -> void:
	_clock.text = "DÍA %d · %s" % [Game.day, Game.clock_text()]
	_objective.text = objective_text()
	_chips.text = "CHATARRA %d   MEDICINA %d  (entregadas %d/%d)" % [
		int(Game.get_res("scrap")), int(Game.get_res("meds")), Game.meds_delivered, Game.MEDS_NEEDED]
	if satellite != null:
		_sat.text = satellite.status_text()
		_sat.add_theme_color_override("font_color",
			Color(1.0, 0.4, 0.3) if satellite.phase != Satellite.Phase.IDLE else Color(0.5, 0.95, 1.0, 0.7))
	_hint_t += delta
	_hint.modulate.a = clampf(1.0 - (_hint_t - 25.0) / 4.0, 0.0, 1.0)

	var aw := 0.0
	var chased := false
	var pl: Node3D = Game.player
	if pl != null:
		for u in Game.units:
			if not is_instance_valid(u) or u.global_position.distance_to(pl.global_position) > 45.0:
				continue
			aw = maxf(aw, float(u.awareness))
			if u is Enemy and u.state == Enemy.State.CHASE:
				chased = true
	if satellite != null:
		aw = maxf(aw, satellite.exposure)
	_eye.aw = aw
	_eye.chased = chased
	_eye.queue_redraw()
	var low_hp := clampf(1.0 - Game.get_res("health") / 30.0, 0.0, 1.0)
	_vig_mat.set_shader_parameter("strength", clampf(maxf(aw * 0.55 + (0.35 if chased else 0.0), low_hp * 0.6), 0.0, 0.6))

	_hb -= delta
	if (chased or aw > 0.65) and _hb <= 0.0:
		_hb = 0.8 if chased else 1.2
		Sfx.play("heart", -7.0)

	if player != null:
		var st := "AGACHADO" if player.crouched else ("EXHAUSTO" if player.exhausted else "DE PIE")
		if player.praying:
			st = "ORANDO…"
		if player.hidden:
			st = "ESCONDIDO"
		_stance.text = "%s  ·  AGUANTE %d%%%s" % [st, int(player.stamina), "  ·  LINTERNA" if Game.flashlight else ""]
		var near: Node = player.near
		_prompt_panel.visible = near != null and not Game.ui_open
		if near != null:
			_prompt.text = "[E]  %s" % near.prompt_text()


func objective_text() -> String:
	if Game.meds_delivered < Game.MEDS_NEEDED:
		return "Conseguí %d medicinas para Lucía antes del día %d" % [Game.MEDS_NEEDED - Game.meds_delivered, Game.DEADLINE_DAY]
	return "Lucía está a salvo. Cruzá el Puente de la Concordia sin que te vean."


func _on_subtitle(text: String, speaker: String) -> void:
	var machine := speaker in ["Dron", "Sabueso", "Operario", "Cámara", "Poste acústico", "Constelación Vigía", "Damian.NET"]
	var accent := Color(0.4, 0.9, 1.0) if machine else Color(1.0, 0.85, 0.45)
	if speaker == "Delator":
		accent = Color(0.75, 0.6, 1.0)
	_sub_who.text = speaker.to_upper()
	_sub_who.add_theme_color_override("font_color", accent)
	_sub_text.text = text
	if machine:
		_sub_text.add_theme_font_override("font", Ui.font())
	else:
		_sub_text.remove_theme_font_override("font")
	_sub_panel.add_theme_stylebox_override("panel", Ui.style(Color(0.02, 0.03, 0.05, 0.82), accent, 5, 1, 12))
	if _sub_tween != null:
		_sub_tween.kill()
	_sub_tween = create_tween()
	_sub_tween.tween_property(_sub_panel, "modulate:a", 1.0, 0.15)
	_sub_tween.tween_interval(clampf(1.8 + text.length() * 0.045, 2.5, 8.0))
	_sub_tween.tween_property(_sub_panel, "modulate:a", 0.0, 0.5)


func _on_toast(text: String, tone: String) -> void:
	var col: Color = {"good": Color(0.5, 1.0, 0.6), "bad": Color(1.0, 0.45, 0.4), "gold": Color(1.0, 0.85, 0.4)}.get(tone, Color(0.9, 0.92, 1.0))
	var l := Ui.label(text, 15, col)
	_toasts.add_child(l)
	if _toasts.get_child_count() > 5:
		_toasts.get_child(0).queue_free()
	var tw := create_tween()
	tw.tween_interval(3.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)


func fade_to(alpha: float, seconds: float) -> Tween:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", alpha, seconds)
	return tw


func set_visible_hud(v: bool) -> void:
	for c in get_children():
		c.visible = v
