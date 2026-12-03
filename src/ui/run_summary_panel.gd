class_name RunSummaryPanel
extends Control

signal restart_requested
signal retry_level_requested
signal continue_requested

var _stats_label: Label = null
var _title_label: Label = null
var _continue_button: Button = null
var _pause_mode := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.build_theme()
	visible = false
	_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.16, 0.12, 0.09, 0.54)
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(740.0, 420.0)
	card.add_theme_stylebox_override(
		"panel",
		UiTheme.make_storybook_card_style(
			UiTheme.CREAM_ELEVATED,
			Color(0.86, 0.54, 0.42, 0.94),
			22,
			3
		)
	)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 30)
	_title_label.add_theme_color_override("font_color", UiTheme.CORAL_ALERT)
	_title_label.text = "时间耗尽 · 本趟滚滚旅程结束"
	vb.add_child(_title_label)

	_stats_label = Label.new()
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_label.add_theme_font_size_override("font_size", 17)
	_stats_label.add_theme_color_override("font_color", UiTheme.INK_PRIMARY)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 255
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_stats_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_stats_label)

	_continue_button = Button.new()
	_continue_button.name = "ContinueButton"
	_continue_button.text = "继续游戏（Esc）"
	_continue_button.custom_minimum_size = Vector2(0.0, 48.0)
	_continue_button.visible = false
	_style_continue_button(_continue_button)
	_continue_button.pressed.connect(_trigger_continue)
	vb.add_child(_continue_button)

	var retry_btn := Button.new()
	retry_btn.name = "RetryLevelButton"
	retry_btn.text = "重新挑战本关"
	retry_btn.custom_minimum_size = Vector2(0.0, 44.0)
	retry_btn.pressed.connect(_trigger_retry_level)
	vb.add_child(retry_btn)

	var restart_btn := Button.new()
	restart_btn.name = "RestartButton"
	restart_btn.text = "新随机种子 · 返回选球画面（空格 / 回车）"
	restart_btn.custom_minimum_size = Vector2(0.0, 44.0)
	restart_btn.pressed.connect(_trigger_restart)
	vb.add_child(restart_btn)


func show_summary(run: RunState, build: BuildState, reports: Array[Dictionary]) -> void:
	_set_pause_mode(false)
	visible = true
	_fill_stats(run, build, reports)


func show_pause(run: RunState, build: BuildState, current: Dictionary, history: Array, progress_m: float) -> void:
	_set_pause_mode(true)
	visible = true
	var reports: Array[Dictionary] = []
	for item in history:
		if item is Dictionary:
			reports.append(item)
	var live := current.duplicate(true)
	var events: Dictionary = live.get("events", {})
	live["progress_m"] = progress_m
	live["length_m"] = float(live.get("length_m", RunState.target_length_for_level(run.current_level)))
	live["falls"] = int(events.get("fall", 0))
	reports.append(live)
	_fill_stats(run, build, reports)


func _set_pause_mode(active: bool) -> void:
	_pause_mode = active
	if _continue_button != null:
		_continue_button.visible = active
	if _title_label == null:
		return
	if active:
		_title_label.text = "暂停"
		_title_label.add_theme_color_override("font_color", UiTheme.SAGE_ACCENT)
	else:
		_title_label.text = "时间耗尽 · 本趟滚滚旅程结束"
		_title_label.add_theme_color_override("font_color", UiTheme.CORAL_ALERT)


func _fill_stats(run: RunState, build: BuildState, reports: Array[Dictionary]) -> void:
	var report: Dictionary = reports.back() if not reports.is_empty() else {}
	var length := float(report.get("length_m", RunState.target_length_for_level(run.current_level)))
	var remaining := maxf(0.0, length - float(report.get("progress_m", 0.0)))
	var falls := 0
	for item in reports:
		falls += int(item.get("falls", 0))
	var lines: Array[String] = ["种子：%s" % run.seed_text,
		"抵达第%d关 · 还差 %.0fm / %.0fm" % [run.current_level, remaining, length],
		"最高速度 %.1fm/s · 累计破障%d次 · 最近%d关坠落%d次" % [run.peak_speed_kmh / 3.6, run.total_smashed, reports.size(), falls],
		"本关实际额外推进（累计Δv，不等于最终速度）："]
	var catalog := UpgradeCatalog.new()
	var receipts: Dictionary = report.get("receipts", {})
	for source in receipts:
		var data: Dictionary = receipts[source]
		var def := catalog.get_upgrade(source)
		var title: String = def.title if def != null else {"ring_base": "普通星环", "ring_bloom": "繁殖星环", "ring_trail": "追击星环", "barrel": "爆炸桶", "boost_pad": "加速带", "bumper": "缓冲桩", "spring": "弹簧", "stuck_assist": "脱困辅助"}.get(source, source)
		lines.append("%s +%.2fm/s · 保护裁剪 %.2fm/s" % [title, data.get("applied_delta_v", 0.0), data.get("clipped_delta_v", 0.0)])
	lines.append("\n最终构筑：" + UpgradeEffects.build_summary(build))
	_stats_label.text = "\n".join(lines)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if _pause_mode and k == KEY_ESCAPE:
			_trigger_continue()
			get_viewport().set_input_as_handled()
		elif k == KEY_SPACE or k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_R:
			_trigger_restart()
			get_viewport().set_input_as_handled()


func _style_continue_button(button: Button) -> void:
	var ink := Color(0.99, 0.98, 0.94, 1.0)
	button.add_theme_stylebox_override("normal", _continue_style(UiTheme.SAGE_ACCENT, Color(0.12, 0.40, 0.30, 1.0)))
	button.add_theme_stylebox_override("hover", _continue_style(Color(0.28, 0.68, 0.52, 1.0), Color(0.12, 0.42, 0.32, 1.0)))
	button.add_theme_stylebox_override("pressed", _continue_style(Color(0.16, 0.48, 0.36, 1.0), Color(0.10, 0.34, 0.26, 1.0)))
	button.add_theme_stylebox_override("focus", _continue_style(Color(0.28, 0.68, 0.52, 1.0), Color(0.12, 0.42, 0.32, 1.0)))
	button.add_theme_color_override("font_color", ink)
	button.add_theme_color_override("font_hover_color", ink)
	button.add_theme_color_override("font_pressed_color", ink)
	button.add_theme_font_size_override("font_size", 20)


func _continue_style(bg_color: Color, border_color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	return sb


func _trigger_restart() -> void:
	visible = false
	restart_requested.emit()


func _trigger_retry_level() -> void:
	visible = false
	retry_level_requested.emit()


func _trigger_continue() -> void:
	visible = false
	continue_requested.emit()
