extends RefCounted
## Yeni sprite sayfalarından karakter kareleri ve önizleme.

const ENEMY := "res://Textures/PC _ Computer - Changed - Characters - Enemies.png"
const COLIN := "res://Textures/PC _ Computer - Changed - Characters - Human (Colin).png"
const PURO := "res://Textures/PC _ Computer - Changed - Characters - Puro.png"

const LIST := [
	{"id": "puro", "name": "Puro"},
	{"id": "colin", "name": "Colin"},
	{"id": "beyaz", "name": "Beyaz"},
	{"id": "ming", "name": "Ming"},
	{"id": "maskeli", "name": "Maskeli"},
	{"id": "golge", "name": "Gölge"},
	{"id": "maske", "name": "Maske"},
	{"id": "yarasa", "name": "Yarasa"},
	{"id": "kurt", "name": "Kurt"},
	{"id": "tilki", "name": "Tilki"},
	{"id": "pars", "name": "Pars"},
	{"id": "sari", "name": "Sarı"},
]


static func ids() -> PackedStringArray:
	var out := PackedStringArray()
	for item in LIST:
		out.append(str(item["id"]))
	return out


static func display_name(id: String) -> String:
	for item in LIST:
		if str(item["id"]) == id:
			return str(item["name"])
	return "Puro"


static func has_id(id: String) -> bool:
	for item in LIST:
		if str(item["id"]) == id:
			return true
	return false


static func preview(id: String) -> Texture2D:
	if id == "puro" or not has_id(id):
		return _atlas(PURO, Rect2(120, 4, 111, 151))
	var frames := build(id)
	if frames == null or not frames.has_animation("idle"):
		return null
	return frames.get_frame_texture("idle", 0)


static func flip_right(id: String) -> bool:
	return id == "canavar"


