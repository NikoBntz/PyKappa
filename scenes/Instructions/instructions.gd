extends Control

@onready var cards: Array[Control] = [
	$MainVBox/CardsRow/Card1,
	$MainVBox/CardsRow/Card2,
	$MainVBox/CardsRow/Card3,
	$MainVBox/CardsRow/Card4,
]

@onready var prev_button: Button = $PrevButton
@onready var next_button: Button = $NextButton
@onready var back_button: Button = $BackButton
@onready var page_label: Label = $MainVBox/PageLabel

const CARDS_PER_PAGE := 2
var current_page := 0 # 0 = tarjetas 1 y 2 | 1 = tarjetas 3 y 4

func _ready() -> void:
	prev_button.pressed.connect(_on_prev_pressed)
	next_button.pressed.connect(_on_next_pressed)
	back_button.pressed.connect(_on_back_pressed)
	_update_page()

func _update_page() -> void:
	var total_pages := ceili(float(cards.size()) / CARDS_PER_PAGE)
	current_page = clampi(current_page, 0, max(total_pages - 1, 0))

	var start_idx := current_page * CARDS_PER_PAGE
	var end_idx := mini(start_idx + CARDS_PER_PAGE, cards.size())

	for i in range(cards.size()):
		cards[i].visible = (i >= start_idx and i < end_idx)

	prev_button.disabled = (current_page == 0)
	next_button.disabled = (current_page >= total_pages - 1)

	if page_label != null:
		page_label.text = "%d / %d" % [current_page + 1, total_pages]

func _on_prev_pressed() -> void:
	current_page -= 1
	_update_page()

func _on_next_pressed() -> void:
	current_page += 1
	_update_page()

func _on_back_pressed() -> void:
	MusicManager.play_click_sfx()
	var error := get_tree().change_scene_to_file("res://scenes/MainMenu/MainMenu.tscn")
	if error != OK:
		push_error("Could not return to the main menu. Error code: %s" % error)
