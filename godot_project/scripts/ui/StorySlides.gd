extends CanvasLayer
## StorySlides.gd — 通用「图片幻灯」演出层（序章 / 关键抉择后的余波 / 结局都用它）。
##
## 一页 = 一张图（缓慢推拉的 Ken Burns 镜头）+ 一段逐字打出的旁白；切镜只淡入底图，字幕与按键保持可读。
## 没有专属插图的页会退回「人物胸像 + 档案底纹」；带 card 的页在画面中央盖一张「档案变更」卡。
##
## 每页的数据（Dictionary，全部可选）：
##   img        String / Texture2D / Array —— 插图；Array 时取第一张存在的（方便以后补图自动生效）
##   portrait   String —— 人物胸像；有背景图时需同时设置 show_portrait=true 才叠加显示
##   show_portrait bool —— 在场景图右下方叠加人物胸像
##   portrait_left bool —— 在左下方叠加，给右侧主体留出空间
##   choices    Array[Dictionary] —— 当前页结束后显示选项；每项含 id / zh / en / followup
##   required_choice bool —— 必须选完当前页选项才能关闭
##   qte        {required, seconds, prompt_zh, prompt_en} —— 本页按键连击，结束后自动翻页
##   zh / en    旁白
##   focus      Vector2(0..1) —— 镜头推向画面的哪个位置（默认正中）
##   frame_from Vector2(0..1) —— 从此取景中心移向 focus；坐标相对于原画，避开上下字幕带
##   zoom       Vector2(from, to) —— 镜头缩放（默认 1.03 → 1.12）
##   card       {"title": String, "lines": Array[String]} —— 中央结果卡
##   actors     bool —— 可选的角色精灵叠层
##
## 操作：空格 / 回车 / 鼠标左键 —— 文字没打完先补全，打完了翻页；Esc 跳至下一处必选项或片尾。
## 结束（看完或跳过）时发 finished 并 queue_free。本层不碰任何战役数据。

signal finished
signal choice_selected(choice_id: String)
signal qte_finished(success: bool)

const SovietUI := preload("res://scripts/ui/SovietUI.gd")
const HERO := preload("res://art/10_characters/CHR_01_Aleksei/CHR_01_Aleksei_Sheet.png")
const SOLDIER := preload("res://art/10_characters/CHR_05_OSK/CHR_05_OSK_Sheet.png")

const FADE_TIME := 0.5
const TYPE_SPEED := 46.0          # 每秒打出的字符数
const SLIDE_SPAN := 9.0           # 镜头推拉走完全程的秒数

var slides: Array = []
var lang := "zh"
var heading_zh := "序章"
var heading_en := "PROLOGUE"

var page := 0
var elapsed := 0.0
var backdrop: TextureRect
var caption: Label
var counter: Label
var heading: Label
var actors: Control
var hero: TextureRect
var soldier: TextureRect
var portrait_frame: PanelContainer
var portrait_rect: TextureRect
var portrait_stage: CenterContainer
var card_panel: PanelContainer
var card_box: VBoxContainer
var next_button: Button
var skip_button: Button
var choice_row: HBoxContainer
var qte_row: HBoxContainer
var qte_label: Label
var qte_bar: ProgressBar

var _root: Control
var _fade: ColorRect
var _typed := 0.0
var _closed := false
var _frame_from := Vector2(-1, -1)
var _fade_start := 1.0
var _focus := Vector2(0.5, 0.5)
var _zoom := Vector2(1.03, 1.12)
var _qte_hits := 0
var _qte_required := 0
var _qte_timer := 0.0
var _qte_started := false
var _qte_resolved := false


## 把 img 字段解析成贴图：路径不存在（图还没画 / 还没导入）时返回 null，由调用方退回胸像。
static func tex_of(v: Variant) -> Texture2D:
	if v is Texture2D:
		return v
	if v is String:
		var path: String = v
		if path != "" and ResourceLoader.exists(path):
			return load(path) as Texture2D
		return null
	if v is Array:
		for item in v:
			var t := tex_of(item)
			if t != null:
				return t
	return null


