extends RefCounted

enum Action { DIG, RAKE, DOUBLE, HEAVY }

const LENGTH := 1.12
const BLADE := Vector2(63, 18.5) * LENGTH
const HIT := Vector2(77, 59)
const SECOND_HIT := 0.46
const SECOND_POINT := Vector2(61, 59)
const CONTACT_ANGLE := -0.07
const SEQUENCE := [Action.DIG, Action.HEAVY, Action.RAKE, Action.DOUBLE]

# 每个关键帧依次给出拍内时间、刃口的 x/y 和锄柄角度。相邻动作共用同一接触姿势。
const RAKE_KEYS := [
	Vector4(0, 77, 59, CONTACT_ANGLE), Vector4(0.08, 75, 59, -0.10),
	Vector4(0.47, 42, 59, -0.21), Vector4(0.73, 64, 15, -0.64),
	Vector4(0.81, 76, 14, -0.57), Vector4(1, 77, 59, CONTACT_ANGLE)]
const DOUBLE_KEYS := [
	Vector4(0, 77, 59, CONTACT_ANGLE), Vector4(0.20, 78, 0, -0.86),
	Vector4(SECOND_HIT, SECOND_POINT.x, SECOND_POINT.y, -0.13),
	Vector4(0.51, 60, 58, -0.11), Vector4(0.76, 71, -28, -1.18),
	Vector4(1, 77, 59, CONTACT_ANGLE)]
const HEAVY_KEYS := [
	Vector4(0, 77, 59, CONTACT_ANGLE), Vector4(0.22, 66, 56, -0.12),
	Vector4(0.30, 64, 60, -0.13), Vector4(0.62, 53, -69, -1.64),
	Vector4(0.72, 50, -71, -1.70), Vector4(1, 77, 59, CONTACT_ANGLE)]

static func action_for(stroke: int) -> Action:
	return SEQUENCE[posmod(stroke, SEQUENCE.size())]

static func hoe_pose(t: float, action: Action) -> Transform2D:
	match action:
		Action.RAKE: return _keyed_pose(t, RAKE_KEYS)
		Action.DOUBLE: return _keyed_pose(t, DOUBLE_KEYS)
		Action.HEAVY: return _keyed_pose(t, HEAVY_KEYS)
	var push := sin(PI * minf(t / 0.16, 1.0))
	var rise := 0.84 * smoothstep(0.26, 0.55, t) + 0.16 * smoothstep(0.46, 0.66, t)
	var swing := pow(clampf((t - 0.65) / 0.35, 0.0, 1.0), 1.95)
	var up := rise - swing
	var pull := smoothstep(0.06, 0.26, t) - swing
	var angle := CONTACT_ANGLE - 0.045 * push
	var grip := HIT - BLADE.rotated(angle)
	grip += Vector2(-10, -4) * pull + Vector2(18, -21) * up
	grip += Vector2(9, -3) * sin(PI * swing) + Vector2(3, 1) * sin(PI * rise)
	return Transform2D(angle - 1.05 * up, grip)

static func _keyed_pose(t: float, keys: Array) -> Transform2D:
	for i in range(1, keys.size()):
		var end: Vector4 = keys[i]
		if t > end.x and i < keys.size() - 1:
			continue
		var start: Vector4 = keys[i - 1]
		var u := clampf((t - start.x) / (end.x - start.x), 0, 1)
		var landing := end.z == HIT.y and start.z < 38
		var blend := pow(u, 1.75) if landing else smoothstep(0.0, 1.0, u)
		var angle := lerpf(start.w, end.w, blend)
		var blade := Vector2(start.y, start.z).lerp(Vector2(end.y, end.z), blend)
		if landing:
			blade.x += 18 * sin(PI * blend)
		return Transform2D(angle, blade - BLADE.rotated(angle))
	return Transform2D(CONTACT_ANGLE, HIT - BLADE.rotated(CONTACT_ANGLE))
