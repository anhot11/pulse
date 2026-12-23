class_name PcOverlay
extends Control
## Pantalla estilo Windows XP Professional (Luna Blue) en la MITAD SUPERIOR de la pantalla,
## dejando visible abajo al personaje sentado frente a su escritorio.
## Pulse v0.18.0: iconos HD `xp_icons`, Store instalable, Pulse Antivirus, Notepad de
## marcadores, navegador unificado Internet XP (Tienda, Autos, Celulares, Casino XP
## embebido, Noticias, Juegos, Salud, Proveedor X) y WallpaperEngine real.

signal buy_item(item_id: String, price: int)
signal buy_wallpaper(wp_id: String, price: int)
signal apply_wallpaper(wp_id: String)
signal decor_action(op: String, decor_id: String)
signal launch_game(game_id: String)
signal earned_coins(amount: int, msg: String)
signal app_installed(app_id: String)
signal slot_result(delta_coins: int, msg: String)
signal closed

const XP_BLUE := Color("0054e3")
const XP_BLUE_LIGHT := Color("3b84f0")
const XP_TASK := Color("245edc")
const XP_GREEN := Color("3c9a2e")
const XP_FACE := Color("ece9d8")
const TASK_IDLE := "Windows XP · Pulse"

const DEFAULT_INSTALLED_APPS := ["store", "browser", "notepad", "shop", "news", "games", "health"]

const APPS := [
	{"id": "store", "name": "Store", "xp_icon": "store", "icon": "star", "downloadable": false, "store_id": ""},
	{"id": "browser", "name": "Internet XP", "xp_icon": "", "icon": "sun", "downloadable": false, "store_id": ""},
	{"id": "notepad", "name": "Notepad", "xp_icon": "notepad", "icon": "cupcake", "downloadable": false, "store_id": ""},
	{"id": "shop", "name": "Tienda", "xp_icon": "shop", "icon": "coin", "downloadable": false, "store_id": ""},
	{"id": "news", "name": "Noticias", "xp_icon": "news", "icon": "drop", "downloadable": false, "store_id": ""},
	{"id": "games", "name": "Juegos", "xp_icon": "games", "icon": "ball", "downloadable": false, "store_id": ""},
	{"id": "health", "name": "Salud & Gym", "xp_icon": "health", "icon": "stats", "downloadable": false, "store_id": ""},
	{"id": "wallpapers", "name": "WallpaperEngine", "xp_icon": "wallpaper", "icon": "palette", "downloadable": true, "store_id": "wallpaper"},
	{"id": "antivirus", "name": "Antivirus", "xp_icon": "antivirus", "icon": "bolt", "downloadable": true, "store_id": "antivirus"},
	{"id": "videos", "name": "Media Player", "xp_icon": "media", "icon": "moon", "downloadable": true, "store_id": "media"},
	{"id": "slots", "name": "Tragaperras", "xp_icon": "slots", "icon": "star", "downloadable": true, "store_id": "slots"},
]

const STORE_APPS := [
	{
		"id": "wallpaper",
		"open_id": "wallpapers",
		"name": "WallpaperEngine",
		"publisher": "Pulse Studio",
		"size": "18 MB",
		"rating": "4.9 ★",
		"xp_icon": "wallpaper",
		"icon": "palette",
		"accent": Color("0ea5e9"),
		"desc": "Fondos animados y HD reales para personalizar tu escritorio Windows XP.",
		"country_key": "wallpapers",
	},
	{
		"id": "antivirus",
		"open_id": "antivirus",
		"name": "Pulse Antivirus",
		"publisher": "Pulse Security",
		"size": "12 MB",
		"rating": "4.8 ★",
		"xp_icon": "antivirus",
		"icon": "bolt",
		"accent": Color("dc2626"),
		"desc": "Escudo de seguridad rojo para analizar archivos y mantener tu PC protegido.",
		"country_key": "",
	},
	{
		"id": "media",
		"open_id": "videos",
		"name": "Media Player",
		"publisher": "Pulse Multimedia",
		"size": "15 MB",
		"rating": "4.7 ★",
		"xp_icon": "media",
		"icon": "moon",
		"accent": Color("7c3aed"),
		"desc": "Reproductor de música lo-fi y lista de clips del estudio.",
		"country_key": "media",
	},
	{
		"id": "slots",
		"open_id": "slots",
		"name": "Tragaperras Web",
		"publisher": "Casino XP",
		"size": "9 MB",
		"rating": "4.6 ★",
		"xp_icon": "slots",
		"icon": "star",
		"accent": Color("d97706"),
		"desc": "Minijuego clásico de 3 rodillos con temas Día y Noche dentro del navegador.",
		"country_key": "slots",
	},
]

const BROWSER_TABS := ["tienda", "autos", "celulares", "casino", "noticias", "juegos", "salud", "proveedor"]

const BROWSER_SITES := {
	"tienda": {"url": "https://tienda.xp", "title": "Tienda Pulse", "tab": "Tienda", "country_key": "shop"},
	"autos": {"url": "https://autos-pulse.xp", "title": "Pulse Autos", "tab": "Autos", "country_key": "browser"},
	"celulares": {"url": "https://celulares.xp", "title": "Pulse Mobile", "tab": "Celulares", "country_key": "shop"},
	"casino": {"url": "https://casino-xp.xp", "title": "Tragaperras Web", "tab": "Casino", "country_key": "slots"},
	"noticias": {"url": "https://noticias.xp", "title": "Noticias Pulse", "tab": "Noticias", "country_key": "news"},
	"juegos": {"url": "https://juegos.xp", "title": "Juegos Pulse", "tab": "Juegos", "country_key": "games"},
	"salud": {"url": "https://salud.xp", "title": "Salud & Gym", "tab": "Salud", "country_key": "health"},
	"proveedor": {"url": "https://proveedor-x.xp/casas-autos", "title": "Proveedor X", "tab": "Proveedor X", "country_key": "browser"},
	"seized": {"url": "https://mercado-oculto.xp/importador-rapido", "title": "Sitio incautado", "tab": "Incautado", "country_key": "browser"},
}

const NOTEPAD_BOOKMARKS := [
	{"site": "autos", "url": "https://autos-pulse.xp", "desc": "Concesionario de carros, fichas y estado de stock"},
	{"site": "celulares", "url": "https://celulares.xp", "desc": "Tienda oficial de los 3 smartphones Pulse"},
	{"site": "tienda", "url": "https://tienda.xp", "desc": "Ropa, muebles, deco y pestaña Decoración"},
	{"site": "casino", "url": "https://casino-xp.xp", "desc": "Tragaperras Web de 3 rodillos (Día / Noche)"},
	{"site": "noticias", "url": "https://noticias.xp", "desc": "Clima, moda y novedades de la casa"},
	{"site": "juegos", "url": "https://juegos.xp", "desc": "Pulse Brick, baile en sala y patio"},
	{"site": "salud", "url": "https://salud.xp", "desc": "Peso, calorías, ánimo y acceso al Gym"},
]

const AUTO_LISTINGS := [
	{"name": "Pulse GT Coupé", "price": "$48,900", "specs": "2.0T · 310 CV · 0-100 en 4.6 s · 2 plazas", "status": "soldout", "badge": "SIN STOCK", "color": Color("dc2626"), "body": "coupe"},
	{"name": "Pulse Urban EV", "price": "$29,500", "specs": "Eléctrico · 410 km autonomía · 5 plazas", "status": "soon", "badge": "Próximamente", "color": Color("0284c7"), "body": "hatch"},
	{"name": "Pulse Nomad SUV", "price": "$56,200", "specs": "AWD · Híbrido · 7 plazas · Maletero 680 L", "status": "soldout", "badge": "SIN STOCK", "color": Color("0f766e"), "body": "suv"},
	{"name": "Pulse Retro Sedán", "price": "$22,800", "specs": "1.6L · Automático · Edición 2004", "status": "soldout", "badge": "SIN STOCK", "color": Color("d97706"), "body": "sedan"},
	{"name": "Pulse Apex Roadster", "price": "$74,000", "specs": "V6 · Tracción trasera · Descapotable", "status": "soon", "badge": "Próximamente", "color": Color("7c3aed"), "body": "coupe"},
	{"name": "Pulse Cargo Van", "price": "$34,400", "specs": "Diésel · Carga 1,200 kg · Profesional", "status": "soldout", "badge": "SIN STOCK", "color": Color("475569"), "body": "suv"},
]

const PHONE_SPECS := {
	"celular_pulse": {
		"badge": "OFICIAL HUD",
		"accent": Color("0ea5e9"),
		"pro": false,
		"specs": ["Activa ComidaYa en el HUD", "Pantalla 6.1\" HD+", "Batería 4,200 mAh"],
	},
	"tel_pulse_lite": {
		"badge": "POPULAR",
		"accent": Color("10b981"),
		"pro": false,
		"specs": ["Pantalla nítida 6.4\" 90 Hz", "Batería para todo el día", "Diseño ligero y compacto"],
	},
	"tel_pulse_pro": {
		"badge": "GAMA ALTA",
		"accent": Color("7c3aed"),
		"pro": true,
		"specs": ["Cámara retrato triple", "Acabado metálico cepillado", "Carga rápida 65 W"],
	},
}

const PROVEEDOR_LISTINGS := [
	{"name": "Mansión Costa", "price": "$450,000", "desc": "7 baños, vista al mar y piscina infinita de mentira.", "status": "soldout"},
	{"name": "Casa Moderna", "price": "$185,000", "desc": "Minimalista, paneles solares y vecinos invisibles.", "status": "soldout"},
	{"name": "Deportivo Turbo", "price": "$95,000", "desc": "0 a 100 en 2.6 s. Color rojo rayo edición limitada.", "status": "soldout"},
	{"name": "Yate Privado", "price": "$720,000", "desc": "Incluye helipuerto de juguete y ancla de oro.", "status": "soldout"},
	{"name": "Cabaña del Bosque", "price": "$120,000", "desc": "Adquirida por un oso millonario con sombrero.", "status": "bought"},
	{"name": "Scooter Eléctrico", "price": "$1,200", "desc": "Última unidad vendida hace 2 minutos.", "status": "bought"},
]

const SHOP_CATS := [
	["all", "Todo"],
	["ropa", "Ropa"],
	["telefono", "Teléfonos"],
	["mueble", "Muebles"],
	["deco", "Deco"],
	["decoracion", "Decoración"],
]

const DECOR_ROOMS := {
	"bath": "Baño",
	"living": "Sala",
	"kitchen": "Cocina",
	"patio": "Patio",
	"bedroom": "Dormitorio",
}

const CAT_BADGES := {
	"ropa": ["Ropa", Color("d2578f")],
	"telefono": ["Teléfono", Color("2f7fd6")],
	"mueble": ["Mueble", Color("a5672c")],
	"deco": ["Deco", Color("2f9464")],
}

const NEWS := [
	["Clima de la semana", "Lluvia suave y tormentas breves. ¡Observa las ventanas!"],
	["Moda en casa", "Algodón suave, satén sin cuadros y bordes cosidos."],
	["Patio renovado", "Gym exterior con rack, saco y fogata cálida."],
	["Nuevo Store XP", "Ya puedes instalar WallpaperEngine, Antivirus, Media Player y Tragaperras Web."],
]

const VIDEOS := [
	["Pizza casera rápida", "12:04 · Canal Sabor"],
	["Lo-fi lluvia en la ventana", "58:20 · Estudio Pulse"],
	["Cuidar tus macetas", "08:45 · Patio Verde"],
]

const SCAN_PATHS := [
	"C:\\WINDOWS\\system32\\ntoskrnl.exe",
	"C:\\WINDOWS\\explorer.exe",
	"C:\\WINDOWS\\luna.msstyles",
	"C:\\Archivos de programa\\Pulse\\save.dat",
	"C:\\WINDOWS\\system32\\drivers\\tcpip.sys",
	"C:\\Documents and Settings\\Pulse\\Mis documentos",
	"C:\\WINDOWS\\Media\\Windows XP Startup.wav",
	"C:\\WINDOWS\\system32\\shell32.dll",
]

const SLOT_BETS := [5, 10, 25]
const SLOT_FAIR := "Solo monedas del juego: sin valor real ni compras con dinero."

var _app := ""
var _cat := "all"
var _browser_site := "proveedor"
var _browser_history: Array[String] = []
var _coins := 0
var _owned: Array[String] = []
var _owned_decor: Array[String] = []
var _placed_decor: Array[String] = []
var _installed_apps: Array[String] = []
var _wp_owned: Array[String] = ["bliss_xp"]
var _wp_active := "bliss_xp"
var _wp_tex_cache: Dictionary = {}
var _xp_icon_cache: Dictionary = {}
var _slot_tex_cache: Dictionary = {}
var _health_data: Dictionary = {}
var _country_id := "florida"
var _power_outage := false

var _screen: Control
var _outage_banner: PanelContainer
var _app_buttons: Dictionary = {}
var _app_badges: Dictionary = {}
var _bg_rect: TextureRect
var _desktop: Control
var _window: PanelContainer
var _win_title: Label
var _win_body: VBoxContainer
var _coins_lbl: Label
var _clock_lbl: Label
var _task_lbl: Label
var _task_tw: Tween

var _store_highlight := ""
var _store_installing_id := ""
var _store_tw: Tween
var _store_prog_bar: ProgressBar
var _store_prog_lbl: Label

var _av_scanning := false
var _av_scanned_files := 0
var _av_last_scan := "Sin escaneo reciente"
var _av_tw: Tween
var _av_bar: ProgressBar
var _av_status_lbl: Label
var _av_count_lbl: Label
var _av_path_lbl: Label
var _av_scan_btn: Button

var _slot_pack := "day"
var _slot_bet := 5
var _slot_spinning := false
var _slot_pending := 0  # premio de la tirada en curso: se cobra aunque se cierre la ventana
var _slot_reels: Array[int] = [0, 0, 0]
var _slot_spin_id := 0
var _slot_tw: Tween
var _slot_spins := 0
var _slot_best_win := 0
var _slot_last_msg := "Elige Día o Noche, ajusta la apuesta y tira de la palanca."
var _slot_rng := RandomNumberGenerator.new()
var _slot_reel_imgs: Array[TextureRect] = []
var _slot_reel_lbls: Array[Label] = []
var _slot_msg_lbl: Label
var _slot_stats_lbl: Label
var _slot_spin_btn: Button
var _slot_lever_btn: Button

var _reflex_score := 0
var _reflex_best := 0
var _reflex_lbl: Label
var _track_on := false
var _brick: BrickGame
var _brick_btn: Button
var _brick_lbl: Label
var _brick_best := 0


