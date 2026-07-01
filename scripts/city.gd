extends Node2D

signal city_state_changed(ui_state: Dictionary)

enum Mode {
	PLANNING,
	BUILDING
}

enum Zone {
	EMPTY,
	RESIDENTIAL,
	COMMERCIAL,
	PARK
}

const SCREEN_SIZE := Vector2(390, 844)
const GRID_WIDTH := 4
const GRID_HEIGHT := 5
const CELL_SIZE := Vector2(78, 72)
const GRID_ORIGIN := Vector2(39, 210)
const BUILD_PERMIT_COST := 160
const FLOOR_REWARD := 70
const CRANE_SPEED := 145.0
const FALL_SPEED := 520.0
const FLOOR_SIZE := Vector2(118, 28)
const TOWER_CENTER_X := 195.0
const TOWER_GROUND_Y := 590.0
const HIT_TOLERANCE := 46.0
const MAX_MISSES := 3
const MAX_FLOORS := 14
const TEX_BUTTON_PRIMARY: Texture2D = preload("res://assets/ui/button_primary.png")
const TEX_BUTTON_SECONDARY: Texture2D = preload("res://assets/ui/button_secondary.png")
const TEX_CARD_PANEL: Texture2D = preload("res://assets/ui/card_panel.png")
const TEX_ICON_BUDGET: Texture2D = preload("res://assets/ui/icon_budget.png")
const TEX_ICON_REPUTATION: Texture2D = preload("res://assets/ui/icon_reputation.png")
const TEX_TILE_EMPTY: Texture2D = preload("res://assets/city/tile_empty.png")
const TEX_TILE_RESIDENTIAL: Texture2D = preload("res://assets/city/tile_residential.png")
const TEX_TILE_COMMERCIAL: Texture2D = preload("res://assets/city/tile_commercial.png")
const TEX_TILE_PARK: Texture2D = preload("res://assets/city/tile_park.png")
const TEX_RESIDENTIAL_FLOOR: Texture2D = preload("res://assets/buildings/residential_floor_01.png")
const TEX_COMMERCIAL_FLOOR: Texture2D = preload("res://assets/buildings/commercial_floor_01.png")
const TEX_RESIDENTIAL_ROOF: Texture2D = preload("res://assets/buildings/roof_residential.png")
const TEX_COMMERCIAL_ROOF: Texture2D = preload("res://assets/buildings/roof_commercial.png")
const TEX_CITY_SKY: Texture2D = preload("res://assets/backgrounds/city_sky_gradient.png")
const TEX_CONSTRUCTION_BG: Texture2D = preload("res://assets/backgrounds/construction_site_bg.png")
const TEX_FX_DUST: Texture2D = preload("res://assets/fx/floor_drop_dust.png")
const TEX_FX_FLASH: Texture2D = preload("res://assets/fx/perfect_align_flash.png")

var mode: int = Mode.PLANNING
var selected_cell: Vector2i = Vector2i(0, 0)
var planning_zone: int = Zone.RESIDENTIAL
var budget: int = 1200
var reputation: int = 0
var city_tiles: Dictionary = {}

var building_cell: Vector2i = Vector2i(-1, -1)
var building_zone: int = Zone.EMPTY
var built_floors: Array[float] = []
var misses: int = 0
var crane_x: float = TOWER_CENTER_X
var crane_dir: float = 1.0
var falling_active: bool = false
var falling_x: float = TOWER_CENTER_X
var falling_y: float = 130.0
var last_message: String = "选择地块，规划用途，然后建设大楼。"
var effect_timer: float = 0.0
var effect_kind: String = ""
var effect_position: Vector2 = Vector2.ZERO

var zone_buttons: Dictionary = {}
var build_button: Rect2 = Rect2()
var drop_button: Rect2 = Rect2()
var finish_button: Rect2 = Rect2()
var cancel_button: Rect2 = Rect2()

func _ready() -> void:
	_bootstrap_city_tiles()
	_refresh_button_layouts()
	_emit_ui_state()
	queue_redraw()

