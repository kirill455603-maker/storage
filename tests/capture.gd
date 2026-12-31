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
	await drag(view.center(view.Shift.INTAKE),view.center(5))
	await frames(24)
	await tap(view.ACTION)
	await frames(31)
	await drag(view.center(15),view.center(12))
	await drag(view.center(view.Shift.INTAKE),view.center(14))
	await tap(view.ACTION)
	await frames(29)
	for index in [6,11,12,13]:
		await drag(view.center(view.Shift.INTAKE),view.center(index))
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
	view.home = false
	view.choosing = false
	view.save_path = ""
	for n in [1,4,10,18,26,34]:
		view.campaign.cleared = n
		view.campaign.select(n)
		view.shift.expand_to(view.campaign.rank())
		view.queue_redraw()
		await RenderingServer.frame_post_draw
		var floor_image := root.get_texture().get_image()
		if floor_image.save_png("res://build/loading/floor-%03d.png" % (n+1)) != OK:
			quit(1)
			return
	await truck_frames()
	for event in [4,5]:
		view.start_game(event)
		view.queue_redraw()
		await RenderingServer.frame_post_draw
		var still := root.get_texture().get_image()
		if still.save_png("res://build/loading/event-%d.png" % event) != OK:
			quit(1)
			return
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


func truck_frames() -> void:
	for n in preload("res://game/packing.gd").INTRO:
		view.campaign.cleared = n
		view.campaign.select(n)
		view.shift.expand_to(view.campaign.rank())
		for j in 2:
			for k in 80:
				if not view.shift.selected.is_empty():
					break
				var step = view.shift.suggest()
				if step.is_empty() or not view.shift.move(step[0],step[1]):
					quit(1)
					return
			if j==0:
				view.campaign.send()
		view.open_truck()
		if not view.loadout.route_chosen:
			view.change_load(722)
		if not view.loadout.returned:
			view.change_load(701)
		view.change_load(701)
		for k in 3:
			view.change_load(710+view.loadout.solve(view.loadout.placed))
		view.queue_redraw()
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if img.save_png("res://build/loading/shift-%03d.png" % (n+1)) != OK:
			quit(1)
			return
		view.loading_truck = false