func _ready() -> void:
	_slot_rng.randomize()
	for id: String in DEFAULT_INSTALLED_APPS:
		_installed_apps.append(id)

	anchor_left = 0.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 0.50
	offset_left = 10
	offset_right = -10
	offset_top = 12
	offset_bottom = 0
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bezel := PanelContainer.new()
	bezel.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color("1f242e")
	bsb.border_color = Color("444d5e")
	bsb.set_border_width_all(6)
	bsb.set_corner_radius_all(18)
	bsb.set_content_margin_all(8)
	bezel.add_theme_stylebox_override("panel", bsb)
	add_child(bezel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	bezel.add_child(outer)

	var screen := Control.new()
	screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen.clip_contents = true
	outer.add_child(screen)
	_screen = screen

	_bg_rect = TextureRect.new()
	_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.texture = _load_wallpaper_tex(_wp_active)
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(_bg_rect)

	var desk_scroll := ScrollContainer.new()
	desk_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	desk_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	screen.add_child(desk_scroll)
	_desktop = desk_scroll

	var desk_margin := MarginContainer.new()
	desk_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desk_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desk_margin.add_theme_constant_override("margin_left", 14)
	desk_margin.add_theme_constant_override("margin_right", 14)
	desk_margin.add_theme_constant_override("margin_top", 14)
	desk_margin.add_theme_constant_override("margin_bottom", 14)
	desk_scroll.add_child(desk_margin)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	for app: Dictionary in APPS:
		var aid: String = str(app["id"])
		var btn := Button.new()
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(132, 134)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 5)

		var ic_wrap := PanelContainer.new()
		ic_wrap.custom_minimum_size = Vector2(92, 92)
		ic_wrap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic_sb := StyleBoxFlat.new()
		ic_sb.bg_color = Color(0.05, 0.14, 0.30, 0.24)
		ic_sb.border_color = Color(1.0, 1.0, 1.0, 0.36)
		ic_sb.set_border_width_all(2)
		ic_sb.set_corner_radius_all(20)
		ic_sb.set_content_margin_all(8)
		ic_wrap.add_theme_stylebox_override("panel", ic_sb)

		var ic := TextureRect.new()
		ic.texture = _load_xp_icon(str(app.get("xp_icon", "")), str(app.get("icon", "star")))
		ic.custom_minimum_size = Vector2(76, 76)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic_wrap.add_child(ic)
		vb.add_child(ic_wrap)

		var lbl := Label.new()
		lbl.text = str(app["name"])
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.clip_text = true
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.add_theme_color_override("font_color", Color.WHITE)
		lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.06, 0.18, 0.96))
		lbl.add_theme_constant_override("outline_size", 5)
		lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.88))
		lbl.add_theme_constant_override("shadow_offset_x", 0)
		lbl.add_theme_constant_override("shadow_offset_y", 2)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(lbl)

		if bool(app.get("downloadable", false)):
			var pill := Label.new()
			pill.text = "Store"
			pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			pill.add_theme_font_size_override("font_size", 12)
			pill.add_theme_color_override("font_color", Color("fef08a"))
			var psb := StyleBoxFlat.new()
			psb.bg_color = Color(0.08, 0.18, 0.36, 0.82)
			psb.border_color = Color("facc15")
			psb.set_border_width_all(1)
			psb.set_corner_radius_all(8)
			psb.content_margin_left = 7
			psb.content_margin_right = 7
			psb.content_margin_top = 0
			psb.content_margin_bottom = 0
			pill.add_theme_stylebox_override("normal", psb)
			pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_app_badges[aid] = pill
			var badge_holder := Control.new()
			badge_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
			pill.anchor_left = 1.0
			pill.anchor_right = 1.0
			pill.offset_left = -56
			pill.offset_right = -4
			pill.offset_top = 4
			pill.offset_bottom = 22
			badge_holder.add_child(pill)
			btn.add_child(badge_holder)

		btn.add_child(vb)
		btn.pressed.connect(func() -> void: _on_desktop_app_pressed(aid))
		_app_buttons[aid] = btn
		grid.add_child(btn)
	desk_margin.add_child(grid)

	# Ventana clásica biselada Windows XP Luna Blue.
	_window = PanelContainer.new()
	_window.set_anchors_preset(Control.PRESET_FULL_RECT)
	_window.offset_left = 10
	_window.offset_right = -10
	_window.offset_top = 10
	_window.offset_bottom = -10
	var wsb := StyleBoxFlat.new()
	wsb.bg_color = XP_FACE
	wsb.border_color = XP_BLUE
	wsb.set_border_width_all(4)
	wsb.corner_radius_top_left = 10
	wsb.corner_radius_top_right = 10
	_window.add_theme_stylebox_override("panel", wsb)
	var wcol := VBoxContainer.new()
	wcol.add_theme_constant_override("separation", 0)
	_window.add_child(wcol)

	var tbar := PanelContainer.new()
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = XP_BLUE
	tsb.set_content_margin_all(6)
	tsb.corner_radius_top_left = 6
	tsb.corner_radius_top_right = 6
	tbar.add_theme_stylebox_override("panel", tsb)
	var trow := HBoxContainer.new()
	_win_title = Label.new()
	_win_title.add_theme_font_size_override("font_size", 20)
	_win_title.add_theme_color_override("font_color", Color.WHITE)
	_win_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_win_title.clip_text = true
	_win_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	trow.add_child(_win_title)
	var xbtn := Button.new()
	xbtn.text = "X"
	xbtn.custom_minimum_size = Vector2(36, 32)
	xbtn.focus_mode = Control.FOCUS_NONE
	var xsb := StyleBoxFlat.new()
	xsb.bg_color = Color("d8412f")
	xsb.border_color = Color.WHITE
	xsb.set_border_width_all(2)
	xsb.set_corner_radius_all(4)
	xbtn.add_theme_stylebox_override("normal", xsb)
	xbtn.add_theme_stylebox_override("hover", xsb)
	xbtn.add_theme_color_override("font_color", Color.WHITE)
	xbtn.add_theme_font_size_override("font_size", 18)
	xbtn.pressed.connect(_close_window_to_desktop)
	trow.add_child(xbtn)
	tbar.add_child(trow)
	wcol.add_child(tbar)

	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var wm := MarginContainer.new()
	wm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wm.add_theme_constant_override("margin_left", 10)
	wm.add_theme_constant_override("margin_right", 10)
	wm.add_theme_constant_override("margin_top", 8)
	wm.add_theme_constant_override("margin_bottom", 8)
	_win_body = VBoxContainer.new()
	_win_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_win_body.add_theme_constant_override("separation", 8)
	wm.add_child(_win_body)
	sc.add_child(wm)
	wcol.add_child(sc)
	_window.visible = false
	screen.add_child(_window)

	# Aviso discreto de corte breve de energía/señal.
	_outage_banner = PanelContainer.new()
	_outage_banner.anchor_left = 0.0
	_outage_banner.anchor_right = 1.0
	_outage_banner.offset_left = 10
	_outage_banner.offset_right = -10
	_outage_banner.offset_top = 8
	_outage_banner.offset_bottom = 44
	_outage_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var obsb := StyleBoxFlat.new()
	obsb.bg_color = Color(0.18, 0.16, 0.12, 0.92)
	obsb.border_color = Color("eab308")
	obsb.set_border_width_all(2)
	obsb.set_corner_radius_all(8)
	obsb.content_margin_left = 10
	obsb.content_margin_right = 10
	obsb.content_margin_top = 4
	obsb.content_margin_bottom = 4
	_outage_banner.add_theme_stylebox_override("panel", obsb)
	var obl := Label.new()
	obl.text = "⚡ Corte breve de energía / señal"
	obl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	obl.add_theme_font_size_override("font_size", 17)
	obl.add_theme_color_override("font_color", Color("fef08a"))
	_outage_banner.add_child(obl)
	_outage_banner.visible = false
	screen.add_child(_outage_banner)

	# Barra de tareas azul Luna Blue + botón verde "Inicio" + reloj + "Salir".
	var bar := PanelContainer.new()
	var barsb := StyleBoxFlat.new()
	barsb.bg_color = XP_TASK
	barsb.set_content_margin_all(4)
	bar.add_theme_stylebox_override("panel", barsb)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	var start_b := Button.new()
	start_b.text = "Inicio"
	start_b.custom_minimum_size = Vector2(106, 42)
	start_b.focus_mode = Control.FOCUS_NONE
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = XP_GREEN
	ssb.border_color = Color("a2e68c")
	ssb.set_border_width_all(2)
	ssb.set_corner_radius_all(10)
	start_b.add_theme_stylebox_override("normal", ssb)
	start_b.add_theme_stylebox_override("hover", ssb)
	start_b.add_theme_color_override("font_color", Color.WHITE)
	start_b.add_theme_font_size_override("font_size", 21)
	start_b.pressed.connect(_close_window_to_desktop)
	brow.add_child(start_b)

	var mid := Label.new()
	mid.text = TASK_IDLE
	mid.clip_text = true
	mid.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_task_lbl = mid
	mid.add_theme_font_size_override("font_size", 18)
	mid.add_theme_color_override("font_color", Color("dce9ff"))
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	brow.add_child(mid)

	var tray := PanelContainer.new()
	var trsb := StyleBoxFlat.new()
	trsb.bg_color = Color("1184e8")
	trsb.set_content_margin_all(6)
	trsb.set_corner_radius_all(4)
	tray.add_theme_stylebox_override("panel", trsb)
	var trow2 := HBoxContainer.new()
	trow2.add_theme_constant_override("separation", 10)
	_coins_lbl = Label.new()
	_coins_lbl.add_theme_font_size_override("font_size", 18)
	_coins_lbl.add_theme_color_override("font_color", Color("ffe66d"))
	trow2.add_child(_coins_lbl)
	_clock_lbl = Label.new()
	_clock_lbl.add_theme_font_size_override("font_size", 18)
	_clock_lbl.add_theme_color_override("font_color", Color.WHITE)
	trow2.add_child(_clock_lbl)
	tray.add_child(trow2)
	brow.add_child(tray)

	var off := Button.new()
	off.text = "Salir"
	off.custom_minimum_size = Vector2(78, 40)
	off.focus_mode = Control.FOCUS_NONE
	var osb := StyleBoxFlat.new()
	osb.bg_color = Color("d8412f")
	osb.set_corner_radius_all(6)
	off.add_theme_stylebox_override("normal", osb)
	off.add_theme_stylebox_override("hover", osb)
	off.add_theme_color_override("font_color", Color.WHITE)
	off.add_theme_font_size_override("font_size", 18)
	off.pressed.connect(func() -> void:
		stop_track()
		stop_games()
		closed.emit())
	brow.add_child(off)
	bar.add_child(brow)
	outer.add_child(bar)

	_refresh_desktop_apps()
	visible = false


func open(coins: int, owned: Array, wp_owned: Array = ["bliss_xp"], wp_active := "bliss_xp", health_data: Dictionary = {}, state: Dictionary = {}) -> void:
	_coins = coins
	_owned.clear()
	for x in owned:
		_owned.append(str(x))
	if not health_data.is_empty():
		_health_data = health_data.duplicate(true)
	if state.has("owned_decor") or state.has("placed_decor"):
		var raw_od: Variant = state.get("owned_decor", [])
		var raw_pd: Variant = state.get("placed_decor", [])
		_sync_decor_state(raw_od if raw_od is Array else [], raw_pd if raw_pd is Array else [])
	if state.has("installed_apps"):
		var raw_ia: Variant = state.get("installed_apps", [])
		_sync_installed_apps(raw_ia if raw_ia is Array else DEFAULT_INSTALLED_APPS)
	else:
		_sync_installed_apps(DEFAULT_INSTALLED_APPS)
	_sync_wallpapers_state(wp_owned, wp_active)
	stop_games()
	_app = ""
	_browser_history.clear()
	_store_highlight = ""
	_window.visible = false
	_desktop.visible = true
	_refresh_desktop_apps()
	_refresh_tray()
	_task_reset()
	visible = true
	Sfx.play("xp_startup", -3.0)


func set_country(country_id: String) -> void:
	_country_id = CountriesConfig.normalize_id(country_id)
	stop_games()
	_refresh_desktop_apps()
	if visible and _app != "":
		_fill_app()


func set_power_outage(on: bool) -> void:
	_power_outage = on
	if _outage_banner != null:
		_outage_banner.visible = on
	if _screen != null:
		_screen.modulate = Color(0.76, 0.78, 0.84) if on else Color.WHITE


func set_installed_apps(installed_apps: Array) -> void:
	_sync_installed_apps(installed_apps)
	_refresh_desktop_apps()
	if visible and _app == "store":
		_fill_app()


static func _canonical_store_id(aid: String) -> String:
	match aid:
		"wallpapers", "wallpaper":
			return "wallpaper"
		"videos", "media":
			return "media"
		"antivirus":
			return "antivirus"
		"slots", "casino":
			return "slots"
		_:
			return aid


static func _app_country_key(aid: String) -> String:
	match aid:
		"store", "antivirus":
			return ""
		"notepad", "leisure":
			return "notes"
		"wallpaper", "wallpapers":
			return "wallpapers"
		"videos", "media":
			return "media"
		"autos", "proveedor", "seized":
			return "browser"
		"celulares", "tienda":
			return "shop"
		"casino", "slots":
			return "slots"
		"noticias":
			return "news"
		"juegos":
			return "games"
		"salud":
			return "health"
		_:
			return aid


func _country_allows(key: String) -> bool:
	if key == "":
		return true
	return CountriesConfig.app_enabled(_country_id, key)


func _is_app_installed(aid: String) -> bool:
	var cid: String = _canonical_store_id(aid)
	for x: String in _installed_apps:
		if x == aid or _canonical_store_id(x) == cid:
			return true
	return false


func _sync_installed_apps(raw_apps: Array) -> void:
	_installed_apps.clear()
	for d in DEFAULT_INSTALLED_APPS:
		var did: String = str(d)
		if did not in _installed_apps:
			_installed_apps.append(did)
	for x in raw_apps:
		var sid: String = _canonical_store_id(str(x))
		if sid != "" and sid not in _installed_apps:
			_installed_apps.append(sid)


func _refresh_desktop_apps() -> void:
	for aid_v: Variant in _app_buttons.keys():
		var aid: String = str(aid_v)
		var btn: Button = _app_buttons[aid]
		if btn == null or not is_instance_valid(btn):
			continue
		var allowed: bool = _country_allows(_app_country_key(aid))
		var installed: bool = _is_app_installed(aid)
		if not allowed:
			btn.modulate.a = 0.42
		elif not installed:
			btn.modulate.a = 0.78
		else:
			btn.modulate.a = 1.0
		if _app_badges.has(aid):
			var pill: Label = _app_badges[aid]
			if pill != null and is_instance_valid(pill):
				pill.visible = allowed and not installed


func set_health_data(data: Dictionary) -> void:
	_health_data = data.duplicate(true)
	if visible and (_app == "health" or (_app == "browser" and _browser_site == "salud")):
		_fill_app()


func set_wallpapers_state(wp_owned: Array, wp_active: String) -> void:
	_sync_wallpapers_state(wp_owned, wp_active)
	if visible and _app == "wallpapers":
		_fill_app()


func set_decor_state(owned_decor: Array, placed_decor: Array) -> void:
	_sync_decor_state(owned_decor, placed_decor)
	if visible and (_app == "shop" or (_app == "browser" and _browser_site == "tienda")) and _cat == "decoracion":
		_fill_app()


func _sync_decor_state(owned_decor: Array, placed_decor: Array) -> void:
	_owned_decor.clear()
	for d in owned_decor:
		var did: String = str(d)
		if did != "" and did not in _owned_decor:
			_owned_decor.append(did)
	_placed_decor.clear()
	for p in placed_decor:
		var pid: String = str(p)
		if pid != "" and pid not in _placed_decor:
			_placed_decor.append(pid)


func _sync_wallpapers_state(wp_owned: Array, wp_active: String) -> void:
	_wp_owned.clear()
	for w in wp_owned:
		var wid: String = str(w)
		if wid not in _wp_owned:
			_wp_owned.append(wid)
	if "bliss_xp" not in _wp_owned:
		_wp_owned.append("bliss_xp")
	_wp_active = wp_active if wp_active != "" else "bliss_xp"
	if _bg_rect:
		_bg_rect.texture = _load_wallpaper_tex(_wp_active)


func _load_xp_icon(xp_name: String, fallback_svg: String) -> Texture2D:
	var cache_key: String = xp_name if xp_name != "" else ("svg:" + fallback_svg)
	if _xp_icon_cache.has(cache_key):
		return _xp_icon_cache[cache_key] as Texture2D
	var tex: Texture2D = null
	if xp_name != "":
		var path: String = "res://assets/ui/xp_icons/%s.png" % xp_name
		if ResourceLoader.exists(path):
			tex = load(path) as Texture2D
		if tex == null and FileAccess.file_exists(path):
			var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
			if not bytes.is_empty():
				var img := Image.new()
				if img.load_png_from_buffer(bytes) == OK:
					tex = ImageTexture.create_from_image(img)
	if tex == null and fallback_svg != "":
		var svg_path: String = "res://ui/icons/%s.svg" % fallback_svg
		if ResourceLoader.exists(svg_path):
			tex = Catalog.icon(fallback_svg)
	if tex == null:
		tex = Catalog.icon("star")
	if tex != null:
		_xp_icon_cache[cache_key] = tex
	return tex


func _load_slot_tex(sym_id: String) -> Texture2D:
	if _slot_tex_cache.has(sym_id):
		return _slot_tex_cache[sym_id] as Texture2D
	var tex: Texture2D = null
	var path := ""
	match sym_id:
		"7":
			path = "res://assets/ui/slots/sym_7.png"
		"cherry":
			path = "res://assets/ui/slots/sym_cherry.png"
		"bell":
			path = "res://assets/ui/slots/sym_bell.png"
		"bar":
			path = "res://assets/ui/slots/sym_bar.png"
		"panty":
			tex = Catalog.icon("underwear")
		"moon":
			tex = Catalog.icon("moon")
	if tex == null and path != "":
		if ResourceLoader.exists(path):
			tex = load(path) as Texture2D
		if tex == null and FileAccess.file_exists(path):
			var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
			if not bytes.is_empty():
				var img := Image.new()
				if img.load_png_from_buffer(bytes) == OK:
					tex = ImageTexture.create_from_image(img)
	if tex == null:
		tex = Catalog.icon("star")
	if tex != null:
		_slot_tex_cache[sym_id] = tex
	return tex


func _load_wallpaper_tex(wp_id: String) -> Texture2D:
	if _wp_tex_cache.has(wp_id):
		return _wp_tex_cache[wp_id] as Texture2D
	var wp: Dictionary = Catalog.wallpaper(wp_id)
	var path: String = str(wp.get("file", "res://assets/wallpapers/bliss_xp.jpg"))
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null and FileAccess.file_exists(path):
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var img := Image.new()
			var ext: String = path.get_extension().to_lower()
			var err: int = ERR_FILE_UNRECOGNIZED
			if ext == "jpg" or ext == "jpeg":
				err = img.load_jpg_from_buffer(bytes)
			elif ext == "png":
				err = img.load_png_from_buffer(bytes)
			elif ext == "webp":
				err = img.load_webp_from_buffer(bytes)
			if err != OK:
				err = img.load_jpg_from_buffer(bytes)
			if err != OK:
				err = img.load_png_from_buffer(bytes)
			if err == OK:
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_wp_tex_cache[wp_id] = tex
	return tex


