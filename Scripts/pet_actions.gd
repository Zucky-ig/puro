class_name PetActions
extends RefCounted
## Konuşulan isteği bilgisayarda uygular: uygulama açma ve Discord mesajı.

const CHROME := "C:/Program Files/Google/Chrome/Application/chrome.exe"


static func try_handle(raw: String) -> Dictionary:
	var text := raw.strip_edges()
	if text.is_empty():
		return {"handled": false, "reply": ""}
	var message := _parse_message(text)
	if not message.is_empty():
		return _send_discord(str(message.get("who", "")), str(message.get("body", "")))
	var opened := _parse_open(text)
	if not opened.is_empty():
		return _open_target(opened)
	return {"handled": false, "reply": ""}


static func _parse_message(text: String) -> Dictionary:
	var norm := _norm(text)
	var re := RegEx.new()
	re.compile("(?:discord(?:\\s*(?:dan|tan))?\\s+)?(.+?)\\s+(?:ye|ya|e|a)\\s+(.+)\\s+(?:gonder|yaz|ilet|at|de|soyle)$")
	var found := re.search(norm)
	var who := ""
	var body := ""
	if found:
		who = found.get_string(1).strip_edges()
		body = found.get_string(2).strip_edges()
	else:
		re.compile("(?:discord(?:\\s*(?:dan|tan))?\\s+)?(.+?)\\s+(?:ye|ya|e|a)\\s+(?:bir\\s+)?(?:mesaj\\s+)?(?:gonder|yaz|ilet|at|de|soyle)\\s+(.+)")
		found = re.search(norm)
		if found == null:
			return {}
		who = found.get_string(1).strip_edges()
		body = found.get_string(2).strip_edges()
	who = _clean_who(who)
	if who.is_empty() or body.is_empty():
		return {}
	if who in ["bana", "sana", "ona", "bize"]:
		return {}
	var original := _original_message(text, who)
	if not original.is_empty():
		who = str(original.get("who", who))
		body = str(original.get("body", body))
	return {"who": who, "body": body}


static func _parse_open(text: String) -> String:
	var norm := _norm(text)
	if not _wants_open(norm):
		return ""
	var kept: PackedStringArray = []
	var drop := ["lutfen", "bana", "hemen", "misin", "musun", "bir", "uygulamasini", "uygulamayi", "oyunu", "acar", "girebilir", "acabilir", "baslat", "calistir", "gir", "ac", "acsana"]
	for word in norm.split(" ", false):
		if word in drop:
			continue
		kept.append(word)
	var target := " ".join(kept)
	for suffix in ["yi", "yu", "ya", "ye", "ni", "nu", "i", "u", "a", "e"]:
		if target.ends_with(" " + suffix):
			target = target.substr(0, target.length() - suffix.length() - 1).strip_edges()
			break
	return target


static func _wants_open(norm: String) -> bool:
	if norm.contains("acar misin") or norm.contains("girebilir misin") or norm.contains("acabilir misin"):
		return true
	for word in norm.split(" ", false):
		if word in ["ac", "baslat", "calistir", "gir", "acsana"]:
			return true
	return false


static func _open_target(target: String) -> Dictionary:
	if target.contains("minecraft") or target.contains("maynkraft") or target.contains("tlauncher"):
		return _launch_minecraft()
	if target.contains("chrome") or target.contains("tarayici") or target == "google":
		var url := _url_in(target)
		return _launch_chrome(url)
	if target.contains("youtube"):
		return _launch_chrome("https://www.youtube.com")
	if target.contains("discord"):
		return _launch_discord()
	if target.contains("steam"):
		return _launch_shortcut("steam", "Steam")
	var shortcut := _find_shortcut(target)
	if shortcut.is_empty():
		return {"handled": true, "reply": "%s uygulamasını bulamadım." % target}
	var err := OS.shell_open(shortcut)
	if err != OK:
		return {"handled": true, "reply": "%s açılamadı." % target}
	return {"handled": true, "reply": "%s açılıyor." % target}