func _process(delta: float) -> void:
	if mode == Mode.BUILDING:
		_update_crane(delta)
		_update_falling_floor(delta)
		if effect_timer > 0.0:
			effect_timer = maxf(effect_timer - delta, 0.0)
		queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if mode == Mode.PLANNING:
			_handle_planning_tap(event.position)
		else:
			_handle_building_tap(event.position)
		_emit_ui_state()
		queue_redraw()
	if event is InputEventKey and event.pressed and not event.echo:
		_handle_keyboard_shortcuts(event.keycode)
		_emit_ui_state()
		queue_redraw()

func _draw() -> void:
	_refresh_button_layouts()
	_draw_background()
	if mode == Mode.PLANNING:
		_draw_planning_screen()
	else:
		_draw_building_screen()

func _refresh_button_layouts() -> void:
	zone_buttons = {
		Zone.RESIDENTIAL: Rect2(24, 700, 106, 48),
		Zone.COMMERCIAL: Rect2(142, 700, 106, 48),
		Zone.PARK: Rect2(260, 700, 106, 48)
	}
	build_button = Rect2(24, 764, 342, 56)
	drop_button = Rect2(24, 708, 342, 70)
	finish_button = Rect2(24, 790, 164, 42)
	cancel_button = Rect2(202, 790, 164, 42)

func _handle_planning_tap(pos: Vector2) -> void:
	for zone_key in zone_buttons.keys():
		var button_rect: Rect2 = zone_buttons[zone_key]
		if button_rect.has_point(pos):
			planning_zone = int(zone_key)
			last_message = "当前规划：%s。" % _zone_name(planning_zone)
			return
	if build_button.has_point(pos):
		_start_building_selected_plot()
		return
	var cell: Vector2i = world_to_map(pos)
	if _is_valid_cell(cell):
		selected_cell = cell
		_plan_zone(cell)

func _handle_building_tap(pos: Vector2) -> void:
	if drop_button.has_point(pos):
		_drop_floor()
	elif finish_button.has_point(pos):
		_finish_building()
	elif cancel_button.has_point(pos):
		_cancel_building()
	else:
		_drop_floor()

func _handle_keyboard_shortcuts(keycode: int) -> void:
	if mode == Mode.PLANNING:
		match keycode:
			KEY_R:
				planning_zone = Zone.RESIDENTIAL
			KEY_C:
				planning_zone = Zone.COMMERCIAL
			KEY_P:
				planning_zone = Zone.PARK
			KEY_ENTER, KEY_SPACE, KEY_B:
				_start_building_selected_plot()
	else:
		match keycode:
			KEY_SPACE, KEY_ENTER:
				_drop_floor()
			KEY_F:
				_finish_building()
			KEY_ESCAPE:
				_cancel_building()

func _draw_background() -> void:
	draw_rect(Rect2(Vector2.ZERO, SCREEN_SIZE), Color(0.94, 0.96, 0.98))
	draw_texture_rect(TEX_CITY_SKY, Rect2(0, 0, 390, 180), false, Color(0.72, 0.86, 1.0))
	draw_rect(Rect2(0, 0, 390, 136), Color(0.03, 0.08, 0.16, 0.68))
	draw_circle(Vector2(330, 42), 86.0, Color(0.12, 0.2, 0.32, 0.55))
	draw_circle(Vector2(72, 104), 64.0, Color(0.18, 0.42, 0.82, 0.24))

func _draw_planning_screen() -> void:
	_draw_header("City House", "现代城市规划")
	_draw_stat_cards()
	_draw_city_map_card()
	_draw_planning_controls()

func _draw_building_screen() -> void:
	_draw_header("Tower Build", "建设大楼")
	_draw_construction_card()
	_draw_building_controls()

func _draw_header(title: String, subtitle: String) -> void:
	_draw_text(title, Vector2(24, 48), 30, Color.WHITE)
	_draw_text(subtitle, Vector2(26, 82), 15, Color(0.78, 0.86, 0.95))