func _ready() -> void:
	layer = 100
	_build()
	if slides.is_empty():
		close.call_deferred()
		return
	_show_page()


func _build() -> void:
	_root = Control.new()
	_root.name = "SlidesRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.clip_contents = true
	_root.gui_input.connect(_on_gui_input)
	add_child(_root)

	var black := ColorRect.new()
	black.color = Color("0b1016")
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(black)

	backdrop = TextureRect.new()
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(backdrop)

	# 淡入只作用在插画上，不挡住字幕或操作反馈
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_fade)

	actors = Control.new()
	actors.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	actors.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(actors)
	hero = _actor(HERO, Vector2(0.50, 0.66))
	soldier = _actor(SOLDIER, Vector2(0.75, 0.66))
	actors.visible = false

	# ---- 没有插图时的人物胸像 ----
	var pc := CenterContainer.new()
	portrait_stage = pc
	pc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pc.offset_top = 70
	pc.offset_bottom = -250
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(pc)
	portrait_frame = PanelContainer.new()
	portrait_frame.add_theme_stylebox_override("panel",
		SovietUI.plate(Color("0d0f12"), Color("c8a257"), 3, 10))
	portrait_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_frame.visible = false
	pc.add_child(portrait_frame)
	portrait_rect = TextureRect.new()
	portrait_rect.custom_minimum_size = Vector2(460, 460)
	portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_frame.add_child(portrait_rect)

	# ---- 中央「档案变更」结果卡 ----
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.offset_top = 70
	cc.offset_bottom = -250
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(cc)
	card_panel = PanelContainer.new()
	card_panel.custom_minimum_size = Vector2(760, 0)
	card_panel.add_theme_stylebox_override("panel",
		SovietUI.plate(Color(0.03, 0.04, 0.05, 0.9), Color("c8a257"), 2, 26))
	card_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_panel.visible = false
	cc.add_child(card_panel)
	card_box = VBoxContainer.new()
	card_box.add_theme_constant_override("separation", 10)
	card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_panel.add_child(card_box)

	# ---- 上下黑边：上边放章节名，下边放旁白 ----
	var top := ColorRect.new()
	top.color = Color(0.012, 0.018, 0.024, 0.94)
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 70
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(top)
	heading = Label.new()
	heading.set_anchors_preset(Control.PRESET_TOP_WIDE)
	heading.offset_left = 100
	heading.offset_right = -100
	heading.offset_top = 18
	heading.offset_bottom = 60
	heading.add_theme_font_size_override("font_size", 20)
	heading.add_theme_font_override("font", SovietUI.display_font())
	heading.add_theme_color_override("font_color", Color("c0a46c"))
	_root.add_child(heading)

	var panel := ColorRect.new()
	panel.color = Color(0.012, 0.018, 0.024, 0.92)
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_top = -250
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(panel)
	var rule := ColorRect.new()
	rule.color = Color("8c1c13")
	rule.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	rule.offset_top = -250
	rule.offset_bottom = -247
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(rule)

	caption = Label.new()
	caption.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	caption.offset_left = 100
	caption.offset_right = -100
	caption.offset_top = -226
	caption.offset_bottom = -84
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_font_size_override("font_size", 27)
	caption.add_theme_constant_override("line_spacing", 8)
	caption.add_theme_font_override("font", SovietUI.body_font())
	caption.add_theme_color_override("font_color", Color("e7dfcc"))
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(caption)

	qte_row = HBoxContainer.new()
	qte_row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	qte_row.offset_left = 100
	qte_row.offset_right = -480
	qte_row.offset_top = -306
	qte_row.offset_bottom = -260
	qte_row.add_theme_constant_override("separation", 18)
	qte_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	qte_row.visible = false
	_root.add_child(qte_row)
	qte_label = Label.new()
	qte_label.custom_minimum_size = Vector2(440, 0)
	qte_label.add_theme_font_size_override("font_size", 19)
	qte_label.add_theme_font_override("font", SovietUI.body_font())
	qte_label.add_theme_color_override("font_color", Color("e7dfcc"))
	qte_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	qte_row.add_child(qte_label)
	qte_bar = ProgressBar.new()
	qte_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qte_bar.custom_minimum_size = Vector2(220, 18)
	qte_bar.show_percentage = false
	qte_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	qte_row.add_child(qte_bar)

	counter = Label.new()
	counter.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	counter.offset_left = 100
	counter.offset_top = -65
	counter.offset_right = 1400
	counter.offset_bottom = -20
	counter.add_theme_font_size_override("font_size", 18)
	counter.add_theme_font_override("font", SovietUI.body_font())
	counter.add_theme_color_override("font_color", Color("c0a46c"))
	counter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(counter)

	next_button = Button.new()
	next_button.text = "继续 ▸" if lang == "zh" else "NEXT ▸"
	next_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	next_button.offset_left = -270
	next_button.offset_right = -90
	next_button.offset_top = -70
	next_button.offset_bottom = -20
	next_button.focus_mode = Control.FOCUS_NONE
	SovietUI.dress_button(next_button, true, 16)
	next_button.pressed.connect(press)
	_root.add_child(next_button)

	skip_button = Button.new()
	skip_button.text = "跳过 (Esc)" if lang == "zh" else "SKIP (Esc)"
	skip_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	skip_button.offset_left = -440
	skip_button.offset_right = -290
	skip_button.offset_top = -70
	skip_button.offset_bottom = -20
	skip_button.focus_mode = Control.FOCUS_NONE
	SovietUI.dress_button(skip_button, false, 14)
	skip_button.pressed.connect(close)
	_root.add_child(skip_button)

	choice_row = HBoxContainer.new()
	choice_row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	choice_row.offset_left = 100
	choice_row.offset_right = -480
	choice_row.offset_top = -74
	choice_row.offset_bottom = -20
	choice_row.add_theme_constant_override("separation", 12)
	choice_row.mouse_filter = Control.MOUSE_FILTER_STOP
	choice_row.visible = false
	_root.add_child(choice_row)



