extends Node3D

signal dice_landed(total: int)
signal roll_scored(result: Dictionary)
signal score_changed(new_score: int)
signal attempts_changed(attempts_left: int)
signal items_changed
signal item_triggered(item: ItemData)
signal offer_ready(options: Array)
signal round_won(round_index: int)
signal game_won
signal game_lost
signal die_hit

const TABLE_Y := 4.5

const FACE_ANGLES := {
	1: Vector3(0, 0, 90),
	2: Vector3(0, 0, 0),
	3: Vector3(90, 0, 0),
	4: Vector3(270, 0, 0),
	5: Vector3(180, 0, 0),
	6: Vector3(0, 0, 270),
}

@export var area_center := Vector2(0, 0)
@export var area_size := 50.0
@export var min_distance := 20.0
@export var start_offset := Vector3(-40, 40, 0)
@export var duration := 0.9
@export var big_bounce := 15.0
@export var effect_time := 1.2
@export var bonus_time := 1.0
@export var item_gap := 0.12
@export var targets: Array[int] = [150, 250, 400, 650, 1000]
@export var attempts_per_round := 8
@export var max_items := 5
@export var hud_icon_size := 64.0

@export var all_items: Array[ItemData] = []
@export var starting_items: Array[ItemData] = []
@export var god_mode := false
@export var god_item: ItemData
@export var offer_count := 3
@export var pick_at_start := true

@export var roll_button: Button
@export var score_label: RichTextLabel
@export var attempts_label: RichTextLabel
@export var item_bar: HBoxContainer

@export var die1: Node3D
@export var die2: Node3D
@export var golden_die: Node3D
@export var die1_normal: Node3D
@export var die1_backup: Node3D
@export var die2_normal: Node3D
@export var die2_backup: Node3D

@export var sfx_throw: AudioStreamPlayer
@export var sfx_click: AudioStreamPlayer
@export var sfx_fail: AudioStreamPlayer
@export var sfx_success: AudioStreamPlayer
@export var sfx_pick: AudioStreamPlayer
@export var sfx_win: AudioStreamPlayer
@export var sfx_lose: AudioStreamPlayer

var vertex_material: StandardMaterial3D
var items: Array[ItemData] = []
var table_nodes := {}
var hud_icons := {}

var is_rolling := false
var game_over := false
var picking := false
var pick_next_round := false
var attempts_left := 8
var rerolls_left := 0
var streak := 0
var round_index := 0
var round_score := 0
var total_score := 0
var last_total := 0
var last_result := {}
var effect_id := 0
var bonus_id := 0


func _ready():
	make_material()
	for n in [die1_normal, die1_backup, die2_normal, die2_backup, golden_die]:
		paint(n)


	if not roll_button.pressed.is_connected(roll):
		roll_button.pressed.connect(roll)

	roll_button.disabled = true
	attempts_left = attempts_per_round
	set_score_text("")
	refresh_attempts()


func make_material():
	vertex_material = StandardMaterial3D.new()
	vertex_material.vertex_color_use_as_albedo = true
	vertex_material.vertex_color_is_srgb = true
	vertex_material.roughness = 1.0


func paint(root: Node):
	if root == null:
		return
	var meshes = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	for m in meshes:
		m.material_override = vertex_material


func play(sfx: AudioStreamPlayer, pitch := 1.0):
	if sfx == null:
		return
	sfx.pitch_scale = pitch
	sfx.play()


func play_result():
	match last_result.label:
		"FAIL":
			play(sfx_fail)
		"SUCCESS":
			play(sfx_success, 1.0 + 0.08 * minf(streak - 1, 8))
		"CRANKED", "OVER CRANKED":
			play(sfx_success, 1.0 + 0.08 * minf(streak - 1, 8))


func begin_game():
	reset_items()
	refresh_item_displays()
	items_changed.emit()

	if pick_at_start:
		start_pick()
	else:
		roll_button.disabled = false


func reset_items():
	items.clear()
	items.append_array(starting_items)
	if god_mode and god_item != null and not items.has(god_item):
		items.append(god_item)
	rerolls_left = reroll_total()


func current_target() -> int:
	return targets[mini(round_index, targets.size() - 1)]


