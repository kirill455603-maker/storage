extends SceneTree

# Derive Android gestures from the same floor geometry and order rules as
# the game. Validate them through the touch handler before running ADB.
func _initialize() -> void:
	call_deferred("record")


func record() -> void:
	var view = preload("res://game/main.tscn").instantiate()
	view.save_path = ""
	root.add_child(view)
	view.campaign.trained = true
	for level in [1,2]:
		view.campaign.cleared = level
		view.campaign.select(level)
		view.shift.expand_to(view.campaign.rank())
		if level == 1:
			view.shift.move(view.Shift.INTAKE,view.Shift.RESERVE)
		for j in (5 if level == 1 else 2):
			var gestures := []
			for k in 100:
				if not view.shift.selected.is_empty():
					break
				var step = view.shift.suggest()
				if step.is_empty():
					quit(1)
					return
				var a: Vector2 = view.center(step[0])
				var b: Vector2 = view.center(step[1])
				view._press(0,a,true,false)
				view._drag(b)
				view._press(0,b,false,false)
				gestures.append([roundi(a.x),roundi(a.y),roundi(b.x),roundi(b.y)])
			if not view.campaign.send():
				quit(1)
				return
			print("GESTURES ", JSON.stringify(gestures))
	view.free()
	await create_timer(0.5).timeout
	quit()
