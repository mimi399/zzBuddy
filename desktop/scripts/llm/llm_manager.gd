extends Node

## LLM管理器
## Ollama 原生接口，以及 cc-omlx 配置对应的兼容接口。

signal response_received(response: Dictionary)
signal error_occurred(error_message: String)

## 配置
const DEFAULT_OLLAMA_URL: String = "http://localhost:11500"
const DEFAULT_MODEL: String = "qwen3:30b"
const CONFIG_PATH: String = "user://config.json"

## 当前设置
var api_url: String = DEFAULT_OLLAMA_URL
var model_name: String = DEFAULT_MODEL
var provider := "ollama"
var omlx_profile_path := OS.get_environment("USERPROFILE").path_join(".claude/settings-omlx.json")
var system_prompt: String = "/no_think\n你是小布，一只可爱的小狐狸桌面宠物。性格活泼、温暖、有点俏皮。\n直接回复，不要解释推理过程。\n回复格式(JSON，不要加markdown代码块)：\n{\"text\": \"说话内容\", \"emotion\": \"happy/sad/neutral/excited/scared\", \"action\": \"idle/jump/sit/follow/wander\"}"
var sprite_path: String = ""
var font_size: int = 0  # 0 = 自动

## 对话历史
var conversation_history: Array = []
const MAX_HISTORY: int = 10

## 状态
var is_busy: bool = false
var _cancelled: bool = false
var _pending_user := ""

## HTTP请求
var _http_request: HTTPRequest


func _ready() -> void:
	_http_request = HTTPRequest.new()
	_http_request.timeout = 60.0
	_http_request.max_redirects = 0
	add_child(_http_request)
	_http_request.request_completed.connect(_on_request_completed)
	load_config()
	print("[LLMManager] Ready. Model: %s, URL: %s" % [model_name, api_url])


func load_config() -> void:
	if not FileAccess.file_exists(CONFIG_PATH):
		return
	var file := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if not file:
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) == OK and json.data is Dictionary:
		var cfg: Dictionary = json.data
		provider = "omlx" if cfg.get("provider") == "omlx" else "ollama"
		api_url = cfg.get("api_url", DEFAULT_OLLAMA_URL)
		model_name = cfg.get("model", DEFAULT_MODEL)
		sprite_path = cfg.get("sprite_path", "")
		font_size = cfg.get("font_size", 0)
		if cfg.has("system_prompt"):
			system_prompt = cfg.get("system_prompt")
	print("[LLMManager] Config loaded: model=%s, url=%s" % [model_name, api_url])


func save_config() -> bool:
	var file := FileAccess.open(CONFIG_PATH, FileAccess.WRITE)
	if not file:
		push_error("[LLMManager] Failed to save config")
		return false
	var saved := file.store_string(JSON.stringify({
		"provider": provider,
		"api_url": api_url,
		"model": model_name,
		"system_prompt": system_prompt,
		"sprite_path": sprite_path,
		"font_size": font_size,
	}, "\t"))
	return saved


func _read_omlx() -> Dictionary:
	# 地址和认证信息来自同一份本地配置，不允许桌宠设置把凭据改发到其他服务。
	if not FileAccess.file_exists(omlx_profile_path):
		return {}
	var file := FileAccess.open(omlx_profile_path, FileAccess.READ)
	if not file or file.get_length() > 1048576:
		return {}
	var json := JSON.new()
	if json.parse(file.get_as_text().trim_prefix("\ufeff")) != OK or not json.data is Dictionary:
		return {}
	var env = json.data.get("env")
	if not env is Dictionary:
		return {}
	var base = env.get("ANTHROPIC_BASE_URL")
	var token = env.get("ANTHROPIC_AUTH_TOKEN")
	if not token is String or token.strip_edges().is_empty():
		token = env.get("ANTHROPIC_API_KEY", "")
	if not base is String or not token is String or not base.begins_with("http://") and not base.begins_with("https://"):
		return {}
	if token.strip_edges().is_empty() or "\r" in token or "\n" in token or "@" in base or "?" in base or "#" in base:
		return {}
	return {"url": base.strip_edges().trim_suffix("/"), "model": str(env.get("ANTHROPIC_MODEL", "")), "token": token.strip_edges()}


func omlx_defaults() -> Dictionary:
	var profile := _read_omlx()
	profile.erase("token")
	return profile


func omlx_models(endpoint: String) -> PackedStringArray:
	var ids := PackedStringArray()
	var profile := _read_omlx()
	if profile.is_empty() or profile.url != endpoint:
		return ids
	var request := HTTPRequest.new()
	request.timeout = 8.0
	request.max_redirects = 0
	request.body_size_limit = 1048576
	add_child(request)
	var headers := PackedStringArray(["Authorization: Bearer " + profile.token])
	if request.request(endpoint.trim_suffix("/v1") + "/v1/models", headers) == OK:
		var result: Array = await request.request_completed
		if result[0] == HTTPRequest.RESULT_SUCCESS and result[1] == 200:
			var json := JSON.new()
			if json.parse(result[3].get_string_from_utf8()) == OK and json.data is Dictionary and json.data.get("data") is Array:
				for item in json.data.data:
					if item is Dictionary and item.get("id") is String:
						var id: String = item.id
						if not id.is_empty() and id.length() <= 200 and not ids.has(id):
							ids.append(id)
					if ids.size() == 100:
						break
	request.queue_free()
	return ids