static func _launch_minecraft() -> Dictionary:
	var candidates := [
		OS.get_environment("APPDATA").path_join(".minecraft").path_join("TLauncher.exe"),
		"C:/ProgramData/Microsoft/Windows/Start Menu/Programs/TLauncher/TLauncher.lnk",
		OS.get_environment("LOCALAPPDATA").path_join("ForestCraft").path_join("Prism").path_join("prismlauncher.exe"),
		OS.get_environment("LOCALAPPDATA").path_join("Programs").path_join("CurseForge Windows").path_join("CurseForge.exe"),
	]
	for path in candidates:
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			if path.ends_with(".lnk"):
				if OS.shell_open(path) == OK:
					return {"handled": true, "reply": "Minecraft açılıyor."}
			elif OS.create_process(path, []) > 0:
				return {"handled": true, "reply": "Minecraft açılıyor."}
	if OS.shell_open("minecraft:") == OK:
		return {"handled": true, "reply": "Minecraft açılıyor."}
	return {"handled": true, "reply": "Minecraft başlatıcısını bulamadım."}


static func _launch_chrome(url: String) -> Dictionary:
	if not FileAccess.file_exists(CHROME):
		return {"handled": true, "reply": "Chrome bulunamadı."}
	var args: PackedStringArray = []
	if not url.is_empty():
		args.append(url)
	if OS.create_process(CHROME, args) <= 0:
		return {"handled": true, "reply": "Chrome açılamadı."}
	if url.is_empty():
		return {"handled": true, "reply": "Chrome açılıyor."}
	return {"handled": true, "reply": "Chrome'da açıyorum."}


static func _launch_discord() -> Dictionary:
	var exe := _discord_exe()
	if exe.is_empty():
		return {"handled": true, "reply": "Discord bulunamadı."}
	if OS.create_process(exe, []) <= 0:
		return {"handled": true, "reply": "Discord açılamadı."}
	return {"handled": true, "reply": "Discord açılıyor."}


static func _launch_shortcut(query: String, label: String) -> Dictionary:
	var shortcut := _find_shortcut(query)
	if shortcut.is_empty():
		return {"handled": true, "reply": "%s bulunamadı." % label}
	if OS.shell_open(shortcut) != OK:
		return {"handled": true, "reply": "%s açılamadı." % label}
	return {"handled": true, "reply": "%s açılıyor." % label}


static func _send_discord(who: String, body: String) -> Dictionary:
	var exe := _discord_exe()
	if exe.is_empty():
		return {"handled": true, "reply": "Discord bulunamadı."}
	if OS.create_process(exe, []) <= 0:
		return {"handled": true, "reply": "Discord açılamadı."}
	var script_path := ProjectSettings.globalize_path("user://discord_send.ps1")
	var script := """
param([string]$Who, [string]$Body)
Add-Type -AssemblyName System.Windows.Forms
Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class PuroWin {
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
}
"@
$deadline = (Get-Date).AddSeconds(12)
$proc = $null
while ((Get-Date) -lt $deadline) {
  $proc = Get-Process | Where-Object { $_.ProcessName -eq "Discord" -and $_.MainWindowHandle -ne 0 } | Select-Object -First 1
  if ($proc) { break }
  Start-Sleep -Milliseconds 400
}
if (-not $proc) { Write-Output "NO_WINDOW"; exit 2 }
[void][PuroWin]::ShowWindow($proc.MainWindowHandle, 9)
[void][PuroWin]::SetForegroundWindow($proc.MainWindowHandle)
Start-Sleep -Milliseconds 500
[System.Windows.Forms.SendKeys]::SendWait("^k")
Start-Sleep -Milliseconds 400
[System.Windows.Forms.Clipboard]::SetText($Who)
[System.Windows.Forms.SendKeys]::SendWait("^v")
Start-Sleep -Milliseconds 700
[System.Windows.Forms.SendKeys]::SendWait("{ENTER}")
Start-Sleep -Milliseconds 600
[System.Windows.Forms.Clipboard]::SetText($Body)
[System.Windows.Forms.SendKeys]::SendWait("^v")
Start-Sleep -Milliseconds 250
[System.Windows.Forms.SendKeys]::SendWait("{ENTER}")
Write-Output "SENT"
"""
	var file := FileAccess.open(script_path, FileAccess.WRITE)
	if file == null:
		return {"handled": true, "reply": "Mesaj gönderilemedi."}
	file.store_string(script)
	file.close()
	var pid := OS.create_process("powershell.exe", [
		"-STA", "-NoProfile", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass",
		"-File", script_path, who, body
	])
	if pid <= 0:
		return {"handled": true, "reply": "Discord mesajı gönderilemedi."}
	return {"handled": true, "reply": "%s kişisine Discord'dan yazıyorum." % who}


