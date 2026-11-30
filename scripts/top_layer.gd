class_name TopLayer
extends Node2D

# UI-in-world overlay drawn above the fog: placement hologram, drag box, move markers.

var bf: Node2D = null


func _draw() -> void:
	if bf == null or not bf.active:
		return
	BattlefieldRenderer.draw_top(bf, self)
