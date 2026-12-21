class_name LedDisplay
extends Control

## Classic 3-digit red 7-segment LED counter for mines remaining and elapsed seconds.

const COLOR_BG := Color("#101216")
const COLOR_BORDER_DARK := Color("#6E747E")
const COLOR_BORDER_LIGHT := Color("#F2F4F7")
const COLOR_SEG_ON := Color("#FF2B2B")
const COLOR_SEG_OFF := Color("#380B0D")

# Segment bit order: 0:A(top), 1:B(tr), 2:C(br), 3:D(bot), 4:E(bl), 5:F(tl), 6:G(mid)
const DIGIT_MASKS := {
	"0": 0b0111111,
	"1": 0b0000110,
	"2": 0b1011011,
	"3": 0b1001111,
	"4": 0b1100110,
	"5": 0b1101101,
	"6": 0b1111101,
	"7": 0b0000111,
	"8": 0b1111111,
	"9": 0b1101111,
	"-": 0b1000000,
	" ": 0b0000000,
}

var value: int = 0:
	set(v):
		var clamped := clampi(v, -99, 999)
		if value != clamped:
			value = clamped
			queue_redraw()


func _ready() -> void:
	custom_minimum_size = Vector2(78, 42)


func _format_value() -> String:
	if value < 0:
		return "-%02d" % absi(value)
	return "%03d" % value


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, COLOR_BG, true)

	# Subtle 2px sunken bezel around the LED display
	var b := 2.0
	draw_line(Vector2(0, 0), Vector2(size.x, 0), COLOR_BORDER_DARK, b)
	draw_line(Vector2(0, 0), Vector2(0, size.y), COLOR_BORDER_DARK, b)
	draw_line(Vector2(0, size.y - 1.0), Vector2(size.x, size.y - 1.0), COLOR_BORDER_LIGHT, b)
	draw_line(Vector2(size.x - 1.0, 0), Vector2(size.x - 1.0, size.y), COLOR_BORDER_LIGHT, b)

	var text := _format_value()
	var pad_x := 8.0
	var pad_y := 6.0
	var gap := 6.0
	var avail_w := size.x - pad_x * 2.0 - gap * 2.0
	var digit_w := avail_w / 3.0
	var digit_h := size.y - pad_y * 2.0

	for i in range(3):
		var ch := text.substr(i, 1)
		var mask: int = DIGIT_MASKS.get(ch, 0)
		var dx := pad_x + i * (digit_w + gap)
		_draw_digit(Rect2(dx, pad_y, digit_w, digit_h), mask)


func _draw_digit(rect: Rect2, mask: int) -> void:
	var x := rect.position.x
	var y := rect.position.y
	var w := rect.size.x
	var h := rect.size.y
	var t := maxf(2.4, w * 0.18)
	var half_h := h * 0.5
	var gap_v := 0.8
	var h_x := x + t * 0.65
	var h_w := w - t * 1.3
	var v_h := maxf(2.0, half_h - t * 1.5 - gap_v * 2.0)

	var segments: Array[Rect2] = [
		Rect2(h_x, y, h_w, t),                                           # A: top
		Rect2(x + w - t, y + t + gap_v, t, v_h),                         # B: top-right
		Rect2(x + w - t, y + half_h + t * 0.5 + gap_v, t, v_h),          # C: bottom-right
		Rect2(h_x, y + h - t, h_w, t),                                   # D: bottom
		Rect2(x, y + half_h + t * 0.5 + gap_v, t, v_h),                  # E: bottom-left
		Rect2(x, y + t + gap_v, t, v_h),                                 # F: top-left
		Rect2(h_x, y + half_h - t * 0.5, h_w, t),                        # G: middle
	]

	for seg_idx in range(7):
		var is_on := (mask & (1 << seg_idx)) != 0
		draw_rect(segments[seg_idx], COLOR_SEG_ON if is_on else COLOR_SEG_OFF, true)
