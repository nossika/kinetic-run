class_name FuseState
extends RefCounted

var context: PhysicsEventContext
var _remaining_s := 0.0
var _spent := false


func arm(ctx: PhysicsEventContext, delay_s: float) -> bool:
	if context != null or ctx == null:
		return false
	context = ctx.copy_context()
	_remaining_s = maxf(0.0, delay_s)
	return true


func advance(delta: float) -> bool:
	if context == null or _spent:
		return false
	_remaining_s -= maxf(0.0, delta)
	return _remaining_s <= 0.000001


func try_detonate() -> bool:
	if context == null or _spent:
		return false
	_spent = true
	return true