func stop_games() -> void:
	_stop_brick()
	_stop_slot_spin()
	_stop_antivirus_scan()
	_stop_store_install()


func stop_track() -> void:
	if _track_on:
		_track_on = false
		Sfx.set_loop("dance_beat", false)


func _stop_slot_spin() -> void:
	_slot_spin_id += 1
	_slot_spinning = false
	if _slot_tw != null:
		_slot_tw.kill()
		_slot_tw = null
	if _slot_pending > 0:
		var prize: int = _slot_pending
		_slot_pending = 0
		slot_result.emit(prize, "Premio de la última tirada: +$%d" % prize)


func _stop_antivirus_scan() -> void:
	_av_scanning = false
	if _av_tw != null:
		_av_tw.kill()
		_av_tw = null


func _stop_store_install() -> void:
	_store_installing_id = ""
	if _store_tw != null:
		_store_tw.kill()
		_store_tw = null


func _close_window_to_desktop() -> void:
	stop_games()
	_app = ""
	_store_highlight = ""
	_window.visible = false
	_desktop.visible = true
	_refresh_desktop_apps()


func update_wallet(coins: int, owned: Array) -> void:
	_coins = coins
	_owned.clear()
	for x in owned:
		_owned.append(str(x))
	_refresh_tray()
	if not visible:
		return
	if _app == "shop" or (_app == "browser" and _browser_site in ["tienda", "celulares"]):
		_fill_app()


func select_tab(tab: String) -> void:
	_open_app(tab)


func _refresh_tray() -> void:
	if _coins_lbl:
		_coins_lbl.text = "$%d" % _coins
	if _clock_lbl:
		var t: Dictionary = Time.get_time_dict_from_system()
		_clock_lbl.text = "%02d:%02d" % [int(t["hour"]), int(t["minute"])]


func _pay(amount: int, msg: String) -> void:
	# El aviso va antes: quien cobra puede precisarlo con la cantidad real del país.
	_task_notice(msg)
	earned_coins.emit(amount, msg)


## Mensaje breve en la barra de tareas (en la PC no se ve el HUD de la casa).
func notice(msg: String) -> void:
	_task_notice(msg)


func _task_notice(msg: String) -> void:
	if _task_tw != null:
		_task_tw.kill()
	if _task_lbl == null:
		return
	_task_lbl.text = msg
	_task_lbl.add_theme_color_override("font_color", Color("ffe66d"))
	_task_tw = create_tween()
	for _i in 2:
		_task_tw.tween_property(_task_lbl, "modulate:a", 0.45, 0.12)
		_task_tw.tween_property(_task_lbl, "modulate:a", 1.0, 0.12)
	_task_tw.tween_interval(2.4)
	_task_tw.tween_callback(_task_reset)


func _task_reset() -> void:
	if _task_tw != null:
		_task_tw.kill()
	if _task_lbl == null:
		return
	_task_lbl.text = TASK_IDLE
	_task_lbl.modulate.a = 1.0
	_task_lbl.add_theme_color_override("font_color", Color("dce9ff"))


func _on_desktop_app_pressed(aid: String) -> void:
	stop_games()
	if _country_allows(_app_country_key(aid)) and not _is_app_installed(aid):
		_app = "not_installed"
		_store_highlight = _canonical_store_id(aid)
		_desktop.visible = false
		_window.visible = true
		_fill_not_installed(aid)
		return
	_open_app(aid)


func _open_app(aid: String) -> void:
	stop_games()
	var target: String = aid
	if target == "wallpaper":
		target = "wallpapers"
	elif target == "media":
		target = "videos"
	elif target == "leisure":
		target = "notepad"
	elif target == "autos":
		_browser_site = "autos"
		target = "browser"
	elif target == "phones" or target == "celulares":
		_browser_site = "celulares"
		target = "browser"
	elif target == "casino":
		_browser_site = "casino"
		target = "slots"
	elif target == "tienda":
		_browser_site = "tienda"
		target = "shop"

	match target:
		"shop":
			_browser_site = "tienda"
		"news":
			_browser_site = "noticias"
		"games":
			_browser_site = "juegos"
		"health":
			_browser_site = "salud"
		"slots":
			_browser_site = "casino"

	_app = target
	_desktop.visible = false
	_window.visible = true
	_fill_app()


func _open_browser_site(site_id: String, record_history := true) -> void:
	if not BROWSER_SITES.has(site_id):
		return
	stop_games()
	if record_history and _browser_site != "" and _browser_site != site_id:
		_browser_history.append(_browser_site)
		if _browser_history.size() > 20:
			_browser_history.pop_front()
	_browser_site = site_id
	_app = "browser"
	_desktop.visible = false
	_window.visible = true
	_fill_app()


func _browser_go_back() -> void:
	if _browser_history.is_empty():
		_close_window_to_desktop()
		return
	var prev: String = _browser_history.pop_back()
	_open_browser_site(prev, false)


func _fill_app() -> void:
	UiKit.clear(_win_body)
	_refresh_tray()
	var app_name: String = _app
	for app: Dictionary in APPS:
		if str(app["id"]) == _app:
			app_name = str(app["name"])
			break
	if _app == "browser" and BROWSER_SITES.has(_browser_site):
		var sinfo: Dictionary = BROWSER_SITES[_browser_site]
		_win_title.text = "%s - Internet XP" % str(sinfo["title"])
	else:
		_win_title.text = "%s - Windows XP" % app_name

	if _app == "not_installed":
		_fill_not_installed(_store_highlight)
		return

	if not _country_allows(_app_country_key(_app)):
		_fill_unavailable(app_name)
		return

	match _app:
		"store":
			_fill_store()
		"antivirus":
			_fill_antivirus()
		"notepad":
			_fill_notepad()
		"wallpapers":
			_fill_wallpapers()
		"videos":
			_fill_media_player()
		"shop":
			_render_browser_page("tienda")
		"news":
			_render_browser_page("noticias")
		"games":
			_render_browser_page("juegos")
		"health":
			_render_browser_page("salud")
		"slots":
			_render_browser_page("casino")
		"browser":
			_render_browser_page(_browser_site)
		_:
			_fill_notepad()


func _fill_not_installed(aid: String) -> void:
	UiKit.clear(_win_body)
	_refresh_tray()
	var store_id: String = _canonical_store_id(aid)
	var meta: Dictionary = _find_store_meta(store_id)
	var aname: String = str(meta.get("name", aid.capitalize()))
	var adesc: String = str(meta.get("desc", "Esta aplicación opcional se instala desde Pulse Store."))
	_win_title.text = "%s - No instalado" % aname

	var box := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color.WHITE
	bsb.border_color = XP_BLUE_LIGHT
	bsb.set_border_width_all(2)
	bsb.set_corner_radius_all(10)
	bsb.set_content_margin_all(16)
	box.add_theme_stylebox_override("panel", bsb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER

	var ic := TextureRect.new()
	ic.texture = _load_xp_icon(str(meta.get("xp_icon", "store")), str(meta.get("icon", "star")))
	ic.custom_minimum_size = Vector2(76, 76)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(ic)

	var t := Label.new()
	t.text = "%s aún no está instalada" % aname
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 22)
	t.add_theme_color_override("font_color", Color("0f172a"))
	vb.add_child(t)

	var d := Label.new()
	d.text = adesc + "\n\nPuedes descargarla gratis en un segundo desde Pulse Store."
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.add_theme_font_size_override("font_size", 16)
	d.add_theme_color_override("font_color", Color("475569"))
	vb.add_child(d)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var go_btn := UiKit.chip("Ir a Store →", true, func() -> void:
		_store_highlight = store_id
		_open_app("store"), XP_BLUE)
	go_btn.add_theme_font_size_override("font_size", 18)
	var back_btn := UiKit.chip("Volver", false, _close_window_to_desktop)
	back_btn.add_theme_font_size_override("font_size", 18)
	row.add_child(go_btn)
	row.add_child(back_btn)
	vb.add_child(row)

	box.add_child(vb)
	_win_body.add_child(box)


func _find_store_meta(store_id: String) -> Dictionary:
	for entry: Dictionary in STORE_APPS:
		if str(entry["id"]) == store_id:
			return entry
	return {}


func _fill_unavailable(app_name: String) -> void:
	var cdata: Dictionary = CountriesConfig.get_country(_country_id)
	var cname: String = str(cdata.get("name", "esta zona"))
	var box := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color("f8fafc")
	bsb.border_color = Color("94a3b8")
	bsb.set_border_width_all(2)
	bsb.set_corner_radius_all(8)
	bsb.set_content_margin_all(16)
	box.add_theme_stylebox_override("panel", bsb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	var t := Label.new()
	t.text = "No disponible en esta zona"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 22)
	t.add_theme_color_override("font_color", Color("1e293b"))
	vb.add_child(t)
	var d := Label.new()
	d.text = "%s no tiene servicio activo en %s.\nPuedes seguir utilizando las funciones locales disponibles en tu equipo." % [app_name, cname]
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.add_theme_font_size_override("font_size", 17)
	d.add_theme_color_override("font_color", Color("475569"))
	vb.add_child(d)
	var back_b := UiKit.chip("← Volver al escritorio", true, _close_window_to_desktop, XP_BLUE)
	back_b.add_theme_font_size_override("font_size", 17)
	vb.add_child(back_b)
	box.add_child(vb)
	_win_body.add_child(box)


# --- Pulse Store (Microsoft Store-styled app installer) -------------------------------

func _fill_store() -> void:
	_store_prog_bar = null
	_store_prog_lbl = null

	var head := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color("0f172a")
	hsb.border_color = Color("38bdf8")
	hsb.set_border_width_all(2)
	hsb.set_corner_radius_all(10)
	hsb.set_content_margin_all(12)
	head.add_theme_stylebox_override("panel", hsb)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 12)
	var h_ic := TextureRect.new()
	h_ic.texture = _load_xp_icon("store", "star")
	h_ic.custom_minimum_size = Vector2(54, 54)
	h_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	h_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hrow.add_child(h_ic)
	var hvb := VBoxContainer.new()
	hvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ht := Label.new()
	ht.text = "Pulse Store · Apps Oficiales"
	ht.add_theme_font_size_override("font_size", 22)
	ht.add_theme_color_override("font_color", Color.WHITE)
	hvb.add_child(ht)
	var hs := Label.new()
	hs.text = "Descarga complementos gratuitos e intégralos al instante en tu escritorio XP."
	hs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hs.add_theme_font_size_override("font_size", 14)
	hs.add_theme_color_override("font_color", Color("bae6fd"))
	hvb.add_child(hs)
	hrow.add_child(hvb)
	head.add_child(hrow)
	_win_body.add_child(head)

	var gr := UiKit.grid(2)
	for entry: Dictionary in STORE_APPS:
		var sid: String = str(entry["id"])
		var open_id: String = str(entry["open_id"])
		var sname: String = str(entry["name"])
		var accent: Color = entry["accent"]
		var ckey: String = str(entry["country_key"])
		var allowed: bool = _country_allows(ckey)
		var installed: bool = _is_app_installed(sid)
		var installing: bool = (_store_installing_id == sid)
		var highlighted: bool = (_store_highlight == sid)

		var card := PanelContainer.new()
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color("f0f9ff") if highlighted else (Color("f0fdf4") if installed else Color.WHITE)
		csb.border_color = XP_BLUE if highlighted else (Color("4ade80") if installed else Color("cbd5e1"))
		csb.set_border_width_all(3 if highlighted else 2)
		csb.border_width_top = 5
		csb.set_corner_radius_all(10)
		csb.set_content_margin_all(10)
		card.add_theme_stylebox_override("panel", csb)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)

		var top_r := HBoxContainer.new()
		top_r.add_theme_constant_override("separation", 10)
		var ic := TextureRect.new()
		ic.texture = _load_xp_icon(str(entry["xp_icon"]), str(entry["icon"]))
		ic.custom_minimum_size = Vector2(56, 56)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		top_r.add_child(ic)

		var meta_vb := VBoxContainer.new()
		meta_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var nm := Label.new()
		nm.text = sname
		nm.add_theme_font_size_override("font_size", 19)
		nm.add_theme_color_override("font_color", Color("0f172a"))
		meta_vb.add_child(nm)
		var pub := Label.new()
		pub.text = "%s · %s · %s" % [str(entry["publisher"]), str(entry["size"]), str(entry["rating"])]
		pub.add_theme_font_size_override("font_size", 12)
		pub.add_theme_color_override("font_color", Color("64748b"))
		meta_vb.add_child(pub)
		meta_vb.add_child(_cat_badge("INSTALADA" if installed else ("GRATIS" if allowed else "NO DISPONIBLE"), XP_GREEN if installed else (accent if allowed else Color("64748b"))))
		top_r.add_child(meta_vb)
		vb.add_child(top_r)

		var desc := Label.new()
		desc.text = str(entry["desc"])
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 14)
		desc.add_theme_color_override("font_color", Color("334155"))
		vb.add_child(desc)

		if installing:
			var pl := Label.new()
			pl.text = "Descargando... 0%"
			pl.add_theme_font_size_override("font_size", 13)
			pl.add_theme_color_override("font_color", XP_BLUE)
			_store_prog_lbl = pl
			vb.add_child(pl)
			var pb := _styled_bar(0.0, accent)
			pb.custom_minimum_size.y = 14
			_store_prog_bar = pb
			vb.add_child(pb)
		else:
			var btn_txt: String = "Abrir" if installed else ("No disponible" if not allowed else "Instalar")
			var btn_col: Color = XP_GREEN if installed else (accent if allowed else Color("94a3b8"))
			var act_btn := UiKit.chip(btn_txt, allowed and (installed or _store_installing_id == ""), func() -> void:
				if not allowed:
					return
				if installed:
					Sfx.play("click_soft")
					_open_app(open_id)
				else:
					_start_store_install(sid, sname), btn_col)
			act_btn.disabled = (not allowed) or (_store_installing_id != "" and not installed)
			act_btn.add_theme_font_size_override("font_size", 17)
			if act_btn.disabled:
				act_btn.add_theme_stylebox_override("disabled", act_btn.get_theme_stylebox("normal"))
				act_btn.add_theme_color_override("font_disabled_color", Color(UiKit.INK, 0.55))
			vb.add_child(act_btn)

		card.add_child(vb)
		gr.add_child(card)
	_win_body.add_child(gr)


func _start_store_install(store_id: String, sname: String) -> void:
	if _store_installing_id != "" or _is_app_installed(store_id) or not _country_allows(_app_country_key(store_id)):
		return
	Sfx.play("click_soft")
	_store_installing_id = store_id
	_store_highlight = store_id
	_fill_app()
	if _store_tw != null:
		_store_tw.kill()
	_store_tw = create_tween()
	var step_cb := func(val: float) -> void:
		if _store_prog_bar != null and is_instance_valid(_store_prog_bar):
			_store_prog_bar.value = val
		if _store_prog_lbl != null and is_instance_valid(_store_prog_lbl):
			_store_prog_lbl.text = "Descargando... %d%%" % roundi(val * 100.0)
	var done_cb := func() -> void:
		_store_installing_id = ""
		if store_id not in _installed_apps:
			_installed_apps.append(store_id)
		_refresh_desktop_apps()
		app_installed.emit(store_id)
		Sfx.play("coin", -3.0, 1.15)
		_task_notice("✓ %s instalada" % sname)
		if visible and _app == "store":
			_fill_app()
	_store_tw.tween_method(step_cb, 0.0, 1.0, 0.62)
	_store_tw.tween_callback(done_cb)


# --- Pulse Antivirus (McAfee-inspired red shield scanner) -----------------------------

