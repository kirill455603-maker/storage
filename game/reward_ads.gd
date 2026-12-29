extends RefCounted

# Contract for a future Android plugin. No networking or ad SDK in this build.
signal earned
signal changed

var provider: Object
var pending := 0
var sequence := 0


func attach(plugin: Object) -> bool:
	if provider != null or plugin == null:
		return false
	if not plugin.has_method("is_ready") or not plugin.has_method("show_rewarded"):
		return false
	for event in ["rewarded", "closed", "availability_changed"]:
		if not plugin.has_signal(event):
			return false
	provider = plugin
	provider.connect("rewarded", _reward)
	provider.connect("closed", _close)
	provider.connect("availability_changed", changed.emit)
	return true


func available() -> bool:
	return is_instance_valid(provider) and pending == 0 and provider.call("is_ready")


func request() -> bool:
	if not available():
		return false
	sequence += 1
	pending = sequence
	provider.call("show_rewarded", pending)
	changed.emit()
	return true


func _reward(id: int) -> void:
	if id == pending and id != 0:
		pending = 0
		earned.emit()
		changed.emit()


func _close(id: int) -> void:
	if id == pending and id != 0:
		pending = 0
		changed.emit()