func _actor(texture: Texture2D, at: Vector2) -> TextureRect:
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = Rect2(0, 0, 72, 112)
	var actor := TextureRect.new()
	actor.texture = atlas
	actor.anchor_left = at.x
	actor.anchor_right = at.x
	actor.anchor_top = at.y
	actor.anchor_bottom = at.y
	actor.offset_left = -72
	actor.offset_top = -112
	actor.offset_right = 72
	actor.offset_bottom = 112
	actor.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	actor.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	actor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actors.add_child(actor)
	return actor


func current() -> Dictionary:
	if page < 0 or page >= slides.size():
		return {}
	var s: Variant = slides[page]
	return s if s is Dictionary else {}


func _show_page() -> void:
	var s := current()
	var tex := tex_of(s.get("img", ""))
	_fade_start = 1.0 if page == 0 else (0.0 if tex == backdrop.texture else 0.42)
	_fade.color.a = _fade_start
	backdrop.texture = tex
	backdrop.modulate = Color(1, 1, 1, 1)
	var card: Dictionary = s.get("card", {}) if s.get("card", {}) is Dictionary else {}
	var has_card := not card.is_empty()
	var choices: Array = s.get("choices", []) if s.get("choices", []) is Array else []
	var has_choices := not choices.is_empty()
	var qte: Dictionary = s.get("qte", {}) if s.get("qte", {}) is Dictionary else {}
	var has_qte := not qte.is_empty()
	if has_card:
		backdrop.modulate = Color(0.42, 0.44, 0.48, 1)      # 结果卡那页把底图压暗
	actors.visible = bool(s.get("actors", false))
	var ptex := tex_of(s.get("portrait", ""))
	var portrait_overlay := tex != null and bool(s.get("show_portrait", false))
	portrait_frame.visible = ptex != null and not has_card and (tex == null or portrait_overlay)
	portrait_rect.texture = ptex
	if portrait_overlay:
		var left := bool(s.get("portrait_left", false))
		portrait_stage.set_anchors_preset(Control.PRESET_BOTTOM_LEFT if left else Control.PRESET_BOTTOM_RIGHT)
		portrait_stage.offset_left = 100 if left else -430
		portrait_stage.offset_right = 430 if left else -100
		portrait_stage.offset_top = -675
		portrait_stage.offset_bottom = -285
		portrait_frame.custom_minimum_size = Vector2(310, 310)
		portrait_rect.custom_minimum_size = Vector2(290, 290)
	else:
		portrait_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		portrait_stage.offset_top = 70
		portrait_stage.offset_bottom = -250
		portrait_frame.custom_minimum_size = Vector2(0, 0)
		portrait_rect.custom_minimum_size = Vector2(460, 460)
	card_panel.visible = has_card
	if has_card:
		_fill_card(card)
	var f: Variant = s.get("focus", Vector2(0.5, 0.5))
	_focus = f if f is Vector2 else Vector2(0.5, 0.5)
	_frame_from = s.get("frame_from", Vector2(-1, -1))
	var z: Variant = s.get("zoom", Vector2(1.03, 1.12))
	_zoom = z if z is Vector2 else Vector2(1.03, 1.12)
	caption.text = String(s.get("zh" if lang == "zh" else "en", ""))
	# The longest English speech otherwise runs into the route buttons.
	caption.add_theme_constant_override("line_spacing", 4 if caption.get_line_count() > 3 else 8)
	caption.visible_characters = 0
	counter.visible = not has_choices
	next_button.visible = not has_choices and not has_qte
	choice_row.visible = has_choices
	qte_row.visible = has_qte
	skip_button.visible = not bool(s.get("required_choice", false))
	_qte_hits = 0
	_qte_required = maxi(1, int(qte.get("required", 1))) if has_qte else 0
	_qte_timer = maxf(0.1, float(qte.get("seconds", 3.0))) if has_qte else 0.0
	_qte_started = false
	_qte_resolved = false
	if has_qte:
		qte_label.text = "%s · 0 / %d" % [String(qte.get("prompt_zh" if lang == "zh" else "prompt_en", "")), _qte_required]
		qte_bar.max_value = float(_qte_required)
		qte_bar.value = 0.0
	for child in choice_row.get_children():
		choice_row.remove_child(child)
		child.queue_free()
	if has_choices:
		choice_row.offset_right = -480 if skip_button.visible else -100
		for option in choices:
			if not option is Dictionary:
				continue
			var choice_button := Button.new()
			choice_button.text = "%d    %s" % [choice_row.get_child_count() + 1,
				String(option.get("zh" if lang == "zh" else "en", ""))]
			choice_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			choice_button.custom_minimum_size = Vector2(0, 52)
			choice_button.focus_mode = Control.FOCUS_NONE
			SovietUI.dress_button(choice_button, true, 21)
			choice_button.add_theme_font_override("font", SovietUI.body_font())
			choice_button.pressed.connect(_choose_dialogue.bind(String(option.get("id", ""))))
			choice_row.add_child(choice_button)
	_typed = 0.0
	heading.text = heading_zh if lang == "zh" else heading_en
	if has_qte:
		counter.text = "QTE · 连按拔刀" if lang == "zh" else "QTE · MASH TO PULL FREE"
	elif bool(s.get("required_choice", false)):
		counter.text = "请选择一条路" if lang == "zh" else "CHOOSE A ROUTE"
	else:
		var fmt := "%d / %d   ·   空格 / 回车 / 点击 继续   ·   Esc 跳过" if lang == "zh" \
			else "%d / %d   ·   Space / Enter / click to continue   ·   Esc to skip"
		counter.text = fmt % [page + 1, slides.size()]
	elapsed = 0.0
	_apply_camera()