func _fill_antivirus() -> void:
	_av_bar = null
	_av_status_lbl = null
	_av_count_lbl = null
	_av_path_lbl = null
	_av_scan_btn = null

	var head := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color("7f1d1d")
	hsb.border_color = Color("ef4444")
	hsb.set_border_width_all(3)
	hsb.set_corner_radius_all(10)
	hsb.set_content_margin_all(12)
	head.add_theme_stylebox_override("panel", hsb)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 12)
	var sh := TextureRect.new()
	sh.texture = _load_xp_icon("antivirus", "bolt")
	sh.custom_minimum_size = Vector2(68, 68)
	sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sh.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hrow.add_child(sh)
	var hvb := VBoxContainer.new()
	hvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ht := Label.new()
	ht.text = "Pulse Antivirus · Escudo Total"
	ht.add_theme_font_size_override("font_size", 22)
	ht.add_theme_color_override("font_color", Color.WHITE)
	hvb.add_child(ht)
	var hs := Label.new()
	hs.text = "Protección en tiempo real · Windows XP"
	hs.add_theme_font_size_override("font_size", 15)
	hs.add_theme_color_override("font_color", Color("fecaca"))
	hvb.add_child(hs)
	hrow.add_child(hvb)
	head.add_child(hrow)
	_win_body.add_child(head)

	var panel := PanelContainer.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color.WHITE if _av_scanning else Color("f0fdf4")
	psb.border_color = Color("ef4444") if _av_scanning else Color("16a34a")
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(10)
	psb.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", psb)
	var pvb := VBoxContainer.new()
	pvb.add_theme_constant_override("separation", 8)

	var st := Label.new()
	st.text = "Analizando el sistema..." if _av_scanning else "0 amenazas · Sistema protegido"
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	st.add_theme_font_size_override("font_size", 21)
	st.add_theme_color_override("font_color", Color("b91c1c") if _av_scanning else Color("15803d"))
	_av_status_lbl = st
	pvb.add_child(st)

	var cnt := Label.new()
	cnt.text = "%d archivos analizados · %s" % [_av_scanned_files, _av_last_scan]
	cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cnt.add_theme_font_size_override("font_size", 15)
	cnt.add_theme_color_override("font_color", Color("334155"))
	_av_count_lbl = cnt
	pvb.add_child(cnt)

	var bar := _styled_bar(1.0 if (not _av_scanning and _av_scanned_files > 0) else 0.0, Color("dc2626") if _av_scanning else Color("16a34a"))
	bar.custom_minimum_size.y = 18
	_av_bar = bar
	pvb.add_child(bar)

	var pth := Label.new()
	pth.text = "Listo para ejecutar análisis rápido."
	pth.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pth.clip_text = true
	pth.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	pth.add_theme_font_size_override("font_size", 13)
	pth.add_theme_color_override("font_color", Color("64748b"))
	_av_path_lbl = pth
	pvb.add_child(pth)

	var btn := UiKit.chip("Escaneando..." if _av_scanning else "Escanear PC", not _av_scanning, _start_antivirus_scan, Color("dc2626"))
	btn.disabled = _av_scanning
	btn.add_theme_font_size_override("font_size", 19)
	_av_scan_btn = btn
	pvb.add_child(btn)

	panel.add_child(pvb)
	_win_body.add_child(panel)

	var grid := UiKit.grid(3)
	grid.add_child(_health_kpi("PROTECCIÓN", "ACTIVA", "Escudo web", Color("16a34a")))
	grid.add_child(_health_kpi("AMENAZAS", "0", "Cuarentena vacía", Color("dc2626")))
	grid.add_child(_health_kpi("DEFINICIONES", "v0.18", "Actualizadas", Color("2563eb")))
	_win_body.add_child(grid)


func _start_antivirus_scan() -> void:
	if _av_scanning:
		return
	Sfx.play("click_soft")
	_av_scanning = true
	_av_scanned_files = 0
	if _av_scan_btn != null and is_instance_valid(_av_scan_btn):
		_av_scan_btn.disabled = true
		_av_scan_btn.text = "Escaneando..."
	if _av_status_lbl != null and is_instance_valid(_av_status_lbl):
		_av_status_lbl.text = "Analizando el sistema..."
		_av_status_lbl.add_theme_color_override("font_color", Color("b91c1c"))
	if _av_tw != null:
		_av_tw.kill()
	_av_tw = create_tween()
	var total_files := 1428
	var av_step_cb := func(val: float) -> void:
		_av_scanned_files = roundi(val * float(total_files))
		if _av_bar != null and is_instance_valid(_av_bar):
			_av_bar.value = val
		if _av_count_lbl != null and is_instance_valid(_av_count_lbl):
			_av_count_lbl.text = "%d archivos analizados · %d%%" % [_av_scanned_files, roundi(val * 100.0)]
		if _av_path_lbl != null and is_instance_valid(_av_path_lbl):
			var pidx: int = clampi(int(floor(val * float(SCAN_PATHS.size()))), 0, SCAN_PATHS.size() - 1)
			_av_path_lbl.text = str(SCAN_PATHS[pidx])
	var av_done_cb := func() -> void:
		_av_scanning = false
		_av_scanned_files = total_files
		var t: Dictionary = Time.get_time_dict_from_system()
		_av_last_scan = "Último escaneo %02d:%02d" % [int(t["hour"]), int(t["minute"])]
		Sfx.play("click_soft", -1.0, 1.25)
		_task_notice("Antivirus: 0 amenazas · Sistema protegido")
		if visible and _app == "antivirus":
			_fill_app()
	_av_tw.tween_method(av_step_cb, 0.0, 1.0, 1.35)
	_av_tw.tween_callback(av_done_cb)


# --- Notepad Bookmark Hub -------------------------------------------------------------

func _fill_notepad() -> void:
	var menu := PanelContainer.new()
	var msb := StyleBoxFlat.new()
	msb.bg_color = Color("f1efe2")
	msb.border_color = Color("d4d0c8")
	msb.set_border_width_all(1)
	msb.content_margin_left = 10
	msb.content_margin_right = 10
	msb.content_margin_top = 4
	msb.content_margin_bottom = 4
	menu.add_theme_stylebox_override("panel", msb)
	var ml := Label.new()
	ml.text = "Archivo   Edición   Formato   Ver   Ayuda   ·   favoritos.txt"
	ml.add_theme_font_size_override("font_size", 14)
	ml.add_theme_color_override("font_color", Color("334155"))
	menu.add_child(ml)
	_win_body.add_child(menu)

	var sheet := PanelContainer.new()
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color.WHITE
	ssb.border_color = Color("7f9db9")
	ssb.set_border_width_all(2)
	ssb.set_content_margin_all(12)
	sheet.add_theme_stylebox_override("panel", ssb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)

	var intro := Label.new()
	intro.text = "=== MARCADORES DE INTERNET XP ===\nToca cualquier enlace para abrirlo en el navegador:"
	intro.add_theme_font_size_override("font_size", 16)
	intro.add_theme_color_override("font_color", Color("1e293b"))
	vb.add_child(intro)

	for bm: Dictionary in NOTEPAD_BOOKMARKS:
		var site_id: String = str(bm["site"])
		var url: String = str(bm["url"])
		var desc_txt: String = str(bm["desc"])

		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 1)

		var link_btn := Button.new()
		link_btn.text = url
		link_btn.flat = true
		link_btn.focus_mode = Control.FOCUS_NONE
		link_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		link_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		link_btn.custom_minimum_size.y = 34
		link_btn.add_theme_font_size_override("font_size", 18)
		var l_norm := StyleBoxFlat.new()
		l_norm.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		l_norm.border_color = Color("0033cc")
		l_norm.border_width_bottom = 2
		l_norm.content_margin_left = 2
		l_norm.content_margin_right = 2
		l_norm.content_margin_top = 2
		l_norm.content_margin_bottom = 1
		var l_hov := l_norm.duplicate() as StyleBoxFlat
		l_hov.bg_color = Color("eff6ff")
		l_hov.border_color = Color("1d4ed8")
		link_btn.add_theme_stylebox_override("normal", l_norm)
		link_btn.add_theme_stylebox_override("hover", l_hov)
		link_btn.add_theme_stylebox_override("pressed", l_hov)
		link_btn.add_theme_color_override("font_color", Color("0033cc"))
		link_btn.add_theme_color_override("font_hover_color", Color("1d4ed8"))
		link_btn.add_theme_color_override("font_pressed_color", Color("1e3a8a"))
		link_btn.pressed.connect(func() -> void:
			Sfx.play("click_soft")
			_open_browser_site(site_id))
		row.add_child(link_btn)

		var dl := Label.new()
		dl.text = "   " + desc_txt
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.add_theme_font_size_override("font_size", 13)
		dl.add_theme_color_override("font_color", Color("64748b"))
		row.add_child(dl)
		vb.add_child(row)

	var tip := Label.new()
	tip.text = "\nTip: También puedes abrir la PC o la TV tocándolas directamente en la Sala."
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_font_size_override("font_size", 14)
	tip.add_theme_color_override("font_color", Color("475569"))
	vb.add_child(tip)

	sheet.add_child(vb)
	_win_body.add_child(sheet)


# --- Media Player ---------------------------------------------------------------------

func _fill_media_player() -> void:
	var head := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color("3b0764")
	hsb.border_color = Color("c084fc")
	hsb.set_border_width_all(2)
	hsb.set_corner_radius_all(10)
	hsb.set_content_margin_all(10)
	head.add_theme_stylebox_override("panel", hsb)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	var ic := TextureRect.new()
	ic.texture = _load_xp_icon("media", "moon")
	ic.custom_minimum_size = Vector2(52, 52)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hrow.add_child(ic)
	var hvb := VBoxContainer.new()
	hvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ht := Label.new()
	ht.text = "Media Player · Lo-fi & Clips"
	ht.add_theme_font_size_override("font_size", 21)
	ht.add_theme_color_override("font_color", Color.WHITE)
	hvb.add_child(ht)
	var hs := Label.new()
	hs.text = "Reproduciendo pista ambiental..." if _track_on else "Pista Lo-fi de la sala · pulsa para escucharla."
	hs.add_theme_font_size_override("font_size", 14)
	hs.add_theme_color_override("font_color", Color("e9d5ff"))
	hvb.add_child(hs)
	hrow.add_child(hvb)
	head.add_child(hrow)
	_win_body.add_child(head)

	var track_btn := UiKit.chip("Parar pista" if _track_on else "Escuchar pista", _track_on, func() -> void:
		_track_on = not _track_on
		Sfx.set_loop("dance_beat", _track_on, -6.0)
		_fill_app(), Color("e070a8"))
	track_btn.add_theme_font_size_override("font_size", 18)
	_win_body.add_child(track_btn)
	for v: Array in VIDEOS:
		_add_card(str(v[0]), str(v[1]))


# --- Unified Web Browser (Internet XP) ------------------------------------------------

func _render_browser_page(site_id: String) -> void:
	var target: String = site_id if BROWSER_SITES.has(site_id) else "proveedor"
	var sinfo: Dictionary = BROWSER_SITES[target]
	var url: String = str(sinfo["url"])
	var ckey: String = str(sinfo["country_key"])
	var stitle: String = str(sinfo["title"])

	# Barra de navegación superior: Atrás, Recargar, Dirección HTTPS.
	var nav_bar := HBoxContainer.new()
	nav_bar.add_theme_constant_override("separation", 6)

	var back_b := Button.new()
	back_b.text = "←"
	back_b.custom_minimum_size = Vector2(40, 36)
	back_b.focus_mode = Control.FOCUS_NONE
	_style_chrome_btn(back_b)
	back_b.pressed.connect(_browser_go_back)
	nav_bar.add_child(back_b)

	var rel_b := Button.new()
	rel_b.text = "↻"
	rel_b.custom_minimum_size = Vector2(40, 36)
	rel_b.focus_mode = Control.FOCUS_NONE
	_style_chrome_btn(rel_b)
	rel_b.pressed.connect(func() -> void:
		Sfx.play("click_soft")
		_fill_app())
	nav_bar.add_child(rel_b)

	var addr_panel := PanelContainer.new()
	addr_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var asb := StyleBoxFlat.new()
	asb.bg_color = Color.WHITE
	asb.border_color = Color("7f9db9")
	asb.set_border_width_all(2)
	asb.set_corner_radius_all(4)
	asb.content_margin_left = 8
	asb.content_margin_right = 8
	asb.content_margin_top = 4
	asb.content_margin_bottom = 4
	addr_panel.add_theme_stylebox_override("panel", asb)
	var addr_row := HBoxContainer.new()
	addr_row.add_theme_constant_override("separation", 6)
	var lock_lbl := Label.new()
	lock_lbl.text = "🔒" if target != "seized" else "⚠"
	lock_lbl.add_theme_font_size_override("font_size", 14)
	addr_row.add_child(lock_lbl)
	var addr_lbl := Label.new()
	addr_lbl.text = url
	addr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	addr_lbl.add_theme_font_size_override("font_size", 16)
	addr_lbl.add_theme_color_override("font_color", Color("b91c1c") if target == "seized" else Color("1f2937"))
	addr_lbl.clip_text = true
	addr_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	addr_row.add_child(addr_lbl)
	addr_panel.add_child(addr_row)
	nav_bar.add_child(addr_panel)

	var bm_b := Button.new()
	bm_b.text = "★"
	bm_b.tooltip_text = "Marcadores (Notepad)"
	bm_b.custom_minimum_size = Vector2(38, 36)
	bm_b.focus_mode = Control.FOCUS_NONE
	_style_chrome_btn(bm_b)
	bm_b.pressed.connect(func() -> void: _open_app("notepad"))
	nav_bar.add_child(bm_b)
	_win_body.add_child(nav_bar)

	# Pestañas rápidas de favoritos.
	var tab_scroll := ScrollContainer.new()
	tab_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	tab_scroll.custom_minimum_size.y = 36
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 4)
	for tid: String in BROWSER_TABS:
		var tinfo: Dictionary = BROWSER_SITES[tid]
		var active: bool = (target == tid)
		var tbtn := Button.new()
		tbtn.text = str(tinfo["tab"])
		tbtn.focus_mode = Control.FOCUS_NONE
		tbtn.custom_minimum_size.y = 30
		tbtn.add_theme_font_size_override("font_size", 14)
		var tsb := StyleBoxFlat.new()
		tsb.bg_color = XP_BLUE if active else Color("dce8fb")
		tsb.border_color = XP_BLUE if active else Color("94b4e8")
		tsb.set_border_width_all(1)
		tsb.set_corner_radius_all(6)
		tsb.content_margin_left = 10
		tsb.content_margin_right = 10
		tsb.content_margin_top = 2
		tsb.content_margin_bottom = 2
		tbtn.add_theme_stylebox_override("normal", tsb)
		tbtn.add_theme_stylebox_override("hover", tsb)
		tbtn.add_theme_stylebox_override("pressed", tsb)
		tbtn.add_theme_color_override("font_color", Color.WHITE if active else Color("1e3a8a"))
		tbtn.add_theme_color_override("font_hover_color", Color.WHITE if active else Color("0f172a"))
		var nav_tid: String = tid
		tbtn.pressed.connect(func() -> void:
			Sfx.play("click_soft")
			_open_browser_site(nav_tid))
		tab_row.add_child(tbtn)
	tab_scroll.add_child(tab_row)
	_win_body.add_child(tab_scroll)

	if not _country_allows(ckey):
		_fill_unavailable(stitle)
		return

	match target:
		"tienda":
			_fill_shop()
		"autos":
			_fill_browser_autos()
		"celulares":
			_fill_browser_celulares()
		"casino":
			_fill_browser_slots()
		"noticias":
			_fill_news()
		"juegos":
			_fill_games()
		"salud":
			_fill_health()
		"seized":
			_fill_browser_seized()
		_:
			_fill_browser_proveedor()


func _style_chrome_btn(btn: Button) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("f8fafc")
	sb.border_color = Color("7f9db9")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_color_override("font_color", Color("1e3a8a"))
	btn.add_theme_font_size_override("font_size", 17)


# --- https://autos-pulse.xp -----------------------------------------------------------

func _fill_browser_autos() -> void:
	var head := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color("0f172a")
	hsb.border_color = Color("f59e0b")
	hsb.set_border_width_all(2)
	hsb.set_corner_radius_all(10)
	hsb.set_content_margin_all(10)
	head.add_theme_stylebox_override("panel", hsb)
	var hvb := VBoxContainer.new()
	var ht := Label.new()
	ht.text = "PULSE AUTOS · Concesionario Oficial"
	ht.add_theme_font_size_override("font_size", 21)
	ht.add_theme_color_override("font_color", Color("fcd34d"))
	hvb.add_child(ht)
	var hs := Label.new()
	hs.text = "Catálogo informativo de modelos 2026. Todas las unidades actuales están agotadas o en reserva."
	hs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hs.add_theme_font_size_override("font_size", 14)
	hs.add_theme_color_override("font_color", Color("e2e8f0"))
	hvb.add_child(hs)
	head.add_child(hvb)
	_win_body.add_child(head)

	var gr := UiKit.grid(2)
	for entry: Dictionary in AUTO_LISTINGS:
		var is_soon: bool = str(entry["status"]) == "soon"
		var accent: Color = entry["color"]
		var badge_txt: String = str(entry["badge"])
		var card := PanelContainer.new()
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color.WHITE
		csb.border_color = Color("d97706") if is_soon else Color("94a3b8")
		csb.set_border_width_all(2)
		csb.set_corner_radius_all(8)
		csb.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", csb)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)

		var art := CarCardArt.new()
		art.car_color = accent
		art.body_type = str(entry["body"])
		art.custom_minimum_size = Vector2(0, 72)
		art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_child(art)

		vb.add_child(_cat_badge(badge_txt, Color("d97706") if is_soon else Color("b91c1c")))
		var nm := Label.new()
		nm.text = str(entry["name"])
		nm.add_theme_font_size_override("font_size", 18)
		nm.add_theme_color_override("font_color", Color("0f172a"))
		vb.add_child(nm)

		var pr := Label.new()
		pr.text = str(entry["price"])
		pr.add_theme_font_size_override("font_size", 18)
		pr.add_theme_color_override("font_color", Color("0f766e"))
		vb.add_child(pr)

		var sp := Label.new()
		sp.text = str(entry["specs"])
		sp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sp.add_theme_font_size_override("font_size", 13)
		sp.add_theme_color_override("font_color", Color("475569"))
		vb.add_child(sp)

		var btn := UiKit.chip("Avisarme cuando llegue" if is_soon else "Sin stock", false, func() -> void:
			_task_notice("Sin stock disponible · próxima remesa próximamente"))
		btn.add_theme_font_size_override("font_size", 14)
		vb.add_child(btn)

		card.add_child(vb)
		gr.add_child(card)
	_win_body.add_child(gr)


