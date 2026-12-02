class_name UpgradeDraftPanel
extends Control

signal upgrade_chosen(index: int)
signal continue_requested

var _choices: Array[Dictionary] = []
var _selected_idx := 0
var details_open := false
var _card_panels: Array[PanelContainer] = []
var _detail_boxes: Array[Control] = []
var _time_label: Label
var _speed_label: Label
var _next_track_pill: PanelContainer
var _next_track_label: Label
var _cards_hbox: HBoxContainer
var _continue_button: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.build_theme()
	visible = false
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.20, 0.14, 0.10, 0.66)
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var main := VBoxContainer.new()
	main.custom_minimum_size.x = 1090
	main.add_theme_constant_override("separation", 18)
	center.add_child(main)

	var header := PanelContainer.new()
	header.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var header_style := UiTheme.make_storybook_card_style(UiTheme.CREAM_ELEVATED, UiTheme.SAGE_ACCENT, 22, 2)
	header_style.content_margin_left = 28.0
	header_style.content_margin_right = 28.0
	header_style.content_margin_top = 12.0
	header_style.content_margin_bottom = 12.0
	header.add_theme_stylebox_override("panel", header_style)
	main.add_child(header)

	var header_hbox := HBoxContainer.new()
	header_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	header_hbox.add_theme_constant_override("separation", 28)
	header.add_child(header_hbox)

	var timer_box := HBoxContainer.new()
	timer_box.alignment = BoxContainer.ALIGNMENT_CENTER
	timer_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	timer_box.add_theme_constant_override("separation", 8)
	timer_box.add_child(_icon_rect("timer", 28.0))
	_time_label = _label("0.00 s", 28, UiTheme.INK_PRIMARY)
	timer_box.add_child(_time_label)
	header_hbox.add_child(timer_box)

	var speed_box := HBoxContainer.new()
	speed_box.alignment = BoxContainer.ALIGNMENT_CENTER
	speed_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	speed_box.add_theme_constant_override("separation", 8)
	speed_box.add_child(_icon_rect("speed", 28.0))
	_speed_label = _label("0.0 m/s", 28, UiTheme.SAGE_ACCENT)
	speed_box.add_child(_speed_label)
	header_hbox.add_child(speed_box)

	_next_track_pill = PanelContainer.new()
	_next_track_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_next_track_pill.add_theme_stylebox_override("panel", _make_pill_style(
		Color(0.94, 0.89, 0.80, 0.92),
		Color(0.77, 0.65, 0.51, 0.65),
		14,
		12.0,
		5.0
	))
	var next_box := HBoxContainer.new()
	next_box.alignment = BoxContainer.ALIGNMENT_CENTER
	next_box.add_theme_constant_override("separation", 6)
	next_box.add_child(_icon_rect("next_track", 22.0))
	_next_track_label = _label("→ 0 m", 17, UiTheme.INK_MUTED)
	next_box.add_child(_next_track_label)
	_next_track_pill.add_child(next_box)
	header_hbox.add_child(_next_track_pill)

	_cards_hbox = HBoxContainer.new()
	_cards_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_hbox.add_theme_constant_override("separation", 18)
	main.add_child(_cards_hbox)

	var hint := _label("1 / 2 / 3 · 回车选卡  ·  F1 数值详情", 14, UiTheme.CREAM_ELEVATED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	main.add_child(hint)

	_continue_button = Button.new()
	_continue_button.text = "不选强化，继续下一关"
	_continue_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_continue_button.pressed.connect(_continue)
	main.add_child(_continue_button)

func _label(text: String, font_size: int, color: Color = UiTheme.INK_PRIMARY, wrap: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _icon_rect(key: String, px: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = UiAssets.get_icon(key)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(px, px)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon

func _make_pill_style(bg: Color, border: Color, radius: int, pad_x: float, pad_y: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb

func show_choices(_cleared_level: int, previews: Array[Dictionary], next_length_m: float, report: Dictionary) -> void:
	_choices = previews
	_selected_idx = 0
	details_open = false
	visible = true
	_time_label.text = "%.2f s" % float(report.get("elapsed_s", 0.0))
	_speed_label.text = "%.1f m/s" % float(report.get("finish_speed_mps", 0.0))
	_next_track_pill.visible = next_length_m > 0.0
	_next_track_label.text = "→ %.0f m" % next_length_m
	_continue_button.visible = _choices.size() < 3
	_rebuild_cards()

func _rebuild_cards() -> void:
	for child in _cards_hbox.get_children():
		_cards_hbox.remove_child(child)
		child.queue_free()
	_card_panels.clear()
	_detail_boxes.clear()
	for idx in range(_choices.size()):
		var preview := _choices[idx]
		var eligible := bool(preview.get("eligible", true))
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(336, 268)
		card.modulate = Color(1.0, 1.0, 1.0, 1.0) if eligible else Color(0.78, 0.75, 0.72, 0.58)
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if eligible else Control.CURSOR_ARROW
		card.mouse_entered.connect(_on_card_hovered.bind(idx))
		card.gui_input.connect(_on_card_gui_input.bind(idx))
		_cards_hbox.add_child(card)
		_card_panels.append(card)

		var body := VBoxContainer.new()
		body.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_theme_constant_override("separation", 10)
		card.add_child(body)

		var top_bar := HBoxContainer.new()
		top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_bar.alignment = BoxContainer.ALIGNMENT_CENTER
		top_bar.add_theme_constant_override("separation", 8)
		body.add_child(top_bar)

		top_bar.add_child(_label("[%d]" % (idx + 1), 15, UiTheme.INK_MUTED))
		top_bar.add_child(_icon_rect(str(preview.get("icon_key", "stat_boost")), 44.0))
		var title_label := _label(str(preview.get("title", "")), 24, UiTheme.INK_PRIMARY)
		title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_bar.add_child(title_label)
		var level_label := _label(
			"Lv.%d → %d" % [int(preview.get("level_before", 0)), int(preview.get("level_after", 1))],
			15,
			UiTheme.INK_MUTED
		)
		level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		top_bar.add_child(level_label)

		var center_box := VBoxContainer.new()
		center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		center_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
		center_box.alignment = BoxContainer.ALIGNMENT_CENTER
		center_box.add_theme_constant_override("separation", 8)
		body.add_child(center_box)

		var metric_label := _label(str(preview.get("metric_label", "")), 16, UiTheme.INK_MUTED)
		metric_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		center_box.add_child(metric_label)

		var value_label := _label(str(preview.get("value_change_text", "")), 26, UiTheme.INK_PRIMARY)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		center_box.add_child(value_label)

		var badge_str := str(preview.get("badge_text", ""))
		if not eligible and badge_str.is_empty():
			badge_str = str(preview.get("reason", ""))
		var badge_pill := PanelContainer.new()
		badge_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		badge_pill.visible = not badge_str.is_empty()
		badge_pill.add_theme_stylebox_override("panel", _make_pill_style(
			Color(UiTheme.SAGE_ACCENT.r, UiTheme.SAGE_ACCENT.g, UiTheme.SAGE_ACCENT.b, 0.14),
			Color(UiTheme.SAGE_ACCENT.r, UiTheme.SAGE_ACCENT.g, UiTheme.SAGE_ACCENT.b, 0.42),
			12,
			14.0,
			4.0
		))
		var badge_label := _label(badge_str, 15, UiTheme.SAGE_ACCENT)
		badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge_pill.add_child(badge_label)
		center_box.add_child(badge_pill)

		var details := ScrollContainer.new()
		details.custom_minimum_size.y = 92
		details.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		details.mouse_filter = Control.MOUSE_FILTER_PASS
		details.visible = details_open
		body.add_child(details)
		_detail_boxes.append(details)

		var history: Array = preview.get("history_lines", [])
		var detail_parts: Array[String] = []
		var comparisons: Array = preview.get("comparison_lines", [])
		if not comparisons.is_empty():
			detail_parts.append("\n".join(PackedStringArray(comparisons)))
		if not str(preview.get("tradeoff", "")).is_empty():
			detail_parts.append("代价 / 条件：" + str(preview.tradeoff))
		detail_parts.append("当前路线有对应机会" if preview.works_now else "需要主动创造条件；当前路线不保证触发")
		if not history.is_empty():
			detail_parts.append("已选实际增量：\n" + "\n".join(PackedStringArray(history)))
		detail_parts.append("额外自推合计最多45m/s/步，总速度保护85m/s；实际裁剪计入关卡报告。")
		var detail_label := _label("\n".join(detail_parts), 13, UiTheme.INK_PRIMARY, true)
		detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		details.add_child(detail_label)
	_refresh_selection_highlight()

func _on_card_hovered(index: int) -> void:
	if index < 0 or index >= _choices.size():
		return
	_selected_idx = index
	_refresh_selection_highlight()

func _on_card_gui_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_selected_idx = index
		_refresh_selection_highlight()
		_confirm(index)

func toggle_details() -> void:
	details_open = not details_open
	for box in _detail_boxes:
		box.visible = details_open

func _refresh_selection_highlight() -> void:
	for i in range(_card_panels.size()):
		_card_panels[i].add_theme_stylebox_override("panel", UiTheme.make_storybook_card_style(
			UiTheme.CREAM_ELEVATED if i == _selected_idx else UiTheme.CREAM_BG,
			UiTheme.SAGE_ACCENT if i == _selected_idx else UiTheme.WALNUT_BORDER, 20, 4 if i == _selected_idx else 2))

func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.keycode
	if key == KEY_F1:
		toggle_details()
	elif key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		if _choices.is_empty():
			_continue()
		else:
			_confirm(_selected_idx)
	elif not _choices.is_empty() and (key in [KEY_LEFT, KEY_RIGHT] or event.physical_keycode in [KEY_A, KEY_D]):
		var direction := -1 if key == KEY_LEFT or event.physical_keycode == KEY_A else 1
		_selected_idx = posmod(_selected_idx + direction, _choices.size())
		_refresh_selection_highlight()
	elif key >= KEY_1 and key <= KEY_3:
		_confirm(key - KEY_1)
	else:
		return
	accept_event()

func _confirm(index: int) -> void:
	if index < 0 or index >= _choices.size() or not _choices[index].eligible:
		return
	visible = false
	upgrade_chosen.emit(index)

func _continue() -> void:
	visible = false
	continue_requested.emit()
