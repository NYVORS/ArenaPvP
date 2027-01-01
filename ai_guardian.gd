extends Node

var fighter: CharacterBody3D = null
var target: CharacterBody3D = null
var enabled: bool = false
var round_difficulty: float = 1.0

var _decision_timer: float = 0.0
var _strafe_dir: float = 1.0
var _strafe_swap_timer: float = 1.8

func _physics_process(delta: float) -> void:
	if not enabled or fighter == null or target == null:
		if fighter != null:
			fighter.move_input = Vector2.ZERO
			fighter.sprint_input = false
		return
	if not fighter.alive or not target.alive:
		fighter.move_input = Vector2.ZERO
		fighter.sprint_input = false
		return

	var dt: float = minf(delta, 0.05)
	_decision_timer -= dt
	_strafe_swap_timer -= dt
	if _strafe_swap_timer <= 0.0:
		_strafe_swap_timer = randf_range(1.2, 2.5)
		_strafe_dir = -_strafe_dir if randf() > 0.35 else _strafe_dir

	var to_target: Vector3 = target.global_position - fighter.global_position
	to_target.y = 0.0
	var dist: float = to_target.length()

	var move_vec: Vector2 = Vector2.ZERO
	if dist > 0.05:
		var dir: Vector3 = to_target / dist
		var forward_amt: float = 0.0
		if dist > 3.1:
			forward_amt = 1.0
		elif dist < 1.85:
			forward_amt = -0.35
		var strafe_amt: float = _strafe_dir * (0.48 if dist < 4.5 else 0.25)
		var desired: Vector3 = dir * forward_amt + Vector3(-dir.z, 0.0, dir.x) * strafe_amt
		# Espacio directo XZ consistente con camara fija (+Z mirando -Z)
		move_vec = Vector2(desired.x, desired.z)
		if move_vec.length() > 1.0:
			move_vec = move_vec.normalized()

	fighter.move_input = move_vec
	fighter.sprint_input = dist > 5.6 and fighter.energy > 45.0

	if _decision_timer <= 0.0:
		var pace: float = clampf(0.55 / maxf(round_difficulty, 0.65), 0.28, 0.68)
		_decision_timer = randf_range(pace * 0.75, pace * 1.45)

		var roll: float = randf()
		if dist < 2.85:
			if roll < 0.22 and fighter.cd_l <= 0.0 and fighter.energy >= 40.0:
				fighter.try_attack_l()
			elif roll < 0.36 and fighter.cd_dodge <= 0.0 and fighter.energy >= 22.0:
				fighter.try_dodge()
			elif fighter.cd_j <= 0.0 and fighter.energy >= 6.0:
				fighter.try_attack_j()
		elif dist < 7.8 and fighter.cd_k <= 0.0 and fighter.energy >= 26.0 and roll < 0.56:
			fighter.try_attack_k()
		elif dist > 4.2 and dist < 6.0 and fighter.cd_dodge <= 0.0 and fighter.energy >= 58.0 and roll < 0.16:
			fighter.try_dodge()
