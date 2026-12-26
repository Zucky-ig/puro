extends Node
## Dinleme tuşu, mikrofon, Whisper ve Ollama cevabı.

enum State { IDLE, LISTENING, WORKING }

const MAX_LISTEN_SEC := 45.0
const SPEECH_LEVEL := 0.018
const SILENCE_END := 0.75
const MIN_SPEECH_SEC := 0.22
const MAX_UTTER_SEC := 12.0
const PREROLL_SEC := 0.35
const OLLAMA_URL := "http://127.0.0.1:11434"
const WORK_TIMEOUT := 75.0

var state: State = State.IDLE
var _mic: AudioStreamPlayer
var _capture: AudioEffectCapture
var _frames: PackedVector2Array = PackedVector2Array()
var _listen_t := 0.0
var _helper_pid := -1
var _helper_key := -1
var _press_path := ""
var _stop_path := ""
var _press_seen := 0
var _last_toggle_ms := 0
var _http: HTTPRequest
var _tts_http: HTTPRequest
var _voice_player: AudioStreamPlayer
var _thread: Thread
var _whisper_text := ""
var _whisper_error := ""
var _whisper_done := false
var _model_name := ""
var _peak := 0.0
var _pending_user := ""
var _waiting_tags := false
var _hearing := false
var _speech_t := 0.0
var _silence_t := 0.0
var _cool_t := 0.0
var _preroll: PackedVector2Array = PackedVector2Array()
var _wake_scan := false
var _await_command := false
var _command_wait := 0.0
var _boot_t := 1.5
var _work_t := 0.0
var _reply_gen := 0
var _pending_tool: Dictionary = {}


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 180.0
	add_child(_http)
	_http.request_completed.connect(_on_ai_done)
	_tts_http = HTTPRequest.new()
	_tts_http.timeout = 60.0
	add_child(_tts_http)
	_tts_http.request_completed.connect(_on_tts_done)
	_voice_player = AudioStreamPlayer.new()
	add_child(_voice_player)
	_setup_mic()
	set_process_unhandled_input(true)
	_ensure_helper()


func _exit_tree() -> void:
	_stop_helper()
	if _thread and _thread.is_started():
		_thread.wait_to_finish()
	_stop_mic()


func _process(delta: float) -> void:
	_ensure_helper()
	_poll_helper()
	if _cool_t > 0.0:
		_cool_t = maxf(0.0, _cool_t - delta)
	if _boot_t > 0.0:
		_boot_t = maxf(0.0, _boot_t - delta)
		if state == State.IDLE:
			_drop_idle_audio(false)
		return
	if _await_command and state == State.IDLE and not _hearing:
		_command_wait -= delta
		if _command_wait <= 0.0:
			_fail("Seni duyamadım.")
	if state == State.WORKING:
		_work_t += delta
		if _work_t >= WORK_TIMEOUT:
			_fail("Cevap gelmedi.")
	if state == State.LISTENING:
		_pull_mic()
		_listen_t += delta
		if _listen_t >= MAX_LISTEN_SEC:
			_finish_listening()
		return
	if state == State.IDLE:
		_watch_auto(delta)


func _unhandled_input(event: InputEvent) -> void:
	if Global.capturing_listen_key:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == Global.listen_keycode or event.physical_keycode == Global.listen_keycode:
			_toggle_from_key()
			get_viewport().set_input_as_handled()


func _toggle_from_key() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_toggle_ms < 280:
		return
	_last_toggle_ms = now
	if get_tree().get_first_node_in_group("pet_app") == null:
		return
	if state == State.WORKING:
		return
	if state == State.LISTENING:
		_finish_listening()
	elif _hearing or _await_command:
		_await_command = false
		_finish_auto()
	else:
		_start_listening()


func _start_listening() -> void:
	var pet := _local_pet()
	if pet == null:
		return
	if pet.chat_bubble and pet.chat_bubble.has_method("is_composing") and pet.chat_bubble.is_composing():
		pet.chat_bubble.end_compose()
	_frames = PackedVector2Array()
	_peak = 0.0
	_listen_t = 0.0
	if _capture:
		_capture.clear_buffer()
	if _mic and not _mic.playing:
		_mic.play()
	if _mic == null or not _mic.playing:
		_show_hold("Mikrofon açılamadı.")
		return
	state = State.LISTENING
	if pet.mover and pet.mover.has_method("hold_facing_user"):
		pet.mover.hold_facing_user()
	_show_hold("Dinleniyor")


