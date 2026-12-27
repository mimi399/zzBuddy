extends SceneTree

## godot --headless --path desktop --script res://tests/earnings_tracker_test.gd
const Clock = preload("res://scripts/work/work_clock.gd")
const Tracker = preload("res://scripts/work/earnings_tracker.gd")
var _tracker := Tracker.new()
var _cfg := Clock.defaults()
var _failed := false


func _expect(stamp: String, expected: int) -> void:
	var now := Time.get_datetime_dict_from_datetime_string(stamp, true)
	var actual := _tracker.advance(_cfg, now, Clock.snapshot(_cfg, now))
	if actual != expected:
		_failed = true
		push_error("%s 收入增量应为 %d 分，实际为 %d 分" % [stamp, expected, actual])


func _initialize() -> void:
	_cfg.mode = "daily"
	_cfg.amount = "288.00"  # 每天 8 小时，每秒恰好 1 分。
	_expect("2024-02-01T10:00:00", 0)
	_expect("2024-02-01T10:00:01", 1)
	_expect("2024-02-01T10:00:01", 0)
	_expect("2024-02-01T10:00:04", 3)
	_expect("2024-02-01T10:00:08", 0)
	_expect("2024-02-01T10:00:09", 1)
	_expect("2024-02-01T10:00:07", 0)
	_expect("2024-02-01T10:00:08", 0)
	_expect("2024-02-01T10:00:10", 1)
	_tracker.reset()
	_expect("2024-02-01T10:00:11", 0)
	_expect("2024-02-01T10:00:12", 1)

	_expect("2024-02-01T11:59:58", 0)
	_expect("2024-02-01T12:00:00", 2)
	_expect("2024-02-01T12:00:01", 0)
	_expect("2024-02-01T12:59:59", 0)
	_expect("2024-02-01T13:00:01", 0)
	_expect("2024-02-01T13:00:02", 1)
	_expect("2024-02-01T17:59:59", 0)
	_expect("2024-02-01T18:00:00", 1)
	_expect("2024-02-01T18:00:01", 0)
	_expect("2024-02-02T08:59:59", 0)
	_expect("2024-02-02T09:00:00", 0)
	_expect("2024-02-02T09:00:01", 1)

	# 就地修改配置和嵌套数组也要重新取基线。
	_cfg.amount = "576"
	_expect("2024-02-02T09:00:02", 0)
	_expect("2024-02-02T09:00:03", 2)
	_cfg.weekdays.append(6)
	_expect("2024-02-02T09:00:04", 0)
	_cfg.start = "08:00"
	_expect("2024-02-02T09:00:05", 0)
	_expect("2024-02-04T10:00:00", 0)
	_expect("2024-02-04T10:00:01", 0)

	_cfg = Clock.defaults()
	_expect("2024-02-05T09:00:00", 0)
	_expect("2024-02-05T09:00:01", 0)
	_cfg.amount = "0.00"
	_expect("2024-02-05T09:00:02", 0)
	_expect("2024-02-05T09:00:03", 0)
	# 2024 年 2 月有 21 个工作日。每秒半分，只显示快照中实际增加的分。
	_cfg.amount = "3024"
	_expect("2024-02-05T09:00:04", 0)
	_expect("2024-02-05T09:00:05", 1)
	_expect("2024-02-05T09:00:06", 0)
	_expect("2024-02-05T09:00:07", 1)
	if not _failed:
		print("PASS desktop earnings tracker")
	quit(1 if _failed else 0)