static func _discord_exe() -> String:
	var root := OS.get_environment("LOCALAPPDATA").path_join("Discord")
	var direct := root.path_join("Discord.exe")
	if FileAccess.file_exists(direct):
		return direct
	var access := DirAccess.open(root)
	if access == null:
		return ""
	access.list_dir_begin()
	var name := access.get_next()
	var best := ""
	while not name.is_empty():
		if access.current_is_dir() and name.begins_with("app-"):
			var exe := root.path_join(name).path_join("Discord.exe")
			if FileAccess.file_exists(exe):
				best = exe
		name = access.get_next()
	return best


static func _find_shortcut(query: String) -> String:
	var needle := _norm(query).replace(" ", "")
	if needle.length() < 3:
		return ""
	var roots := [
		OS.get_environment("APPDATA").path_join("Microsoft").path_join("Windows").path_join("Start Menu").path_join("Programs"),
		"C:/ProgramData/Microsoft/Windows/Start Menu/Programs",
		OS.get_environment("USERPROFILE").path_join("Desktop"),
		"C:/Users/Public/Desktop",
	]
	for root in roots:
		var found := _scan_shortcuts(root, needle, 0)
		if not found.is_empty():
			return found
	return ""


static func _scan_shortcuts(dir_path: String, needle: String, depth: int) -> String:
	if depth > 4:
		return ""
	var access := DirAccess.open(dir_path)
	if access == null:
		return ""
	access.list_dir_begin()
	var name := access.get_next()
	while not name.is_empty():
		var full := dir_path.path_join(name)
		if access.current_is_dir() and not name.begins_with("."):
			var nested := _scan_shortcuts(full, needle, depth + 1)
			if not nested.is_empty():
				return nested
		elif name.to_lower().ends_with(".lnk") or name.to_lower().ends_with(".exe"):
			var base := _norm(name.get_basename()).replace(" ", "")
			if base.contains(needle) or needle.contains(base):
				return full
		name = access.get_next()
	return ""


static func _url_in(target: String) -> String:
	if target.contains("youtube"):
		return "https://www.youtube.com"
	return ""


static func _original_message(text: String, folded_who: String) -> Dictionary:
	var verb := RegEx.new()
	verb.compile("(?i)\\s+(gönder|gonder|yaz|ilet|at|de|söyle|soyle)\\s*$")
	var cut := verb.sub(text.strip_edges(), "")
	if cut == text.strip_edges():
		verb.compile("(?i)\\s+(gönder|gonder|yaz|ilet|at|de|söyle|soyle)\\s+")
		var found_verb := verb.search(text)
		if found_verb == null:
			return {}
		cut = text.substr(found_verb.get_end()).strip_edges()
		var who_part := text.substr(0, found_verb.get_start())
		var who_name := _who_from_original(who_part)
		if who_name.is_empty() or cut.is_empty():
			return {}
		return {"who": who_name, "body": cut}
	var who_name := _who_from_original(cut)
	var body := _body_from_original(cut)
	if who_name.is_empty() or body.is_empty():
		return {}
	if _norm(who_name).replace(" ", "") != folded_who.replace(" ", "") and not _norm(who_name).contains(folded_who):
		return {}
	return {"who": who_name, "body": body}


