extends Control

## Fondo pixel-art del interior de la chimenea. Se dibuja en coordenadas de
## pantalla (480x270) para que el minijuego mantenga el mismo estilo que el
## duelo musical.

const BRICK_COLORS: Array[Color] = [
	Color("#3a2622"),
	Color("#422c27"),
	Color("#34211e"),
]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	queue_redraw()


func _draw() -> void:
	var view := size
	if view.x <= 0.0 or view.y <= 0.0:
		view = Vector2(480.0, 270.0)

	draw_rect(Rect2(Vector2.ZERO, view), Color("#1b1211"))

	var brick_width := 40.0
	var brick_height := 18.0
	var mortar := 2.0
	var row := 0
	var y := 0.0
	while y < view.y - 64.0:
		var offset := brick_width * 0.5 if row % 2 == 1 else 0.0
		var x := -offset
		var column := 0
		while x < view.x:
			var color := BRICK_COLORS[(row + column) % BRICK_COLORS.size()]
			draw_rect(
				Rect2(
					x + mortar,
					y + mortar,
					brick_width - mortar * 2.0,
					brick_height - mortar * 2.0
				),
				color
			)
			x += brick_width
			column += 1
		y += brick_height
		row += 1

	# Boca de la chimenea detrás de Tintín.
	draw_rect(Rect2(188.0, 0.0, 104.0, 104.0), Color("#0d0908"))
	draw_rect(Rect2(196.0, 0.0, 88.0, 96.0), Color("#15100e"))
	draw_rect(Rect2(188.0, 96.0, 104.0, 10.0), Color("#5a3a2c"))
	draw_line(Vector2(240.0, 0.0), Vector2(240.0, 38.0), Color("#2a2a2a"), 2.0)
	draw_circle(Vector2(240.0, 42.0), 5.0, Color("#3d3d3d"))

	# Suelo de madera.
	var floor_y := view.y - 64.0
	draw_rect(Rect2(0.0, floor_y, view.x, 64.0), Color("#4a3123"))
	var plank_y := floor_y
	while plank_y < view.y:
		draw_line(Vector2(0.0, plank_y), Vector2(view.x, plank_y), Color("#2f1e16"), 2.0)
		plank_y += 16.0
	var plank_x := 0.0
	while plank_x < view.x:
		draw_line(Vector2(plank_x, floor_y), Vector2(plank_x, view.y), Color("#3b261b"), 1.0)
		plank_x += 48.0

	# Alfombra bajo el jugador.
	draw_rect(Rect2(120.0, view.y - 54.0, 240.0, 40.0), Color("#6b2b2b"))
	draw_rect(Rect2(126.0, view.y - 48.0, 228.0, 28.0), Color("#7d3434"))
	draw_rect(Rect2(132.0, view.y - 42.0, 216.0, 16.0), Color("#8f3c3c"))
