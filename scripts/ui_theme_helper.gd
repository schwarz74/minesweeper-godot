class_name UiThemeHelper
extends RefCounted

## Shared dark-slate UI styling helpers for buttons, modal windows, cards, and inputs.


static func make_flat_style(
	bg: Color,
	border: Color,
	corner_radius: int = 5,
	border_width: int = 1,
	pad_x: int = 14,
	pad_y: int = 7
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(corner_radius)
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	return style


static func style_button(
	btn: Button,
	variant: String = "secondary",
	font_size: int = 14
) -> void:
	var normal_bg := Color("#2B323C")
	var normal_border := Color("#3F4856")
	var hover_bg := Color("#36404D")
	var hover_border := Color("#566375")
	var pressed_bg := Color("#1976D2")
	var pressed_border := Color("#64B5F6")
	var text_color := Color("#DCE2EC")

	match variant:
		"primary":
			normal_bg = Color("#1976D2")
			normal_border = Color("#42A5F5")
			hover_bg = Color("#1E88E5")
			hover_border = Color("#90CAF9")
			pressed_bg = Color("#1565C0")
			pressed_border = Color("#64B5F6")
			text_color = Color("#FFFFFF")
		"success":
			normal_bg = Color("#2E7D32")
			normal_border = Color("#66BB6A")
			hover_bg = Color("#388E3C")
			hover_border = Color("#81C784")
			pressed_bg = Color("#1B5E20")
			pressed_border = Color("#66BB6A")
			text_color = Color("#FFFFFF")
		"danger":
			normal_bg = Color("#9E2A2B")
			normal_border = Color("#EF5350")
			hover_bg = Color("#B73335")
			hover_border = Color("#FF8A80")
			pressed_bg = Color("#7F1D1D")
			pressed_border = Color("#EF5350")
			text_color = Color("#FFFFFF")
		"accent":
			normal_bg = Color("#24384E")
			normal_border = Color("#3D6A99")
			hover_bg = Color("#2D4764")
			hover_border = Color("#64B5F6")
			pressed_bg = Color("#1976D2")
			pressed_border = Color("#64B5F6")
			text_color = Color("#E8F1FC")

	var disabled_style := make_flat_style(Color("#20252D"), Color("#2E3540"))

	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_stylebox_override("normal", make_flat_style(normal_bg, normal_border))
	btn.add_theme_stylebox_override("hover", make_flat_style(hover_bg, hover_border))
	btn.add_theme_stylebox_override("pressed", make_flat_style(pressed_bg, pressed_border))
	btn.add_theme_stylebox_override("hover_pressed", make_flat_style(pressed_bg, pressed_border))
	btn.add_theme_stylebox_override("disabled", disabled_style)
	btn.add_theme_color_override("font_color", text_color)
	btn.add_theme_color_override("font_hover_color", Color("#FFFFFF"))
	btn.add_theme_color_override("font_pressed_color", Color("#FFFFFF"))
	btn.add_theme_color_override("font_disabled_color", Color("#646E7D"))
	btn.add_theme_font_size_override("font_size", font_size)


static func style_line_edit(edit: LineEdit, font_size: int = 14) -> void:
	edit.add_theme_stylebox_override("normal", make_flat_style(Color("#151920"), Color("#3C4654"), 5, 1, 10, 7))
	edit.add_theme_stylebox_override("focus", make_flat_style(Color("#151920"), Color("#64B5F6"), 5, 1, 10, 7))
	edit.add_theme_stylebox_override("read_only", make_flat_style(Color("#1B2028"), Color("#313946"), 5, 1, 10, 7))
	edit.add_theme_color_override("font_color", Color("#F0F4F8"))
	edit.add_theme_color_override("font_placeholder_color", Color("#6B7687"))
	edit.add_theme_color_override("caret_color", Color("#64B5F6"))
	edit.add_theme_font_size_override("font_size", font_size)


static func style_option_button(opt: OptionButton, font_size: int = 14) -> void:
	style_button(opt, "secondary", font_size)


static func style_window_card(panel: PanelContainer) -> void:
	var style := make_flat_style(Color("#1C222B"), Color("#3C4757"), 10, 1, 0, 0)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	style.shadow_size = 18
	panel.add_theme_stylebox_override("panel", style)


static func style_subcard(panel: PanelContainer, bg: Color = Color("#151A22"), border: Color = Color("#313B49")) -> void:
	panel.add_theme_stylebox_override("panel", make_flat_style(bg, border, 7, 1, 12, 10))
