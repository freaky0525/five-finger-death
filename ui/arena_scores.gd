class_name ArenaScores

const SAVE_PATH := "user://arena_scores.cfg"
const MAX_ENTRIES := 10


static func format_time(seconds: float) -> String:
	var total_ms := maxi(0, int(floor(seconds * 1000.0)))
	var minutes := total_ms / 60000
	var secs := (total_ms % 60000) / 1000
	var ms := total_ms % 1000
	return "%d:%02d.%03d" % [minutes, secs, ms]


static func time_to_ms(seconds: float) -> int:
	return maxi(0, int(floor(seconds * 1000.0)))


static func load_scores() -> Array[Dictionary]:
	var scores: Array[Dictionary] = []
	if not FileAccess.file_exists(SAVE_PATH):
		return scores
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return scores
	var count := int(cfg.get_value("meta", "count", 0))
	for i in count:
		var section := "score_%d" % i
		var name := str(cfg.get_value(section, "name", "???")).to_upper()
		var time_ms := int(cfg.get_value(section, "time_ms", 0))
		if name.is_empty():
			name = "???"
		scores.append({"name": name.substr(0, 3), "time_ms": maxi(0, time_ms)})
	scores.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.time_ms) > int(b.time_ms)
	)
	if scores.size() > MAX_ENTRIES:
		scores.resize(MAX_ENTRIES)
	return scores


static func qualifies(time_ms: int) -> bool:
	var scores := load_scores()
	if scores.size() < MAX_ENTRIES:
		return time_ms > 0
	return time_ms > int(scores[scores.size() - 1].time_ms)


static func submit(player_name: String, time_ms: int) -> int:
	var cleaned := _clean_name(player_name)
	var scores := load_scores()
	scores.append({"name": cleaned, "time_ms": maxi(0, time_ms)})
	scores.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.time_ms) > int(b.time_ms)
	)
	if scores.size() > MAX_ENTRIES:
		scores.resize(MAX_ENTRIES)
	_save_scores(scores)
	for i in scores.size():
		if int(scores[i].time_ms) == time_ms and str(scores[i].name) == cleaned:
			return i + 1
	return -1


static func _clean_name(player_name: String) -> String:
	var raw := player_name.to_upper()
	var out := ""
	for i in mini(3, raw.length()):
		var ch := raw[i]
		if (ch >= "A" and ch <= "Z") or ch == " ":
			out += ch
		else:
			out += "A"
	while out.length() < 3:
		out += "A"
	return out


static func _save_scores(scores: Array[Dictionary]) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "count", scores.size())
	for i in scores.size():
		var section := "score_%d" % i
		cfg.set_value(section, "name", str(scores[i].name))
		cfg.set_value(section, "time_ms", int(scores[i].time_ms))
	cfg.save(SAVE_PATH)
