extends Control

@export var dices: Node3D
@export var start_button: Button
@export var god_check: CheckButton


func _ready():
	start_button.pressed.connect(start_game)


func start_game():
	dices.god_mode = god_check.button_pressed
	visible = false
	dices.begin_game()
