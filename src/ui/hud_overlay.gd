class_name HudOverlay
extends Control

var _timer_label: Label = null
var _level_label: Label = null
var _speed_label: Label = null
var _mass_label: Label = null
var _cell_label: Label = null
var _cell_bar: ProgressBar
var _event_label: Label
var _time_bar: ProgressBar = null
var _track_bar: ProgressBar = null
var _remaining_label: Label = null
var _left_palm: PushPalm = null
var _right_palm: PushPalm = null
var _respawn_pill: PanelContainer = null
var _respawn_banner: Label = null
var _controls_hint: Label = null
var _upgrades_label: Label = null

var _seed_label: Label = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.build_theme()
	_build_layout()
	update_thrust_indicators(0.0)


func _build_layout() -> void:
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 18)

	var root_vbox := VBoxContainer.new()
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(root_vbox)

	# 1. Top row: centered warm parchment Timer/Progress Card + Read-only Seed Pill
	var top_row := HBoxContainer.new()
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	top_row.add_theme_constant_override("separation", 12)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(top_row)

	var top_box := PanelContainer.new()
	top_box.custom_minimum_size = Vector2(450.0, 0.0)
	top_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_box.add_theme_stylebox_override(
		"panel",
		UiTheme.make_storybook_card_style(UiTheme.CREAM_BG, UiTheme.WALNUT_BORDER, 20, 2)
	)
	top_row.add_child(top_box)

	var top_vbox := VBoxContainer.new()
	top_vbox.add_theme_constant_override("separation", 5)
	top_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_box.add_child(top_vbox)

	_level_label = Label.new()
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.add_theme_font_size_override("font_size", 15)
	_level_label.add_theme_color_override("font_color", UiTheme.INK_MUTED)
	_level_label.text = "第1关"
	top_vbox.add_child(_level_label)

	_timer_label = Label.new()
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.add_theme_font_size_override("font_size", 32)
	_timer_label.add_theme_color_override("font_color", UiTheme.INK_PRIMARY)
	_timer_label.text = "30.00 s"
	top_vbox.add_child(_timer_label)

	_time_bar = ProgressBar.new()
	_time_bar.name = "TimeBar"
	_time_bar.min_value = 0.0
	_time_bar.max_value = 100.0
	_time_bar.value = 0.0
	_time_bar.show_percentage = false
	_time_bar.custom_minimum_size = Vector2(0.0, 10.0)
	_time_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_vbox.add_child(_time_bar)

	var seed_pill := PanelContainer.new()
	seed_pill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	seed_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seed_pill.add_theme_stylebox_override(
		"panel",
		UiTheme.make_storybook_card_style(
			Color(0.99, 0.96, 0.89, 0.92),
			Color(0.84, 0.67, 0.42, 0.88),
			18,
			2
		)
	)
	top_row.add_child(seed_pill)

	_seed_label = Label.new()
	_seed_label.add_theme_font_size_override("font_size", 14)
	_seed_label.add_theme_color_override("font_color", Color(0.46, 0.33, 0.18))
	_seed_label.text = "种子: ------"
	seed_pill.add_child(_seed_label)

	# 2. Middle expanding area (holds soft rounded Respawn pill when active)
	var mid_spacer := CenterContainer.new()
	mid_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(mid_spacer)

	_respawn_pill = PanelContainer.new()
	_respawn_pill.visible = false
	_respawn_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_respawn_pill.add_theme_stylebox_override(
		"panel",
		UiTheme.make_storybook_card_style(
			Color(0.99, 0.94, 0.90, 0.95),
			Color(0.88, 0.52, 0.42, 0.92),
			20,
			2
		)
	)
	mid_spacer.add_child(_respawn_pill)

	_respawn_banner = Label.new()
	_respawn_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_respawn_banner.add_theme_font_size_override("font_size", 22)
	_respawn_banner.add_theme_color_override("font_color", UiTheme.CORAL_ALERT)
	_respawn_banner.text = "掉出跑道啦 · 轻柔拉回中..."
	_respawn_pill.add_child(_respawn_banner)

	# 3. Bottom row: Left Build/Controls Card + Spacer + Right Speedometer Card
	var bottom_row := HBoxContainer.new()
	bottom_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(bottom_row)

	var build_panel := PanelContainer.new()
	build_panel.custom_minimum_size = Vector2(560.0, 0.0)
	build_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	build_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	build_panel.add_theme_stylebox_override(
		"panel",
		UiTheme.make_storybook_card_style(UiTheme.CREAM_BG, UiTheme.WALNUT_BORDER, 18, 2)
	)
	bottom_row.add_child(build_panel)

	var b_vbox := VBoxContainer.new()
	b_vbox.add_theme_constant_override("separation", 4)
	b_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	build_panel.add_child(b_vbox)

	_controls_hint = Label.new()
	_controls_hint.add_theme_font_size_override("font_size", 14)
	_controls_hint.add_theme_color_override("font_color", UiTheme.INK_MUTED)
	_controls_hint.text = "按住 A / ← 左推 · D / → 右推 · 松手停止侧推"
	b_vbox.add_child(_controls_hint)

	_upgrades_label = Label.new()
	_upgrades_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_upgrades_label.add_theme_font_size_override("font_size", 14)
	_upgrades_label.add_theme_color_override("font_color", UiTheme.INK_PRIMARY)
	_upgrades_label.text = "当前构筑：初始玩具球（冲过终点三选一强化）"
	b_vbox.add_child(_upgrades_label)

	var h_spacer := Control.new()
	h_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_row.add_child(h_spacer)

	var speed_panel := PanelContainer.new()
	speed_panel.custom_minimum_size = Vector2(265.0, 0.0)
	speed_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	speed_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_panel.add_theme_stylebox_override(
		"panel",
		UiTheme.make_storybook_card_style(
			UiTheme.CREAM_BG,
			Color(0.56, 0.78, 0.68, 0.90),
			18,
			2
		)
	)
	bottom_row.add_child(speed_panel)

	var sp_vbox := VBoxContainer.new()
	sp_vbox.add_theme_constant_override("separation", 3)
	sp_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_panel.add_child(sp_vbox)

	_speed_label = Label.new()
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label.add_theme_font_size_override("font_size", 28)
	_speed_label.add_theme_color_override("font_color", UiTheme.SAGE_ACCENT)
	_speed_label.text = "0 km/h"
	sp_vbox.add_child(_speed_label)

	_mass_label = Label.new()
	_mass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_mass_label.add_theme_font_size_override("font_size", 14)
	_mass_label.add_theme_color_override("font_color", UiTheme.INK_MUTED)
	_mass_label.text = "● 1.5 kg"
	sp_vbox.add_child(_mass_label)

	_cell_label = Label.new()
	_cell_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cell_label.add_theme_font_size_override("font_size", 14)
	_cell_label.add_theme_color_override("font_color", UiTheme.AMBER_ACCENT)
	_cell_label.text = "储能 0.0 / 60.0 J"
	sp_vbox.add_child(_cell_label)
	_cell_bar = ProgressBar.new()
	_cell_bar.show_percentage = false
	_cell_bar.custom_minimum_size.y = 10
	sp_vbox.add_child(_cell_bar)
	_event_label = Label.new()
	_event_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_event_label.add_theme_font_size_override("font_size", 14)
	_event_label.add_theme_color_override("font_color", UiTheme.INK_MUTED)
	sp_vbox.add_child(_event_label)

	_build_track_panel()
	_build_palms()


