@tool
class_name ButterflySettings
extends RefCounted

enum CloseButtonPolicy {
	ACTIVE_ONLY = 0,
	ALWAYS = 1,
	NEVER = 2,
}

enum ExtensionFilterMode {
	ALWAYS_SHOW = 0,
	SHOW_ONLY_LISTED = 1,
	HIDE_LISTED = 2,
	ALWAYS_HIDE = 3,
}

enum TabActivationDirection {
	LEFT = 0,
	RIGHT = 1,
}

const SETTINGS_GROUP_PREFIX:String = "butterfly/"

# Setting paths
const SETTING_CLOSE_BUTTON_POLICY:String = "butterfly/tabs/close_button_policy"
const SETTING_CLOSE_WITH_MIDDLE_MOUSE:String = "butterfly/tabs/close_with_middle_mouse"
const SETTING_MAX_TAB_WIDTH:String = "butterfly/tabs/max_tab_width"

const SETTING_TAB_ICONS_VISIBILITY:String = "butterfly/tabs/tab_icons/visibility"
const SETTING_TAB_ICONS_LISTED_EXTENSIONS:String = "butterfly/tabs/tab_icons/listed_extensions"
const SETTING_TAB_ICONS_SHOW_FOR_HELP_PAGES:String = "butterfly/tabs/tab_icons/show_for_help_pages"

const SETTING_FILE_EXTENSIONS_VISIBILITY:String = "butterfly/tabs/file_extensions/visibility"
const SETTING_FILE_EXTENSIONS_LISTED_EXTENSIONS:String = "butterfly/tabs/file_extensions/listed_extensions"

const SETTING_DIM_INACTIVE_PANE_BY:String = "butterfly/appearance/dim_inactive_pane_by"
const SETTING_DROP_PANE_HIGHLIGHT_COLOR:String = "butterfly/appearance/drop_pane_highlight_color"

const SETTING_OPEN_HELP_AND_DEFINITIONS_IN_OPPOSITE_PANE:String = "butterfly/behavior/open_help_and_definitions_in_opposite_pane"
const SETTING_RESTORE_LAYOUT_ON_BOOT:String = "butterfly/behavior/restore_layout_on_boot"
const SETTING_EXTEND_ACTIVE_PANE_BY:String = "butterfly/behavior/extend_active_pane_by"
const SETTING_DOUBLE_CLICK_DIVIDER_TO_CENTER:String = "butterfly/behavior/double_click_divider_to_center"
const SETTING_TAB_TO_ACTIVATE_AFTER_CLOSE_OR_DRAG:String = "butterfly/behavior/tab_to_activate_after_close_or_drag"

const DEPRECATED_SETTINGS:PackedStringArray = [
	# add deprecated settings that need to be removed from the config file
]

# Default values (edit these to change plugin defaults)
const DEFAULT_CLOSE_BUTTON_POLICY:int = CloseButtonPolicy.ACTIVE_ONLY
const DEFAULT_CLOSE_WITH_MIDDLE_MOUSE:bool = true
const DEFAULT_MAX_TAB_WIDTH:int = 0

const DEFAULT_TAB_ICONS_VISIBILITY:int = ExtensionFilterMode.ALWAYS_SHOW
const DEFAULT_TAB_ICONS_LISTED_EXTENSIONS:String = ""
const DEFAULT_TAB_ICONS_SHOW_FOR_HELP_PAGES:bool = true

const DEFAULT_FILE_EXTENSIONS_VISIBILITY:int = ExtensionFilterMode.ALWAYS_SHOW
const DEFAULT_FILE_EXTENSIONS_LISTED_EXTENSIONS:String = ""

const DEFAULT_DIM_INACTIVE_PANE_BY:int = 33
const DEFAULT_EXTEND_ACTIVE_PANE_BY:int = 0

const DEFAULT_OPEN_HELP_AND_DEFINITIONS_IN_OPPOSITE_PANE:bool = true
const DEFAULT_RESTORE_LAYOUT_ON_BOOT:bool = true
const DEFAULT_DOUBLE_CLICK_DIVIDER_TO_CENTER:bool = true
const DEFAULT_TAB_TO_ACTIVATE_AFTER_CLOSE_OR_DRAG:int = TabActivationDirection.RIGHT