func _fill_card(card: Dictionary) -> void:
	for c in card_box.get_children():
		card_box.remove_child(c)
		c.queue_free()
	var stamp := Label.new()
	stamp.text = "ДЕЛО № 0420 · 档案变更" if lang == "zh" else "ДЕЛО № 0420 · FILE AMENDED"
	stamp.add_theme_font_override("font", SovietUI.mono_font())
	stamp.add_theme_font_size_override("font_size", 14)
	stamp.add_theme_color_override("font_color", Color("b3261a"))
	card_box.add_child(stamp)
	var title := Label.new()
	title.text = String(card.get("title", ""))
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(700, 0)
	title.add_theme_font_override("font", SovietUI.display_font())
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color("e0bf7e"))
	card_box.add_child(title)
	card_box.add_child(SovietUI.rule(Color("5a5548")))
	var lines: Array = card.get("lines", []) if card.get("lines", []) is Array else []
	for l in lines:
		var row := Label.new()
		row.text = "▪ " + String(l)
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.custom_minimum_size = Vector2(700, 0)
		row.add_theme_font_override("font", SovietUI.body_font())
		row.add_theme_font_size_override("font_size", 22)
		row.add_theme_color_override("font_color", Color("e7dfcc"))
		card_box.add_child(row)


## 镜头：以 focus 为轴心缓慢放大。scale ≥ 1 且轴心在画面内，所以永远盖满屏幕、不露黑边。
func _apply_camera() -> void:
	var k := clampf(elapsed / SLIDE_SPAN, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)                             # smoothstep：起止都慢
	var sc := lerpf(_zoom.x, _zoom.y, k)
	if backdrop.texture:
		var view := _root.size
		var source := backdrop.texture.get_size()
		var cover := maxf(view.x / source.x, view.y / source.y)
		var drawn := source * cover * sc
		backdrop.size = source * cover
		backdrop.scale = Vector2(sc, sc)
		if _frame_from.x >= 0.0:
			# Place the focus in the visible film strip (70 above, 250 below).
			# Limit travel at the edges so a pan never exposes empty space.
			var aim := _frame_from.lerp(_focus, k)
			var center := Vector2(view.x / 2.0, (view.y + 70.0 - 250.0) / 2.0)
			backdrop.position = (center - drawn * aim).clamp(
				view - drawn - Vector2(0, 250), Vector2(0, 70))
		else:
			# Preserve centered cover + pivot zoom on existing unframed pages.
			backdrop.position = (view - backdrop.size) * 0.5 * sc + view * _focus * (1.0 - sc)
	portrait_rect.pivot_offset = portrait_rect.size * 0.5
	var ps := lerpf(1.0, 1.06, k)
	portrait_rect.scale = Vector2(ps, ps)