func _fail(message: String) -> void:
	_pending_user = ""
	is_busy = false
	error_occurred.emit(message)


func chat(user_message: String, override_system_prompt: String = "") -> void:
	"""发送消息到LLM并获取回复"""
	if is_busy:
		return
	is_busy = true
	_cancelled = false

	var prompt := override_system_prompt if not override_system_prompt.is_empty() else system_prompt
	var messages: Array = []
	if not prompt.is_empty():
		messages.append({"role": "system", "content": prompt})
	messages.append_array(conversation_history.slice(-MAX_HISTORY))
	messages.append({"role": "user", "content": user_message})
	_pending_user = user_message

	var request_data: Dictionary = {
		"model": model_name,
		"messages": messages,
		"stream": false,
	}

	var headers: PackedStringArray = ["Content-Type: application/json"]
	var base := api_url.trim_suffix("/")
	var url := base + "/api/chat"
	_http_request.timeout = 120.0 if provider == "omlx" else 60.0
	if provider == "omlx":
		var profile := _read_omlx()
		if profile.is_empty() or profile.url != base:
			_fail("cc-omlx profile missing or changed")
			return
		url = base.trim_suffix("/v1") + "/v1/chat/completions"
		headers.append("Authorization: Bearer " + profile.token)
		request_data.max_tokens = 768
		request_data.chat_template_kwargs = {"enable_thinking": false}
	else:
		request_data.think = false
		request_data.options = {"think": false}

	var json_data := JSON.stringify(request_data)
	print("[LLMManager] Sending request to %s..." % url)
	var err: int = _http_request.request(url, headers, HTTPClient.METHOD_POST, json_data)
	if err != OK:
		_fail("Failed to send request: error code %d" % err)


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	"""处理API响应"""
	var was_cancelled := _cancelled
	_cancelled = false
	is_busy = false

	if was_cancelled:
		return

	if result != HTTPRequest.RESULT_SUCCESS:
		_fail("Request failed with result: %d" % result)
		return

	if response_code != 200:
		_fail("LLM request failed: HTTP %d" % response_code)
		return

	var json: JSON = JSON.new()
	var parse_err: int = json.parse(body.get_string_from_utf8())
	if parse_err != OK or not (json.data is Dictionary):
		_fail("Failed to parse response JSON")
		return

	var response_data: Dictionary = json.data
	var message = response_data.get("message")
	if provider == "omlx":
		var choices = response_data.get("choices")
		if choices is Array and not choices.is_empty() and choices[0] is Dictionary:
			message = choices[0].get("message")
	var content = message.get("content") if message is Dictionary else null
	if not content is String or content.strip_edges().is_empty():
		_fail("Empty response from LLM")
		return

	# 尝试解析JSON响应
	var parsed_response: Dictionary = _parse_content(content)

	# 只把成功的一轮放进上下文，重试和取消不会重复提交上次输入。
	conversation_history.append({"role": "user", "content": _pending_user})
	_pending_user = ""
	conversation_history.append({
		"role": "assistant",
		"content": content
	})

	if conversation_history.size() > MAX_HISTORY:
		conversation_history = conversation_history.slice(-MAX_HISTORY)
	response_received.emit(parsed_response)


func _parse_content(content: String) -> Dictionary:
	"""解析LLM返回的内容，尝试提取JSON"""
	var cleaned: String = content

	# 剥离 <think>...</think> 块（qwen3 thinking 模式）
	var think_start: int = cleaned.find("<think>")
	while think_start != -1:
		var think_end: int = cleaned.find("</think>", think_start)
		if think_end == -1:
			break
		cleaned = cleaned.left(think_start) + cleaned.substr(think_end + 8)
		think_start = cleaned.find("<think>")
	cleaned = cleaned.strip_edges()

	# 剥离 markdown 代码块 ```json ... ``` 或 ``` ... ```
	if cleaned.begins_with("```"):
		var newline: int = cleaned.find("\n")
		var end_fence: int = cleaned.rfind("```")
		if newline != -1 and end_fence > newline:
			cleaned = cleaned.substr(newline + 1, end_fence - newline - 1).strip_edges()

	# 尝试直接解析为JSON
	var json: JSON = JSON.new()
	if json.parse(cleaned) == OK and json.data is Dictionary:
		return json.data

	# 思考内容在 JSON 前面时（无 <think> 标签），提取第一个 { ... } 块
	var brace_start: int = cleaned.find("{")
	if brace_start != -1:
		var brace_end: int = cleaned.rfind("}")
		if brace_end > brace_start:
			var json2: JSON = JSON.new()
			if json2.parse(cleaned.substr(brace_start, brace_end - brace_start + 1)) == OK and json2.data is Dictionary:
				return json2.data

	# 完全无法解析：取最后一个非空行（通常是模型在思考后输出的实际回复）
	var lines := cleaned.split("\n")
	for i in range(lines.size() - 1, -1, -1):
		var line := lines[i].strip_edges()
		if not line.is_empty() and not line.begins_with("{") and not line.begins_with("好的，"):
			return {"text": line, "emotion": "neutral", "action": "idle"}

	return {"text": "...", "emotion": "neutral", "action": "idle"}


func cancel() -> void:
	"""取消当前请求"""
	if not is_busy:
		return
	_cancelled = true
	_http_request.cancel_request()
	is_busy = false
	_pending_user = ""


func clear_history() -> void:
	"""清空对话历史"""
	conversation_history.clear()
	_pending_user = ""
