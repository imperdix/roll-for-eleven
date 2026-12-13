extends Camera3D

@export var dices: Node3D
@export var flash_rect: ColorRect
@export var hit_shake := 0.3
@export var fail_shake := 0.3
@export var success_shake := 0.6
@export var cranked_shake := 1.5
@export var over_cranked_shake := 3.0
@export var max_shake := 4.0
@export var shake_decay := 5.0
@export var slowmo_scale := 0.25
@export var slowmo_time := 0.15
@export var fov_punch := 8.0

var shake_power := 0.0
var base_rotation := Vector3.ZERO
var base_fov := 75.0


func _ready():
	base_rotation = rotation_degrees
	base_fov = fov
	if flash_rect != null:
		flash_rect.modulate.a = 0.0
	dices.die_hit.connect(add_shake.bind(hit_shake))
	dices.roll_scored.connect(on_scored)


func _process(delta):
	shake_power = move_toward(shake_power, 0.0, delta * shake_decay)
	rotation_degrees = base_rotation + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-0.5, 0.5)) * shake_power


func add_shake(amount: float):
	shake_power = minf(shake_power + amount, max_shake)


func on_scored(result: Dictionary):
	match result.label:
		"FAIL":
			add_shake(fail_shake)
		"SUCCESS":
			add_shake(success_shake)
		"CRANKED":
			add_shake(cranked_shake)
			flash(0.25)
			slowmo()
		"OVER CRANKED":
			add_shake(over_cranked_shake)
			flash(0.6)
			slowmo()
			punch_fov()


func flash(strength: float):
	if flash_rect == null:
		return
	flash_rect.modulate.a = strength
	create_tween().tween_property(flash_rect, "modulate:a", 0.0, 0.4)


func slowmo():
	if slowmo_time <= 0.0:
		return
	Engine.time_scale = slowmo_scale
	await get_tree().create_timer(slowmo_time, true, false, true).timeout
	Engine.time_scale = 1.0


func punch_fov():
	fov = base_fov - fov_punch
	create_tween().tween_property(self, "fov", base_fov, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
