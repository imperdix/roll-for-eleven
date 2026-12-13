extends Control

@export var dices: Node3D
@export var title_label: RichTextLabel
@export var stats_label: Label
@export var again_button: Button
@export var delay := 1.2


func _ready():
	visible = false
	dices.game_won.connect(show_end.bind(true))
	dices.game_lost.connect(show_end.bind(false))
	again_button.pressed.connect(play_again)


func show_end(won: bool):
	await get_tree().create_timer(delay).timeout

	if won:
		title_label.text = "[center][wave amp=30.0 freq=4.0][rainbow freq=0.3 sat=0.8 val=1.0]YOU WIN[/rainbow][/wave][/center]"
	else:
		title_label.text = "[center][shake rate=20.0 level=8][color=#ff5555]GAME OVER[/color][/shake][/center]"

	stats_label.text = "Round %d / %d\nTotal score: %d" % [dices.round_index + 1, dices.targets.size(), dices.total_score]
	visible = true


func play_again():
	visible = false
	dices.restart()
