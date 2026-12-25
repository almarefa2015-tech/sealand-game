extends SceneTree
## CI smoke test: boots the main scene headless, builds every building,
## runs the economy, ships, storm, coup, save/load and bulldoze.

var fails := 0


func check(label: String, ok: bool) -> void:
	if ok:
		print("PASS ", label)
	else:
		print("FAIL ", label)
		fails += 1


func _initialize() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 3:
		await process_frame

	main._on_new_game()
	main.eco.coins = 100000.0
	# quests: only solar is unlocked at first, and a locked tool must be refused
	check("quest starts at 0", main.quests.index == 0 and not main.quests.is_unlocked("hotel"))
	main.sel_tool = "hotel"
	main._act(Vector2i(1, 1))
	check("locked building refused", main.cells[Vector2i(1, 1)]["type"] == "")
	check("platform starts empty", main.cells[Vector2i(0, 0)]["type"] == "")
	main.sel_tool = "cabin"
	main._act(Vector2i(0, 0))
	main._refresh_ui()
	check("cabin under construction", main.cells[Vector2i(0, 0)].has("done_at") and main.quests.index == 0)
	main._act(Vector2i(1, 1))
	check("only one cabin", main.cells[Vector2i(1, 1)]["type"] == "")
	var g0: int = main.eco.gems
	main.construction._speed_up(Vector2i(0, 0))
	check("speed-up costs gems", main.eco.gems < g0 and not main.cells[Vector2i(0, 0)].has("done_at"))
	main._refresh_ui()
	check("quest 1 completes", main.quests.index == 1 and main.quests.is_unlocked("solar"))
	check("time ladder", main.construction.duration("solar") == 120.0 and main.construction.duration("hotel") == 86400.0)
	main._act(Vector2i(1, 1))
	main.quests.unlock_all()
	main.eco.coins = 100000.0
	main.sel_tool = "bulldoze"
	main._act(Vector2i(1, 1))
	check("start playing", main.state == main.State.PLAYING)
	check("3x3 platform", main.cells.size() == 9)

	# expand with two docks, then fill every free cell with a different building
	main.sel_tool = "dock"
	main._act(Vector2i(2, 0))
	main._act(Vector2i(2, 1))
	check("docks added", main.cells.has(Vector2i(2, 0)) and main.cells.has(Vector2i(2, 1)))
	main._act(Vector2i(9, 9))
	check("far dock refused", not main.cells.has(Vector2i(9, 9)))

	var types := ["solar", "desal", "farm", "coop", "fish", "house", "fuel", "rest", "hotel", "guard"]
	var spots := [
		Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
		Vector2i(-1, 0), Vector2i(1, 0),
		Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
		Vector2i(2, 0), Vector2i(2, 1),
	]
	for i in types.size():
		main.sel_tool = types[i]
		main._act(spots[i])
		check("build " + types[i], main.cells[spots[i]]["type"] == types[i])
	for c in main.cells:
		if main.cells[c].has("done_at"):
			main.cells[c]["done_at"] = 1.0
	await process_frame
	await process_frame
	check("timers finish", main._counts().get("hotel", 0) == 1)

	# economy and events
	for i in 60:
		main._tick()
	check("economy ran", main.eco.ticks >= 60)
	main._spawn_ship("trade")
	main._spawn_ship("merc")
	check("ships spawned", main.ships.size() >= 2)
	main.storm_left = 5
	for i in 600:
		await process_frame
	main._storm_end()
	main._resolve_coup(main._counts())
	main.eco.coins = 100000.0

	# bulldoze
	main.sel_tool = "bulldoze"
	main._act(spots[0])
	check("bulldoze", main.cells[spots[0]]["type"] == "")

	# save and load round trip
	var coins_before: float = main.eco.coins
	var cells_before: int = main.cells.size()
	main._save()
	check("load save", main._load())
	check("loaded cells", main.cells.size() == cells_before)
	check("loaded coins", is_equal_approx(main.eco.coins, coins_before))

	# GLB auto-fit helper: bounds of a box scaled and moved inside a parent
	var holder := Node3D.new()
	holder.position = Vector3(5, 0, 0)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(10, 20, 5)
	mi.mesh = bm
	mi.scale = Vector3(2, 1, 1)
	holder.add_child(mi)
	var res: Array = [null]
	Factory._merge_aabb(holder, Transform3D.IDENTITY, res)
	var bb: AABB = res[0]
	check("glb bounds size", bb.size.is_equal_approx(Vector3(20, 20, 5)))
	check("glb bounds centre", (bb.position + bb.size * 0.5).is_equal_approx(Vector3(5, 0, 0)))
	check("no glb falls back", Factory.load_glb("does_not_exist", 3.0) == null)
	holder.free()

	# game over screen
	main.eco.pop = 0
	main._tick()
	check("game over", main.state == main.State.OVER)
	DirAccess.remove_absolute(main.SAVE_PATH)

	for i in 5:
		await process_frame
	print("SMOKE RESULT: ", "OK" if fails == 0 else "FAILED (%d)" % fails)
	quit(0 if fails == 0 else 1)
