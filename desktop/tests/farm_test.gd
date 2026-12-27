extends SceneTree

## 用演示排班和本地时钟快照验证每一锄，渲染时指定 ZZBUDDY_FARM_PREVIEW。
const Clock = preload("res://scripts/work/work_clock.gd")
const Tilling = preload("res://scripts/pet/pet_tilling.gd")
const Motion = preload("res://scripts/pet/tilling_motion.gd")
const START := "2026-06-16T15:23:17"
var viewport := SubViewport.new()
var output := OS.get_environment("ZZBUDDY_FARM_PREVIEW")
var render := not output.is_empty() and DisplayServer.get_name() != "headless"
var work
var _now: Dictionary
var _failed := false

func _initialize() -> void:
	_run.call_deferred()

func _check(test: bool, reason: String) -> void:
	if not test:
		push_error(reason)
		_failed = true

func _at(stamp: String, offset := 0) -> Dictionary:
	return Time.get_datetime_dict_from_unix_time(Time.get_unix_time_from_datetime_string(stamp) + offset)

func _sample(now: Dictionary) -> void:
	_now = now
	work.render_at(now)

func _run() -> void:
	viewport.size = Vector2i(3840, 2160)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var bg := ColorRect.new()
	bg.size = Vector2(920, 794)
	bg.color = Color("#dcebe4")
	viewport.add_child(bg)
	var pet = load("res://scenes/desktop_pet.tscn").instantiate()
	work = pet.get_node("ChatUI/Panel").work
	_now = _at(START)
	work.now_provider = func(): return _now
	work.config_path = "user://farm-test-%d.cfg" % OS.get_process_id()
	viewport.add_child(pet)
	viewport.size = Vector2i(920, 794)
	pet.pet_body.position = Vector2(751, 658)
	_check(pet._routine == "work" and not pet.tilling.visible and not work.timer.is_stopped(), "自动模式在桌面读取作息，打开工作卡片才挥锄")
	pet.ui.open("work")
	work.timer.stop()
	work.cfg = Clock.defaults()
	work.cfg.amount = "18480"
	work.cfg.payday = 25
	work.cfg.pay_time = "10:30"
	work.cfg.holiday_name = "海边旅行"
	work.cfg.holiday = "2026-06-19"
	work._configured = true
	_check(pet._farm_mode == pet.Farm.Mode.AUTO, "默认应随工作时钟耕地")
	_sample(_at(START))
	_check(work.farm._gain == "" and not work.farm._coin, "首次打开不能弹出此前累计的薪资")
	_check(pet._tilling_active and not work.farm.is_processing() and not work.mini_farm.is_processing(), "工作时由桌宠推进挥锄，无收入时卡片不应自行计时")
	await process_frame
	_check(pet.tilling.visible and pet.art._tilling, "工作中的小布本体应握锄")
	pet._till(0.0, 0.0, 0)
	var strike: Transform2D = pet.tilling.hoe
	_check((strike * Tilling.BLADE).is_equal_approx(Tilling.HIT), "锄刃必须落在翻土点")
	for stroke in Motion.SEQUENCE.size():
		var kind := Motion.action_for(stroke)
		_check(strike.is_equal_approx(Motion.hoe_pose(1.0, kind)), "不同挥锄动作应衔接到同一个触地点")
		_check(strike.is_equal_approx(Motion.hoe_pose(0.0, kind)), "每种动作都应从同一握柄位置开始")
	_check((Motion.hoe_pose(Motion.SECOND_HIT, Motion.Action.DOUBLE) * Tilling.BLADE).is_equal_approx(Motion.SECOND_POINT), "第二次轻点应落在独立的触地点")
	var raked := Motion.hoe_pose(0.47, Motion.Action.RAKE) * Tilling.BLADE
	_check(is_equal_approx(raked.y, Tilling.HIT.y) and raked.x < Tilling.HIT.x - 30, "横耙应贴地拉出一道土垄")
	var head_at_hit: Vector2 = pet.art._head.global_position
	pet._till(0.65, 0.65, Motion.SEQUENCE.find(Motion.Action.HEAVY))
	_check(pet.art._head.global_position.y < head_at_hit.y - 12, "重锄蓄力时小布本体应抬头腾空")
	_check((pet.tilling.hoe * Tilling.BLADE).y < -60, "重锄蓄力时应将锄头举过头顶")
	_check(pet.art._body.rotation < 0 and pet.art._feet[0].rotation < 0, "起跳时应后仰并蹬腿")
	_check_speed(pet)
	pet.ui.open("chat")
	_check(not pet._tilling_active and not pet.tilling.visible, "自动模式离开工作页应收锄")
	pet.ui.open("work")
	await create_timer(0.18).timeout
	var previous: int = Clock.snapshot(work.cfg, _at(START)).today_cents
	for frame in 120 if render else 60:
		if frame % 30 == 0:
			var now := _at(START, 1 + floori(frame / 30.0))
			var cents: int = Clock.snapshot(work.cfg, now).today_cents
			_sample(now)
			_check(work.farm._gain == "+" + work.money(cents - previous).replace(" ", ""), "金币金额需要和本次计薪增量一致")
			_check(work._today.text == work.money(cents), "今日金额和时钟不一致")
			previous = cents
		if render:
			await RenderingServer.frame_post_draw
			var image := viewport.get_texture().get_image()
			_check(image.save_png(output.path_join("frame-%03d.png" % frame)) == OK, "导出帧失败")
		await process_frame
	work.amount_hidden = true
	_sample(_at(START, 5))
	_check(work.farm._gain == "" and "•" in work._today.text and "•" in work._month.text, "隐藏模式不能显示收入")
	work._pin_button.pressed.emit()
	work.timer.stop()
	_sample(_at(START, 6))
	_check(work.mini_farm._gain == "" and "•" in work._mini_today.text and not work.farm.is_processing(), "迷你模式和主界面必须同步隐藏金额")
	work.amount_hidden = false
	_sample(_at(START, 7))
	_check(work.mini_farm._gain.begins_with("+") and work.mini_farm.is_processing(), "迷你卡片漏掉了耕地收入")
	_check(pet.art._tilling and pet.tilling.visible, "迷你模式也应驱动小布本人")
	await create_timer(0.33).timeout
	_check(is_equal_approx(work.mini_farm._loop_elapsed, pet.tilling._elapsed) and work.mini_farm._loop_stroke == pet.tilling._stroke, "迷你田地应跟随桌宠实际动作与速度")
	if render:
		await RenderingServer.frame_post_draw
		var mini := viewport.get_texture().get_image().get_region(Rect2i(558, 198, 362, 560))
		_check(mini.save_png(output.path_join("mini.png")) == OK, "迷你截图失败")
	_check(Rect2(Vector2.ZERO, viewport.size).encloses(work.mini.get_rect()), "迷你模式越界")
	pet.ui.open("work")
	work.timer.stop()
	work._pin_button.pressed.emit()
	for stamp in ["2026-06-16T12:30:00", "2026-06-16T19:00:00", "2026-06-21T12:00:00"]:
		_sample(_at(stamp))
		_check(not work.farm.is_processing() and not work.farm._coin and work.farm._gain.is_empty(), "非工作时段应静止")
		_check(pet._routine == "rest" and not pet.tilling.visible and not pet.art._tilling, "非工作时段小布应收锄休息")
	await _toggle_from_field(pet)
	_sample(_at("2026-06-22T11:59:59"))
	_sample(_at("2026-06-22T12:00:00"))
	_check(work.farm._last_hit and work.farm._coin, "午休前最后一锄仍应展示当秒收入")
	work.farm._process(0.95)
	_check(not work.farm.is_processing() and work.farm._gain.is_empty(), "最后一锄结束后要停止绘制并清空金额")
	work.cfg.amount = ""
	_sample(_at(START))
	_sample(_at(START, 1))
	_check(not work.farm._coin and work.farm._gain.is_empty(), "未填写薪资时不能发放金币")
	pet.ui.open("chat")
	_check(not work.farm.is_processing() and not work.mini_farm.is_processing(), "离开工作时钟应该停止渲染")
	_check(not pet.art._tilling and not pet.tilling.visible, "聊天时应收锄")
	await _manual(pet)
	await _check_panel_and_tool(pet)
	if not _failed:
		print("PASS scheduled pet tilling, four strokes, pay speed and privacy, rest, sleep, mini and skins")
	quit(1 if _failed else 0)

