class_name NetAbilityBar
extends Control

# Barra de habilidades da arma (acima da hotbar). Estado vem do servidor (ab_sync).

const SLOT := 60.0
const GAP := 8.0
const BOTTOM_MARGIN := 110.0
const KEY_LABELS := ["Q", "R", "T", "F", "G"]

var blocked: Callable = Callable()
var _ids: Array = []
var _charges: Array = []
var _recover: Array = []
var _stamp := 0.0
var _timer := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w := 5.0 * SLOT + 4.0 * GAP
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -w * 0.5
	offset_right = w * 0.5
	offset_top = -BOTTOM_MARGIN - SLOT
	offset_bottom = -BOTTOM_MARGIN
	visible = false


func update_state(ids: Array, charges: Array, recover: Array) -> void:
	_ids = ids
	_charges = charges
	_recover = recover
	_stamp = Time.get_ticks_msec() / 1000.0
	_refresh()


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.05
	_refresh()


func _refresh() -> void:
	var hide_it: bool = blocked.is_valid() and bool(blocked.call())
	visible = not hide_it and not _ids.is_empty()
	if visible:
		queue_redraw()


func _draw() -> void:
	var font: Font = FantasyTheme.sans()
	var age := Time.get_ticks_msec() / 1000.0 - _stamp
	for i in _ids.size():
		var a := AbilityData.by_id(String(_ids[i]))
		if a == null:
			continue
		var r := Rect2(i * (SLOT + GAP), 0.0, SLOT, SLOT)
		var charge := float(_charges[i])
		var rec := maxf(float(_recover[i]) - age, 0.0)
		draw_style_box(FantasyTheme.panel(), r)
		draw_multiline_string(font, r.position + Vector2(2.0, SLOT * 0.5 - 2.0), a.label(),
			HORIZONTAL_ALIGNMENT_CENTER, SLOT - 4.0, 12, 2, FantasyTheme.TEXT)
		draw_string(font, r.position + Vector2(5.0, 15.0), KEY_LABELS[i],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, FantasyTheme.ACCENT)
		if charge < 1.0:
			draw_rect(Rect2(r.position.x, r.position.y, SLOT, SLOT * (1.0 - charge)), Color(0.0, 0.02, 0.06, 0.7))
			draw_rect(Rect2(r.position.x, r.position.y + SLOT - 4.0, SLOT * charge, 4.0), FantasyTheme.GOLD)
			if rec > 0.0:
				draw_string(font, r.position + Vector2(0.0, SLOT * 0.5 + 8.0), "%.1f" % rec,
					HORIZONTAL_ALIGNMENT_CENTER, SLOT, 18, FantasyTheme.TEXT)
		else:
			draw_rect(r, FantasyTheme.GOLD, false, 2.0)
