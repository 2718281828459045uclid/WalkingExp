class_name AssetFiles
extends RefCounted
## File questions the asset registry asks (Lesson 30). Static functions only.
##
## How the files relate:
##   AssetRegistry (src/assets/asset_registry.gd)   asks these questions
##   FileWatcher (src/assets/file_watcher.gd)       watches the paths found here
##
## Two kinds of files reach the game (README section 3.1):
##   text resources   .tres, .tscn, .gdshader: the game reads the file itself
##   imported assets  .png, .wav, .ogg: the editor converts the file once and
##                    writes the result into .godot/imported/; the game reads
##                    that result, never the source. The .import file beside
##                    the source names the result ([remap] path=...).
## Files in user:// are never imported. An override there is read with a
## runtime loader: Image.load_from_file, AudioStreamWAV.load_from_file,
## AudioStreamOggVorbis.load_from_file, or ResourceLoader for .tres/.res.

## Extensions accepted in the override folder, in the order of preference
## when two files share a logical name.
const OVERRIDE_EXTENSIONS: PackedStringArray = ["tres", "res", "png", "jpg", "jpeg", "webp", "wav", "ogg"]


## The file the game reads for an imported source, or "" when the path is
## not an imported asset (no .import file beside it).
static func import_target(source_path: String) -> String:
	var import_file := source_path + ".import"
	if not FileAccess.file_exists(import_file):
		return ""
	var config := ConfigFile.new()
	if config.load(import_file) != OK:
		return ""
	# Q: Why look for keys that start with "path."?
	# A: A texture imported for the GPU's compressed formats has one result
	#    per format (path.s3tc, path.etc2) and no plain "path" key.
	if config.has_section_key("remap", "path"):
		return str(config.get_value("remap", "path"))
	if config.has_section("remap"):
		for key in config.get_section_keys("remap"):
			if key.begins_with("path."):
				return str(config.get_value("remap", key))
	return ""


static func is_imported(path: String) -> bool:
	return import_target(path) != ""


## The logical name a file in the override folder stands for: its file
## name without the extension ("vo_murmur_01.wav" -> &"vo_murmur_01").
static func name_of_file(file_name: String) -> StringName:
	return StringName(file_name.get_basename())


## Override files in a folder, as {logical name: full path}. Files with an
## extension outside OVERRIDE_EXTENSIONS are left out. When two files share
## a name, the one whose extension comes first in OVERRIDE_EXTENSIONS wins.
static func list_overrides(folder: String) -> Dictionary:
	var found := {}
	if folder == "" or not DirAccess.dir_exists_absolute(folder):
		return found
	for file_name in DirAccess.get_files_at(folder):
		var extension := file_name.get_extension().to_lower()
		var rank := OVERRIDE_EXTENSIONS.find(extension)
		if rank < 0:
			continue
		var asset_name := name_of_file(file_name)
		if found.has(asset_name):
			var old_rank := OVERRIDE_EXTENSIONS.find(str(found[asset_name]).get_extension().to_lower())
			if old_rank <= rank:
				continue
		found[asset_name] = folder.path_join(file_name)
	return found


## Loads an override file into a new Resource, or returns null.
static func load_override(path: String) -> Resource:
	match path.get_extension().to_lower():
		"tres", "res":
			# Q: Why CACHE_MODE_REPLACE for an override as well?
			# A: The first load puts the object in the cache under its user://
			#    path. A later load of the same file then refreshes that
			#    object in place, so holders keep a valid reference.
			return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
		"png", "jpg", "jpeg", "webp":
			var image := Image.load_from_file(path)
			if image == null or image.is_empty():
				return null
			# Q: Why mipmaps?
			# A: The imported textures of this project have them (their
			#    .import files), and the shaders sample with mipmap filters.
			#    Without them a distant surface would shimmer.
			image.generate_mipmaps()
			return ImageTexture.create_from_image(image)
		"wav":
			return AudioStreamWAV.load_from_file(path)
		"ogg":
			return AudioStreamOggVorbis.load_from_file(path)
	return null


## May `candidate` stand in for `original`? Textures for textures, sounds
## for sounds; any other resource must have the same class and script.
static func compatible(original: Resource, candidate: Resource) -> bool:
	if original == null or candidate == null:
		return false
	if original is Texture2D:
		return candidate is Texture2D
	if original is AudioStream:
		return candidate is AudioStream
	return candidate.get_class() == original.get_class() and candidate.get_script() == original.get_script()