func _watch_auto(delta: float) -> void:
	if not Global.auto_listen or _local_pet() == null or _cool_t > 0.0 or (_voice_player and _voice_player.playing):
		_drop_idle_audio(not Global.auto_listen)
		return
	if _mic and not _mic.playing:
		_mic.play()
	if _mic == null or not _mic.playing:
		return
	var chunk := _take_chunk()
	if chunk.is_empty():
		if _hearing:
			_silence_t += delta
			if _silence_t >= SILENCE_END:
				_finish_auto()
		return
	var level := _chunk_level(chunk)
	if not _hearing:
		_push_preroll(chunk)
		if level >= SPEECH_LEVEL:
			_speech_t += delta
			if _speech_t >= MIN_SPEECH_SEC:
				_hearing = true
				_silence_t = 0.0
				_frames = _preroll.duplicate()
				_preroll = PackedVector2Array()
				_peak = 0.0
				_note_peak(_frames)
				if _await_command:
					_face_user()
					_show_hold("Dinleniyor")
		else:
			_speech_t = 0.0
		return
	_frames.append_array(chunk)
	_note_peak(chunk)
	if level >= SPEECH_LEVEL:
		_silence_t = 0.0
	else:
		_silence_t += delta
	var max_frames := int(AudioServer.get_mix_rate() * MAX_UTTER_SEC)
	if _silence_t >= SILENCE_END or _frames.size() >= max_frames:
		_finish_auto()


func _finish_auto() -> void:
	_hearing = false
	_speech_t = 0.0
	_silence_t = 0.0
	var spoken := _frames
	_frames = PackedVector2Array()
	_preroll = PackedVector2Array()
	if spoken.size() < int(AudioServer.get_mix_rate() * MIN_SPEECH_SEC):
		if _await_command:
			_fail("Seni duyamadım.")
		return
	_frames = spoken
	var wav_path := ProjectSettings.globalize_path("user://voice_listen.wav")
	var loud_enough := _write_wav(wav_path) and _peak >= 0.008
	_frames = PackedVector2Array()
	if _capture:
		_capture.clear_buffer()
	if not loud_enough:
		if _await_command:
			_fail("Seni duyamadım.")
		return
	state = State.WORKING
	_work_t = 0.0
	if _await_command:
		_await_command = false
		_wake_scan = false
		_face_user()
		_show_hold("Anlıyorum...")
		_run_whisper(wav_path, false)
	else:
		_wake_scan = true
		_run_whisper(wav_path, true)


func _drop_idle_audio(stop_mic: bool) -> void:
	_hearing = false
	_speech_t = 0.0
	_silence_t = 0.0
	_frames = PackedVector2Array()
	_preroll = PackedVector2Array()
	if _capture:
		var waiting := _capture.get_frames_available()
		if waiting > 0:
			_capture.get_buffer(waiting)
	if stop_mic:
		_stop_mic()


func _take_chunk() -> PackedVector2Array:
	if _capture == null:
		return PackedVector2Array()
	var available := _capture.get_frames_available()
	if available <= 0:
		return PackedVector2Array()
	return _capture.get_buffer(available)


func _chunk_level(chunk: PackedVector2Array) -> float:
	var level := 0.0
	var step := maxi(1, int(chunk.size() / 240))
	var i := 0
	while i < chunk.size():
		level = maxf(level, absf(chunk[i].x))
		level = maxf(level, absf(chunk[i].y))
		i += step
	return level


func _note_peak(chunk: PackedVector2Array) -> void:
	_peak = maxf(_peak, _chunk_level(chunk))


func _push_preroll(chunk: PackedVector2Array) -> void:
	_preroll.append_array(chunk)
	var keep := int(AudioServer.get_mix_rate() * PREROLL_SEC)
	if _preroll.size() > keep:
		_preroll = _preroll.slice(_preroll.size() - keep)


func _finish_listening() -> void:
	if state != State.LISTENING:
		return
	state = State.WORKING
	_work_t = 0.0
	_pull_mic()
	_stop_mic()
	_show_hold("Anlıyorum...")
	var wav_path := ProjectSettings.globalize_path("user://voice_listen.wav")
	if not _write_wav(wav_path) or _peak < 0.004:
		_fail("Seni duyamadım.")
		return
	_frames = PackedVector2Array()
	_wake_scan = false
	_run_whisper(wav_path, false)


