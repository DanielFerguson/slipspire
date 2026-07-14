class_name LevelCatalog
extends RefCounted

## Ordered, pack-aware course catalog.
##
## Foundation remains the default for every compatibility method. Preview
## chapters are explicit developer surfaces and never replace the shipping pack.

const FOUNDATION_PACK: Resource = preload("res://resources/packs/foundation.tres")
const POWDER_PACK: Resource = preload("res://resources/packs/powder.tres")
const RIDGES_PACK: Resource = preload("res://resources/packs/ridges.tres")
const CURRENTS_PACK: Resource = preload("res://resources/packs/currents.tres")
const SHIFTING_PACK: Resource = preload("res://resources/packs/shifting.tres")
const FRACTURE_PACK: Resource = preload("res://resources/packs/fracture.tres")
const MECHANISMS_PACK: Resource = preload("res://resources/packs/mechanisms.tres")

const DEFAULT_PACK_ID := "foundation"
const PACK_ORDER := [
	"foundation",
	"powder",
	"ridges",
	"currents",
	"shifting",
	"fracture",
	"mechanisms",
]
const PACK_DESCRIPTIONS := {
	"foundation": "Master uninterrupted ice, walls, and crystal brakes.",
	"powder": "Create deliberate stops on gripping Powder tiles.",
	"ridges": "Read one-way snowbanks from their low and raised sides.",
	"currents": "Trace slides that bend through directional wind.",
	"shifting": "Push sliding blocks to reshape future lines.",
	"fracture": "Cross fragile ice once—and remember every crack.",
	"mechanisms": "Sequence switches, gates, runes, and goal seals.",
}


static func _packs() -> Dictionary:
	return {
		"foundation": FOUNDATION_PACK,
		"powder": POWDER_PACK,
		"ridges": RIDGES_PACK,
		"currents": CURRENTS_PACK,
		"shifting": SHIFTING_PACK,
		"fracture": FRACTURE_PACK,
		"mechanisms": MECHANISMS_PACK,
	}


static func pack(pack_id := DEFAULT_PACK_ID) -> Resource:
	return _packs().get(pack_id, FOUNDATION_PACK)


static func has_pack(pack_id: String) -> bool:
	return pack_id in PACK_ORDER


static func count(pack_id := DEFAULT_PACK_ID) -> int:
	return pack(pack_id).levels.size()


static func level_at(index: int, pack_id := DEFAULT_PACK_ID) -> Dictionary:
	assert(index >= 0 and index < count(pack_id), "Level index is out of range.")
	return pack(pack_id).levels[index].to_dictionary()


static func data_at(index: int, pack_id := DEFAULT_PACK_ID) -> Resource:
	assert(index >= 0 and index < count(pack_id), "Level index is out of range.")
	return pack(pack_id).levels[index]


static func id_at(index: int, pack_id := DEFAULT_PACK_ID) -> String:
	return String(level_at(index, pack_id)["id"])


static func index_of_id(level_id: String, pack_id := DEFAULT_PACK_ID) -> int:
	var selected_pack := pack(pack_id)
	for index in range(selected_pack.levels.size()):
		if String(selected_pack.levels[index].id) == level_id:
			return index
	return -1


static func level_for_id(level_id: String) -> Dictionary:
	for pack_id in PACK_ORDER:
		var index := index_of_id(level_id, pack_id)
		if index >= 0:
			return level_at(index, pack_id)
	return {}


static func pack_id_for_level(level_id: String) -> String:
	for pack_id in PACK_ORDER:
		if index_of_id(level_id, pack_id) >= 0:
			return pack_id
	return ""


static func all_levels(pack_id := DEFAULT_PACK_ID) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for index in range(count(pack_id)):
		result.append(level_at(index, pack_id))
	return result


static func all_data(pack_id := DEFAULT_PACK_ID) -> Array[Resource]:
	return pack(pack_id).levels.duplicate()


static func active_pack_id() -> String:
	return DEFAULT_PACK_ID


static func active_pack_name() -> String:
	return pack_name(DEFAULT_PACK_ID)


static func pack_name(pack_id: String) -> String:
	return String(pack(pack_id).display_name)


static func pack_status(pack_id: String) -> String:
	return String(pack(pack_id).status)


static func pack_description(pack_id: String) -> String:
	return String(PACK_DESCRIPTIONS.get(pack_id, ""))


static func all_pack_ids() -> PackedStringArray:
	return PackedStringArray(PACK_ORDER)


static func all_ids(pack_id := DEFAULT_PACK_ID) -> PackedStringArray:
	var result := PackedStringArray()
	for index in range(count(pack_id)):
		result.append(id_at(index, pack_id))
	return result


static func all_ids_across_packs() -> PackedStringArray:
	var result := PackedStringArray()
	for pack_id in PACK_ORDER:
		result.append_array(all_ids(pack_id))
	return result


static func ids_by_pack() -> Dictionary:
	var result := {}
	for pack_id in PACK_ORDER:
		result[pack_id] = Array(all_ids(pack_id))
	return result