static func build(id: String) -> SpriteFrames:
	match id:
		"colin":
			return _from_dirs(COLIN, {
				"walk_down": [_r(4, 29, 59, 126), _r(67, 29, 58, 128), _r(129, 29, 59, 126)],
				"walk_right": [_r(4, 293, 60, 125), _r(68, 293, 59, 128), _r(131, 293, 61, 125)],
				"walk_left": [_r(4, 161, 61, 125), _r(69, 161, 59, 128), _r(132, 161, 60, 125)],
				"walk_up": [_r(4, 425, 59, 126), _r(67, 425, 58, 128), _r(129, 425, 59, 126)],
			})
		"beyaz":
			return _twelve(ENEMY, [
				_r(4, 152, 86, 126), _r(94, 152, 86, 126), _r(184, 152, 86, 126),
				_r(274, 152, 85, 126), _r(363, 152, 85, 126), _r(452, 152, 85, 126),
				_r(541, 152, 85, 126), _r(630, 152, 85, 126), _r(719, 152, 85, 126),
				_r(808, 152, 86, 126), _r(898, 152, 86, 126), _r(988, 152, 86, 126),
			])
		"ming":
			return _twelve(ENEMY, [
				_r(4, 369, 38, 56), _r(46, 369, 38, 58), _r(88, 369, 38, 56),
				_r(130, 369, 51, 56), _r(185, 369, 49, 58), _r(238, 369, 51, 56),
				_r(293, 369, 51, 56), _r(348, 369, 49, 58), _r(401, 369, 51, 56),
				_r(456, 369, 38, 56), _r(498, 369, 38, 58), _r(540, 369, 38, 56),
			])
		"maskeli":
			return _twelve(ENEMY, [
				_r(4, 456, 68, 125), _r(76, 456, 68, 128), _r(148, 456, 68, 125),
				_r(220, 456, 68, 124), _r(292, 456, 73, 127), _r(369, 456, 68, 124),
				_r(441, 456, 68, 124), _r(513, 456, 73, 126), _r(590, 456, 68, 124),
				_r(662, 456, 68, 125), _r(734, 456, 68, 128), _r(806, 456, 68, 125),
			])
		"golge":
			return _twelve(ENEMY, [
				_r(4, 613, 76, 125), _r(84, 613, 75, 128), _r(163, 613, 77, 125),
				_r(244, 613, 81, 125), _r(329, 613, 79, 128), _r(412, 613, 81, 125),
				_r(497, 613, 81, 125), _r(582, 613, 79, 128), _r(665, 613, 81, 125),
				_r(750, 613, 76, 125), _r(830, 613, 75, 128), _r(909, 613, 77, 125),
			])
		"maske":
			return _twelve(ENEMY, [
				_r(4, 770, 45, 65), _r(53, 770, 44, 68), _r(101, 770, 45, 65),
				_r(150, 770, 50, 66), _r(204, 770, 53, 68), _r(261, 770, 51, 67),
				_r(316, 770, 51, 67), _r(371, 770, 53, 68), _r(428, 770, 50, 66),
				_r(482, 770, 45, 64), _r(531, 770, 44, 67), _r(579, 770, 45, 64),
			])
		"yarasa":
			return _twelve(ENEMY, [
				_r(4, 930, 115, 102), _r(123, 930, 128, 105), _r(255, 930, 76, 109),
				_r(335, 930, 87, 102), _r(426, 930, 93, 104), _r(523, 930, 69, 108),
				_r(596, 930, 69, 108), _r(669, 930, 93, 104), _r(766, 930, 87, 102),
				_r(857, 930, 76, 109), _r(937, 930, 125, 105), _r(1066, 930, 115, 102),
			])
		"kurt":
			return _twelve(ENEMY, [
				_r(4, 1068, 68, 122), _r(76, 1068, 67, 123), _r(147, 1068, 68, 122),
				_r(219, 1068, 95, 123), _r(318, 1068, 96, 124), _r(418, 1068, 96, 124),
				_r(518, 1068, 96, 124), _r(618, 1068, 96, 124), _r(718, 1068, 95, 123),
				_r(817, 1068, 68, 121), _r(889, 1068, 67, 122), _r(960, 1068, 68, 121),
			])
		"ejder":
			var sit := [_r(4, 1440, 228, 234), _r(236, 1440, 228, 234), _r(468, 1440, 228, 234), _r(700, 1440, 228, 234)]
			return _from_dirs(ENEMY, {
				"walk_down": sit, "walk_left": sit, "walk_right": sit, "walk_up": sit,
			})
		"tilki":
			return _twelve(ENEMY, [
				_r(4, 1981, 101, 84), _r(109, 1981, 101, 85), _r(214, 1981, 101, 84),
				_r(319, 1981, 128, 82), _r(451, 1981, 128, 85), _r(583, 1981, 128, 82),
				_r(715, 1981, 128, 82), _r(847, 1981, 128, 85), _r(979, 1981, 128, 82),
				_r(1111, 1981, 101, 84), _r(1216, 1981, 101, 85), _r(1321, 1981, 101, 84),
			])
		"pars":
			return _twelve(ENEMY, [
				_r(4, 2184, 88, 126), _r(96, 2184, 87, 128), _r(187, 2184, 87, 126),
				_r(278, 2184, 86, 126), _r(368, 2184, 88, 128), _r(460, 2184, 88, 126),
				_r(552, 2184, 88, 126), _r(644, 2184, 88, 128), _r(736, 2184, 86, 126),
				_r(826, 2184, 87, 126), _r(917, 2184, 87, 126), _r(1008, 2184, 88, 126),
			])
		"sari":
			return _twelve(ENEMY, [
				_r(4, 3551, 61, 124), _r(69, 3551, 61, 127), _r(134, 3551, 62, 124),
				_r(200, 3551, 65, 123), _r(269, 3551, 64, 126), _r(337, 3551, 69, 123),
				_r(410, 3551, 69, 123), _r(483, 3551, 64, 126), _r(551, 3551, 65, 123),
				_r(620, 3551, 61, 124), _r(685, 3551, 61, 127), _r(750, 3551, 62, 124),
			])
		"canavar":
			var front := [_r(4, 3852, 87, 119), _r(95, 3852, 87, 119), _r(186, 3852, 87, 119)]
			var side := [_r(277, 3852, 95, 98), _r(376, 3852, 95, 98), _r(475, 3852, 95, 98)]
			return _from_dirs(ENEMY, {
				"walk_down": front, "walk_left": side, "walk_right": side, "walk_up": front,
			})
		_:
			return null