func _run_whisper(wav_path: String, wake_scan: bool) -> void:
	var cli := _find_whisper_cli()
	var model := _find_wake_model() if wake_scan else _find_whisper_model()
	if cli.is_empty() or model.is_empty():
		_wake_scan = false
		_fail("Whisper bulunamadı. SES_KURULUM.txt dosyasına bak.")
		return
	_whisper_done = false
	_whisper_text = ""
	_whisper_error = ""
	_reply_gen += 1
	var gen := _reply_gen
	_thread = Thread.new()
	_thread.start(_whisper_job.bind(cli, model, wav_path, wake_scan, gen))


func _whisper_job(cli: String, model: String, wav_path: String, wake_scan: bool, gen: int) -> void:
	var output: Array = []
	var lang := "auto" if wake_scan else "tr"
	var args := ["-m", model, "-f", wav_path, "-l", lang, "-nt", "-np"]
	if wake_scan:
		args.append_array(["--prompt", "Hey Puro"])
	var code := OS.execute(cli, args, output, false, false)
	var text := ""
	for line in output:
		text += str(line)
	text = _clean_transcript(text)
	if code != 0 and text.is_empty():
		_whisper_error = "Whisper çalışmadı."
	elif text.is_empty():
		_whisper_error = "Seni duyamadım."
	else:
		_whisper_text = text
	_whisper_done = true
	call_deferred("_after_whisper", gen)


func _after_whisper(gen: int = -1) -> void:
	if gen >= 0 and gen != _reply_gen:
		return
	if state != State.WORKING:
		return
	if _thread and _thread.is_started():
		_thread.wait_to_finish()
	if _wake_scan:
		_wake_scan = false
		if not _whisper_error.is_empty():
			state = State.IDLE
			return
		var parsed := _wake_parse(_whisper_text)
		if not bool(parsed.get("hit", false)):
			state = State.IDLE
			return
		_face_user()
		var rest := str(parsed.get("rest", "")).strip_edges()
		if rest.is_empty():
			state = State.IDLE
			_await_command = true
			_command_wait = 10.0
			_show_hold("Efendim?")
			return
		_show_hold("Düşünüyorum...")
		_ask_ai(rest)
		return
	if not _whisper_error.is_empty():
		_fail(_whisper_error)
		return
	_show_hold("Düşünüyorum...")
	_ask_ai(_whisper_text)


func _wake_parse(text: String) -> Dictionary:
	var norm := _norm_wake(text)
	var re := RegEx.new()
	re.compile("(hey|hay|hei|ey)\\s+(puro|purro|puroo|pro|poro|buro|burro|pru)\\b")
	var found := re.search(norm)
	if found == null:
		var compact := norm.replace(" ", "")
		re.compile("(heypuro|heypurro|heypro|haypuro|haypro|heyporo)")
		found = re.search(compact)
		if found == null:
			return {"hit": false, "rest": ""}
		return {"hit": true, "rest": compact.substr(found.get_end()).strip_edges()}
	var rest := norm.substr(found.get_end()).strip_edges()
	if rest in ["lutfen", "lütfen", "ya", "be"]:
		rest = ""
	return {"hit": true, "rest": rest}


func _norm_wake(text: String) -> String:
	var lower := text.to_lower()
	lower = lower.replace("ü", "u").replace("ö", "o").replace("ş", "s").replace("ç", "c").replace("ğ", "g").replace("ı", "i").replace("â", "a")
	var out := ""
	for i in lower.length():
		var ch := lower.substr(i, 1)
		var code := ch.unicode_at(0)
		var letter := (code >= 97 and code <= 122) or (code >= 48 and code <= 57)
		out += ch if letter else " "
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.strip_edges()


func _face_user() -> void:
	var pet := _local_pet()
	if pet and pet.mover and pet.mover.has_method("hold_facing_user"):
		pet.mover.hold_facing_user()


func _hide_hold() -> void:
	var pet := _local_pet()
	if pet and pet.chat_bubble and pet.chat_bubble.has_method("hide_now"):
		pet.chat_bubble.hide_now()


func ask_user_text(user_text: String) -> void:
	if state == State.WORKING:
		return
	state = State.WORKING
	_work_t = 0.0
	_show_hold("Düşünüyorum...")
	_ask_ai(user_text)