func _check_speed(pet) -> void:
	var amount: String = work.cfg.amount
	# 相同的动画步长，比较桌宠实际积分的拍数。
	work.cfg.amount = "100"
	_sample(_now)
	var before: float = pet._farm_clock
	pet._process(0.1)
	var slow: float = pet._farm_clock - before
	work.cfg.amount = "100000"
	_sample(_now)
	before = pet._farm_clock
	pet._process(0.1)
	_check(pet._farm_clock - before > slow and pet._tilling_speed > 1.0, "相同时间内高薪应挥锄更快")
	work.amount_hidden = true
	_sample(_now)
	before = pet._farm_clock
	pet._process(0.1)
	_check(is_equal_approx(pet._farm_clock - before, 0.1) and is_equal_approx(pet._tilling_speed, 1), "隐藏收入应立即使用固定速率")
	work.cfg.amount = amount
	work.amount_hidden = false
	_sample(_now)

func _click_field() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	work.farm._gui_input(event)

func _expect_movement(pet, context: String) -> void:
	await create_timer(0.10).timeout
	var phase: float = pet.tilling.phase
	await create_timer(0.25).timeout
	_check(pet._farm_mode == pet.Farm.Mode.CONTINUOUS and pet.tilling.visible and pet.art._tilling, context + "应保持持续耕地")
	_check(not is_equal_approx(pet.tilling.phase, phase), context + "锄头应继续运动")

