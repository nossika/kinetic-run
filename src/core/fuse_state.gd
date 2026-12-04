class_name FuseState
extends RefCounted

var _context: PhysicsEventContext
var _remaining_s := 0.0
var _spent := false


func arm(ctx: PhysicsEventContext, delay_s: float) -> bool:
	if _context != null or ctx == null:
		return false
	_context = ctx.copy_context()
	_remaining_s = maxf(0.0, delay_s)
	return true


func advance(delta: float) -> bool:
	if _context == null or _spent:
		return false
	_remaining_s -= maxf(0.0, delta)
	return _remaining_s <= 0.000001


func try_detonate() -> bool:
	if _context == null or _spent:
		return false
	_spent = true
	return true


func armed_tick() -> int:
	return _context.physics_tick if _context != null else -1


func copy_origin() -> PhysicsEventContext:
	return _context.copy_context() if _context != null else null