# --- https://celulares.xp -------------------------------------------------------------

func _fill_browser_celulares() -> void:
	var head := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color("1e3a8a")
	hsb.border_color = Color("60a5fa")
	hsb.set_border_width_all(2)
	hsb.set_corner_radius_all(10)
	hsb.set_content_margin_all(10)
	head.add_theme_stylebox_override("panel", hsb)
	var hvb := VBoxContainer.new()
	var ht := Label.new()
	ht.text = "PULSE MOBILE · Tienda de Celulares"
	ht.add_theme_font_size_override("font_size", 21)
	ht.add_theme_color_override("font_color", Color.WHITE)
	hvb.add_child(ht)
	var hs := Label.new()
	hs.text = "Compara y compra los 3 modelos oficiales Pulse. Tu compra se sincroniza directo con tu cuenta."
	hs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hs.add_theme_font_size_override("font_size", 14)
	hs.add_theme_color_override("font_color", Color("bfdbfe"))
	hvb.add_child(hs)
	head.add_child(hvb)
	_win_body.add_child(head)

	var gr := UiKit.grid(3)
	var items: Array = Catalog.shop_items_for(_country_id)
	for item_v: Variant in items:
		if not (item_v is Dictionary):
			continue
		var item: Dictionary = item_v
		if str(item.get("category", "")) != "telefono":
			continue
		var iid: String = str(item.get("id", ""))
		var iname: String = str(item.get("name", iid))
		var base_price: int = int(item.get("price", 0))
		var price: int = int(item.get("price_eff", CountriesConfig.scaled_price(_country_id, base_price)))
		var allowed: bool = bool(item.get("allowed", CountriesConfig.shop_allowed(_country_id, iid)))
		var status_note: String = str(item.get("status_note", ""))
		var owned: bool = iid in _owned
		var spec_meta: Dictionary = PHONE_SPECS.get(iid, {"badge": "PULSE", "accent": XP_BLUE, "pro": false, "specs": []})
		var accent: Color = spec_meta["accent"]

		var card := PanelContainer.new()
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color("eef8ec") if owned else (Color.WHITE if allowed else Color("f1f5f9"))
		csb.border_color = XP_GREEN if owned else (accent if allowed else Color("94a3b8"))
		csb.set_border_width_all(2)
		csb.set_corner_radius_all(10)
		csb.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", csb)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 5)

		var art := PhoneCardArt.new()
		art.phone_accent = accent if allowed else Color("64748b")
		art.is_pro = bool(spec_meta["pro"])
		art.custom_minimum_size = Vector2(0, 92)
		art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_child(art)

		vb.add_child(_cat_badge(str(spec_meta["badge"]), accent if allowed else Color("64748b")))

		var nm := Label.new()
		nm.text = iname
		nm.add_theme_font_size_override("font_size", 17)
		nm.add_theme_color_override("font_color", Color("0f172a") if allowed else Color("64748b"))
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(nm)

		var desc := Label.new()
		desc.text = str(item.get("desc", ""))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 12)
		desc.add_theme_color_override("font_color", Color("475569"))
		vb.add_child(desc)

		var spec_list: Array = spec_meta.get("specs", [])
		for sl_v: Variant in spec_list:
			var sl := Label.new()
			sl.text = "• %s" % str(sl_v)
			sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sl.add_theme_font_size_override("font_size", 12)
			sl.add_theme_color_override("font_color", Color("334155"))
			vb.add_child(sl)

		if not allowed:
			var nl := Label.new()
			nl.text = status_note if status_note != "" else "No disponible"
			nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			nl.add_theme_font_size_override("font_size", 12)
			nl.add_theme_color_override("font_color", Color("b91c1c"))
			vb.add_child(nl)

		var btn_txt: String = "Comprado ✓" if owned else ("No disponible" if not allowed else "Comprar $%d" % price)
		var can_buy: bool = allowed and not owned and _coins >= price
		var btn := UiKit.chip(btn_txt, can_buy, func() -> void:
			if allowed and not owned and _coins >= price:
				Sfx.play("coin")
				_task_notice("¡%s comprado! -$%d" % [iname, price])
				buy_item.emit(iid, price), XP_GREEN)
		btn.disabled = (not allowed) or owned or _coins < price
		btn.add_theme_font_size_override("font_size", 15)
		if owned:
			var done_sb := StyleBoxFlat.new()
			done_sb.bg_color = Color("cfeac8")
			done_sb.set_corner_radius_all(20)
			done_sb.set_content_margin_all(8)
			btn.add_theme_stylebox_override("disabled", done_sb)
			btn.add_theme_color_override("font_disabled_color", Color("25691a"))
		elif btn.disabled:
			btn.add_theme_stylebox_override("disabled", btn.get_theme_stylebox("normal"))
			btn.add_theme_color_override("font_disabled_color", Color(UiKit.INK, 0.55))
		vb.add_child(btn)

		card.add_child(vb)
		gr.add_child(card)
	_win_body.add_child(gr)


# --- https://casino-xp.xp (Embedded 3-reel Slot Machine) ------------------------------

func _slot_symbols() -> Array:
	if _slot_pack == "night":
		return [
			{"id": "panty", "name": "Panty", "mult": 8},
			{"id": "7", "name": "7", "mult": 6},
			{"id": "moon", "name": "Luna", "mult": 5},
			{"id": "cherry", "name": "Cereza", "mult": 4},
		]
	return [
		{"id": "7", "name": "7", "mult": 8},
		{"id": "bar", "name": "BAR", "mult": 6},
		{"id": "bell", "name": "Campana", "mult": 5},
		{"id": "cherry", "name": "Cereza", "mult": 4},
	]


func _fill_browser_slots() -> void:
	_slot_reel_imgs.clear()
	_slot_reel_lbls.clear()
	_slot_msg_lbl = null
	_slot_stats_lbl = null
	_slot_spin_btn = null
	_slot_lever_btn = null

	var is_night: bool = (_slot_pack == "night")
	var bg_col: Color = Color("1e1033") if is_night else Color("fff7ed")
	var border_col: Color = Color("d946ef") if is_night else Color("d97706")
	var well_col: Color = Color("0f0720") if is_night else Color.WHITE
	var accent_col: Color = Color("e879f9") if is_night else Color("b45309")
	var text_col: Color = Color("f5d0fe") if is_night else Color("78350f")

	var cab := PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = bg_col
	csb.border_color = border_col
	csb.set_border_width_all(4)
	csb.set_corner_radius_all(14)
	csb.set_content_margin_all(12)
	cab.add_theme_stylebox_override("panel", csb)
	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 10)

	# Encabezado + selector de tema Día / Noche.
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	var title_vb := VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tl := Label.new()
	tl.text = "🎰 Tragaperras Web · %s" % ("Pack Noche" if is_night else "Pack Día")
	tl.add_theme_font_size_override("font_size", 20)
	tl.add_theme_color_override("font_color", Color.WHITE if is_night else Color("92400e"))
	title_vb.add_child(tl)
	var sub := Label.new()
	sub.text = "3 iguales = Jackpot · 2 iguales = recuperas la apuesta"
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", text_col)
	title_vb.add_child(sub)
	top.add_child(title_vb)

	var day_b := UiKit.chip("Día", not is_night, func() -> void:
		if _slot_spinning:
			return
		_slot_pack = "day"
		_slot_reels = [0, 0, 0]
		Sfx.play("click_soft")
		_fill_app(), Color("f59e0b"))
	day_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	day_b.add_theme_font_size_override("font_size", 15)
	var night_b := UiKit.chip("Noche", is_night, func() -> void:
		if _slot_spinning:
			return
		_slot_pack = "night"
		_slot_reels = [0, 0, 0]
		Sfx.play("click_soft")
		_fill_app(), Color("c026d3"))
	night_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	night_b.add_theme_font_size_override("font_size", 15)
	top.add_child(day_b)
	top.add_child(night_b)
	cvb.add_child(top)

	# 3 rodillos + palanca lateral.
	var reel_row := HBoxContainer.new()
	reel_row.add_theme_constant_override("separation", 10)
	var syms: Array = _slot_symbols()
	for i in 3:
		var ridx: int = clampi(_slot_reels[i], 0, syms.size() - 1)
		var sym: Dictionary = syms[ridx]
		var well := PanelContainer.new()
		well.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var wsb := StyleBoxFlat.new()
		wsb.bg_color = well_col
		wsb.border_color = border_col
		wsb.set_border_width_all(3)
		wsb.set_corner_radius_all(12)
		wsb.set_content_margin_all(10)
		well.add_theme_stylebox_override("panel", wsb)
		var rvb := VBoxContainer.new()
		rvb.alignment = BoxContainer.ALIGNMENT_CENTER
		rvb.add_theme_constant_override("separation", 4)
		var img := TextureRect.new()
		img.texture = _load_slot_tex(str(sym["id"]))
		img.custom_minimum_size = Vector2(72, 72)
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_slot_reel_imgs.append(img)
		rvb.add_child(img)
		var sl := Label.new()
		sl.text = str(sym["name"])
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.add_theme_font_size_override("font_size", 15)
		sl.add_theme_color_override("font_color", text_col)
		_slot_reel_lbls.append(sl)
		rvb.add_child(sl)
		well.add_child(rvb)
		reel_row.add_child(well)

	var lever_btn := Button.new()
	lever_btn.text = "┃\n●\nTIRAR"
	lever_btn.custom_minimum_size = Vector2(68, 118)
	lever_btn.focus_mode = Control.FOCUS_NONE
	lever_btn.disabled = _slot_spinning
	var lsb := StyleBoxFlat.new()
	lsb.bg_color = Color("dc2626")
	lsb.border_color = Color("fef08a")
	lsb.set_border_width_all(3)
	lsb.set_corner_radius_all(12)
	lever_btn.add_theme_stylebox_override("normal", lsb)
	lever_btn.add_theme_stylebox_override("hover", lsb)
	lever_btn.add_theme_stylebox_override("pressed", lsb)
	lever_btn.add_theme_color_override("font_color", Color.WHITE)
	lever_btn.add_theme_font_size_override("font_size", 14)
	lever_btn.pressed.connect(_spin_web_slots)
	_slot_lever_btn = lever_btn
	reel_row.add_child(lever_btn)
	cvb.add_child(reel_row)

	# Mensaje de resultado.
	var msg := Label.new()
	msg.text = _slot_last_msg
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.add_theme_font_size_override("font_size", 16)
	msg.add_theme_color_override("font_color", Color("fde047") if is_night else accent_col)
	_slot_msg_lbl = msg
	cvb.add_child(msg)

	# Selector de nivel de apuesta y botón principal.
	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 8)
	for bval: int in SLOT_BETS:
		var bet_v: int = bval
		var bchip := UiKit.chip("$%d" % bet_v, _slot_bet == bet_v, func() -> void:
			if _slot_spinning:
				return
			_slot_bet = bet_v
			Sfx.play("click_soft")
			_fill_app(), accent_col)
		bchip.add_theme_font_size_override("font_size", 15)
		ctrl_row.add_child(bchip)

	var spin_btn := UiKit.chip("Girando..." if _slot_spinning else "TIRAR ($%d)" % _slot_bet, not _slot_spinning, _spin_web_slots, Color("dc2626"))
	spin_btn.disabled = _slot_spinning
	spin_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin_btn.add_theme_font_size_override("font_size", 17)
	_slot_spin_btn = spin_btn
	ctrl_row.add_child(spin_btn)
	cvb.add_child(ctrl_row)

	# Tabla rápida y estadísticas.
	var stats := Label.new()
	stats.text = "Tiradas: %d  ·  Mejor premio: $%d  ·  Premios: ×4 a ×8 en triple" % [_slot_spins, _slot_best_win]
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats.add_theme_font_size_override("font_size", 13)
	stats.add_theme_color_override("font_color", text_col)
	_slot_stats_lbl = stats
	cvb.add_child(stats)
	var fair := Label.new()
	fair.text = SLOT_FAIR
	fair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fair.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fair.add_theme_font_size_override("font_size", 13)
	fair.add_theme_color_override("font_color", text_col)
	cvb.add_child(fair)

	cab.add_child(cvb)
	_win_body.add_child(cab)


## Premio total de una tirada: triple = apuesta × símbolo, pareja = apuesta devuelta.
static func slot_prize(reels: Array[int], syms: Array, bet: int) -> int:
	if reels[0] == reels[1] and reels[1] == reels[2]:
		return bet * int((syms[reels[0]] as Dictionary)["mult"])
	if reels[0] == reels[1] or reels[1] == reels[2] or reels[0] == reels[2]:
		return bet
	return 0


func _spin_web_slots() -> void:
	if _slot_spinning or not _country_allows("slots"):
		return
	if _coins < _slot_bet:
		_slot_last_msg = "Faltan monedas para apostar $%d · ¡gánalas jugando!" % _slot_bet
		if _slot_msg_lbl != null and is_instance_valid(_slot_msg_lbl):
			_slot_msg_lbl.text = _slot_last_msg
		return
	_slot_spinning = true
	_slot_spin_id += 1
	var run_id: int = _slot_spin_id
	var syms: Array = _slot_symbols()
	var n_syms: int = syms.size()
	var target: Array[int] = [
		_slot_rng.randi_range(0, n_syms - 1),
		_slot_rng.randi_range(0, n_syms - 1),
		_slot_rng.randi_range(0, n_syms - 1),
	]
	var bet: int = _slot_bet
	_slot_pending = slot_prize(target, syms, bet)
	slot_result.emit(-bet, "")
	if _slot_spin_btn != null and is_instance_valid(_slot_spin_btn):
		_slot_spin_btn.disabled = true
		_slot_spin_btn.text = "Girando..."
	if _slot_lever_btn != null and is_instance_valid(_slot_lever_btn):
		_slot_lever_btn.disabled = true
	if _slot_msg_lbl != null and is_instance_valid(_slot_msg_lbl):
		_slot_msg_lbl.text = "Rodillos girando..."
	Sfx.play("click_soft", -1.0, 1.1)

	if _slot_tw != null:
		_slot_tw.kill()
	_slot_tw = create_tween()
	var last_tick := {"v": -1}
	var slot_step_cb := func(t: float) -> void:
		if run_id != _slot_spin_id:
			return
		var tick: int = int(floor(t * 16.0))
		if tick == int(last_tick["v"]):
			return
		last_tick["v"] = tick
		for i in 3:
			var stop_at: float = 0.48 + float(i) * 0.24
			var idx: int = target[i] if t >= stop_at else _slot_rng.randi_range(0, n_syms - 1)
			_apply_slot_reel_visual(i, syms, idx)
	var slot_done_cb := func() -> void:
		if run_id != _slot_spin_id:
			return
		_slot_spinning = false
		_slot_pending = 0
		_slot_spins += 1
		_slot_reels = target.duplicate()
		for i in 3:
			_apply_slot_reel_visual(i, syms, target[i])
		var r0: int = target[0]
		var r1: int = target[1]
		var r2: int = target[2]
		if r0 == r1 and r1 == r2:
			var sym: Dictionary = syms[r0]
			var prize: int = slot_prize(target, syms, bet)
			_slot_best_win = maxi(_slot_best_win, prize)
			_slot_last_msg = "🎉 ¡JACKPOT %s ×3! +$%d" % [str(sym["name"]), prize]
			Sfx.play("slot_win", -1.0)
			slot_result.emit(prize, "🎰 ¡Jackpot Web! +$%d" % prize)
		elif r0 == r1 or r1 == r2 or r0 == r2:
			var match_idx: int = r0 if (r0 == r1 or r0 == r2) else r1
			var sym2: Dictionary = syms[match_idx]
			var prize2: int = slot_prize(target, syms, bet)
			_slot_best_win = maxi(_slot_best_win, prize2)
			_slot_last_msg = "✨ ¡Doble %s! +$%d" % [str(sym2["name"]), prize2]
			Sfx.play("coin", -2.0)
			slot_result.emit(prize2, "🎰 Doble en Casino XP +$%d" % prize2)
		else:
			_slot_last_msg = "Sin premio esta vez · ¡tira de nuevo!"
		if _slot_msg_lbl != null and is_instance_valid(_slot_msg_lbl):
			_slot_msg_lbl.text = _slot_last_msg
		if _slot_stats_lbl != null and is_instance_valid(_slot_stats_lbl):
			_slot_stats_lbl.text = "Tiradas: %d  ·  Mejor premio: $%d  ·  Premios: ×4 a ×8 en triple" % [_slot_spins, _slot_best_win]
		if _slot_spin_btn != null and is_instance_valid(_slot_spin_btn):
			_slot_spin_btn.disabled = false
			_slot_spin_btn.text = "TIRAR ($%d)" % _slot_bet
		if _slot_lever_btn != null and is_instance_valid(_slot_lever_btn):
			_slot_lever_btn.disabled = false
	_slot_tw.tween_method(slot_step_cb, 0.0, 1.0, 1.02)
	_slot_tw.tween_callback(slot_done_cb)