func _draw_stat_cards() -> void:
	_draw_card(Rect2(24, 112, 162, 70), Color.WHITE)
	_draw_card(Rect2(204, 112, 162, 70), Color.WHITE)
	draw_texture_rect(TEX_ICON_BUDGET, Rect2(34, 128, 32, 38), false)
	draw_texture_rect(TEX_ICON_REPUTATION, Rect2(212, 126, 38, 40), false)
	_draw_text("预算", Vector2(42, 140), 13, Color(0.44, 0.5, 0.58))
	_draw_text("¥%d" % budget, Vector2(42, 166), 24, Color(0.06, 0.16, 0.28))
	_draw_text("城市声望", Vector2(222, 140), 13, Color(0.44, 0.5, 0.58))
	_draw_text("%d" % reputation, Vector2(222, 166), 24, Color(0.06, 0.16, 0.28))

func _draw_city_map_card() -> void:
	_draw_card(Rect2(18, 194, 354, 388), Color.WHITE)
	_draw_text("城市地块", Vector2(34, 226), 20, Color(0.06, 0.12, 0.2))
	_draw_text("点击地块即可应用当前规划", Vector2(34, 250), 12, Color(0.44, 0.5, 0.58))
	_draw_city_grid()
	_draw_selected_plot_sheet()

func _draw_city_grid() -> void:
	for y in GRID_HEIGHT:
		for x in GRID_WIDTH:
			var cell: Vector2i = Vector2i(x, y)
			var tile_data: Dictionary = city_tiles[cell]
			var rect: Rect2 = Rect2(
				GRID_ORIGIN + Vector2(x * CELL_SIZE.x, y * CELL_SIZE.y),
				Vector2(CELL_SIZE.x - 10, CELL_SIZE.y - 10)
			)
			draw_texture_rect(_tile_texture(int(tile_data["zone"])), rect, false)
			draw_rect(rect, _zone_color(int(tile_data["zone"])), false, 1.0)
			draw_rect(rect, Color(0.88, 0.9, 0.94), false, 2.0)
			if int(tile_data["floors"]) > 0:
				_draw_map_building(rect, int(tile_data["floors"]), int(tile_data["zone"]))
			if cell == selected_cell:
				draw_rect(rect.grow(3), Color(0.1, 0.42, 0.95), false, 4.0)

func _draw_selected_plot_sheet() -> void:
	var tile_data: Dictionary = city_tiles[selected_cell]
	var sheet_rect: Rect2 = Rect2(34, 534, 322, 32)
	draw_rect(sheet_rect, Color(0.94, 0.97, 1.0))
	_draw_text(
		"选中 (%d,%d) · %s · %dF" % [
			selected_cell.x,
			selected_cell.y,
			_zone_name(int(tile_data["zone"])),
			int(tile_data["floors"])
		],
		Vector2(48, 556),
		13,
		Color(0.08, 0.12, 0.18)
	)

func _draw_planning_controls() -> void:
	_draw_text(last_message, Vector2(24, 656), 12, Color(0.44, 0.5, 0.58))
	_draw_text("规划用途", Vector2(24, 680), 16, Color(0.08, 0.12, 0.18))
	_draw_zone_button(Zone.RESIDENTIAL, "住宅", Color(0.17, 0.68, 0.43))
	_draw_zone_button(Zone.COMMERCIAL, "商业", Color(0.2, 0.43, 0.92))
	_draw_zone_button(Zone.PARK, "公园", Color(0.18, 0.55, 0.26))
	_draw_button(build_button, "开始建设", Color(0.08, 0.12, 0.18), Color.WHITE)