# Property hints and bounds
const CLOSE_BUTTON_POLICY_HINT:String = "Active Only,Always,Never"
const EXTENSION_FILTER_MODE_HINT:String = "Always Show,Show Only Listed Extensions,Hide Listed Extensions,Always Hide"
const TAB_ACTIVATION_DIRECTION_HINT:String = "Left,Right"
const EXTENSION_LIST_PLACEHOLDER_HINT:String = "gd, json, csv"
const MAX_TAB_WIDTH_HINT:String = "0,500,1,or_greater,suffix:px"
const PERCENT_RANGE_HINT:String = "0,50,1,suffix:%"
const EMPTY_HINT:String = ""

const MIN_TAB_WIDTH:int = 0
const MIN_PERCENT:int = 0
const MAX_PERCENT:int = 50
const CSV_DELIMITER:String = ","
const EXTENSION_DOT_PREFIX:String = "."
const EXTENSION_STAR_DOT_PREFIX:String = "*."

const DROP_MARK_COLOR_THEME_NAME:StringName = &"drop_mark_color"
const ACCENT_COLOR_THEME_NAME:StringName = &"accent_color"
const TAB_BAR_THEME_TYPE:StringName = &"TabBar"
const TAB_CONTAINER_THEME_TYPE:StringName = &"TabContainer"
const EDITOR_THEME_TYPE:StringName = &"Editor"
const OPAQUE_ALPHA:float = 1.0
const DEFAULT_DROP_PANE_HIGHLIGHT_ALPHA:float = 0.1
const DEFAULT_DROP_PANE_HIGHLIGHT_FALLBACK_COLOR:Color = Color(1.0, 1.0, 1.0, DEFAULT_DROP_PANE_HIGHLIGHT_ALPHA)

# Cached setting values
var close_button_policy:int = DEFAULT_CLOSE_BUTTON_POLICY
var close_with_middle_mouse:bool = DEFAULT_CLOSE_WITH_MIDDLE_MOUSE
var max_tab_width:int = DEFAULT_MAX_TAB_WIDTH

var tab_icons_visibility:int = DEFAULT_TAB_ICONS_VISIBILITY
var show_help_page_icons:bool = DEFAULT_TAB_ICONS_SHOW_FOR_HELP_PAGES
var file_extensions_visibility:int = DEFAULT_FILE_EXTENSIONS_VISIBILITY

var dim_inactive_pane_by:int = DEFAULT_DIM_INACTIVE_PANE_BY
var drop_pane_highlight_color:Color = DEFAULT_DROP_PANE_HIGHLIGHT_FALLBACK_COLOR
var extend_active_pane_by:int = DEFAULT_EXTEND_ACTIVE_PANE_BY

var open_help_and_definitions_in_opposite_pane:bool = DEFAULT_OPEN_HELP_AND_DEFINITIONS_IN_OPPOSITE_PANE
var restore_layout_on_boot:bool = DEFAULT_RESTORE_LAYOUT_ON_BOOT
var double_click_divider_to_center:bool = DEFAULT_DOUBLE_CLICK_DIVIDER_TO_CENTER
var tab_to_activate_after_close_or_drag:int = DEFAULT_TAB_TO_ACTIVATE_AFTER_CLOSE_OR_DRAG

var _tab_icons_extensions:Dictionary[String, bool] = {}
var _file_extensions_set:Dictionary[String, bool] = {}