func _apply_slot_reel_visual(reel_i: int, syms: Array, sym_idx: int) -> void:
	if reel_i < 0 or reel_i >= _slot_reel_imgs.size():
		return
	var sym: Dictionary = syms[clampi(sym_idx, 0, syms.size() - 1)]
	var img: TextureRect = _slot_reel_imgs[reel_i]
	if img != null and is_instance_valid(img):
		img.texture = _load_slot_tex(str(sym["id"]))
	var lbl: Label = _slot_reel_lbls[reel_i]
	if lbl != null and is_instance_valid(lbl):
		lbl.text = str(sym["name"])


# --- Noticias -------------------------------------------------------------------------

func _fill_news() -> void:
	var head := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color("1d4ed8")
	hsb.set_corner_radius_all(8)
	hsb.set_content_margin_all(10)
	head.add_theme_stylebox_override("panel", hsb)
	var hvb := VBoxContainer.new()
	var ht := Label.new()
	ht.text = "NOTICIAS PULSE · Edición del Día"
	ht.add_theme_font_size_override("font_size", 21)
	ht.add_theme_color_override("font_color", Color.WHITE)
	hvb.add_child(ht)
	head.add_child(hvb)
	_win_body.add_child(head)
	for n: Array in NEWS:
		_add_card(str(n[0]), str(n[1]))


# --- Tienda (con Decoración intacta) --------------------------------------------------

func _fill_shop() -> void:
	var cr := UiKit.grid(3)
	for c: Array in SHOP_CATS:
		var cid: String = str(c[0])
		var cb := UiKit.chip(str(c[1]), _cat == cid, func() -> void:
			_cat = cid
			_fill_app(), XP_BLUE_LIGHT)
		cb.add_theme_font_size_override("font_size", 18)
		cr.add_child(cb)
	_win_body.add_child(cr)
	if _cat == "decoracion":
		_fill_shop_decor()
		return
	var gr := UiKit.grid(2)
	var items: Array = Catalog.shop_items_for(_country_id)
	for item_v: Variant in items:
		if not (item_v is Dictionary):
			continue
		var item: Dictionary = item_v
		if _cat != "all" and str(item.get("category", "")) != _cat:
			continue
		var iid: String = str(item.get("id", ""))
		var cat_id: String = str(item.get("category", ""))
		var base_price: int = int(item.get("price", 0))
		var price: int = int(item.get("price_eff", CountriesConfig.scaled_price(_country_id, base_price)))
		var allowed: bool = bool(item.get("allowed", CountriesConfig.shop_allowed(_country_id, iid)))
		var status_note: String = str(item.get("status_note", ""))
		var owned: bool = iid in _owned
		var card := PanelContainer.new()
		var csb := StyleBoxFlat.new()
		var badge: Array = CAT_BADGES.get(cat_id, ["Otros", Color("6b7280")])
		var accent: Color = badge[1]
		csb.bg_color = Color("eef8ec") if owned else (Color.WHITE if allowed else Color("f1f5f9"))
		csb.border_color = Color("7fbf74") if owned else (accent.lerp(Color("aca899"), 0.35) if allowed else Color("94a3b8"))
		csb.set_border_width_all(2)
		csb.border_width_left = 6
		csb.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", csb)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		var top_r := HBoxContainer.new()
		top_r.add_theme_constant_override("separation", 8)
		var icon_id: String = _shop_icon_for_category(cat_id)
		var sic := TextureRect.new()
		sic.texture = Catalog.icon(icon_id)
		sic.custom_minimum_size = Vector2(30, 30)
		sic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top_r.add_child(sic)
		var info_vb := VBoxContainer.new()
		info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_vb.add_child(_cat_badge(str(badge[0]), accent if allowed else Color("64748b")))
		var nm := Label.new()
		nm.text = str(item.get("name", iid))
		nm.add_theme_font_size_override("font_size", 19)
		nm.add_theme_color_override("font_color", Color.BLACK if allowed else Color("64748b"))
		info_vb.add_child(nm)
		top_r.add_child(info_vb)
		vb.add_child(top_r)
		if not allowed:
			var nl := Label.new()
			nl.text = status_note if status_note != "" else "No disponible en esta zona"
			nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			nl.add_theme_font_size_override("font_size", 14)
			nl.add_theme_color_override("font_color", Color("64748b"))
			vb.add_child(nl)
		var btn_txt: String = "✓ Comprado" if owned else ("No disponible" if not allowed else "Comprar $%d" % price)
		var can_buy: bool = allowed and not owned and _coins >= price
		var btn := UiKit.chip(btn_txt, can_buy, func() -> void:
			if allowed and not owned and _coins >= price:
				Sfx.play("coin")
				_task_notice("¡Comprado! -$%d" % price)
				buy_item.emit(iid, price), XP_GREEN)
		btn.disabled = (not allowed) or owned or _coins < price
		btn.add_theme_font_size_override("font_size", 17)
		if owned:
			var done_sb := StyleBoxFlat.new()
			done_sb.bg_color = Color("cfeac8")
			done_sb.set_corner_radius_all(24)
			done_sb.set_content_margin_all(10)
			btn.add_theme_stylebox_override("disabled", done_sb)
			btn.add_theme_color_override("font_disabled_color", Color("25691a"))
		else:
			btn.add_theme_stylebox_override("disabled", btn.get_theme_stylebox("normal"))
			btn.add_theme_color_override("font_disabled_color", Color(UiKit.INK, 0.6))
		vb.add_child(btn)
		card.add_child(vb)
		gr.add_child(card)
	_win_body.add_child(gr)

	var ext_row := HBoxContainer.new()
	ext_row.add_theme_constant_override("separation", 8)
	var ph_btn := UiKit.chip("📱 Ver Pulse Mobile", true, func() -> void:
		_open_browser_site("celulares"), XP_BLUE_LIGHT)
	ph_btn.add_theme_font_size_override("font_size", 16)
	ext_row.add_child(ph_btn)
	if CountriesConfig.app_enabled(_country_id, "browser"):
		var ext_btn := UiKit.chip("🚗 Ver Autos Pulse", true, func() -> void:
			_open_browser_site("autos"), XP_BLUE)
		ext_btn.add_theme_font_size_override("font_size", 16)
		ext_row.add_child(ext_btn)
	_win_body.add_child(ext_row)


func _shop_icon_for_category(cat_id: String) -> String:
	match cat_id:
		"ropa":
			return "shirt"
		"telefono":
			return "bolt"
		"mueble":
			return "stats"
		"deco":
			return "palette"
		_:
			return "coin"


func _fill_shop_decor() -> void:
	_add_card("Inventario: %d de %d adornos" % [_owned_decor.size(), Catalog.DECOR_ITEMS.size()],
		"%d colocados. Los guardados siguen siendo tuyos: colócalos cuando quieras." % _placed_decor.size())
	for room_id: String in DECOR_ROOMS:
		_fill_shop_decor_room(room_id)


## Adornos de un cuarto: cada grupo en su propia cuadrícula.
func _fill_shop_decor_room(room_id: String) -> void:
	var gr := UiKit.grid(2)
	for item: Dictionary in Catalog.DECOR_ITEMS:
		if str(item.get("room", "living")) != room_id:
			continue
		var did: String = str(item.get("id", ""))
		var dname: String = str(item.get("name", did))
		var room_key: String = str(item.get("room", "living"))
		var room_label: String = str(DECOR_ROOMS.get(room_key, room_key.capitalize()))
		var desc_txt: String = str(item.get("desc", ""))
		var base_price: int = int(item.get("price", 0))
		var price: int = CountriesConfig.scaled_price(_country_id, base_price) if base_price > 0 else 0
		var is_owned: bool = did in _owned_decor
		var is_placed: bool = is_owned and (did in _placed_decor)
		var card := PanelContainer.new()
		var csb := StyleBoxFlat.new()
		var accent := Color("2f9464")
		csb.bg_color = Color("eef8ec") if is_placed else (Color("f0f9ff") if is_owned else Color.WHITE)
		csb.border_color = Color("4caf7a") if is_placed else (XP_BLUE_LIGHT if is_owned else accent.lerp(Color("aca899"), 0.35))
		csb.set_border_width_all(2)
		csb.border_width_left = 6
		csb.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", csb)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		vb.add_child(_cat_badge(room_label, accent if not is_owned else (Color("2e8b57") if is_placed else XP_BLUE)))
		var nm := Label.new()
		nm.text = dname
		nm.add_theme_font_size_override("font_size", 19)
		nm.add_theme_color_override("font_color", Color.BLACK)
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(nm)
		if desc_txt != "":
			var ds := Label.new()
			ds.text = desc_txt
			ds.add_theme_font_size_override("font_size", 14)
			ds.add_theme_color_override("font_color", Color("475569"))
			ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vb.add_child(ds)
		var btn_txt := ""
		var btn_col: Color = XP_GREEN
		var can_act := true
		if not is_owned:
			btn_txt = "Comprar $%d" % price
			btn_col = XP_GREEN
			can_act = _coins >= price
		elif is_placed:
			btn_txt = "Guardar"
			btn_col = Color("c2410c")
		else:
			btn_txt = "Colocar"
			btn_col = XP_BLUE
		var btn := UiKit.chip(btn_txt, can_act, func() -> void:
			if not is_owned:
				if _coins >= price:
					Sfx.play("coin")
					decor_action.emit("buy", did)
					_task_notice("¡%s comprado! -$%d" % [dname, price])
			else:
				Sfx.play("click_soft")
				decor_action.emit("toggle", did)
				_task_notice("%s guardado" % dname if is_placed else "%s colocado" % dname), btn_col)
		btn.disabled = (not is_owned) and (_coins < price)
		btn.add_theme_font_size_override("font_size", 17)
		if btn.disabled:
			btn.add_theme_stylebox_override("disabled", btn.get_theme_stylebox("normal"))
			btn.add_theme_color_override("font_disabled_color", Color(UiKit.INK, 0.55))
		vb.add_child(btn)
		card.add_child(vb)
		gr.add_child(card)
	_win_body.add_child(gr)


# --- Salud & Gym ----------------------------------------------------------------------

func _fill_health() -> void:
	var h: Dictionary = _health_data
	var char_name: String = str(h.get("name", "Pulse"))
	var weight_kg: float = float(h.get("weight_kg", 62.0))
	var bw: float = float(h.get("body_weight", 0.0))
	var bmi: float = float(h.get("bmi", 22.5))
	var physique: String = str(h.get("physique", "Equilibrado"))
	var health_pct: int = int(h.get("health_pct", 80))
	var energy: float = clampf(float(h.get("energy", 0.8)), 0.0, 1.0)
	var hunger: float = clampf(float(h.get("hunger", 0.8)), 0.0, 1.0)
	var mood_pct: int = clampi(int(h.get("mood_pct", 70)), 0, 100)
	var mood_txt: String = str(h.get("mood_text", "Contento"))
	var gym_reps: int = int(h.get("gym_reps", 0))
	var cal_in: float = float(h.get("calories_in", 0.0))
	var cal_out: float = float(h.get("calories_burned", 0.0))
	var meals: int = int(h.get("total_meals", 0))
	var gym_unlocked: bool = bool(h.get("gym_unlocked", false))

	var head := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color("0f766e")
	hsb.set_corner_radius_all(10)
	hsb.set_content_margin_all(10)
	head.add_theme_stylebox_override("panel", hsb)
	var hvb := VBoxContainer.new()
	hvb.add_theme_constant_override("separation", 2)
	var ht := Label.new()
	ht.text = "Salud & Gym · %s" % char_name
	ht.add_theme_font_size_override("font_size", 22)
	ht.add_theme_color_override("font_color", Color.WHITE)
	hvb.add_child(ht)
	var hs := Label.new()
	hs.text = "Estado físico: %s · IMC estimado %.1f" % [physique, bmi]
	hs.add_theme_font_size_override("font_size", 16)
	hs.add_theme_color_override("font_color", Color("ccfbf1"))
	hvb.add_child(hs)
	head.add_child(hvb)
	_win_body.add_child(head)

	var top_grid := UiKit.grid(2)
	top_grid.add_child(_health_kpi("PESO ACTUAL", "%.1f kg" % weight_kg, physique, Color("0284c7")))
	top_grid.add_child(_health_kpi("SALUD GENERAL", "%d%%" % health_pct, "Ánimo: %s" % mood_txt, Color("16a34a") if health_pct >= 65 else Color("d97706")))
	_win_body.add_child(top_grid)

	var scale_card := PanelContainer.new()
	var scsb := StyleBoxFlat.new()
	scsb.bg_color = Color.WHITE
	scsb.border_color = Color("cbd5e1")
	scsb.set_border_width_all(2)
	scsb.set_corner_radius_all(8)
	scsb.set_content_margin_all(8)
	scale_card.add_theme_stylebox_override("panel", scsb)
	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 4)
	var slbl := Label.new()
	slbl.text = "Balance corporal (Ligero ↔ Robusto): %+.2f" % bw
	slbl.add_theme_font_size_override("font_size", 15)
	slbl.add_theme_color_override("font_color", Color("334155"))
	svb.add_child(slbl)
	svb.add_child(_styled_bar((bw + 1.0) * 0.5, Color("0ea5e9")))
	scale_card.add_child(svb)
	_win_body.add_child(scale_card)

	var bars_card := PanelContainer.new()
	bars_card.add_theme_stylebox_override("panel", scsb.duplicate() as StyleBoxFlat)
	var bvb := VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 6)
	bvb.add_child(_health_bar_row("Energía", energy, "%d%%" % roundi(energy * 100.0), Color("f59e0b")))
	bvb.add_child(_health_bar_row("Saciedad", hunger, "%d%%" % roundi(hunger * 100.0), Color("f97316")))
	bvb.add_child(_health_bar_row("Ánimo", float(mood_pct) / 100.0, "%d%%" % mood_pct, Color("8b5cf6")))
	bars_card.add_child(bvb)
	_win_body.add_child(bars_card)

	var st_grid := UiKit.grid(3)
	st_grid.add_child(_health_kpi("REPS GYM", str(gym_reps), "Totales", Color("ea580c")))
	st_grid.add_child(_health_kpi("CALORÍAS", "%d / %d" % [roundi(cal_in), roundi(cal_out)], "In / Quem.", Color("dc2626")))
	st_grid.add_child(_health_kpi("COMIDAS", str(meals), "Tomadas", Color("2563eb")))
	_win_body.add_child(st_grid)

	var gym_btn := UiKit.chip("Ir al Gym del patio" if gym_unlocked else "Desbloquear Gym en Tienda", true, func() -> void:
		stop_track()
		if gym_unlocked:
			launch_game.emit("gym")
		else:
			_cat = "mueble"
			_open_app("shop"), Color("ea580c") if gym_unlocked else XP_BLUE)
	gym_btn.add_theme_font_size_override("font_size", 18)
	_win_body.add_child(gym_btn)


func _health_kpi(title_txt: String, value_txt: String, sub_txt: String, accent: Color) -> PanelContainer:
	var card := PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color.WHITE
	csb.border_color = accent
	csb.set_border_width_all(2)
	csb.border_width_left = 6
	csb.set_corner_radius_all(8)
	csb.set_content_margin_all(8)
	card.add_theme_stylebox_override("panel", csb)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	var tl := Label.new()
	tl.text = title_txt
	tl.add_theme_font_size_override("font_size", 12)
	tl.add_theme_color_override("font_color", Color("64748b"))
	vb.add_child(tl)
	var vl := Label.new()
	vl.text = value_txt
	vl.add_theme_font_size_override("font_size", 21)
	vl.add_theme_color_override("font_color", accent)
	vb.add_child(vl)
	var sl := Label.new()
	sl.text = sub_txt
	sl.add_theme_font_size_override("font_size", 13)
	sl.add_theme_color_override("font_color", Color("475569"))
	vb.add_child(sl)
	card.add_child(vb)
	return card


func _health_bar_row(label_txt: String, norm_val: float, pct_txt: String, fill_col: Color) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	var row := HBoxContainer.new()
	var nl := Label.new()
	nl.text = label_txt
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nl.add_theme_font_size_override("font_size", 15)
	nl.add_theme_color_override("font_color", Color("1e293b"))
	row.add_child(nl)
	var pl := Label.new()
	pl.text = pct_txt
	pl.add_theme_font_size_override("font_size", 15)
	pl.add_theme_color_override("font_color", fill_col)
	row.add_child(pl)
	vb.add_child(row)
	vb.add_child(_styled_bar(norm_val, fill_col))
	return vb