func _draw_construction_card() -> void:
	_draw_card(Rect2(18, 112, 354, 566), Color.WHITE)
	_draw_text("吊车叠楼", Vector2(34, 146), 20, Color(0.06, 0.12, 0.2))
	_draw_text("点击底部按钮，让楼层尽量对齐", Vector2(34, 170), 12, Color(0.44, 0.5, 0.58))
	draw_texture_rect(TEX_CONSTRUCTION_BG, Rect2(34, 194, 322, 430), false)
	draw_rect(Rect2(34, 194, 322, 430), Color(0.08, 0.12, 0.18, 0.18))
	draw_line(Vector2(62, 622), Vector2(328, 622), Color(0.16, 0.19, 0.24), 5.0)
	draw_line(Vector2(70, 216), Vector2(320, 216), Color(0.16, 0.19, 0.24), 5.0)
	draw_line(Vector2(crane_x, 216), Vector2(crane_x, 252), Color(0.16, 0.19, 0.24), 3.0)
	_draw_floor(Rect2(Vector2(crane_x - FLOOR_SIZE.x * 0.5, 252), FLOOR_SIZE), building_zone)

	for i in built_floors.size():
		var floor_x: float = built_floors[i]
		var y: float = TOWER_GROUND_Y - FLOOR_SIZE.y * float(i + 1)
		_draw_floor(Rect2(Vector2(floor_x - FLOOR_SIZE.x * 0.5, y), FLOOR_SIZE), building_zone)

	if falling_active:
		_draw_floor(Rect2(Vector2(falling_x - FLOOR_SIZE.x * 0.5, falling_y), FLOOR_SIZE), building_zone, true)
	if effect_timer > 0.0:
		_draw_effect()

	_draw_text("楼层 %d/%d" % [built_floors.size(), MAX_FLOORS], Vector2(48, 654), 13, Color(0.08, 0.12, 0.18))
	_draw_text("失误 %d/%d" % [misses, MAX_MISSES], Vector2(260, 654), 13, Color(0.08, 0.12, 0.18))

func _draw_building_controls() -> void:
	_draw_text(last_message, Vector2(24, 696), 12, Color(0.44, 0.5, 0.58))
	_draw_button(drop_button, "落下一层", Color(0.1, 0.42, 0.95), Color.WHITE)
	_draw_button(finish_button, "完成", Color(0.14, 0.63, 0.36), Color.WHITE)
	_draw_button(cancel_button, "取消", Color(0.92, 0.28, 0.24), Color.WHITE)

func _draw_zone_button(zone: int, label: String, color: Color) -> void:
	var button_rect: Rect2 = zone_buttons[zone]
	var fill_color: Color = color if planning_zone == zone else Color.WHITE
	var text_color: Color = Color.WHITE if planning_zone == zone else Color(0.08, 0.12, 0.18)
	_draw_button(button_rect, label, fill_color, text_color)
	if planning_zone != zone:
		draw_rect(button_rect, Color(0.85, 0.88, 0.92), false, 2.0)

func _draw_button(button_rect: Rect2, label: String, fill: Color, text_color: Color) -> void:
	var texture: Texture2D = TEX_BUTTON_PRIMARY if fill != Color.WHITE else TEX_BUTTON_SECONDARY
	draw_texture_rect(texture, button_rect, false, fill)
	draw_rect(button_rect, Color(0.0, 0.0, 0.0, 0.08), false, 2.0)
	_draw_text(label, button_rect.position + Vector2(18, button_rect.size.y * 0.62), 17, text_color)

func _draw_card(card_rect: Rect2, fill: Color) -> void:
	draw_texture_rect(TEX_CARD_PANEL, card_rect, false, fill)
	draw_rect(card_rect, Color(0.0, 0.0, 0.0, 0.06), false, 2.0)

func _draw_floor(floor_rect: Rect2, zone: int, falling: bool = false) -> void:
	var texture: Texture2D = _floor_texture(zone)
	var color: Color = Color(1.0, 0.86, 0.5) if falling else Color.WHITE
	draw_texture_rect(texture, floor_rect, false, color)
	draw_rect(floor_rect, Color(0.06, 0.08, 0.1), false, 2.0)

