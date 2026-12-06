class_name WavFile
extends RefCounted
## Reads and writes WAV files as 32-bit float samples (Lesson 29).
##
## How the files relate:
##   tools/godot/mix_measure.gd   reads the impulse responses of
##                                game/assets/audio/ir/ and the offline
##                                renders of tools/mix_nrt.sh
##   tools/godot/mix_godot.gd     writes Godot's captured output for
##                                listening
##   AudioMeasure (audio_measure.gd)  measures the channels read here
##
## A WAV file is a RIFF container: the 12 bytes "RIFF", size, "WAVE", then
## chunks, each a 4-letter id, a 32-bit little-endian size and the bytes.
## Two chunks matter here:
##   "fmt "  format code (1 integer PCM, 3 IEEE float, 0xFFFE extensible,
##           whose real code is the first two bytes of its sub-format),
##           channels, sample rate, bits per sample
##   "data"  the samples, interleaved: frame 0 channel 0, frame 0 channel 1,
##           frame 1 channel 0, ...
## The impulse responses are 32-bit float; the voice sample is 16-bit PCM.

const FORMAT_PCM := 1
const FORMAT_FLOAT := 3
const FORMAT_EXTENSIBLE := 0xFFFE

var sample_rate: int = 48000
var channels: int = 1
var frames: int = 0
## Interleaved samples, full scale ±1.
var data := PackedFloat32Array()
## Empty when the file was read; otherwise why not.
var error: String = ""


## Reads a WAV file. On failure the result's `error` says why and `frames`
## is 0. res:// paths work for folders Godot does not import (.gdignore).
static func read(path: String) -> WavFile:
	var wav := WavFile.new()
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 12 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or bytes.slice(8, 12).get_string_from_ascii() != "WAVE":
		wav.error = "not a RIFF WAVE file: %s" % path
		return wav
	var format := 0
	var bits := 0
	var position := 12
	# Q: Why walk the chunks instead of reading at fixed offsets?
	# A: Writers add other chunks ("LIST", "fact", "PEAK" from libsndfile)
	#    before "data", and "fmt " may be longer than 16 bytes. Each chunk's
	#    size says where the next one starts; odd sizes are padded to even.
	while position + 8 <= bytes.size():
		var id := bytes.slice(position, position + 4).get_string_from_ascii()
		var size := bytes.decode_u32(position + 4)
		var body := position + 8
		if id == "fmt ":
			format = bytes.decode_u16(body)
			wav.channels = bytes.decode_u16(body + 2)
			wav.sample_rate = bytes.decode_u32(body + 4)
			bits = bytes.decode_u16(body + 14)
			if format == FORMAT_EXTENSIBLE and size >= 26:
				format = bytes.decode_u16(body + 24)
		elif id == "data":
			var end := mini(body + size, bytes.size())
			wav.data = _convert(bytes.slice(body, end), format, bits)
			if wav.data.is_empty() and end > body:
				wav.error = "unsupported format %d with %d bits" % [format, bits]
				return wav
		position = body + size + (size & 1)
	if wav.channels > 0:
		wav.frames = wav.data.size() / wav.channels
	if wav.frames == 0 and wav.error.is_empty():
		wav.error = "no samples in %s" % path
	return wav


## Writes interleaved samples as a 32-bit float WAV file. Returns the error
## code of the file access (OK on success).
static func save(path: String, interleaved: PackedFloat32Array, channel_count: int, rate: int) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var payload := interleaved.to_byte_array()
	file.store_buffer("RIFF".to_ascii_buffer())
	file.store_32(36 + payload.size())
	file.store_buffer("WAVEfmt ".to_ascii_buffer())
	file.store_32(16)
	file.store_16(FORMAT_FLOAT)
	file.store_16(channel_count)
	file.store_32(rate)
	file.store_32(rate * channel_count * 4)
	file.store_16(channel_count * 4)
	file.store_16(32)
	file.store_buffer("data".to_ascii_buffer())
	file.store_32(payload.size())
	file.store_buffer(payload)
	file.close()
	return OK


## One channel's samples.
func channel(index: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(frames)
	for i in frames:
		out[i] = data[i * channels + index]
	return out


func duration_seconds() -> float:
	return float(frames) / float(sample_rate)


static func _convert(raw: PackedByteArray, format: int, bits: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if format == FORMAT_FLOAT and bits == 32:
		# Q: Why does to_float32_array() give the right values?
		# A: It reinterprets the bytes in the machine's byte order. WAV is
		#    little-endian, and so are x86 and Apple silicon.
		return raw.to_float32_array()
	if format != FORMAT_PCM:
		return out
	var width := bits / 8
	var count := raw.size() / width
	out.resize(count)
	for i in count:
		match bits:
			16:
				out[i] = raw.decode_s16(i * 2) / 32768.0
			24:
				# Three bytes, little-endian, two's complement.
				var value := raw[i * 3] | (raw[i * 3 + 1] << 8) | (raw[i * 3 + 2] << 16)
				if value >= 0x800000:
					value -= 0x1000000
				out[i] = value / 8388608.0
			32:
				out[i] = raw.decode_s32(i * 4) / 2147483648.0
			_:
				return PackedFloat32Array()
	return out