func _process(delta: float) -> void:
	if _closed:
		return
	elapsed += delta
	_fade.color.a = clampf(_fade_start - elapsed / FADE_TIME, 0.0, 1.0)
	_apply_camera()
	# 逐字打出旁白
	var total := caption.get_total_character_count()
	if caption.visible_characters >= 0:
		_typed += delta * TYPE_SPEED
		if int(_typed) >= total:
			caption.visible_characters = -1
		else:
			caption.visible_characters = int(_typed)
	if actors.visible:
		_animate_actors()
	if qte_row.visible and text_done():
		_qte_started = true
		_qte_timer = maxf(0.0, _qte_timer - delta)
		_update_qte_widget()
		if _qte_hits >= _qte_required or _qte_timer <= 0.0:
			_finish_qte(_qte_hits >= _qte_required)


## 启用角色叠层时播放行走动画。
func _animate_actors() -> void:
	var frame := 0
	if elapsed < 2.0:
		frame = 1 + int(elapsed * 5.0) % 8
	(hero.texture as AtlasTexture).region.position.x = frame * 72
	(soldier.texture as AtlasTexture).region.position.x = frame * 72
	var hero_step := minf(elapsed * 28.0, 56.0)
	var soldier_step := minf(elapsed * 20.0, 40.0)
	hero.offset_left = -72 + hero_step
	hero.offset_right = 72 + hero_step
	soldier.offset_left = -72 - soldier_step
	soldier.offset_right = 72 - soldier_step


