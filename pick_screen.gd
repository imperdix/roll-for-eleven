extends Control

@export var dices: Node3D
@export var buttons: Array[Button]

var options: Array = []


func _ready():
	visible = false
	dices.offer_ready.connect(show_options)
	for i in buttons.size():
		buttons[i].pressed.connect(choose.bind(i))


func show_options(new_options: Array):
	options = new_options
	for i in buttons.size():
		var b = buttons[i]
		b.visible = i < options.size()
		if b.visible:
			b.icon = options[i].icon
	visible = true


func choose(i: int):
	visible = false
	dices.pick_item(options[i])
