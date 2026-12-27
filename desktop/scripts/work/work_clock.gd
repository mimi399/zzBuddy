extends RefCounted

## 所有日期按本地日历，时间按墙钟计算。只用 Time 在公历日期与整数天之间换算，
## 不读取系统时间，也不将输入的本地时间再次转换时区。
const DAY := 86400
const MAX_CENTS := 9223372036854775807
const MONTH_DAYS := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]


static func defaults() -> Dictionary:
	return {
		"mode": "monthly", "amount": "", "payday": 10, "pay_time": "09:00",
		"start": "09:00", "end": "18:00", "break_start": "12:00", "break_end": "13:00",
		"weekdays": [1, 2, 3, 4, 5], "holiday": "", "holiday_name": "",
	}


static func validate(cfg: Dictionary) -> String:
	if cfg.get("mode") not in ["monthly", "daily"]:
		return "请选择月薪或日薪"
	if not cfg.get("amount") is String:
		return "薪资金额格式不正确"
	var cents := _parse_cents(cfg.amount)
	if cents == -1:
		return "请输入非负金额，最多保留两位小数，也可留空"
	@warning_ignore("integer_division")
	if cents < 0 or (cfg.mode == "daily" and cents > MAX_CENTS / 31):
		return "薪资金额过大"
	if not _whole_number(cfg.get("payday"), 31):
		return "发薪日应为 1 至 31 的整数"
	if _time(cfg.get("pay_time")) < 0:
		return "发薪时间请使用 24 小时制 HH:MM"
	var start := _time(cfg.get("start"))
	var finish := _time(cfg.get("end"))
	if start < 0 or finish < 0:
		return "上下班时间请使用 24 小时制 HH:MM"
	if start >= finish:
		return "下班时间应晚于上班时间，暂不支持跨天班次"
	if cfg.get("break_start") != "" or cfg.get("break_end") != "":
		var pause := _time(cfg.get("break_start"))
		var resume := _time(cfg.get("break_end"))
		if pause < 0 or resume < 0:
			return "午休起止时间请同时填写 HH:MM，或同时留空"
		if not (start < pause and pause < resume and resume < finish):
			return "午休应在上下班之间，结束时间应晚于开始时间"
	if not cfg.get("weekdays") is Array or cfg.weekdays.is_empty():
		return "请至少选择一个工作日"
	var seen := 0
	for weekday in cfg.weekdays:
		if not _whole_number(weekday, 7):
			return "工作日应为周一至周日"
		var bit := 1 << (int(weekday) - 1)
		if seen & bit:
			return "工作日不能重复"
		seen |= bit
	if not cfg.get("holiday") is String or (cfg.holiday != "" and not _valid_date(cfg.holiday)):
		return "请填写有效的假期日期 YYYY-MM-DD，或留空使用周休"
	if not cfg.get("holiday_name") is String:
		return "假期名称格式不正确"
	return ""


