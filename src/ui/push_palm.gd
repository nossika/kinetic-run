class_name PushPalm
extends Control

var pressing := false
var from_left := true
var _phase := 0.0

func _ready() -> void:
	custom_minimum_size = Vector2(96, 120)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_phase += delta * (4.0 if pressing else 0.0)
	queue_redraw()

func _draw() -> void:
	var nudge := sin(_phase) * 8.0 if pressing else 0.0
	var width := size.x if size.x > 1.0 else custom_minimum_size.x
	var origin := Vector2(18.0 + nudge if from_left else width - 18.0 - nudge, 28.0)
	draw_circle(origin, 28.0, Color(0.96, 0.90, 0.78, 0.38 if pressing else 0.0))
	for finger in range(4):
		var tip := origin + Vector2(-18.0 if from_left else 18.0, -30.0 + finger * 14.0)
		draw_line(origin, tip, Color(0.96, 0.90, 0.78, 0.34 if pressing else 0.0), 8.0)
