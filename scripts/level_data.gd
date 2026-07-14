class_name IceLevelData
extends Resource

## Typed, editor-friendly definition for one campaign puzzle.
##
## Runtime code still receives a Dictionary through LevelCatalog.level_at(),
## keeping the board model independent from Godot resources.

@export var id: StringName
@export var display_name := ""
@export_multiline var hint := ""
@export_range(1, 99, 1) var par_moves := 1
@export var solution := ""
@export var grid: PackedStringArray = PackedStringArray()
@export var ridges: PackedStringArray = PackedStringArray()
@export var currents: PackedStringArray = PackedStringArray()
@export var blocks: PackedStringArray = PackedStringArray()
@export var pressure_switches: PackedStringArray = PackedStringArray()
@export var toggle_switches: PackedStringArray = PackedStringArray()
@export var gates: PackedStringArray = PackedStringArray()
@export var runes: PackedStringArray = PackedStringArray()
@export var goal_requires: PackedStringArray = PackedStringArray()
@export var whiteout := false


func to_dictionary() -> Dictionary:
	return {
		"id": String(id),
		"name": display_name,
		"hint": hint,
		"par_moves": par_moves,
		"solution": solution,
		"grid": Array(grid),
		"ridges": Array(ridges),
		"currents": Array(currents),
		"blocks": Array(blocks),
		"pressure_switches": Array(pressure_switches),
		"toggle_switches": Array(toggle_switches),
		"gates": Array(gates),
		"runes": Array(runes),
		"goal_requires": Array(goal_requires),
		"whiteout": whiteout,
	}
