class_name TerrainLayer
extends Node2D

# GPU-rendered isometric terrain.
# The node's transform is the isometric projection itself, so we draw the map as a
# single MAP_W x MAP_H rectangle in grid space and let a shader paint every pixel:
# noise-varied ground, soft shorelines, animated water, bridge decks and ore stains.

const SHADER_CODE := """
shader_type canvas_item;

uniform sampler2D terrain_n : filter_nearest;
uniform sampler2D terrain_l : filter_linear;
uniform sampler2D ore_l : filter_linear;
uniform vec2 map_size = vec2(50.0, 50.0);
uniform vec4 ground_a : source_color;
uniform vec4 ground_b : source_color;
uniform vec4 accent : source_color;
uniform vec4 water_col : source_color;
uniform vec4 bridge_col : source_color;
uniform vec4 shore_col : source_color;
uniform float snow = 0.0;
uniform float lava = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 4; i++) { v += a * vnoise(p); p = p * 2.03 + vec2(3.1, 1.7); a *= 0.5; }
	return v;
}

void fragment() {
	vec2 g = UV * map_size;
	ivec2 cell = clamp(ivec2(floor(g)), ivec2(0), ivec2(map_size) - ivec2(1));
	vec4 tn = texelFetch(terrain_n, cell, 0);
	// 5-tap blur of the coarse cell masks -> rounded, organic shorelines instead of stair-steps
	vec2 px = 0.7 / map_size;
	vec4 tl = texture(terrain_l, UV) * 0.28
		+ (texture(terrain_l, UV + vec2(px.x, 0.0)) + texture(terrain_l, UV - vec2(px.x, 0.0))
		+ texture(terrain_l, UV + vec2(0.0, px.y)) + texture(terrain_l, UV - vec2(0.0, px.y))) * 0.18;
	vec4 ore = texture(ore_l, UV);
	int ttype = int(tn.r * 255.0 / 25.0 + 0.5);

	float n1 = fbm(g * 0.28);
	float n2 = fbm(g * 1.35 + 7.0);
	float grain = hash(floor(g * 22.0));

	// Base biome ground with large & small scale variation
	vec3 col = mix(ground_a.rgb, ground_b.rgb, smoothstep(0.32, 0.68, n1));
	col *= 0.9 + 0.2 * n2;
	col += (grain - 0.5) * 0.04;
	// Little tufts / pebbles
	float tuft = step(0.93, hash(floor(g * 9.0) + 13.0));
	col = mix(col, col * (snow > 0.5 ? 1.06 : 0.82), tuft * 0.6);

	// Lush accent patches with organic noisy edges
	float acc = smoothstep(0.38, 0.62, tl.b + (n2 - 0.5) * 0.45);
	col = mix(col, accent.rgb * (0.88 + 0.24 * n1), acc);

	// Dirt under cliffs / trees, tinted ground under ore & gems
	col = mix(col, col * vec3(0.82, 0.78, 0.68), clamp(ore.b * 0.9, 0.0, 0.45));
	col = mix(col, col * vec3(1.05, 0.92, 0.62), clamp(ore.r * 1.3, 0.0, 0.55));
	col = mix(col, col * vec3(0.98, 0.78, 1.08), clamp(ore.g * 1.3, 0.0, 0.5));

	// Water with soft beaches, foam line and moving ripples
	float wm = tl.g + (n2 - 0.5) * 0.24;
	float shore = smoothstep(0.22, 0.42, wm);
	float water = smoothstep(0.44, 0.54, wm);
	col = mix(col, mix(col, shore_col.rgb, 0.75), shore * (1.0 - water));
	float depth = smoothstep(0.5, 1.0, tl.g);
	vec3 wc = mix(water_col.rgb * 1.25, water_col.rgb * 0.72, depth);
	float rip = sin(g.x * 2.6 + TIME * 1.4 + sin(g.y * 1.9 + TIME * 0.8) * 1.6) * 0.5 + 0.5;
	float rip2 = sin(g.y * 3.3 - TIME * 1.1 + sin(g.x * 2.2 - TIME * 0.6) * 1.3) * 0.5 + 0.5;
	if (lava > 0.5) {
		// Lava: slow glowing flow under a cracked dark crust
		float flow = fbm(g * 0.9 + vec2(TIME * 0.12, TIME * 0.07));
		float crust = smoothstep(0.52, 0.7, fbm(g * 2.2 - vec2(TIME * 0.05, 0.0)));
		wc = mix(water_col.rgb * (0.85 + 0.5 * flow), vec3(0.16, 0.08, 0.05), crust * 0.85);
		wc += vec3(1.0, 0.75, 0.25) * pow(rip * rip2, 3.0) * 0.35 * (1.0 - crust);
	} else {
		wc += vec3(0.10, 0.14, 0.16) * pow(rip * rip2, 5.0) * (0.5 + vnoise(g * 1.7 + TIME * 0.25));
	}
	float foam = smoothstep(0.44, 0.5, wm) - smoothstep(0.5, 0.62, wm);
	vec3 foam_col = lava > 0.5 ? vec3(1.0, 0.62, 0.16) : vec3(0.86, 0.95, 1.0);
	wc = mix(wc, foam_col, clamp(foam * (0.45 + 0.25 * sin(TIME * 2.2 + n1 * 14.0)), 0.0, 1.0));
	col = mix(col, wc, water);

	// Bridge deck (crisp per-cell planks with dark edges)
	if (ttype == 2) {
		vec2 f = fract(g);
		float plank = 0.9 + 0.1 * step(0.5, fract((g.x + g.y) * 2.0));
		vec3 deck = bridge_col.rgb * plank * (0.94 + 0.12 * n2);
		float edge = min(min(f.x, f.y), min(1.0 - f.x, 1.0 - f.y));
		deck *= 0.8 + 0.2 * smoothstep(0.0, 0.06, edge);
		col = deck;
	}

	// Soft vignette at the map border
	float e = min(min(g.x, g.y), min(map_size.x - g.x, map_size.y - g.y));
	col *= 0.62 + 0.38 * smoothstep(0.0, 2.2, e);

	COLOR = vec4(col, 1.0);
}
"""

