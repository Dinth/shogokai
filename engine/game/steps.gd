class_name Steps
extends RefCounted
## Walking up stairs, for players and people alike.

## Moves a body up, forward and down again when a low step blocks its way.
## Returns how far it rose, or 0 when there was no step.
static func climb(body: CharacterBody3D, delta: float, tallest: float) -> float:
	var motion := Vector3(body.velocity.x, 0.0, body.velocity.z) * delta
	if motion.length() < 0.001 or not body.test_move(body.global_transform, motion):
		return 0.0
	var hit := KinematicCollision3D.new()
	var lift := Vector3.UP * tallest
	if body.test_move(body.global_transform, lift, hit):
		lift = hit.get_travel()
	var raised := body.global_transform.translated(lift)
	var ahead := motion.normalized() * maxf(motion.length(), 0.08)
	if body.test_move(raised, ahead, hit):
		ahead = hit.get_travel()
	if lift.y < 0.02 or Vector2(ahead.x, ahead.z).length() < 0.01:
		return 0.0
	if not body.test_move(raised.translated(ahead), Vector3.DOWN * (lift.y + 0.02), hit):
		return 0.0
	var rise := lift.y + hit.get_travel().y
	if rise < 0.01 or hit.get_normal().y < cos(body.floor_max_angle):
		return 0.0
	body.global_position += ahead + Vector3.UP * (rise + 0.002)
	return rise

## Moves a body along, carried by lifts but not dragged by doors. The physics
## engine would take a door that slides past somebody for a moving floor.
static func slide(body: CharacterBody3D) -> void:
	body.move_and_slide()
	var stands_on_it := false
	var beside := false
	for i in body.get_slide_collision_count():
		var hit := body.get_slide_collision(i)
		if hit.get_collider() is AnimatableBody3D:
			if hit.get_normal().y > 0.6:
				stands_on_it = true
			else:
				beside = true
	body.platform_floor_layers = 0 if beside and not stands_on_it else 0xffffffff
