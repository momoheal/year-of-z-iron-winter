extends CanvasLayer
## CampaignHUD.gd — 「一夜」探索循环的 CanvasLayer 界面层（纯代码构建，无 .tscn 依赖）。
##
## 对应 HTML Exploration Demo 的四块界面：
##   · 顶栏：标题 / 第 N 天 / 卌 划痕 / 语言 / 日志 / 帮助 / 音效 / 跳转机制场
##   · 基地：三栏（状态 · 队伍与武器库 · 目标 / 地点 / 真名 / 事件）
##   · 地图：右侧节点卡（危险 / 时长 / 寒冷 / 物资 / 容器余量 / 伙伴 / 携带物 / 出发）
##   · 结算：带回物资 / 本次记录 / 事件 / 武器架更新 / 日志背面
## 以及四个模态框：剧情节拍、抉择 A、日志、帮助、放弃夜潜确认。
##
## 刷新策略：界面闲置时按状态签名整块重建（简单可靠）；夜潜进行中只更新常驻标签，
## 不重建控件，避免每帧 GC。世界本身由 Campaign.gd 的 _draw() 绘制。

signal ui_sfx(name: String)

const Data := preload("res://scripts/CampaignData.gd")
const SovietUI := preload("res://scripts/ui/SovietUI.gd")
const LevelBeats := preload("res://scripts/night/LevelBeats.gd")
const SovietChrome := preload("res://scripts/ui/SovietChrome.gd")
const SovietStarMeter := preload("res://scripts/ui/SovietStarMeter.gd")
const Opening := preload("res://scripts/ui/Opening.gd")
const StorySlides := preload("res://scripts/ui/StorySlides.gd")
const CutsceneData := preload("res://scripts/data/CutsceneData.gd")
const Tutorial := preload("res://scripts/ui/Tutorial.gd")
const SaveLoadMenu := preload("res://scripts/ui/SaveLoadMenu.gd")
const ArtArchive := preload("res://scripts/ui/ArtArchive.gd")

const SCREEN := Vector2(1920, 1080)
const TOP_H := 70.0
const FONT_SIZES := {"h1": 34, "h2": 22, "h3": 17, "body": 14, "small": 12}

# 伙伴立绘；未知 id 时退回 CampaignData 中的三字母标记。
const MATE_ART := {
	"ash": "res://art/30_props/PRP_Ash_Stand.png",
	"anna": "res://art/30_props/PRP_Anna_Stand.png",
	"gulya": "res://art/30_props/PRP_Gulya_Stand.png",
	"pavel": "res://art/30_props/PRP_Pavel_Stand.png",
	"ivan": "res://art/30_props/PRP_Ivan_Stand.png",
	"yelena": "res://art/30_props/PRP_Yelena_Stand.png",
	"zakhar": "res://art/30_props/PRP_Zakhar_Stand.png",
}
# 剧情角色四态胸像：calm 平静 / sad 悲伤 / intense 激动 / wry 苦笑
const STORY_PORTRAITS := {
	"osk": {
		"calm": preload("res://art/10_characters/portraits/PRT_OSK_Calm.png"),
		"sad": preload("res://art/10_characters/portraits/PRT_OSK_Sad.png"),
		"intense": preload("res://art/10_characters/portraits/PRT_OSK_Intense.png"),
		"wry": preload("res://art/10_characters/portraits/PRT_OSK_Wry.png"),
		"death": preload("res://art/10_characters/portraits/PRT_OSK_Death.png"),
	},
	"aleksei": {
		"calm": preload("res://art/10_characters/portraits/PRT_Aleksei_Calm.png"),
		"sad": preload("res://art/10_characters/portraits/PRT_Aleksei_Sad.png"),
		"intense": preload("res://art/10_characters/portraits/PRT_Aleksei_Intense.png"),
		"wry": preload("res://art/10_characters/portraits/PRT_Aleksei_Wry.png"),
	},
	"chernov": {
		"calm": preload("res://art/10_characters/portraits/PRT_Chernov_Calm.png"),
		"sad": preload("res://art/10_characters/portraits/PRT_Chernov_Sad.png"),
		"intense": preload("res://art/10_characters/portraits/PRT_Chernov_Intense.png"),
		"wry": preload("res://art/10_characters/portraits/PRT_Chernov_Wry.png"),
	},
	"fyodor": {
		"calm": preload("res://art/10_characters/portraits/PRT_Fyodor_Calm.png"),
		"sad": preload("res://art/10_characters/portraits/PRT_Fyodor_Sad.png"),
		"intense": preload("res://art/10_characters/portraits/PRT_Fyodor_Intense.png"),
		"wry": preload("res://art/10_characters/portraits/PRT_Fyodor_Wry.png"),
	},
	"ivan": {
		"calm": preload("res://art/10_characters/portraits/PRT_Ivan_Calm.png"),
		"sad": preload("res://art/10_characters/portraits/PRT_Ivan_Sad.png"),
		"intense": preload("res://art/10_characters/portraits/PRT_Ivan_Intense.png"),
		"wry": preload("res://art/10_characters/portraits/PRT_Ivan_Wry.png"),
	},
	"anna": {
		"calm": preload("res://art/10_characters/portraits/PRT_Anna_Calm.png"),
		"sad": preload("res://art/10_characters/portraits/PRT_Anna_Sad.png"),
		"intense": preload("res://art/10_characters/portraits/PRT_Anna_Intense.png"),
		"wry": preload("res://art/10_characters/portraits/PRT_Anna_Wry.png"),
	},
	"pasha": {
		"calm": preload("res://art/10_characters/portraits/PRT_Pasha_Calm.png"),
		"sad": preload("res://art/10_characters/portraits/PRT_Pasha_Sad.png"),
		"intense": preload("res://art/10_characters/portraits/PRT_Pasha_Intense.png"),
		"wry": preload("res://art/10_characters/portraits/PRT_Pasha_Wry.png"),
	},
	"gulya": {
		"calm": preload("res://art/10_characters/portraits/PRT_Gulya_Calm.png"),
		"sad": preload("res://art/10_characters/portraits/PRT_Gulya_Sad.png"),
		"intense": preload("res://art/10_characters/portraits/PRT_Gulya_Intense.png"),
		"wry": preload("res://art/10_characters/portraits/PRT_Gulya_Wry.png"),
	},
	"lana": {
		"calm": preload("res://art/10_characters/portraits/PRT_Lana_Calm.png"),
		"sad": preload("res://art/10_characters/portraits/PRT_Lana_Sad.png"),
		"intense": preload("res://art/10_characters/portraits/PRT_Lana_Intense.png"),
		"wry": preload("res://art/10_characters/portraits/PRT_Lana_Wry.png"),
	},
	"pavel": {
		"calm": preload("res://art/10_characters/portraits/PRT_Pavel_Calm.png"),
		"sad": preload("res://art/10_characters/portraits/PRT_Pavel_Sad.png"),
		"intense": preload("res://art/10_characters/portraits/PRT_Pavel_Intense.png"),
		"wry": preload("res://art/10_characters/portraits/PRT_Pavel_Wry.png"),
	},
	"ash": {
		"calm": preload("res://art/10_characters/portraits/PRT_Ash_Calm.png"),
		"sad": preload("res://art/10_characters/portraits/PRT_Ash_Sad.png"),
		"intense": preload("res://art/10_characters/portraits/PRT_Ash_Intense.png"),
		"wry": preload("res://art/10_characters/portraits/PRT_Ash_Wry.png"),
	},
	"leonov": {
		"calm": preload("res://art/10_characters/portraits/PRT_Leonov_Calm.png"),
		"sad": preload("res://art/10_characters/portraits/PRT_Leonov_Sad.png"),
		"intense": preload("res://art/10_characters/portraits/PRT_Leonov_Intense.png"),
		"wry": preload("res://art/10_characters/portraits/PRT_Leonov_Wry.png"),
	},
	"yelena": {
		"calm": preload("res://art/10_characters/portraits/PRT_Yelena_Calm.png"),
		"sad": preload("res://art/10_characters/portraits/PRT_Yelena_Sad.png"),
		"intense": preload("res://art/10_characters/portraits/PRT_Yelena_Intense.png"),
		"wry": preload("res://art/10_characters/portraits/PRT_Yelena_Wry.png"),
	},
	"zakhar": {
		"calm": preload("res://art/10_characters/portraits/PRT_Zakhar_Calm.png"),
		"sad": preload("res://art/10_characters/portraits/PRT_Zakhar_Sad.png"),
		"intense": preload("res://art/10_characters/portraits/PRT_Zakhar_Intense.png"),
		"wry": preload("res://art/10_characters/portraits/PRT_Zakhar_Wry.png"),
	},
	"katya": {
		"calm": preload("res://art/10_characters/portraits/PRT_Katya_Calm.png"),
		"sad": preload("res://art/10_characters/portraits/PRT_Katya_Sad.png"),
		"intense": preload("res://art/10_characters/portraits/PRT_Katya_Intense.png"),
		"wry": preload("res://art/10_characters/portraits/PRT_Katya_Wry.png"),
	},
	"lyudmila": {
		"calm": preload("res://art/10_characters/portraits/PRT_Lyudmila_Calm.png"),
		"sad": preload("res://art/10_characters/portraits/PRT_Lyudmila_Sad.png"),
		"intense": preload("res://art/10_characters/portraits/PRT_Lyudmila_Intense.png"),
		"wry": preload("res://art/10_characters/portraits/PRT_Lyudmila_Wry.png"),
	},
	"vikina": {
		"calm": preload("res://art/10_characters/portraits/PRT_Vikina_Calm.png"),
		"sad": preload("res://art/10_characters/portraits/PRT_Vikina_Sad.png"),
		"intense": preload("res://art/10_characters/portraits/PRT_Vikina_Intense.png"),
		"wry": preload("res://art/10_characters/portraits/PRT_Vikina_Wry.png"),
	},
	"dispatcher": {"calm": preload("res://art/10_characters/portraits/PRT_Dispatcher_Calm.png")},
	"sergei": {"calm": preload("res://art/10_characters/portraits/PRT_Sergei_Calm.png")},
	"accountant": {"calm": preload("res://art/10_characters/portraits/PRT_Accountant_Calm.png")},
	"vasily": {"calm": preload("res://art/10_characters/portraits/PRT_Vasily_Calm.png")},
	"zhukov": {"calm": preload("res://art/10_characters/portraits/PRT_Zhukov_Calm.png")},
	"medicine_seller": {"calm": preload("res://art/10_characters/portraits/PRT_MedicineSeller_Calm.png")},
	"boyko": {"calm": preload("res://art/10_characters/portraits/PRT_Boyko_Calm.png")},
	"jana": {"calm": preload("res://art/10_characters/portraits/PRT_Jana_Calm.png")},
}
const STORY_SPEAKERS := {
	"切尔诺夫中士": "chernov",
	"费奥多尔老爹": "fyodor",
	"老轨伊万": "ivan",
	"伊万": "ivan",
	"安娜（0419）": "anna",
	"安娜": "anna",
	"帕沙": "pasha",
	"清杀队新兵帕沙": "pasha",
	"古丽娅": "gulya",
	"古丽娅医生": "gulya",
	"拉娜": "lana",
	"拉娜（妹妹）": "lana",
	"拉娜（0420）": "lana",
	"帕维尔老爹": "pavel",
	"七级钳工帕维尔": "pavel",
	"帕维尔": "pavel",
	"灰烬": "ash",
	"灰狼犬灰烬": "ash",
	"梁诺夫": "leonov",
	"梁诺夫医生": "leonov",
	"叶莲娜": "yelena",
	"核算员扎哈尔": "zakhar",
	"旁白 / 阿列克谢": "aleksei",
	"旁白": "aleksei",
	"阿列克谢": "aleksei",
	"调度长": "dispatcher",
	"“老轨”伊万": "ivan",
	"老轨伊万（列车长）": "ivan",
	"卡佳妈妈": "katya",
	"回退期的母亲": "katya",
	"谢尔盖": "sergei",
	"核算员": "accountant",
	"柳德米拉大娘": "lyudmila",
	"维京娜": "vikina",
	"费奥多尔": "fyodor",
	"瓦西里": "vasily",
	"茹科夫专员": "zhukov",
	"假药贩": "medicine_seller",
	"博伊科": "boyko",
	"佳娜": "jana",
	"督察专员": "osk",
	"清杀队": "osk",
}
const STORY_PORTRAIT_NAMES := {
	"aleksei": "Aleksei", "chernov": "Chernov", "fyodor": "Fyodor", "ivan": "Ivan",
	"anna": "Anna", "pasha": "Pasha", "gulya": "Gulya", "lana": "Lana",
	"pavel": "Pavel", "ash": "Ash", "leonov": "Leonov", "yelena": "Yelena",
	"zakhar": "Zakhar", "osk": "OSK", "katya": "Katya",
	"lyudmila": "Lyudmila", "vikina": "Vikina",
}
# 未存档身份统一使用中性档案占位，绝不借用其他角色的人脸。
const STORY_PORTRAIT_PLACEHOLDER := preload(
	"res://art/10_characters/portraits/PRT_Placeholder_NoPhoto.png")
const MAP_ART_FOLDERS := {
	"boiler": "Boiler", "coldstore": "Coldstore", "yard": "Yard", "underpass": "Underpass",
	"canteen": "Canteen", "sanitarium": "Sanitarium", "market": "Market", "manor": "Manor",
	"marshalling": "Marshalling", "mine": "MineNo3", "birch": "Birch", "workshop": "Workshop",
	"greenhouse": "Greenhouse", "archive": "Archive",
}
const ENDING_TITLES := {
	"ENDING_A_RETURN_HOME": ["结局 A · 留在 602", "ENDING A · ROOM 602"],
	"ENDING_B_FLAWED_LIBERATION": ["结局 B · 有瑕的破晓", "ENDING B · FLAWED DAWN"],
	"ENDING_C_NUMBNESS": ["结局 C · 铁窗之下", "ENDING C · BENEATH THE IRON"],
	"TRUE_ALPHA_HELLO_LANA": ["真结局 α · 你好，拉娜", "TRUE ENDING α · HELLO, LANA"],
	"TRUE_BETA_OUTLAND_FIRE": ["真结局 β · 城外篝火", "TRUE ENDING β · OUTLAND FIRE"],
}

var sim
var game
var font: SystemFont
var root: Control
var body: Control
var modal: Control
var top_bar: PanelContainer

var sound_on := true
var _sig := ""
var _modal_kind := ""
var _live: Dictionary = {}
var _story_line := 0
var _story_beat := ""
var _departure_error := false
var _room_zone_view := "mother"
var _new_confirm := false          # 标题页：已有存档时「新的一局」要点两下
var _save_warn := ""               # 自动存档失败的原因（顶栏副标题变红显示）
var _save_warn_until := 0          # 显示到什么时候（Time.get_ticks_msec）
var _save_note_until := 0          # 「已自动存档」提示显示到什么时候
var cutscene: Node = null          # 正在播的图片幻灯（序章 / 抉择余波）；播完自己 queue_free
var tutorial: Node = null          # 正在显示的新手引导
var save_menu: Node = null         # 打开着的存档 / 读档面板
var art_archive: CanvasLayer = null
var _sub_warn_shown := false       # 副标题当前是不是警告色（只在切换时改字色，别每帧发主题变更）

# 顶栏标签与按钮
var _lbl_title: Label
var _lbl_day: Label
var _lbl_tally: Label
var _lbl_sub: Label
var _btn_lang: Button
var _btn_log: Button
var _btn_art: Button
var _btn_help: Button
var _btn_sound: Button
var _btn_save: Button
var _chrome

func bind_campaign(campaign_sim, campaign_node) -> void:
	sim = campaign_sim
	game = campaign_node
	if root != null:
		_refresh(true)

func _ready() -> void:
	layer = 12
	font = SovietUI.body_font()
	root = Control.new()
	root.name = "CampaignUIRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_build_top_bar()

	body = Control.new()
	body.name = "Body"
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.offset_top = TOP_H + 8
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(body)

	modal = Control.new()
	modal.name = "Modal"
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(modal)

	# 界面按状态签名整块重建，签名不含窗口尺寸：拖边框 / 切全屏时得手动推一次重建，
	# 否则下面那些按 _canvas() 算出来的宽度只会停在启动那一刻。
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)

	if sim != null:
		_refresh(true)

