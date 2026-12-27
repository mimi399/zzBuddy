extends RefCounted

## 只显示相邻两次工作时钟采样间的真实增量，不自行计算薪资。
var _cfg := {}
var _day := 0
var _stamp := 0
var _highest_cents := 0
var _working := false


func reset() -> void:
	_cfg.clear()
	_working = false
	_highest_cents = 0


func advance(cfg: Dictionary, now: Dictionary, data: Dictionary) -> int:
	var stamp := Time.get_unix_time_from_datetime_dict(now)
	var day := stamp - posmod(stamp, 86400)
	var cents := int(data.today_cents)
	if day != _day or cfg != _cfg:
		_day = day
		_cfg = cfg.duplicate(true)
		_highest_cents = cents
		_working = false

	var elapsed := stamp - _stamp
	var earned := 0
	# 进入午休或下班时，快照仍可能包含最后一秒的收入。
	if _working and elapsed >= 1 and elapsed <= 3 and data.state in ["working", "break", "off"]:
		earned = maxi(0, cents - _highest_cents)
	_stamp = stamp
	_working = data.state == "working" and cfg.amount.to_float() > 0.0
	# 时钟回拨后，已显示过的分数不能再次发放。
	_highest_cents = maxi(_highest_cents, cents)
	return earned
