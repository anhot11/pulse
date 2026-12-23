class_name PowerFx
extends Control
## Encendido y apagado de pantallas (PC y TV): línea de tubo que se abre o se cierra y, en la
## PC, arranque y cierre de sesión. Se pone encima de la pantalla y bloquea los toques mientras.

enum Step { NONE, BOOT, OPEN, BYE, CLOSE }

const BOOT_TIME := 2.4
const OPEN_TIME := 0.45
const BYE_TIME := 0.9
const CLOSE_TIME := 0.5

## Sin animación: `skip` para todas las pantallas (autotest), `instant` para la próxima vez.
static var skip := false
var instant := false
var step := Step.NONE
var _t := 0.0
var _done := Callable()
var _pc := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	set_process(false)


## Enciende la pantalla; `pc` añade el arranque del sistema. `done` se llama al terminar.
func turn_on(pc: bool, done := Callable()) -> void:
	_pc = pc
	_begin(Step.BOOT if pc else Step.OPEN, done)


## Apaga la pantalla; `pc` se despide antes de cerrar.
func turn_off(pc: bool, done := Callable()) -> void:
	if step in [Step.BYE, Step.CLOSE]:
		return
	_pc = pc
	_begin(Step.BYE if pc else Step.CLOSE, done)


## Corta la animación en curso sin avisar (la pantalla se cerró por otra vía).
func cancel() -> void:
	step = Step.NONE
	_done = Callable()
	visible = false
	set_process(false)


func busy() -> bool:
	return step != Step.NONE


func _begin(s: Step, done: Callable) -> void:
	_done = done
	if instant or skip:
		instant = false
		_finish()
		return
	step = s
	_t = 0.0
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)
	queue_redraw()


func _finish() -> void:
	step = Step.NONE
	visible = false
	set_process(false)
	var cb := _done
	_done = Callable()
	if cb.is_valid():
		cb.call()


func _process(delta: float) -> void:
	_t += minf(delta, 0.1)
	match step:
		Step.BOOT:
			if _t >= BOOT_TIME:
				_next(Step.OPEN)
		Step.BYE:
			if _t >= BYE_TIME:
				_next(Step.CLOSE)
		Step.OPEN:
			if _t >= OPEN_TIME:
				_finish()
				return
		Step.CLOSE:
			if _t >= CLOSE_TIME:
				_finish()
				return
	queue_redraw()


func _next(s: Step) -> void:
	step = s
	_t = 0.0


func _draw() -> void:
	match step:
		Step.BOOT:
			_draw_boot()
		Step.BYE:
			draw_rect(Rect2(Vector2.ZERO, size), Color("1b4fb8"))
			_text("Cerrando sesión…", size.y * 0.5, 30, Color.WHITE)
		Step.OPEN:
			_draw_tube(smoothstep(0.0, 1.0, _t / OPEN_TIME))
		Step.CLOSE:
			_draw_tube(1.0 - smoothstep(0.0, 1.0, _t / CLOSE_TIME))


func _draw_boot() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	if _t < 0.35:
		return
	var c := size * 0.5 - Vector2(0.0, 40.0)
	var cols: Array[Color] = [Color("f25022"), Color("7fba00"), Color("00a4ef"), Color("ffb900")]
	for i in 4:
		draw_rect(Rect2(c + Vector2(-34.0 + 36.0 * float(i % 2), -52.0 + 36.0 * float(i / 2)), Vector2(32.0, 32.0)), cols[i])
	_text("Pulse XP", c.y + 62.0, 34, Color.WHITE)
	var bar := Rect2(size.x * 0.5 - 100.0, c.y + 92.0, 200.0, 18.0)
	draw_rect(bar, Color("6b7280"), false, 2.0)
	# Tres bloques que cruzan la barra, como en el arranque clásico.
	for i in 3:
		var x := fmod(_t * 150.0 + float(i) * 18.0, 240.0) - 30.0
		if x > 0.0 and x < 184.0:
			draw_rect(Rect2(bar.position + Vector2(x + 3.0, 4.0), Vector2(13.0, 10.0)), Color("3b84f0"))


## k = 0 pantalla negra con el punto del tubo; k = 1 imagen completa.
func _draw_tube(k: float) -> void:
	var wide := clampf(k / 0.35, 0.0, 1.0)
	var tall := clampf((k - 0.35) / 0.65, 0.0, 1.0)
	var half := size.y * 0.5 * tall
	draw_rect(Rect2(0.0, 0.0, size.x, size.y * 0.5 - half), Color.BLACK)
	draw_rect(Rect2(0.0, size.y * 0.5 + half, size.x, size.y * 0.5 - half), Color.BLACK)
	if tall > 0.0:
		draw_rect(Rect2(0.0, size.y * 0.5 - half, size.x, half * 2.0), Color(1.0, 1.0, 1.0, 0.75 * (1.0 - tall)))
	else:
		var w := size.x * 0.5 * wide
		draw_rect(Rect2(size.x * 0.5 - w, size.y * 0.5 - 2.0, w * 2.0, 4.0), Color(0.9, 0.96, 1.0, wide))


func _text(txt: String, y: float, px: int, col: Color) -> void:
	draw_string(UiKit.font(), Vector2(0.0, y), txt, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, col)