# ============================================================================
# 控件工厂
# ============================================================================
## 全项目的面板底纹：方形、粗边、留白（radius 只为兼容旧调用，钢板没有圆角）
func _sb(bg: Color, border: Color, _radius: int = 8, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(maxi(1, border_w))
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 15
	sb.content_margin_right = 15
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb

func _label(txt: String, size: int = 14, col: Color = SovietUI.BONE) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _rich(size: int = 14) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.add_theme_font_override("normal_font", font)
	r.add_theme_font_override("bold_font", font)
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_color_override("default_color", SovietUI.BONE)
	return r

func _btn(txt: String, cb: Callable, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 38)
	SovietUI.dress_button(b, primary, 15)
	b.pressed.connect(cb)
	b.pressed.connect(func(): ui_sfx.emit("beep"))
	return b

func _panel(min_w: float = 0.0, min_h: float = 0.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", SovietUI.plate(SovietUI.IRON, SovietUI.STEEL, 2, 15))
	if min_w > 0.0 or min_h > 0.0:
		p.custom_minimum_size = Vector2(min_w, min_h)
	return p

func _vbox(sep: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v

func _hbox(sep: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h

func _bar(pct: float, col: Color, h: float = 10.0) -> ProgressBar:
	var b := ProgressBar.new()
	b.min_value = 0.0
	b.max_value = 100.0
	b.value = clampf(pct, 0.0, 100.0)
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, h)
	var bg := StyleBoxFlat.new()
	bg.bg_color = SovietUI.INK
	bg.border_color = SovietUI.STEEL
	bg.set_border_width_all(1)
	var fg := StyleBoxFlat.new()
	fg.bg_color = col
	# 填充分成两段，做出「分段表尺」的钢印感
	fg.border_color = Color(0, 0, 0, 0.35)
	fg.set_border_width_all(1)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	return b

func _sep() -> Control:
	var c := ColorRect.new()
	c.color = SovietUI.PLATE
	c.custom_minimum_size = Vector2(0, 1)
	return c

func _chip(txt: String, col: Color = SovietUI.STEEL_LIT, txt_col: Color = SovietUI.BONE) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _sb(SovietUI.PLATE, col, 6, 1)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	var l := _label(txt, FONT_SIZES["small"], txt_col)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	p.add_child(l)
	return p

## _label() 默认自动换行，但换行 Label 的最小宽度≈0：放进 HBox / CenterContainer 又没要
## EXPAND 时，容器按最小宽度排它，于是被挤成「一字一行」、把整行撑高、图标压到字上。
## 每次重建界面后扫一遍：处在这种位置的 Label 关掉换行；竖排里的、EXPAND 的照旧换行。
func _unwrap_cramped(node: Node) -> void:
	for c in node.get_children():
		if c is Label and (c as Label).autowrap_mode != TextServer.AUTOWRAP_OFF and _is_cramped(c):
			(c as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
		_unwrap_cramped(c)


## 从 Label 往上找：穿过不 EXPAND 的 Panel / Margin 外壳，碰到横排 / 居中容器 = 会被挤。
static func _is_cramped(l: Control) -> bool:
	var n: Control = l
	while n != null:
		if n.size_flags_horizontal & Control.SIZE_EXPAND:
			return false
		var parent := n.get_parent()
		if parent is HBoxContainer or parent is CenterContainer:
			return true
		if not (parent is PanelContainer or parent is MarginContainer):
			return false
		n = parent as Control
	return false


func _clear(node: Node) -> void:
	if node == null:
		return
	for c in node.get_children():
		c.queue_free()
		node.remove_child(c)

func _tr(zh: String, en: String) -> String:
	return zh if sim != null and sim.lang == "zh" else en

## 当前画布尺寸（单位与本文件里所有 offset / minimum 尺寸一致）。
## project.godot 用 stretch/mode="canvas_items" + aspect="expand"：窗口比 16:9 更宽 / 更高时，
## 画布会跟着变大（2560×1080 → 画布 2560×1080；1920×1440 → 画布 1920×1440）。
## 写死 1920×1080 的面板宽度 / 偏移在那种窗口下会拉伸或错位，所以统一从这里取值。
func _canvas() -> Vector2:
	var vp := get_viewport()
	if vp != null:
		var r := vp.get_visible_rect().size
		if r.x > 1.0 and r.y > 1.0:
			return r
	if root != null and root.size.x > 1.0 and root.size.y > 1.0:
		return root.size
	return SCREEN


## 按画布宽度等比缩放一个 1920 下的基准值，并夹在 [lo, hi] 之间（1920 下原样返回）。
func _scaled_x(base: float, lo: float, hi: float) -> float:
	return clampf(base * _canvas().x / SCREEN.x, lo, hi)


## 按画布高度等比缩放一个 1080 下的基准值，并夹在 [lo, hi] 之间（1080 下原样返回）。
func _scaled_y(base: float, lo: float, hi: float) -> float:
	return clampf(base * _canvas().y / SCREEN.y, lo, hi)


## 窗口尺寸变了（玩家拖边框 / 切全屏）：界面是按签名整块重建的，签名里没有尺寸，
## 不强制重建的话自适应只会停在启动那一刻。
func _on_viewport_resized() -> void:
	if sim == null or root == null:
		return
	_sig = ""
	_refresh(false)

# ============================================================================
# 顶栏
# ============================================================================
func _build_top_bar() -> void:
	# ---- 整屏金属框（暗角 / 角码 / 铆钉 / 扫描线 / 红星厂标） ----
	_chrome = SovietChrome.new()
	_chrome.name = "Chrome"
	_chrome.font = SovietUI.mono_font()
	_chrome.zone = "НОВОРСК-17 · 602 КВ. · ГОД Z"
	root.add_child(_chrome)

	top_bar = PanelContainer.new()
	top_bar.add_theme_stylebox_override("panel", _sb(SovietUI.INK, SovietUI.STEEL, 0, 0))
	top_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_bottom = TOP_H
	top_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(top_bar)

	# 顶栏下沿的军旗红细条：整块界面唯一的「红章」
	var rule := ColorRect.new()
	rule.color = SovietUI.BLOOD
	rule.set_anchors_preset(Control.PRESET_TOP_WIDE)
	rule.offset_top = TOP_H - 3
	rule.offset_bottom = TOP_H
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(rule)

	var h := _hbox(14)
	h.add_theme_constant_override("separation", 16)
	top_bar.add_child(h)

	var tl := _vbox(0)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_title = _label("Z年纪事 · 凛冬铁轨", 24, SovietUI.BONE)
	_lbl_title.add_theme_font_override("font", SovietUI.display_font())
	tl.add_child(_lbl_title)
	_lbl_sub = _label("ГОД Z · ЖЕЛЕЗНАЯ ЗИМА　|　YEAR OF Z: IRON WINTER", 11, SovietUI.BONE_DIM)
	_lbl_sub.add_theme_font_override("font", SovietUI.mono_font())
	tl.add_child(_lbl_sub)
	h.add_child(tl)

	_lbl_day = _label("第 1 天 · 夜", 16, SovietUI.BONE)
	_lbl_day.add_theme_font_override("font", SovietUI.mono_font())
	_lbl_day.autowrap_mode = TextServer.AUTOWRAP_OFF     # HBox 里自动换行的 Label 会被挤成一字一行
	_lbl_day.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(_lbl_day)
	var tally_box := PanelContainer.new()
	tally_box.add_theme_stylebox_override("panel", SovietUI.brass(6))
	h.add_child(tally_box)
	_lbl_tally = _label("卌 0", 16, SovietUI.OCHRE)
	_lbl_tally.add_theme_font_override("font", SovietUI.display_font())
	_lbl_tally.autowrap_mode = TextServer.AUTOWRAP_OFF
	tally_box.add_child(_lbl_tally)

	_btn_lang = _btn("中文 / EN (L)", func(): sim.toggle_lang())
	h.add_child(_btn_lang)
	_btn_log = _btn("日志 (Tab)", func(): sim.logbook_open = true)
	h.add_child(_btn_log)
	_btn_art = _btn("美术档案", open_art_archive)
	h.add_child(_btn_art)
	_btn_help = _btn("帮助 (?)", func(): sim.help_open = true)
	h.add_child(_btn_help)
	_btn_sound = _btn("音效：开 (M)", _toggle_sound)
	h.add_child(_btn_sound)
	_btn_save = _btn("存档 / 读档 (F9)", open_save_menu)
	h.add_child(_btn_save)

func _toggle_sound() -> void:
	sound_on = not sound_on
	_sync_sound_button()


func toggle_sound() -> void:
	## M 键 / Campaign.gd 的入口（按钮本身直接调 _toggle_sound）
	_toggle_sound()


func set_sound_on(value: bool) -> void:
	## 从节点化夜潜场景回来时，把那边的 M 键状态同步回顶栏按钮
	sound_on = value
	_sync_sound_button()


func _sync_sound_button() -> void:
	if _btn_sound != null:
		if sim != null and sim.lang == "en":
			_btn_sound.text = "SFX: ON (M)" if sound_on else "SFX: OFF (M)"
		else:
			_btn_sound.text = "音效：开 (M)" if sound_on else "音效：关 (M)"


func _ending_title_for(key: String, lang: String) -> String:
	var pair: Array = ENDING_TITLES.get(key, [])
	if pair.size() == 2:
		return String(pair[0 if lang == "zh" else 1])
	return key


func open_art_archive() -> void:
	if is_instance_valid(art_archive):
		return
	var archive = ArtArchive.new()
	archive.configure(String(sim.lang) if sim != null else "zh")
	art_archive = archive
	art_archive.tree_exited.connect(_on_art_archive_closed)
	add_child(art_archive)


func _on_art_archive_closed() -> void:
	art_archive = null

# ============================================================================
# 刷新
# ============================================================================
func refresh() -> void:
	if sim == null:
		return
	if not overlay_active():
		sim.prepare_base_story_events()
	_refresh(false)
	_advance_campaign_story_slides()


func _advance_campaign_story_slides() -> void:
	if sim == null or overlay_active() or sim.story_open or sim.logbook_open or sim.help_open or sim.abort_confirm:
		return
	if sim.phase == "base":
		var event_id: String = sim.take_story_slide()
		if event_id == "":
			return
		var context: Dictionary = sim.flags.duplicate(true)
		context["pavel_present"] = String(sim.flags.get("fire_rescue_mate", "")) == "pavel"
		context["ash_present"] = bool(sim.flags.get("fire_rescue_ash_present", false))
		context["yelena_present"] = String(sim.flags.get("manor_outcome_mate", "")) == "yelena" \
			or (sim.mate == "yelena" and bool(sim.mates.get("yelena", false)))
		context["manor_plan"] = String(sim.flags.get("manor_outcome_plan", "evidence"))
		context["crag_rescue_scope"] = "lana" if bool(sim.flags.get("crag_rescue_lana", false)) \
			else ("all" if bool(sim.flags.get("crag_rescue_all", false)) else "")
		context["broadcast_mate"] = String(sim.flags.get("broadcast_slide_mate", ""))
		context["broadcast_names_aired"] = bool(sim.flags.get("broadcast_names", false)) \
			and not bool(sim.flags.get("broadcast_omit_names", false))
		context["market_mate"] = String(sim.last_report.get("mate", ""))
		var pages: Array = CutsceneData.story_event_slides(event_id, context)
		if pages.is_empty():
			return
		_persist_story_cutscene_state()
		var headings := {
			"archive_copy": ["档案馆 · 0420 退件底单", "ARCHIVE · FILE 0420 COPY"],
			"station_route": ["西站 · 交接底单", "WEST YARD · HANDOVER COPY"],
			"eagle_escape": ["鹰嘴崖 · 第三节车厢", "EAGLE'S CRAG · BOXCAR THREE"],
			"evidence_handover": ["602 室 · 三份证据", "ROOM 602 · THREE PIECES OF EVIDENCE"],
			"broadcast_complete": ["302 台 · 城市听见了", "TOWER 302 · THE CITY HEARD"],
			"market_refuge": ["黑市 · 一夜栖身处", "MARKET · ONE-NIGHT REFUGE"],
			"fire_rescue": ["住宅区 · 烟里的出口", "RESIDENTIAL BLOCK · AN EXIT THROUGH SMOKE"],
			"canteen_aftermath": ["东街食堂 · 瓦西里的名字", "EAST STREET CANTEEN · VASILY'S NAME"],
			"manor_outcome": ["松林庄园 · 你带走的东西", "PINE MANOR · WHAT YOU CARRIED OUT"],
			"zakhar_betrayed": ["西站 · 扎哈尔离队", "WEST YARD · ZAKHAR LEAVES"],
			"mother_lost": ["602 室 · 空床", "ROOM 602 · THE EMPTY BED"],
		}
		var heading: Array = headings.get(event_id, ["剧情记录", "STORY RECORD"])
		play_slides(pages, String(heading[0]), String(heading[1]))
		return
	if sim.phase == "ending" and not bool(sim.flags.get("ending_cutscene_seen", false)):
		var ending_key := String(sim.flags.get("final_ending", sim.ending_key()))
		var ending_pages: Array = CutsceneData.ending_slides(ending_key, sim.mother_alive, sim.ending_scene_context())
		if ending_pages.is_empty():
			return
		sim.flags["ending_cutscene_seen"] = true
		_persist_story_cutscene_state()
		play_slides(ending_pages,
			"结局与余波 · " + _ending_title_for(ending_key, "zh"),
			"ENDING & AFTERMATH · " + _ending_title_for(ending_key, "en"))


func _persist_story_cutscene_state() -> void:
	if not SaveGame.can_save(sim):
		return
	if game != null and game.has_method("request_autosave"):
		game.request_autosave()
	elif not SaveGame.save(sim) and SaveGame.last_error != "":
		warn_save(SaveGame.last_error)

func _refresh(force: bool) -> void:
	if sim == null or root == null:
		return
	if _lbl_title != null:
		_lbl_title.text = _tr("Z年纪事 · 凛冬铁轨", "YEAR OF Z: IRON WINTER")
	_lbl_day.text = ("第 %d 天 · 夜" % sim.day) if sim.lang == "zh" else ("DAY %d · NIGHT" % sim.day)
	_lbl_tally.text = "卌 %d" % sim.tally
	var warn := _save_warn != "" and Time.get_ticks_msec() < _save_warn_until
	if warn:
		_lbl_sub.text = ("存档失败：" + _save_warn) if sim.lang == "zh" else "SAVE FAILED: " + _save_warn
	elif Time.get_ticks_msec() < _save_note_until:
		_lbl_sub.text = "已自动存档 · 第 %d 天" % sim.day if sim.lang == "zh" else "AUTOSAVED · DAY %d" % sim.day
	else:
		if bool(sim.flags.get("market_refuge_found", false)):
			_lbl_sub.text = ("黑市栖身处已找到 · 602 室仍可返回" if sim.lang == "zh" else "MARKET REFUGE FOUND · ROOM 602 REMAINS OPEN")
		else:
			_lbl_sub.text = ("诺沃斯克-17 · 602 室档案" if sim.lang == "zh" else "NOVORSK-17 · ROOM 602 DOSSIER")
	if warn != _sub_warn_shown:
		_sub_warn_shown = warn
		_lbl_sub.add_theme_color_override("font_color", SovietUI.BLOOD_LIT if warn else SovietUI.BONE_DIM)
	_btn_lang.text = "EN (L)" if sim.lang == "zh" else "中文 (L)"
	if _btn_log != null:
		_btn_log.text = _tr("日志 (Tab)", "Logbook (Tab)")
	if _btn_art != null:
		_btn_art.text = _tr("美术档案", "Art Archive")
	if _btn_help != null:
		_btn_help.text = _tr("帮助 (?)", "Help (?)")
	if _btn_save != null:
		_btn_save.text = _tr("存档 / 读档 (F9)", "Save / Load (F9)")
	_sync_sound_button()
	var sig := _make_sig()
	if force or sig != _sig:
		_sig = sig
		_rebuild_body()
		_build_modal()
		_unwrap_cramped(root)
	else:
		_update_live()
	_maybe_tutorial()

func _make_sig() -> String:
	if sim.phase == "raid":
		# 夜潜中每帧都在变的是生命体征，不参与重建签名（由 _update_live 就地更新）
		return "raid|%s|%s|%s|%s|%s" % [sim.lang, str(sim.story_open), str(sim.help_open),
			str(sim.logbook_open), str(sim.abort_confirm)]
	var s := "%s|%s|%d|%s|%s" % [str(sim.phase), sim.lang, sim.day, sim.mate, sim.selected_loc]
	s += "|" + str(sim.stash) + str(sim.load) + str(sim.flags)
	s += "|" + str(sim.base_display) + str(sim.dial_machine_bags) + str(sim.night_complete)
	s += "|room:" + _room_zone_view
	s += "|" + str(sim.names) + "|" + str(sim.log.size())
	s += "|" + str(sim.mother_alive) + str(sim.dial) + str(int(sim.conscience)) + str(sim.tally)
	s += "|" + str(sim.help_open) + str(sim.logbook_open) + str(sim.story_open) + sim.story_id
	s += "|" + str(sim.abort_confirm) + str(sim.finished_demo)
	s += "|" + str(sim.last_report.get("reason", "")) + str(sim.last_report.get("day", 0))
	if sim.phase == "raid" and sim.raid != null:
		s += "|" + str(sim.raid.over) + str(sim.raid.phase)
	return s

func _rebuild_body() -> void:
	_clear(body)
	_live.clear()
	match str(sim.phase):
		"title":
			_build_title()
		"base":
			_build_base()
		"map":
			_build_map()
		"raid":
			_build_raid_hud()
		"report":
			_build_report()
		"ending":
			_build_ending()
		_:
			_build_title()

## 节点化夜潜：出发剧情播放期间、切进夜潜场景之前的那几帧，显示一张出发简报（以前是空白 / 无用的灰盒地图）。
func _build_departure_card() -> void:
	if sim.raid == null:
		return
	var loc: Dictionary = sim.raid.loc
	# 可读性：不透明沥青黑底 + 氧化黄铜边，压在深色楼体前也有足够对比；宽 880，正文 ≥ 18 px 骨白
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", SovietUI.plate(SovietUI.INK, SovietUI.OCHRE_DIM, 2, 16))
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	card.offset_left = -440
	card.offset_right = 440
	card.offset_top = -40                     # 高度随内容：从底边往上长
	card.offset_bottom = -40
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var v := _vbox(10)
	v.add_theme_constant_override("separation", 10)
	var pad_top := Control.new()
	pad_top.custom_minimum_size = Vector2(0, 4)
	v.add_child(pad_top)
	v.add_child(_label(_tr("出发", "DEPARTING"), FONT_SIZES["h3"], SovietUI.OCHRE))
	v.add_child(_label(String(loc.get("zh" if sim.lang == "zh" else "en", loc.get("id", ""))), 28, SovietUI.BONE))
	var mate_txt := _tr("独自出发", "Alone")
	if String(sim.raid.mate_id) != "":
		var md: Dictionary = Data.mate(String(sim.raid.mate_id))
		mate_txt = String(md.get("zh" if sim.lang == "zh" else "en", sim.raid.mate_id))
	v.add_child(_label(_tr("同行：%s  ·  背包 %d 格", "With: %s  ·  Pack %d slots") % [mate_txt, int(sim.raid.pack_max)],
		18, SovietUI.BONE))
	var pad_bottom := Control.new()
	pad_bottom.custom_minimum_size = Vector2(0, 4)
	v.add_child(pad_bottom)
	card.add_child(v)
	body.add_child(card)

func _update_live() -> void:
	if sim.phase != "raid" or sim.greybox_raid() == null:
		return
	var R = sim.greybox_raid()
	var p = R.player
	if _live.has("clock"):
		(_live["clock"] as Label).text = R.clock_text()
	if _live.has("hp"):
		(_live["hp"] as Label).text = "HP %d" % int(round(p.hp))
	if _live.has("hp_bar"):
		_live["hp_bar"].set_value(clampf(p.hp / 100.0, 0.0, 1.0))
	if _live.has("warm"):
		(_live["warm"] as Label).text = ("体温 %d" if sim.lang == "zh" else "WARMTH %d") % int(round(p.warmth))
	if _live.has("warm_bar"):
		_live["warm_bar"].set_value(clampf(p.warmth / 100.0, 0.0, 1.0))
	if _live.has("stam_bar"):
		(_live["stam_bar"] as ProgressBar).value = clampf(p.stam, 0.0, 100.0)
	if _live.has("bpm"):
		(_live["bpm"] as Label).text = "%d BPM" % int(round(p.bpm))
	if _live.has("night"):
		(_live["night"] as ProgressBar).value = clampf(100.0 * R.night_left / maxf(1.0, R.night_max), 0.0, 100.0)
	if _live.has("night_txt"):
		(_live["night_txt"] as Label).text = ("夜剩余 %ds" if sim.lang == "zh" else "NIGHT %ds") % int(ceil(R.night_left))
	if _live.has("pack"):
		(_live["pack"] as Label).text = _pack_text()
	if _live.has("prompt"):
		var tgt: Dictionary = R.nearest_interact()
		var txt: String = R.objective_hint()
		if txt == "" and tgt.has("type"):
			txt = R.interact_label()
		(_live["prompt"] as Label).text = txt
		(_live["prompt"] as Label).visible = txt != ""
	var ev: Array = R.events
	var toast := ""
	if not ev.is_empty():
		var last: Dictionary = ev[ev.size() - 1]
		toast = String(last.get("zh" if sim.lang == "zh" else "en", ""))
	if _live.has("toast"):
		(_live["toast"] as Label).text = toast
		(_live["toast"] as Label).visible = toast != ""
	if _live.has("weapon"):
		var w: Dictionary = R.weapon
		var nm := String(w.get("zh" if sim.lang == "zh" else "en", ""))
		if w.has("ammo"):
			nm += "  %d / %d" % [R.ammo, int(w["ammo"])]
		(_live["weapon"] as Label).text = nm
	if _live.has("jam"):
		(_live["jam"] as PanelContainer).visible = R.jam_active
		if R.jam_active:
			(_live["jam_label"] as Label).text = \
				("锁骨卡刀！连按空格 %d / 6（%.1fs）" if sim.lang == "zh" else "BLADE JAM! SPACE %d / 6 (%.1fs)") % [R.jam_hits, maxf(0.0, R.jam_timer)]
	if _live.has("choice"):
		(_live["choice"] as PanelContainer).visible = R.choice_open

func _pack_text() -> String:
	if sim.greybox_raid() == null:
		return ""
	var R = sim.greybox_raid()
	var parts: Array[String] = []
	var counts: Dictionary = {}
	for id in R.pack:
		counts[id] = int(counts.get(String(id), 0)) + 1
	for k in counts.keys():
		parts.append("%s×%d" % [sim.item_name(String(k)), int(counts[k])])
	var head := "背包 %d/%d" if sim.lang == "zh" else "PACK %d/%d"
	return (head % [R.pack.size(), R.pack_max]) + ("  ·  " + "  ".join(parts) if not parts.is_empty() else "")

# ============================================================================
# 标题
# ============================================================================
func _build_title() -> void:
	var c := _vbox(18)
	c.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	c.custom_minimum_size = Vector2(760, 0)
	c.offset_left = -380
	c.offset_right = 380
	c.offset_top = -260
	c.offset_bottom = 260
	body.add_child(c)

	# 档案件头：苏联铁路人民委员部 · 案卷号
	var head := _label("СССР　·　НАРКОМАТ ПУТЕЙ СООБЩЕНИЯ　·　ДЕЛО № 0420", 12, SovietUI.BONE_DIM)
	head.add_theme_font_override("font", SovietUI.mono_font())
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.add_child(head)

	var t := _label("ЖЕЛЕЗНАЯ ЗИМА", 58, SovietUI.BONE)
	t.add_theme_font_override("font", SovietUI.display_font())
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	t.add_theme_constant_override("outline_size", 10)
	c.add_child(t)

	var t2 := _label(_tr("Z年纪事 · 凛冬铁轨", "YEAR OF Z: IRON WINTER"), 30, SovietUI.OCHRE)
	t2.add_theme_font_override("font", SovietUI.display_font())
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.add_child(t2)

	# 斜盖的「机密」章：整块界面唯一的红
	var stamp_wrap := CenterContainer.new()
	stamp_wrap.custom_minimum_size = Vector2(760, 54)
	c.add_child(stamp_wrap)
	var stamp_box := PanelContainer.new()
	stamp_box.add_theme_stylebox_override("panel", SovietUI.plate(Color(0, 0, 0, 0.0), SovietUI.BLOOD_LIT, 2, 10))
	stamp_box.rotation = 0.045
	stamp_box.pivot_offset = Vector2(90, 18)
	stamp_wrap.add_child(stamp_box)
	var stamp_lbl := _label(_tr("СЕКРЕТНО · 机密 · ДЛЯ СЛУЖЕБНОГО ПОЛЬЗОВАНИЯ",
		"СЕКРЕТНО · CLASSIFIED · OFFICIAL USE ONLY"), 12, SovietUI.BLOOD_LIT)
	stamp_lbl.add_theme_font_override("font", SovietUI.mono_font())
	stamp_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF    # CenterContainer 按最小宽度排：换行会把章竖成一列
	stamp_box.add_child(stamp_lbl)

	var sub := _label(_tr(
		"基地 602 室 → 地图选点 → 夜潜 → 撤离 → 结算",
		"ROOM 602 → CITY MAP → NIGHT RAID → EXTRACT → REPORT"),
		FONT_SIZES["h3"], SovietUI.BONE_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.add_child(sub)

	var p := _panel()
	var pv := _vbox(12)
	pv.add_child(_label(_tr(
		"为了母亲的 409 批腹透液，你曾在第 004 号车皮调拨单上签名；如今，筛查队带走了妹妹拉娜。回执上的档案号是 0420。\n" \
		+ "白天替台账搬运物资，黑夜在探照灯之间把失踪的人找回来。每夜只能去一个地方，天亮前必须回到撤离点。",
		"You signed Car 004's transfer order to buy Mother's Batch-409 dialysis fluid; now the screening patrol has taken your sister Lana. The receipt says File 0420.\n" \
		+ "By day you haul supplies for the ledger; by night you slip between the searchlights to bring the missing back. One location per night. Return before dawn."),
		FONT_SIZES["body"], Color("#b4ad9c")))
	pv.add_child(_sep())
	pv.add_child(_label(_tr(
		"WASD 移动 · Ctrl 潜行 · Shift 冲刺 · 鼠标瞄准 · 空格/左键 攻击 · 长按 E 交互\n" \
		+ "F 手电 · Q 背后处决 · Z 热水 · H 绷带 · G 扔空罐 · R 装弹 · 1–4 切武器 · T 改造 · Esc 暂停",
		"WASD move · Ctrl sneak · Shift sprint · mouse aim · Space/LMB attack · hold E interact\n" \
		+ "F flashlight · Q execute · Z water · H bandage · G throw tin · R reload · 1–4 weapons · T mod · Esc pause"),
		FONT_SIZES["small"], SovietUI.MUTED))
	p.add_child(pv)
	c.add_child(p)

	var row := _hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var save := SaveGame.summary()
	if not save.is_empty():
		var mom := _tr("母亲在等", "mother waiting") if bool(save["mother_alive"]) else _tr("失母", "motherless")
		# 主档坏了、读的是备份：照实告诉玩家（不悄悄回档）
		if String(save.get("source", "main")) in ["backup", "tmp"]:
			mom += _tr(" · 从备份恢复", " · from backup")
		var b_cont := _btn(_tr("继续 · 第 %d 天 · %s（Enter）", "Continue · Day %d · %s (Enter)")
			% [int(save["day"]), mom], continue_game, true)
		b_cont.custom_minimum_size = Vector2(340, 52)
		row.add_child(b_cont)
		var new_txt := _tr("确认：覆盖存档重开？", "Confirm: overwrite save?") if _new_confirm 			else _tr("新的一局", "New Game")
		var b_new := _btn(new_txt, _on_new_game_pressed)
		b_new.custom_minimum_size = Vector2(240, 52)
		if _new_confirm:
			b_new.add_theme_color_override("font_color", SovietUI.BLOOD_LIT)
		row.add_child(b_new)
	else:
		var b_start := _btn(_tr("开始新的故事（Enter）", "Begin the Story (Enter)"), start_new_game, true)
		b_start.custom_minimum_size = Vector2(340, 52)
		row.add_child(b_start)
	if SaveGame.has_any_save():
		var b_load := _btn(_tr("读取存档（F9）", "Load Game (F9)"), open_save_menu)
		b_load.custom_minimum_size = Vector2(200, 52)
		row.add_child(b_load)
	c.add_child(row)
	var row2 := _hbox(12)
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	var b_lang := _btn(_tr("English", "中文"), func(): sim.toggle_lang())
	b_lang.custom_minimum_size = Vector2(160, 40)
	row2.add_child(b_lang)
	var b_opening := _btn(_tr("回看序章", "Replay Prologue"), show_opening)
	b_opening.custom_minimum_size = Vector2(160, 40)
	row2.add_child(b_opening)
	c.add_child(row2)

## 自动存档失败：顶栏副标题变红显示原因 8 秒（Campaign._autosave 调用）。
func warn_save(msg: String) -> void:
	_save_warn = msg
	_save_warn_until = Time.get_ticks_msec() + 8000


func start_new_game() -> void:
	_new_confirm = false
	_departure_error = false
	_close_tutorial()
	sim.new_game()
	_room_zone_view = "mother"
	sim.phase = "base"
	show_opening()
	_sig = ""


## 故事开场（新开局自动播；标题页「回看序章」也走这里，不改战役状态）。
func show_opening() -> void:
	var opening = Opening.new()
	opening.lang = sim.lang
	_play(opening)


## 播一段图片幻灯。pages 的格式见 scripts/ui/StorySlides.gd 文件头。
func play_slides(pages: Array, heading_zh: String, heading_en: String) -> void:
	if pages.is_empty():
		return
	var deck = StorySlides.new()
	deck.slides = pages
	deck.lang = sim.lang
	deck.heading_zh = heading_zh
	deck.heading_en = heading_en
	_play(deck)


func _play(deck: Node) -> void:
	if cutscene_active():
		cutscene.queue_free()
	cutscene = deck
	deck.connect("finished", Callable(self, "_on_cutscene_finished").bind(deck))
	if deck.has_signal("choice_selected"):
		deck.connect("choice_selected", Callable(self, "_on_dialogue_choice_selected"))
	add_child(deck)


func _on_cutscene_finished(deck: Node) -> void:
	if cutscene == deck:
		cutscene = null
	_sig = ""


func _on_dialogue_choice_selected(choice_id: String) -> void:
	sim.resolve_vikina_dialogue(choice_id)
	_sig = ""


## 有图片幻灯正在播：Campaign 用它推迟切场景、暂停灰盒夜潜；引导也等它播完再出现。
func cutscene_active() -> bool:
	return cutscene != null and is_instance_valid(cutscene) and not cutscene.is_queued_for_deletion()


func tutorial_active() -> bool:
	return tutorial != null and is_instance_valid(tutorial) and not tutorial.is_queued_for_deletion()


func save_menu_open() -> bool:
	return save_menu != null and is_instance_valid(save_menu) and not save_menu.is_queued_for_deletion()


func art_archive_open() -> bool:
	return art_archive != null and is_instance_valid(art_archive) and not art_archive.is_queued_for_deletion()


## 任何一层全屏覆盖物开着（幻灯 / 引导 / 存读档面板）。
func overlay_active() -> bool:
	return cutscene_active() or tutorial_active() or save_menu_open() or art_archive_open()



# ---------------------------------------------------------------------------
# 新手引导：第一次进 602 室 / 第一次打开城市地图各讲一段，看过的记在 sim.seen 里（随存档走）
# ---------------------------------------------------------------------------
func _maybe_tutorial() -> void:
	if sim == null or overlay_active():
		return
	if sim.story_open or sim.logbook_open or sim.help_open or sim.abort_confirm:
		return
	var section := String(sim.phase)
	if not Tutorial.has_section(section) or bool(sim.seen.get(section, false)):
		return
	start_tutorial(section)


func start_tutorial(section: String) -> void:
	if not Tutorial.has_section(section):
		return
	_close_tutorial()
	var tut = Tutorial.new()
	tut.section = section
	tut.lang = sim.lang
	tut.connect("finished", Callable(self, "_on_tutorial_finished"))
	tutorial = tut
	add_child(tut)


func _on_tutorial_finished(section: String, skip_all: bool) -> void:
	tutorial = null
	sim.seen[section] = true
	if skip_all:
		for k in ["base", "map", "night"]:
			sim.seen[k] = true
	# seen 也是存档的一部分：在安全点就顺手存一下，免得读档后又教一遍
	if SaveGame.can_save(sim):
		SaveGame.save(sim)


func _close_tutorial() -> void:
	if tutorial_active():
		tutorial.queue_free()
	tutorial = null


## 帮助面板里的「重看新手引导」：把三段都标成没看过，当前界面那段马上重播。
func replay_tutorial() -> void:
	sim.help_open = false
	sim.seen = {}
	_sig = ""


# ---------------------------------------------------------------------------
# 存档 / 读档面板
# ---------------------------------------------------------------------------
func open_save_menu() -> void:
	if sim == null or save_menu_open() or cutscene_active():
		return
	if String(sim.phase) == "raid":
		return                                  # 夜潜途中不存不读
	_close_tutorial()
	var menu = SaveLoadMenu.new()
	menu.sim = sim
	menu.lang = sim.lang
	menu.connect("loaded", Callable(self, "_on_save_loaded"))
	menu.connect("closed", Callable(self, "_on_save_menu_closed"))
	save_menu = menu
	add_child(menu)
	# 引导被面板顶掉了：没看完的那段关掉面板后会重新出现（seen 没记）


func _on_save_menu_closed() -> void:
	save_menu = null
	_sig = ""                                   # 标题页的「继续 / 读取存档」按钮要跟着存档位变化


func _on_save_loaded(_slot: int) -> void:
	_new_confirm = false
	set_sound_on(bool(sim.sound_on))
	if game != null and game.get("_save_key") != null:
		game.set("_save_key", "")               # 让自动存档位跟上刚读出来的进度
	_sig = ""


## 自动存档成功：顶栏副标题显示 3 秒「已自动存档」（Campaign._autosave 调用）。
func note_saved() -> void:
	_save_warn = ""
	_save_note_until = Time.get_ticks_msec() + 3000


## 标题页「继续」：读档成功 → 直接回 602 室；存档坏了 → 退回新开局按钮。
func continue_game() -> void:
	_new_confirm = false
	if not SaveGame.load_into(sim):
		_sig = ""
		return
	set_sound_on(bool(sim.sound_on))
	_sig = ""


func _on_new_game_pressed() -> void:
	if not _new_confirm:
		_new_confirm = true
		_sig = ""
		return
	start_new_game()

# ============================================================================
# 基地
# ============================================================================
func _build_base() -> void:
	var page := _vbox(12)
	page.name = "Room602"
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.offset_left = 24
	page.offset_right = -24
	page.offset_top = 12
	page.offset_bottom = -18
	body.add_child(page)

	if _room_zone_view == "refuge" and not bool(sim.flags.get("market_refuge_found", false)):
		_room_zone_view = "mother"
	var header := _hbox(14)
	header.add_child(_label(_tr("602 室", "Room 602"), FONT_SIZES["h2"], SovietUI.BONE))
	var tabs := _hbox(8)
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var zones := ["mother", "storage", "weapons"]
	if bool(sim.flags.get("market_refuge_found", false)):
		zones.append("refuge")
	for zone in zones:
		var tab := _btn(_room_zone_title(zone), func(): _select_room_zone(zone), zone == _room_zone_view)
		tab.toggle_mode = true
		tab.set_pressed_no_signal(zone == _room_zone_view)
		tabs.add_child(tab)
	header.add_child(tabs)
	header.add_child(_chip(_tr("良知 %d", "Conscience %d") % int(sim.conscience)))
	if bool(sim.flags.get("truth", false)):
		header.add_child(_chip(_tr("罪证在手", "Evidence secured"), SovietUI.STEEL_LIT))
	page.add_child(header)

	var content := _hbox(16)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)
	_add_room_art(content)

	var panel := _panel(462)
	content.add_child(panel)
	var right := _vbox(12)
	panel.add_child(right)
	right.add_child(_label(_room_zone_title(_room_zone_view), FONT_SIZES["h2"], SovietUI.BONE))
	var scroll := ScrollContainer.new()
	scroll.name = "RoomZoneActions"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	var actions := _vbox(10)
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(actions)
	match _room_zone_view:
		"mother": _build_mother_zone(actions)
		"storage": _build_storage_zone(actions)
		"weapons": _build_weapon_zone(actions)
		"refuge": _build_refuge_zone(actions)

	var objective := _panel()
	var objective_copy := _vbox(4)
	objective.add_child(objective_copy)
	objective_copy.add_child(_label(_tr("当前目标", "Current objective"), FONT_SIZES["small"], SovietUI.OCHRE))
	objective_copy.add_child(_label(sim.objective_text(), FONT_SIZES["body"], SovietUI.BONE))
	if sim.last_report.has("checked_north_awning"):
		var fluid := int(sim.last_report.get("gained", {}).get("dial", 0))
		var note := _tr("这趟带回腹透液 ×%d。", "Dialysis fluid brought home: %d.") % fluid if fluid > 0 else _tr("这趟没带回腹透液。", "No dialysis fluid came home this trip.")
		if bool(sim.last_report["checked_north_awning"]):
			note += _tr(" 日志里记下了残号 04，票上看不出是谁。", " Your notes say 04. The name was torn off.")
		else:
			note += _tr(" 日志上，北雨棚那一栏还是空的。", " The north awning entry in your notebook is blank.")
		objective_copy.add_child(_label(note, FONT_SIZES["small"], SovietUI.BONE_DIM))
	page.add_child(objective)

	var footer := _hbox(8)
	var city := _btn(_tr("去城市地图", "City map"), open_map, true)
	city.custom_minimum_size.x = 264.0
	city.disabled = sim.night_complete
	if city.disabled:
		city.tooltip_text = _tr("今晚已结算；睡到明天后才能再次出发。", "Tonight is settled. Sleep before departing again.")
	footer.add_child(city)
	if bool(sim.flags.get("vikina_clue_pending", false)):
		footer.add_child(_btn(_tr("听维京娜说话", "Talk to Vikina"), _hear_vikina, true))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	footer.add_child(_btn(_tr("睡到明天（Enter）", "Sleep (Enter)"), _sleep))
	footer.add_child(_btn(_tr("结局预览", "Ending preview"), func(): sim.phase = "ending"))
	if not bool(sim.flags.get("truth", false)) and (sim.flags.get("eagle_escape", false) or sim.flags.get("market_refuge_found", false)):
		footer.add_child(_btn(_tr("结束追查", "End the search"), _confirm_end_search))
	page.add_child(footer)


func _confirm_end_search() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = _tr("结束追查", "End the search")
	dialog.dialog_text = _tr("停止追查，进入正式结局？此档将停在结局页。", "End the search and enter the final ending? This save will resume at the ending.")
	dialog.confirmed.connect(func():
		sim.finish_campaign()
		SaveGame.save(sim)
	)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()


func _mate_row(id: String, ic: String, name: String, desc: String, unlocked: bool) -> Control:
	var sel: bool = sim.mate == id
	var p := PanelContainer.new()
	var border := SovietUI.CRT if sel else SovietUI.STEEL
	p.add_theme_stylebox_override("panel", _sb(Color("#0b0d0e"), border, 8))
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	var h := _hbox(10)
	if unlocked and MATE_ART.has(id):
		var tr := TextureRect.new()
		tr.texture = load(MATE_ART[id])
		tr.custom_minimum_size = Vector2(40, 54)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		h.add_child(tr)
	else:
		h.add_child(_label(_tr("锁定", "LOCKED") if not unlocked else ic, 22, SovietUI.BONE_DIM))
	var v := _vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_label(name, FONT_SIZES["body"], SovietUI.TITLE if unlocked else SovietUI.MUTED))
	v.add_child(_label(desc, FONT_SIZES["small"], SovietUI.MUTED))
	h.add_child(v)
	p.add_child(h)
	if unlocked:
		p.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed \
					and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				sim.select_mate(id)
				_sig = "")
	return p

func _weapon_row(w: Dictionary) -> Control:
	var own: bool = sim.weapon_owned(w)
	var got: int = sim.weapon_parts(w)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(Color("#0b0d0e"), Color("#2a3a2a") if own else SovietUI.PLATE, 7))
	var h := _hbox(10)
	h.add_child(_label(String(w["ic"]), 22, SovietUI.TITLE if own else Color("#4b4843")))
	var v := _vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := _hbox(8)
	var nm := _label(String(w["zh"] if sim.lang == "zh" else w["en"]), FONT_SIZES["body"],
		SovietUI.TITLE if own else SovietUI.MUTED)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(nm)
	if own and sim.weapon_displayable(w):
		var ref := "weapon:" + String(w.get("id", ""))
		var displayed: bool = sim.base_display.has(ref)
		var display := _btn(_tr("收起", "Put away") if displayed else _tr("陈列", "Display"), func(): _toggle_base_display(ref))
		display.disabled = not displayed and sim.base_display.size() >= 4
		top.add_child(display)
	elif own:
		top.add_child(_label(_tr("非实物", "NOT PHYSICAL"), FONT_SIZES["small"], SovietUI.MUTED))
	var pips := ""
	for part in w.get("parts", []):
		pips += "●" if int(sim.stash.get(String(part), 0)) > 0 else "○"
	if pips != "":
		top.add_child(_label(pips, FONT_SIZES["body"], SovietUI.OCHRE))
	v.add_child(top)
	v.add_child(_label(String(w["note_zh"] if sim.lang == "zh" else w["note_en"]), FONT_SIZES["small"], SovietUI.MUTED))
	if not own:
		var need := []
		for part in w.get("parts", []):
			need.append("%s %d" % [sim.item_name(String(part)), int(sim.stash.get(String(part), 0))])
		v.add_child(_label(_tr("收集度 %d/%d · ", "Collected %d/%d · ") % [got, int(w["need"])] + " · ".join(need),
			FONT_SIZES["small"], Color("#8b6914")))
	h.add_child(v)
	p.add_child(h)
	return p

func _sleep() -> void:
	sim.advance_day()
	_sig = ""


func _talk_to_mother() -> void:
	var id := "mother"
	if not sim.mother_alive:
		id = "mother_memory"
	elif sim.dial <= 1.0 and sim.dial_machine_bags == 0:
		id = "mother_waiting"
	play_slides(CutsceneData.room_dialogue(id), "602 室 · 母亲", "ROOM 602 · MOTHER")


func _hand_dial_to_mother() -> void:
	if sim.hand_dial_to_mother():
		play_slides(CutsceneData.room_dialogue("fluid_given"), "602 室 · 透析机旁", "ROOM 602 · BY THE DIALYSIS MACHINE")
		_sig = ""


func _toggle_base_display(ref: String) -> void:
	if not sim.toggle_base_display(ref) and not sim.base_display.has(ref):
		if sim.base_display.size() >= 4:
			sim.add_log("陈列架最多放四件物品或武器。", "The display rack holds up to four items or weapons.")
			_sig = ""
		return
	_sig = ""


func _hear_vikina() -> void:
	if sim.receive_vikina_lead():
		play_slides(CutsceneData.room_dialogue("vikina_lead"), "602 室 · 一句闲话", "ROOM 602 · AN OFFHAND REMARK")
		_sig = ""


func _report_to_base() -> void:
	sim.to_base()
	_sig = ""

# ============================================================================
# 地图
# ============================================================================
func _build_map() -> void:
	var h := _hbox(14)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 22
	h.offset_right = -22
	h.offset_top = 8
	h.offset_bottom = -18
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(h)

	# 左侧上段留白给 Campaign.gd 画的城市地图（不拦鼠标）；下段放置当前指令与图例档案卡，填补空区。
	var left_col := _vbox(12)
	left_col.custom_minimum_size = Vector2(920, 0)
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(left_col)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(920, 584)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_child(spacer)

	var map_dossier := _panel()
	map_dossier.add_theme_stylebox_override("panel", SovietUI.archive_panel())
	var mdv := _vbox(10)
	map_dossier.add_child(mdv)
	var md_head := _hbox(10)
	md_head.add_child(_chip(_tr("当前指令", "ACTIVE DIRECTIVE"), SovietUI.BLOOD, SovietUI.TITLE))
	md_head.add_child(_label(_tr("诺沃斯克-17 · 第 %d 夜 · 已开放 %d/%d 处地点", "Novorsk-17 · Night %d · %d/%d sites open")
		% [sim.day, sim.unlocked_count(), Data.LOCS.size()], FONT_SIZES["small"], SovietUI.OCHRE))
	mdv.add_child(md_head)
	mdv.add_child(_label(sim.objective_text(), FONT_SIZES["body"], SovietUI.BONE))
	mdv.add_child(_sep())
	var leg := _hbox(16)
	leg.add_child(_label(_tr("● 琥珀：主线节点", "● Amber: Story site"), FONT_SIZES["small"], Color("#f5b038")))
	leg.add_child(_label(_tr("● 霜蓝：可潜入点", "● Frost: Open site"), FONT_SIZES["small"], Color("#8fb4c4")))
	leg.add_child(_label(_tr("● 暗灰：未解锁", "● Slate: Locked"), FONT_SIZES["small"], SovietUI.BONE_DIM))
	leg.add_child(_label(_tr("◎ 中心空洞：物资见底", "◎ Hollow: Depleted"), FONT_SIZES["small"], SovietUI.BONE_DIM))
	mdv.add_child(leg)
	var status_row := _hbox(16)
	var mom_txt := _tr("母亲余量 %.1f 天（机器旁 %d 袋）", "Mother reserve %.1f d (%d beside machine)") % [sim.dial, sim.dial_machine_bags] \
		if sim.mother_alive else _tr("602 室已空 · 母亲已离世", "Room 602 empty · Mother lost")
	status_row.add_child(_label(mom_txt, FONT_SIZES["small"], SovietUI.TITLE if sim.mother_alive else Color("#e0897e")))
	status_row.add_child(_label(_tr("良知 %d · 卌 %d · 情报 ×%d", "Conscience %d · Marks %d · Intel ×%d")
		% [int(sim.conscience), sim.tally, sim.intel_count()], FONT_SIZES["small"], SovietUI.OCHRE))
	mdv.add_child(status_row)
	left_col.add_child(map_dossier)

	var right := _panel()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rv := _vbox(8)
	var L: Dictionary = sim.location(sim.selected_loc)
	if L.is_empty():
		rv.add_child(_label(_tr("在地图上点选一个目标。", "Select a target on the map."),
			FONT_SIZES["h3"], SovietUI.BONE_DIM))
		# 没有选中地点时面板几乎是空的：把返回按钮压到底边，别留一整块空黑。
		var empty_filler := Control.new()
		empty_filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
		empty_filler.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rv.add_child(empty_filler)
		var back := _btn(_tr("返回基地（Esc 取消）", "Back to base"), func(): sim.phase = "base")
		rv.add_child(back)
		right.add_child(rv)
		h.add_child(right)
		return

	var ok: bool = sim.loc_unlocked(L)
	var st: Dictionary = sim.node_state(String(L["id"]))
	var title := _hbox(10)
	title.add_child(_label(sim.node_title(L), 26, SovietUI.TITLE))
	if String(L.get("story", "")) != "":
		title.add_child(_chip(_tr("▲ 主线", "▲ STORY"), SovietUI.OCHRE, Color("#e0bf7e")))
	rv.add_child(title)

	# 俯视成图用于出发前辨认地点；正式潜行场景仍使用各自的碰撞与巡逻布局。
	var reveal_crag := String(L["id"]) != "eagle_beak_cliff" or bool(sim.flags.get("station_route", false))
	var map_art_path := _map_art_path(String(L["id"]))
	var has_overview := reveal_crag and map_art_path != ""
	if has_overview:
		var overview := TextureRect.new()
		overview.name = "SelectedLocationArtPreview"
		overview.texture = load(map_art_path) as Texture2D
		overview.custom_minimum_size = Vector2(0, 145)
		overview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# 面板下半截原本是一片空黑：让俯视图吃掉剩余高度（内容不够长时它就是最该变大的那块）。
		overview.size_flags_vertical = Control.SIZE_EXPAND_FILL
		overview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		overview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		overview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		overview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rv.add_child(overview)


	var chips := _hbox(8)
	chips.add_child(_label(_tr("危险", "DANGER"), FONT_SIZES["small"], SovietUI.MUTED))
	var dots := ""
	for k in 5:
		dots += "●" if k < int(L["dg"]) else "○"
	chips.add_child(_label(dots, 16, SovietUI.BLOOD_LIT))
	chips.add_child(_label(_tr("路程 ", "TIME ") + "%d %s" % [sim.travel_minutes(L), _tr("分", "m")],
		FONT_SIZES["body"], SovietUI.BONE_DIM))
	var cold_level := int(round(float(L["cold"]) * 3.0))
	chips.add_child(_label(_tr("寒冷 ×%d", "COLD ×%d") % cold_level,
		FONT_SIZES["body"], Color("#b2ab9f")))
	rv.add_child(chips)

	# 节点化地图的「环境档案」：出发前先说清这地方会怎么弄死你
	var sc := String(L.get("scene", ""))
	var lid := LevelBeats.id_for_scene(sc)
	if reveal_crag and lid != "":
		var beats: Dictionary = LevelBeats.for_level(lid)
		var env_box := PanelContainer.new()
		env_box.add_theme_stylebox_override("panel", SovietUI.plate(Color("1a1510"), SovietUI.OCHRE_DIM, 1, 10))
		var env_v := _vbox(3)
		var env_head := _hbox(8)
		env_head.add_child(_chip(_tr("环境档案", "SITE DOSSIER"), SovietUI.OCHRE_DIM, SovietUI.OCHRE))
		env_head.add_child(_label(String(beats.get("zone", "")), FONT_SIZES["small"], SovietUI.BONE_DIM))
		env_v.add_child(env_head)
		env_v.add_child(_label(LevelBeats.environment_zh(beats), FONT_SIZES["small"], SovietUI.SIGNAL))
		var mech_txt := LevelBeats.mechanisms_zh(beats)
		if mech_txt != "":
			env_v.add_child(_label(mech_txt, FONT_SIZES["small"], SovietUI.OCHRE))
		env_v.add_child(_label(_tr("地标勘踏 %d 处（走近自动记录）", "%d landmarks to log by proximity")
			% (beats.get("landmarks", []) as Array).size(), FONT_SIZES["small"], SovietUI.BONE_DIM))
		env_box.add_child(env_v)
		rv.add_child(env_box)

	var loot_row := _hbox(6)
	var goods := {"food": _tr("食物", "Food"), "med": _tr("医疗", "Medical"), "scrap": _tr("废料", "Scrap"),
		"intel": _tr("情报", "Intel"), "warm": _tr("取暖", "Warmth"), "part": _tr("枪械零件", "Gun parts"),
		"weapon": _tr("武器", "Weapons"), "val": _tr("值钱物", "Valuables")}
	for c in L.get("loot", []):
		loot_row.add_child(_chip(String(goods.get(String(c), String(c))), Color("#2b3235")))
	loot_row.add_child(_chip(_tr("容器余量 %d%%", "Containers %d%%") % int(round(float(st["left"]) * 100.0)),
		Color("#2b3235")))
	rv.add_child(loot_row)
	rv.add_child(_sep())

	var hint := String(L["hint2_zh"] if int(st.get("visits", 0)) > 0 else L["hint_zh"])
	if sim.lang != "zh":
		hint = String(L["hint2_en"] if int(st.get("visits", 0)) > 0 else L["hint_en"])
	rv.add_child(_label(hint, FONT_SIZES["body"], Color("#b4ad9c")))
	if int(st.get("visits", 0)) == 0:
		rv.add_child(_label(_tr("（未踏足：只听人说，没亲眼见过。）", "(Unvisited: rumour only, nothing verified.)"),
			FONT_SIZES["small"], SovietUI.MUTED))
	if not ok:
		var why: String = sim.lock_reason(L)
		if why != "":
			var lp := PanelContainer.new()
			lp.add_theme_stylebox_override("panel", _sb(Color("#1a1510"), SovietUI.OCHRE_DIM, 6))
			lp.add_child(_label(_tr("未解锁 · ", "LOCKED · ") + why, FONT_SIZES["small"], Color("#e0bf7e")))
			rv.add_child(lp)

	rv.add_child(_sep())
	rv.add_child(_label(_tr("同行（每夜只能带 1 名）", "COMPANION (one per night)"),
		FONT_SIZES["small"], SovietUI.MUTED))
	var mrow := _hbox(6)
	mrow.add_child(_mate_chip("none", _tr("独自", "SOLO"), true))
	for m in Data.MATES:
		if bool(sim.mates.get(String(m["id"]), false)):
			mrow.add_child(_mate_chip(String(m["id"]),
				String(m["zh"] if sim.lang == "zh" else m["en"]), false))
	rv.add_child(mrow)

	rv.add_child(_sep())
	rv.add_child(_label(_tr("携带物（从库存扣除）", "SORTIE LOADOUT (taken from stash)"),
		FONT_SIZES["small"], SovietUI.MUTED))
	var lrow := _hbox(8)
	for k in ["can", "water", "asp", "band"]:
		lrow.add_child(_load_slot(String(k)))
	rv.add_child(lrow)

	var depart := _btn(_tr("出发（Enter）", "DEPART (Enter)"), func(): depart_to(L), true)
	depart.custom_minimum_size = Vector2(0, 54)
	if float(st["left"]) <= 0.06 and sim.story_retry_pending(String(L["id"])):
		depart.text = _tr("重试剧情 · 箱子不补货（Enter）", "RETRY STORY · NO RESTOCK (Enter)")
	depart.disabled = not sim.can_depart(L)
	# 没有俯视图的地点（鹰嘴崖等）没有可撑高的内容：垫一块弹性留白，把出发 / 返回按钮压到面板底边，
	# 面板下半截至少读得出「这里是操作区」，而不是一片空黑。
	if not has_overview:
		var filler := Control.new()
		filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
		filler.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rv.add_child(filler)
	rv.add_child(depart)
	if _departure_error:
		rv.add_child(_label(_tr("场景加载失败。携带物已退回，可以重新出发。", "The scene failed to load. Your supplies were returned. Try departing again."),
			FONT_SIZES["small"], Color("#e0897e")))
	if not sim.can_depart(L):
		rv.add_child(_label(_tr("这个地点今晚去不了。", "This place is out of reach tonight."),
			FONT_SIZES["small"], Color("#e0897e")))
	var brow := _hbox(8)
	brow.add_child(_btn(_tr("返回基地", "Back to base"), func(): sim.phase = "base"))
	brow.add_child(_btn(_tr("帮助", "Help"), func(): sim.help_open = true))
	rv.add_child(brow)
	right.add_child(rv)
	h.add_child(right)


func _map_art_path(location_id: String) -> String:
	if not MAP_ART_FOLDERS.has(location_id):
		return ""
	var base := "res://art/80_maps/%s/" % String(MAP_ART_FOLDERS[location_id])
	for filename in ["map_night.png", "map.png"]:
		var candidate: String = base + String(filename)
		if ResourceLoader.exists(candidate):
			return candidate
	return ""

func _mate_chip(id: String, txt: String, is_none: bool) -> Control:
	var sel: bool = sim.mate == id
	var b := _btn(txt, func(): sim.select_mate(id))
	b.custom_minimum_size = Vector2(0, 34)
	if MATE_ART.has(id):
		b.icon = load(MATE_ART[id])
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 20)
	if sel:
		b.add_theme_stylebox_override("normal", _sb(Color("#193024"), SovietUI.CRT, 7))
	return b