func _toggle_from_field(pet) -> void:
	_click_field()
	await create_timer(0.2).timeout
	_check(pet._farm_mode == pet.Farm.Mode.CONTINUOUS and pet._routine == "rest" and not pet.tilling.visible, "休息日开启持续模式应等待开工")
	_check(not work.farm._coin and work.farm._gain.is_empty(), "休息日不产生收入")
	_sample(_at("2026-06-22T11:59:58"))
	await _expect_movement(pet, "次日上班后")
	_sample(_at("2026-06-22T11:59:59"))
	_check(work.farm._coin and work.farm._gain.begins_with("+"), "持续模式下工作时钟应独立计薪")
	_sample(_at("2026-06-22T12:00:00"))
	_check(work.farm._last_hit and work.farm._coin, "持续耕地期间的最后一锄应照常结算")
	await create_timer(1.05).timeout
	_check(pet._routine == "rest" and not pet.tilling.visible and not pet.art._tilling, "午休应收锄")
	work._pin_button.pressed.emit()
	work.timer.stop()
	_sample(_at("2026-06-22T12:00:05"))
	_check(not pet.tilling.visible and pet._routine == "rest", "迷你卡片应遵循午休")
	_sample(_at("2026-06-22T13:00:00"))
	await _expect_movement(pet, "迷你卡片午休结束后")
	pet.ui.open("work")
	work.timer.stop()
	work._pin_button.pressed.emit()
	_sample(_at(START))
	_click_field()
	_sample(_at(START, 1))
	await create_timer(0.30).timeout
	_check(work.farm._coin and work.farm._gain.begins_with("+"), "停止动作后仍应计薪")
	_check(pet._farm_mode == pet.Farm.Mode.STOPPED and not pet.tilling.visible and not pet.art._tilling, "再点农田应停止，工作刻度不能重新举锄")
	_sample(_at("2026-06-22T20:00:00"))
	_sample(_at("2026-06-23T09:00:00"))
	await process_frame
	_check(not pet.tilling.visible and pet._farm_mode == pet.Farm.Mode.STOPPED, "主动停止后次日开工应保持停止")

func _manual(pet) -> void:
	work.cfg.amount = "18480"
	work.amount_hidden = true
	_sample(_at(START))
	work.timer.start()
	pet.pet_body.position = Vector2(420, 400)
	pet.ui.show_menu(false, false)
	pet.ui._farm_button.pressed.emit()
	await create_timer(0.77).timeout
	_check(not pet.ui.visible and pet.tilling.visible and pet.art._tilling, "右键耕地不依赖卡片")
	_check(not work.timer.is_stopped() and pet.state_timer.is_stopped(), "收起卡片时作息时钟应继续运行，桌宠应原地耕地")
	_check(is_equal_approx(pet._tilling_speed, 1.0), "动作采样应使用固定的每秒一锄")
	var seen_actions := {}
	for frame in 120:
		seen_actions[pet.tilling.action] = true
		if render:
			await RenderingServer.frame_post_draw
			var image := viewport.get_texture().get_image().get_region(Rect2i(280, 265, 340, 270))
			_check(image.save_png(output.path_join("pet-%03d.png" % frame)) == OK, "导出本体帧失败")
		await process_frame
	_check(seen_actions.size() == Motion.SEQUENCE.size(), "四秒内应轮到全部四种耕地动作")
	await _check_rest_and_sleep(pet)
	for page in ["chat", "settings", "menu"]:
		pet.ui.open(page)
		await _expect_movement(pet, "切换到 %s 后" % page)
	pet.ui.hide_window()
	await _expect_movement(pet, "收起面板后")
	pet._action("jump")
	await create_timer(0.42).timeout
	await _expect_movement(pet, "跳跃落地后")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = pet.pet_body.position
	pet._input(click)
	var drag := InputEventMouseMotion.new()
	drag.position = Vector2(viewport.size.x - 1, 350)
	pet._input(drag)
	await process_frame
	_check(not pet.tilling.visible and pet.art._dragging, "拖动时应先放下锄头")
	click.pressed = false
	click.position = drag.position
	pet._input(click)
	await create_timer(0.1).timeout
	_check(pet.tilling.visible and pet.tilling.scale.x < 0, "靠近右边缘应转向可用空间")
	_check(pet.tilling.to_global(Tilling.HIT).x < pet.pet_body.position.x, "翻土点应跟随转向")
	await _expect_movement(pet, "拖动松手后")
	for id in pet.art.PALETTES:
		pet._apply_skin(id)
		await create_timer(0.08).timeout
		_check(pet.art._tilling and pet.art._skin == id and pet.art.visible, "内置皮肤均应使用本体骨架")
	pet._apply_skin("", load("res://icon.svg"))
	await create_timer(0.1).timeout
	_check(pet._sprite.visible and not pet.art.visible and not pet._sprite.position.is_zero_approx(), "自定义皮肤应跟随动作")
	_sample(_at("2026-06-23T22:00:00"))
	await create_timer(0.12).timeout
	_check(not pet.tilling.visible and pet._sprite.visible and pet._sprite.rotation < -0.1, "自定义皮肤夜间应收锄并躺下")
	_sample(_at("2026-06-24T09:00:00"))
	await create_timer(0.12).timeout
	_check(pet.tilling.visible and pet._sprite.visible, "自定义皮肤开工应恢复动作")
	click.button_index = MOUSE_BUTTON_RIGHT
	click.position = pet.pet_body.position
	click.pressed = true
	pet._input(click)
	_check(pet.ui._farm_button.text == "停止耕地", "菜单应提供停止入口")
	pet.ui._farm_button.pressed.emit()
	await process_frame
	_check(not pet.tilling.visible and pet._farm_mode == pet.Farm.Mode.STOPPED and not pet.state_timer.is_stopped(), "收锄后应恢复待机")
	_check(pet._sprite.position.is_zero_approx() and is_zero_approx(pet._sprite.rotation), "自定义皮肤应复位")