func items_with(effect: ItemData.Effect) -> Array:
	return items.filter(func(item): return item.effect == effect)


func has_effect(effect: ItemData.Effect) -> bool:
	return items_with(effect).size() > 0


func reroll_total() -> int:
	var sum := 0.0
	for item in items_with(ItemData.Effect.BACKUP_REROLL):
		sum += item.amount
	return int(sum)


func trigger(item: ItemData):
	item_triggered.emit(item)

	if hud_icons.has(item):
		var icon = hud_icons[item]
		icon.scale = Vector2.ONE * 1.4
		create_tween().tween_property(icon, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	if table_nodes.has(item):
		var node = table_nodes[item]
		var normal = Vector3.ONE * item.table_scale
		node.scale = normal * 1.3
		create_tween().tween_property(node, "scale", normal, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func trigger_items(effect: ItemData.Effect):
	for item in items_with(effect):
		trigger(item)


func add_item(item: ItemData) -> bool:
	if items.size() >= max_items or items.has(item):
		return false
	items.append(item)
	rerolls_left = reroll_total()
	refresh_item_displays()
	items_changed.emit()
	return true


func build_pool() -> Array:
	return all_items.filter(func(item):
		if items.has(item):
			return false
		if item.effect == ItemData.Effect.GOLDEN_DIE and not god_mode:
			return false
		return true)


func start_pick():
	var pool = build_pool()
	pool.shuffle()
	var options = pool.slice(0, offer_count)
	if options.is_empty():
		finish_pick()
		return
	picking = true
	roll_button.disabled = true
	offer_ready.emit(options)


func pick_item(item: ItemData):
	if not picking:
		return
	picking = false
	play(sfx_pick)
	add_item(item)
	finish_pick()


func finish_pick():
	if pick_next_round:
		pick_next_round = false
		next_round()
	else:
		roll_button.disabled = false


func restart():
	round_index = 0
	round_score = 0
	total_score = 0
	streak = 0
	attempts_left = attempts_per_round
	game_over = false
	pick_next_round = false
	reset_items()
	set_score_text("")
	refresh_attempts()
	refresh_item_displays()
	items_changed.emit()
	score_changed.emit(round_score)
	print("NEW GAME")

	if pick_at_start:
		start_pick()
	else:
		roll_button.disabled = false


func next_round():
	round_index += 1
	round_score = 0
	streak = 0
	attempts_left = attempts_per_round
	rerolls_left = reroll_total()
	roll_button.disabled = false
	set_score_text("")
	refresh_attempts()
	score_changed.emit(round_score)
	print("ROUND ", round_index + 1, " - target: ", current_target())


func refresh_item_displays():
	for item in table_nodes.keys():
		if not items.has(item):
			table_nodes[item].queue_free()
			table_nodes.erase(item)

	for item in hud_icons.keys():
		if not items.has(item):
			hud_icons[item].queue_free()
			hud_icons.erase(item)

	for item in items:
		if item.display == ItemData.Display.TABLE and not table_nodes.has(item):
			spawn_table_item(item)
		elif item.display == ItemData.Display.HUD and not hud_icons.has(item):
			add_hud_icon(item)


func spawn_table_item(item: ItemData):
	if item.table_scene == null:
		return
	var node = item.table_scene.instantiate() as Node3D
	add_child(node)
	paint(node)
	node.position = item.table_position
	node.scale = Vector3.ZERO
	create_tween().tween_property(node, "scale", Vector3.ONE * item.table_scale, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	table_nodes[item] = node


func add_hud_icon(item: ItemData):
	if item_bar == null:
		return
	var icon = TextureRect.new()
	icon.texture = item.icon
	icon.custom_minimum_size = Vector2(hud_icon_size, hud_icon_size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.pivot_offset = Vector2(hud_icon_size, hud_icon_size) / 2.0
	item_bar.add_child(icon)
	icon.scale = Vector2.ZERO
	create_tween().tween_property(icon, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	hud_icons[item] = icon


func hide_dice():
	var vanish = create_tween().set_parallel(true)
	for die in [die1, die2, golden_die]:
		if die != null:
			vanish.tween_property(die, "scale", Vector3.ZERO, 0.25)
	await vanish.finished


func set_backup_look(on: bool):
	die1_normal.visible = not on
	die2_normal.visible = not on
	die1_backup.visible = on
	die2_backup.visible = on


func roll():
	if is_rolling or picking:
		return
	play(sfx_click)
	if game_over:
		restart()
		return

	is_rolling = true
	roll_button.disabled = true
	attempts_left -= 1
	refresh_attempts()

	var total := 0
	var is_reroll := false
	while true:
		await hide_dice()
		set_backup_look(is_reroll)

		var number1 = randi_range(1, 6)
		var number2 = randi_range(1, 6)
		var point1 = random_point()
		var point2 = random_point_away([point1])

		var time = duration * randf_range(0.8, 1.3)
		await throw_die(die1, point1, number1, time)
		await throw_die(die2, point2, number2, time)
		total = number1 + number2

		if total >= 4 and total < 10 and has_effect(ItemData.Effect.GOLDEN_DIE) and golden_die != null:
			var number3 = randi_range(1, 6)
			var point3 = random_point_away([point1, point2])
			trigger_items(ItemData.Effect.GOLDEN_DIE)
			await throw_die(golden_die, point3, number3, time)
			total += number3

		if total < 10 and rerolls_left > 0:
			rerolls_left -= 1
			trigger_items(ItemData.Effect.BACKUP_REROLL)
			is_reroll = true
			await get_tree().create_timer(0.5).timeout
			continue
		break

	last_total = total
	last_result = calculate_score(last_total)
	round_score += last_result.score
	total_score += last_result.score

	show_score(last_result.label)
	play_result()
	dice_landed.emit(last_total)
	roll_scored.emit(last_result)
	score_changed.emit(round_score)

	for item in last_result.triggered:
		trigger(item)
		await get_tree().create_timer(item_gap).timeout

	if last_result.extra_roll:
		attempts_left += 1
		refresh_attempts()
		show_bonus()

	if round_score >= current_target():
		await finish_round()
	elif attempts_left <= 0:
		lose_game()

	is_rolling = false
	roll_button.disabled = picking


func finish_round():
	print("ROUND WON ", round_index + 1, "/", targets.size(), " - score: ", round_score)
	round_won.emit(round_index)

	if round_index >= targets.size() - 1:
		game_over = true
		play(sfx_win)
		print("GAME WON - total score: ", total_score)
		game_won.emit()
	else:
		await get_tree().create_timer(1.5).timeout
		pick_next_round = true
		start_pick()


func lose_game():
	game_over = true
	play(sfx_lose)
	print("GAME OVER - round ", round_index + 1, ", score: ", round_score, "/", current_target())
	game_lost.emit()


func calculate_score(total: int) -> Dictionary:
	var triggered := []

	if total < 10:
		streak = 0
		return {"label": "FAIL", "total": total, "base": 0, "mult": 0.0, "score": 0, "success": false, "extra_roll": false, "triggered": triggered}

	var base := total * 20
	var mult := 1.0
	var label := "SUCCESS"
	var extra_roll := false

	if total == 11:
		mult = 2.0
		label = "CRANKED"
	elif total >= 12:
		mult = 4.0
		label = "OVER CRANKED"
		extra_roll = true

	for item in items_with(ItemData.Effect.BASE_BONUS):
		base += int(item.amount)
		triggered.append(item)

	for item in items:
		match item.effect:
			ItemData.Effect.MULT_TIMES:
				mult *= item.amount
				triggered.append(item)
			ItemData.Effect.SERIES:
				if streak > 0:
					mult += item.amount * streak
					triggered.append(item)
			ItemData.Effect.CRANK_MULT:
				if total >= 11:
					mult *= item.amount
					triggered.append(item)

	streak += 1

	return {"label": label, "total": total, "base": base, "mult": mult, "score": int(base * mult), "success": true, "extra_roll": extra_roll, "triggered": triggered}


func refresh_attempts():
	set_attempts_text(false)
	attempts_changed.emit(attempts_left)


func set_attempts_text(with_bonus: bool):
	var text = str(attempts_left)
	if with_bonus:
		text += " [wave amp=20.0 freq=8.0][color=#55ff77]+1[/color][/wave]"
	attempts_label.text = text


func show_bonus():
	set_attempts_text(true)

	bonus_id += 1
	var my_id = bonus_id
	await get_tree().create_timer(bonus_time).timeout
	if my_id == bonus_id:
		set_attempts_text(false)


func show_score(kind: String):
	set_score_text(kind)

	effect_id += 1
	var my_id = effect_id
	await get_tree().create_timer(effect_time).timeout
	if my_id == effect_id:
		set_score_text("")


func set_score_text(kind: String):
	var s = str(round_score)
	var part := ""
	match kind:
		"FAIL":
			part = "[shake rate=25 level=6][color=#ff5555]%s[/color][/shake]" % s
		"SUCCESS":
			part = "[pulse freq=3.0 color=#ffe680 ease=-2.0]%s[/pulse]" % s
		"CRANKED":
			part = "[wave amp=30.0 freq=6.0][color=#ffcc33]%s[/color][/wave]" % s
		"OVER CRANKED":
			part = "[shake rate=30.0 level=12][rainbow freq=0.4 sat=0.8 val=1.0]%s[/rainbow][/shake]" % s
		_:
			part = idle_text()
	score_label.text = part + target_text()


func target_text() -> String:
	return "  [color=#aaaaaa]/ %d[/color]" % current_target()


func idle_intensity() -> float:
	var ratio = float(round_score) / float(current_target())
	return clampf((ratio - 0.1) / 0.9, 0.0, 1.0)


func idle_text() -> String:
	var t = idle_intensity()
	var text = str(round_score)
	if t <= 0.0:
		return text

	var color = Color.WHITE.lerp(Color(1.0, 0.75, 0.2), minf(t * 2.0, 1.0))
	color = color.lerp(Color(1.0, 0.3, 0.85), maxf(t - 0.5, 0.0) * 2.0)
	text = "[color=#%s]%s[/color]" % [color.to_html(false), text]

	text = "[wave amp=%.1f freq=%.1f]%s[/wave]" % [t * 40.0, 3.0 + t * 5.0, text]

	if t > 0.6:
		text = "[shake rate=20.0 level=%d]%s[/shake]" % [int((t - 0.6) * 30.0), text]
	return text


func random_point() -> Vector3:
	var half = area_size / 2.0
	return Vector3(
		area_center.x + randf_range(-half, half),
		TABLE_Y,
		area_center.y + randf_range(-half, half))


func random_point_away(others: Array) -> Vector3:
	var p = random_point()
	var tries = 0
	while tries < 100 and others.any(func(o): return p.distance_to(o) < min_distance):
		p = random_point()
		tries += 1
	return p


func throw_die(die: Node3D, target: Vector3, number: int, time: float):
	var end_angle = FACE_ANGLES[number]
	play(sfx_throw, randf_range(0.9, 1.1))

	die.position = target + start_offset
	create_tween().tween_property(die, "scale", Vector3.ONE, 0.15)
	die.rotation_degrees = Vector3(randf_range(0, 360), randf_range(0, 360), randf_range(0, 360))

	get_tree().create_timer(time * 0.3).timeout.connect(func():
		die.scale = Vector3(1.2, 0.8, 1.2)
		create_tween().tween_property(die, "scale", Vector3.ONE, 0.2)
		die_hit.emit())

	var move = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	move.tween_property(die, "position:x", target.x, time)
	move.tween_property(die, "position:z", target.z, time)
	move.tween_property(die, "rotation_degrees", end_angle + Vector3(randi_range(1, 3), randi_range(1, 3), randi_range(1, 3)) * 360, time)

	var bounce = create_tween().set_trans(Tween.TRANS_QUAD)
	bounce.tween_property(die, "position:y", TABLE_Y, time * 0.3).set_ease(Tween.EASE_IN)
	var h = big_bounce * randf_range(0.6, 1.2)
	while h > 1.0:
		var half = sqrt(h) * time * 0.045
		bounce.tween_property(die, "position:y", TABLE_Y + h, half).set_ease(Tween.EASE_OUT)
		bounce.tween_property(die, "position:y", TABLE_Y, half).set_ease(Tween.EASE_IN)
		h *= randf_range(0.3, 0.5)
	await bounce.finished

	die.rotation_degrees = end_angle