func _load_slot(id: String) -> Control:
	var p := _panel()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := _vbox(4)
	v.add_child(_label("%s %s" % [sim.item_icon(id), sim.item_name(id)], FONT_SIZES["small"], SovietUI.BONE))
	v.add_child(_label(_tr("库存 %d", "stock %d") % int(sim.stash.get(id, 0)),
		FONT_SIZES["small"], SovietUI.MUTED))
	var row := _hbox(4)
	row.add_child(_btn("−", func(): _adjust_load(id, -1)))
	var mid := _label(str(int(sim.load.get(id, 0))), FONT_SIZES["body"], SovietUI.TITLE)
	mid.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(mid)
	row.add_child(_btn("+", func(): _adjust_load(id, 1)))
	v.add_child(row)
	p.add_child(v)
	return p

func _adjust_load(id: String, d: int) -> void:
	sim.adjust_load(id, d)
	_sig = ""

func open_map() -> void:
	if sim.night_complete:
		return
	if sim.first_act_pending():
		sim.selected_loc = sim.FIRST_ACT_LOC
	elif sim.selected_loc == "":
		for L in Data.LOCS:
			if sim.can_depart(L):
				sim.selected_loc = String(L["id"])
				break
	sim.phase = "map"


func depart_to(L: Dictionary) -> void:
	if sim.depart(L):
		_departure_error = false
		_sig = ""