static func _twelve(path: String, frames: Array) -> SpriteFrames:
	return _from_dirs(path, {
		"walk_down": frames.slice(0, 3),
		"walk_left": frames.slice(3, 6),
		"walk_right": frames.slice(6, 9),
		"walk_up": frames.slice(9, 12),
	})


static func _from_dirs(path: String, dirs: Dictionary) -> SpriteFrames:
	var sheet: Texture2D = load(path)
	var frames := SpriteFrames.new()
	if frames.has_animation("default"):
		frames.remove_animation("default")
	var down: Array = dirs.get("walk_down", [])
	_add_anim(frames, sheet, "idle", [down[1] if down.size() > 1 else down[0]], 5.0)
	_add_anim(frames, sheet, "bored", [down[0]], 5.0)
	_add_anim(frames, sheet, "uyuyo", [down[0]], 5.0)
	for anim_name in ["walk_down", "walk_left", "walk_right", "walk_up"]:
		_add_anim(frames, sheet, anim_name, dirs.get(anim_name, down), 8.0)
	return frames


static func _add_anim(frames: SpriteFrames, sheet: Texture2D, anim_name: String, rects: Array, speed: float) -> void:
	frames.add_animation(anim_name)
	frames.set_animation_speed(anim_name, speed)
	frames.set_animation_loop(anim_name, true)
	for rect in rects:
		frames.add_frame(anim_name, _atlas_tex(sheet, rect))


static func _atlas(path: String, rect: Rect2) -> Texture2D:
	return _atlas_tex(load(path), rect)


static func keyed_texture(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var img: Image = null
	if tex is AtlasTexture:
		var atlas_tex := tex as AtlasTexture
		if atlas_tex.atlas == null:
			return tex
		var sheet := atlas_tex.atlas.get_image()
		if sheet == null:
			return tex
		img = sheet.get_region(Rect2i(atlas_tex.region))
	else:
		img = tex.get_image()
		if img == null:
			return tex
		img = img.duplicate()
	_key_sheet_bg(img)
	return ImageTexture.create_from_image(img)


static func keyed_frames(src: SpriteFrames) -> SpriteFrames:
	if src == null:
		return null
	var out := SpriteFrames.new()
	if out.has_animation("default"):
		out.remove_animation("default")
	for anim_name in src.get_animation_names():
		out.add_animation(anim_name)
		out.set_animation_speed(anim_name, src.get_animation_speed(anim_name))
		out.set_animation_loop(anim_name, src.get_animation_loop(anim_name))
		for i in src.get_frame_count(anim_name):
			out.add_frame(anim_name, keyed_texture(src.get_frame_texture(anim_name, i)), src.get_frame_duration(anim_name, i))
	return out


static func _atlas_tex(sheet: Texture2D, rect: Rect2) -> Texture2D:
	var img := sheet.get_image()
	if img == null:
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = rect
		atlas.filter_clip = true
		return atlas
	var crop := img.get_region(Rect2i(rect))
	_key_sheet_bg(crop)
	return ImageTexture.create_from_image(crop)


static func _key_sheet_bg(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.08:
				continue
			if absf(c.r - 0.3137) < 0.06 and absf(c.g - 0.0471) < 0.06 and absf(c.b - 0.2667) < 0.06:
				img.set_pixel(x, y, Color(0, 0, 0, 0))


static func _r(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(x, y, w, h)
