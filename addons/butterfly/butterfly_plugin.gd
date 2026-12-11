@tool
extends EditorPlugin

const BUTTERFLY_PANE_SCRIPT:Script = preload("res://addons/butterfly/butterfly_pane.gd")

const DOCUMENT_EDITOR_CONTAINER_CLASS:String = "DocumentEditorContainer"
const VBOX_CONTAINER_CLASS:String = "VBoxContainer"
const HBOX_CONTAINER_CLASS:String = "HBoxContainer"
const HSPLIT_CONTAINER_CLASS:String = "HSplitContainer"
const VSPLIT_CONTAINER_CLASS:String = "VSplitContainer"
const TAB_CONTAINER_CLASS:String = "TabContainer"
const DOCUMENT_LIST_CLASS:String = "DocumentList"
const ITEM_LIST_CLASS:String = "ItemList"
const EDITOR_HELP_CLASS:String = "EditorHelp"
const POPUP_MENU_CLASS:String = "PopupMenu"
const PANEL_THEME_NAME:StringName = &"panel"
const NORMAL_STYLEBOX_NAME:StringName = &"normal"

const FILE_MENU_CLOSE_ID:int = 21
const FILE_MENU_CLOSE_ALL_ID:int = 22
const TABS_REARRANGE_GROUP_ID:int = 7331
const SPLIT_HALF_DIVISOR:int = 2
const MINIMUM_DOCUMENTS_FOR_INITIAL_SPLIT:int = 2
const NEXT_CHILD_INDEX_OFFSET:int = 1
const LAST_TAB_INDEX_OFFSET:int = 1
const EMPTY_TAB_COUNT:int = 0
const FIRST_TAB_INDEX:int = 0
const INVALID_INDEX:int = -1
const HELP_HORIZONTAL_MARGIN_BASE:float = 16.0

const SPLIT_CENTER_OFFSET:int = 0
const BOOT_BATCH_SETTLE_DELAY:float = 0.25
const BOOT_SPLIT_WINDOW_SECONDS:float = 5.0

const BUTTON_CLASS:String = "Button"
const WILDCARD_PATTERN:String = "*"
const ZERO_HEIGHT:float = 0.0
const ZERO_MARGIN:float = 0.0

const LAYOUT_CONFIG_FILENAME:String = "butterfly_layout.cfg"
const LAYOUT_SECTION:String = "layout"
const LAYOUT_KEY_LEFT_PATHS:String = "left_paths"
const LAYOUT_KEY_RIGHT_PATHS:String = "right_paths"
const LAYOUT_KEY_LEFT_ACTIVE_PATH:String = "left_active_path"
const LAYOUT_KEY_RIGHT_ACTIVE_PATH:String = "right_active_path"
const LAYOUT_KEY_ACTIVE_PANE:String = "active_pane"
const LAYOUT_KEY_SPLIT_OFFSET:String = "split_offset"
const PANE_ID_LEFT:String = "left"
const PANE_ID_RIGHT:String = "right"
const RESOURCE_PATH_PREFIX:String = "res://"
const HELP_KEY_PREFIX:String = "help:"
const SAVE_DEBOUNCE_DELAY:float = 0.35
const FIRST_SPLIT_OFFSET_INDEX:int = 0
const ZERO_WIDTH:float = 0.0
const SEPARATION_THEME_NAME:StringName = &"separation"
const UNSAVED_SUFFIX:String = "(*)"
const BUILTIN_SCRIPT_SEPARATOR:String = "::"
const PATH_SEPARATOR:String = "/"
const PERCENT_DIVISOR:float = 100.0
const FULL_BRIGHTNESS:float = 1.0
const FULL_ALPHA:float = 1.0
const INVALID_FRAME:int = -1
const MAX_LOOKUP_FRAME_DELTA:int = 1

var _original_tab_container:TabContainer
var _editor_vbox:VBoxContainer
var _document_list_items:ItemList
var _file_menu_popup:PopupMenu
var _split_container:HSplitContainer
var _left_pane:TabContainer
var _right_pane:TabContainer
var _active_pane:TabContainer
var _pending_lookup_source_pane:TabContainer
var _pending_lookup_frame:int = INVALID_FRAME

var _saved_tab_container_vertical_flags:int = Control.SIZE_EXPAND_FILL
var _saved_tab_container_minimum_size:Vector2 = Vector2.ZERO
var _saved_tab_container_clip_contents:bool = false
var _had_panel_stylebox_override:bool = false
var _saved_panel_stylebox:StyleBox

var _borrowed_documents:Dictionary[Control, BorrowedDocument] = {}
var _wrapper_to_entry:Dictionary[Control, BorrowedDocument] = {}
var _is_syncing_selection:bool = false
var _metadata_sync_queued:bool = false
var _is_closing_document:bool = false
var _pending_close_target_document:Control
var _post_close_activation_queued:bool = false
var _pending_boot_split:bool = false
var _boot_settle_timer:Timer
var _boot_window_timer:Timer

var _save_debounce_timer:Timer
var _has_pending_split_offset:bool = false
var _pending_split_offset:int = SPLIT_CENTER_OFFSET
var _manual_split_override:bool = false
var _pending_pane_extension:bool = false

var _settings:ButterflySettings


class BorrowedDocument:
	var document_node:Control
	var wrapper:VBoxContainer
	var controls:Array[Control] = []
	var context_menu:PopupMenu
	var code_edit:CodeEdit
	var status_bar:HBoxContainer
	var saved_status_bar_min_size:Vector2 = Vector2.ZERO
	var help_rich_text:RichTextLabel
	var is_help:bool = false
	var resource_path:String = ""
	var context_menu_callback:Callable
	var text_changed_callback:Callable
	var symbol_lookup_callback:Callable
	var open_script_request_callback:Callable
	var go_to_method_callback:Callable
	var help_margin_callback:Callable


func _ready() -> void:
	set_process(false)


func _enter_tree() -> void:
	_settings = ButterflySettings.new()
	_settings.register_and_load()
	_locate_editor_nodes()
	_collapse_original_tab_container()
	_build_split_panes()
	_active_pane = _left_pane
	_borrow_existing_documents()
	_connect_editor_signals()
	_sync_all_tab_metadata()
	_update_pane_dimming()

	if(_original_tab_container.get_tab_count() == EMPTY_TAB_COUNT):
		_pending_boot_split = true
		_boot_window_timer.start()
		if(_settings.extend_active_pane_by > ButterflySettings.MIN_PERCENT):
			_apply_extended_active_pane_split()