var _mat: ShaderMaterial
var _ter_tex: ImageTexture
var _ore_tex: ImageTexture
var _map_w: int = 50
var _map_h: int = 50


func _init() -> void:
	transform = Transform2D(Vector2(IsoUtils.HALF_W, IsoUtils.HALF_H), Vector2(-IsoUtils.HALF_W, IsoUtils.HALF_H), Vector2.ZERO)
	var sh := Shader.new()
	sh.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	material = _mat
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func setup(bf: Node2D) -> void:
	_map_w = bf.MAP_W
	_map_h = bf.MAP_H
	var tb := PackedByteArray()
	tb.resize(_map_w * _map_h * 4)
	for i in range(_map_w * _map_h):
		var t: int = bf.terrain_grid[i]
		tb[i * 4] = t * 25
		tb[i * 4 + 1] = 255 if t in [1, 2] else 0
		tb[i * 4 + 2] = 255 if t == 5 else 0
		tb[i * 4 + 3] = 255
	var img := Image.create_from_data(_map_w, _map_h, false, Image.FORMAT_RGBA8, tb)
	_ter_tex = ImageTexture.create_from_image(img)
	_mat.set_shader_parameter("terrain_n", _ter_tex)
	_mat.set_shader_parameter("terrain_l", _ter_tex)
	_mat.set_shader_parameter("map_size", Vector2(_map_w, _map_h))

	var mdef: Dictionary = MapCatalog.get_map_def(bf.current_map_id)
	var ga: Color = mdef["ground_a"]
	_mat.set_shader_parameter("ground_a", ga)
	_mat.set_shader_parameter("ground_b", mdef["ground_b"])
	_mat.set_shader_parameter("accent", mdef["accent"])
	_mat.set_shader_parameter("water_col", mdef["water"])
	_mat.set_shader_parameter("bridge_col", mdef["bridge"])
	_mat.set_shader_parameter("shore_col", mdef.get("shore", ga.lerp(Color(0.74, 0.66, 0.46), 0.6)))
	_mat.set_shader_parameter("snow", 1.0 if ga.v > 0.85 else 0.0)
	_mat.set_shader_parameter("lava", 1.0 if mdef.get("lava", false) else 0.0)

	_ore_tex = null
	refresh_ore(bf)
	queue_redraw()


func refresh_ore(bf: Node2D) -> void:
	var ob := PackedByteArray()
	ob.resize(_map_w * _map_h * 4)
	for i in range(_map_w * _map_h):
		var amt: int = bf.ore_grid[i]
		var v: int = clampi(int(float(amt) / 650.0 * 255.0), 0, 255)
		var gem: bool = bf.ore_type_grid[i] == 2
		ob[i * 4] = 0 if gem else v
		ob[i * 4 + 1] = v if gem else 0
		ob[i * 4 + 2] = 255 if bf.terrain_grid[i] in [3, 4] else 0
		ob[i * 4 + 3] = 255
	var img := Image.create_from_data(_map_w, _map_h, false, Image.FORMAT_RGBA8, ob)
	if _ore_tex == null:
		_ore_tex = ImageTexture.create_from_image(img)
		_mat.set_shader_parameter("ore_l", _ore_tex)
	else:
		_ore_tex.update(img)


func _draw() -> void:
	var w: float = float(_map_w)
	var h: float = float(_map_h)
	draw_polygon(
		PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]),
		PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	)
