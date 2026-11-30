class_name FlagIcon
extends Control

# Small stylised tricolour flag for a country (GameData.COUNTRIES[*]["flag"]).

var country: String = "usa":
	set(v):
		country = v
		queue_redraw()


func _draw() -> void:
	var def: Dictionary = GameData.COUNTRIES.get(country, GameData.COUNTRIES["usa"])
	var cols: Array = def["flag"]
	var h: float = size.y / float(cols.size())
	for i in range(cols.size()):
		draw_rect(Rect2(0, h * i, size.x, h + 0.5), cols[i], true)
	# Little emblem so flags read differently even with similar stripes
	var c: Vector2 = size * 0.5
	match country:
		"usa":
			draw_rect(Rect2(0, 0, size.x * 0.42, size.y * 0.55), Color(0.10, 0.18, 0.45), true)
			draw_circle(Vector2(size.x * 0.21, size.y * 0.27), size.y * 0.1, Color.WHITE)
		"korea":
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.96, 0.96, 0.96), true)
			draw_circle(c, size.y * 0.26, Color(0.80, 0.10, 0.18))
			draw_arc(c, size.y * 0.26, 0, PI, 12, Color(0.05, 0.25, 0.62), size.y * 0.24)
		"britain":
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.14, 0.49), true)
			draw_line(Vector2.ZERO, size, Color.WHITE, size.y * 0.22)
			draw_line(Vector2(0, size.y), Vector2(size.x, 0), Color.WHITE, size.y * 0.22)
			draw_rect(Rect2(0, c.y - size.y * 0.14, size.x, size.y * 0.28), Color.WHITE, true)
			draw_rect(Rect2(c.x - size.y * 0.14, 0, size.y * 0.28, size.y), Color.WHITE, true)
			draw_rect(Rect2(0, c.y - size.y * 0.08, size.x, size.y * 0.16), Color(0.78, 0.06, 0.18), true)
			draw_rect(Rect2(c.x - size.y * 0.08, 0, size.y * 0.16, size.y), Color(0.78, 0.06, 0.18), true)
		"iraq":
			draw_circle(c, size.y * 0.09, Color(0.0, 0.48, 0.24))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6), false, 1.0)