func show_departure_error() -> void:
	_departure_error = true
	_sig = ""

# ============================================================================
# 夜潜 HUD
# ============================================================================
func _build_raid_hud() -> void:
	if sim.greybox_raid() == null:
		_build_departure_card()
		return
	_live.clear()
	# ---- 左上：时钟 / 生命体征 ----
	var tl := _panel()
	tl.custom_minimum_size = Vector2(380, 0)
	var tv := _vbox(6)
	var hrow := _hbox(10)
	hrow.add_child(_label(_tr("夜", "TIME"), FONT_SIZES["small"], SovietUI.OCHRE))
	var clock := _label(sim.greybox_raid().clock_text(), 24, SovietUI.TITLE)
	_live["clock"] = clock
	hrow.add_child(clock)
	var loc_now: Dictionary = sim.greybox_raid().loc
	hrow.add_child(_chip(String(loc_now["zh"] if sim.lang == "zh" else loc_now["en"]), SovietUI.STEEL))
	tv.add_child(hrow)
	var nrow := _hbox(8)
	var night := _bar(100.0 * sim.greybox_raid().night_left / maxf(1.0, sim.greybox_raid().night_max), Color("#b2ab9f"), 8)
	night.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	night.custom_minimum_size = Vector2(180, 8)
	_live["night"] = night
	nrow.add_child(night)
	var night_txt := _label("", FONT_SIZES["small"], Color("#b2ab9f"))
	_live["night_txt"] = night_txt
	nrow.add_child(night_txt)
	tv.add_child(nrow)

	var vitals := _hbox(18)
	vitals.name = "StarVitals"
	for spec in [
		{"key": "hp", "title": "HP 100", "color": SovietUI.BLOOD_LIT},
		{"key": "warm", "title": "体温 100", "color": SovietUI.SIGNAL},
	]:
		var key := String(spec["key"])
		var cell := _vbox(2)
		cell.custom_minimum_size = Vector2(112, 0)
		var caption := _label(String(spec["title"]), FONT_SIZES["small"], spec["color"])
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_live[key] = caption
		cell.add_child(caption)
		var star := SovietStarMeter.new()
		star.name = "StarMeter_" + key
		star.fill = spec["color"]
		star.fill_low = SovietUI.FROST if key == "warm" else Color("e04432")
		star.custom_minimum_size = Vector2(96, 88)
		star.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_live[key + "_bar"] = star
		cell.add_child(star)
		vitals.add_child(cell)
	var stam_note := _vbox(5)
	stam_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stam_note.add_child(_label(_tr("生命 / 体温", "HP / Warmth"), FONT_SIZES["small"], SovietUI.BONE_DIM))
	stam_note.add_child(_label(_tr("每半角 = 10%", "Half-point = 10%"), 11, SovietUI.ASH))
	vitals.add_child(stam_note)
	tv.add_child(vitals)

	var stam_row := _hbox(8)
	stam_row.add_child(_label("STA", FONT_SIZES["small"], SovietUI.MUTED))
	var stam := _bar(sim.greybox_raid().player.stam, Color("#8fd9a8"), 6)
	stam.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_live["stam_bar"] = stam
	stam_row.add_child(stam)
	var bpm := _label("", FONT_SIZES["body"], Color("#e0897e"))
	bpm.custom_minimum_size = Vector2(90, 0)
	bpm.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_live["bpm"] = bpm
	stam_row.add_child(bpm)
	tv.add_child(stam_row)

	var wrow := _hbox(8)
	var wpn := _label("", FONT_SIZES["body"], SovietUI.OCHRE)
	_live["weapon"] = wpn
	wrow.add_child(wpn)
	wrow.add_child(_label(_tr("  F 手电 · Q 处决 · Z 热水 · H 绷带 · G 罐 · R 装弹",
		"  F light · Q exec · Z water · H band · G tin · R reload"), FONT_SIZES["small"], SovietUI.MUTED))
	tv.add_child(wrow)
	tl.add_child(tv)
	body.add_child(tl)
	var tl_ms: Vector2 = tl.get_combined_minimum_size()
	tl.offset_left = 18.0
	tl.offset_top = 12.0
	tl.offset_right = 18.0 + maxf(380.0, tl_ms.x)
	tl.offset_bottom = 12.0 + tl_ms.y

	# ---- 左下：背包 / 事件 ----
	var bl := _panel()
	bl.custom_minimum_size = Vector2(560, 0)
	var bv := _vbox(6)
	var pack := _label("", FONT_SIZES["small"], SovietUI.BONE_DIM)
	pack.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_live["pack"] = pack
	bv.add_child(pack)
	var toast := _label("", FONT_SIZES["body"], Color("#e0bf7e"))
	_live["toast"] = toast
	bv.add_child(toast)
	var erow := _hbox(8)
	erow.add_child(_btn(_tr("日志 (Tab)", "Log (Tab)"), func(): sim.logbook_open = true))
	erow.add_child(_btn(_tr("帮助 (?)", "Help (?)"), func(): sim.help_open = true))
	erow.add_child(_btn(_tr("放弃夜潜 (Esc)", "Abort (Esc)"), func(): sim.abort_confirm = true))
	bv.add_child(erow)
	bl.add_child(bv)
	body.add_child(bl)
	var bl_ms: Vector2 = bl.get_combined_minimum_size()
	var body_h: float = SCREEN.y - (TOP_H + 8.0)
	bl.offset_left = 18.0
	bl.offset_top = body_h - 18.0 - bl_ms.y
	bl.offset_right = 18.0 + maxf(560.0, bl_ms.x)
	bl.offset_bottom = body_h - 18.0

	# ---- 底部中：交互提示 ----
	var prompt := _label("", 20, Color("#e0bf7e"))
	_live["prompt"] = prompt
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.offset_left = -420
	prompt.offset_right = 420
	prompt.offset_bottom = -40
	prompt.offset_top = -96
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	body.add_child(prompt)

	# ---- 卡刀 QTE ----
	var jam := _panel(0, 0)
	jam.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	jam.offset_left = -330
	jam.offset_right = 330
	jam.offset_top = -60
	jam.offset_bottom = 60
	jam.add_theme_stylebox_override("panel", _sb(Color("#2a0d12"), SovietUI.BLOOD_LIT, 10, 2))
	var jl := _label("", 22, Color("#fecdd3"))
	jl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	jl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_live["jam_label"] = jl
	jam.add_child(jl)
	jam.visible = sim.greybox_raid().jam_active
	_live["jam"] = jam
	body.add_child(jam)

	# ---- 抉择 A 提示 ----
	var ch := _panel(0, 0)
	ch.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	ch.offset_left = -300
	ch.offset_right = 300
	ch.offset_top = 130
	ch.offset_bottom = 190
	ch.add_theme_stylebox_override("panel", _sb(Color("#1a1408"), SovietUI.OCHRE, 10))
	var cl := _label(_tr("按住 E 靠近他 —— 抉择 A", "Hold E to approach — Choice A"),
		FONT_SIZES["h3"], Color("#e0bf7e"))
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ch.add_child(cl)
	ch.visible = sim.greybox_raid().choice_open
	_live["choice"] = ch
	body.add_child(ch)

