class_name IceLevelPackData
extends Resource

## Generated, ordered collection of typed course resources.
##
## Level ids remain the persistence contract; this resource only describes a
## campaign's presentation order and display name.

@export var id: StringName
@export var display_name := ""
@export_enum("published", "preview") var status := "published"
@export var levels: Array[Resource] = []
