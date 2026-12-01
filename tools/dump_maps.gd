extends SceneTree
# Dump every map's terrain + ore grid to tools/maps/map_<id>.json (used by the Blender map diorama renderer).
# Run:  godot --headless --script res://tools/dump_maps.gd

class FakeField extends Node2D:
	var MAP_W: int = 50
	var MAP_H: int = 50
	var terrain_grid: PackedInt32Array
	var ore_grid: PackedInt32Array
	var ore_type_grid: PackedInt32Array

	func _init() -> void:
		terrain_grid.resize(MAP_W * MAP_H)
		ore_grid.resize(MAP_W * MAP_H)
		ore_type_grid.resize(MAP_W * MAP_H)

	func _set_terrain(x: int, y: int, t: int) -> void:
		if x < 0 or y < 0 or x >= MAP_W or y >= MAP_H:
			return
		terrain_grid[y * MAP_W + x] = t

	func _paint_ore_patch(center: Vector2i, rad: int, amount: int, o_type: int) -> void:
		for dy in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if dx * dx + dy * dy > rad * rad + 1:
					continue
				var cx: int = center.x + dx
				var cy: int = center.y + dy
				if cx >= 1 and cy >= 1 and cx < MAP_W - 1 and cy < MAP_H - 1:
					var idx: int = cy * MAP_W + cx
					if terrain_grid[idx] in [0, 5]:
						ore_grid[idx] = amount
						ore_type_grid[idx] = o_type


func _init() -> void:
	var dir := ProjectSettings.globalize_path("res://tools/maps")
	DirAccess.make_dir_recursive_absolute(dir)
	for i in range(MapCatalog.MAPS.size()):
		var f := FakeField.new()
		MapCatalog.build_map(f, i, 12345)
		var mdef: Dictionary = MapCatalog.MAPS[i]
		var out := {
			"id": i, "w": f.MAP_W, "h": f.MAP_H,
			"terrain": Array(f.terrain_grid), "ore": Array(f.ore_grid), "ore_type": Array(f.ore_type_grid),
			"colors": {}, "spawns": [[9, 41], [40, 9]],
		}
		for k in ["ground_a", "ground_b", "accent", "water", "bridge", "shore"]:
			var c: Color = mdef[k]
			out["colors"][k] = [c.r, c.g, c.b]
		out["rock"] = mdef["rock_sprite"]
		out["tree"] = mdef["tree_sprite"]
		out["lava"] = mdef.get("lava", false)
		var fa := FileAccess.open(dir + "/map_%d.json" % i, FileAccess.WRITE)
		fa.store_string(JSON.stringify(out))
		fa.close()
		f.free()
		print("dumped map ", i)
	quit()
