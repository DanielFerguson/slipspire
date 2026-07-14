class_name IcePuzzleSolver
extends RefCounted

## Breadth-first solver over the complete canonical puzzle state.
## Transitions are delegated to IceBoardModel, including multi-segment currents,
## moved blocks, cracked ice, gate state, pressure state, and collected runes.

const BoardModelScript := preload("res://scripts/board_model.gd")
const MAX_REACHABLE_STATES := 200000

const DIRECTION_CODES := {
	Vector2i.RIGHT: "R",
	Vector2i.LEFT: "L",
	Vector2i.DOWN: "D",
	Vector2i.UP: "U",
}
const CODE_DIRECTIONS := {
	"R": Vector2i.RIGHT,
	"L": Vector2i.LEFT,
	"D": Vector2i.DOWN,
	"U": Vector2i.UP,
}


static func analyze(level: Dictionary) -> Dictionary:
	var model: IceBoardModel = BoardModelScript.new()
	if not model.load_level(level):
		return _empty_analysis(model.validation_errors)

	var start_state := model.initial_state()
	var start_key := model.state_key(start_state)
	var queue: Array[String] = [start_key]
	var states: Dictionary = {start_key: start_state}
	var distances: Dictionary = {start_key: 0}
	var routes: Dictionary = {start_key: ""}
	var shortest_route_counts: Dictionary = {start_key: 1}
	var transitions: Dictionary = {}
	var reverse_transitions: Dictionary = {}
	var goal_keys: Array[String] = []
	var legal_transition_count := 0
	var failure_transition_count := 0
	var cursor := 0

	while cursor < queue.size():
		if queue.size() > MAX_REACHABLE_STATES:
			return _empty_analysis(PackedStringArray([
				"Solver exceeded the %d-state safety limit." % MAX_REACHABLE_STATES,
			]))
		var state_key := queue[cursor]
		cursor += 1
		var state: Dictionary = states[state_key]
		var outgoing: Array[String] = []
		if state_key in goal_keys:
			transitions[state_key] = outgoing
			continue

		for direction in IceBoardModel.CARDINAL_DIRECTIONS:
			var result := model.transition_from(state, direction)
			if not bool(result["moved"]):
				continue
			if bool(result["failed"]):
				failure_transition_count += 1
				continue
			var destination_state: Dictionary = result["state_after"]
			var destination_key := model.state_key(destination_state)
			if destination_key == state_key:
				continue
			outgoing.append(destination_key)
			legal_transition_count += 1
			if not reverse_transitions.has(destination_key):
				reverse_transitions[destination_key] = []
			var predecessors: Array = reverse_transitions[destination_key]
			if state_key not in predecessors:
				predecessors.append(state_key)
			reverse_transitions[destination_key] = predecessors

			var next_distance := int(distances[state_key]) + 1
			var next_route := String(routes[state_key]) + String(DIRECTION_CODES[direction])
			if not distances.has(destination_key):
				states[destination_key] = destination_state
				distances[destination_key] = next_distance
				routes[destination_key] = next_route
				shortest_route_counts[destination_key] = int(shortest_route_counts[state_key])
				queue.append(destination_key)
			elif int(distances[destination_key]) == next_distance:
				shortest_route_counts[destination_key] = (
					int(shortest_route_counts[destination_key])
					+ int(shortest_route_counts[state_key])
				)
			if bool(result["won"]) and destination_key not in goal_keys:
				goal_keys.append(destination_key)
		transitions[state_key] = outgoing

	var shortest_moves := -1
	var shortest_solution := ""
	var shortest_solution_count := 0
	for goal_key in goal_keys:
		var distance := int(distances[goal_key])
		if shortest_moves < 0 or distance < shortest_moves:
			shortest_moves = distance
			shortest_solution = String(routes[goal_key])
			shortest_solution_count = int(shortest_route_counts[goal_key])
		elif distance == shortest_moves:
			shortest_solution_count += int(shortest_route_counts[goal_key])
			if String(routes[goal_key]) < shortest_solution:
				shortest_solution = String(routes[goal_key])

	var can_reach_goal := _states_that_can_reach_goal(goal_keys, reverse_transitions)
	var trap_state_count := 0
	var terminal_dead_end_count := 0
	var max_distance := 0
	for key: String in queue:
		max_distance = maxi(max_distance, int(distances[key]))
		var is_goal := key in goal_keys
		if not is_goal and not can_reach_goal.has(key):
			trap_state_count += 1
		if not is_goal and (transitions.get(key, []) as Array).is_empty():
			terminal_dead_end_count += 1

	var solvable := shortest_moves >= 0
	var non_goal_state_count := maxi(1, queue.size() - goal_keys.size())
	return {
		"valid": true,
		"errors": PackedStringArray(),
		"solvable": solvable,
		"shortest_moves": shortest_moves,
		"shortest_solution": shortest_solution,
		"shortest_solution_count": shortest_solution_count,
		"reachable_states": queue.size(),
		"legal_transitions": legal_transition_count,
		"failure_transitions": failure_transition_count,
		"average_branching": float(legal_transition_count) / float(non_goal_state_count),
		"trap_states": trap_state_count,
		"terminal_dead_ends": terminal_dead_end_count,
		"max_distance": max_distance,
	}


static func solution_reaches_goal(level: Dictionary, solution: String) -> bool:
	var model: IceBoardModel = BoardModelScript.new()
	if not model.load_level(level):
		return false
	for index in range(solution.length()):
		var code := solution.substr(index, 1)
		if not CODE_DIRECTIONS.has(code):
			return false
		var result := model.try_move(CODE_DIRECTIONS[code])
		if not bool(result["moved"]) or bool(result["failed"]):
			return false
		if model.complete and index < solution.length() - 1:
			return false
	return model.complete and model.move_count == solution.length()


static func replay(level: Dictionary, solution: String) -> Dictionary:
	var model: IceBoardModel = BoardModelScript.new()
	if not model.load_level(level):
		return {"valid": false, "events": [], "results": []}
	var results: Array[Dictionary] = []
	var events: Array[Dictionary] = []
	for index in range(solution.length()):
		var code := solution.substr(index, 1)
		if not CODE_DIRECTIONS.has(code):
			return {"valid": false, "events": events, "results": results}
		var result := model.try_move(CODE_DIRECTIONS[code])
		if not bool(result["moved"]) or bool(result["failed"]):
			return {"valid": false, "events": events, "results": results}
		results.append(result)
		events.append_array(result.get("events", []))
	return {
		"valid": model.complete,
		"events": events,
		"results": results,
		"state": model.current_state(),
	}


static func _states_that_can_reach_goal(goal_keys: Array[String], reverse_transitions: Dictionary) -> Dictionary:
	var reachable := {}
	var queue: Array[String] = []
	for key in goal_keys:
		reachable[key] = true
		queue.append(key)
	var cursor := 0
	while cursor < queue.size():
		var key := queue[cursor]
		cursor += 1
		for predecessor: String in reverse_transitions.get(key, []):
			if reachable.has(predecessor):
				continue
			reachable[predecessor] = true
			queue.append(predecessor)
	return reachable


static func _empty_analysis(errors: PackedStringArray) -> Dictionary:
	return {
		"valid": false,
		"errors": errors.duplicate(),
		"solvable": false,
		"shortest_moves": -1,
		"shortest_solution": "",
		"shortest_solution_count": 0,
		"reachable_states": 0,
		"legal_transitions": 0,
		"failure_transitions": 0,
		"average_branching": 0.0,
		"trap_states": 0,
		"terminal_dead_ends": 0,
		"max_distance": 0,
	}