static func _who_from_original(text: String) -> String:
	var re := RegEx.new()
	re.compile("(?i)(?:discord(?:['’]?(?:dan|tan))?)?\\s*(.+?)(?:['’]?\\s*(?:ye|ya|e|a))\\s+")
	var found := re.search(text.strip_edges() + " ")
	if found == null:
		return ""
	return found.get_string(1).strip_edges()


static func _body_from_original(text: String) -> String:
	var re := RegEx.new()
	re.compile("(?i)(?:discord(?:['’]?(?:dan|tan))?)?\\s*.+?(?:['’]?\\s*(?:ye|ya|e|a))\\s+(.+)$")
	var found := re.search(text.strip_edges())
	if found == null:
		return ""
	return found.get_string(1).strip_edges()


static func _clean_who(who: String) -> String:
	var cleaned := who
	for word in ["discorddan", "discordtan", "discord", "lutfen", "bana"]:
		cleaned = cleaned.replace(word, " ")
	return _squeeze(cleaned)


static func _norm(text: String) -> String:
	var lower := text.to_lower()
	lower = lower.replace("ü", "u").replace("ö", "o").replace("ş", "s").replace("ç", "c").replace("ğ", "g").replace("ı", "i").replace("â", "a")
	var out := ""
	for i in lower.length():
		var ch := lower.substr(i, 1)
		var code := ch.unicode_at(0)
		var letter := (code >= 97 and code <= 122) or (code >= 48 and code <= 57)
		out += ch if letter else " "
	return _squeeze(out)


static func _squeeze(text: String) -> String:
	var out := text
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.strip_edges()


static func tool_prompt() -> String:
	return "Bilgisayarda iş yapabilirsin. Yönetici yetkin yok. Cevabın yalnızca JSON olsun. Sohbet için {\"tool\":\"say\",\"text\":\"kısa cevap\"}. Araçlar: {\"tool\":\"open\",\"target\":\"chrome veya klasör yolu veya masaüstü\"}, {\"tool\":\"list\",\"target\":\"masaüstü\"}, {\"tool\":\"write\",\"target\":\"masaüstü/not.txt\",\"text\":\"yazılacak yazı\"}, {\"tool\":\"run\",\"target\":\"dir\"}, {\"tool\":\"delete\",\"target\":\"masaüstü/not.txt\"}, {\"tool\":\"message\",\"who\":\"Ali\",\"text\":\"merhaba\"}. Klasör açmak, dosya listelemek, dosya yazmak ve yönetici istemeyen komut çalıştırmak serbest. Silme ve var olan dosyanın üzerine yazma kullanıcı onayından sonra olur. runas, yönetici, format, diskpart, shutdown isteme. Yolu bilmiyorsan önce list kullan."


static func parse_tool(raw: String) -> Dictionary:
	var text := raw.strip_edges()
	var start := text.find("{")
	var end := text.rfind("}")
	if start < 0 or end <= start:
		return {"tool": "say", "text": text}
	var parsed: Variant = JSON.parse_string(text.substr(start, end - start + 1))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"tool": "say", "text": text}
	var tool := str(parsed.get("tool", "say")).strip_edges().to_lower()
	if tool.is_empty() or tool == "say":
		var said := str(parsed.get("text", text)).strip_edges()
		return {"tool": "say", "text": said if not said.is_empty() else text}
	return parsed


static func run_tool(call: Dictionary, confirmed: bool = false) -> Dictionary:
	if OS.get_name() != "Windows":
		return {"reply": "Bu iş bilgisayarda çalışıyor.", "needs_confirm": false}
	var tool := str(call.get("tool", "")).strip_edges().to_lower()
	var target := str(call.get("target", "")).strip_edges()
	var text := str(call.get("text", "")).strip_edges()
	match tool:
		"open":
			return _tool_open(target)
		"list":
			return _tool_list(target)
		"write":
			return _tool_write(target, text, confirmed)
		"run":
			return _tool_run(target if not target.is_empty() else text)
		"delete":
			return _tool_delete(target, confirmed)
		"message":
			var who := str(call.get("who", target)).strip_edges()
			return _send_discord(who, text)
		_:
			return {"reply": text if not text.is_empty() else "Bunu yapamadım.", "needs_confirm": false}