func _build_track_panel() -> void:
	var track_panel := PanelContainer.new()
	track_panel.anchor_left = 1.0
	track_panel.anchor_top = 0.5
	track_panel.anchor_right = 1.0
	track_panel.anchor_bottom = 0.5
	track_panel.offset_left = -92.0
	track_panel.offset_top = -170.0
	track_panel.offset_right = -14.0
	track_panel.offset_bottom = 170.0
	track_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_panel.add_theme_stylebox_override(
		"panel",
		UiTheme.make_storybook_card_style(
			Color(UiTheme.CREAM_BG, 0.35),
			Color(UiTheme.WALNUT_BORDER, 0.35),
			16,
			1
		)
	)
	add_child(track_panel)

	var track_vbox := VBoxContainer.new()
	track_vbox.add_theme_constant_override("separation", 6)
	track_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_panel.add_child(track_vbox)

	var finish_label := Label.new()
	finish_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	finish_label.add_theme_font_size_override("font_size", 13)
	finish_label.add_theme_color_override("font_color", UiTheme.INK_MUTED)
	finish_label.text = "终点"
	track_vbox.add_child(finish_label)

	_track_bar = ProgressBar.new()
	_track_bar.name = "TrackBar"
	_track_bar.min_value = 0.0
	_track_bar.max_value = 100.0
	_track_bar.value = 0.0
	_track_bar.show_percentage = false
	_track_bar.fill_mode = ProgressBar.FILL_BOTTOM_TO_TOP
	_track_bar.custom_minimum_size = Vector2(20.0, 180.0)
	_track_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_track_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_track_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_vbox.add_child(_track_bar)

	var start_label := Label.new()
	start_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	start_label.add_theme_font_size_override("font_size", 13)
	start_label.add_theme_color_override("font_color", UiTheme.INK_MUTED)
	start_label.text = "始点"
	track_vbox.add_child(start_label)

	_remaining_label = Label.new()
	_remaining_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_remaining_label.add_theme_font_size_override("font_size", 13)
	_remaining_label.add_theme_color_override("font_color", UiTheme.INK_PRIMARY)
	_remaining_label.text = "剩余 0 m"
	track_vbox.add_child(_remaining_label)


