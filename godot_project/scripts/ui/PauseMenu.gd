extends CanvasLayer
## PauseMenu.gd — 夜潜的暂停菜单（Esc）。
##
## 用 SceneTree.paused 冻结整个世界：清杀兵 / 狂暴者 / 物理 / 粒子 / 计时 / 音频全部停下，
## 只有本层（PROCESS_MODE_ALWAYS）还在响应。
## 菜单项：继续 · 主音量 · 放弃这次夜潜（要点两下确认）· 退出游戏。
## 宿主（NightExplore）连信号做实际动作，本脚本不碰战役数据。

const SovietUI := preload("res://scripts/ui/SovietUI.gd")

signal resumed
signal abort_requested
signal quit_requested

## 战役里是「放弃这次夜潜（背包清空）」；F2 独立跑是「返回战役」。
var abort_label := "放弃这次夜潜"
var abort_hint := "背包清空，活着回 602 室"
var lang := "zh"

var _panel: PanelContainer
var _lbl_head: Label
var _lbl_sub: Label
var _btn_resume: Button
var _lbl_vol_title: Label
var _lbl_cb_title: Label
var _lbl_cb_hint: Label
var _btn_abort: Button
var _btn_quit: Button
var _lbl_foot: Label
var _lbl_hint: Label
var _slider: HSlider
var _lbl_vol: Label
var _cb_colorblind: CheckBox
var _abort_confirm := false


func set_lang(value: String) -> void:
	lang = "en" if value == "en" else "zh"
	_apply_lang()


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()


func is_open() -> bool:
	return visible


func open() -> void:
	if visible:
		return
	_abort_confirm = false
	_apply_lang()
	_sync_abort_button()
	_slider.set_value_no_signal(SaveGame.master_volume * 100.0)
	_sync_volume_label()
	if _cb_colorblind != null:
		_cb_colorblind.set_pressed_no_signal(SaveGame.colorblind_mode)
	visible = true
	get_tree().paused = true


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	resumed.emit()


## 放弃夜潜：第一次只把按钮变成确认态，第二次才真的放弃。返回 true = 已放弃。
func request_abort() -> bool:
	if not _abort_confirm:
		_abort_confirm = true
		_sync_abort_button()
		return false
	visible = false
	get_tree().paused = false
	abort_requested.emit()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			close()
			return
	# 菜单开着时，别让任何按键漏进被暂停的世界
	if event is InputEventKey:
		get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	if visible and is_inside_tree():
		get_tree().paused = false


# ============================================================================
# 界面
# ============================================================================
func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.03, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(460, 0)
	_panel.add_theme_stylebox_override("panel", SovietUI.plate(SovietUI.IRON, SovietUI.STEEL_LIT, 2, 22))
	center.add_child(_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_panel.add_child(v)

	_lbl_head = Label.new()
	_lbl_head.text = "ПАУЗА · 暂停"
	_lbl_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_head.add_theme_font_override("font", SovietUI.display_font())
	_lbl_head.add_theme_font_size_override("font_size", 30)
	_lbl_head.add_theme_color_override("font_color", SovietUI.BONE)
	v.add_child(_lbl_head)

	_lbl_sub = Label.new()
	_lbl_sub.text = "世界冻住了。雪还悬在半空。"
	_lbl_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	SovietUI.label_font(_lbl_sub)
	_lbl_sub.add_theme_font_size_override("font_size", 13)
	_lbl_sub.add_theme_color_override("font_color", SovietUI.BONE_DIM)
	v.add_child(_lbl_sub)
	v.add_child(SovietUI.rule(SovietUI.STEEL))

	_btn_resume = _button("继续（Esc）", true)
	_btn_resume.pressed.connect(close)
	v.add_child(_btn_resume)

	# 主音量
	var vrow := HBoxContainer.new()
	vrow.add_theme_constant_override("separation", 10)
	_lbl_vol_title = Label.new()
	_lbl_vol_title.text = "主音量"
	SovietUI.label_font(_lbl_vol_title)
	_lbl_vol_title.add_theme_font_size_override("font_size", 14)
	_lbl_vol_title.add_theme_color_override("font_color", SovietUI.BONE)
	vrow.add_child(_lbl_vol_title)
	_slider = HSlider.new()
	_slider.min_value = 0.0
	_slider.max_value = 100.0
	_slider.step = 5.0
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.value_changed.connect(_on_volume)
	vrow.add_child(_slider)
	_lbl_vol = Label.new()
	_lbl_vol.custom_minimum_size = Vector2(48, 0)
	_lbl_vol.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_vol.add_theme_font_override("font", SovietUI.mono_font())
	_lbl_vol.add_theme_font_size_override("font_size", 14)
	_lbl_vol.add_theme_color_override("font_color", SovietUI.OCHRE)
	vrow.add_child(_lbl_vol)
	v.add_child(vrow)

	# 色觉辅助：形状冗余默认常开，这里只叠加单字标签并加粗线型（关掉也不丢冗余）
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 10)
	_lbl_cb_title = Label.new()
	_lbl_cb_title.text = "色觉辅助"
	SovietUI.label_font(_lbl_cb_title)
	_lbl_cb_title.add_theme_font_size_override("font_size", 14)
	_lbl_cb_title.add_theme_color_override("font_color", SovietUI.BONE)
	arow.add_child(_lbl_cb_title)
	_cb_colorblind = CheckBox.new()
	_cb_colorblind.text = "声纹加注文字 / 加粗线型"
	_cb_colorblind.focus_mode = Control.FOCUS_NONE
	_cb_colorblind.add_theme_font_override("font", SovietUI.body_font())
	_cb_colorblind.add_theme_font_size_override("font_size", 13)
	_cb_colorblind.add_theme_color_override("font_color", SovietUI.BONE_DIM)
	_cb_colorblind.toggled.connect(_on_colorblind)
	arow.add_child(_cb_colorblind)
	v.add_child(arow)

	_lbl_cb_hint = Label.new()
	_lbl_cb_hint.text = "声纹的线型与图标始终显示，不依赖此开关。"
	_lbl_cb_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	SovietUI.label_font(_lbl_cb_hint)
	_lbl_cb_hint.add_theme_font_size_override("font_size", 13)
	_lbl_cb_hint.add_theme_color_override("font_color", SovietUI.BONE_DIM)
	v.add_child(_lbl_cb_hint)

	v.add_child(SovietUI.rule(SovietUI.STEEL))

	_btn_abort = _button(abort_label)
	_btn_abort.pressed.connect(func(): request_abort())
	v.add_child(_btn_abort)
	_lbl_hint = Label.new()
	_lbl_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	SovietUI.label_font(_lbl_hint)
	_lbl_hint.add_theme_font_size_override("font_size", 13)
	_lbl_hint.add_theme_color_override("font_color", SovietUI.BONE_DIM)
	v.add_child(_lbl_hint)

	_btn_quit = _button("退出游戏")
	_btn_quit.pressed.connect(func(): quit_requested.emit())
	v.add_child(_btn_quit)

	_lbl_foot = Label.new()
	_lbl_foot.text = "存档点：每次回到 602 室和结算页自动存档。夜潜中途退出 = 这一夜没发生过。"
	_lbl_foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	SovietUI.label_font(_lbl_foot)
	_lbl_foot.add_theme_font_size_override("font_size", 13)
	_lbl_foot.add_theme_color_override("font_color", SovietUI.BONE_DIM)
	v.add_child(_lbl_foot)
	_apply_lang()


