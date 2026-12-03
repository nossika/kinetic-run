class_name PushPalm
extends Control

var pressing := false:
	set(value):
		pressing = value
		if not pressing:
			_phase = 0.0
		_sync_pose()

var push_rightward := true:
	set(value):
		push_rightward = value
		_sync_pose()

var _phase := 0.0
var _icon_rect: TextureRect = null


func _ready() -> void:
	custom_minimum_size = Vector2(88, 88)
	size = Vector2(88, 88)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	pivot_offset = size * 0.5
	_icon_rect = TextureRect.new()
	_icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_rect.texture = UiAssets.get_icon("palm_push_right")
	_icon_rect.flip_h = not push_rightward
	add_child(_icon_rect)
	_sync_pose()


func _process(delta: float) -> void:
	if pressing:
		_phase += delta * 5.6
	else:
		_phase = 0.0
	_sync_pose()
	if _icon_rect != null and _icon_rect.texture == null:
		queue_redraw()


func _sync_pose() -> void:
	var wave := 0.5 + 0.5 * sin(_phase * TAU) if pressing else 0.0
	modulate = Color(1.0, 1.0, 1.0, (0.78 + wave * 0.12) if pressing else 0.0)
	if _icon_rect != null:
		_icon_rect.flip_h = not push_rightward
		var dir := 1.0 if push_rightward else -1.0
		_icon_rect.position = Vector2(dir * wave * 11.0, 0.0)
		_icon_rect.pivot_offset = size * 0.5
		_icon_rect.scale = Vector2(1.0 - wave * 0.08, 1.0 + wave * 0.06)
	if _icon_rect == null or _icon_rect.texture == null:
		queue_redraw()


func _draw() -> void:
	if not pressing or (_icon_rect != null and _icon_rect.texture != null):
		return
	var wave := 0.5 + 0.5 * sin(_phase * TAU)
	var dir := 1.0 if push_rightward else -1.0
	var c := size * 0.5 + Vector2(dir * wave * 8.0, 0.0)
	draw_circle(c, 24.0, Color(0.98, 0.95, 0.88, 0.82))