func _build_palms() -> void:
	_left_palm = PushPalm.new()
	_left_palm.name = "LeftPalm"
	_left_palm.from_left = true
	_anchor_palm(_left_palm, true)
	_left_palm.visible = false
	add_child(_left_palm)

	_right_palm = PushPalm.new()
	_right_palm.name = "RightPalm"
	_right_palm.from_left = false
	_anchor_palm(_right_palm, false)
	_right_palm.visible = false
	add_child(_right_palm)


func _anchor_palm(palm: Control, on_left: bool) -> void:
	palm.anchor_top = 0.5
	palm.anchor_bottom = 0.5
	palm.offset_top = -60.0
	palm.offset_bottom = 60.0
	if on_left:
		palm.anchor_left = 0.0
		palm.anchor_right = 0.0
		palm.offset_left = 16.0
		palm.offset_right = 112.0
	else:
		palm.anchor_left = 1.0
		palm.anchor_right = 1.0
		# Sit just inside the right-edge track panel so the palm stays on the right.
		palm.offset_left = -200.0
		palm.offset_right = -104.0


func update_thrust_indicators(thrust_axis: float, left_active: bool = false, right_active: bool = false) -> void:
	if _left_palm == null or _right_palm == null:
		return
	var left_on := left_active or thrust_axis < -0.05
	var right_on := right_active or thrust_axis > 0.05
	_left_palm.visible = left_on
	_left_palm.pressing = left_on
	_right_palm.visible = right_on
	_right_palm.pressing = right_on


func update_from_state(run: RunState, build: BuildState, report: Dictionary, progress_m: float, thrust_axis: float) -> void:
	if _timer_label == null:
		return
	var length := float(report.get("length_m", RunState.target_length_for_level(run.current_level)))
	_level_label.text = "第%d关" % run.current_level
	_timer_label.text = "%.2f s" % run.time_remaining
	_timer_label.add_theme_color_override("font_color", UiTheme.CORAL_ALERT if run.time_remaining <= 8 else UiTheme.INK_PRIMARY)
	_seed_label.text = "种子: %s" % run.seed_text
	var respawning := bool(report.get("respawning", false))
	var left_on := false if respawning else bool(report.get("thrust_left", thrust_axis < -0.05))
	var right_on := false if respawning else bool(report.get("thrust_right", thrust_axis > 0.05))
	update_thrust_indicators(0.0 if respawning else thrust_axis, left_on, right_on)
	_time_bar.value = clampf(1.0 - run.time_remaining / BalanceConfig.ROUND_SECONDS, 0.0, 1.0) * 100.0
	_track_bar.value = clampf(progress_m / maxf(1.0, length), 0.0, 1.0) * 100.0
	_remaining_label.text = "剩余 %.0f m" % maxf(0.0, length - progress_m)
	_speed_label.text = "%.1f m/s" % float(report.get("speed_mps", 0.0))
	_mass_label.text = "● %.2f kg" % build.stats.get_stat("mass")
	var owns_cell := build.get_level("loss_cell") > 0
	_cell_label.visible = owns_cell
	_cell_bar.visible = owns_cell
	_cell_label.text = "储能 %.1f / %.1f J" % [report.get("energy_j", 0.0), report.get("capacity_j", 0.0)]
	_cell_bar.max_value = maxf(1.0, float(report.get("capacity_j", 0.0)))
	_cell_bar.value = float(report.get("energy_j", 0.0))
	var events: Dictionary = report.get("events", {})
	_event_label.text = "本关破障 ×%d · 坠落 %d次" % [events.get("smash", 0), events.get("fall", 0)]
	_respawn_pill.visible = respawning
	_respawn_banner.visible = respawning
	_upgrades_label.text = "当前构筑：" + UpgradeEffects.build_summary(build, 3)
