class_name FogLayer
extends Node2D

# Soft RA2-style shroud drawn above all ground entities.
# fog_grid values (0 unexplored / 1 explored / 2 visible) are eased over time and
# uploaded to a tiny texture sampled with linear filtering, giving smooth fading edges.

const SHADER_CODE := """
shader_type canvas_item;
uniform sampler2D fog_l : filter_linear;
uniform vec2 map_size = vec2(50.0, 50.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec2 g = UV * map_size;
	float f = texture(fog_l, UV).r;
	float n = vnoise(g * 0.9 + vec2(TIME * 0.12, TIME * 0.07)) - 0.5;
	float unexp = 1.0 - smoothstep(0.12, 0.42, f + n * 0.1);
	float expl = (1.0 - smoothstep(0.62, 0.92, f + n * 0.08)) * 0.48;
	float a = max(unexp, expl);
	COLOR = vec4(0.015, 0.02, 0.035, a);
}
"""

var _mat: ShaderMaterial
var _tex: ImageTexture
var _vals := PackedFloat32Array()
var _bytes := PackedByteArray()
var _map_w: int = 50
var _map_h: int = 50
var _upload_t: float = 0.0


func _init() -> void:
	transform = Transform2D(Vector2(IsoUtils.HALF_W, IsoUtils.HALF_H), Vector2(-IsoUtils.HALF_W, IsoUtils.HALF_H), Vector2.ZERO)
	var sh := Shader.new()
	sh.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	material = _mat


func setup(bf: Node2D) -> void:
	_map_w = bf.MAP_W
	_map_h = bf.MAP_H
	var n: int = _map_w * _map_h
	_vals.resize(n)
	_bytes.resize(n)
	for i in range(n):
		_vals[i] = float(bf.fog_grid[i]) * 0.5
		_bytes[i] = int(_vals[i] * 255.0)
	var img := Image.create_from_data(_map_w, _map_h, false, Image.FORMAT_L8, _bytes)
	_tex = ImageTexture.create_from_image(img)
	_mat.set_shader_parameter("fog_l", _tex)
	_mat.set_shader_parameter("map_size", Vector2(_map_w, _map_h))
	queue_redraw()


func tick(bf: Node2D, delta: float) -> void:
	if _tex == null:
		return
	_upload_t -= delta
	if _upload_t > 0.0:
		return
	var step: float = 1.0 / 30.0 - _upload_t
	_upload_t = 1.0 / 30.0
	var k: float = minf(1.0, step * 5.0)
	var fg: PackedInt32Array = bf.fog_grid
	for i in range(_vals.size()):
		var target: float = float(fg[i]) * 0.5
		var v: float = _vals[i]
		if v != target:
			v += (target - v) * k
			if absf(target - v) < 0.01:
				v = target
			_vals[i] = v
			_bytes[i] = int(v * 255.0)
	_tex.update(Image.create_from_data(_map_w, _map_h, false, Image.FORMAT_L8, _bytes))


func _draw() -> void:
	var w: float = float(_map_w)
	var h: float = float(_map_h)
	draw_polygon(
		PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]),
		PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	)