static func confirm_yes(text: String) -> bool:
	var norm := _norm(text)
	return norm in ["evet", "tamam", "olur", "sil", "onayliyorum", "yap", "he", "ok", "yes"]


static func confirm_no(text: String) -> bool:
	var norm := _norm(text)
	return norm in ["hayir", "iptal", "vazgec", "dur", "yok", "no"]


static func _tool_open(target: String) -> Dictionary:
	if target.is_empty():
		return {"reply": "Neyi açacağımı söyle.", "needs_confirm": false}
	var path := _resolve_existing(target)
	if not path.is_empty():
		if OS.shell_open(path) != OK:
			return {"reply": "Açamadım.", "needs_confirm": false}
		return {"reply": "Açıyorum.", "needs_confirm": false}
	var opened := _parse_open(target + " aç")
	if opened.is_empty():
		opened = _norm(target)
	if opened.is_empty():
		return {"reply": "Neyi açacağımı anlayamadım.", "needs_confirm": false}
	var result := _open_target(opened)
	return {"reply": str(result.get("reply", "Açıyorum.")), "needs_confirm": false}


static func _tool_list(target: String) -> Dictionary:
	var path := _resolve_dir(target if not target.is_empty() else "kullanici")
	if path.is_empty():
		return {"reply": "O klasörü bulamadım.", "needs_confirm": false}
	var access := DirAccess.open(path)
	if access == null:
		return {"reply": "O klasöre bakamadım.", "needs_confirm": false}
	var names: PackedStringArray = []
	access.list_dir_begin()
	var name := access.get_next()
	while not name.is_empty() and names.size() < 24:
		if not name.begins_with("."):
			names.append(name + ("/" if access.current_is_dir() else ""))
		name = access.get_next()
	if names.is_empty():
		return {"reply": "Klasör boş.", "needs_confirm": false}
	return {"reply": "Burada şunlar var: " + ", ".join(names), "needs_confirm": false}


static func _tool_write(target: String, text: String, confirmed: bool) -> Dictionary:
	var path := _resolve_user_path(target)
	if path.is_empty():
		return {"reply": "Bu konuma yazamam.", "needs_confirm": false}
	if text.is_empty():
		return {"reply": "Ne yazacağımı söyle.", "needs_confirm": false}
	if FileAccess.file_exists(path) and not confirmed:
		return {"reply": "%s dosyasının üzerine yazayım mı? Evet dersen yazarım." % path.get_file(), "needs_confirm": true}
	var parent := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(parent):
		return {"reply": "Klasör yok.", "needs_confirm": false}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"reply": "Dosyayı yazamadım.", "needs_confirm": false}
	file.store_string(text)
	file.close()
	return {"reply": "Yazdım.", "needs_confirm": false}


static func _tool_delete(target: String, confirmed: bool) -> Dictionary:
	var path := _resolve_user_path(target)
	if path.is_empty() or _is_protected(path):
		return {"reply": "Burayı silemem.", "needs_confirm": false}
	if not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path):
		return {"reply": "Onu bulamadım.", "needs_confirm": false}
	if not confirmed:
		return {"reply": "%s silinsin mi? Evet dersen silerim." % path.get_file(), "needs_confirm": true}
	var err := OK
	if DirAccess.dir_exists_absolute(path):
		err = DirAccess.remove_absolute(path)
	else:
		err = DirAccess.remove_absolute(path)
	if err != OK:
		return {"reply": "Silemedim. Klasör boş değilse önce içindekileri söyle.", "needs_confirm": false}
	return {"reply": "Sildim.", "needs_confirm": false}


