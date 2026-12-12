extends SceneTree
## Prints the project's user data folder (user://) as one line
## "USERDIR <path>" and quits. Called by tools/asset_overrides.sh and
## tools/hot_reload.sh.
##
## Q: Why ask Godot for the folder instead of writing its path?
## A: The folder depends on the system (on macOS
##    ~/Library/Application Support/Godot/app_userdata/<name>, on Linux
##    ~/.local/share/godot/app_userdata/<name>, on Windows
##    %APPDATA%\Godot\app_userdata\<name>), on the project's config/name,
##    and on application/config/use_custom_user_dir. OS.get_user_data_dir()
##    applies all three for the project given with --path.
##
## Run: Godot --headless --path game -s <absolute path>/tools/godot/user_dir.gd


func _initialize() -> void:
	print("USERDIR " + OS.get_user_data_dir())
	quit(0)