func register_and_load() -> void:
	var editor_settings:EditorSettings = EditorInterface.get_editor_settings()

	_erase_deprecated_settings(editor_settings)

	_register_setting(editor_settings, SETTING_CLOSE_BUTTON_POLICY, DEFAULT_CLOSE_BUTTON_POLICY, TYPE_INT, PROPERTY_HINT_ENUM, CLOSE_BUTTON_POLICY_HINT)
	_register_setting(editor_settings, SETTING_CLOSE_WITH_MIDDLE_MOUSE, DEFAULT_CLOSE_WITH_MIDDLE_MOUSE, TYPE_BOOL, PROPERTY_HINT_NONE, EMPTY_HINT)
	_register_setting(editor_settings, SETTING_MAX_TAB_WIDTH, DEFAULT_MAX_TAB_WIDTH, TYPE_INT, PROPERTY_HINT_RANGE, MAX_TAB_WIDTH_HINT)

	_register_setting(editor_settings, SETTING_TAB_ICONS_VISIBILITY, DEFAULT_TAB_ICONS_VISIBILITY, TYPE_INT, PROPERTY_HINT_ENUM, EXTENSION_FILTER_MODE_HINT)
	_register_setting(editor_settings, SETTING_TAB_ICONS_LISTED_EXTENSIONS, DEFAULT_TAB_ICONS_LISTED_EXTENSIONS, TYPE_STRING, PROPERTY_HINT_PLACEHOLDER_TEXT, EXTENSION_LIST_PLACEHOLDER_HINT)
	_register_setting(editor_settings, SETTING_TAB_ICONS_SHOW_FOR_HELP_PAGES, DEFAULT_TAB_ICONS_SHOW_FOR_HELP_PAGES, TYPE_BOOL, PROPERTY_HINT_NONE, EMPTY_HINT)

	_register_setting(editor_settings, SETTING_FILE_EXTENSIONS_VISIBILITY, DEFAULT_FILE_EXTENSIONS_VISIBILITY, TYPE_INT, PROPERTY_HINT_ENUM, EXTENSION_FILTER_MODE_HINT)
	_register_setting(editor_settings, SETTING_FILE_EXTENSIONS_LISTED_EXTENSIONS, DEFAULT_FILE_EXTENSIONS_LISTED_EXTENSIONS, TYPE_STRING, PROPERTY_HINT_PLACEHOLDER_TEXT, EXTENSION_LIST_PLACEHOLDER_HINT)

	_register_setting(editor_settings, SETTING_DIM_INACTIVE_PANE_BY, DEFAULT_DIM_INACTIVE_PANE_BY, TYPE_INT, PROPERTY_HINT_RANGE, PERCENT_RANGE_HINT)
	_register_setting(editor_settings, SETTING_DROP_PANE_HIGHLIGHT_COLOR, _resolve_default_drop_pane_highlight_color(), TYPE_COLOR, PROPERTY_HINT_NONE, EMPTY_HINT)

	_register_setting(editor_settings, SETTING_OPEN_HELP_AND_DEFINITIONS_IN_OPPOSITE_PANE, DEFAULT_OPEN_HELP_AND_DEFINITIONS_IN_OPPOSITE_PANE, TYPE_BOOL, PROPERTY_HINT_NONE, EMPTY_HINT)
	_register_setting(editor_settings, SETTING_RESTORE_LAYOUT_ON_BOOT, DEFAULT_RESTORE_LAYOUT_ON_BOOT, TYPE_BOOL, PROPERTY_HINT_NONE, EMPTY_HINT)
	_register_setting(editor_settings, SETTING_EXTEND_ACTIVE_PANE_BY, DEFAULT_EXTEND_ACTIVE_PANE_BY, TYPE_INT, PROPERTY_HINT_RANGE, PERCENT_RANGE_HINT)
	_register_setting(editor_settings, SETTING_DOUBLE_CLICK_DIVIDER_TO_CENTER, DEFAULT_DOUBLE_CLICK_DIVIDER_TO_CENTER, TYPE_BOOL, PROPERTY_HINT_NONE, EMPTY_HINT)
	_register_setting(editor_settings, SETTING_TAB_TO_ACTIVATE_AFTER_CLOSE_OR_DRAG, DEFAULT_TAB_TO_ACTIVATE_AFTER_CLOSE_OR_DRAG, TYPE_INT, PROPERTY_HINT_ENUM, TAB_ACTIVATION_DIRECTION_HINT)

	reload()


func reload() -> void:
	var editor_settings:EditorSettings = EditorInterface.get_editor_settings()

	close_button_policy = int(editor_settings.get_setting(SETTING_CLOSE_BUTTON_POLICY))
	close_with_middle_mouse = bool(editor_settings.get_setting(SETTING_CLOSE_WITH_MIDDLE_MOUSE))
	max_tab_width = maxi(MIN_TAB_WIDTH, int(editor_settings.get_setting(SETTING_MAX_TAB_WIDTH)))

	tab_icons_visibility = int(editor_settings.get_setting(SETTING_TAB_ICONS_VISIBILITY))
	_tab_icons_extensions = _parse_extension_csv(str(editor_settings.get_setting(SETTING_TAB_ICONS_LISTED_EXTENSIONS)))
	show_help_page_icons = bool(editor_settings.get_setting(SETTING_TAB_ICONS_SHOW_FOR_HELP_PAGES))

	file_extensions_visibility = int(editor_settings.get_setting(SETTING_FILE_EXTENSIONS_VISIBILITY))
	_file_extensions_set = _parse_extension_csv(str(editor_settings.get_setting(SETTING_FILE_EXTENSIONS_LISTED_EXTENSIONS)))

	dim_inactive_pane_by = clampi(int(editor_settings.get_setting(SETTING_DIM_INACTIVE_PANE_BY)), MIN_PERCENT, MAX_PERCENT)
	drop_pane_highlight_color = Color(editor_settings.get_setting(SETTING_DROP_PANE_HIGHLIGHT_COLOR))
	extend_active_pane_by = clampi(int(editor_settings.get_setting(SETTING_EXTEND_ACTIVE_PANE_BY)), MIN_PERCENT, MAX_PERCENT)

	open_help_and_definitions_in_opposite_pane = bool(editor_settings.get_setting(SETTING_OPEN_HELP_AND_DEFINITIONS_IN_OPPOSITE_PANE))
	restore_layout_on_boot = bool(editor_settings.get_setting(SETTING_RESTORE_LAYOUT_ON_BOOT))
	double_click_divider_to_center = bool(editor_settings.get_setting(SETTING_DOUBLE_CLICK_DIVIDER_TO_CENTER))
	tab_to_activate_after_close_or_drag = int(editor_settings.get_setting(SETTING_TAB_TO_ACTIVATE_AFTER_CLOSE_OR_DRAG))