func _styled_bar(norm_val: float, fill_col: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = clampf(norm_val, 0.0, 1.0)
	bar.show_percentage = false
	bar.custom_minimum_size.y = 12
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("e2e8f0")
	bg.set_corner_radius_all(6)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar


# --- WallpaperEngine ------------------------------------------------------------------

func _fill_wallpapers() -> void:
	var intro := Label.new()
	intro.text = "WallpaperEngine · Elige y aplica un fondo real para tu escritorio Windows XP."
	intro.add_theme_font_size_override("font_size", 17)
	intro.add_theme_color_override("font_color", Color("333333"))
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_win_body.add_child(intro)
	var gr := UiKit.grid(2)
	for wp: Dictionary in Catalog.WALLPAPERS:
		var wid: String = str(wp["id"])
		var wname: String = str(wp["name"])
		var base_price: int = int(wp["price"])
		var price: int = CountriesConfig.scaled_price(_country_id, base_price) if base_price > 0 else 0
		var is_owned: bool = (price == 0) or (wid in _wp_owned)
		var is_active: bool = (_wp_active == wid)
		var card := PanelContainer.new()
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color("eef8ec") if is_active else Color.WHITE
		csb.border_color = XP_GREEN if is_active else (XP_BLUE_LIGHT if is_owned else Color("aca899"))
		csb.set_border_width_all(3 if is_active else 2)
		csb.set_corner_radius_all(8)
		csb.set_content_margin_all(6)
		card.add_theme_stylebox_override("panel", csb)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 5)
		var thumb := TextureRect.new()
		thumb.texture = _load_wallpaper_tex(wid)
		thumb.custom_minimum_size = Vector2(0, 108)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		vb.add_child(thumb)
		var nm := Label.new()
		nm.text = wname
		nm.add_theme_font_size_override("font_size", 18)
		nm.add_theme_color_override("font_color", Color.BLACK)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(nm)
		var btn_txt := "✓ Activo" if is_active else ("Aplicar" if is_owned else "Comprar $%d" % price)
		var btn_col: Color = XP_GREEN if is_active else (XP_BLUE if is_owned else Color("d97706"))
		var btn := UiKit.chip(btn_txt, not is_active and (is_owned or _coins >= price), func() -> void:
			if is_active:
				return
			if is_owned:
				Sfx.play("click_soft")
				apply_wallpaper.emit(wid)
				_task_notice("Fondo aplicado: %s" % wname)
			elif _coins >= price:
				Sfx.play("coin")
				buy_wallpaper.emit(wid, price)
				_task_notice("¡Fondo comprado! -$%d" % price), btn_col)
		btn.disabled = is_active or (not is_owned and _coins < price)
		btn.add_theme_font_size_override("font_size", 17)
		if is_active:
			var done_sb := StyleBoxFlat.new()
			done_sb.bg_color = Color("cfeac8")
			done_sb.set_corner_radius_all(20)
			done_sb.set_content_margin_all(8)
			btn.add_theme_stylebox_override("disabled", done_sb)
			btn.add_theme_color_override("font_disabled_color", Color("25691a"))
		elif not is_owned and _coins < price:
			btn.add_theme_stylebox_override("disabled", btn.get_theme_stylebox("normal"))
			btn.add_theme_color_override("font_disabled_color", Color(UiKit.INK, 0.55))
		vb.add_child(btn)
		card.add_child(vb)
		gr.add_child(card)
	_win_body.add_child(gr)


# --- Proveedor X & mercado-oculto.xp (legacy Easter egg preserved) --------------------

func _fill_browser_proveedor() -> void:
	var head := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color("1e3a8a")
	hsb.set_corner_radius_all(8)
	hsb.set_content_margin_all(10)
	head.add_theme_stylebox_override("panel", hsb)
	var hvb := VBoxContainer.new()
	var ht := Label.new()
	ht.text = "PROVEEDOR X · Casas & Autos de Lujo"
	ht.add_theme_font_size_override("font_size", 21)
	ht.add_theme_color_override("font_color", Color("fde047"))
	hvb.add_child(ht)
	var hs := Label.new()
	hs.text = "Catálogo exclusivo en línea (solo exhibición, todo vuela en segundos)."
	hs.add_theme_font_size_override("font_size", 16)
	hs.add_theme_color_override("font_color", Color.WHITE)
	hs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hvb.add_child(hs)
	head.add_child(hvb)
	_win_body.add_child(head)

	var gr := UiKit.grid(2)
	for entry: Dictionary in PROVEEDOR_LISTINGS:
		var is_bought: bool = str(entry["status"]) == "bought"
		var card := PanelContainer.new()
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color("f8fafc")
		csb.border_color = Color("64748b") if is_bought else Color("dc2626")
		csb.set_border_width_all(2)
		csb.set_corner_radius_all(8)
		csb.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", csb)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		vb.add_child(_cat_badge("COMPRADO" if is_bought else "AGOTADO · SIN STOCK", Color("475569") if is_bought else Color("b91c1c")))
		var nm := Label.new()
		nm.text = str(entry["name"])
		nm.add_theme_font_size_override("font_size", 19)
		nm.add_theme_color_override("font_color", Color.BLACK)
		vb.add_child(nm)
		var pr := Label.new()
		pr.text = str(entry["price"])
		pr.add_theme_font_size_override("font_size", 18)
		pr.add_theme_color_override("font_color", Color("0f766e"))
		vb.add_child(pr)
		var ds := Label.new()
		ds.text = str(entry["desc"])
		ds.add_theme_font_size_override("font_size", 15)
		ds.add_theme_color_override("font_color", Color("475569"))
		ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(ds)
		var act_btn := UiKit.chip("Sin disponibilidad" if not is_bought else "Ya vendido", false, func() -> void:
			_task_notice("Sin stock · lista de espera #4,812"))
		act_btn.add_theme_font_size_override("font_size", 15)
		vb.add_child(act_btn)
		card.add_child(vb)
		gr.add_child(card)
	_win_body.add_child(gr)

	var shady := PanelContainer.new()
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color("fef2f2")
	ssb.border_color = Color("ef4444")
	ssb.set_border_width_all(2)
	ssb.set_corner_radius_all(8)
	ssb.set_content_margin_all(10)
	shady.add_theme_stylebox_override("panel", ssb)
	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 6)
	var stxt := Label.new()
	stxt.text = "¿Precios demasiado buenos para ser verdad? Enlace externo dudoso:"
	stxt.add_theme_font_size_override("font_size", 16)
	stxt.add_theme_color_override("font_color", Color("7f1d1d"))
	stxt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	svb.add_child(stxt)
	var sbtn := UiKit.chip("Abrir Importador Rápido (mercado-oculto.xp) →", true, func() -> void:
		Sfx.play("click_soft", -2.0, 0.75)
		_open_browser_site("seized"), Color("b91c1c"))
	sbtn.add_theme_font_size_override("font_size", 16)
	svb.add_child(sbtn)
	shady.add_child(svb)
	_win_body.add_child(shady)


func _fill_browser_seized() -> void:
	var box := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color("0f172a")
	bsb.border_color = Color("facc15")
	bsb.set_border_width_all(5)
	bsb.set_corner_radius_all(10)
	bsb.set_content_margin_all(14)
	box.add_theme_stylebox_override("panel", bsb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)

	var stamp_box := PanelContainer.new()
	stamp_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var stsb := StyleBoxFlat.new()
	stsb.bg_color = Color("dc2626")
	stsb.border_color = Color("facc15")
	stsb.set_border_width_all(3)
	stsb.set_corner_radius_all(6)
	stsb.content_margin_left = 18
	stsb.content_margin_right = 18
	stsb.content_margin_top = 4
	stsb.content_margin_bottom = 4
	stamp_box.add_theme_stylebox_override("panel", stsb)
	var slbl := Label.new()
	slbl.text = "⚠  INCAUTADO  ⚠"
	slbl.add_theme_font_size_override("font_size", 24)
	slbl.add_theme_color_override("font_color", Color("fef08a"))
	stamp_box.add_child(slbl)
	vb.add_child(stamp_box)

	var title := Label.new()
	title.text = "ESTE SITIO HA SIDO TUMBADO / INCAUTADO POR EL GOBIERNO"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", 23)
	title.add_theme_color_override("font_color", Color("fef08a"))
	vb.add_child(title)

	var sub := Label.new()
	sub.text = "Operación «Mansión Barata 2026»\nDepartamento Federal de Ofertas Demasiado Sospechosas"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_theme_font_size_override("font_size", 17)
	sub.add_theme_color_override("font_color", Color("f87171"))
	vb.add_child(sub)

	var msg := Label.new()
	msg.text = "Este dominio («Importador Rápido») vendía mansiones por $3, deportivos sin motor y yates inflables. Tanto la mercancía como el servidor con Windows XP fueron confiscados.\n\nMejor cierra esta pestaña antes de que te cobren impuestos por mirar."
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.add_theme_font_size_override("font_size", 17)
	msg.add_theme_color_override("font_color", Color("e2e8f0"))
	vb.add_child(msg)

	var exp_lbl := Label.new()
	exp_lbl.text = "Expediente oficial: EXP-XP-404-GATO"
	exp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	exp_lbl.add_theme_font_size_override("font_size", 15)
	exp_lbl.add_theme_color_override("font_color", Color("94a3b8"))
	vb.add_child(exp_lbl)

	var back := UiKit.chip("← Volver a Proveedor X", true, func() -> void:
		_open_browser_site("proveedor"), XP_BLUE)
	back.add_theme_font_size_override("font_size", 17)
	vb.add_child(back)

	box.add_child(vb)
	_win_body.add_child(box)


func _cat_badge(text: String, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color.WHITE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	l.add_theme_stylebox_override("normal", sb)
	return l


# --- Juegos XP ------------------------------------------------------------------------

func _fill_games() -> void:
	_add_card("Pulse Brick", "Rompe-ladrillos: arrastra la paleta. +$1 cada 4 ladrillos y premio por nivel: +$6, +$8 y +$10.")
	_brick = BrickGame.new()
	_brick.custom_minimum_size = Vector2(0, 290)
	_brick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brick.best = _brick_best
	_brick.reward.connect(_pay)
	_brick.state_changed.connect(func(_st: String) -> void: _update_brick_ui())
	_win_body.add_child(_brick)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	_brick_btn = UiKit.chip("Jugar", true, func() -> void:
		if _brick and is_instance_valid(_brick):
			_brick.start_game(), XP_GREEN)
	_brick_btn.add_theme_font_size_override("font_size", 18)
	brow.add_child(_brick_btn)
	_brick_lbl = UiKit.small("")
	_brick_lbl.add_theme_font_size_override("font_size", 18)
	_brick_lbl.add_theme_color_override("font_color", Color("333333"))
	_brick_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brick_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	brow.add_child(_brick_lbl)
	_win_body.add_child(brow)
	_update_brick_ui()

	_add_card("Tragaperras Web (casino-xp.xp)", "Máquina clásica de 3 rodillos con palanca y temas Día/Noche embebida en el navegador.")
	if _country_allows("slots"):
		_win_body.add_child(UiKit.chip("Abrir Tragaperras Web", true, func() -> void:
			_open_browser_site("casino"), Color("d83838")))
	else:
		var slot_na := UiKit.small("No disponible en esta zona")
		slot_na.add_theme_font_size_override("font_size", 17)
		slot_na.add_theme_color_override("font_color", Color("64748b"))
		_win_body.add_child(slot_na)

	_add_card("Bailar en la sala", "Pon música y usa las 19 animaciones Mixamo.")
	_win_body.add_child(UiKit.chip("Bailar", true, func() -> void:
		stop_track()
		launch_game.emit("dance"), Color("e070a8")))
	_add_card("Pelota en el patio", "Suma monedas dando toques en el patio.")
	_win_body.add_child(UiKit.chip("Ir al patio", true, func() -> void:
		stop_track()
		launch_game.emit("ball"), XP_GREEN))
	_add_card("Pulso rápido", "Cada 10 pulsaciones ganas +$2.")
	_reflex_lbl = UiKit.small("Pulso rápido: %d (récord %d)" % [_reflex_score, _reflex_best])
	_win_body.add_child(_reflex_lbl)
	_win_body.add_child(UiKit.chip("Pulsar", true, func() -> void:
		_reflex_score += 1
		_reflex_best = maxi(_reflex_best, _reflex_score)
		if _reflex_lbl and is_instance_valid(_reflex_lbl):
			_reflex_lbl.text = "Pulso rápido: %d (récord %d)" % [_reflex_score, _reflex_best]
		if _reflex_score % 10 == 0:
			Sfx.play("coin")
			_pay(2, "¡Pulso rápido! +$2"), XP_BLUE))


func _add_card(title: String, desc: String) -> void:
	var card := PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color.WHITE
	csb.border_color = Color("aca899")
	csb.set_border_width_all(2)
	csb.set_content_margin_all(8)
	card.add_theme_stylebox_override("panel", csb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_color", Color.BLACK)
	vb.add_child(t)
	var d := Label.new()
	d.text = desc
	d.add_theme_font_size_override("font_size", 17)
	d.add_theme_color_override("font_color", Color("333333"))
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(d)
	card.add_child(vb)
	_win_body.add_child(card)


func _stop_brick() -> void:
	if _brick and is_instance_valid(_brick):
		_brick.stop_game()


func _update_brick_ui() -> void:
	if _brick == null or not is_instance_valid(_brick):
		return
	_brick_best = maxi(_brick_best, _brick.best)
	if _brick_btn and is_instance_valid(_brick_btn):
		_brick_btn.text = "Jugar" if _brick.state == "idle" else "Reiniciar"
	if _brick_lbl and is_instance_valid(_brick_lbl):
		_brick_lbl.text = "Récord Pulse Brick: %d" % _brick_best


# --- Vector preview controls (no inner-class inheritance chains) ----------------------

class CarCardArt extends Control:
	var car_color: Color = Color("dc2626")
	var body_type: String = "coupe"

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 20.0 or h < 20.0:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color("e2e8f0"))
		draw_rect(Rect2(0.0, h * 0.62, w, h * 0.38), Color("cbd5e1"))
		var cx: float = w * 0.5
		var base_y: float = h * 0.72
		var cw: float = minf(w * 0.76, 170.0)
		var ch: float = h * 0.30
		# Sombra.
		draw_rect(Rect2(cx - cw * 0.46, base_y + 2.0, cw * 0.92, 6.0), Color(0.0, 0.0, 0.0, 0.25))
		# Carrocería inferior.
		draw_rect(Rect2(cx - cw * 0.48, base_y - ch, cw * 0.96, ch), car_color)
		draw_rect(Rect2(cx - cw * 0.48, base_y - ch, cw * 0.96, ch * 0.28), car_color.lightened(0.25))
		# Cabina según tipo.
		var cab_l: float = cx - cw * 0.26
		var cab_r: float = cx + cw * 0.24
		var cab_h: float = h * 0.26
		match body_type:
			"suv":
				cab_l = cx - cw * 0.40
				cab_r = cx + cw * 0.26
				cab_h = h * 0.32
			"hatch":
				cab_l = cx - cw * 0.34
				cab_r = cx + cw * 0.24
				cab_h = h * 0.28
			"sedan":
				cab_l = cx - cw * 0.28
				cab_r = cx + cw * 0.26
				cab_h = h * 0.26
		var cab_top: float = base_y - ch - cab_h
		var pts := PackedVector2Array([
			Vector2(cab_l, base_y - ch),
			Vector2(cab_l + 10.0, cab_top),
			Vector2(cab_r - 14.0, cab_top),
			Vector2(cab_r, base_y - ch),
		])
		draw_colored_polygon(pts, car_color.darkened(0.08))
		var win_pts := PackedVector2Array([
			Vector2(cab_l + 8.0, base_y - ch - 2.0),
			Vector2(cab_l + 14.0, cab_top + 4.0),
			Vector2(cab_r - 16.0, cab_top + 4.0),
			Vector2(cab_r - 6.0, base_y - ch - 2.0),
		])
		draw_colored_polygon(win_pts, Color("0f172a"))
		# Faro y piloto.
		draw_rect(Rect2(cx + cw * 0.42, base_y - ch * 0.72, 7.0, 5.0), Color("fef08a"))
		draw_rect(Rect2(cx - cw * 0.48, base_y - ch * 0.72, 6.0, 5.0), Color("f87171"))
		# Ruedas.
		var wr: float = minf(h * 0.17, 13.0)
		for wx: float in [cx - cw * 0.28, cx + cw * 0.28]:
			draw_circle(Vector2(wx, base_y - 1.0), wr, Color("0f172a"))
			draw_circle(Vector2(wx, base_y - 1.0), wr * 0.52, Color("cbd5e1"))
			draw_circle(Vector2(wx, base_y - 1.0), wr * 0.20, Color("475569"))


class PhoneCardArt extends Control:
	var phone_accent: Color = Color("0ea5e9")
	var is_pro: bool = false

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 20.0 or h < 20.0:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color("f1f5f9"))
		var ph: float = h * 0.86
		var pw: float = minf(ph * 0.52, w * 0.56)
		var x: float = (w - pw) * 0.5
		var y: float = (h - ph) * 0.5
		# Cuerpo exterior.
		draw_rect(Rect2(x - 2.0, y - 2.0, pw + 4.0, ph + 4.0), Color("1e293b"))
		draw_rect(Rect2(x, y, pw, ph), phone_accent.darkened(0.3))
		# Pantalla.
		var pad: float = 3.0
		draw_rect(Rect2(x + pad, y + pad, pw - pad * 2.0, ph - pad * 2.0), phone_accent.lightened(0.18))
		draw_rect(Rect2(x + pad, y + ph * 0.52, pw - pad * 2.0, ph * 0.44 - pad), phone_accent.darkened(0.12))
		# Brillo diagonal.
		draw_colored_polygon(PackedVector2Array([
			Vector2(x + pad, y + pad),
			Vector2(x + pw * 0.65, y + pad),
			Vector2(x + pad, y + ph * 0.48),
		]), Color(1.0, 1.0, 1.0, 0.22))
		# Notch o cámara.
		draw_rect(Rect2(x + pw * 0.34, y + pad + 2.0, pw * 0.32, 4.0), Color("0f172a"))
		# Módulo trasero decorativo Pro al lado.
		if is_pro:
			draw_circle(Vector2(x + pw - 9.0, y + 15.0), 3.0, Color("0f172a"))
			draw_circle(Vector2(x + pw - 9.0, y + 23.0), 3.0, Color("0f172a"))
			draw_circle(Vector2(x + pw - 9.0, y + 31.0), 3.0, Color("0f172a"))


