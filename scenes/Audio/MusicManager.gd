extends Node

@onready var music_player: AudioStreamPlayer = $MusicPlayer
@onready var click_sfx: AudioStreamPlayer = $ClickSFX

func _ready() -> void:
	var bus_idx := AudioServer.get_bus_index("Music")
	if bus_idx != -1:
		music_player.bus = "Music"

	if music_player.stream != null and not music_player.playing:
		music_player.play()

func play_music(stream: AudioStream, volume_db: float = 0.0, force_restart: bool = false) -> void:
	if stream == null:
		return

	if music_player.stream == stream and music_player.playing and not force_restart:
		music_player.volume_db = volume_db
		return

	music_player.stream = stream
	music_player.volume_db = volume_db
	music_player.play()

func stop_music() -> void:
	music_player.stop()


func resume_music() -> void:
	if music_player.stream == null or music_player.playing:
		return

	music_player.volume_db = 0.0
	music_player.play()


func fade_out_music(duration: float = 1.5) -> void:
	if not music_player.playing:
		return

	var tween := create_tween()
	tween.tween_property(music_player, "volume_db", -60.0, duration)
	await tween.finished
	music_player.stop()
	music_player.volume_db = 0.0


func play_click_sfx() -> void:
	click_sfx.play()


func set_music_volume(volume_db: float) -> void:
	music_player.volume_db = volume_db
