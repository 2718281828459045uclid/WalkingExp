class_name OscDecoder
extends RefCounted
## Reads Open Sound Control 1.0 packets: the inverse of OscEncoder
## (Lesson 04) and OscBundle (Lesson 05). Lesson 28.
##
## How the files relate:
##   src/audio/osc_receiver.gd   receives UDP packets on port 9000 and
##                               hands each one to decode()
##   src/audio/osc_encoder.gd    writes the message layout read here
##   src/audio/osc_bundle.gd     writes the bundle layout read here;
##                               timetag_to_unix() converts the time tag
##   tests/test_28_osc_decoder.gd   hand-written packets, round trips
##                               through the encoder, broken packets
##
## A packet is either a message or a bundle (OSC 1.0, "OSC Packets"):
##
##   message   "/address" + 1-4 zero bytes   (first byte "/")
##             ",iffs" + 1-4 zero bytes      (the type tag string)
##             one block per argument
##   bundle    "#bundle" + 1 zero byte        (first byte "#")
##             time tag, 8 bytes
##             size (int32), element bytes    (a message or a bundle)
##             size (int32), element bytes ...
##
## Types read (the letter in the type tag string, then the block):
##   i  int32, 4 bytes        f  float32, 4 bytes     s, S  string
##   b  blob: int32 size, bytes, padding              h  int64, 8 bytes
##   d  float64, 8 bytes      T  true, F  false, N  nil, I  impulse (no bytes)
## sclang sends Integer as i, Float as f, Symbol and String as s.
##
## Q: Why does decode() return a Result with an error text instead of
##    stopping at the first problem with push_error()?
## A: A packet comes from another program. A broken or unexpected packet is
##    a fact about the outside world, not a bug in this game, and one bad
##    packet must not stop the next good one. The receiver counts the
##    errors and keeps the last text for the HUD.

## Bundles inside bundles deeper than this are refused (a malicious or
## broken packet could otherwise recurse without end).
const MAX_DEPTH := 8


## One decoded message.
class Message:
	var address := ""
	## The type tag string without the comma, for example "iiiff".
	var tags := ""
	## int, float, String, PackedByteArray, bool or null per argument.
	var args: Array = []
	## Unix seconds of the bundle that carried the message; 0.0 for a
	## message outside any bundle or in a bundle tagged "immediately".
	var timetag := 0.0
	## Set by OscReceiver: when the packet was read, Unix seconds
	## (Time.get_unix_time_from_system()) and microseconds since the engine
	## started (Time.get_ticks_usec()).
	var arrival_unix := 0.0
	var arrival_usec := 0


## The result of decode(): the messages in packet order, or an error.
class Result:
	var messages: Array[Message] = []
	## Empty when the packet was read without a problem.
	var error := ""

	func ok() -> bool:
		return error.is_empty()


## Reads one packet. On an error, `messages` holds what was read before it.
static func decode(packet: PackedByteArray) -> Result:
	var result := Result.new()
	result.error = _read_element(packet, 0.0, 0, result.messages)
	return result


## Reads a message or a bundle and appends its messages. Returns "" or an
## error text.
static func _read_element(bytes: PackedByteArray, timetag: float, depth: int, out: Array[Message]) -> String:
	if bytes.is_empty():
		return "empty packet"
	if bytes.size() % 4 != 0:
		return "size %d is not a multiple of 4" % bytes.size()
	# Q: How does the reader tell a message from a bundle?
	# A: By the first byte: every address starts with "/" and every bundle
	#    with "#bundle". The specification reserves "#" for this purpose.
	if bytes[0] == 0x2F:
		var message := Message.new()
		message.timetag = timetag
		var error := _read_message(bytes, message)
		if error.is_empty():
			out.append(message)
		return error
	if bytes[0] == 0x23:
		if depth >= MAX_DEPTH:
			return "bundles nested deeper than %d" % MAX_DEPTH
		return _read_bundle(bytes, depth, out)
	return "first byte 0x%02x is neither '/' nor '#'" % bytes[0]