func _ask_ai(user_text: String) -> void:
	state = State.WORKING
	_work_t = 0.0
	_pending_user = user_text
	var actions = load("res://Scripts/pet_actions.gd")
	if not _pending_tool.is_empty():
		if actions.confirm_yes(user_text):
			var confirmed: Dictionary = actions.run_tool(_pending_tool, true)
			_pending_tool = {}
			_succeed(str(confirmed.get("reply", "Tamam.")))
			return
		if actions.confirm_no(user_text):
			_pending_tool = {}
			_succeed("Tamam, dokunmadım.")
			return
		_pending_tool = {}
	if Global.ai_provider == "openai":
		if Global.ai_api_key.is_empty():
			_fallback_action(user_text, "API anahtarı yok. Ayarlardan gir.")
			return
		var openai_model := Global.ai_model if not Global.ai_model.is_empty() else "gpt-4o-mini"
		_post_openai(openai_model, user_text)
		return
	var model := Global.ai_model
	if model.is_empty():
		var err := _http.request(OLLAMA_URL + "/api/tags")
		if err != OK:
			_fallback_action(user_text, "Ollama açık değil. SES_KURULUM.txt dosyasına bak.")
			return
		_pending_user = user_text
		_waiting_tags = true
		return
	_post_chat(model, user_text)


func _chat_messages(user_text: String) -> Array:
	var who := Global.CharacterDB.display_name(Global.character_id)
	return [
		{
			"role": "system",
			"content": "Sen %s adında küçük bir masaüstü arkadaşısın. Türkçe konuş. Kullanıcının adı %s. %s" % [who, Global.username, load("res://Scripts/pet_actions.gd").tool_prompt()],
		},
		{"role": "user", "content": user_text},
	]


func _post_chat(model: String, user_text: String) -> void:
	var body := {
		"model": model,
		"stream": false,
		"think": false,
		"format": "json",
		"messages": _chat_messages(user_text),
	}
	var err := _http.request(
		OLLAMA_URL + "/api/chat",
		PackedStringArray(["Content-Type: application/json"]),
		HTTPClient.METHOD_POST,
		JSON.stringify(body)
	)
	if err != OK:
		_fallback_action(user_text, "Ollama açık değil. SES_KURULUM.txt dosyasına bak.")


func _post_openai(model: String, user_text: String) -> void:
	var body := {
		"model": model,
		"messages": _chat_messages(user_text),
	}
	var err := _http.request(
		"https://api.openai.com/v1/chat/completions",
		PackedStringArray([
			"Content-Type: application/json",
			"Authorization: Bearer %s" % Global.ai_api_key,
		]),
		HTTPClient.METHOD_POST,
		JSON.stringify(body)
	)
	if err != OK:
		_fallback_action(user_text, "OpenAI'ye bağlanılamadı.")


func _on_ai_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if state != State.WORKING:
		_waiting_tags = false
		return
	if _waiting_tags:
		_waiting_tags = false
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			_fallback_action(_pending_user, "Ollama açık değil. SES_KURULUM.txt dosyasına bak.")
			return
		_model_name = _pick_model(body.get_string_from_utf8())
		if _model_name.is_empty():
			_fail("Ollama modeli yok. SES_KURULUM.txt dosyasına bak.")
			return
		if Global.ai_model.is_empty():
			Global.ai_model = _model_name
		_post_chat(_model_name, _pending_user)
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fallback_action(_pending_user, "Yapay zeka cevap vermedi.")
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("Yapay zeka cevap vermedi.")
		return
	var reply := _reply_from(parsed)
	if reply.is_empty():
		_fail("Yapay zeka cevap vermedi.")
		return
	_apply_tool_reply(reply)


func _apply_tool_reply(reply: String) -> void:
	var actions = load("res://Scripts/pet_actions.gd")
	var call: Dictionary = actions.parse_tool(reply)
	if str(call.get("tool", "say")) == "say":
		_cool_t = 1.4
		_succeed(str(call.get("text", reply)))
		return
	var result: Dictionary = actions.run_tool(call, false)
	if bool(result.get("needs_confirm", false)):
		_pending_tool = call
	_cool_t = 1.4
	_succeed(str(result.get("reply", "Tamam.")))