static func _tool_run(command: String) -> Dictionary:
	var clean := command.strip_edges()
	if clean.is_empty():
		return {"reply": "Hangi komutu çalıştırayım?", "needs_confirm": false}
	var lower := clean.to_lower()
	for banned in ["runas", "start-process", "-verb runas", "gsudo", "sudo ", "format ", "diskpart", "bcdedit", "shutdown", "cipher /w", "reg delete", "remove-item", "rmdir /s", "rd /s", "del /s", "erase /s"]:
		if lower.contains(banned):
			return {"reply": "Bu komutu çalıştırmam. Yönetici yetkisi ve toplu silme yok.", "needs_confirm": false}
	if lower.begins_with("del ") or lower.begins_with("erase ") or lower.begins_with("rmdir ") or lower.begins_with("rd "):
		return {"reply": "Silmek için dosyanın adını söyle. Önce onay isterim.", "needs_confirm": false}
	var output: Array = []
	var code := OS.execute("cmd.exe", ["/c", clean], output, true, false)
	var joined := ""
	for line in output:
		joined += str(line).strip_edges() + " "
		if joined.length() > 180:
			break
	joined = joined.strip_edges()
	if code != 0 and joined.is_empty():
		return {"reply": "Komut çalışmadı.", "needs_confirm": false}
	if joined.is_empty():
		return {"reply": "Komutu çalıştırdım.", "needs_confirm": false}
	return {"reply": joined.substr(0, 180), "needs_confirm": false}


static func _resolve_existing(target: String) -> String:
	var alias := _expand_alias(target)
	if not alias.is_empty() and (FileAccess.file_exists(alias) or DirAccess.dir_exists_absolute(alias)):
		return alias
	var direct := target.replace("\\", "/")
	if FileAccess.file_exists(direct) or DirAccess.dir_exists_absolute(direct):
		return direct
	return ""


static func _resolve_dir(target: String) -> String:
	var path := _resolve_existing(target)
	if path.is_empty():
		path = _resolve_user_path(target)
	if DirAccess.dir_exists_absolute(path):
		return path
	return ""


static func _resolve_user_path(target: String) -> String:
	var raw := target.strip_edges().replace("\\", "/")
	if raw.is_empty():
		return ""
	var alias := _expand_alias(raw)
	var path := alias if not alias.is_empty() else raw
	var absolute := path.contains(":/") or path.contains(":\\") or path.begins_with("/")
	if not absolute:
		path = OS.get_environment("USERPROFILE").path_join(path)
	path = path.simplify_path().replace("\\", "/")
	var home := OS.get_environment("USERPROFILE").simplify_path().replace("\\", "/")
	if home.is_empty() or not path.to_lower().begins_with(home.to_lower()):
		return ""
	return path


static func _expand_alias(target: String) -> String:
	var raw := target.strip_edges().replace("\\", "/")
	var direct := _alias_path(raw)
	if not direct.is_empty():
		return direct
	var slash := raw.find("/")
	if slash <= 0:
		return ""
	var head := _alias_path(raw.substr(0, slash))
	if head.is_empty():
		return ""
	return head.path_join(raw.substr(slash + 1))


static func _alias_path(target: String) -> String:
	var norm := _norm(target)
	var home := OS.get_environment("USERPROFILE")
	match norm:
		"masaustu", "masaustunu", "desktop":
			return home.path_join("Desktop")
		"belgeler", "belgelerim", "documents":
			return home.path_join("Documents")
		"indirilenler", "downloads":
			return home.path_join("Downloads")
		"appdata", "roaming":
			return OS.get_environment("APPDATA")
		"local", "localappdata":
			return OS.get_environment("LOCALAPPDATA")
		"kullanici", "home":
			return home
		_:
			return ""


static func _is_protected(path: String) -> bool:
	var clean := path.simplify_path().replace("\\", "/").trim_suffix("/").to_lower()
	var guarded := [
		OS.get_environment("USERPROFILE"),
		OS.get_environment("APPDATA"),
		OS.get_environment("LOCALAPPDATA"),
		OS.get_environment("USERPROFILE").path_join("Desktop"),
		OS.get_environment("USERPROFILE").path_join("Documents"),
		OS.get_environment("USERPROFILE").path_join("Downloads"),
	]
	for item in guarded:
		if clean == str(item).simplify_path().replace("\\", "/").trim_suffix("/").to_lower():
			return true
	return false