func get_tab_close_display_policy() -> TabBar.CloseButtonDisplayPolicy:
	if(close_button_policy == CloseButtonPolicy.ALWAYS):
		return TabBar.CLOSE_BUTTON_SHOW_ALWAYS
	if(close_button_policy == CloseButtonPolicy.NEVER):
		return TabBar.CLOSE_BUTTON_SHOW_NEVER
	return TabBar.CLOSE_BUTTON_SHOW_ACTIVE_ONLY


func should_show_tab_icon(extension:String) -> bool:
	return _evaluate_extension_visibility(tab_icons_visibility, _tab_icons_extensions, extension)


func should_show_file_extension(extension:String) -> bool:
	return _evaluate_extension_visibility(file_extensions_visibility, _file_extensions_set, extension)


func _evaluate_extension_visibility(mode:int, extension_set:Dictionary[String, bool], extension:String) -> bool:
	if(mode == ExtensionFilterMode.ALWAYS_SHOW):
		return true
	if(mode == ExtensionFilterMode.ALWAYS_HIDE):
		return false
	if(mode == ExtensionFilterMode.SHOW_ONLY_LISTED):
		return !extension.is_empty() && extension_set.has(extension)
	return extension.is_empty() || !extension_set.has(extension)


func _erase_deprecated_settings(editor_settings:EditorSettings) -> void:
	for setting_path:String in DEPRECATED_SETTINGS:
		if(editor_settings.has_setting(setting_path)):
			editor_settings.erase(setting_path)


func _register_setting(editor_settings:EditorSettings, setting_path:String, default_value:Variant, value_type:int, hint:int, hint_string:String) -> void:
	if(!editor_settings.has_setting(setting_path)):
		editor_settings.set_setting(setting_path, default_value)
	editor_settings.set_initial_value(StringName(setting_path), default_value, false)
	editor_settings.add_property_info({
		"name": setting_path,
		"type": value_type,
		"hint": hint,
		"hint_string": hint_string,
	})


func _parse_extension_csv(csv_text:String) -> Dictionary[String, bool]:
	var extension_set:Dictionary[String, bool] = {}
	var raw_parts:PackedStringArray = csv_text.split(CSV_DELIMITER, false)
	for raw_part:String in raw_parts:
		var normalized:String = raw_part.strip_edges().to_lower().trim_prefix(EXTENSION_STAR_DOT_PREFIX).trim_prefix(EXTENSION_DOT_PREFIX)
		if(!normalized.is_empty()):
			extension_set[normalized] = true
	return extension_set


func _resolve_default_drop_pane_highlight_color() -> Color:
	var default_color:Color = DEFAULT_DROP_PANE_HIGHLIGHT_FALLBACK_COLOR
	var editor_theme:Theme = EditorInterface.get_editor_theme()
	if(editor_theme.has_color(DROP_MARK_COLOR_THEME_NAME, TAB_BAR_THEME_TYPE)):
		default_color = editor_theme.get_color(DROP_MARK_COLOR_THEME_NAME, TAB_BAR_THEME_TYPE)
	elif(editor_theme.has_color(DROP_MARK_COLOR_THEME_NAME, TAB_CONTAINER_THEME_TYPE)):
		default_color = editor_theme.get_color(DROP_MARK_COLOR_THEME_NAME, TAB_CONTAINER_THEME_TYPE)
	elif(editor_theme.has_color(ACCENT_COLOR_THEME_NAME, EDITOR_THEME_TYPE)):
		default_color = editor_theme.get_color(ACCENT_COLOR_THEME_NAME, EDITOR_THEME_TYPE)

	if(default_color.a >= OPAQUE_ALPHA):
		default_color.a = DEFAULT_DROP_PANE_HIGHLIGHT_ALPHA
	return default_color
