extends SceneTree
## CI screenshots: builds a small city and captures day, dusk, night and storm views.

var out_dir := ""
var main


func snap(label: String) -> void:
	if main != null and main.toasts != null:
		for ch in main.toasts.get_children():
			ch.queue_free()
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(label + ".png"))
	print("shot ", label)


func set_time(tod: float) -> void:
	main.clock = (tod - main.START_TOD) * 150.0


func _initialize() -> void:
	out_dir = OS.get_environment("SHOTS_DIR")
	if out_dir == "":
		out_dir = "user://shots"
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.size = Vector2i(1280, 720)

	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 3:
		await process_frame
	await snap("0_menu")

	# first look at the guided start: quest panel and the pointing hand
	main._on_new_game()
	main.cam_yaw = 0.9
	main.cam_pitch = 0.5
	set_time(0.5)
	main.tutorial.slide_t = 3.0
	await snap("0a_tut_story")
	main.tutorial.visible = true
	main.tutorial._go("hello")
	main.tutorial._t = 99.0
	await snap("0a_tut_captain")
	main.tutorial._go("orbit")
	await snap("0a_tut_swipe")
	main.tutorial._go("done")
	await snap("0b_quest_start")

	main._on_new_game()
	main.quests.unlock_all()
	main.eco.coins = 100000.0
	main.sel_tool = "dock"
	main._act(Vector2i(2, 0))
	main._act(Vector2i(2, 1))
	main._act(Vector2i(-2, 0))
	var plan := {
		Vector2i(-1, -1): "solar", Vector2i(0, -1): "desal", Vector2i(1, -1): "farm",
		Vector2i(-1, 0): "coop", Vector2i(1, 0): "house", Vector2i(-1, 1): "fish",
		Vector2i(0, 1): "fuel", Vector2i(1, 1): "rest", Vector2i(2, 0): "hotel",
		Vector2i(2, 1): "guard", Vector2i(-2, 0): "solar",
	}
	for c in plan:
		main.sel_tool = plan[c]
		main._act(c)
	for c in main.cells:
		if main.cells[c].has("done_at"):
			main.cells[c]["done_at"] = 1.0
	for i in 3:
		await process_frame
	main._spawn_ship("trade")
	main.ships[0]["node"].position = Vector3(38, 0, 8)
	main.ships[0]["target"] = Vector3(38, 0, 8)
	main.sel_tool = "solar"

	main.cam_yaw = 0.9
	main.cam_pitch = 0.5
	set_time(0.5)
	await snap("1_day")

	main.cam_pitch = 0.22
	main.cam_dist = 46.0
	await snap("2_low_angle")

	main.cam_pitch = 0.6
	main.cam_dist = 34.0
	await snap("2b_close")

	main.cam_pitch = 0.5
	main.cam_dist = 62.0
	set_time(0.72)
	await snap("3_dusk")

	set_time(0.95)
	await snap("4_night")

	set_time(0.5)
	main.storm_left = 100
	main.storm_k = 1.0
	await snap("5_storm")

	# a building going up: floating card with timer and gem speed-up
	main.storm_left = 0
	main.storm_k = 0.0
	main.sel_tool = "bulldoze"
	main._act(Vector2i(1, 1))
	main.sel_tool = "hotel"
	main._act(Vector2i(1, 1))
	main.cam_pitch = 0.55
	main.cam_dist = 40.0
	await snap("6_construction")

	print("SHOTS DONE")
	quit(0)
# refresh screenshots of the current build