# ============================================================================
# 结算
# ============================================================================
func _build_report() -> void:
	var R: Dictionary = sim.last_report
	if R.is_empty():
		_build_base()
		return
	var meta := {"extracted": ["#63d18a", _tr("撤离成功", "EXTRACTED")],
		"dawn": ["#b2ab9f", _tr("天亮了 · 强行撤回", "DAWN · FORCED RETREAT")],
		"downed": ["#b8281c", _tr("重伤倒地 · 被拖回 602 室", "DOWNED · DRAGGED HOME")],
		"abort": ["#c8a257", _tr("放弃夜潜", "RAID ABORTED")]}
	var reason := String(R["reason"])
	var m: Array = meta.get(reason, meta["abort"])
	var loc: Dictionary = R["loc"]

	var wrap := _vbox(12)
	wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 左侧那一大片留给夜景背景：按画布宽度等比缩放（1920 下正好 760，和改造前一致），
	# 同时保证结算栏至少 900 宽——窄画布下不把两列挤成一条。
	wrap.offset_left = maxf(320.0, minf(_scaled_x(760.0, 0.0, 1.0e9), _canvas().x - 940.0))
	wrap.offset_right = -40
	wrap.offset_top = 12
	wrap.offset_bottom = -20
	body.add_child(wrap)

	var head := _hbox(12)
	head.add_child(_label("■", 26, Color(String(m[0]))))
	var ttl := _label(String(m[1]) + " · " + String(loc["zh"] if sim.lang == "zh" else loc["en"]),
		30, SovietUI.TITLE)
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(ttl)
	head.add_child(_chip(_tr("第 %d 天", "DAY %d") % int(R["day"]), SovietUI.STEEL))
	wrap.add_child(head)
	if bool(R.get("market_refuge_found", false)):
		var refuge_note := PanelContainer.new()
		refuge_note.add_theme_stylebox_override("panel", _sb(Color("#141a12"), SovietUI.OCHRE, 7))
		var refuge_row := _hbox(12)
		var refuge_art := TextureRect.new()
		refuge_art.texture = load("res://art/40_interiors/BG_Market_Hideout.png") as Texture2D
		refuge_art.custom_minimum_size = Vector2(210, 118)
		refuge_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		refuge_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		refuge_row.add_child(refuge_art)
		var refuge_copy := _vbox(3)
		refuge_copy.add_child(_label(_tr("找到黑市栖身处", "MARKET REFUGE SECURED"), FONT_SIZES["h3"], SovietUI.TITLE))
		refuge_copy.add_child(_label(_tr("废信号室能暂时躲开清杀队。回到 602 后，可从“黑市栖身处”标签再次查看。",
			"The abandoned signal room can hide you from OSK for now. After returning to 602, select the Market refuge tab to revisit it."), FONT_SIZES["body"], Color("#b9b5a8")))
		refuge_row.add_child(refuge_copy)
		refuge_note.add_child(refuge_row)
		wrap.add_child(refuge_note)

	var cols := _hbox(12)
	# 左列
	var left := _panel()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lv := _vbox(6)
	lv.add_child(_label(_tr("带回的物资", "HAUL"), FONT_SIZES["h3"], SovietUI.TITLE))
	var gained: Dictionary = R["gained"]
	var order: Array = R.get("gained_order", gained.keys())
	if order.is_empty():
		lv.add_child(_label(_tr("空手而归。", "Nothing. You came back empty."), FONT_SIZES["body"], SovietUI.BONE_DIM))
	var ggrid := _hbox(6)
	for k in order:
		ggrid.add_child(_chip("%s %s ×%d" % [sim.item_icon(String(k)), sim.item_name(String(k)), int(gained[k])],
			Color("#2b3235")))
	lv.add_child(ggrid)
	# 丢在路上的：让天亮隔项 / 倒下 / 放弃的代价看得见（旧存档没有这个键就不显示）
	var lost: Dictionary = R.get("lost", {})
	if not lost.is_empty():
		lv.add_child(_label(_tr("丢在路上", "LEFT BEHIND"), FONT_SIZES["small"], SovietUI.BLOOD_LIT))
		var lgrid := _hbox(6)
		for k in R.get("lost_order", lost.keys()):
			lgrid.add_child(_chip("%s %s ×%d" % [sim.item_icon(String(k)), sim.item_name(String(k)), int(lost[k])],
				Color("#2a1715"), Color("#d9a39b")))
		lv.add_child(lgrid)
	lv.add_child(_sep())
	lv.add_child(_label(_tr("本次记录", "THIS RUN"), FONT_SIZES["h3"], SovietUI.TITLE))
	lv.add_child(_kv(_tr("搜刮容器", "Containers searched"), "%d / %d" % [int(R["looted"]), int(R["total"])]))
	lv.add_child(_kv(_tr("击杀狂暴者", "Rabid killed"), str(int(R["killed"]))))
	lv.add_child(_kv(_tr("救助半人", "Half-humans helped"), str(int(R["half_saved"]))))
	lv.add_child(_kv(_tr("归队状态", "Condition"),
		"%d HP · %d %s" % [int(R["hp"]), int(R["warmth"]), _tr("体温", "warmth")]))
	lv.add_child(_sep())
	lv.add_child(_label(_tr("武器架更新", "WEAPON RACK"), FONT_SIZES["h3"], SovietUI.TITLE))
	var nw: Array = R.get("new_weapons", [])
	if nw.is_empty():
		lv.add_child(_label(_tr("没有新武器。收集度决定火力。", "Nothing new. Firepower follows what you collect."),
			FONT_SIZES["small"], SovietUI.BONE_DIM))
	for wid in nw:
		var wd: Dictionary = Data.weapon(String(wid))
		var wn: String = String(wd.get("zh" if sim.lang == "zh" else "en", String(wid)))
		lv.add_child(_chip(_tr("已解锁：", "UNLOCKED: ") + wn, Color("#1a3a24"), Color("#b9e7c9")))
	left.add_child(lv)
	cols.add_child(left)

	# 右列
	var right := _panel()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rv := _vbox(6)
	rv.add_child(_label(_tr("事件", "EVENTS"), FONT_SIZES["h3"], SovietUI.TITLE))
	var evs: Array = R.get("events", [])
	if evs.is_empty():
		rv.add_child(_label(_tr("什么都没发生。这在诺沃斯克是好事。",
			"Nothing happened. In Novorsk-17 that is a good night."), FONT_SIZES["small"], SovietUI.BONE_DIM))
	var event_labels := {
		"good": _tr("顺利", "GOOD"), "bad": _tr("警告", "ALERT"),
		"note": _tr("记录", "NOTE"), "kill": _tr("击杀", "KILL"),
		"knife": _tr("武器", "BLADE"), "witness": _tr("目击", "WITNESS"),
	}
	var ev_scroll := ScrollContainer.new()
	# 事件列表高度跟着画布高度走（1080 下正好 330，和改造前一致）：矮画布不至于把右列顶出屏幕，
	# 高画布不浪费下半屏。
	ev_scroll.custom_minimum_size = Vector2(0, _scaled_y(330.0, 200.0, 620.0))
	ev_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var evv := _vbox(4)
	evv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for e in evs:
		var kind := String((e as Dictionary).get("t", "note"))
		var col2 := Color("#5c2417") if kind == "bad" else (Color("#1a3a24") if kind == "good" else Color("#302e2b"))
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", _sb(Color("#0b0d0e"), col2, 5))
		var txt := String((e as Dictionary).get("zh" if sim.lang == "zh" else "en", ""))
		p.add_child(_label("[%s] %s" % [String(event_labels.get(kind, _tr("记录", "NOTE"))), txt],
			FONT_SIZES["small"], SovietUI.BONE))
		evv.add_child(p)
	ev_scroll.add_child(evv)
	rv.add_child(ev_scroll)
	rv.add_child(_sep())
	rv.add_child(_label(_tr("《双面工作日志》背面", "Back page of the logbook"), FONT_SIZES["small"], SovietUI.MUTED))
	rv.add_child(_label(sim.tally_marks(), 22, SovietUI.OCHRE))
	rv.add_child(_label(_tr("良知 %d · 真名 %d", "Conscience %d · Names %d") % [int(sim.conscience), sim.names.size()],
		FONT_SIZES["small"], SovietUI.BONE_DIM))
	if sim.mother_alive:
		rv.add_child(_sep())
		var mtxt := _tr("母亲：剩余腹透液可撑 %.1f 天。", "Mother: fluid left for %.1f days.") % sim.dial
		if sim.dial <= 1.0:
			mtxt += _tr(" 明晚之前必须带回 409 批腹透液。", " Bring back Batch-409 before tomorrow night.")
		rv.add_child(_label(mtxt, FONT_SIZES["small"],
			Color("#e0897e") if sim.dial <= 1.0 else SovietUI.BONE_DIM))
	right.add_child(rv)
	cols.add_child(right)
	wrap.add_child(cols)

	var brow := _hbox(10)
	var b_home := _btn(_tr("回到 602 室（不推进日期）", "Return to Room 602 (keep this day)"), _report_to_base, true)
	b_home.custom_minimum_size = Vector2(420, 50)
	brow.add_child(b_home)
	brow.add_child(_btn(_tr("睡到明天", "Sleep until tomorrow"), _report_sleep))
	brow.add_child(_btn(_tr("查看日志", "Logbook"), func(): sim.logbook_open = true))
	brow.add_child(_btn(_tr("帮助", "Help"), func(): sim.help_open = true))
	wrap.add_child(brow)