func _fallback_action(user_text: String, fail_text: String) -> void:
	var action: Dictionary = load("res://Scripts/pet_actions.gd").try_handle(user_text)
	if bool(action.get("handled", false)):
		_succeed(str(action.get("reply", "Tamam.")))
		return
	_fail(fail_text)


func _reply_from(parsed: Dictionary) -> String:
	var message: Variant = parsed.get("message", {})
	if typeof(message) == TYPE_DICTIONARY:
		var local := str(message.get("content", "")).strip_edges()
		if not local.is_empty():
			return local
	var choices: Variant = parsed.get("choices", [])
	if typeof(choices) == TYPE_ARRAY and not choices.is_empty() and typeof(choices[0]) == TYPE_DICTIONARY:
		var choice_msg: Variant = choices[0].get("message", {})
		if typeof(choice_msg) == TYPE_DICTIONARY:
			return str(choice_msg.get("content", "")).strip_edges()
	return ""


func _pick_model(raw: String) -> String:
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return ""
	var models: Variant = parsed.get("models", [])
	if typeof(models) != TYPE_ARRAY:
		return ""
	var fallback := ""
	for item in models:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var name := str(item.get("name", ""))
		if name.is_empty():
			continue
		if fallback.is_empty():
			fallback = name
		var lower := name.to_lower()
		if lower.contains("coder"):
			continue
		if lower.begins_with("qwen3.8"):
			return name
		fallback = name
	return fallback


func _succeed(reply: String) -> void:
	state = State.IDLE
	_work_t = 0.0
	_await_command = false
	var pet := _local_pet()
	if pet and pet.has_method("show_voice_reply"):
		pet.show_voice_reply(reply)
	speak_text(reply)
	_release_pet()


func speak_text(text: String, force: bool = false) -> void:
	if text.strip_edges().is_empty():
		return
	if not force and not Global.voice_reply:
		return
	if Global.ai_api_key.is_empty():
		if force:
			_show_reply("Sesli cevap için API anahtarı gerekli.")
		return
	var body := {
		"model": "gpt-4o-mini-tts",
		"voice": Global.voice_name if not Global.voice_name.is_empty() else "marin",
		"input": text,
		"instructions": "Türkçe konuş. Sıcak, doğal ve net bir insan sesi kullan.",
	}
	_tts_http.request(
		"https://api.openai.com/v1/audio/speech",
		PackedStringArray([
			"Content-Type: application/json",
			"Authorization: Bearer %s" % Global.ai_api_key,
		]),
		HTTPClient.METHOD_POST,
		JSON.stringify(body)
	)


func _on_tts_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or body.is_empty():
		return
	var stream := AudioStreamMP3.new()
	stream.data = body
	_voice_player.stream = stream
	_voice_player.play()
	_cool_t = maxf(_cool_t, stream.get_length() + 0.6)
	var pet := _local_pet()
	if pet and pet.chat_bubble and pet.chat_bubble.has_method("keep_open"):
		pet.chat_bubble.keep_open(stream.get_length() + 0.8)


func _fail(text: String) -> void:
	state = State.IDLE
	_work_t = 0.0
	_reply_gen += 1
	_await_command = false
	_wake_scan = false
	_waiting_tags = false
	_pending_tool = {}
	_show_reply(text)
	_release_pet()


func _show_hold(text: String) -> void:
	var pet := _local_pet()
	if pet and pet.has_method("show_voice_hold"):
		pet.show_voice_hold(text)


func _show_reply(text: String) -> void:
	var pet := _local_pet()
	if pet and pet.has_method("show_voice_reply"):
		pet.show_voice_reply(text)


func _release_pet() -> void:
	var pet := _local_pet()
	if pet and pet.mover and pet.mover.has_method("release_hold"):
		pet.mover.release_hold()


func _local_pet() -> Node:
	var app := get_tree().get_first_node_in_group("pet_app")
	if app == null:
		return null
	return app.get_node_or_null("LocalPet")


func _setup_mic() -> void:
	var idx := AudioServer.get_bus_index("Record")
	if idx < 0:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "Record")
		AudioServer.set_bus_send(idx, "Master")
		var cap := AudioEffectCapture.new()
		cap.buffer_length = 0.4
		AudioServer.add_bus_effect(idx, cap)
	AudioServer.set_bus_send(idx, "")
	AudioServer.set_bus_volume_db(idx, 0.0)
	AudioServer.set_bus_mute(idx, true)
	_capture = AudioServer.get_bus_effect(idx, 0) as AudioEffectCapture
	_mic = AudioStreamPlayer.new()
	_mic.stream = AudioStreamMicrophone.new()
	_mic.bus = "Record"
	_mic.volume_db = 0.0
	add_child(_mic)


