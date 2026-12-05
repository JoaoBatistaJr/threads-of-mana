class_name NetStationWindow
extends GameWindow

# Janela de bancada (fogueira etc.): mesma lista de receitas da aba Criação, filtrada pela bancada.

signal craft_request(recipe_id: String, qty: int, station: String)

const SIZE := Vector2(780, 540)

var page := NetCraftPage.new()


func _init() -> void:
	super("Bancada", SIZE)
	theme = UiTheme.make_theme()
	page.craft_request.connect(func(r: String, q: int, s: String): craft_request.emit(r, q, s))
	body.add_child(page)


func open_for(station: String, title: String, recipes: Array, inv: InventoryComponent, level_fn: Callable) -> void:
	set_title(title)
	page.setup(station, recipes, inv, level_fn)
	var vp := get_viewport_rect().size
	custom_minimum_size = SIZE
	size = SIZE
	place_at(((vp - SIZE) * 0.5).floor())
	open()