func _kv(k: String, v: String) -> Control:
	var h := _hbox(8)
	var kl := _label(k, FONT_SIZES["body"], SovietUI.BONE_DIM)
	kl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(kl)
	h.add_child(_label(v, FONT_SIZES["body"], SovietUI.TITLE))
	return h

func _report_sleep() -> void:
	if sim.phase != "report":
		return                       # 已经离开结算页（重复触发 / 按键连发）：不能再推进一天
	sim.to_base()
	sim.prepare_base_story_events()
	if sim.phase != "ending" and not sim.story_open and not sim.has_pending_story_slides() \
		and not bool(sim.flags.get("broadcast_complete", false)):
		sim.advance_day()
	_sig = ""

# ============================================================================
# 结局
# ============================================================================
func _build_ending() -> void:
	var prev: Dictionary = sim.ending_preview()
	var c := _vbox(16)
	c.name = "EndingScreen"
	c.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	c.offset_left = -560
	c.offset_right = 560
	c.offset_top = -480
	c.offset_bottom = 480
	body.add_child(c)
	var t := _label(_tr("Z年纪事 · 凛冬铁轨", "YEAR OF Z: IRON WINTER"), 40, SovietUI.TITLE)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.add_child(t)
	var sub := _label(_ending_title_for(String(prev["key"]), sim.lang), FONT_SIZES["h3"], SovietUI.OCHRE)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.add_child(sub)
	var ending_image := StorySlides.tex_of(CutsceneData.ending_scene(String(prev["key"]), sim.flags))
	if ending_image != null:
		var art := TextureRect.new()
		art.name = "EndingCG"
		art.texture = ending_image
		art.custom_minimum_size = Vector2(920, 506)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(art)
	var p := _panel()
	var pv := _vbox(12)
	pv.add_child(_label(_tr("结局判定", "ENDING RESOLUTION"), FONT_SIZES["h3"], SovietUI.BONE_DIM))
	pv.add_child(_label(String(prev["zh"] if sim.lang == "zh" else prev["en"]), 20, Color("#e0bf7e")))
	pv.add_child(_sep())
	pv.add_child(_kv(_tr("第几天", "Day"), str(sim.day)))
	pv.add_child(_kv(_tr("母亲", "Mother"), _tr("健在", "alive") if sim.mother_alive else _tr("已离世", "lost")))
	pv.add_child(_kv(_tr("卌 划痕", "Strokes"), sim.tally_marks()))
	pv.add_child(_kv(_tr("良知", "Conscience"), str(int(sim.conscience))))
	pv.add_child(_kv(_tr("真名", "Names"), str(sim.names.size())))
	pv.add_child(_kv(_tr("真相在手", "Truth"), _tr("是", "yes") if bool(sim.flags.get("truth", false)) else _tr("否", "no")))
	p.add_child(pv)
	c.add_child(p)
	var row := _hbox(12)
	row.add_child(_btn(_tr("回看结局与余波", "Replay ending & aftermath"), func(): _replay_ending_cg()))
	if not sim.flags.has("final_ending"):
		row.add_child(_btn(_tr("回到 602 室", "Back to Room 602"), func(): sim.phase = "base"))
	row.add_child(_btn(_tr("回标题页", "Title screen"), func(): sim.phase = "title"))   # 新开局在标题页确认，结局预览里点错不会盖掉存档
	c.add_child(row)


func _replay_ending_cg() -> void:
	var prev: Dictionary = sim.ending_preview()
	var key := String(prev["key"])
	play_slides(CutsceneData.ending_slides(key, sim.mother_alive, sim.ending_scene_context()),
		"结局与余波 · " + _ending_title_for(key, "zh"),
		"ENDING & AFTERMATH · " + _ending_title_for(key, "en"))

# ============================================================================
# 模态框
# ============================================================================
func _build_modal() -> void:
	_clear(modal)
	_modal_kind = ""
	if not sim.story_open:
		_story_beat = ""
		_story_line = 0
	if sim.story_open:
		_build_story_modal()
	elif sim.logbook_open:
		_build_logbook_modal()
	elif sim.help_open:
		_build_help_modal()
	elif sim.abort_confirm:
		_build_abort_modal()
	elif sim.phase == "raid" and sim.greybox_raid() != null and sim.greybox_raid().choice_open:
		_build_choice_modal()

func _select_room_zone(zone: String) -> void:
	if zone == "refuge" and not bool(sim.flags.get("market_refuge_found", false)):
		return
	_room_zone_view = zone
	_sig = ""


func _room_zone_title(zone: String) -> String:
	match zone:
		"mother": return _tr("母亲区域", "Mother's corner")
		"storage": return _tr("储物区", "Storage")
		"weapons": return _tr("武器与队伍", "Weapons & team")
		"refuge": return _tr("黑市栖身处", "Market refuge")
	return _tr("602 室", "Room 602")


func _room_zone_background(zone: String) -> String:
	match zone:
		"mother":
			return "res://art/40_interiors/BG_602_Mother_Alive_Integrated.png" if sim.mother_alive \
				else "res://art/40_interiors/BG_602_Mother_Integrated.png"
		"storage": return "res://art/40_interiors/BG_602_Storage_Integrated.png"
		"weapons": return "res://art/40_interiors/BG_602_Arsenal_Empty.png"
		"refuge": return "res://art/40_interiors/BG_Market_Hideout.png"
	return "res://art/40_interiors/BG_602_Mother_Integrated.png"


func _room_prop(parent: Control, path: String, rect: Rect2) -> void:
	if not ResourceLoader.exists(path):
		return
	var prop := TextureRect.new()
	prop.texture = load(path) as Texture2D
	prop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	prop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	prop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	prop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	prop.anchor_left = rect.position.x
	prop.anchor_top = rect.position.y
	prop.anchor_right = rect.position.x + rect.size.x
	prop.anchor_bottom = rect.position.y + rect.size.y
	parent.add_child(prop)


func _displayed_weapon_art(weapon_id: String) -> String:
	match weapon_id:
		"crowbar": return "res://art/30_props/PRP_Crowbar_Rail.png"
		"cleaver": return "res://art/30_props/PRP_CleaverBoard.png"
		"shotgun": return "res://art/30_props/PRP_Shotgun_Sawn.png"
		"mosin": return "res://art/30_props/PRP_Rifle_Mosin.png"
	return ""


func _room_weapon_mount(parent: Control, art_path: String, rect: Rect2) -> void:
	if not ResourceLoader.exists(art_path):
		return
	var mount := Control.new()
	mount.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mount.anchor_left = rect.position.x
	mount.anchor_top = rect.position.y
	mount.anchor_right = rect.position.x + rect.size.x
	mount.anchor_bottom = rect.position.y + rect.size.y
	mount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(mount)
	var weapon := TextureRect.new()
	weapon.texture = load(art_path) as Texture2D
	weapon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	weapon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	weapon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	weapon.modulate = Color(0.9, 0.86, 0.76, 1.0)
	weapon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	weapon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon.z_index = 1
	mount.add_child(weapon)
	# A narrow warm metal keeper sits over the hook contact point. The old pair of
	# broad vertical bars floated across each weapon and made it look taped on.
	var keeper := ColorRect.new()
	keeper.color = Color(0.58, 0.45, 0.28, 0.88)
	keeper.anchor_left = 0.47
	keeper.anchor_right = 0.53
	keeper.anchor_top = 0.37
	keeper.anchor_bottom = 0.62
	keeper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keeper.z_index = 2
	mount.add_child(keeper)


func _add_displayed_weapon_props(parent: Control) -> void:
	var slots := [
		# Center each prop on the painted hook: upper row at x≈0.38/0.61,
		# lower row at x≈0.44/0.59. Slightly wider silhouettes read as real stock,
		# not tiny icons floating over the rack.
		Rect2(0.29, 0.285, 0.18, 0.12),
		Rect2(0.52, 0.285, 0.18, 0.12),
		Rect2(0.35, 0.375, 0.18, 0.12),
		Rect2(0.50, 0.375, 0.18, 0.12),
	]
	var slot_index := 0
	for ref in sim.base_display:
		var parts := String(ref).split(":", false, 1)
		if parts.size() != 2 or parts[0] != "weapon":
			continue
		var art_path := _displayed_weapon_art(parts[1])
		if art_path == "" or slot_index >= slots.size():
			continue
		_room_weapon_mount(parent, art_path, slots[slot_index])
		slot_index += 1


func _displayed_item_art(item_id: String) -> String:
	match item_id:
		"rye": return "res://art/30_props/PRP_RyeBread_ClothWrapped.png"
		"can": return "res://art/30_props/PRP_Greenhouse_RyeSeedTin.png"
		"water": return "res://art/30_props/PRP_Canteen_RyeSoupBowl.png"
		"asp", "band": return "res://art/30_props/PRP_Anna_FieldMedicalSatchel.png"
		"abx": return "res://art/30_props/PRP_Manor_MedPallet.png"
		"dial": return "res://art/30_props/PRP_602_DialysisMachine.png"
		"scrap": return "res://art/30_props/PRP_Boiler_ScrapBin.png"
		"wire": return "res://art/30_props/PRP_Ash_BrokenWireCollar.png"
		"elec": return "res://art/30_props/PRP_Market_ShortwaveRadio.png"
		"wood": return "res://art/30_props/PRP_Birch_WoodCrateStack.png"
		"kero": return "res://art/30_props/PRP_Archive_KeroseneDeskLamp.png"
		"intel": return "res://art/30_props/PRP_Zakhar_RationLedger_Armband.png"
		"photo": return "res://art/30_props/PRP_Manor_FilmCanister_Open.png"
		"barrel", "stock": return "res://art/30_props/PRP_Pavel_InsulatedPipeWrench.png"
		"pin", "ammo": return "res://art/30_props/PRP_MineNo3_EvidenceCase_Sealed.png"
		"bolt", "suppressor", "scope": return "res://art/30_props/PRP_MineNo3_EvidenceCase_Open.png"
		"blade": return "res://art/30_props/PRP_Canteen_CleaverBoard.png"
		"vodka", "glass": return "res://art/30_props/PRP_Lana_IodineBottle.png"
		"watch", "tape": return "res://art/30_props/PRP_EagleBeakCliff_SignalLamp.png"
		"ration_ticket": return "res://art/30_props/PRP_RationCoupon_Sooted.png"
	return "res://art/30_props/PRP_Aleksei_FieldBackpack.png"


