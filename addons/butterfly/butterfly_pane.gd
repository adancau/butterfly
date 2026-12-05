@tool
extends TabContainer

signal tab_dropped_into_empty_pane(wrapper:Control)

const EMPTY_TAB_COUNT:int = 0
const FIRST_TAB_INDEX:int = 0
const INVALID_INDEX:int = -1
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


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _can_drop_data(_drop_position:Vector2, data:Variant) -> bool:
	if(get_tab_count() != EMPTY_TAB_COUNT):
		return false
	return _extract_drop_control(data) != null


func _drop_data(_drop_position:Vector2, data:Variant) -> void:
	var dropped_control:Control = _extract_drop_control(data)
	if(dropped_control == null):
		return

	var source_pane:Node = dropped_control.get_parent()
	source_pane.remove_child(dropped_control)
	add_child(dropped_control)
	current_tab = FIRST_TAB_INDEX
	tab_dropped_into_empty_pane.emit(dropped_control)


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
