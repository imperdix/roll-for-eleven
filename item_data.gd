class_name ItemData
extends Resource

enum Effect { GOLDEN_DIE, BACKUP_REROLL, BASE_BONUS, MULT_TIMES, SERIES, CRANK_MULT }
enum Display { NONE, HUD, TABLE }

@export var item_name := ""
@export var icon: Texture2D
@export var effect: Effect
@export var amount := 1.0
@export var display: Display = Display.NONE
@export var table_scene: PackedScene
@export var table_position := Vector3.ZERO
@export var table_scale := 1.0