## «Pulse Brick»: rompe-ladrillos 2D compacto que cabe dentro de la ventana XP.
class BrickGame extends Control:
	signal reward(amount: int, msg: String)
	signal state_changed(state: String)

	const COLS := 6
	const LEVELS := [
		{"name": "Muro", "reward": 6, "rows": ["######", "######", "######"]},
		{"name": "Tablero", "reward": 8, "rows": ["#.#.#.", ".#.#.#", "#.#.#.", ".#.#.#"]},
		{"name": "Pirámide", "reward": 10, "rows": ["..##..", ".####.", "######"]},
	]
	const HUD_H := 30.0
	const MARGIN := 10.0
	const GAP := 5.0
	const BALL_R := 7.0
	const PADDLE_H := 12.0
	const PADDLE_BOTTOM := 22.0
	const MAX_BOUNCE := 1.08
	const LIVES := 3
	const SERVE_AUTO := 1.3
	const ROW_COLORS := [Color("ff5f6d"), Color("ffb347"), Color("4fd18b"), Color("5aa9ff")]
	const BG := Color("0b1530")

	var best := 0
	var state := "idle"
	var score := 0
	var lives := LIVES
	var level := 1
	var broken_total := 0
	var _level_start := 0
	var _rows := 3
	var _alive: Array[bool] = []
	var _flash: Array[float] = []
	var _ball := Vector2.ZERO
	var _vel := Vector2.ZERO
	var _speed := 300.0
	var _paddle_x := -1.0
	var _target_x := -1.0
	var _state_t := 0.0
	var _parts: Array[Dictionary] = []
	var _trail: Array[Vector2] = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE
		clip_contents = true
		_reset_bricks()

	func start_game() -> void:
		score = 0
		lives = LIVES
		level = 1
		broken_total = 0
		_level_start = 0
		_parts.clear()
		_reset_bricks()
		_serve()
		Sfx.play("click_soft")
		state_changed.emit(state)

	func stop_game() -> void:
		if state != "idle":
			state = "idle"
			_vel = Vector2.ZERO
			_state_t = 0.0
			state_changed.emit(state)
		queue_redraw()

	func level_info() -> Dictionary:
		return LEVELS[(level - 1) % LEVELS.size()]

	func bricks_left() -> int:
		return _alive.count(true)

	func _reset_bricks() -> void:
		_alive.clear()
		_flash.clear()
		var rows: Array = level_info()["rows"]
		_rows = rows.size()
		for row: String in rows:
			for c in COLS:
				_alive.append(row[c] == "#")
				_flash.append(0.0)

	func _paddle_w() -> float:
		return clampf(size.x * 0.2, 70.0, 140.0)

	func _paddle_y() -> float:
		return size.y - PADDLE_BOTTOM

	func _brick_h() -> float:
		return clampf(size.y * 0.065, 14.0, 24.0)

	func _brick_rect(idx: int) -> Rect2:
		var col := idx % COLS
		var row := floori(float(idx) / COLS)
		var bw := (size.x - MARGIN * 2.0 - GAP * (COLS - 1)) / COLS
		var bh := _brick_h()
		return Rect2(MARGIN + col * (bw + GAP), HUD_H + 10.0 + row * (bh + GAP), bw, bh)

	func _base_speed() -> float:
		return clampf(size.y * 1.05, 240.0, 480.0) * minf(1.0 + 0.16 * (level - 1), 1.6)

	func _serve() -> void:
		state = "serve"
		_state_t = 0.0
		_vel = Vector2.ZERO
		_trail.clear()
		if _paddle_x < 0.0:
			_paddle_x = size.x * 0.5
			_target_x = _paddle_x
		_ball = Vector2(_paddle_x, _paddle_y() - BALL_R - 1.0)

	func _launch() -> void:
		_speed = _base_speed()
		var a := randf_range(-0.35, 0.35)
		_vel = Vector2(sin(a), -cos(a)) * _speed
		state = "play"
		_state_t = 0.0
		Sfx.play("ball", -4.0, 1.25)
		state_changed.emit(state)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				_pointer(mb.position.x, true)
			accept_event()
		elif event is InputEventMouseMotion:
			_pointer((event as InputEventMouseMotion).position.x, false)
			accept_event()
		elif event is InputEventScreenTouch:
			var st := event as InputEventScreenTouch
			if st.pressed:
				_pointer(st.position.x, true)
			accept_event()
		elif event is InputEventScreenDrag:
			_pointer((event as InputEventScreenDrag).position.x, false)
			accept_event()

	func _pointer(x: float, pressed: bool) -> void:
		_target_x = x
		if not pressed:
			return
		if state == "serve":
			_launch()
		elif (state == "idle" or state == "over") and _state_t > 0.8:
			start_game()

	func _process(delta: float) -> void:
		if not is_visible_in_tree() or size.x < 40.0 or size.y < 80.0:
			return
		var dt := minf(delta, 0.05)
		_state_t += dt
		var kdir := 0.0
		if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
			kdir -= 1.0
		if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
			kdir += 1.0
		if _paddle_x < 0.0:
			_paddle_x = size.x * 0.5
			_target_x = _paddle_x
		if kdir != 0.0:
			_target_x = _paddle_x + kdir * 40.0
		var half := _paddle_w() * 0.5
		_target_x = clampf(_target_x, half, size.x - half)
		_paddle_x = lerpf(_paddle_x, _target_x, 1.0 - exp(-28.0 * dt))
		_paddle_x = clampf(_paddle_x, half, size.x - half)
		for i in _flash.size():
			_flash[i] = maxf(0.0, _flash[i] - dt * 4.0)
		_update_parts(dt)
		match state:
			"serve":
				_ball = Vector2(_paddle_x, _paddle_y() - BALL_R - 1.0)
				if _state_t > SERVE_AUTO:
					_launch()
			"play":
				var steps := clampi(ceili(_speed * dt / (BALL_R * 0.5)), 1, 24)
				var h := dt / float(steps)
				for _i in steps:
					if state != "play":
						break
					_step(h)
				_trail.push_front(_ball)
				if _trail.size() > 5:
					_trail.pop_back()
			"clear":
				if _state_t > 1.4:
					level += 1
					_level_start = broken_total
					_reset_bricks()
					_serve()
					state_changed.emit(state)
		queue_redraw()

	func _step(h: float) -> void:
		_ball += _vel * h
		if _ball.x < BALL_R:
			_ball.x = BALL_R
			_vel.x = absf(_vel.x)
		elif _ball.x > size.x - BALL_R:
			_ball.x = size.x - BALL_R
			_vel.x = -absf(_vel.x)
		if _ball.y < HUD_H + BALL_R:
			_ball.y = HUD_H + BALL_R
			_vel.y = absf(_vel.y)
		if _ball.y > size.y + BALL_R:
			lives -= 1
			Sfx.play("ball", -2.0, 0.7)
			if lives <= 0:
				state = "over"
				_state_t = 0.0
				best = maxi(best, score)
				state_changed.emit(state)
			else:
				_serve()
			return
		var pw := _paddle_w()
		var prect := Rect2(_paddle_x - pw * 0.5, _paddle_y(), pw, PADDLE_H)
		var pc := _circle_vs_rect(_ball, BALL_R, prect)
		if not pc.is_empty() and _vel.y > 0.0:
			var n: Vector2 = pc["n"]
			if n.y < -0.3:
				var u := clampf((_ball.x - _paddle_x) / (pw * 0.5), -1.0, 1.0)
				var ang := u * MAX_BOUNCE
				_vel = Vector2(sin(ang), -cos(ang)) * _speed
				_ball.y = prect.position.y - BALL_R - 0.5
				Sfx.play("ball", -5.0, 1.15 + absf(u) * 0.15)
			else:
				_resolve(pc)
		for i in _alive.size():
			if not _alive[i]:
				continue
			var bc := _circle_vs_rect(_ball, BALL_R, _brick_rect(i))
			if bc.is_empty():
				continue
			_resolve(bc)
			_break_brick(i)
			break
		_keep_vertical()

	func _keep_vertical() -> void:
		if _vel == Vector2.ZERO:
			return
		var min_vy := _speed * 0.3
		if absf(_vel.y) < min_vy:
			_vel.y = min_vy if _vel.y >= 0.0 else -min_vy
			_vel = _vel.normalized() * _speed

	func _resolve(col: Dictionary) -> void:
		var n: Vector2 = col["n"]
		var pen: float = col["pen"]
		_ball += n * (pen + 0.01)
		var vn := _vel.dot(n)
		if vn < 0.0:
			_vel -= n * (2.0 * vn)

	func _circle_vs_rect(c: Vector2, r: float, rect: Rect2) -> Dictionary:
		var q := Vector2(clampf(c.x, rect.position.x, rect.end.x), clampf(c.y, rect.position.y, rect.end.y))
		var d := c - q
		var dist2 := d.length_squared()
		if dist2 > r * r:
			return {}
		var center := rect.get_center()
		var half := rect.size * 0.5
		var off := c - center
		var in_x := absf(off.x) <= half.x
		var in_y := absf(off.y) <= half.y
		if not in_x and not in_y and dist2 > 0.000001:
			var dist := sqrt(dist2)
			return {"n": d / dist, "pen": r - dist}
		var ox := half.x + r - absf(off.x)
		var oy := half.y + r - absf(off.y)
		if ox < oy:
			return {"n": Vector2(1.0 if off.x >= 0.0 else -1.0, 0.0), "pen": ox}
		return {"n": Vector2(0.0, 1.0 if off.y >= 0.0 else -1.0), "pen": oy}

	func _break_brick(i: int) -> void:
		_alive[i] = false
		_flash[i] = 1.0
		var row := floori(float(i) / COLS)
		score += 10 + 5 * (_rows - 1 - row)
		best = maxi(best, score)
		broken_total += 1
		var rect := _brick_rect(i)
		var col: Color = ROW_COLORS[row % ROW_COLORS.size()]
		for _k in 9:
			_parts.append({"p": rect.get_center() + Vector2(randf_range(-rect.size.x, rect.size.x) * 0.4, randf_range(-4.0, 4.0)),
				"v": Vector2(randf_range(-110.0, 110.0), randf_range(-150.0, 30.0)), "life": randf_range(0.35, 0.6), "c": col})
		_speed = minf(_speed * 1.015, _base_speed() * 1.45)
		if _vel.length_squared() > 0.0:
			_vel = _vel.normalized() * _speed
		Sfx.play("ball", -6.0, 1.0 + 0.12 * (_rows - 1 - row))
		if not _alive.has(true):
			state = "clear"
			_state_t = 0.0
			Sfx.play("slot_win", -1.0)
			var prize: int = int(level_info()["reward"])
			reward.emit(prize, "¡Nivel %d despejado! +$%d" % [level, prize])
			state_changed.emit(state)
		elif broken_total % 4 == 0:
			Sfx.play("coin", -3.0)
			reward.emit(1, "¡%d ladrillos! +$1" % broken_total)

	func _update_parts(dt: float) -> void:
		if _parts.is_empty():
			return
		var keep: Array[Dictionary] = []
		for pt: Dictionary in _parts:
			var life: float = float(pt["life"]) - dt
			if life <= 0.0:
				continue
			var v: Vector2 = pt["v"]
			v.y += 420.0 * dt
			var p: Vector2 = pt["p"]
			pt["p"] = p + v * dt
			pt["v"] = v
			pt["life"] = life
			keep.append(pt)
		_parts = keep

	func _draw() -> void:
		var w := size.x
		var hgt := size.y
		draw_rect(Rect2(Vector2.ZERO, size), BG)
		for k in 6:
			draw_rect(Rect2(0.0, hgt * k / 6.0, w, hgt / 6.0), Color(0.15, 0.3, 0.75, 0.025 * k))
		for gx in range(1, 8):
			draw_line(Vector2(w * gx / 8.0, HUD_H), Vector2(w * gx / 8.0, hgt), Color(1, 1, 1, 0.03), 1.0)
		var font := get_theme_default_font()
		draw_rect(Rect2(0.0, 0.0, w, HUD_H), Color(0.0, 0.0, 0.0, 0.4))
		draw_string(font, Vector2(8.0, 21.0), "Puntos %d" % score, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("ffe66d"))
		draw_string(font, Vector2(0.0, 21.0), "Nivel %d · %s · Récord %d" % [level, level_info()["name"], best], HORIZONTAL_ALIGNMENT_CENTER, w, 15, Color("dce9ff"))
		for l in LIVES:
			var on := l < lives
			draw_circle(Vector2(w - 16.0 - l * 18.0, HUD_H * 0.5), 6.0, Color("ff5f6d") if on else Color(1, 1, 1, 0.15))
		for i in _alive.size():
			var rect := _brick_rect(i)
			var row := floori(float(i) / COLS)
			var col: Color = ROW_COLORS[row % ROW_COLORS.size()]
			if _alive[i]:
				draw_rect(rect, col)
				draw_rect(Rect2(rect.position, Vector2(rect.size.x, rect.size.y * 0.32)), col.lightened(0.35))
				draw_rect(Rect2(rect.position + Vector2(0.0, rect.size.y - 2.0), Vector2(rect.size.x, 2.0)), col.darkened(0.35))
			elif _flash[i] > 0.0:
				var f: float = _flash[i]
				draw_rect(rect.grow(4.0 * (1.0 - f)), Color(1.0, 1.0, 1.0, 0.5 * f), false, 2.0)
		for pt: Dictionary in _parts:
			var c: Color = pt["c"]
			c.a = clampf(float(pt["life"]) * 2.0, 0.0, 1.0)
			var pp: Vector2 = pt["p"]
			draw_rect(Rect2(pp - Vector2(2.5, 2.5), Vector2(5.0, 5.0)), c)
		var pw := _paddle_w()
		var px := _paddle_x if _paddle_x >= 0.0 else w * 0.5
		var prect := Rect2(px - pw * 0.5, _paddle_y(), pw, PADDLE_H)
		draw_rect(Rect2(prect.position + Vector2(PADDLE_H * 0.5, 0.0), Vector2(pw - PADDLE_H, PADDLE_H)), Color("3b84f0"))
		draw_circle(prect.position + Vector2(PADDLE_H * 0.5, PADDLE_H * 0.5), PADDLE_H * 0.5, Color("3b84f0"))
		draw_circle(prect.position + Vector2(pw - PADDLE_H * 0.5, PADDLE_H * 0.5), PADDLE_H * 0.5, Color("3b84f0"))
		draw_rect(Rect2(prect.position + Vector2(PADDLE_H * 0.5, 2.0), Vector2(pw - PADDLE_H, 3.0)), Color(1, 1, 1, 0.55))
		if state == "serve" or state == "play":
			for k in _trail.size():
				draw_circle(_trail[k], BALL_R * (1.0 - 0.15 * k), Color(1.0, 0.95, 0.7, 0.18 - 0.03 * k))
			draw_circle(_ball, BALL_R, Color.WHITE)
			draw_circle(_ball + Vector2(-2.0, -2.0), BALL_R * 0.35, Color(1, 1, 1, 0.9))
		var msg := ""
		match state:
			"idle":
				msg = "Pulse Brick · Toca JUGAR"
			"serve":
				if level > 1 and broken_total == _level_start:
					msg = "Nivel %d · %s · ¡más rápido!" % [level, level_info()["name"]]
				elif score == 0:
					msg = "Arrastra la paleta · toca para sacar"
			"clear":
				msg = "¡Nivel %d despejado! +$%d" % [level, int(level_info()["reward"])]
			"over":
				msg = "¡Fin! %d puntos · Reiniciar" % score
		if msg != "":
			var my := hgt * 0.62
			draw_rect(Rect2(0.0, my - 24.0, w, 34.0), Color(0.0, 0.0, 0.0, 0.45))
			draw_string(font, Vector2(0.0, my), msg, HORIZONTAL_ALIGNMENT_CENTER, w, 18, Color.WHITE)