func _draw_map_building(base_rect: Rect2, floors: int, zone: int) -> void:
	var building_width: float = base_rect.size.x * 0.52
	var floor_height: float = 5.0
	var visible_floors: int = min(floors, 8)
	var total_height: float = float(visible_floors) * floor_height
	var left: float = base_rect.position.x + (base_rect.size.x - building_width) * 0.5
	var top: float = base_rect.end.y - total_height - 6.0
	var body_rect: Rect2 = Rect2(Vector2(left, top), Vector2(building_width, total_height))
	_draw_floor(body_rect, zone)
	var roof_rect: Rect2 = Rect2(Vector2(left - 4.0, top - 10.0), Vector2(building_width + 8.0, 18.0))
	draw_texture_rect(_roof_texture(zone), roof_rect, false)
	_draw_text("%dF" % floors, base_rect.position + Vector2(8, 18), 11, Color(0.06, 0.08, 0.1))

func _draw_effect() -> void:
	var texture: Texture2D = TEX_FX_FLASH if effect_kind == "flash" else TEX_FX_DUST
	var alpha: float = clampf(effect_timer / 0.35, 0.0, 1.0)
	var size: Vector2 = Vector2(86, 86) if effect_kind == "flash" else Vector2(98, 82)
	var rect: Rect2 = Rect2(effect_position - size * 0.5, size)
	draw_texture_rect(texture, rect, false, Color(1.0, 1.0, 1.0, alpha))