func _process(_delta:float) -> void:
	if(!_pending_pane_extension):
		set_process(false)
		return
	if(Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		return
	_cancel_pending_pane_extension()
	if(_settings.extend_active_pane_by > ButterflySettings.MIN_PERCENT && !_manual_split_override):
		_apply_extended_active_pane_split()
		_queue_layout_save()


func _exit_tree() -> void:
	if(_save_debounce_timer != null && is_instance_valid(_save_debounce_timer)):
		_save_debounce_timer.stop()
	if(!_pending_boot_split && !_borrowed_documents.is_empty()):
		_save_layout()

	_disconnect_editor_signals()

	var entries:Array[BorrowedDocument] = _borrowed_documents.values()
	for entry:BorrowedDocument in entries:
		_restore_borrowed_document(entry, true)
	_borrowed_documents.clear()
	_wrapper_to_entry.clear()

	_editor_vbox.remove_child(_split_container)
	_split_container.queue_free()
	_restore_original_tab_container()


func _locate_editor_nodes() -> void:
	var script_editor:ScriptEditor = EditorInterface.get_script_editor()
	var document_container:Node = _find_child_of_exact_class(script_editor, DOCUMENT_EDITOR_CONTAINER_CLASS)
	var main_vbox:Node = _find_child_of_exact_class(document_container, VBOX_CONTAINER_CLASS)
	var top_hbox:Node = _find_child_of_exact_class(main_vbox, HBOX_CONTAINER_CLASS)
	_file_menu_popup = _find_file_menu_popup(top_hbox)

	var main_hsplit:Node = _find_child_of_exact_class(main_vbox, HSPLIT_CONTAINER_CLASS)
	var sidebar_vsplit:Node = _find_child_of_exact_class(main_hsplit, VSPLIT_CONTAINER_CLASS)
	var document_list:Node = _find_child_of_exact_class(sidebar_vsplit, DOCUMENT_LIST_CLASS)
	_document_list_items = _find_child_of_exact_class(document_list, ITEM_LIST_CLASS) as ItemList

	_editor_vbox = _find_child_of_exact_class(main_hsplit, VBOX_CONTAINER_CLASS) as VBoxContainer
	_original_tab_container = _find_child_of_exact_class(_editor_vbox, TAB_CONTAINER_CLASS) as TabContainer


func _find_child_of_exact_class(parent_node:Node, class_str:String) -> Node:
	var children:Array[Node] = parent_node.get_children(false)
	for child_node:Node in children:
		if(child_node.get_class() == class_str):
			return child_node
	push_error("Butterfly: could not find child of class '" + class_str + "' under " + parent_node.get_class())
	return null


func _find_file_menu_popup(top_hbox:Node) -> PopupMenu:
	var children:Array[Node] = top_hbox.get_children(false)
	for child_node:Node in children:
		if(child_node is MenuButton):
			var popup:PopupMenu = (child_node as MenuButton).get_popup()
			if(popup.get_item_index(FILE_MENU_CLOSE_ID) != INVALID_INDEX && popup.get_item_index(FILE_MENU_CLOSE_ALL_ID) != INVALID_INDEX):
				return popup
	push_error("Butterfly: could not locate ScriptEditor File menu.")
	return null


func _connect_editor_signals() -> void:
	_original_tab_container.child_entered_tree.connect(_on_original_tab_child_entered_tree)
	_original_tab_container.child_exiting_tree.connect(_on_original_tab_child_exiting_tree)
	_original_tab_container.tab_changed.connect(_on_original_tab_changed)

	var script_editor:ScriptEditor = EditorInterface.get_script_editor()
	script_editor.editor_script_changed.connect(_on_editor_script_changed)
	EditorInterface.get_editor_settings().settings_changed.connect(_on_editor_settings_changed)
	resource_saved.connect(_on_resource_saved)
	get_viewport().gui_focus_changed.connect(_on_gui_focus_changed)


func _disconnect_editor_signals() -> void:
	if(_original_tab_container.child_entered_tree.is_connected(_on_original_tab_child_entered_tree)):
		_original_tab_container.child_entered_tree.disconnect(_on_original_tab_child_entered_tree)
	if(_original_tab_container.child_exiting_tree.is_connected(_on_original_tab_child_exiting_tree)):
		_original_tab_container.child_exiting_tree.disconnect(_on_original_tab_child_exiting_tree)
	if(_original_tab_container.tab_changed.is_connected(_on_original_tab_changed)):
		_original_tab_container.tab_changed.disconnect(_on_original_tab_changed)

	var script_editor:ScriptEditor = EditorInterface.get_script_editor()
	if(script_editor.editor_script_changed.is_connected(_on_editor_script_changed)):
		script_editor.editor_script_changed.disconnect(_on_editor_script_changed)

	var editor_settings:EditorSettings = EditorInterface.get_editor_settings()
	if(editor_settings.settings_changed.is_connected(_on_editor_settings_changed)):
		editor_settings.settings_changed.disconnect(_on_editor_settings_changed)

	if(resource_saved.is_connected(_on_resource_saved)):
		resource_saved.disconnect(_on_resource_saved)

	var viewport:Viewport = get_viewport()
	if(viewport != null && viewport.gui_focus_changed.is_connected(_on_gui_focus_changed)):
		viewport.gui_focus_changed.disconnect(_on_gui_focus_changed)


func _on_editor_settings_changed() -> void:
	var editor_settings:EditorSettings = EditorInterface.get_editor_settings()
	if(!editor_settings.check_changed_settings_in_group(ButterflySettings.SETTINGS_GROUP_PREFIX)):
		return

	var previous_extend_percent:int = _settings.extend_active_pane_by
	_settings.reload()
	_apply_tab_bar_settings(_left_pane)
	_apply_tab_bar_settings(_right_pane)
	_apply_drop_pane_highlight_color(_left_pane)
	_apply_drop_pane_highlight_color(_right_pane)
	_update_pane_dimming()
	_queue_tab_metadata_sync()

	if(_settings.extend_active_pane_by != previous_extend_percent):
		_manual_split_override = false
		if(_settings.extend_active_pane_by > ButterflySettings.MIN_PERCENT):
			_apply_extended_active_pane_split()
		else:
			_apply_split_offset(SPLIT_CENTER_OFFSET)
			_queue_layout_save()


func _collapse_original_tab_container() -> void:
	_saved_tab_container_vertical_flags = _original_tab_container.size_flags_vertical
	_saved_tab_container_minimum_size = _original_tab_container.custom_minimum_size
	_saved_tab_container_clip_contents = _original_tab_container.clip_contents
	_had_panel_stylebox_override = _original_tab_container.has_theme_stylebox_override(PANEL_THEME_NAME)
	if(_had_panel_stylebox_override):
		_saved_panel_stylebox = _original_tab_container.get_theme_stylebox(PANEL_THEME_NAME)

	_original_tab_container.size_flags_vertical = Control.SIZE_FILL
	_original_tab_container.custom_minimum_size = Vector2.ZERO
	_original_tab_container.clip_contents = true
	_original_tab_container.add_theme_stylebox_override(PANEL_THEME_NAME, StyleBoxEmpty.new())


func _restore_original_tab_container() -> void:
	_original_tab_container.size_flags_vertical = _saved_tab_container_vertical_flags
	_original_tab_container.custom_minimum_size = _saved_tab_container_minimum_size
	_original_tab_container.clip_contents = _saved_tab_container_clip_contents

	if(_had_panel_stylebox_override):
		_original_tab_container.add_theme_stylebox_override(PANEL_THEME_NAME, _saved_panel_stylebox)
	else:
		_original_tab_container.remove_theme_stylebox_override(PANEL_THEME_NAME)


func _build_split_panes() -> void:
	_split_container = HSplitContainer.new()
	_split_container.name = "ButterflySplitContainer"
	_split_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split_container.resized.connect(_on_split_container_resized)
	_split_container.visibility_changed.connect(_on_split_container_resized)
	_split_container.dragged.connect(_on_split_container_dragged)

	_left_pane = _create_pane_tab_container("ButterflyLeftPane")
	_right_pane = _create_pane_tab_container("ButterflyRightPane")
	_split_container.add_child(_left_pane)
	_split_container.add_child(_right_pane)

	_setup_boot_split_timers()

	_editor_vbox.add_child(_split_container)
	_apply_flush_panel_margins(_left_pane)
	_apply_flush_panel_margins(_right_pane)
	var insert_index:int = _original_tab_container.get_index() + NEXT_CHILD_INDEX_OFFSET
	_editor_vbox.move_child(_split_container, insert_index)
	_connect_split_dragger_signals.call_deferred()


func _apply_flush_panel_margins(pane:TabContainer) -> void:
	var panel_style:StyleBox = pane.get_theme_stylebox(PANEL_THEME_NAME).duplicate() as StyleBox
	panel_style.content_margin_left = ZERO_MARGIN
	panel_style.content_margin_right = ZERO_MARGIN
	pane.add_theme_stylebox_override(PANEL_THEME_NAME, panel_style)


func _setup_boot_split_timers() -> void:
	_boot_settle_timer = Timer.new()
	_boot_settle_timer.one_shot = true
	_boot_settle_timer.wait_time = BOOT_BATCH_SETTLE_DELAY
	_boot_settle_timer.timeout.connect(_on_boot_settle_timeout)
	_split_container.add_child(_boot_settle_timer)

	_boot_window_timer = Timer.new()
	_boot_window_timer.one_shot = true
	_boot_window_timer.wait_time = BOOT_SPLIT_WINDOW_SECONDS
	_boot_window_timer.timeout.connect(_on_boot_window_timeout)
	_split_container.add_child(_boot_window_timer)

	_save_debounce_timer = Timer.new()
	_save_debounce_timer.one_shot = true
	_save_debounce_timer.wait_time = SAVE_DEBOUNCE_DELAY
	_save_debounce_timer.timeout.connect(_save_layout)
	_split_container.add_child(_save_debounce_timer)


func _on_split_container_resized() -> void:
	if(!_split_container.is_visible_in_tree() || _split_container.size.x <= ZERO_WIDTH):
		return
	if(_has_pending_split_offset):
		_has_pending_split_offset = false
		_split_container.split_offsets = PackedInt32Array([_pending_split_offset])
	elif(_settings.extend_active_pane_by > ButterflySettings.MIN_PERCENT && !_manual_split_override && !_pending_pane_extension):
		_apply_extended_active_pane_split()


func _on_split_container_dragged(_offset:int) -> void:
	if(_settings.extend_active_pane_by > ButterflySettings.MIN_PERCENT):
		_manual_split_override = true
		_cancel_pending_pane_extension()


func _on_split_dragger_gui_input(event:InputEvent) -> void:
	if(event is InputEventMouseButton):
		var mouse_event:InputEventMouseButton = event as InputEventMouseButton
		if(mouse_event.button_index == MOUSE_BUTTON_LEFT):
			if(mouse_event.double_click):
				if(_settings.double_click_divider_to_center):
					if(_settings.extend_active_pane_by > ButterflySettings.MIN_PERCENT):
						_manual_split_override = true
					_reset_split_to_center.call_deferred()
			elif(!mouse_event.pressed && _settings.extend_active_pane_by == ButterflySettings.MIN_PERCENT):
				_queue_layout_save()


func _apply_split_offset(offset:int) -> void:
	_cancel_pending_pane_extension()
	if(!is_instance_valid(_split_container)):
		return
	if(_split_container.is_visible_in_tree() && _split_container.size.x > ZERO_WIDTH):
		_has_pending_split_offset = false
		_split_container.split_offsets = PackedInt32Array([offset])
	else:
		_has_pending_split_offset = true
		_pending_split_offset = offset


func _apply_extended_active_pane_split() -> void:
	_cancel_pending_pane_extension()
	if(!is_instance_valid(_split_container)):
		return
	_has_pending_split_offset = false
	if(!_split_container.is_visible_in_tree() || _split_container.size.x <= ZERO_WIDTH):
		return
	_split_container.split_offsets = PackedInt32Array([_compute_extended_split_offset()])


func _cancel_pending_pane_extension() -> void:
	_pending_pane_extension = false
	set_process(false)


func _compute_extended_split_offset() -> int:
	var separation:int = _split_container.get_theme_constant(SEPARATION_THEME_NAME)
	var usable_width:float = maxf(ZERO_WIDTH, _split_container.size.x - float(separation))
	var half_width:float = usable_width / float(SPLIT_HALF_DIVISOR)
	var extension_ratio:float = float(_settings.extend_active_pane_by) / PERCENT_DIVISOR
	var offset_pixels:int = int(round(half_width * extension_ratio))
	return offset_pixels if _active_pane == _left_pane else -offset_pixels


func _reset_split_to_center() -> void:
	_apply_split_offset(SPLIT_CENTER_OFFSET)
	if(_settings.extend_active_pane_by == ButterflySettings.MIN_PERCENT):
		_queue_layout_save()


func _set_active_pane(target_pane:TabContainer) -> void:
	var pane_changed:bool = _active_pane != target_pane
	_active_pane = target_pane
	_update_pane_dimming()
	if(pane_changed && _settings.extend_active_pane_by > ButterflySettings.MIN_PERCENT):
		_manual_split_override = false
		if(Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
			_pending_pane_extension = true
			set_process(true)
		else:
			_apply_extended_active_pane_split()


func _update_pane_dimming() -> void:
	var dim_ratio:float = float(_settings.dim_inactive_pane_by) / PERCENT_DIVISOR
	var inactive_brightness:float = FULL_BRIGHTNESS - dim_ratio
	var inactive_color:Color = Color(inactive_brightness, inactive_brightness, inactive_brightness, FULL_ALPHA)
	_left_pane.modulate = Color.WHITE if _active_pane == _left_pane else inactive_color
	_right_pane.modulate = Color.WHITE if _active_pane == _right_pane else inactive_color


func _create_pane_tab_container(pane_name:String) -> TabContainer:
	var pane:TabContainer = BUTTERFLY_PANE_SCRIPT.new() as TabContainer
	pane.name = pane_name
	pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pane.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pane.tabs_visible = true
	pane.clip_tabs = true
	pane.drag_to_rearrange_enabled = true
	pane.tabs_rearrange_group = TABS_REARRANGE_GROUP_ID

	var tab_bar:TabBar = pane.get_tab_bar()
	_apply_tab_bar_settings(pane)
	_apply_drop_pane_highlight_color(pane)
	tab_bar.tab_close_pressed.connect(_on_pane_tab_close_pressed.bind(pane))
	tab_bar.active_tab_rearranged.connect(_on_pane_tab_rearranged)

	pane.tab_selected.connect(_on_pane_tab_activated.bind(pane))
	pane.tab_clicked.connect(_on_pane_tab_activated.bind(pane))
	pane.child_entered_tree.connect(_on_pane_child_entered_tree.bind(pane))
	pane.child_exiting_tree.connect(_on_pane_child_exiting_tree.bind(pane))
	pane.connect(&"tab_dropped_into_pane", _on_pane_tab_moved.bind(pane))
	return pane


func _apply_tab_bar_settings(pane:TabContainer) -> void:
	var tab_bar:TabBar = pane.get_tab_bar()
	tab_bar.tab_close_display_policy = _settings.get_tab_close_display_policy()
	tab_bar.close_with_middle_mouse = _settings.close_with_middle_mouse
	tab_bar.max_tab_width = _settings.max_tab_width


func _apply_drop_pane_highlight_color(pane:TabContainer) -> void:
	pane.call(&"set_drop_pane_highlight_color", _settings.drop_pane_highlight_color)


func _connect_split_dragger_signals() -> void:
	if(!is_instance_valid(_split_container)):
		return
	var drag_areas:Array[Control] = _split_container.get_drag_area_controls()
	for drag_area:Control in drag_areas:
		if(!drag_area.gui_input.is_connected(_on_split_dragger_gui_input)):
			drag_area.gui_input.connect(_on_split_dragger_gui_input)


func _borrow_existing_documents() -> void:
	var tab_count:int = _original_tab_container.get_tab_count()
	for index:int in range(tab_count):
		var document_node:Control = _original_tab_container.get_tab_control(index)
		_borrow_document(document_node, _left_pane, false)

	if(tab_count > EMPTY_TAB_COUNT):
		_apply_saved_layout_or_default_split()


func _borrow_document(document_node:Control, target_pane:TabContainer, activate_tab:bool) -> void:
	if(_borrowed_documents.has(document_node)):
		return

	var wrapper:VBoxContainer = VBoxContainer.new()
	wrapper.name = document_node.name
	wrapper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrapper.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var entry:BorrowedDocument = BorrowedDocument.new()
	entry.document_node = document_node
	entry.wrapper = wrapper
	entry.is_help = document_node.is_class(EDITOR_HELP_CLASS)

	var children:Array[Node] = document_node.get_children(false)
	for child_node:Node in children:
		if(child_node is Control):
			var control_node:Control = child_node as Control
			entry.controls.append(control_node)
			document_node.remove_child(control_node)
			wrapper.add_child(control_node)
		elif(entry.context_menu == null && child_node.get_class() == POPUP_MENU_CLASS):
			entry.context_menu = child_node as PopupMenu

	_attach_document_hooks(entry)

	var was_syncing_selection:bool = _is_syncing_selection
	_is_syncing_selection = true
	_borrowed_documents[document_node] = entry
	_wrapper_to_entry[wrapper] = entry
	target_pane.add_child(wrapper)

	var new_tab_index:int = target_pane.get_tab_count() - LAST_TAB_INDEX_OFFSET
	target_pane.set_tab_title(new_tab_index, String(document_node.name))

	if(activate_tab):
		target_pane.current_tab = new_tab_index
	_is_syncing_selection = was_syncing_selection

	_queue_tab_metadata_sync()


func _attach_document_hooks(entry:BorrowedDocument) -> void:
	if(entry.context_menu != null):
		entry.context_menu_callback = _on_context_menu_visibility_changed.bind(entry)
		entry.context_menu.visibility_changed.connect(entry.context_menu_callback)

	if(entry.document_node is ScriptEditorBase):
		var script_editor_base:ScriptEditorBase = entry.document_node as ScriptEditorBase
		entry.open_script_request_callback = _on_document_open_script_request.bind(entry)
		script_editor_base.request_open_script_at_line.connect(entry.open_script_request_callback)
		entry.go_to_method_callback = _on_document_go_to_method.bind(entry)
		script_editor_base.go_to_method.connect(entry.go_to_method_callback)

		var base_editor:Control = script_editor_base.get_base_editor()
		if(base_editor is CodeEdit):
			entry.code_edit = base_editor as CodeEdit
			entry.text_changed_callback = _queue_tab_metadata_sync
			entry.code_edit.text_changed.connect(entry.text_changed_callback)
			entry.symbol_lookup_callback = _on_document_symbol_lookup.bind(entry)
			entry.code_edit.symbol_lookup.connect(entry.symbol_lookup_callback)
			_setup_status_bar_height(entry)

	if(entry.is_help):
		for control_node:Control in entry.controls:
			if(control_node is RichTextLabel):
				entry.help_rich_text = control_node as RichTextLabel
				break
		if(entry.help_rich_text != null):
			entry.help_rich_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			entry.help_margin_callback = _clamp_help_margins.bind(entry)
			entry.help_rich_text.minimum_size_changed.connect(entry.help_margin_callback)
			entry.document_node.resized.connect(entry.help_margin_callback)
			_clamp_help_margins(entry)
			_clamp_help_margins.call_deferred(entry)


func _setup_status_bar_height(entry:BorrowedDocument) -> void:
	var code_text_editor:Node = entry.code_edit.get_parent()
	var children:Array[Node] = code_text_editor.get_children(false)
	for child_node:Node in children:
		if(child_node is HBoxContainer):
			var candidate_bar:HBoxContainer = child_node as HBoxContainer
			if(!candidate_bar.find_children(WILDCARD_PATTERN, BUTTON_CLASS, true, false).is_empty()):
				entry.status_bar = candidate_bar

	if(entry.status_bar == null):
		return

	entry.saved_status_bar_min_size = entry.status_bar.custom_minimum_size
	_apply_status_bar_min_height(entry)
	_apply_status_bar_min_height.call_deferred(entry)


func _apply_status_bar_min_height(entry:BorrowedDocument) -> void:
	if(entry.status_bar == null || !is_instance_valid(entry.status_bar)):
		return

	var max_button_height:float = ZERO_HEIGHT
	var button_nodes:Array[Node] = entry.status_bar.find_children(WILDCARD_PATTERN, BUTTON_CLASS, true, false)
	for button_node:Node in button_nodes:
		var button_control:Control = button_node as Control
		var button_min_height:float = button_control.get_combined_minimum_size().y
		if(button_min_height > max_button_height):
			max_button_height = button_min_height

	if(max_button_height > entry.status_bar.custom_minimum_size.y):
		entry.status_bar.custom_minimum_size = Vector2(entry.status_bar.custom_minimum_size.x, max_button_height)


func _detach_document_hooks(entry:BorrowedDocument) -> void:
	if(entry.context_menu != null && is_instance_valid(entry.context_menu) && entry.context_menu.visibility_changed.is_connected(entry.context_menu_callback)):
		entry.context_menu.visibility_changed.disconnect(entry.context_menu_callback)

	if(is_instance_valid(entry.document_node) && entry.document_node is ScriptEditorBase):
		var script_editor_base:ScriptEditorBase = entry.document_node as ScriptEditorBase
		if(entry.open_script_request_callback.is_valid() && script_editor_base.request_open_script_at_line.is_connected(entry.open_script_request_callback)):
			script_editor_base.request_open_script_at_line.disconnect(entry.open_script_request_callback)
		if(entry.go_to_method_callback.is_valid() && script_editor_base.go_to_method.is_connected(entry.go_to_method_callback)):
			script_editor_base.go_to_method.disconnect(entry.go_to_method_callback)

	if(entry.code_edit != null && is_instance_valid(entry.code_edit)):
		if(entry.code_edit.text_changed.is_connected(entry.text_changed_callback)):
			entry.code_edit.text_changed.disconnect(entry.text_changed_callback)
		if(entry.symbol_lookup_callback.is_valid() && entry.code_edit.symbol_lookup.is_connected(entry.symbol_lookup_callback)):
			entry.code_edit.symbol_lookup.disconnect(entry.symbol_lookup_callback)

	if(entry.help_rich_text != null && is_instance_valid(entry.help_rich_text) && entry.help_rich_text.minimum_size_changed.is_connected(entry.help_margin_callback)):
		entry.help_rich_text.minimum_size_changed.disconnect(entry.help_margin_callback)

	if(is_instance_valid(entry.document_node) && entry.help_margin_callback.is_valid() && entry.document_node.resized.is_connected(entry.help_margin_callback)):
		entry.document_node.resized.disconnect(entry.help_margin_callback)


func _on_document_symbol_lookup(_symbol:String, _line:int, _column:int, entry:BorrowedDocument) -> void:
	_mark_pending_lookup_from_entry(entry)


func _on_document_open_script_request(_script:Object, _line:int, entry:BorrowedDocument) -> void:
	_mark_pending_lookup_from_entry(entry)


func _on_document_go_to_method(_script:Object, _method:String, entry:BorrowedDocument) -> void:
	_mark_pending_lookup_from_entry(entry)


func _mark_pending_lookup_from_entry(entry:BorrowedDocument) -> void:
	if(!is_instance_valid(entry.wrapper)):
		return
	var owning_pane:TabContainer = entry.wrapper.get_parent() as TabContainer
	if(owning_pane == null):
		return
	_pending_lookup_source_pane = owning_pane
	_pending_lookup_frame = Engine.get_process_frames()


func _restore_borrowed_document(entry:BorrowedDocument, reattach_controls:bool) -> void:
	var was_syncing_selection:bool = _is_syncing_selection
	_is_syncing_selection = true

	_detach_document_hooks(entry)
	_wrapper_to_entry.erase(entry.wrapper)

	if(reattach_controls):
		if(entry.status_bar != null && is_instance_valid(entry.status_bar)):
			entry.status_bar.custom_minimum_size = entry.saved_status_bar_min_size

		for control_node:Control in entry.controls:
			if(control_node.get_parent() == entry.wrapper):
				entry.wrapper.remove_child(control_node)
			if(is_instance_valid(entry.document_node) && control_node.get_parent() != entry.document_node):
				entry.document_node.add_child(control_node)

		if(entry.is_help && is_instance_valid(entry.document_node)):
			entry.document_node.notification(Control.NOTIFICATION_RESIZED)

	var wrapper_parent:Node = entry.wrapper.get_parent()
	if(wrapper_parent != null):
		wrapper_parent.remove_child(entry.wrapper)
	entry.wrapper.queue_free()

	_is_syncing_selection = was_syncing_selection


func _clamp_help_margins(entry:BorrowedDocument) -> void:
	if(!is_instance_valid(entry.help_rich_text)):
		return
	if(!entry.help_rich_text.has_theme_stylebox_override(NORMAL_STYLEBOX_NAME)):
		return

	var normal_style:StyleBox = entry.help_rich_text.get_theme_stylebox(NORMAL_STYLEBOX_NAME)
	var margin_pixels:float = HELP_HORIZONTAL_MARGIN_BASE * EditorInterface.get_editor_scale()
	if(normal_style.content_margin_left > margin_pixels || normal_style.content_margin_right > margin_pixels):
		normal_style.content_margin_left = margin_pixels
		normal_style.content_margin_right = margin_pixels


func _on_context_menu_visibility_changed(entry:BorrowedDocument) -> void:
	if(!entry.context_menu.visible):
		return
	var position_delta:Vector2i = Vector2i((entry.wrapper.get_screen_position() - entry.document_node.get_screen_position()).round())
	entry.context_menu.position += position_delta


func _choose_target_pane_for_new_document(document_node:Control) -> TabContainer:
	if(!_settings.open_help_and_definitions_in_opposite_pane):
		return _active_pane

	if(document_node.is_class(EDITOR_HELP_CLASS)):
		if(_is_pane_showing_help(_active_pane)):
			return _active_pane
		return _get_opposite_pane(_active_pane)

	if(_pending_lookup_source_pane != null && Engine.get_process_frames() - _pending_lookup_frame <= MAX_LOOKUP_FRAME_DELTA):
		var source_pane:TabContainer = _pending_lookup_source_pane
		_pending_lookup_source_pane = null
		_pending_lookup_frame = INVALID_FRAME
		return _get_opposite_pane(source_pane)

	return _active_pane


func _is_pane_showing_help(pane:TabContainer) -> bool:
	if(pane.get_tab_count() == EMPTY_TAB_COUNT || pane.current_tab == INVALID_INDEX):
		return false
	var current_wrapper:Control = pane.get_tab_control(pane.current_tab)
	if(!_wrapper_to_entry.has(current_wrapper)):
		return false
	return _wrapper_to_entry[current_wrapper].is_help


func _get_opposite_pane(pane:TabContainer) -> TabContainer:
	return _right_pane if pane == _left_pane else _left_pane


func _on_original_tab_child_entered_tree(node:Node) -> void:
	if(node is Control):
		_borrow_document_deferred.call_deferred(node as Control)


func _borrow_document_deferred(document_node:Control) -> void:
	if(!is_instance_valid(document_node) || document_node.get_parent() != _original_tab_container):
		return
	var target_pane:TabContainer = _choose_target_pane_for_new_document(document_node)
	_borrow_document(document_node, target_pane, true)
	if(_pending_boot_split):
		_boot_settle_timer.start()
	else:
		_set_active_pane(target_pane)
		_queue_layout_save()
		if(_borrowed_documents.has(document_node)):
			_focus_entry_editor_deferred.call_deferred(_borrowed_documents[document_node])


func _on_boot_settle_timeout() -> void:
	_pending_boot_split = false
	_boot_window_timer.stop()
	_apply_saved_layout_or_default_split()


func _on_original_tab_child_exiting_tree(node:Node) -> void:
	if(!(node is Control)):
		return
	var document_node:Control = node as Control
	if(!_borrowed_documents.has(document_node)):
		return

	var entry:BorrowedDocument = _borrowed_documents[document_node]
	var owning_pane:TabContainer = entry.wrapper.get_parent() as TabContainer
	var wrapper_tab_index:int = owning_pane.get_tab_idx_from_control(entry.wrapper)
	var was_active_in_pane:bool = wrapper_tab_index != INVALID_INDEX && owning_pane.current_tab == wrapper_tab_index
	var next_wrapper:Control = null
	if(was_active_in_pane):
		next_wrapper = _pick_next_wrapper_in_pane(owning_pane, wrapper_tab_index)

	_borrowed_documents.erase(document_node)
	_restore_borrowed_document(entry, false)

	if(was_active_in_pane):
		_select_wrapper_after_close(owning_pane, next_wrapper)
		if(!_is_closing_document && owning_pane == _active_pane):
			_schedule_post_close_activation(owning_pane)

	_queue_tab_metadata_sync()
	if(!_pending_boot_split):
		_queue_layout_save()


func _on_boot_window_timeout() -> void:
	_pending_boot_split = false


func _clamp_visible_help_in_pane(pane:TabContainer) -> void:
	if(pane.get_tab_count() == EMPTY_TAB_COUNT || pane.current_tab == INVALID_INDEX):
		return
	var current_wrapper:Control = pane.get_tab_control(pane.current_tab)
	if(!_wrapper_to_entry.has(current_wrapper)):
		return
	var entry:BorrowedDocument = _wrapper_to_entry[current_wrapper]
	if(entry.is_help):
		_clamp_help_margins(entry)


func _on_original_tab_changed(tab_index:int) -> void:
	if(_is_syncing_selection || _post_close_activation_queued || tab_index == INVALID_INDEX):
		return
	if(tab_index < FIRST_TAB_INDEX || tab_index >= _original_tab_container.get_tab_count()):
		return

	var document_node:Control = _original_tab_container.get_tab_control(tab_index)
	_select_document_in_its_pane(document_node)
	_queue_tab_metadata_sync()


func _select_document_in_its_pane(document_node:Control) -> void:
	if(!_borrowed_documents.has(document_node)):
		return
	var entry:BorrowedDocument = _borrowed_documents[document_node]
	var owning_pane:TabContainer = entry.wrapper.get_parent() as TabContainer
	if(owning_pane == null):
		return

	var wrapper_tab_index:int = owning_pane.get_tab_idx_from_control(entry.wrapper)
	if(wrapper_tab_index == INVALID_INDEX):
		return

	_is_syncing_selection = true
	owning_pane.current_tab = wrapper_tab_index
	_set_active_pane(owning_pane)
	_is_syncing_selection = false

	if(entry.is_help):
		_clamp_help_margins(entry)
	if(!_pending_boot_split):
		_focus_entry_editor_deferred.call_deferred(entry)


func _on_pane_tab_activated(tab_index:int, pane:TabContainer) -> void:
	if(_is_syncing_selection || tab_index == INVALID_INDEX):
		return
	if(tab_index < FIRST_TAB_INDEX || tab_index >= pane.get_tab_count()):
		return

	var wrapper:Control = pane.get_tab_control(tab_index)
	if(!_wrapper_to_entry.has(wrapper)):
		return

	var entry:BorrowedDocument = _wrapper_to_entry[wrapper]
	_set_active_pane(pane)
	if(entry.is_help):
		_clamp_help_margins(entry)
	_activate_document_in_godot(entry.document_node)
	_queue_layout_save()


func _on_pane_tab_rearranged(_index_to:int) -> void:
	_queue_layout_save()


func _on_pane_tab_moved(wrapper:Control, pane:TabContainer) -> void:
	if(!is_instance_valid(wrapper) || wrapper.get_parent() != pane || !_wrapper_to_entry.has(wrapper)):
		return
	_queue_tab_metadata_sync()

	var wrapper_tab_index:int = pane.get_tab_idx_from_control(wrapper)
	if(wrapper_tab_index != INVALID_INDEX && pane.current_tab == wrapper_tab_index):
		var entry:BorrowedDocument = _wrapper_to_entry[wrapper]
		_set_active_pane(pane)
		if(entry.is_help):
			_clamp_help_margins(entry)
		_activate_document_in_godot(entry.document_node)
		_focus_entry_editor_deferred.call_deferred(entry, false)
	_queue_layout_save()


func _on_gui_focus_changed(focused_control:Control) -> void:
	if(focused_control == null || _is_syncing_selection):
		return
	if(focused_control == _left_pane.get_tab_bar() || focused_control == _right_pane.get_tab_bar()):
		return

	var owning_pane:TabContainer = _find_pane_containing_control(focused_control)
	if(owning_pane == null || owning_pane.get_tab_count() == EMPTY_TAB_COUNT || owning_pane.current_tab == INVALID_INDEX):
		return

	var wrapper:Control = owning_pane.get_tab_control(owning_pane.current_tab)
	if(!_wrapper_to_entry.has(wrapper)):
		return

	var entry:BorrowedDocument = _wrapper_to_entry[wrapper]
	var changed_focus:bool = _active_pane != owning_pane || _get_current_original_document() != entry.document_node
	_set_active_pane(owning_pane)
	_activate_document_in_godot(entry.document_node)
	if(changed_focus):
		_queue_layout_save()


func _on_pane_tab_close_pressed(tab_index:int, pane:TabContainer) -> void:
	if(tab_index < FIRST_TAB_INDEX || tab_index >= pane.get_tab_count()):
		return
	var wrapper:Control = pane.get_tab_control(tab_index)
	if(!_wrapper_to_entry.has(wrapper)):
		return

	var entry:BorrowedDocument = _wrapper_to_entry[wrapper]
	_close_document_deferred.call_deferred(entry.document_node)


func _close_document_deferred(document_node:Control) -> void:
	if(_is_closing_document):
		return
	if(!is_instance_valid(document_node) || !_borrowed_documents.has(document_node)):
		return

	_is_closing_document = true
	var entry:BorrowedDocument = _borrowed_documents[document_node]
	var owning_pane:TabContainer = entry.wrapper.get_parent() as TabContainer
	var wrapper_tab_index:int = owning_pane.get_tab_idx_from_control(entry.wrapper)
	var was_active_in_pane:bool = owning_pane.current_tab == wrapper_tab_index
	var previous_document:Control = _get_current_original_document()
	var previous_active_pane:TabContainer = _active_pane
	var needs_activation:bool = previous_document != document_node

	var was_syncing_selection:bool = _is_syncing_selection
	_is_syncing_selection = true
	if(needs_activation):
		_activate_document_in_godot(document_node)

	_file_menu_popup.id_pressed.emit(FILE_MENU_CLOSE_ID)
	_is_syncing_selection = was_syncing_selection

	var was_closed:bool = !is_instance_valid(document_node) || !_borrowed_documents.has(document_node)
	if(was_closed):
		if(needs_activation):
			_set_active_pane(previous_active_pane)
			if(is_instance_valid(previous_document) && _borrowed_documents.has(previous_document)):
				_activate_document_in_godot(previous_document)
		else:
			_activate_next_document_after_close(owning_pane)
	else:
		if(!was_active_in_pane && is_instance_valid(entry.wrapper) && entry.wrapper.get_parent() == owning_pane):
			var current_wrapper_index:int = owning_pane.get_tab_idx_from_control(entry.wrapper)
			if(current_wrapper_index != INVALID_INDEX):
				_is_syncing_selection = true
				owning_pane.current_tab = current_wrapper_index
				_is_syncing_selection = false
				if(entry.is_help):
					_clamp_help_margins(entry)
		_set_active_pane(owning_pane)

	_is_closing_document = false


func _pick_next_wrapper_in_pane(pane:TabContainer, closing_tab_index:int) -> Control:
	var left_tab_index:int = closing_tab_index - NEXT_CHILD_INDEX_OFFSET
	var right_tab_index:int = closing_tab_index + NEXT_CHILD_INDEX_OFFSET
	var has_left:bool = left_tab_index >= FIRST_TAB_INDEX
	var has_right:bool = right_tab_index < pane.get_tab_count()

	if(_settings.tab_to_activate_after_close_or_drag == ButterflySettings.TabActivationDirection.LEFT):
		if(has_left):
			return pane.get_tab_control(left_tab_index)
		if(has_right):
			return pane.get_tab_control(right_tab_index)
		return null

	if(has_right):
		return pane.get_tab_control(right_tab_index)
	if(has_left):
		return pane.get_tab_control(left_tab_index)
	return null


func _select_wrapper_after_close(owning_pane:TabContainer, next_wrapper:Control) -> void:
	if(next_wrapper == null || !is_instance_valid(next_wrapper) || next_wrapper.get_parent() != owning_pane):
		return
	var next_tab_index:int = owning_pane.get_tab_idx_from_control(next_wrapper)
	if(next_tab_index == INVALID_INDEX):
		return

	var was_syncing_selection:bool = _is_syncing_selection
	_is_syncing_selection = true
	owning_pane.current_tab = next_tab_index
	_is_syncing_selection = was_syncing_selection

	if(_wrapper_to_entry.has(next_wrapper)):
		var next_entry:BorrowedDocument = _wrapper_to_entry[next_wrapper]
		if(next_entry.is_help):
			_clamp_help_margins(next_entry)


func _get_pane_current_entry(pane:TabContainer) -> BorrowedDocument:
	if(pane.get_tab_count() == EMPTY_TAB_COUNT || pane.current_tab == INVALID_INDEX):
		return null
	var wrapper:Control = pane.get_tab_control(pane.current_tab)
	if(!_wrapper_to_entry.has(wrapper)):
		return null
	return _wrapper_to_entry[wrapper]


func _activate_next_document_after_close(preferred_pane:TabContainer) -> void:
	var next_entry:BorrowedDocument = _get_pane_current_entry(preferred_pane)
	if(next_entry != null):
		_set_active_pane(preferred_pane)
		_activate_document_in_godot(next_entry.document_node)
		return

	var opposite_pane:TabContainer = _get_opposite_pane(preferred_pane)
	next_entry = _get_pane_current_entry(opposite_pane)
	if(next_entry != null):
		_set_active_pane(opposite_pane)
		_activate_document_in_godot(next_entry.document_node)


func _schedule_post_close_activation(owning_pane:TabContainer) -> void:
	var next_entry:BorrowedDocument = _get_pane_current_entry(owning_pane)
	if(next_entry == null):
		var opposite_pane:TabContainer = _get_opposite_pane(owning_pane)
		next_entry = _get_pane_current_entry(opposite_pane)
		if(next_entry != null):
			_set_active_pane(opposite_pane)

	_pending_close_target_document = next_entry.document_node if next_entry != null else null
	if(!_post_close_activation_queued):
		_post_close_activation_queued = true
		_apply_post_close_activation.call_deferred()


func _apply_post_close_activation() -> void:
	_post_close_activation_queued = false
	var target_document:Control = _pending_close_target_document
	_pending_close_target_document = null
	if(!is_inside_tree()):
		return

	if(target_document != null && is_instance_valid(target_document) && _borrowed_documents.has(target_document)):
		var target_entry:BorrowedDocument = _borrowed_documents[target_document]
		var target_pane:TabContainer = target_entry.wrapper.get_parent() as TabContainer
		_set_active_pane(target_pane)
		_activate_document_in_godot(target_document)
		return

	_activate_next_document_after_close(_active_pane)


func _get_current_original_document() -> Control:
	var current_index:int = _original_tab_container.current_tab
	if(current_index < FIRST_TAB_INDEX || current_index >= _original_tab_container.get_tab_count()):
		return null
	return _original_tab_container.get_tab_control(current_index)


func _on_pane_child_entered_tree(node:Node, pane:TabContainer) -> void:
	if(_is_syncing_selection):
		return
	if(node is Control && _wrapper_to_entry.has(node as Control)):
		_cancel_pending_pane_extension()
		_on_pane_tab_moved.call_deferred(node as Control, pane)


func _on_pane_child_exiting_tree(node:Node, pane:TabContainer) -> void:
	if(_is_syncing_selection):
		return
	if(!(node is Control)):
		return
	var wrapper:Control = node as Control
	if(!_wrapper_to_entry.has(wrapper)):
		return

	var wrapper_tab_index:int = pane.get_tab_idx_from_control(wrapper)
	if(wrapper_tab_index == INVALID_INDEX || pane.current_tab != wrapper_tab_index):
		return

	var next_wrapper:Control = _pick_next_wrapper_in_pane(pane, wrapper_tab_index)
	if(next_wrapper != null):
		_select_wrapper_after_close.call_deferred(pane, next_wrapper)


func _find_pane_containing_control(control_node:Control) -> TabContainer:
	var current_node:Node = control_node
	while(current_node != null):
		if(current_node == _left_pane):
			return _left_pane
		if(current_node == _right_pane):
			return _right_pane
		current_node = current_node.get_parent()
	return null


func _activate_document_in_godot(document_node:Control) -> void:
	var tab_index:int = _original_tab_container.get_tab_idx_from_control(document_node)
	if(tab_index == INVALID_INDEX || _original_tab_container.current_tab == tab_index):
		return

	var was_syncing_selection:bool = _is_syncing_selection
	_is_syncing_selection = true
	var list_index:int = _find_document_list_index(document_node)
	if(list_index != INVALID_INDEX):
		_document_list_items.select(list_index)
		_document_list_items.item_selected.emit(list_index)
	if(_original_tab_container.current_tab != tab_index):
		_original_tab_container.current_tab = tab_index
	_is_syncing_selection = was_syncing_selection


func _on_editor_script_changed(_script:Script) -> void:
	_queue_tab_metadata_sync()


func _on_resource_saved(_resource:Resource) -> void:
	_queue_tab_metadata_sync()


func _queue_tab_metadata_sync() -> void:
	if(_metadata_sync_queued):
		return
	_metadata_sync_queued = true
	_sync_all_tab_metadata.call_deferred()


func _sync_all_tab_metadata() -> void:
	_metadata_sync_queued = false
	if(!is_instance_valid(_original_tab_container) || !is_instance_valid(_document_list_items)):
		return

	var path_updated:bool = false
	for list_index:int in range(_document_list_items.item_count):
		var document_node:Control = _resolve_document_from_list_item(list_index)
		if(document_node == null || !_borrowed_documents.has(document_node)):
			continue

		var entry:BorrowedDocument = _borrowed_documents[document_node]
		var owning_pane:TabContainer = entry.wrapper.get_parent() as TabContainer
		if(owning_pane == null):
			continue

		var wrapper_tab_index:int = owning_pane.get_tab_idx_from_control(entry.wrapper)
		if(wrapper_tab_index == INVALID_INDEX):
			continue

		var raw_title:String = _document_list_items.get_item_text(list_index)
		var raw_icon:Texture2D = _document_list_items.get_item_icon(list_index)
		var tooltip_text:String = _document_list_items.get_item_tooltip(list_index)
		if(!entry.is_help && tooltip_text.begins_with(RESOURCE_PATH_PREFIX) && entry.resource_path != tooltip_text):
			if(!entry.resource_path.is_empty()):
				path_updated = true
			entry.resource_path = tooltip_text

		owning_pane.set_tab_title(wrapper_tab_index, _format_tab_title(raw_title, entry))
		owning_pane.set_tab_icon(wrapper_tab_index, _resolve_tab_icon(raw_icon, entry, raw_title))
		owning_pane.set_tab_tooltip(wrapper_tab_index, tooltip_text)

	if(path_updated):
		_queue_layout_save()


func _extract_document_extension(entry:BorrowedDocument, raw_title:String) -> String:
	if(!entry.resource_path.is_empty() && !entry.resource_path.contains(BUILTIN_SCRIPT_SEPARATOR)):
		return entry.resource_path.get_extension().to_lower()
	var clean_title:String = raw_title.trim_suffix(UNSAVED_SUFFIX)
	if(clean_title.contains(BUILTIN_SCRIPT_SEPARATOR)):
		return ""
	return clean_title.get_extension().to_lower()


func _format_tab_title(raw_title:String, entry:BorrowedDocument) -> String:
	if(entry.is_help):
		return raw_title

	var is_unsaved:bool = raw_title.ends_with(UNSAVED_SUFFIX)
	var clean_title:String = raw_title.trim_suffix(UNSAVED_SUFFIX) if is_unsaved else raw_title
	if(clean_title.contains(BUILTIN_SCRIPT_SEPARATOR)):
		return raw_title

	var extension:String = clean_title.get_extension().to_lower()
	if(extension.is_empty() || _settings.should_show_file_extension(extension)):
		return raw_title

	var stripped_title:String = clean_title.get_basename()
	if(stripped_title.is_empty() || stripped_title.ends_with(PATH_SEPARATOR)):
		return raw_title
	return stripped_title + UNSAVED_SUFFIX if is_unsaved else stripped_title


func _resolve_tab_icon(raw_icon:Texture2D, entry:BorrowedDocument, raw_title:String) -> Texture2D:
	if(entry.is_help):
		return raw_icon if _settings.show_help_page_icons else null
	var extension:String = _extract_document_extension(entry, raw_title)
	if(_settings.should_show_tab_icon(extension)):
		return raw_icon
	return null


func _resolve_document_from_list_item(list_index:int) -> Control:
	var metadata:Variant = _document_list_items.get_item_metadata(list_index)
	if(metadata is int):
		var tab_index:int = metadata as int
		if(tab_index >= FIRST_TAB_INDEX && tab_index < _original_tab_container.get_tab_count()):
			return _original_tab_container.get_tab_control(tab_index)
	elif(metadata is Control):
		var control_node:Control = metadata as Control
		if(control_node.get_parent() == _original_tab_container):
			return control_node

	if(_document_list_items.item_count == _original_tab_container.get_tab_count() && list_index < _original_tab_container.get_tab_count()):
		return _original_tab_container.get_tab_control(list_index)
	return null


func _find_document_list_index(document_node:Control) -> int:
	for list_index:int in range(_document_list_items.item_count):
		if(_resolve_document_from_list_item(list_index) == document_node):
			return list_index
	return INVALID_INDEX


func _get_layout_config_path() -> String:
	return EditorInterface.get_editor_paths().get_project_settings_dir().path_join(LAYOUT_CONFIG_FILENAME)


func _queue_layout_save() -> void:
	if(_pending_boot_split || _save_debounce_timer == null || !is_instance_valid(_save_debounce_timer)):
		return
	_save_debounce_timer.start()


func _get_current_split_offset() -> int:
	if(_has_pending_split_offset):
		return _pending_split_offset
	if(_split_container.split_offsets.is_empty()):
		return SPLIT_CENTER_OFFSET
	return _split_container.split_offsets[FIRST_SPLIT_OFFSET_INDEX]


func _save_layout() -> void:
	if(_pending_boot_split):
		return
	_sync_all_tab_metadata()

	var config:ConfigFile = ConfigFile.new()
	config.set_value(LAYOUT_SECTION, LAYOUT_KEY_LEFT_PATHS, _collect_pane_paths(_left_pane))
	config.set_value(LAYOUT_SECTION, LAYOUT_KEY_RIGHT_PATHS, _collect_pane_paths(_right_pane))
	config.set_value(LAYOUT_SECTION, LAYOUT_KEY_LEFT_ACTIVE_PATH, _get_pane_active_path(_left_pane))
	config.set_value(LAYOUT_SECTION, LAYOUT_KEY_RIGHT_ACTIVE_PATH, _get_pane_active_path(_right_pane))
	config.set_value(LAYOUT_SECTION, LAYOUT_KEY_ACTIVE_PANE, PANE_ID_RIGHT if _active_pane == _right_pane else PANE_ID_LEFT)
	config.set_value(LAYOUT_SECTION, LAYOUT_KEY_SPLIT_OFFSET, _get_current_split_offset())
	config.save(_get_layout_config_path())


func _get_document_layout_key(entry:BorrowedDocument) -> String:
	if(entry.is_help):
		return HELP_KEY_PREFIX + String(entry.document_node.name)
	return entry.resource_path


func _collect_pane_paths(pane:TabContainer) -> PackedStringArray:
	var paths:PackedStringArray = PackedStringArray()
	for tab_index:int in range(pane.get_tab_count()):
		var wrapper:Control = pane.get_tab_control(tab_index)
		if(!_wrapper_to_entry.has(wrapper)):
			continue
		var layout_key:String = _get_document_layout_key(_wrapper_to_entry[wrapper])
		if(!layout_key.is_empty()):
			paths.append(layout_key)
	return paths


func _get_pane_active_path(pane:TabContainer) -> String:
	if(pane.get_tab_count() == EMPTY_TAB_COUNT || pane.current_tab == INVALID_INDEX):
		return ""
	var wrapper:Control = pane.get_tab_control(pane.current_tab)
	if(!_wrapper_to_entry.has(wrapper)):
		return ""
	return _get_document_layout_key(_wrapper_to_entry[wrapper])


func _apply_saved_layout_or_default_split() -> void:
	_sync_all_tab_metadata()
	if(_settings.restore_layout_on_boot && _apply_saved_layout()):
		return
	_apply_default_split()


func _apply_saved_layout() -> bool:
	var config:ConfigFile = ConfigFile.new()
	if(config.load(_get_layout_config_path()) != OK):
		return false

	var left_paths:PackedStringArray = _read_config_string_array(config, LAYOUT_KEY_LEFT_PATHS)
	var right_paths:PackedStringArray = _read_config_string_array(config, LAYOUT_KEY_RIGHT_PATHS)
	var left_active_path:String = str(config.get_value(LAYOUT_SECTION, LAYOUT_KEY_LEFT_ACTIVE_PATH, ""))
	var right_active_path:String = str(config.get_value(LAYOUT_SECTION, LAYOUT_KEY_RIGHT_ACTIVE_PATH, ""))
	var active_pane_id:String = str(config.get_value(LAYOUT_SECTION, LAYOUT_KEY_ACTIVE_PANE, PANE_ID_LEFT))
	var saved_split_offset:int = int(config.get_value(LAYOUT_SECTION, LAYOUT_KEY_SPLIT_OFFSET, SPLIT_CENTER_OFFSET))

	var path_to_entry:Dictionary[String, BorrowedDocument] = {}
	for entry:BorrowedDocument in _borrowed_documents.values():
		var layout_key:String = _get_document_layout_key(entry)
		if(!layout_key.is_empty()):
			path_to_entry[layout_key] = entry

	if(path_to_entry.is_empty()):
		return false

	var placed_entries:Dictionary[BorrowedDocument, bool] = {}
	var was_syncing_selection:bool = _is_syncing_selection
	_is_syncing_selection = true

	var left_placed_count:int = _arrange_pane_from_paths(_left_pane, left_paths, path_to_entry, placed_entries)
	var right_placed_count:int = _arrange_pane_from_paths(_right_pane, right_paths, path_to_entry, placed_entries)
	if(left_placed_count == EMPTY_TAB_COUNT && right_placed_count == EMPTY_TAB_COUNT):
		_is_syncing_selection = was_syncing_selection
		return false

	var next_left_index:int = left_placed_count
	for index:int in range(_original_tab_container.get_tab_count()):
		var document_node:Control = _original_tab_container.get_tab_control(index)
		if(!_borrowed_documents.has(document_node)):
			continue
		var entry:BorrowedDocument = _borrowed_documents[document_node]
		if(placed_entries.has(entry)):
			continue
		_move_wrapper_to_pane_index(entry.wrapper, _left_pane, next_left_index)
		next_left_index += NEXT_CHILD_INDEX_OFFSET

	_restore_pane_active_tab(_left_pane, left_active_path, path_to_entry)
	_restore_pane_active_tab(_right_pane, right_active_path, path_to_entry)
	_is_syncing_selection = was_syncing_selection

	if(active_pane_id == PANE_ID_RIGHT && _right_pane.get_tab_count() > EMPTY_TAB_COUNT):
		_active_pane = _right_pane
	else:
		_active_pane = _left_pane

	if(_active_pane.get_tab_count() > EMPTY_TAB_COUNT && _active_pane.current_tab != INVALID_INDEX):
		var active_wrapper:Control = _active_pane.get_tab_control(_active_pane.current_tab)
		if(_wrapper_to_entry.has(active_wrapper)):
			_activate_document_in_godot(_wrapper_to_entry[active_wrapper].document_node)

	_clamp_visible_help_in_pane(_left_pane)
	_clamp_visible_help_in_pane(_right_pane)
	_update_pane_dimming()
	if(_settings.extend_active_pane_by > ButterflySettings.MIN_PERCENT):
		_manual_split_override = false
		_apply_extended_active_pane_split()
	else:
		_apply_split_offset(saved_split_offset)
	_queue_tab_metadata_sync()
	return true


func _read_config_string_array(config:ConfigFile, key:String) -> PackedStringArray:
	var raw_value:Variant = config.get_value(LAYOUT_SECTION, key, PackedStringArray())
	if(raw_value is PackedStringArray):
		return raw_value as PackedStringArray
	return PackedStringArray()


func _arrange_pane_from_paths(target_pane:TabContainer, paths:PackedStringArray, path_to_entry:Dictionary[String, BorrowedDocument], placed_entries:Dictionary[BorrowedDocument, bool]) -> int:
	var insert_index:int = FIRST_TAB_INDEX
	for path:String in paths:
		if(!path_to_entry.has(path)):
			continue
		var entry:BorrowedDocument = path_to_entry[path]
		if(placed_entries.has(entry)):
			continue
		_move_wrapper_to_pane_index(entry.wrapper, target_pane, insert_index)
		placed_entries[entry] = true
		insert_index += NEXT_CHILD_INDEX_OFFSET
	return insert_index


func _move_wrapper_to_pane_index(wrapper:Control, target_pane:TabContainer, target_index:int) -> void:
	var current_parent:Node = wrapper.get_parent()
	if(current_parent != target_pane):
		current_parent.remove_child(wrapper)
		target_pane.add_child(wrapper)
	target_pane.move_child(wrapper, target_index)


func _restore_pane_active_tab(pane:TabContainer, active_path:String, path_to_entry:Dictionary[String, BorrowedDocument]) -> void:
	if(pane.get_tab_count() == EMPTY_TAB_COUNT):
		return
	if(!active_path.is_empty() && path_to_entry.has(active_path)):
		var entry:BorrowedDocument = path_to_entry[active_path]
		if(entry.wrapper.get_parent() == pane):
			var tab_index:int = pane.get_tab_idx_from_control(entry.wrapper)
			if(tab_index != INVALID_INDEX):
				pane.current_tab = tab_index
				return
	pane.current_tab = FIRST_TAB_INDEX


func _apply_default_split() -> void:
	var tab_count:int = _original_tab_container.get_tab_count()
	var right_start_index:int = tab_count
	if(tab_count >= MINIMUM_DOCUMENTS_FOR_INITIAL_SPLIT):
		right_start_index = tab_count / SPLIT_HALF_DIVISOR

	var was_syncing_selection:bool = _is_syncing_selection
	_is_syncing_selection = true

	var left_index:int = FIRST_TAB_INDEX
	var right_index:int = FIRST_TAB_INDEX
	for index:int in range(tab_count):
		var document_node:Control = _original_tab_container.get_tab_control(index)
		if(!_borrowed_documents.has(document_node)):
			continue
		var entry:BorrowedDocument = _borrowed_documents[document_node]
		if(index >= right_start_index):
			_move_wrapper_to_pane_index(entry.wrapper, _right_pane, right_index)
			right_index += NEXT_CHILD_INDEX_OFFSET
		else:
			_move_wrapper_to_pane_index(entry.wrapper, _left_pane, left_index)
			left_index += NEXT_CHILD_INDEX_OFFSET

	if(_left_pane.get_tab_count() > EMPTY_TAB_COUNT):
		_left_pane.current_tab = FIRST_TAB_INDEX
	if(_right_pane.get_tab_count() > EMPTY_TAB_COUNT):
		_right_pane.current_tab = FIRST_TAB_INDEX
	_is_syncing_selection = was_syncing_selection

	var current_index:int = _original_tab_container.current_tab
	if(current_index >= FIRST_TAB_INDEX && current_index < tab_count):
		var active_document:Control = _original_tab_container.get_tab_control(current_index)
		_select_document_in_its_pane(active_document)

	_clamp_visible_help_in_pane(_left_pane)
	_clamp_visible_help_in_pane(_right_pane)
	_update_pane_dimming()
	if(_settings.extend_active_pane_by > ButterflySettings.MIN_PERCENT):
		_manual_split_override = false
		_apply_extended_active_pane_split()
	else:
		_apply_split_offset(SPLIT_CENTER_OFFSET)
	_queue_tab_metadata_sync()


func _focus_entry_editor_deferred(entry:BorrowedDocument, scroll_to_caret:bool = true) -> void:
	if(entry == null || !is_instance_valid(entry.wrapper)):
		return
	if(entry.code_edit != null && is_instance_valid(entry.code_edit) && entry.code_edit.is_visible_in_tree()):
		entry.code_edit.grab_focus()
		if(scroll_to_caret):
			entry.code_edit.adjust_viewport_to_caret()
	elif(entry.help_rich_text != null && is_instance_valid(entry.help_rich_text) && entry.help_rich_text.is_visible_in_tree()):
		entry.help_rich_text.grab_focus()
