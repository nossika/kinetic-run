class_name HudOverlay
extends Control

signal pause_requested

var _timer_label: Label = null
var _level_label: Label = null
var _speed_label: Label = null
var _cell_row: HBoxContainer = null
var _cell_label: Label = null
var _cell_bar: ProgressBar = null
var _time_bar: ProgressBar = null
var _time_fill_normal: StyleBoxFlat = null
var _time_fill_alert: StyleBoxFlat = null
var _track_rail: Control = null
var _track_bar: ProgressBar = null
var _track_marker: TextureRect = null
var _track_ratio: float = 0.0
var _remaining_label: Label = null
var _left_palm: PushPalm = null
var _right_palm: PushPalm = null
var _respawn_pill: PanelContainer = null
var _respawn_banner: Label = null

var _ball_screen_pos := Vector2(640.0, 440.0)
var _ball_screen_radius := 42.0
var _has_ball_anchor := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.build_theme()
	_build_layout()
	resized.connect(_reposition_palms)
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

	# 1. Top translucent timer pill
	var top_row := HBoxContainer.new()
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(top_row)

	var top_box := PanelContainer.new()
	top_box.custom_minimum_size = Vector2(340.0, 0.0)
	top_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_box.add_theme_stylebox_override(
		"panel",
		_make_hud_pill_style(
			Color(UiTheme.CREAM_BG.r, UiTheme.CREAM_BG.g, UiTheme.CREAM_BG.b, 0.72),
			Color(UiTheme.WALNUT_BORDER.r, UiTheme.WALNUT_BORDER.g, UiTheme.WALNUT_BORDER.b, 0.68),
			20,
			2,
			16.0,
			8.0
		)
	)
	top_row.add_child(top_box)

	var top_vbox := VBoxContainer.new()
	top_vbox.add_theme_constant_override("separation", 5)
	top_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_box.add_child(top_vbox)

	var timer_hbox := HBoxContainer.new()
	timer_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	timer_hbox.add_theme_constant_override("separation", 8)
	timer_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_vbox.add_child(timer_hbox)

	_level_label = Label.new()
	_level_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_label.add_theme_font_size_override("font_size", 14)
	_level_label.add_theme_color_override("font_color", UiTheme.INK_MUTED)
	_level_label.text = "#1"
	timer_hbox.add_child(_level_label)

	timer_hbox.add_child(_make_icon_rect("timer", 26.0))

	_timer_label = Label.new()
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_timer_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_label.add_theme_font_size_override("font_size", 28)
	_timer_label.add_theme_color_override("font_color", UiTheme.INK_PRIMARY)
	_timer_label.text = "30.00 s"
	timer_hbox.add_child(_timer_label)

	_time_fill_normal = StyleBoxFlat.new()
	_time_fill_normal.bg_color = Color(0.42, 0.79, 0.64, 0.96)
	_time_fill_normal.set_corner_radius_all(5)

	_time_fill_alert = StyleBoxFlat.new()
	_time_fill_alert.bg_color = UiTheme.CORAL_ALERT
	_time_fill_alert.set_corner_radius_all(5)

	var time_bg := StyleBoxFlat.new()
	time_bg.bg_color = Color(0.90, 0.84, 0.74, 0.66)
	time_bg.set_corner_radius_all(5)

	_time_bar = ProgressBar.new()
	_time_bar.name = "TimeBar"
	_time_bar.min_value = 0.0
	_time_bar.max_value = 100.0
	_time_bar.value = 0.0
	_time_bar.show_percentage = false
	_time_bar.custom_minimum_size = Vector2(0.0, 10.0)
	_time_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_time_bar.add_theme_stylebox_override("background", time_bg)
	_time_bar.add_theme_stylebox_override("fill", _time_fill_normal)
	top_vbox.add_child(_time_bar)

	# 2. Middle expanding area (soft rounded Respawn pill when active)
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
	_respawn_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_respawn_banner.add_theme_font_size_override("font_size", 22)
	_respawn_banner.add_theme_color_override("font_color", UiTheme.CORAL_ALERT)
	_respawn_banner.text = "掉出跑道啦 · 轻柔拉回中..."
	_respawn_pill.add_child(_respawn_banner)

	# 3. Bottom-right compact speed and energy cell pill
	var bottom_row := HBoxContainer.new()
	bottom_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(bottom_row)

	var h_spacer := Control.new()
	h_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_row.add_child(h_spacer)

	var speed_panel := PanelContainer.new()
	speed_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	speed_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_panel.add_theme_stylebox_override(
		"panel",
		_make_hud_pill_style(
			Color(UiTheme.CREAM_BG.r, UiTheme.CREAM_BG.g, UiTheme.CREAM_BG.b, 0.72),
			Color(0.56, 0.78, 0.68, 0.78),
			18,
			2,
			14.0,
			8.0
		)
	)
	bottom_row.add_child(speed_panel)

	var sp_vbox := VBoxContainer.new()
	sp_vbox.add_theme_constant_override("separation", 4)
	sp_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_panel.add_child(sp_vbox)

	var speed_row := HBoxContainer.new()
	speed_row.alignment = BoxContainer.ALIGNMENT_END
	speed_row.add_theme_constant_override("separation", 8)
	speed_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp_vbox.add_child(speed_row)

	speed_row.add_child(_make_icon_rect("speed", 24.0))

	_speed_label = Label.new()
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_speed_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speed_label.add_theme_font_size_override("font_size", 24)
	_speed_label.add_theme_color_override("font_color", UiTheme.SAGE_ACCENT)
	_speed_label.text = "0.0 m/s"
	speed_row.add_child(_speed_label)

	_cell_row = HBoxContainer.new()
	_cell_row.alignment = BoxContainer.ALIGNMENT_END
	_cell_row.add_theme_constant_override("separation", 6)
	_cell_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cell_row.visible = false
	sp_vbox.add_child(_cell_row)

	_cell_row.add_child(_make_icon_rect("energy_cell", 18.0))

	var cell_fill := StyleBoxFlat.new()
	cell_fill.bg_color = Color(0.92, 0.60, 0.22, 0.96)
	cell_fill.set_corner_radius_all(5)

	var cell_bg := StyleBoxFlat.new()
	cell_bg.bg_color = Color(0.88, 0.80, 0.68, 0.65)
	cell_bg.set_corner_radius_all(5)

	_cell_bar = ProgressBar.new()
	_cell_bar.show_percentage = false
	_cell_bar.custom_minimum_size = Vector2(90.0, 10.0)
	_cell_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cell_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cell_bar.add_theme_stylebox_override("background", cell_bg)
	_cell_bar.add_theme_stylebox_override("fill", cell_fill)
	_cell_row.add_child(_cell_bar)

	_cell_label = Label.new()
	_cell_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cell_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cell_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cell_label.add_theme_font_size_override("font_size", 13)
	_cell_label.add_theme_color_override("font_color", UiTheme.AMBER_ACCENT)
	_cell_label.text = "0.0 / 60 J"
	_cell_row.add_child(_cell_label)

	_build_track_panel()
	_build_palms()
	_build_pause_button()


