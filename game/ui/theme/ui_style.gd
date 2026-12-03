class_name UIStyle

static func panel() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.08, 0.08, 0.1, 0.96)
	s.border_color = Color(0.6, 0.5, 0.2)
	s.set_border_width_all(2)
	s.set_corner_radius_all(4)
	s.set_content_margin_all(12)
	return s

static func slot(border: Color, highlighted: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.2, 0.2, 0.25, 1.0) if highlighted else Color(0.12, 0.12, 0.15, 1.0)
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(3)
	return s

static func focus() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.draw_center = false
	s.border_color = Color(1.0, 0.85, 0.3)
	s.set_border_width_all(3)
	s.set_corner_radius_all(3)
	return s