func _room_storage_mount(parent: Control, item_id: String, rect: Rect2) -> void:
	var art_path := _displayed_item_art(item_id)
	if art_path == "" or not ResourceLoader.exists(art_path):
		return
	var mount := Control.new()
	mount.name = "StorageDisplay_" + item_id
	mount.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mount.anchor_left = rect.position.x
	mount.anchor_top = rect.position.y
	mount.anchor_right = rect.position.x + rect.size.x
	mount.anchor_bottom = rect.position.y + rect.size.y
	mount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(mount)
	var shadow := ColorRect.new()
	shadow.color = Color(0.02, 0.025, 0.03, 0.42)
	shadow.anchor_left = 0.14
	shadow.anchor_right = 0.86
	shadow.anchor_top = 0.72
	shadow.anchor_bottom = 0.86
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mount.add_child(shadow)
	var item_tex := TextureRect.new()
	item_tex.texture = load(art_path) as Texture2D
	item_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	item_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	item_tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	item_tex.modulate = Color(0.92, 0.87, 0.78, 1.0)
	item_tex.anchor_left = 0.06
	item_tex.anchor_right = 0.94
	item_tex.anchor_top = 0.02
	item_tex.anchor_bottom = 0.80
	item_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item_tex.z_index = 1
	mount.add_child(item_tex)
	var tag_box := PanelContainer.new()
	tag_box.add_theme_stylebox_override("panel", SovietUI.plate(Color(0.05, 0.06, 0.07, 0.86), SovietUI.OCHRE_DIM, 1, 2))
	tag_box.anchor_left = 0.02
	tag_box.anchor_right = 0.98
	tag_box.anchor_top = 0.78
	tag_box.anchor_bottom = 1.0
	tag_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_box.z_index = 2
	mount.add_child(tag_box)
	var tag := _label(sim.item_name(item_id), 10, SovietUI.BONE)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag.autowrap_mode = TextServer.AUTOWRAP_OFF
	tag.clip_text = true
	tag_box.add_child(tag)


func _add_displayed_storage_props(parent: Control) -> void:
	# 602 室储物区：右侧三层嵌墙隔板 + 左侧嵌墙下壁龛，共 4 个陈列位
	var slots := [
		Rect2(0.79, 0.115, 0.145, 0.165),
		Rect2(0.79, 0.275, 0.145, 0.165),
		Rect2(0.79, 0.435, 0.145, 0.165),
		Rect2(0.168, 0.365, 0.095, 0.205),
	]
	var slot_index := 0
	for ref in sim.base_display:
		var parts := String(ref).split(":", false, 1)
		if parts.size() != 2 or parts[0] != "item":
			continue
		if slot_index >= slots.size():
			break
		_room_storage_mount(parent, parts[1], slots[slot_index])
		slot_index += 1


func _add_room_art(content: HBoxContainer) -> void:
	var panel := _panel()
	panel.add_theme_stylebox_override("panel", SovietUI.plate(Color("#0c0f12"), SovietUI.OCHRE_DIM, 2, 12))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.clip_contents = true
	content.add_child(panel)
	var fit := AspectRatioContainer.new()
	fit.stretch_mode = AspectRatioContainer.STRETCH_FIT
	panel.add_child(fit)
	var scene := Control.new()
	scene.name = "RoomZoneArt"
	fit.add_child(scene)
	var bg := TextureRect.new()
	bg.name = "RoomZoneBackground"
	bg.texture = load(_room_zone_background(_room_zone_view)) as Texture2D
	if bg.texture != null:
		var texture_size := bg.texture.get_size()
		fit.ratio = texture_size.x / texture_size.y
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene.add_child(bg)
	match _room_zone_view:
		"storage": _add_displayed_storage_props(scene)
		"weapons": _add_displayed_weapon_props(scene)
		"refuge": _room_prop(scene, "res://art/30_props/PRP_Market_ShortwaveRadio.png", Rect2(0.34, 0.44, 0.26, 0.38))


func _build_mother_zone(actions: VBoxContainer) -> void:
	if sim.mother_alive:
		actions.add_child(_label(_tr("照护余量 %.1f 天", "Care reserve: %.1f days") % sim.dial, FONT_SIZES["h3"], SovietUI.BONE))
		actions.add_child(_bar(clampf(sim.dial / 3.0 * 100.0, 0.0, 100.0), Color("#b2ab9f")))
		actions.add_child(_label(_tr("库存腹透液 ×%d。睡到明天时优先使用机器旁的药。", "Dialysis fluid in storage: %d. Sleeping uses fluid beside the machine first.") % int(sim.stash.get("dial", 0)), FONT_SIZES["body"], SovietUI.BONE_DIM))
		var talk := _btn(_tr("和妈妈说话", "Talk to Mother"), _talk_to_mother, true)
		actions.add_child(talk)
		var fluid := _btn(_tr("交透析液 ×1", "Give dialysis fluid ×1"), _hand_dial_to_mother)
		fluid.disabled = int(sim.stash.get("dial", 0)) < 1 or sim.dial_machine_bags >= 3
		actions.add_child(fluid)
		actions.add_child(_label(_tr("机器旁已放置：%d 袋", "%d bag(s) beside the machine") % sim.dial_machine_bags,
			FONT_SIZES["small"], Color("#a7e8bf") if sim.dial_machine_bags > 0 else SovietUI.BONE_DIM))
	else:
		actions.add_child(_label(_tr("透析机停了。母亲的床和围巾留在这里；602 室仍是她的纪念地。",
			"The dialysis machine has stopped. Her bed and scarf remain here; Room 602 is still her memorial."), FONT_SIZES["body"], Color("#b9b5a8")))
		actions.add_child(_btn(_tr("想起妈妈", "Remember Mother"), _talk_to_mother, true))
	# 602 室档案便签：补足右栏下半区视觉重心，提供关键状态速览
	actions.add_child(_sep())
	var note_box := PanelContainer.new()
	note_box.add_theme_stylebox_override("panel", SovietUI.plate(Color("#15181a"), SovietUI.OCHRE_DIM, 1, 12))
	var nv := _vbox(6)
	note_box.add_child(nv)
	nv.add_child(_label(_tr("ДЕЛО № 0420 · 602 室手记", "ДЕЛО № 0420 · ROOM 602 NOTES"), FONT_SIZES["small"], SovietUI.OCHRE))
	nv.add_child(_label(_tr("第 %d 天 · 良知 %d · 卌划痕 %d", "Day %d · Conscience %d · Marks %d")
		% [sim.day, int(sim.conscience), sim.tally], FONT_SIZES["small"], SovietUI.BONE))
	nv.add_child(_label(_tr("日志背面记下的姓名：%d 个 · 情报线索 ×%d", "Names recorded on back page: %d · Intel ×%d")
		% [sim.names.size(), sim.intel_count()], FONT_SIZES["small"], SovietUI.BONE_DIM))
	var recent: Array = sim.recent_log(1)
	if not recent.is_empty():
		var last_entry: Dictionary = recent[0]
		nv.add_child(_sep())
		nv.add_child(_label(String(last_entry.get("zh" if sim.lang == "zh" else "en", "")),
			FONT_SIZES["small"], Color("#b7af9e")))
	actions.add_child(note_box)


func _build_storage_zone(actions: VBoxContainer) -> void:
	actions.add_child(_label(_tr("收集品与陈列", "Supplies and display"), FONT_SIZES["h3"], SovietUI.TITLE))
	actions.add_child(_label(_tr("选择物品放到陈列架上；陈列不会消耗库存，最多陈列四件。",
		"Display collected items here. Display does not consume inventory; the rack holds four items."), FONT_SIZES["small"], SovietUI.BONE_DIM))
	actions.add_child(_label(_tr("陈列位：%d / 4", "Display slots: %d / 4") % sim.base_display.size(),
		FONT_SIZES["small"], SovietUI.OCHRE))
	var ids: Array = sim.stash.keys()
	ids.sort()
	if ids.is_empty():
		actions.add_child(_label(_tr("储物箱目前是空的。", "The storage crates are empty."), FONT_SIZES["body"], SovietUI.BONE_DIM))
	for id in ids:
		var item_id := String(id)
		var ref := "item:" + item_id
		var row := _hbox(8)
		var item_label := _label("%s %s ×%d" % [sim.item_icon(item_id), sim.item_name(item_id), int(sim.stash[item_id])],
			FONT_SIZES["small"], SovietUI.BONE)
		item_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(item_label)
		var display := _btn(_tr("收起" if sim.base_display.has(ref) else "陈列",
			"Put away" if sim.base_display.has(ref) else "Display"), func(): _toggle_base_display(ref))
		display.disabled = not sim.base_display.has(ref) and sim.base_display.size() >= 4
		row.add_child(display)
		actions.add_child(row)


func _build_weapon_zone(actions: VBoxContainer) -> void:
	actions.add_child(_label(_tr("武器与改造", "Weapons and modifications"), FONT_SIZES["h3"], SovietUI.TITLE))
	actions.add_child(_label(_tr("整理拾获的武器，也可将已拥有的武器陈列到房间里。",
		"Review recovered weapons and display owned ones in the room."), FONT_SIZES["small"], SovietUI.BONE_DIM))
	for weapon in Data.WEAPONS:
		actions.add_child(_weapon_row(weapon))
	actions.add_child(_sep())
	actions.add_child(_label(_tr("同行伙伴", "Companion"), FONT_SIZES["h3"], SovietUI.BONE))
	actions.add_child(_mate_row("none", "—", _tr("独自行动", "Go alone"),
		_tr("独自潜入。", "Infiltrate alone."), true))
	for mate in Data.MATES:
		var id := String(mate["id"])
		actions.add_child(_mate_row(id, String(mate["ic"]), String(mate["zh"] if sim.lang == "zh" else mate["en"]),
			String(mate["zh_p"] if sim.lang == "zh" else mate["en_p"]), bool(sim.mates.get(id, false))))


func _build_refuge_zone(actions: VBoxContainer) -> void:
	actions.add_child(_label(_tr("临时据点 · 旧铁路信号室", "TEMPORARY BASE · ABANDONED SIGNAL ROOM"), FONT_SIZES["h3"], SovietUI.TITLE))
	actions.add_child(_label(_tr("这里能暂时避开清杀队，但不是家。602 室仍保存着母亲留下的东西；维京娜的闲话也指向拉娜的线索。",
		"This room can hide you from OSK for now, but it is not home. Mother's things remain in Room 602, and Vikina's offhand remark still points toward Lana."), FONT_SIZES["body"], Color("#b9b5a8")))
	actions.add_child(_btn(_tr("回听短波与栖身处记录", "Replay the shortwave and refuge record"),
		func(): play_slides(CutsceneData.story_event_slides("market_refuge", {"market_mate": String(sim.last_report.get("mate", ""))}),
			"黑市栖身处", "MARKET REFUGE"), true))
	actions.add_child(_label(_tr("临时栖身处已记录到存档。", "Temporary refuge recorded in the save."), FONT_SIZES["small"], Color("#a7e8bf")))

## 弹窗遮罩。面板本身是不透明铁板（见 SovietUI.plate），正文对比度与遮罩深浅无关，
## 遮罩只决定面板外面还能不能看见底下的界面：0.82 时整屏几乎全黑、看不出自己还在哪张界面里，
## 0.62 既压住背景抢戏、又留得住轮廓。
func _dim(alpha: float = 0.62) -> ColorRect:
	var d := ColorRect.new()
	d.color = Color(0.01, 0.02, 0.03, alpha)
	d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	d.mouse_filter = Control.MOUSE_FILTER_STOP
	modal.add_child(d)
	return d

func _modal_panel(w: float) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal.add_child(center)
	# 弹窗宽度按设计尺寸居中即可；画布比设计尺寸窄时收一收，别把面板顶出屏幕。
	var pw := clampf(w, 480.0, maxf(480.0, _canvas().x - 120.0))
	var p := _panel(pw)
	p.custom_minimum_size = Vector2(pw, 0)
	center.add_child(p)
	var v := _vbox(12)
	p.add_child(v)
	return v

func _build_story_modal() -> void:
	_modal_kind = "story"
	var beat: Dictionary = Data.STORY.get(sim.story_id, {})
	if beat.is_empty():
		sim.story_open = false
		return
	if _story_beat != sim.story_id:
		_story_beat = sim.story_id
		_story_line = 0
	var lines: Array = sim.story_lines(String(sim.story_id))
	_story_line = clampi(_story_line, 0, maxi(0, lines.size() - 1))

	# Some dialogue pages have their own scene art.
	var scene_path := String(lines[_story_line].get("img", "")) if not lines.is_empty() else ""
	if scene_path.is_empty():
		scene_path = CutsceneData.scene_image(String(sim.story_id), {
			"mate": sim.mate,
			"ash_present": sim.mate == "ash" and bool(sim.mates.get("ash", false)),
		})
	var scene_tex: Texture2D = StorySlides.tex_of(scene_path)
	if scene_tex != null:
		_dim(1.0)
		var bg := TextureRect.new()
		bg.name = "StorySceneArt"
		bg.texture = scene_tex
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		modal.add_child(bg)
		var veil := ColorRect.new()
		veil.color = Color(0.01, 0.02, 0.03, 0.22)
		veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		modal.add_child(veil)
	elif String(sim.pending_scene) != "":
		_dim(0.97)
	else:
		_dim(0.46)

	var dock := _vbox(0)
	dock.name = "GalgameBottomDock"
	dock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 面板宽度跟着画布走：1920 下左右各留 90、面板正好 1740（与改造前一致）；
	# 更宽的画布（21:9）封顶 1740 并居中——再宽字行就长得读不动了，场景图也能从两侧露出来；
	# 更窄的画布按比例收窄，最少 720，不硬撑出屏幕。
	var side := _scaled_x(90.0, 40.0, 90.0)
	var story_w := clampf(_canvas().x - side * 2.0, 720.0, 1740.0)
	dock.offset_left = side
	dock.offset_top = TOP_H + 12.0
	dock.offset_right = -side
	dock.offset_bottom = -28.0
	dock.alignment = BoxContainer.ALIGNMENT_END
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal.add_child(dock)
	var p := _panel(story_w)
	p.name = "GalgameStoryPanel"
	p.custom_minimum_size = Vector2(story_w, 0)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER    # 不跟着 dock 横向拉满
	p.add_theme_stylebox_override("panel", SovietUI.archive_panel())
	dock.add_child(p)
	var v := _vbox(10)
	p.add_child(v)
	var masthead := _hbox(14)
	var file_stamp := PanelContainer.new()
	file_stamp.add_theme_stylebox_override("panel", SovietUI.stamp(6))
	file_stamp.add_child(_label("ДЕЛО · " + String(beat.get("file", "0420")), 12, SovietUI.BONE))
	masthead.add_child(file_stamp)
	masthead.add_child(_label(String(beat.get("title_zh" if sim.lang == "zh" else "title_en", "")),
		24, SovietUI.OCHRE))
	masthead.add_child(_label("НОВОРСК-17 / ЛИЧНОЕ ДЕЛО", 11, SovietUI.ASH))
	v.add_child(masthead)
	v.add_child(_sep())

	var row := _hbox(22)
	v.add_child(row)
	var text_col := _vbox(8)
	text_col.name = "StoryTextColumn"
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text_col)
	# 每屏只显示当前句，避免文学扩写后的多段独白累计顶出屏幕；已播内容仍保留在剧情数据与导出剧本中。
	for i in range(_story_line, _story_line + 1):
		var line: Dictionary = lines[i]
		var current := i == _story_line
		var w := String(line.get("w", ""))
		if w != "":
			var who := PanelContainer.new()
			who.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			who.add_theme_stylebox_override("panel", SovietUI.paper_tag())
			var speaker := _label(w, 13, SovietUI.INK)
			# 名字牌是横向单行：_label() 默认换行 + SHRINK 的 Panel 会把它挤成一字一行
			speaker.autowrap_mode = TextServer.AUTOWRAP_OFF
			speaker.add_theme_font_override("font", SovietUI.display_font())
			who.add_child(speaker)
			text_col.add_child(who)
		var spoken := _label(String(line.get("zh" if sim.lang == "zh" else "en", "")),
			16, Color("#f0e5ce") if current else Color("#9e998d"))
		spoken.custom_minimum_size = Vector2(0, 48)
		spoken.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		text_col.add_child(spoken)

	var story_portrait: Texture2D = _story_texture(lines[_story_line]) if not lines.is_empty() else null
	if story_portrait != null:
		var frame := PanelContainer.new()
		frame.name = "StoryPortraitFrame"
		frame.custom_minimum_size = Vector2(238, 238)
		frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		frame.add_theme_stylebox_override("panel", _sb(Color("#0d0f12"), SovietUI.OCHRE, 4))
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tr := TextureRect.new()
		tr.texture = story_portrait
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.custom_minimum_size = Vector2(220, 220)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(tr)
		row.add_child(frame)

	if lines.is_empty() or _story_line >= lines.size() - 1:
		text_col.add_child(_sep())
		var choices: Array = beat.get("choices", [])
		var choice_indices: Array[int] = _story_choice_indices()
		text_col.add_child(_label(_tr("点击选项，或按 1–%d" % choice_indices.size(), "Click an option or press 1–%d" % choice_indices.size()),
			FONT_SIZES["small"], Color("#a8a294")))
		for visible_index in choice_indices.size():
			var original_index := choice_indices[visible_index]
			var c: Dictionary = choices[original_index]
			var cls := String(c.get("cls", ""))
			var b := _btn(String(c.get("zh" if sim.lang == "zh" else "en", "")), func(): choose_story(visible_index), cls == "good")
			if sim.story_id == "sanitarium":
				var medicine: String = sim.rescue_medicine()
				b.disabled = medicine == ""
				if medicine != "":
					b.text = _tr("撬开铁笼，带她们走（交出 %s ×1）", "Open the cage and rescue them (give %s ×1)") % sim.item_name(medicine)
			b.custom_minimum_size = Vector2(0, 46)
			SovietUI.dress_choice_button(b, cls, 16)
			text_col.add_child(b)
			text_col.add_child(_label("　" + String(c.get("d_zh" if sim.lang == "zh" else "d_en", "")),
				FONT_SIZES["small"], Color("#a8a294")))
	else:
		text_col.add_child(_sep())
		var next_text := _tr("继续 ▾  %d/%d（空格）", "Continue ▾  %d/%d (Space)") % [_story_line + 1, lines.size()]
		var next := _btn(next_text, func(): advance_story(), true)
		next.custom_minimum_size = Vector2(0, 46)
		text_col.add_child(next)


