class_name Ui
extends RefCounted
## Atajos de interfaz: tipografías, etiquetas y estilos de paneles compartidos por todas las pantallas.

static var _mono: SystemFont


static func font() -> SystemFont:
	if _mono == null:
		_mono = SystemFont.new()
		_mono.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "Courier New", "monospace"])
	return _mono


static func label(text: String, size: int = 16, color: Color = Color.WHITE, mono: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 4)
	if mono:
		l.add_theme_font_override("font", font())
	return l


static func style(bg: Color, border: Color, radius: int = 5, border_w: int = 1, margin: int = 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s


static func panel(bg: Color, border: Color, margin: int = 10) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(bg, border, 5, 1, margin))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## Botón de opción con el aspecto del juego (oscuro, borde que se enciende al pasar el cursor).
static func choice_button(accent: Color) -> Button:
	var b := Button.new()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(0, 48)
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_stylebox_override("normal", style(Color(0.07, 0.08, 0.1, 0.95), Color(0.3, 0.33, 0.38), 4, 1, 12))
	b.add_theme_stylebox_override("hover", style(Color(0.1, 0.12, 0.15, 1.0), accent, 4, 2, 12))
	b.add_theme_stylebox_override("focus", style(Color(0.1, 0.12, 0.15, 1.0), accent, 4, 2, 12))
	b.add_theme_stylebox_override("pressed", style(accent.darkened(0.6), accent, 4, 2, 12))
	b.add_theme_stylebox_override("disabled", style(Color(0.05, 0.05, 0.06, 0.8), Color(0.18, 0.18, 0.2), 4, 1, 12))
	b.add_theme_color_override("font_disabled_color", Color(0.4, 0.4, 0.43))
	return b
