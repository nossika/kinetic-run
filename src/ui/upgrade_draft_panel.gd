class_name UpgradeDraftPanel
extends Control

signal upgrade_chosen(index: int)
signal continue_requested

var _choices: Array[Dictionary] = []
var _selected_idx := 0
var details_open := false
var _card_panels: Array[PanelContainer] = []
var _detail_boxes: Array[Control] = []
var _title_label: Label
var _report_label: Label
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
	main.add_theme_constant_override("separation", 14)
	center.add_child(main)
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", UiTheme.make_storybook_card_style(UiTheme.CREAM_ELEVATED, UiTheme.SAGE_ACCENT, 20, 2))
	main.add_child(header)
	var hv := VBoxContainer.new()
	header.add_child(hv)
	_title_label = _label("", 25)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hv.add_child(_title_label)
	_report_label = _label("", 15)
	_report_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hv.add_child(_report_label)
	_cards_hbox = HBoxContainer.new()
	_cards_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_hbox.add_theme_constant_override("separation", 18)
	main.add_child(_cards_hbox)
	var hint := _label("← / → 切换  ·  回车选择  ·  1 / 2 / 3 快选  ·  F1 查看数值详情", 14)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", UiTheme.CREAM_ELEVATED)
	main.add_child(hint)
	_continue_button = Button.new()
	_continue_button.text = "不选强化，继续下一关"
	_continue_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_continue_button.pressed.connect(_continue)
	main.add_child(_continue_button)

func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", UiTheme.INK_PRIMARY)
	return label

func show_choices(cleared_level: int, previews: Array[Dictionary], next_length_m: float, report: Dictionary) -> void:
	_choices = previews
	_selected_idx = 0
	details_open = false
	visible = true
	_title_label.text = "通关耗时  %.2f s" % float(report.get("elapsed_s", 0.0))
	_report_label.text = "冲线速度  %.1f m/s" % float(report.get("finish_speed_mps", 0.0))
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
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(342, 350)
		_cards_hbox.add_child(card)
		_card_panels.append(card)
		var body := VBoxContainer.new()
		body.custom_minimum_size.x = 300
		body.add_theme_constant_override("separation", 9)
		card.add_child(body)
		body.add_child(_label("[%d]  Lv.%d → Lv.%d" % [idx + 1, preview.level_before, preview.level_after], 15))
		body.add_child(_label(preview.title, 25))
		var primary_text := "\n".join(preview.primary_lines)
		body.add_child(_label(primary_text, 18))
		var rel := str(preview.get("relative_text", ""))
		if not rel.is_empty() and (preview.get("actual_stat_deltas", {}).is_empty() or not primary_text.contains(rel)):
			var rel_label := _label("变化：" + rel, 16)
			rel_label.add_theme_color_override("font_color", UiTheme.SAGE_ACCENT)
			body.add_child(rel_label)
		var cost := _label(str(preview.get("short_cost", preview.tradeoff)), 15)
		cost.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.add_child(cost)
		var details := ScrollContainer.new()
		details.custom_minimum_size.y = 92
		details.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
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
		var detail_text := "\n".join(detail_parts)
		var detail_label := _label(detail_text, 13)
		detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		details.add_child(detail_label)
		var detail_button := Button.new()
		detail_button.text = "数值详情 · F1"
		detail_button.flat = true
		detail_button.pressed.connect(toggle_details)
		body.add_child(detail_button)
		var pick := Button.new()
		pick.text = "选择"
		pick.disabled = not preview.eligible
		pick.custom_minimum_size.y = 42
		pick.pressed.connect(_confirm.bind(idx))
		body.add_child(pick)
	_refresh_selection_highlight()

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
