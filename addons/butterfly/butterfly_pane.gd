@tool
extends TabContainer

signal tab_dropped_into_pane(wrapper:Control)

const EMPTY_TAB_COUNT:int = 0
const FIRST_TAB_INDEX:int = 0
const NEXT_TAB_OFFSET:int = 1
const INVALID_INDEX:int = -1
const ZERO_SIZE:float = 0.0
const DRAG_KEY_TYPE:String = "type"
const DRAG_KEY_FROM_PATH:String = "from_path"
const ACCEPTED_DRAG_TYPES:PackedStringArray = [
	"tab_container_tab",
	"tab_bar_tab",
	"tabc_element",
	"tab",
]
const TAB_INDEX_KEYS:PackedStringArray = [
	"tab_index",
	"tabc_element",
	"tab_index_from",
	"tab",
]

var _drop_overlay:ColorRect
var _drop_pane_highlight_color:Color = Color.TRANSPARENT


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_drop_overlay = ColorRect.new()
	_drop_overlay.name = "ButterflyDropOverlay"
	_drop_overlay.color = Color.TRANSPARENT
	_drop_overlay.top_level = true
	_drop_overlay.visible = false
	_drop_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_drop_overlay.set_drag_forwarding(Callable(), _can_drop_data, _drop_data)
	add_child(_drop_overlay, false, Node.INTERNAL_MODE_BACK)


func _ready() -> void:
	set_process(false)


func _process(_delta:float) -> void:
	if(!_drop_overlay.visible || !is_visible_in_tree()):
		_hide_drop_overlay()
		return
	_update_drop_overlay_highlight()


func _notification(what:int) -> void:
	if(what == NOTIFICATION_DRAG_BEGIN):
		if(is_visible_in_tree() && _extract_drop_control(get_viewport().gui_get_drag_data()) != null):
			_update_drop_overlay_bounds()
			_drop_overlay.visible = true
			_update_drop_overlay_highlight()
			set_process(true)
	elif(what == NOTIFICATION_DRAG_END):
		_hide_drop_overlay()
	elif(what == NOTIFICATION_RESIZED):
		if(_drop_overlay.visible):
			_update_drop_overlay_bounds()
			_update_drop_overlay_highlight()
	elif(what == NOTIFICATION_VISIBILITY_CHANGED):
		if(!is_visible_in_tree()):
			_hide_drop_overlay()


func set_drop_pane_highlight_color(color:Color) -> void:
	_drop_pane_highlight_color = color
	if(_drop_overlay.visible):
		_update_drop_overlay_highlight()


func _hide_drop_overlay() -> void:
	_drop_overlay.visible = false
	_drop_overlay.color = Color.TRANSPARENT
	set_process(false)


func _update_drop_overlay_bounds() -> void:
	var pane_bounds:Rect2 = get_global_rect()
	var tab_bar:TabBar = get_tab_bar()
	var overlay_top:float = pane_bounds.position.y
	if(get_tab_count() > EMPTY_TAB_COUNT && tab_bar.is_visible_in_tree()):
		overlay_top = clampf(tab_bar.get_global_rect().end.y, pane_bounds.position.y, pane_bounds.end.y)
	_drop_overlay.position = Vector2(pane_bounds.position.x, overlay_top)
	_drop_overlay.size = Vector2(pane_bounds.size.x, maxf(ZERO_SIZE, pane_bounds.end.y - overlay_top))


func _update_drop_overlay_highlight() -> void:
	var mouse_position:Vector2 = get_viewport().get_mouse_position()
	var is_hovered:bool = _drop_overlay.get_global_rect().has_point(mouse_position)
	_drop_overlay.color = _drop_pane_highlight_color if is_hovered else Color.TRANSPARENT


func _can_drop_data(_drop_position:Vector2, data:Variant) -> bool:
	return _extract_drop_control(data) != null


func _drop_data(_drop_position:Vector2, data:Variant) -> void:
	_hide_drop_overlay()
	var dropped_control:Control = _extract_drop_control(data)
	if(dropped_control == null):
		return

	var target_index:int = _compute_drop_tab_index()
	var source_pane:Node = dropped_control.get_parent()
	source_pane.remove_child(dropped_control)
	add_child(dropped_control)
	move_child(dropped_control, target_index)

	var placed_tab_index:int = get_tab_idx_from_control(dropped_control)
	current_tab = placed_tab_index if placed_tab_index != INVALID_INDEX else FIRST_TAB_INDEX
	tab_dropped_into_pane.emit(dropped_control)


func _compute_drop_tab_index() -> int:
	var current_count:int = get_tab_count()
	if(current_count == EMPTY_TAB_COUNT):
		return FIRST_TAB_INDEX
	if(current_tab != INVALID_INDEX):
		return mini(current_tab + NEXT_TAB_OFFSET, current_count)
	return current_count


func _extract_drop_control(data:Variant) -> Control:
	if(!(data is Dictionary)):
		return null

	var drag_data:Dictionary = data as Dictionary
	var drag_type:String = str(drag_data.get(DRAG_KEY_TYPE, ""))
	if(!ACCEPTED_DRAG_TYPES.has(drag_type)):
		return null

	var from_path_value:Variant = drag_data.get(DRAG_KEY_FROM_PATH, null)
	if(!(from_path_value is NodePath) && !(from_path_value is String)):
		return null

	var from_path:NodePath = NodePath(str(from_path_value))
	var source_node:Node = get_tree().root.get_node_or_null(from_path)
	if(source_node == null):
		source_node = get_node_or_null(from_path)

	var source_pane:TabContainer = _find_owning_tab_container(source_node)
	if(source_pane == null || source_pane == self || source_pane.tabs_rearrange_group != tabs_rearrange_group):
		return null

	var source_tab_index:int = _extract_tab_index(drag_data)
	if(source_tab_index < FIRST_TAB_INDEX || source_tab_index >= source_pane.get_tab_count()):
		return null
	return source_pane.get_tab_control(source_tab_index)


func _extract_tab_index(drag_data:Dictionary) -> int:
	for key_str:String in TAB_INDEX_KEYS:
		if(drag_data.has(key_str)):
			return int(drag_data[key_str])
	return INVALID_INDEX


func _find_owning_tab_container(start_node:Node) -> TabContainer:
	var current_node:Node = start_node
	while(current_node != null):
		if(current_node is TabContainer):
			return current_node as TabContainer
		current_node = current_node.get_parent()
	return null
