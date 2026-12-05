extends Control
class_name TintinDodgeProjectile

## Objeto que Tintín lanza desde la chimenea. Se dibuja con formas simples para
## mantener el estilo pixel-art y se mueve en línea recta hacia la posición del
## jugador con una pequeña dispersión.

enum Kind {
	BOOK,
	PLATE,
	APPLE,
}

const OBJECT_SIZE := Vector2(18.0, 18.0)

var kind: Kind = Kind.BOOK
var velocity := Vector2.ZERO
var spin := 0.0

var _angle := 0.0


func setup(
	kind_value: Kind,
	start_center: Vector2,
	velocity_value: Vector2,
	spin_value: float
) -> void:
	kind = kind_value
	velocity = velocity_value
	spin = spin_value
	size = OBJECT_SIZE
	custom_minimum_size = OBJECT_SIZE
	pivot_offset = OBJECT_SIZE * 0.5
	position = start_center - OBJECT_SIZE * 0.5
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_angle = 0.0
	queue_redraw()


func advance(delta: float) -> void:
	position += velocity * delta
	_angle += spin * delta
	rotation = _angle
	queue_redraw()


func get_hit_rect() -> Rect2:
	return Rect2(global_position, OBJECT_SIZE)


func _draw() -> void:
	var center := OBJECT_SIZE * 0.5
	match kind:
		Kind.BOOK:
			draw_rect(
				Rect2(center - Vector2(7.0, 5.0), Vector2(14.0, 10.0)),
				Color("#7a3428")
			)
			draw_rect(
				Rect2(center - Vector2(6.0, 4.0), Vector2(12.0, 8.0)),
				Color("#e8d9b8")
			)
			draw_line(
				center - Vector2(2.0, 4.0),
				center - Vector2(2.0, 4.0) + Vector2(0.0, 8.0),
				Color("#b9a883"),
				1.0
			)
			draw_line(
				center + Vector2(2.0, -4.0),
				center + Vector2(2.0, 4.0),
				Color("#b9a883"),
				1.0
			)
		Kind.PLATE:
			draw_circle(center, 7.5, Color("#cfd8dd"))
			draw_arc(center, 7.5, 0.0, TAU, 24, Color("#7f99a8"), 1.5, false)
			draw_circle(center, 4.5, Color("#aebfc9"))
		Kind.APPLE:
			draw_circle(center, 7.0, Color("#c0352f"))
			draw_circle(center - Vector2(2.5, 2.0), 2.2, Color("#e06a5a"))
			draw_line(
				center + Vector2(0.0, -6.0),
				center + Vector2(2.5, -10.0),
				Color("#6b4a2a"),
				2.0
			)
			draw_circle(center + Vector2(4.0, -9.0), 2.5, Color("#4f8a3d"))
