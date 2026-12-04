extends SceneTree

var _fixture: Node3D
var _output: FileAccess
var _seed := 1001
var _shape := "all"
var _entry_speed := 12.0
var _entry_offset := 0.0
var _case := "encounter"
var _build_ids: Array[String] = []
var _output_path := "res://build/balance/chain-encounter.jsonl"
var _visible := false
var _selected_case := 0
var _written := false
var _keys: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not _parse_args():
		quit(2)
		return
	var path := ProjectSettings.globalize_path(_output_path) if _output_path.begins_with("res://") or _output_path.begins_with("user://") else _output_path
	var directory := path.get_base_dir()
	if not directory.is_empty():
		DirAccess.make_dir_recursive_absolute(directory)
	_output = FileAccess.open(path, FileAccess.WRITE)
	if _output == null:
		printerr("Cannot open probe output: ", path)
		quit(1)
		return
	_fixture = GeneratedForkFixture.new() if _case == "generated_fork" else ChainRunFixture.new()
	_fixture.entry_offset = _entry_offset
	_fixture.manual_input = _visible
	root.add_child(_fixture)
	if _visible:
		_shape = "sphere" if _shape == "all" else _shape
		_reset_visible()
		process_frame.connect(_visible_frame)
		return
	var shapes := ChainRunFixture.SHAPES if _shape == "all" else [_shape]
	var samples := 0
	for shape in shapes:
		for case_id in _cases():
			# Build every run from the same boundary, including the first run.
			await physics_frame
			_fixture.setup_case(case_id, _seed, shape, _build_ids, _entry_speed)
			while not _fixture.is_finished():
				await physics_frame
			_store_result()
			samples += 1
	print("CHAIN PROBE: %d samples written to %s" % [samples, path])
	_output.close()
	_fixture.queue_free()
	await process_frame
	quit()


func _parse_args() -> bool:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.split("=", true, 1)
		if parts.size() != 2:
			printerr("Expected --name=value: ", arg)
			return false
		match parts[0]:
			"--case": _case = parts[1]
			"--seed":
				if not parts[1].is_valid_int():
					return _invalid(arg)
				_seed = int(parts[1])
			"--shape": _shape = parts[1]
			"--entry-speed":
				if not parts[1].is_valid_float():
					return _invalid(arg)
				_entry_speed = float(parts[1])
			"--entry-offset":
				if not parts[1].is_valid_float():
					return _invalid(arg)
				_entry_offset = float(parts[1])
			"--output": _output_path = parts[1]
			"--build": _build_ids.assign(parts[1].split(",", false))
			"--visible":
				if parts[1] not in ["true", "false"]:
					return _invalid(arg)
				_visible = parts[1] == "true"
			_: return _invalid(arg)
	if _case not in ["encounter", "fork", "generated_fork"] or (_shape != "all" and _shape not in ChainRunFixture.SHAPES) \
			or not is_finite(_entry_speed) or _entry_speed <= 0.0 or _entry_speed > BalanceConfig.MAX_SPEED \
			or not is_finite(_entry_offset) or absf(_entry_offset) >= 4.5:
		return _invalid("case, shape, entry speed, or entry offset")
	if _visible and DisplayServer.get_name() == "headless":
		return _invalid("--visible=true requires a display")
	var catalog := UpgradeCatalog.new()
	for id in _build_ids:
		if catalog.get_upgrade(id) == null:
			return _invalid("unknown upgrade: " + id)
	return true


func _invalid(argument: String) -> bool:
	printerr("Invalid probe input: ", argument)
	return false


func _store_result() -> void:
	var result: Dictionary = _fixture.sample_result()
	_output.store_line(JSON.stringify(result))
	_output.flush()
	print("CHAIN %s %s %s elapsed=%.3f exit=%s targets=%d falls=%d" % [result.shape, result.case_id, result.status,
		result.elapsed_s, str(result.exit_speed), result.unique_chain_targets, result.falls])


func _reset_visible() -> void:
	_written = false
	_fixture.setup_case(_cases()[_selected_case], _seed, _shape, _build_ids, _entry_speed)


func _cases() -> Array:
	if _case == "generated_fork":
		return GeneratedForkFixture.CASES
	return ChainRunFixture.FORK_CASES if _case == "fork" else ChainRunFixture.CASES


func _visible_frame() -> void:
	if not _written and _fixture.is_finished():
		_store_result()
		_written = true
	if _pressed(KEY_R):
		_reset_visible()
	if _pressed(KEY_TAB):
		_selected_case = (_selected_case + 1) % _cases().size()
		_reset_visible()
	if _pressed(KEY_ESCAPE):
		_output.close()
		quit()


func _pressed(key: Key) -> bool:
	var now := Input.is_physical_key_pressed(key)
	var first := now and not bool(_keys.get(key, false))
	_keys[key] = now
	return first