func _check_rest_and_sleep(pet) -> void:
	# 卡片均隐藏时只更新假时钟，经过真实的 Timer.timeout 接收下班通知。
	_now = _at("2026-06-22T19:00:00")
	await create_timer(1.6).timeout
	_check(not pet.ui.visible and pet._routine == "rest" and not pet.tilling.visible, "收起面板后仍应按时下班")
	_check(pet.art._sitting > 0.8 and not pet.art._doze.visible, "下班应坐下休息")
	await _capture_posture("rest")
	_sample(_at("2026-06-22T22:00:00"))
	await create_timer(0.8).timeout
	_check(pet._routine == "sleep" and pet.art._sleeping > 0.8 and pet.art._doze.visible, "22 点应蜷起身体打盹")
	_check(not pet.tilling.visible and pet.state_timer.is_stopped(), "睡眠时不应耕地或走动")
	await _capture_posture("sleep")
	_sample(_at("2026-06-23T06:59:59"))
	_check(pet._routine == "sleep", "7 点前仍应睡觉")
	_sample(_at("2026-06-23T07:00:00"))
	_check(pet._routine == "rest" and not pet.tilling.visible, "7 点醒来，开工前仍应休息")
	_sample(_at("2026-06-23T09:00:00"))
	await _expect_movement(pet, "次日开工后")

func _capture_posture(label: String) -> void:
	if render:
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image().get_region(Rect2i(280, 265, 340, 270))
		_check(image.save_png(output.path_join(label + ".png")) == OK, "导出作息画面失败")

func _check_panel_and_tool(pet) -> void:
	var scale_factor: float = pet._style.scale
	viewport.size = Vector2i(Vector2(760, 610) * scale_factor)
	pet.pet_body.position = Vector2(400, 400) * scale_factor
	pet.ui.open("work")
	_click_field()
	await create_timer(0.3).timeout
	var panel: Rect2 = pet.ui.get_rect()
	_check(panel.has_point(pet.pet_body.position), "复现小窗口的面板边缘压住桌宠中心")
	var hit: Vector2 = pet.tilling.to_global(Tilling.HIT)
	_check(pet.tilling.scale.x > 0 and not panel.has_point(hit), "面板压在左侧时应向露出的右侧挥锄")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = pet.pet_body.position + Vector2(38, 0) * scale_factor
	pet._input(press)
	var drag := InputEventMouseMotion.new()
	drag.position = press.position + Vector2(65, 0) * scale_factor
	pet._input(drag)
	await create_timer(0.15).timeout
	_check(not pet.tilling.visible and work.farm._loop_elapsed == -1, "拖动收锄时工作卡片应停止扬土")
	press.pressed = false
	press.position = drag.position
	pet._input(press)
	await create_timer(0.10).timeout
	_check(pet.tilling.visible and work.farm._loop_elapsed > -1, "拖动松手后田地应与锄头一起恢复")
	pet._react("excited", "jump")
	await create_timer(0.1).timeout
	_check(not pet.tilling.visible and work.farm._loop_elapsed == -1, "跳跃收锄时卡片应停止扬土")
	await create_timer(0.3).timeout
	_check(pet.tilling.visible and is_equal_approx(work.farm._loop_elapsed, pet.tilling._elapsed), "落地后卡片应重新跟随锄头")
