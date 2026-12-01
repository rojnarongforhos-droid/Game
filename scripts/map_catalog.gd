class_name MapCatalog
extends RefCounted

# Terrain codes in battlefield.terrain_grid:
# 0 = Ground (Biome Grass/Snow/Sand)
# 1 = Water / Glacial Lake / Oasis
# 2 = Armored Bridge / Ice Causeway
# 3 = Cliff / Boulder (solid)
# 4 = Forest / Tree Prop (solid)
# 5 = Lush Shoreline / Oasis Grass (walkable accent)

const MAPS: Array[Dictionary] = [
	{
		"id": 0,
		"name_th": "1. ลุ่มน้ำมรกต (Emerald River)",
		"desc": "สมรภูมิหญ้าเขียวขจี มีแม่น้ำตัดกลางพร้อมสะพานเหล็ก 2 แห่ง และเกาะเพชรม่วงตรงกลาง",
		"thumb": "res://assets/maps/map_0.png",
		"ground_a": Color(0.20, 0.37, 0.18),
		"ground_b": Color(0.23, 0.40, 0.21),
		"accent": Color(0.32, 0.46, 0.25),
		"water": Color(0.10, 0.35, 0.60),
		"bridge": Color(0.46, 0.43, 0.38),
		"shore": Color(0.60, 0.55, 0.38),
		"rock_sprite": "rock_cliff",
		"tree_sprite": "tree_pine"
	},
	{
		"id": 1,
		"name_th": "2. หิมะไซบีเรีย (Arctic Permafrost)",
		"desc": "ทุ่งน้ำแข็งขาวโพลน ทะเลสาบน้ำแข็งขวางกั้นทางเดิน มีช่องแคบยุทธศาสตร์และเหมืองแร่ขนาดใหญ่",
		"thumb": "res://assets/maps/map_1.png",
		"ground_a": Color(0.80, 0.87, 0.94),
		"ground_b": Color(0.85, 0.91, 0.97),
		"accent": Color(0.66, 0.78, 0.89),
		"water": Color(0.14, 0.44, 0.62),
		"bridge": Color(0.52, 0.57, 0.64),
		"shore": Color(0.66, 0.80, 0.90),
		"rock_sprite": "rock_ice",
		"tree_sprite": "tree_snow"
	},
	{
		"id": 2,
		"name_th": "3. โอเอซิสทะเลทราย (Desert Oasis)",
		"desc": "ทะเลทรายเปิดกว้างเหมาะกับการอ้อมตีด้วยรถถัง ชิงบ่อน้ำโอเอซิสและดงเพชรม่วงกลางแผนที่!",
		"thumb": "res://assets/maps/map_2.png",
		"ground_a": Color(0.76, 0.60, 0.34),
		"ground_b": Color(0.81, 0.65, 0.38),
		"accent": Color(0.26, 0.52, 0.24),
		"water": Color(0.11, 0.50, 0.56),
		"bridge": Color(0.58, 0.47, 0.32),
		"shore": Color(0.72, 0.58, 0.34),
		"rock_sprite": "rock_desert",
		"tree_sprite": "tree_palm"
	},
	{
		"id": 3,
		"name_th": "4. หุบเขาลาวา (Volcanic Rift)",
		"desc": "ที่ราบหินบะซอลต์ถูกแม่น้ำลาวา 2 สายผ่าแบ่ง มีสะพานเหล็กเยื้องกัน 4 จุด ที่ราบสูงกลางแผนที่เต็มไปด้วยเพชรม่วง!",
		"thumb": "res://assets/maps/map_3.png",
		"ground_a": Color(0.25, 0.22, 0.21),
		"ground_b": Color(0.30, 0.26, 0.24),
		"accent": Color(0.40, 0.33, 0.28),
		"water": Color(0.95, 0.36, 0.06),
		"bridge": Color(0.42, 0.42, 0.44),
		"shore": Color(0.16, 0.13, 0.12),
		"rock_sprite": "rock_basalt",
		"tree_sprite": "tree_dead",
		"lava": true
	}
]


static func get_map_def(map_idx: int) -> Dictionary:
	return MAPS[clampi(map_idx, 0, MAPS.size() - 1)]


static func build_map(bf: Node2D, map_idx: int, seed_val: int) -> void:
	var idx_clamped: int = clampi(map_idx, 0, MAPS.size() - 1)
	var mw: int = bf.MAP_W
	var mh: int = bf.MAP_H
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val + idx_clamped * 7919

	if idx_clamped == 0:
		_build_emerald_river(bf, mw, mh, rng)
	elif idx_clamped == 1:
		_build_arctic_permafrost(bf, mw, mh, rng)
	elif idx_clamped == 2:
		_build_desert_oasis(bf, mw, mh, rng)
	else:
		_build_volcanic_rift(bf, mw, mh, rng)

	# Ensure Team 1 (9,41) & Team 2 (40,9) base plateaus are 100% clear walkable ground
	_clear_spawn_zone(bf, Vector2i(9, 41), 6)
	_clear_spawn_zone(bf, Vector2i(40, 9), 6)