func _stop_mic() -> void:
	if _mic and _mic.playing:
		_mic.stop()


func _pull_mic() -> void:
	if _capture == null:
		return
	var available := _capture.get_frames_available()
	if available <= 0:
		return
	var chunk := _capture.get_buffer(available)
	_frames.append_array(chunk)
	_note_peak(chunk)


func _write_wav(path: String) -> bool:
	if _frames.size() < 800:
		return false
	var mix := int(AudioServer.get_mix_rate())
	var pcm := PackedByteArray()
	pcm.resize(_frames.size() * 2)
	for i in _frames.size():
		var sample := (_frames[i].x + _frames[i].y) * 0.5
		_peak = maxf(_peak, absf(sample))
		var v := int(clampf(sample, -1.0, 1.0) * 32767.0)
		pcm.encode_s16(i * 2, v)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var data_size := pcm.size()
	file.store_buffer("RIFF".to_ascii_buffer())
	file.store_32(36 + data_size)
	file.store_buffer("WAVE".to_ascii_buffer())
	file.store_buffer("fmt ".to_ascii_buffer())
	file.store_32(16)
	file.store_16(1)
	file.store_16(1)
	file.store_32(mix)
	file.store_32(mix * 2)
	file.store_16(2)
	file.store_16(16)
	file.store_buffer("data".to_ascii_buffer())
	file.store_32(data_size)
	file.store_buffer(pcm)
	return true


func _clean_transcript(text: String) -> String:
	var lines := text.split("\n")
	var kept: PackedStringArray = []
	for line in lines:
		var clean := str(line).strip_edges()
		if clean.is_empty():
			continue
		if clean.begins_with("whisper_") or clean.begins_with("ggml_") or clean.begins_with("main:") or clean.begins_with("read_audio_data"):
			continue
		if (clean.begins_with("(") and clean.ends_with(")")) or (clean.begins_with("[") and clean.ends_with("]")):
			continue
		kept.append(clean)
	return " ".join(kept).strip_edges()


func _voice_dirs() -> PackedStringArray:
	var dirs := PackedStringArray()
	var exe_dir := OS.get_executable_path().get_base_dir()
	dirs.append(exe_dir.path_join("ses"))
	dirs.append(exe_dir)
	dirs.append(OS.get_user_data_dir().path_join("ses"))
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	dirs.append(docs.path_join("Puro").path_join("ses"))
	dirs.append(ProjectSettings.globalize_path("res://ses"))
	return dirs


func _find_whisper_cli() -> String:
	for dir in _voice_dirs():
		for name in ["whisper-cli.exe", "whisper-cli", "main.exe"]:
			var path := dir.path_join(name)
			if FileAccess.file_exists(path):
				return path
		var nested := _find_named(dir, "whisper-cli.exe", 3)
		if not nested.is_empty():
			return nested
	return ""


func _find_named(dir: String, filename: String, depth: int) -> String:
	if depth < 0:
		return ""
	var direct := dir.path_join(filename)
	if FileAccess.file_exists(direct):
		return direct
	var access := DirAccess.open(dir)
	if access == null:
		return ""
	access.list_dir_begin()
	var name := access.get_next()
	while not name.is_empty():
		if access.current_is_dir() and not name.begins_with("."):
			var found := _find_named(dir.path_join(name), filename, depth - 1)
			if not found.is_empty():
				return found
		name = access.get_next()
	return ""


func _find_wake_model() -> String:
	var preferred := ["ggml-tiny.bin", "ggml-base.bin", "ggml-small.bin"]
	for dir in _voice_dirs():
		for name in preferred:
			var path := dir.path_join(name)
			if FileAccess.file_exists(path):
				return path
	return _find_whisper_model()


func _find_whisper_model() -> String:
	var preferred := ["ggml-small.bin", "ggml-base.bin", "ggml-medium.bin", "ggml-tiny.bin", "ggml-large-v3-turbo.bin"]
	for dir in _voice_dirs():
		for name in preferred:
			var path := dir.path_join(name)
			if FileAccess.file_exists(path):
				return path
		var found := _first_model_in(dir)
		if not found.is_empty():
			return found
	return ""


