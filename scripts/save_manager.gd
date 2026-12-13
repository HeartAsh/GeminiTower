extends RefCounted

const SAVE_DIR_RES := "res://saves"
static var save_dir_override: String = ""

static func _get_save_dir() -> String:
	if not save_dir_override.is_empty():
		var override_dir := save_dir_override
		if override_dir.begins_with("res://") or override_dir.begins_with("user://"):
			override_dir = ProjectSettings.globalize_path(override_dir)
		DirAccess.make_dir_recursive_absolute(override_dir)
		return override_dir
	var local_dir := ProjectSettings.globalize_path(SAVE_DIR_RES)
	if DirAccess.make_dir_recursive_absolute(local_dir) == OK:
		return local_dir
	var user_dir := ProjectSettings.globalize_path("user://saves")
	DirAccess.make_dir_recursive_absolute(user_dir)
	return user_dir

static func _slot_path(slot_id: String) -> String:
	return _get_save_dir().path_join(slot_id + ".json")

static func save_slot(slot_id: String, state: Dictionary) -> bool:
	var data := state.duplicate(true)
	data["saved_at"] = Time.get_datetime_string_from_system(false, true)
	var json_str := JSON.stringify(data, "\t")
	var f := FileAccess.open(_slot_path(slot_id), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(json_str)
	f.close()
	return true

static func load_slot(slot_id: String) -> Dictionary:
	var path := _slot_path(slot_id)
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	return {}

static func has_slot(slot_id: String) -> bool:
	return FileAccess.file_exists(_slot_path(slot_id))

static func get_slot_summary(slot_id: String) -> String:
	var data := load_slot(slot_id)
	if data.is_empty():
		return "空存档位"
	var floor_name: String = str(data.get("floor_name", "1F"))
	var hp := int(data.get("hero_hp", 0))
	var max_hp := int(data.get("eff_max_hp", data.get("max_hp", 0)))
	var hp_str := "血%d/%d" % [hp, max_hp] if max_hp > 0 else "血%d" % hp
	var atk := int(data.get("eff_atk", data.get("base_atk", 0)))
	var def_val := int(data.get("eff_def", data.get("base_def", 0)))
	var crit_val := int(round(minf(75.0, float(data.get("eff_crit", 8)))))
	var saved_at: String = str(data.get("saved_at", ""))
	if saved_at.length() >= 19:
		saved_at = saved_at.substr(5, 14)
	return "%s | %s 攻%d 防%d 暴%d%% | %s" % [floor_name, hp_str, atk, def_val, crit_val, saved_at]