func _apply_lang() -> void:
	var en := lang == "en"
	if _lbl_head != null:
		_lbl_head.text = "ПАУЗА · PAUSE" if en else "ПАУЗА · 暂停"
	if _lbl_sub != null:
		_lbl_sub.text = "The world freezes. Snow hangs in mid-air." if en else "世界冻住了。雪还悬在半空。"
	if _btn_resume != null:
		_btn_resume.text = "Resume (Esc)" if en else "继续（Esc）"
	if _lbl_vol_title != null:
		_lbl_vol_title.text = "Master Volume" if en else "主音量"
	if _lbl_cb_title != null:
		_lbl_cb_title.text = "Colorblind Assist" if en else "色觉辅助"
	if _cb_colorblind != null:
		_cb_colorblind.text = "Text tags & bolder ripple lines" if en else "声纹加注文字 / 加粗线型"
	if _lbl_cb_hint != null:
		_lbl_cb_hint.text = "Ripple line patterns and icons always stay on regardless of this toggle." if en \
			else "声纹的线型与图标始终显示，不依赖此开关。"
	if _btn_quit != null:
		_btn_quit.text = "Quit Game" if en else "退出游戏"
	if _lbl_foot != null:
		_lbl_foot.text = "Checkpoints: autosaves on returning to Room 602 and the debrief screen. Quitting mid-raid discards this night." if en \
			else "存档点：每次回到 602 室和结算页自动存档。夜潜中途退出 = 这一夜没发生过。"
	_sync_abort_button()


func _button(txt: String, primary := false) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 44)
	SovietUI.dress_button(b, primary, 16)
	b.focus_mode = Control.FOCUS_NONE
	return b


func _sync_abort_button() -> void:
	if _btn_abort == null:
		return
	var en := lang == "en"
	if _abort_confirm:
		_btn_abort.text = ("Confirm: %s?" % abort_label) if en else ("确认：%s？" % abort_label)
		_btn_abort.add_theme_color_override("font_color", SovietUI.BLOOD_LIT)
		_lbl_hint.text = (("Click again to confirm · " if en else "再点一次确认 · ") + abort_hint)
	else:
		_btn_abort.text = abort_label
		_btn_abort.add_theme_color_override("font_color", SovietUI.BONE)   # dress_button 的非主按钮色
		_lbl_hint.text = abort_hint


func _on_volume(v: float) -> void:
	SaveGame.set_master_volume(v / 100.0)
	_sync_volume_label()


func _on_colorblind(on: bool) -> void:
	SaveGame.set_colorblind_mode(on)


func _sync_volume_label() -> void:
	_lbl_vol.text = "%d%%" % int(round(_slider.value))
