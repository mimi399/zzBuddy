extends SceneTree

## godot --headless --path desktop --script res://tests/work_clock_test.gd
## 固定本地日历和墙钟，不依赖机器的当前日期、时区或用户配置。
const Clock = preload("res://scripts/work/work_clock.gd")
const DAY = 86400
var _failures := 0


func _initialize() -> void:
	create_timer(5).timeout.connect(quit.bind(1))
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
		push_error(detail)


func _at(cfg: Dictionary, stamp: String) -> Dictionary:
	var now := Time.get_datetime_dict_from_datetime_string(stamp, true)
	now.dst = false
	return Clock.snapshot(cfg, now)


func _expect(cfg: Dictionary, stamp: String, expected: Dictionary) -> void:
	var actual := _at(cfg, stamp)
	for key in expected:
		var got = actual.get(key)
		var want = expected[key]
		var ok := typeof(got) == typeof(want)
		if ok:
			ok = is_equal_approx(got, want) if want is float else got == want
		_check(ok, "%s %s 应为 %s，实际为 %s" % [stamp, key, want, got])


func _run() -> void:
	var cfg := Clock.defaults()
	_check(Clock.validate(cfg).is_empty() and cfg.amount == "", "默认配置应允许暂不填写工资")
	for invalid in [
		{"mode": "hourly"}, {"amount": "-1"}, {"amount": "1.234"}, {"amount": "1e3"},
		{"payday": 0}, {"payday": 32}, {"pay_time": "24:00"}, {"start": "9:00"},
		{"end": "09:00"}, {"start": "19:00"}, {"break_start": ""}, {"break_end": ""},
		{"break_start": "08:00"}, {"break_end": "11:59"}, {"weekdays": []},
		{"weekdays": [0]}, {"weekdays": [8]}, {"holiday": "2023-02-29"}, {"holiday": "2024-04-31"},
	]:
		_check(not Clock.validate(cfg.merged(invalid, true)).is_empty(), "应拒绝 %s" % [invalid])

	# 2024 年 2 月有 21 个工作日。默认每天计薪 8 小时，午休期间只减少下班倒计时。
	_expect(cfg, "2024-02-01T14:00:00", {"routine": "work", "tilling_speed": 1.0,
		"today_cents": 0, "month_cents": 0, "fraction": 0.5, "end_seconds": 14400})
	_expect(cfg, "2024-02-01T06:59:59", {"routine": "sleep"})
	_expect(cfg, "2024-02-01T07:00:00", {"routine": "rest"})
	_expect(cfg, "2024-02-01T12:00:00", {"routine": "rest"})
	_expect(cfg, "2024-02-01T13:00:00", {"routine": "work"})
	_expect(cfg, "2024-02-01T18:00:00", {"routine": "rest"})
	_expect(cfg, "2024-02-01T21:59:59", {"routine": "rest"})
	_expect(cfg, "2024-02-01T22:00:00", {"routine": "sleep"})
	_expect(cfg, "2024-02-03T11:00:00", {"routine": "rest"})
	var late_shift := cfg.merged({"end": "23:30"}, true)
	_expect(late_shift, "2024-02-01T22:45:00", {"state": "working", "routine": "sleep"})
	var stamp := "2024-02-01T10:00:00"
	_expect(cfg.merged({"amount": "0"}, true), stamp, {"tilling_speed": 0.75})
	_expect(cfg.merged({"amount": "10080"}, true), stamp, {"tilling_speed": 1.225})
	var day_rate := cfg.merged({"mode": "daily", "amount": "480"}, true)
	_expect(day_rate, stamp, {"tilling_speed": 1.225})
	var slower := _at(day_rate.merged({"break_start": "", "break_end": ""}, true), stamp)
	var faster := _at(day_rate.merged({"amount": "960"}, true), stamp)
	_check(slower.tilling_speed < 1.225 and faster.tilling_speed > 1.225 and faster.tilling_speed <= 1.7,
		"实际时薪越高挥锄越快，净工时计算应排除午休")
	var hidden := Clock.snapshot(day_rate, Time.get_datetime_dict_from_datetime_string(stamp, true), true)
	_check(is_equal_approx(hidden.tilling_speed, 1.0) and hidden.today_cents > 0, "隐藏金额时以标准速度活动，仍计算收入")
	cfg.amount = "1680.00"
	_expect(cfg, "2024-02-01T08:59:59", {"state": "before", "end_seconds": 32401, "today_cents": 0})
	_expect(cfg, "2024-02-01T09:00:00", {"state": "working", "workdays": 21, "fraction": 0.0, "today_cents": 0})
	_expect(cfg, "2024-02-01T12:00:00", {"state": "break", "today_cents": 3000, "end_seconds": 21600})
	_expect(cfg, "2024-02-01T12:59:59", {"state": "break", "today_cents": 3000, "end_seconds": 18001})
	_expect(cfg, "2024-02-01T13:00:00", {"state": "working", "today_cents": 3000, "fraction": 0.375})
	_expect(cfg, "2024-02-01T18:00:00", {"state": "off", "today_cents": 8000, "end_seconds": 0, "fraction": 1.0})
	_expect(cfg, "2024-02-03T14:00:00", {"state": "rest", "today_cents": 0, "month_cents": 16000, "elapsed_days": 2, "end_seconds": 0})

	# 不能整分均摊的月薪，每日收入之和仍应与月末总额相符。
	cfg.amount = "1680.01"
	var total := 0
	for day in range(1, 30):
		var day_stamp := "2024-02-%02dT23:59:59" % day
		var result := _at(cfg, day_stamp)
		total += result.get("today_cents", 0)
		_check(result.get("month_cents") == total, day_stamp + " 月累计与逐日求和不符")
	_check(total == 168001, "闰月末尾应精确结清月薪")
	_expect(cfg, "2024-03-01T00:00:00", {"month_cents": 0, "elapsed_days": 0})

	# 自定义周日上班，取消午休，日薪 87.64 元。
	var daily := cfg.merged({"mode": "daily", "amount": "87.64", "weekdays": [2, 4, 7],
		"start": "08:00", "end": "16:00", "break_start": "", "break_end": ""}, true)
	_check(Clock.validate(daily).is_empty(), "应允许不设午休")
	_expect(daily, "2024-02-04T12:00:00", {"state": "working", "today_cents": 4382, "month_cents": 13146, "fraction": 0.5})
	_expect(daily, "2024-02-04T16:00:00", {"today_cents": 8764, "month_cents": 17528, "holiday_seconds": 0})

	cfg.payday = 31
	_expect(cfg, "2023-02-28T08:59:59", {"payday_date": "2023-02-28", "payday_seconds": 1})
	_expect(cfg, "2024-02-28T23:59:59", {"payday_date": "2024-02-29", "payday_seconds": 32401})
	_expect(cfg, "2024-02-29T09:00:00", {"payday_seconds": 0})
	_expect(cfg, "2024-02-29T23:59:59", {"payday_date": "2024-02-29", "payday_seconds": 0})
	_expect(cfg, "2024-03-01T09:00:00", {"payday_date": "2024-03-31", "payday_seconds": 30 * DAY})
	cfg.payday = 1
	cfg.pay_time = "00:00"
	_expect(cfg, "2024-12-31T23:59:59", {"payday_date": "2025-01-01", "payday_seconds": 1})

	_expect(cfg, "2024-02-02T17:59:59", {"holiday_date": "2024-02-02", "holiday_seconds": 1})
	_expect(cfg, "2024-02-02T18:00:00", {"holiday_seconds": 0})
	_expect(cfg, "2024-02-04T12:00:00", {"holiday_seconds": 0})
	cfg.holiday = "2024-02-05"
	cfg.holiday_name = "旅行"
	_expect(cfg, "2024-02-04T23:59:59", {"holiday_date": cfg.holiday, "holiday_name": "旅行", "holiday_seconds": 1})
	_expect(cfg, "2024-02-05T14:00:00", {"holiday_seconds": 0, "state": "working", "fraction": 0.5})
	_expect(cfg, "2024-02-06T09:00:00", {"holiday_date": "2024-02-09", "holiday_seconds": 3 * DAY + 9 * 3600})
	cfg.holiday = ""
	cfg.weekdays = [1, 2, 3, 4, 5, 6, 7]
	_expect(cfg, "2024-02-04T12:00:00", {"holiday_seconds": -1})

	if _failures == 0:
		print("PASS desktop work clock")
	quit(0 if _failures == 0 else 1)