func _build_track_panel() -> void:
	var track_panel := PanelContainer.new()
	track_panel.anchor_left = 1.0
	track_panel.anchor_top = 0.5
	track_panel.anchor_right = 1.0
	track_panel.anchor_bottom = 0.5
	track_panel.offset_left = -76.0
	track_panel.offset_right = -16.0
	track_panel.offset_top = -175.0
	track_panel.offset_bottom = 175.0
	track_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track_style := _make_hud_pill_style(
		Color(UiTheme.CREAM_BG.r, UiTheme.CREAM_BG.g, UiTheme.CREAM_BG.b, 0.36),
		Color(UiTheme.WALNUT_BORDER.r, UiTheme.WALNUT_BORDER.g, UiTheme.WALNUT_BORDER.b, 0.36),
		16,
		1,
		6.0,
		10.0
	)
	track_style.shadow_size = 0
	track_panel.add_theme_stylebox_override("panel", track_style)
	add_child(track_panel)

	var track_vbox := VBoxContainer.new()
	track_vbox.add_theme_constant_override("separation", 6)
	track_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_panel.add_child(track_vbox)

	var finish_icon := _make_icon_rect("flag_finish", 28.0)
	finish_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	track_vbox.add_child(finish_icon)

	_track_rail = Control.new()
	_track_rail.custom_minimum_size = Vector2(28.0, 210.0)
	_track_rail.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_track_rail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_track_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track_rail.resized.connect(_update_track_marker)
	track_vbox.add_child(_track_rail)

	var rail_bg := StyleBoxFlat.new()
	rail_bg.bg_color = Color(0.86, 0.80, 0.70, 0.42)
	rail_bg.set_corner_radius_all(6)

	var rail_fill := StyleBoxFlat.new()
	rail_fill.bg_color = Color(0.22, 0.78, 0.48, 0.88)
	rail_fill.set_corner_radius_all(6)

	_track_bar = ProgressBar.new()
	_track_bar.name = "TrackBar"
	_track_bar.min_value = 0.0
	_track_bar.max_value = 100.0
	_track_bar.value = 0.0
	_track_bar.show_percentage = false
	_track_bar.fill_mode = ProgressBar.FILL_BOTTOM_TO_TOP
	_track_bar.anchor_left = 0.5
	_track_bar.anchor_right = 0.5
	_track_bar.anchor_top = 0.0
	_track_bar.anchor_bottom = 1.0
	_track_bar.offset_left = -6.0
	_track_bar.offset_right = 6.0
	_track_bar.offset_top = 0.0
	_track_bar.offset_bottom = 0.0
	_track_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track_bar.add_theme_stylebox_override("background", rail_bg)
	_track_bar.add_theme_stylebox_override("fill", rail_fill)
	_track_rail.add_child(_track_bar)

	_track_marker = _make_icon_rect("ball_marker", 24.0)
	_track_marker.name = "TrackBallMarker"
	_track_marker.size = Vector2(24.0, 24.0)
	_track_rail.add_child(_track_marker)

	var start_icon := _make_icon_rect("track_start", 24.0)
	start_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	track_vbox.add_child(start_icon)

	_remaining_label = Label.new()
	_remaining_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_remaining_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_remaining_label.add_theme_font_size_override("font_size", 13)
	_remaining_label.add_theme_color_override("font_color", UiTheme.INK_PRIMARY)
	_remaining_label.text = "0 m"
	track_vbox.add_child(_remaining_label)
	_update_track_marker()


