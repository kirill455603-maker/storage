extends SceneTree

var view
var frame := 0


func _initialize() -> void:
	call_deferred("record")


func record() -> void:
	root.size = Vector2i(720,1280)
	view = preload("res://game/main.tscn").instantiate()
	view.save_path = "user://capture-%d.json" % Time.get_ticks_usec()
	root.add_child(view)
	await process_frame
	await frames(36)
	await drag(view.center(20),view.center(5))
	await frames(24)
	await tap(view.ACTION)
	await frames(31)
	await drag(view.center(15),view.center(12))
	await drag(view.center(20),view.center(14))
	await tap(view.ACTION)
	await frames(29)
	for index in [6,11,12,13]:
		await drag(view.center(20),view.center(index))
	await tap(view.ACTION)
	await frames(48)
	await tap(view.PORTRAIT)
	await tap(view.PET)
	await frames(45)
	await tap(view.BACK)
	for i in 2:
		while view.shift.selected.is_empty():
			var hint = view.shift.suggest()
			assert(not hint.is_empty())
			view.shift.move(hint[0],hint[1])
		view._activate(view.Action.SEND)
	await frames(82)
	await tap(view.VISIT)
	await frames(42)
	await tap(view.HOME_DOOR)
	await tap(view.category(3))
	await frames(54)
	print("Recorded ",frame," frames")
	quit()


func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		assert(img.get_size()==Vector2i(720,1280))
		var err := img.save_jpg("res://build/frames/%04d.jpg" % frame,0.96)
		if err != OK:
			quit(1)
			return
		frame += 1


func tap(r: Rect2) -> void:
	view._press(0,r.get_center(),true,false)
	await frames(3)
	view._press(0,r.get_center(),false,false)
	await frames(3)


func drag(a: Vector2,b: Vector2) -> void:
	view._press(0,a,true,false)
	for i in 13:
		view._drag(a.lerp(b,smoothstep(0,12,i)))
		await frames(1)
	view._press(0,b,false,false)
	await frames(6)