static func _read_message(bytes: PackedByteArray, message: Message) -> String:
	var position := [0]
	var address = _read_string(bytes, position)
	if address == null:
		return "address is not terminated"
	message.address = address
	# Q: May a message have no type tag string at all?
	# A: OSC 1.0 asks for one, but says that a reader should accept old
	#    messages without it. A message that ends after its address has no
	#    arguments.
	if position[0] >= bytes.size():
		return ""
	var tags = _read_string(bytes, position)
	if tags == null:
		return "type tag string is not terminated"
	if not String(tags).begins_with(","):
		return "type tag string '%s' does not start with ','" % tags
	message.tags = String(tags).substr(1)
	var buffer := StreamPeerBuffer.new()
	buffer.big_endian = true
	buffer.data_array = bytes
	for tag in message.tags:
		buffer.seek(position[0])
		match tag:
			"i":
				if not _has(bytes, position, 4):
					return "int32 argument runs past the end"
				message.args.append(buffer.get_32())
				position[0] += 4
			"f":
				if not _has(bytes, position, 4):
					return "float32 argument runs past the end"
				message.args.append(buffer.get_float())
				position[0] += 4
			"h":
				if not _has(bytes, position, 8):
					return "int64 argument runs past the end"
				message.args.append(buffer.get_64())
				position[0] += 8
			"d":
				if not _has(bytes, position, 8):
					return "float64 argument runs past the end"
				message.args.append(buffer.get_double())
				position[0] += 8
			"s", "S":
				var text = _read_string(bytes, position)
				if text == null:
					return "string argument is not terminated"
				message.args.append(text)
			"b":
				if not _has(bytes, position, 4):
					return "blob size runs past the end"
				var size := buffer.get_32()
				position[0] += 4
				if size < 0 or position[0] + size > bytes.size():
					return "blob of %d bytes runs past the end" % size
				message.args.append(bytes.slice(position[0], position[0] + size))
				# The blob's bytes are padded with zeros to a multiple of 4.
				position[0] += (size + 3) / 4 * 4
			"T":
				message.args.append(true)
			"F":
				message.args.append(false)
			"N", "I":
				message.args.append(null)
			_:
				return "type tag '%s' is not supported" % tag
	return ""


static func _read_bundle(bytes: PackedByteArray, depth: int, out: Array[Message]) -> String:
	var position := [0]
	var head = _read_string(bytes, position)
	if head != "#bundle":
		return "bundle does not start with '#bundle'"
	if not _has(bytes, position, 8):
		return "bundle time tag runs past the end"
	var tag_bytes := bytes.slice(position[0], position[0] + 8)
	position[0] += 8
	var timetag := tag_to_unix(tag_bytes)
	var buffer := StreamPeerBuffer.new()
	buffer.big_endian = true
	buffer.data_array = bytes
	while position[0] < bytes.size():
		if not _has(bytes, position, 4):
			return "bundle element size runs past the end"
		buffer.seek(position[0])
		var size := buffer.get_32()
		position[0] += 4
		if size <= 0 or size % 4 != 0 or position[0] + size > bytes.size():
			return "bundle element of %d bytes does not fit" % size
		var error := _read_element(bytes.slice(position[0], position[0] + size), timetag, depth + 1, out)
		if not error.is_empty():
			return error
		position[0] += size
	return ""


## Unix seconds of an 8-byte time tag; 0.0 for the special tag 1
## ("immediately").
##
## Q: Why not call OscBundle.timetag_to_unix() for every tag?
## A: It converts every tag, and the tag 1 (0 seconds, fraction 1) would
##    come out as a date in 1900, about -2.2e9 Unix seconds. The decoder
##    gives that tag the value OscBundle.timetag_bytes() reads as
##    "immediately": 0.
static func tag_to_unix(bytes: PackedByteArray) -> float:
	var buffer := StreamPeerBuffer.new()
	buffer.big_endian = true
	buffer.data_array = bytes
	var seconds := buffer.get_u32()
	var fraction := buffer.get_u32()
	if seconds == 0 and fraction <= 1:
		return 0.0
	return OscBundle.timetag_to_unix(bytes)


## Reads a zero-terminated, zero-padded string at position[0] and moves the
## position past its padding. Returns null if no zero byte ends it.
##
## Q: Why is the position an Array of one int?
## A: GDScript passes an int by value. An Array is passed by reference, so
##    the function can move the caller's position, as a pointer would in C.
static func _read_string(bytes: PackedByteArray, position: Array) -> Variant:
	var start: int = position[0]
	var end := bytes.find(0, start)
	if end < 0:
		return null
	var length := OscEncoder.padded_length(end - start)
	if start + length > bytes.size():
		return null
	position[0] = start + length
	return bytes.slice(start, end).get_string_from_utf8()


static func _has(bytes: PackedByteArray, position: Array, count: int) -> bool:
	return position[0] + count <= bytes.size()