static func _clear_spawn_zone(bf: Node2D, center: Vector2i, radius: int) -> void:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var x: int = center.x + dx
			var y: int = center.y + dy
			if x >= 1 and y >= 1 and x < bf.MAP_W - 1 and y < bf.MAP_H - 1:
				if bf.terrain_grid[y * bf.MAP_W + x] in [1, 3, 4]:
					bf._set_terrain(x, y, 0)


static func _build_emerald_river(bf: Node2D, mw: int, mh: int, rng: RandomNumberGenerator) -> void:
	# Winding diagonal river with shoreline grass & 2 wide bridges + central Gem island
	for i in range(mw):
		for w in range(-2, 3):
			var rx: int = clampi(i + w, 0, mw - 1)
			var ry: int = clampi(i - w, 0, mh - 1)
			if abs(w) == 2:
				if bf.terrain_grid[ry * mw + rx] == 0:
					bf._set_terrain(rx, ry, 5) # Shoreline lush accent
			elif abs(i - 14) <= 2 or abs(i - 35) <= 2 or abs(i - 25) <= 4:
				if abs(i - 14) <= 2 or abs(i - 35) <= 2:
					bf._set_terrain(rx, ry, 2) # Bridge
				else:
					bf._set_terrain(rx, ry, 5) # Gem Island
			else:
				bf._set_terrain(rx, ry, 1) # Water

	# Symmetrical pine groves & rocky ridges
	for _k in range(18):
		var tx: int = rng.randi_range(3, 22)
		var ty: int = rng.randi_range(14, 46)
		if bf.terrain_grid[ty * mw + tx] == 0:
			var prop_t: int = 4 if rng.randf() < 0.68 else 3
			bf._set_terrain(tx, ty, prop_t)
			bf._set_terrain(mw - 1 - tx, mh - 1 - ty, prop_t)

	bf._paint_ore_patch(Vector2i(16, 42), 3, 560, 1)
	bf._paint_ore_patch(Vector2i(5, 33), 2, 520, 1)
	bf._paint_ore_patch(Vector2i(33, 7), 3, 560, 1)
	bf._paint_ore_patch(Vector2i(44, 16), 2, 520, 1)
	bf._paint_ore_patch(Vector2i(25, 25), 3, 650, 2)


static func _build_arctic_permafrost(bf: Node2D, mw: int, mh: int, rng: RandomNumberGenerator) -> void:
	# Cross-axis frozen chasm with 3 ice causeways (left flank, center gem bridge, right flank)
	for x in range(mw):
		for y in range(mh):
			var diag_sum: int = x + y
			if abs(diag_sum - (mw - 1)) <= 2:
				var on_pass: bool = (abs(x - 10) <= 2) or (abs(x - 25) <= 3) or (abs(x - 39) <= 2)
				bf._set_terrain(x, y, 2 if on_pass else 1)
			elif abs(diag_sum - (mw - 1)) == 3:
				bf._set_terrain(x, y, 5)

	# Snow pine clusters & icy granite cliffs
	for _k in range(22):
		var tx: int = rng.randi_range(3, 46)
		var ty: int = rng.randi_range(3, 46)
		if tx + ty < mw - 4 and bf.terrain_grid[ty * mw + tx] == 0:
			var prop_t: int = 3 if rng.randf() < 0.45 else 4
			bf._set_terrain(tx, ty, prop_t)
			bf._set_terrain(mw - 1 - tx, mh - 1 - ty, prop_t)

	# Extra-rich double Arctic ore & gem veins!
	bf._paint_ore_patch(Vector2i(16, 43), 3, 620, 1)
	bf._paint_ore_patch(Vector2i(6, 31), 3, 580, 1)
	bf._paint_ore_patch(Vector2i(33, 6), 3, 620, 1)
	bf._paint_ore_patch(Vector2i(43, 18), 3, 580, 1)
	bf._paint_ore_patch(Vector2i(25, 24), 3, 720, 2)
	bf._paint_ore_patch(Vector2i(10, 14), 2, 600, 2)
	bf._paint_ore_patch(Vector2i(39, 35), 2, 600, 2)