static func snapshot(cfg: Dictionary, now: Dictionary, amount_hidden := false) -> Dictionary:
	# 未通过校验的存档不参与计薪，仍提供可用的默认时钟。
	if not validate(cfg).is_empty():
		cfg = defaults()
	var year := int(now.year)
	var month := int(now.month)
	var day := int(now.day)
	var midnight := _midnight(year, month, day)
	var clock := int(now.get("hour", 0)) * 3600 + int(now.get("minute", 0)) * 60 + int(now.get("second", 0))
	var timestamp := midnight + clock
	# 1970-01-01 是周四。内部从周一的 0 开始，不依赖输入字典中的 weekday。
	@warning_ignore("integer_division")
	var weekday := posmod(midnight / DAY + 3, 7)
	var mask := 0
	for selected in cfg.weekdays:
		mask |= 1 << (int(selected) - 1)
	var scheduled := _works(mask, weekday)
	var workdays := 0
	var previous := 0
	for date in range(1, _month_length(year, month) + 1):
		if _works(mask, weekday + date - day):
			workdays += 1
			if date < day:
				previous += 1

	var start := _time(cfg.start)
	var finish := _time(cfg.end)
	var pause := _time(cfg.break_start)
	var resume := _time(cfg.break_end)
	var duration := finish - start - (resume - pause)
	var state := "rest"
	var worked := 0
	if scheduled:
		worked = clampi(clock - start, 0, finish - start) - clampi(clock - pause, 0, resume - pause)
		if clock < start:
			state = "before"
		elif clock >= finish:
			state = "off"
		elif pause <= clock and clock < resume:
			state = "break"
		else:
			state = "working"

	# 用累计工时四舍五入到分，再做日差额。月薪无法整除工作日时，尾差不会累积。
	var total := _parse_cents(cfg.amount)
	if cfg.mode == "daily":
		total *= workdays
	var month_cents := _prorate(total, previous * duration + worked, workdays * duration)
	var today_cents := month_cents - _prorate(total, previous, workdays)

	var routine := "work" if state == "working" else "rest"
	if clock >= 22 * 3600 or clock < 7 * 3600:
		routine = "sleep"
	# 以每个净工时的元数决定速度。两种薪制换算到相同时薪后，动作快慢一致。
	var tilling_speed := 1.0
	if not amount_hidden and not cfg.amount.is_empty():
		var paid_hours := float(workdays * duration) / 3600.0
		var hourly_rate := (float(total) / 100.0) / paid_hours
		tilling_speed = 0.75 + 0.95 * hourly_rate / (hourly_rate + 60.0)

	var payday := int(cfg.payday)
	var pay_date := _midnight(year, month, mini(payday, _month_length(year, month)))
	if pay_date < midnight:
		var next_month := month % 12 + 1
		var next_year := year + int(month == 12)
		pay_date = _midnight(next_year, next_month, mini(payday, _month_length(next_year, next_month)))

	var result := {
		"state": state, "routine": routine, "tilling_speed": tilling_speed,
		"today_cents": today_cents, "month_cents": month_cents,
		"fraction": float(worked) / duration, "end_seconds": maxi(0, finish - clock) if scheduled else 0,
		"payday_seconds": maxi(0, pay_date + _time(cfg.pay_time) - timestamp),
		"payday_date": Time.get_date_string_from_unix_time(pay_date),
		"holiday_seconds": -1, "holiday_date": "", "holiday_name": "周休",
		"workdays": workdays, "elapsed_days": previous + int(state == "off"),
	}
	if cfg.holiday != "":
		var date: String = cfg.holiday
		var holiday := _midnight(date.left(4).to_int(), date.substr(5, 2).to_int(), date.right(2).to_int())
		if holiday >= midnight:
			result.holiday_seconds = maxi(0, holiday - timestamp)
			result.holiday_date = date
			var label: String = cfg.holiday_name.strip_edges()
			result.holiday_name = label if not label.is_empty() else "假期"
			return result
	if cfg.weekdays.size() < 7:
		# 周休从连续工作日的最后一次下班开始；休息日向前找本次周休的起点。
		var offset := 0
		if scheduled:
			while _works(mask, weekday + offset + 1):
				offset += 1
		else:
			while not _works(mask, weekday + offset):
				offset -= 1
		var weekend := midnight + offset * DAY + finish
		result.holiday_seconds = maxi(0, weekend - timestamp)
		result.holiday_date = Time.get_date_string_from_unix_time(weekend)
	return result


static func _works(mask: int, weekday: int) -> bool:
	return (mask & (1 << posmod(weekday, 7))) != 0


static func _month_length(year: int, month: int) -> int:
	if month == 2 and year % 4 == 0 and (year % 100 != 0 or year % 400 == 0):
		return 29
	return MONTH_DAYS[month - 1]


static func _midnight(year: int, month: int, day: int) -> int:
	return Time.get_unix_time_from_datetime_dict({"year": year, "month": month, "day": day})


static func _valid_date(value: String) -> bool:
	if value.length() != 10 or value[4] != "-" or value[7] != "-":
		return false
	var year := value.left(4).to_int()
	var month := value.substr(5, 2).to_int()
	var day := value.right(2).to_int()
	return year >= 1 and month >= 1 and month <= 12 and day >= 1 and day <= _month_length(year, month) \
		and value == "%04d-%02d-%02d" % [year, month, day]


static func _time(value: Variant) -> int:
	if not value is String or value.length() != 5 or value[2] != ":":
		return -1
	var hour: int = value.left(2).to_int()
	var minute: int = value.right(2).to_int()
	if hour < 0 or hour > 23 or minute < 0 or minute > 59 or value != "%02d:%02d" % [hour, minute]:
		return -1
	return hour * 3600 + minute * 60


# JSON 读回的整数可能为 float，保留对这类配置的兼容。
static func _whole_number(value: Variant, maximum: int) -> bool:
	return (value is int or value is float) and value >= 1 and value <= maximum and value == int(value)


static func _parse_cents(value: String) -> int:
	if value.is_empty():
		return 0
	var point := value.find(".")
	var decimals := 0 if point < 0 else value.length() - point - 1
	if point == 0 or (point >= 0 and (decimals < 1 or decimals > 2)):
		return -1
	var cents := 0
	for i in value.length() + 2 - decimals:
		if i == point:
			continue
		var digit := value.unicode_at(i) - 48 if i < value.length() else 0
		if digit < 0 or digit > 9:
			return -1
		@warning_ignore("integer_division")
		if cents > (MAX_CENTS - digit) / 10:
			return -2
		cents = cents * 10 + digit
	return cents


# 先分离整数商和余数，避免直接将月薪乘以整月秒数而溢出。
static func _prorate(total: int, worked: int, duration: int) -> int:
	@warning_ignore("integer_division")
	return (total / duration) * worked + ((total % duration) * worked + duration / 2) / duration