func text_done() -> bool:
	return caption.visible_characters < 0


func _input(event: InputEvent) -> void:
	if _closed:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if not bool(current().get("required_choice", false)):
				close()
		elif k == KEY_SPACE or k == KEY_ENTER or k == KEY_KP_ENTER:
			get_viewport().set_input_as_handled()
			press()
		elif k == KEY_1 or k == KEY_2:
			get_viewport().set_input_as_handled()
			var options: Array = current().get("choices", []) if current().get("choices", []) is Array else []
			var index := 0 if k == KEY_1 else 1
			if index < options.size() and options[index] is Dictionary:
				_choose_dialogue(String(options[index].get("id", "")))
		else:
			# 演出期间别让其它热键（L / M / F1…）漏到下面的战役界面
			get_viewport().set_input_as_handled()


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			press()


## 玩家按了「继续」：文字还在打就先补全，已经打完才翻页。
func press() -> void:
	if _closed:
		return
	if not text_done():
		caption.visible_characters = -1
		return
	if qte_row.visible:
		if _qte_started:
			_qte_hits += 1
			_update_qte_widget()
			if _qte_hits >= _qte_required:
				_finish_qte(true)
		return
	if not (current().get("choices", []) as Array).is_empty():
		return
	advance()


func _update_qte_widget() -> void:
	if qte_label == null or qte_bar == null:
		return
	var s := current()
	var qte: Dictionary = s.get("qte", {}) if s.get("qte", {}) is Dictionary else {}
	var prompt := String(qte.get("prompt_zh" if lang == "zh" else "prompt_en", ""))
	qte_label.text = "%s · %d / %d · %.1fs" % [prompt, _qte_hits, _qte_required, _qte_timer]
	qte_bar.max_value = float(maxi(1, _qte_required))
	qte_bar.value = float(_qte_hits)


func _finish_qte(success: bool) -> void:
	if _qte_resolved:
		return
	_qte_resolved = true
	qte_finished.emit(success)
	advance()


## 直接翻到下一页（最后一页之后关闭）。
func advance() -> void:
	if _closed:
		return
	if not (current().get("choices", []) as Array).is_empty():
		return
	page += 1
	if page >= slides.size():
		close()
	else:
		_show_page()


func _choose_dialogue(choice_id: String) -> void:
	if _closed or choice_id == "":
		return
	var s := current()
	var selected: Dictionary = {}
	for option in s.get("choices", []):
		if option is Dictionary and String(option.get("id", "")) == choice_id:
			selected = option
			break
	if selected.is_empty():
		return
	s["required_choice"] = false
	slides[page] = s
	choice_selected.emit(choice_id)
	var followup: Variant = selected.get("followup", {})
	if followup is Dictionary and not followup.is_empty():
		s.erase("choices")
		slides.append(followup.duplicate(true))
		page += 1
		_show_page()
	else:
		close()


func close() -> void:
	if _closed:
		return
	if bool(current().get("required_choice", false)):
		return
	# Esc and the Skip button may bypass text, never a pending rescue decision.
	for i in range(page + 1, slides.size()):
		if slides[i] is Dictionary and bool(slides[i].get("required_choice", false)):
			page = i
			_show_page()
			return
	if qte_row.visible and not _qte_resolved:
		_qte_resolved = true
		qte_finished.emit(false)
	_closed = true
	finished.emit()
	queue_free()