static func _build_desert_oasis(bf: Node2D, mw: int, mh: int, rng: RandomNumberGenerator) -> void:
	var center := Vector2(24.5, 24.5)
	for y in range(mh):
		for x in range(mw):
			var d: float = Vector2(x, y).distance_to(center)
			if d < 4.2:
				bf._set_terrain(x, y, 1) # Central Oasis Lake
			elif d < 7.8:
				bf._set_terrain(x, y, 5) # Lush green oasis ring

	# Palm trees around the oasis & sandstone mesa ridges along flanks
	var palm_spots := [
		Vector2i(19, 24), Vector2i(30, 25), Vector2i(24, 19), Vector2i(25, 30),
		Vector2i(20, 20), Vector2i(29, 29), Vector2i(20, 29), Vector2i(29, 20)
	]
	for ps in palm_spots:
		bf._set_terrain(ps.x, ps.y, 4)

	for _k in range(18):
		var rx: int = rng.randi_range(4, 22)
		var ry: int = rng.randi_range(6, 38)
		if Vector2(rx, ry).distance_to(center) > 9.5 and bf.terrain_grid[ry * mw + rx] == 0:
			var prop_t: int = 3 if rng.randf() < 0.72 else 4
			bf._set_terrain(rx, ry, prop_t)
			bf._set_terrain(mw - 1 - rx, mh - 1 - ry, prop_t)

	# Desert Gold Ore + Twin Oasis Purple Gem rings
	bf._paint_ore_patch(Vector2i(16, 41), 3, 580, 1)
	bf._paint_ore_patch(Vector2i(7, 32), 2, 540, 1)
	bf._paint_ore_patch(Vector2i(33, 8), 3, 580, 1)
	bf._paint_ore_patch(Vector2i(42, 17), 2, 540, 1)
	bf._paint_ore_patch(Vector2i(18, 25), 2, 700, 2)
	bf._paint_ore_patch(Vector2i(31, 24), 2, 700, 2)


static func _build_volcanic_rift(bf: Node2D, mw: int, mh: int, rng: RandomNumberGenerator) -> void:
	# Two lava rivers run parallel to the main diagonal (x - y = -9 and x - y = +9), walling off a
	# central gem plateau. Each river has 2 bridges, staggered so the shortest route is never straight.
	# The layout is point-symmetric: (x, y) -> (W-1-x, H-1-y) maps one river and its bridges onto the other.
	var bridges := {-9: [30, 74], 9: [24, 68]}   # river offset -> bridge positions along x + y
	for y in range(mh):
		for x in range(mw):
			var d: int = x - y
			var s: int = x + y
			for c in bridges.keys():
				var off: int = abs(d - int(c))
				if off <= 1:
					var on_bridge: bool = false
					for b in bridges[c]:
						if abs(s - int(b)) <= 2:
							on_bridge = true
					bf._set_terrain(x, y, 2 if on_bridge else 1)
				elif off == 2 and bf.terrain_grid[y * mw + x] == 0:
					bf._set_terrain(x, y, 5)   # scorched ash bank

	# Small crater lake in the middle of the plateau
	var center := Vector2(24.5, 24.5)
	for y in range(20, 30):
		for x in range(20, 30):
			var dd: float = Vector2(x, y).distance_to(center)
			if dd < 1.6:
				bf._set_terrain(x, y, 1)
			elif dd < 2.6 and bf.terrain_grid[y * mw + x] == 0:
				bf._set_terrain(x, y, 5)

	# Basalt boulders and dead trees, mirrored for fairness (kept off the rivers and base plateaus)
	for _k in range(110):
		var tx: int = rng.randi_range(2, 47)
		var ty: int = rng.randi_range(2, 47)
		if tx - ty >= -6 or bf.terrain_grid[ty * mw + tx] != 0:
			continue
		var prop_t: int = 3 if rng.randf() < 0.55 else 4
		bf._set_terrain(tx, ty, prop_t)
		bf._set_terrain(mw - 1 - tx, mh - 1 - ty, prop_t)
	for p in [Vector2i(17, 20), Vector2i(23, 28)]:
		bf._set_terrain(p.x, p.y, 3)
		bf._set_terrain(mw - 1 - p.x, mh - 1 - p.y, 3)

	# Gold near each base, a contested gold field by the first bridge, gems on the plateau
	bf._paint_ore_patch(Vector2i(16, 42), 3, 560, 1)
	bf._paint_ore_patch(Vector2i(5, 32), 2, 520, 1)
	bf._paint_ore_patch(Vector2i(33, 7), 3, 560, 1)
	bf._paint_ore_patch(Vector2i(44, 17), 2, 520, 1)
	bf._paint_ore_patch(Vector2i(8, 20), 2, 600, 1)
	bf._paint_ore_patch(Vector2i(41, 29), 2, 600, 1)
	bf._paint_ore_patch(Vector2i(20, 24), 2, 700, 2)
	bf._paint_ore_patch(Vector2i(29, 25), 2, 700, 2)