func _build_pause_button() -> void:
	var pause_btn := Button.new()
	pause_btn.name = "PauseButton"
	pause_btn.text = "暂停"
	pause_btn.focus_mode = Control.FOCUS_NONE
	pause_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_btn.anchor_left = 0.0
	pause_btn.anchor_top = 0.0
	pause_btn.anchor_right = 0.0
	pause_btn.anchor_bottom = 0.0
	pause_btn.offset_left = 18.0
	pause_btn.offset_top = 14.0
	pause_btn.offset_right = 106.0
	pause_btn.offset_bottom = 56.0
	pause_btn.pressed.connect(func() -> void: pause_requested.emit())
	add_child(pause_btn)


func _build_palms() -> void:
	_left_palm = PushPalm.new()
	_left_palm.name = "LeftPalm"
	_left_palm.push_rightward = true
	_left_palm.visible = false
	add_child(_left_palm)

	_right_palm = PushPalm.new()
	_right_palm.name = "RightPalm"
	_right_palm.push_rightward = false
	_right_palm.visible = false
	add_child(_right_palm)

	_reposition_palms()


func _make_icon_rect(key: String, px: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = UiAssets.get_icon(key)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(px, px)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _make_hud_pill_style(
	bg_color: Color,
	border_color: Color,
	corner_radius: int,
	border_width: int,
	pad_x: float,
	pad_y: float
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(corner_radius)
	sb.shadow_color = Color(0.24, 0.16, 0.10, 0.10)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0.0, 2.0)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


func set_ball_screen_anchor(screen_pos: Vector2, screen_radius: float) -> void:
	_ball_screen_pos = screen_pos
	_ball_screen_radius = screen_radius
	_has_ball_anchor = true
	_reposition_palms()


func _reposition_palms() -> void:
	if _left_palm == null or _right_palm == null:
		return
	var vp_size := size
	if vp_size.x < 320.0 or vp_size.y < 240.0:
		if get_viewport() != null and get_viewport().get_visible_rect().size.x >= 320.0:
			vp_size = get_viewport().get_visible_rect().size
		else:
			vp_size = Vector2(1280.0, 720.0)
	var vp_w := vp_size.x
	var vp_h := vp_size.y
	var anchor := _ball_screen_pos if _has_ball_anchor else Vector2(vp_w * 0.5, vp_h * 0.62)
	var r := _ball_screen_radius if _has_ball_anchor else 42.0
	var pw := _left_palm.size.x if _left_palm.size.x > 1.0 else 88.0
	var ph := _left_palm.size.y if _left_palm.size.y > 1.0 else 88.0
	_left_palm.position = Vector2(
		clampf(anchor.x - r - 8.0 - pw, 12.0, maxf(12.0, vp_w - 190.0)),
		clampf(anchor.y - ph * 0.5, 64.0, maxf(64.0, vp_h - ph - 24.0))
	)
	_right_palm.position = Vector2(
		clampf(anchor.x + r + 8.0, 12.0, maxf(12.0, vp_w - 92.0 - pw)),
		clampf(anchor.y - ph * 0.5, 64.0, maxf(64.0, vp_h - ph - 24.0))
	)


func _update_track_marker() -> void:
	if _track_rail == null or _track_marker == null:
		return
	var rail_w := _track_rail.size.x if _track_rail.size.x > 1.0 else _track_rail.custom_minimum_size.x
	var rail_h := _track_rail.size.y if _track_rail.size.y > 1.0 else _track_rail.custom_minimum_size.y
	_track_marker.position = Vector2(
		(rail_w - 24.0) * 0.5,
		(1.0 - _track_ratio) * maxf(0.0, rail_h - 24.0)
	)


func update_thrust_indicators(thrust_axis: float, left_active: bool = false, right_active: bool = false) -> void:
	if _left_palm == null or _right_palm == null:
		return
	var show_left_palm := right_active or thrust_axis > 0.05
	var show_right_palm := left_active or thrust_axis < -0.05
	_left_palm.visible = show_left_palm
	_left_palm.pressing = show_left_palm
	_right_palm.visible = show_right_palm
	_right_palm.pressing = show_right_palm


func update_from_state(run: RunState, build: BuildState, report: Dictionary, progress_m: float, thrust_axis: float) -> void:
	if _timer_label == null:
		return
	var length := float(report.get("length_m", RunState.target_length_for_level(run.current_level)))
	var urgent := run.time_remaining <= 8.0
	_level_label.text = "#%d" % run.current_level
	_timer_label.text = "%.2f s" % run.time_remaining
	_timer_label.add_theme_color_override("font_color", UiTheme.CORAL_ALERT if urgent else UiTheme.INK_PRIMARY)
	_time_bar.add_theme_stylebox_override("fill", _time_fill_alert if urgent else _time_fill_normal)

	var respawning := bool(report.get("respawning", false))
	var left_on := false if respawning else bool(report.get("thrust_left", thrust_axis < -0.05))
	var right_on := false if respawning else bool(report.get("thrust_right", thrust_axis > 0.05))
	update_thrust_indicators(0.0, left_on, right_on)

	_time_bar.value = clampf(1.0 - run.time_remaining / BalanceConfig.ROUND_SECONDS, 0.0, 1.0) * 100.0
	_track_ratio = clampf(progress_m / maxf(1.0, length), 0.0, 1.0)
	_track_bar.value = _track_ratio * 100.0
	_update_track_marker()
	_remaining_label.text = "%.0f m" % maxf(0.0, length - progress_m)

	_speed_label.text = "%.1f m/s" % float(report.get("speed_mps", 0.0))
	var owns_cell := build.get_level("loss_cell") > 0
	_cell_row.visible = owns_cell
	var cap_j := maxf(1.0, float(report.get("capacity_j", 60.0)))
	var cur_j := float(report.get("energy_j", 0.0))
	_cell_label.text = "%.1f / %.0f J" % [cur_j, cap_j]
	_cell_bar.max_value = cap_j
	_cell_bar.value = cur_j

	_respawn_pill.visible = respawning
	_respawn_banner.visible = respawning
