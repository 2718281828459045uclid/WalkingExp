extends SceneTree
## Writes the game's Theme. Called by tools/ui_theme.sh.
##
## UiThemeBuilder.build() (game/src/ui/ui_theme_builder.gd) makes the
## Theme; ResourceSaver writes it, with its style boxes and fonts as
## sub-resources, to game/data/ui/walkingexp_theme.tres. The scenes of
## Lesson 33 assign that file. Run this after every change to the builder;
## tests/test_33_menu_scene.gd fails while the file and the builder differ.
##
## Prints one THEME line (types, variations, item counts) and RESULT.
## Exit code: 0, or 1 when the save fails.

const THEME_PATH := "res://data/ui/walkingexp_theme.tres"


func _initialize() -> void:
	var theme := UiThemeBuilder.build()
	var items := 0
	for type in theme.get_type_list():
		for data_type in Theme.DATA_TYPE_MAX:
			items += theme.get_theme_item_list(data_type, type).size()
	var variations := theme.get_type_variation_list(&"Label").size() + theme.get_type_variation_list(&"PanelContainer").size() + theme.get_type_variation_list(&"Panel").size()
	print("THEME %d types, %d type variations based on Label, PanelContainer or Panel, %d items, default font %s at %d px" % [theme.get_type_list().size(), variations, items, theme.default_font.get_class(), theme.default_font_size])
	var error := ResourceSaver.save(theme, THEME_PATH)
	print("RESULT %s %s" % [ProjectSettings.globalize_path(THEME_PATH), error_string(error)])
	quit(0 if error == OK else 1)
