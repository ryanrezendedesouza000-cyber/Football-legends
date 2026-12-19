extends Control
# HUD: placar, menu inicial e controles de toque (analogico + botoes)

signal pressed(action: String)

const GOLD := Color(0.9, 0.72, 0.28)
const BTN_COLORS := {
	"shoot": Color(0.95, 0.25, 0.3),
	"pass": Color(0.95, 0.4, 0.8),
	"lob": Color(0.2, 0.85, 0.7),
	"run": Color(0.95, 0.75, 0.3),
	"night": Color(1, 1, 1),
	"quality": Color(1, 1, 1),
}

var move := Vector2.ZERO
var run := false
var screen := "menu"
var score: Array = [0, 0]
var clock := "0'"
var message := ""
var quality_name := "Alto"
var night := true
var touches := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_d: float) -> void:
	queue_redraw()


func _vs() -> Vector2:
	return get_viewport_rect().size


func _buttons() -> Array:
	var v := _vs()
	var s := v.y / 1080.0
	return [
		{"n": "shoot", "c": Vector2(v.x - 150 * s, v.y - 200 * s), "r": 85 * s, "l": "CHUTE"},
		{"n": "pass", "c": Vector2(v.x - 340 * s, v.y - 140 * s), "r": 75 * s, "l": "PASSE"},
		{"n": "lob", "c": Vector2(v.x - 250 * s, v.y - 370 * s), "r": 70 * s, "l": "LANÇ."},
		{"n": "run", "c": Vector2(v.x - 430 * s, v.y - 330 * s), "r": 65 * s, "l": "CORRER"},
		{"n": "night", "c": Vector2(v.x - 80 * s, 70 * s), "r": 45 * s, "l": "D/N"},
		{"n": "quality", "c": Vector2(v.x - 200 * s, 70 * s), "r": 45 * s, "l": "GFX"},
	]


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		var t: InputEventScreenTouch = e
		if t.pressed:
			_down(t.index, t.position)
		else:
			_up(t.index)
	elif e is InputEventScreenDrag:
		var d: InputEventScreenDrag = e
		_drag(d.index, d.position)


func _down(i: int, p: Vector2) -> void:
	var v := _vs()
	for b in _buttons():
		var top: bool = b.n == "night" or b.n == "quality"
		if screen != "play" and not top:
			continue
		if p.distance_to(b.c) <= b.r * 1.15:
			if b.n == "run":
				touches[i] = {"kind": "run"}
				run = true
			else:
				touches[i] = {"kind": "btn"}
				pressed.emit(b.n)
			return
	if screen != "play":
		pressed.emit("start")
		return
	if p.x < v.x * 0.5:
		for k in touches:
			if touches[k].kind == "stick":
				return
		touches[i] = {"kind": "stick", "origin": p, "pos": p}


func _drag(i: int, p: Vector2) -> void:
	if not touches.has(i):
		return
	var t: Dictionary = touches[i]
	if t.kind == "stick":
		t.pos = p
		var radius := 110.0 * (_vs().y / 1080.0)
		move = ((p - t.origin) / radius).limit_length(1.0)


func _up(i: int) -> void:
	if not touches.has(i):
		return
	var t: Dictionary = touches[i]
	if t.kind == "stick":
		move = Vector2.ZERO
	elif t.kind == "run":
		run = false
	touches.erase(i)


func _text(s: String, center: Vector2, size: int, col: Color, width := 1400.0) -> void:
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(center.x - width * 0.5, center.y + size * 0.35), s, HORIZONTAL_ALIGNMENT_CENTER, width, size, col)


func _draw() -> void:
	var v := _vs()
	var s := v.y / 1080.0

	if screen == "menu":
		draw_rect(Rect2(Vector2.ZERO, v), Color(0, 0, 0, 0.5))
		_text("FOOTBALL", Vector2(v.x * 0.5, v.y * 0.28), int(150 * s), Color(0.95, 0.95, 0.95))
		_text("LEGENDS", Vector2(v.x * 0.5, v.y * 0.28 + 150 * s), int(150 * s), GOLD)
		var a := 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.004)
		_text("TOQUE PARA JOGAR", Vector2(v.x * 0.5, v.y * 0.78), int(54 * s), Color(1, 1, 1, a))
	elif screen == "end":
		draw_rect(Rect2(Vector2.ZERO, v), Color(0, 0, 0, 0.55))
		_text(message, Vector2(v.x * 0.5, v.y * 0.4), int(100 * s), GOLD)
		_text("Toque para jogar de novo", Vector2(v.x * 0.5, v.y * 0.65), int(48 * s), Color.WHITE)
	else:
		var bar := Rect2(v.x * 0.5 - 260 * s, 20 * s, 520 * s, 70 * s)
		draw_rect(bar, Color(0, 0, 0, 0.65))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x, 4 * s)), GOLD)
		var txt := "CASA  %d x %d  VIS    %s" % [score[0], score[1], clock]
		_text(txt, bar.position + Vector2(bar.size.x * 0.5, 40 * s), int(32 * s), Color.WHITE, bar.size.x)
		if message != "":
			_text(message, Vector2(v.x * 0.5 + 4 * s, v.y * 0.35 + 4 * s), int(120 * s), Color(0, 0, 0, 0.7))
			_text(message, Vector2(v.x * 0.5, v.y * 0.35), int(120 * s), GOLD)
		# analogico virtual
		var origin := Vector2(230 * s, v.y - 230 * s)
		var knob := origin
		for k in touches:
			var t: Dictionary = touches[k]
			if t.kind == "stick":
				origin = t.origin
				knob = origin + move * 110 * s
		draw_circle(origin, 120 * s, Color(1, 1, 1, 0.10))
		draw_arc(origin, 120 * s, 0, TAU, 48, Color(1, 1, 1, 0.35), 3 * s)
		draw_circle(knob, 55 * s, Color(1, 1, 1, 0.35))

	for b in _buttons():
		var top: bool = b.n == "night" or b.n == "quality"
		if screen != "play" and not top:
			continue
		var col: Color = BTN_COLORS.get(b.n, Color.WHITE)
		var active: bool = b.n == "run" and run
		draw_circle(b.c, b.r, Color(col.r, col.g, col.b, 0.45 if active else 0.18))
		draw_arc(b.c, b.r, 0, TAU, 48, Color(col.r, col.g, col.b, 0.9), 4 * s)
		_text(b.l, b.c, int(b.r * 0.34), Color.WHITE, b.r * 2.0)
	_text(quality_name, Vector2(v.x - 200 * s, 135 * s), int(26 * s), Color.WHITE, 200 * s)
	_text("NOITE" if night else "DIA", Vector2(v.x - 80 * s, 135 * s), int(26 * s), Color.WHITE, 160 * s)