func _story_texture(line: Dictionary) -> Texture2D:
	var speaker := String(line.get("w", ""))
	# 未登记说话者或没有专属肖像的角色：统一档案占位，不硬套具体人物的脸。
	if speaker != "" and not STORY_SPEAKERS.has(speaker):
		return STORY_PORTRAIT_PLACEHOLDER
	var role := String(STORY_SPEAKERS.get(speaker, "aleksei"))
	if role == "" or not STORY_PORTRAITS.has(role):
		return STORY_PORTRAIT_PLACEHOLDER
	var mood := String(line.get("mood", "calm"))
	# 新增的 Fear / Determined / Hurt 肖像在剧情明确使用这些情绪时自动读取；
	# 既有 calm / sad / intense / wry 映射保持原样；缺态则回退到 calm。
	if STORY_PORTRAIT_NAMES.has(role) and mood in ["fear", "determined", "hurt"]:
		var variant_path := "res://art/10_characters/portraits/PRT_%s_%s.png" % [
			String(STORY_PORTRAIT_NAMES[role]), mood.capitalize()]
		if ResourceLoader.exists(variant_path):
			return load(variant_path) as Texture2D
	var states: Dictionary = STORY_PORTRAITS[role]
	return states.get(mood, states.get("calm", STORY_PORTRAIT_PLACEHOLDER))


func advance_story() -> bool:
	if not sim.story_open:
		return false
	var beat: Dictionary = Data.STORY.get(sim.story_id, {})
	var lines: Array = sim.story_lines(String(sim.story_id))
	if _story_line >= lines.size() - 1:
		return false
	_story_line += 1
	ui_sfx.emit("beep")
	_sig = ""
	return true


func choose_story(idx: int) -> void:
	if not sim.story_open:
		return
	var lines: Array = sim.story_lines(String(sim.story_id))
	var choice_indices: Array[int] = _story_choice_indices()
	if _story_line >= lines.size() - 1 and idx >= 0 and idx < choice_indices.size():
		_resolve_story(choice_indices[idx])


func _story_choice_indices() -> Array[int]:
	var indices: Array[int] = []
	var beat: Dictionary = Data.STORY.get(sim.story_id, {})
	var choices: Array = beat.get("choices", [])
	for i in choices.size():
		if sim.story_id == "pasha_watchtower" and i == 0 and int(sim.stash.get("asp", 0)) < 1:
			continue
		indices.append(i)
	return indices


func _resolve_story(idx: int) -> void:
	var sid := String(sim.story_id)
	var previous_mates: Dictionary = sim.mates.duplicate()
	var res: Dictionary = sim.resolve_story(idx)
	if not res.is_empty():
		ui_sfx.emit("beep")
		var companion_pages := _companion_join_pages(previous_mates)
		if sid in ["market_refuge", "pasha_watchtower"]:
			_persist_story_cutscene_state()
		if sid == "manor":
			sim.flags["manor_outcome_mate"] = sim.mate if bool(sim.mates.get(sim.mate, false)) else ""
			var context := {"manor_plan": "evidence", "yelena_present": sim.mate == "yelena" and bool(sim.mates.get("yelena", false))}
			if bool(sim.flags.get("manor_plan_trade", false)):
				context["manor_plan"] = "trade"
			elif bool(sim.flags.get("manor_plan_release", false)):
				context["manor_plan"] = "release"
			if not bool(context["yelena_present"]):
				var pages: Array = CutsceneData.story_event_slides("manor_confrontation", context)
				pages.append_array(companion_pages)
				play_slides(pages, "松林庄园 · 审计总账", "PINE MANOR · AUDIT LEDGER")
		elif sid not in ["canteen", "station_buran_yard", "eagle_beak_cliff", "broadcast_tower_302", "market_refuge", "pasha_watchtower"]:
			play_aftermath(sid, idx, res, companion_pages)
		elif not companion_pages.is_empty():
			play_slides(companion_pages, "同行伙伴", "COMPANIONS")
	_sig = ""


func _companion_join_pages(previous_mates: Dictionary) -> Array:
	var pages: Array = []
	for mate_data in Data.MATES:
		var id := String(mate_data["id"])
		if bool(previous_mates.get(id, false)) or not bool(sim.mates.get(id, false)):
			continue
		var mate_name := String(mate_data["zh" if sim.lang == "zh" else "en"])
		var perk := String(mate_data["zh_p" if sim.lang == "zh" else "en_p"])
		if id == "ash":
			perk = _tr(
				"灰烬会自动跟随，标记 6 米内发现的容器和生物。他对狂暴者吠叫，遇到半人会呜咽，遇到幸存者会摇尾。遭到攻击时他也会帮忙。",
				"Ash follows automatically and marks containers and creatures he detects within 6 m. He barks at rabids, whines at half-humans and wags his tail at survivors. He helps when you come under attack.")
		var selection := _tr(
			"每晚可以带一名伙伴。到城市地图的出发面板选择同行者。",
			"You can take one companion per night. Choose who comes with you in the city map's departure panel.")
		if id == "ash" and sim.mate == id:
			selection = _tr(
				"灰烬今晚会跟你一起出发。以后可在城市地图的出发面板更换同行者，每晚带一名。",
				"Ash is coming with you tonight. You can choose one companion per night in the city map's departure panel.")
		pages.append({"card": {"title": _tr("%s 已入队", "%s has joined") % mate_name,
			"lines": [perk, selection]}})
	return pages


## 关键抉择之后的图片幻灯：几页「余波」+ 最后一页「档案变更」结果卡（这次选择改了什么）。
func play_aftermath(story_id: String, choice_index: int, res: Dictionary, companion_pages: Array = []) -> void:
	var pages: Array = CutsceneData.aftermath(story_id, choice_index,
		sim.mate == "ash" and bool(sim.mates.get("ash", false)))
	if pages.is_empty():
		play_slides(companion_pages, "同行伙伴", "COMPANIONS")
		return
	var last: Dictionary = pages[pages.size() - 1]
	var lines: Array = []
	for a in res.get("applied", []):
		lines.append(String(a))
	if lines.is_empty():
		lines.append(_tr("没有任何东西被记下。", "Nothing was written down."))
	pages.append({
		"img": last.get("img", ""),
		"focus": last.get("focus", Vector2(0.5, 0.5)),
		"zoom": Vector2(1.12, 1.16),
		"card": {"title": String(res.get("choice", "")), "lines": lines},
		"zh": "这一笔，已经记进了《工作日志》。它不会再被划掉。",
		"en": "It is in the logbook now. It will not be crossed out.",
	})
	pages.append_array(companion_pages)
	var title := String(res.get("title", ""))
	play_slides(pages, "抉择之后 · " + title, "AFTERMATH · " + title)

func _build_choice_modal() -> void:
	_modal_kind = "choice"
	if sim.greybox_raid() == null or sim.greybox_raid().choice_ent == null:
		sim.greybox_raid().choice_open = false
		return
	_dim()
	var e = sim.greybox_raid().choice_ent
	var R = sim.greybox_raid()
	var has_med: bool = int(R.load.get("asp", 0)) > 0 and int(R.load.get("water", 0)) > 0
	var v := _modal_panel(900.0)
	v.add_child(_label(_tr("抉择 A · 你是否还承认他是人", "CHOICE A · Do you still call him human?"), 28, SovietUI.OCHRE))
	v.add_child(_label(_tr(
		"暖气井里蜷着一个半人。他的瞳孔还映着灯，身体却被高烧烧得发抖；对面楼顶的红外点正慢慢移过来。你若承认他是人，接下来每一个动作都要付出代价。",
		"A half-human curls in the heating shaft, pupils still reflecting the light while fever shakes him. An IR dot crawls across the opposite roof. If you call him human, every next action has a price."),
		FONT_SIZES["body"], SovietUI.BONE))
	v.add_child(_sep())
	v.add_child(_btn(_tr("A1 冒险喂阿司匹林与温水，等他醒来（各消耗 1）", "A1 Risk aspirin and warm water; wait for him to wake (1 each)"),
		func(): _choice(0), true))
	if not has_med:
		v.add_child(_label(_tr("　你身上没有阿司匹林和热水。", "　You have no aspirin or water."),
			FONT_SIZES["small"], Color("#e0897e")))
	v.add_child(_btn(_tr("A2 贴墙绕行，把他的哭声留给黑暗（良知 −2）", "A2 Slip past and leave his crying to the dark (Conscience −2)"),
		func(): _choice(1)))
	v.add_child(_btn(_tr("A3 一撬棍让他安静，再搜走罐头（良知 −10 · 卌 +1）", "A3 Silence him, take his tin (Conscience −10 · stroke +1)"),
		func(): _choice(2)))
	v.add_child(_sep())
	v.add_child(_label(_tr("按 Esc 先不决定（他会继续烧）。", "Esc to decide later (he keeps burning)."),
		FONT_SIZES["small"], SovietUI.MUTED))

func _choice(idx: int) -> void:
	if sim.greybox_raid() == null:
		return
	sim.greybox_raid().set_choice(idx)
	if sim.greybox_raid().choice_result.get("ok", true) == false:
		sim.greybox_raid().choice_open = false
	_sig = ""

func _build_logbook_modal() -> void:
	_modal_kind = "logbook"
	_dim()
	var v := _modal_panel(860.0)
	v.add_child(_label(_tr("《双面工作日志》", "THE TWO-SIDED WORK LOGBOOK"), 30, SovietUI.TITLE))
	v.add_child(_label(_tr("正面是调度单编号，背面是只有你能看懂的字。",
		"The front is dispatch numbers. The back is writing only you can read."),
		FONT_SIZES["body"], SovietUI.BONE_DIM))
	v.add_child(_sep())
	v.add_child(_kv(_tr("第几天", "Day"), str(sim.day)))
	v.add_child(_kv(_tr("母亲", "Mother"), _tr("健在", "alive") if sim.mother_alive else _tr("已离世", "lost")))
	v.add_child(_kv(_tr("良知", "Conscience"), str(int(sim.conscience))))
	v.add_child(_sep())
	v.add_child(_label(_tr("背面 · 卌 划痕", "BACK PAGE · STROKES"), FONT_SIZES["h3"], SovietUI.OCHRE))
	v.add_child(_label(sim.tally_marks(), 30, SovietUI.OCHRE))
	v.add_child(_label(_tr("每划一道，就有一个人的名字从纸上消失。",
		"Every stroke is a name erased from the paper."), FONT_SIZES["small"], Color("#8b6914")))
	v.add_child(_sep())
	v.add_child(_label(_tr("真名（%d）", "REAL NAMES (%d)") % sim.names.size(), FONT_SIZES["h3"], SovietUI.TITLE))
	if sim.names.is_empty():
		v.add_child(_label(_tr("还没有人为你在纸上活下来。", "Nobody is alive on paper yet."),
			FONT_SIZES["body"], SovietUI.MUTED))
	for n in sim.names:
		v.add_child(_label(_tr("记录 · ", "RECORD · ") + String(n), FONT_SIZES["body"], SovietUI.BONE))
	v.add_child(_sep())
	v.add_child(_label(_tr("事件记录", "EVENT LOG"), FONT_SIZES["h3"], SovietUI.TITLE))
	for l in sim.recent_log(10):
		v.add_child(_label("Д%d · %s" % [int(l["day"]), String(l["zh"] if sim.lang == "zh" else l["en"])],
			FONT_SIZES["small"], Color("#a8a294")))
	v.add_child(_btn(_tr("合上（Tab / Esc）", "Close (Tab / Esc)"), func(): sim.logbook_open = false))

func _build_help_modal() -> void:
	_modal_kind = "help"
	_dim()
	var v := _modal_panel(940.0)
	v.add_child(_label(_tr("操作 · 规则", "CONTROLS · RULES"), 30, SovietUI.TITLE))
	v.add_child(_sep())
	var rows := [
		[_tr("移动 / 瞄准", "Move / aim"), _tr("WASD · 鼠标", "WASD · Mouse")],
		[_tr("潜行 / 冲刺", "Sneak / sprint"), _tr("Ctrl · Shift（耗体力）", "Ctrl · Shift (stamina)")],
		[_tr("攻击 / 处决", "Attack / execute"), _tr("空格 / 左键 攻击 · Q 背后处决",
			"Space / LMB attack · Q backstab execute")],
		[_tr("交互", "Interact"), _tr("按住 E：搜刮 · 撤离 · 交互 / 对话",
			"Hold E: search · extract · interact / talk")],
		[_tr("手电 / 补给", "Light / supplies"), _tr("F 开关手电 · Z 热水（体温 +22）· H 绷带（生命 +26）",
			"F flashlight · Z hot water (+22 warmth) · H bandage (+26 HP)")],
		[_tr("武器 / 诱饵", "Weapons / lure"), _tr("1–4 切武器 · G 扔空罐 · R 装弹 · T 武器改造",
			"1–4 weapons · G throw tin · R reload · T weapon mod")],
		[_tr("伙伴 / 菜单", "Companion / menus"), _tr("C / V 伙伴技能 · Tab 日志 · ? 帮助 · L 语言 · M 静音",
			"C / V companion · Tab logbook · ? help · L lang · M mute")],
		[_tr("暂停 / 返回", "Pause / cancel"), "Esc"],
	]
	for r in rows:
		var h := _hbox(12)
		var k := _label(String(r[0]), FONT_SIZES["body"], Color("#b2ab9f"))
		k.custom_minimum_size = Vector2(240, 0)
		h.add_child(k)
		var val := _label(String(r[1]), FONT_SIZES["body"], SovietUI.BONE)
		val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(val)
		v.add_child(h)
	v.add_child(_sep())
	v.add_child(_label(_tr(
		"视野 90°、12m（镜片碎裂后 7.2m），1.8m 内为近身感知。体温降到 25 以下开始掉血。\n" \
		+ "天亮前没到撤离点：只带得回一半物资（偶数位）并 −22 HP；倒地或放弃：什么都带不回。",
		"FOV 90°, 12m sight (7.2m once the lens cracks), 1.8m near-sense. Below 25 warmth you start losing HP.\n" \
		+ "Not back by dawn: you keep every other item and lose 22 HP. Downed or abort: nothing comes home."),
		FONT_SIZES["small"], SovietUI.BONE_DIM))
	var help_row := _hbox(10)
	help_row.add_child(_btn(_tr("知道了（Esc）", "Got it (Esc)"), func(): sim.help_open = false, true))
	if String(sim.phase) != "raid":
		help_row.add_child(_btn(_tr("重看新手引导", "Replay the tutorial"), replay_tutorial))
		help_row.add_child(_btn(_tr("存档 / 读档（F9）", "Save / Load (F9)"), _help_to_saves))
	v.add_child(help_row)

func _help_to_saves() -> void:
	sim.help_open = false
	open_save_menu()

func _build_abort_modal() -> void:
	_modal_kind = "abort"
	_dim()
	var v := _modal_panel(720.0)
	v.add_child(_label(_tr("放弃这次夜潜？", "Abort this raid?"), 28, SovietUI.OCHRE))
	v.add_child(_label(_tr("你会丢掉背包里的一切，但能活着回到 602 室。母亲还在等那袋腹透液。",
		"You lose everything in the pack but walk home alive. Your mother is still waiting for that bag."),
		FONT_SIZES["body"], SovietUI.BONE))
	var row := _hbox(10)
	row.add_child(_btn(_tr("继续夜潜（Esc）", "Keep going (Esc)"), func(): sim.abort_confirm = false, true))
	row.add_child(_btn(_tr("撤（放弃一切）", "Abort (lose all)"), func(): _do_abort))
	v.add_child(row)

func _do_abort() -> void:
	sim.abort_confirm = false
	if sim.raid != null:
		sim.raid.finish("abort")
		sim.finish_raid("abort")
	_sig = ""