func _draw_text(text: String, pos: Vector2, font_size: int, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func world_to_map(world_pos: Vector2) -> Vector2i:
	var local: Vector2 = world_pos - GRID_ORIGIN
	if local.x < 0 or local.y < 0:
		return Vector2i(-1, -1)
	var x: int = int(local.x / CELL_SIZE.x)
	var y: int = int(local.y / CELL_SIZE.y)
	if x < 0 or x >= GRID_WIDTH or y < 0 or y >= GRID_HEIGHT:
		return Vector2i(-1, -1)
	return Vector2i(x, y)

func _plan_zone(cell: Vector2i) -> void:
	if not _is_valid_cell(cell):
		return
	var tile_data: Dictionary = city_tiles[cell]
	if int(tile_data["floors"]) > 0:
		last_message = "已有大楼，不能重新规划。"
		return
	tile_data["zone"] = planning_zone
	city_tiles[cell] = tile_data
	last_message = "已规划为%s。" % _zone_name(planning_zone)

func _start_building_selected_plot() -> void:
	if not _is_valid_cell(selected_cell):
		return
	var tile_data: Dictionary = city_tiles[selected_cell]
	var zone: int = int(tile_data["zone"])
	if zone != Zone.RESIDENTIAL and zone != Zone.COMMERCIAL:
		last_message = "请选择住宅或商业地块。"
		return
	if budget < BUILD_PERMIT_COST:
		last_message = "预算不足。"
		return
	budget -= BUILD_PERMIT_COST
	mode = Mode.BUILDING
	building_cell = selected_cell
	building_zone = zone
	built_floors.clear()
	misses = 0
	crane_x = TOWER_CENTER_X
	crane_dir = 1.0
	falling_active = false
	last_message = "点击“落下一层”。"

func _drop_floor() -> void:
	if falling_active:
		return
	falling_active = true
	falling_x = crane_x
	falling_y = 286.0
	last_message = "楼层下落中..."

func _finish_building() -> void:
	if mode != Mode.BUILDING:
		return
	var tile_data: Dictionary = city_tiles[building_cell]
	tile_data["floors"] = int(tile_data["floors"]) + built_floors.size()
	city_tiles[building_cell] = tile_data
	var reward: int = built_floors.size() * FLOOR_REWARD
	budget += reward
	reputation += built_floors.size()
	mode = Mode.PLANNING
	last_message = "完成 %d 层，获得 ¥%d。" % [built_floors.size(), reward]

func _cancel_building() -> void:
	mode = Mode.PLANNING
	last_message = "已取消建设。"

func _update_crane(delta: float) -> void:
	if falling_active:
		return
	crane_x += crane_dir * CRANE_SPEED * delta
	if crane_x > 310.0:
		crane_x = 310.0
		crane_dir = -1.0
	elif crane_x < 80.0:
		crane_x = 80.0
		crane_dir = 1.0

func _update_falling_floor(delta: float) -> void:
	if not falling_active:
		return
	falling_y += FALL_SPEED * delta
	var target_y: float = TOWER_GROUND_Y - FLOOR_SIZE.y * float(built_floors.size() + 1)
	if falling_y >= target_y:
		_resolve_falling_floor()

func _resolve_falling_floor() -> void:
	falling_active = false
	var target_x: float = TOWER_CENTER_X
	if built_floors.size() > 0:
		target_x = float(built_floors[built_floors.size() - 1])
	var offset: float = falling_x - target_x
	if abs(offset) <= HIT_TOLERANCE:
		var placed_x: float = target_x + offset * 0.35
		built_floors.append(placed_x)
		last_message = "对齐成功，偏差 %.0f。" % abs(offset)
		effect_kind = "flash"
		effect_timer = 0.35
		effect_position = Vector2(placed_x, TOWER_GROUND_Y - FLOOR_SIZE.y * float(built_floors.size()))
		if built_floors.size() >= MAX_FLOORS:
			_finish_building()
	else:
		misses += 1
		last_message = "偏差太大，楼层掉落。"
		effect_kind = "dust"
		effect_timer = 0.35
		effect_position = Vector2(falling_x, TOWER_GROUND_Y - 24.0)
		if misses >= MAX_MISSES:
			_finish_building()

func _bootstrap_city_tiles() -> void:
	for y in GRID_HEIGHT:
		for x in GRID_WIDTH:
			city_tiles[Vector2i(x, y)] = {
				"zone": Zone.EMPTY,
				"floors": 0
			}

func _is_valid_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < GRID_WIDTH and cell.y >= 0 and cell.y < GRID_HEIGHT

func _zone_color(zone: int) -> Color:
	match zone:
		Zone.RESIDENTIAL:
			return Color(0.84, 0.96, 0.89)
		Zone.COMMERCIAL:
			return Color(0.84, 0.9, 1.0)
		Zone.PARK:
			return Color(0.82, 0.94, 0.78)
		_:
			return Color(0.94, 0.95, 0.97)

func _tile_texture(zone: int) -> Texture2D:
	match zone:
		Zone.RESIDENTIAL:
			return TEX_TILE_RESIDENTIAL
		Zone.COMMERCIAL:
			return TEX_TILE_COMMERCIAL
		Zone.PARK:
			return TEX_TILE_PARK
		_:
			return TEX_TILE_EMPTY

func _building_color(zone: int) -> Color:
	if zone == Zone.COMMERCIAL:
		return Color(0.1, 0.42, 0.95)
	return Color(0.12, 0.72, 0.45)

func _floor_texture(zone: int) -> Texture2D:
	if zone == Zone.COMMERCIAL:
		return TEX_COMMERCIAL_FLOOR
	return TEX_RESIDENTIAL_FLOOR

func _roof_texture(zone: int) -> Texture2D:
	if zone == Zone.COMMERCIAL:
		return TEX_COMMERCIAL_ROOF
	return TEX_RESIDENTIAL_ROOF

func _zone_name(zone: int) -> String:
	match zone:
		Zone.RESIDENTIAL:
			return "住宅"
		Zone.COMMERCIAL:
			return "商业"
		Zone.PARK:
			return "公园"
		_:
			return "未规划"

func _emit_ui_state() -> void:
	emit_signal("city_state_changed", get_ui_state())

func get_ui_state() -> Dictionary:
	if mode == Mode.BUILDING:
		return {
			"help": "移动端预览：点击落下一层 / 完成 / 取消",
			"stats": "楼层 %d/%d | 失误 %d/%d" % [built_floors.size(), MAX_FLOORS, misses, MAX_MISSES]
		}
	return {
		"help": "移动端预览：点击地块规划，点击开始建设",
		"stats": "预算 ¥%d | 声望 %d" % [budget, reputation]
	}