func _first_model_in(dir: String) -> String:
	var access := DirAccess.open(dir)
	if access == null:
		return ""
	access.list_dir_begin()
	var name := access.get_next()
	while not name.is_empty():
		if name.begins_with("ggml-") and name.ends_with(".bin") and not name.contains(".en"):
			return dir.path_join(name)
		name = access.get_next()
	return ""


func _ensure_helper() -> void:
	if OS.get_name() != "Windows":
		return
	var vk := _vk_for_key(Global.listen_keycode)
	if vk <= 0:
		return
	if _helper_pid > 0 and _helper_key == vk and OS.is_process_running(_helper_pid):
		return
	_stop_helper()
	_kill_old_watchers()
	_press_path = ProjectSettings.globalize_path("user://listen_press.txt")
	_stop_path = ProjectSettings.globalize_path("user://listen_stop.txt")
	if FileAccess.file_exists(_stop_path):
		DirAccess.remove_absolute(_stop_path)
	var script_path := ProjectSettings.globalize_path("user://listen_key_watch.ps1")
	var script := """
param([int]$Vk, [string]$PressPath, [string]$StopPath)
Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class PuroKey {
  [DllImport("user32.dll")]
  public static extern short GetAsyncKeyState(int vKey);
}
"@
$was = $false
while (-not (Test-Path -LiteralPath $StopPath)) {
  $down = ([PuroKey]::GetAsyncKeyState($Vk) -band 0x8000) -ne 0
  if ($down -and -not $was) {
    Add-Content -LiteralPath $PressPath -Value "1"
  }
  $was = $down
  Start-Sleep -Milliseconds 30
}
"""
	var file := FileAccess.open(script_path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(script)
	file.close()
	_press_seen = 0
	if FileAccess.file_exists(_press_path):
		DirAccess.remove_absolute(_press_path)
	_helper_pid = OS.create_process("powershell.exe", [
		"-NoProfile", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass",
		"-File", script_path, str(vk), _press_path, _stop_path
	])
	_helper_key = vk


func _kill_old_watchers() -> void:
	if OS.get_name() != "Windows":
		return
	OS.execute("powershell.exe", [
		"-NoProfile", "-WindowStyle", "Hidden", "-Command",
		"Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like '*listen_key_watch.ps1*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
	], [], false, false)


func _stop_helper() -> void:
	if not _stop_path.is_empty():
		var stop := FileAccess.open(_stop_path, FileAccess.WRITE)
		if stop:
			stop.store_string("1")
	if _helper_pid > 0 and OS.is_process_running(_helper_pid):
		OS.kill(_helper_pid)
	_helper_pid = -1
	_helper_key = -1


func _poll_helper() -> void:
	if _press_path.is_empty() or not FileAccess.file_exists(_press_path):
		return
	var file := FileAccess.open(_press_path, FileAccess.READ)
	if file == null:
		return
	var text := file.get_as_text()
	var count := text.count("1")
	if count > _press_seen:
		_press_seen = count
		if not Global.capturing_listen_key:
			_toggle_from_key()


func _vk_for_key(keycode: int) -> int:
	if keycode >= KEY_A and keycode <= KEY_Z:
		return keycode
	if keycode >= KEY_0 and keycode <= KEY_9:
		return keycode
	if keycode >= KEY_F1 and keycode <= KEY_F12:
		return 0x70 + (keycode - KEY_F1)
	match keycode:
		KEY_SPACE:
			return 0x20
		KEY_TAB:
			return 0x09
		KEY_ENTER:
			return 0x0D
		KEY_SHIFT:
			return 0x10
		KEY_CTRL:
			return 0x11
		KEY_ALT:
			return 0x12
		KEY_INSERT:
			return 0x2D
		KEY_DELETE:
			return 0x2E
		KEY_HOME:
			return 0x24
		KEY_END:
			return 0x23
		KEY_PAGEUP:
			return 0x21
		KEY_PAGEDOWN:
			return 0x22
		KEY_LEFT:
			return 0x25
		KEY_UP:
			return 0x26
		KEY_RIGHT:
			return 0x27
		KEY_DOWN:
			return 0x28
		_:
			return keycode if keycode > 0 and keycode < 256 else -1
