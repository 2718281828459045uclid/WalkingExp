extends SceneTree
## Lesson 28: checks OscDecoder (src/audio/osc_decoder.gd) and OscReceiver
## (src/audio/osc_receiver.gd).
##   1. A /music/beat message written out byte by byte decodes to its
##      address, type tags and values.
##   2. Round trips: messages from OscEncoder and bundles from OscBundle
##      decode to what was encoded; the time tag survives to within 1 µs.
##   3. The types sclang can send beyond i f s: h d b T F N I, written by
##      hand.
##   4. Time tags: the tag 1 ("immediately") and a message outside a bundle
##      give 0; a bundle in a bundle gives its own tag to its messages.
##   5. Broken packets give an error text and keep the messages read
##      before the error; bundles nested deeper than MAX_DEPTH are refused.
##   6. OscReceiver on a local port: handlers by address, the signal, the
##      counters for unhandled and malformed packets; a second receiver
##      on a held port reports why it cannot bind.
## Run: Godot --headless --path game -s res://tests/test_28_osc_decoder.gd

var _failures := 0


func _initialize() -> void:
	_check_handwritten()
	_check_round_trips()
	_check_other_types()
	_check_timetags()
	_check_broken()
	await _check_receiver()
	print("test_28_osc_decoder: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_handwritten() -> void:
	# /music/beat 3 1 4 96.0 0.2, as 28_score.scd's beat routine sends it.
	var packet := PackedByteArray([
		0x2f, 0x6d, 0x75, 0x73, 0x69, 0x63, 0x2f, 0x62,  # "/music/b"
		0x65, 0x61, 0x74, 0x00,                          # "eat" + 0 (12 bytes)
		0x2c, 0x69, 0x69, 0x69, 0x66, 0x66, 0x00, 0x00,  # ",iiiff" + 0 0
		0x00, 0x00, 0x00, 0x03,                          # 3
		0x00, 0x00, 0x00, 0x01,                          # 1
		0x00, 0x00, 0x00, 0x04,                          # 4
		0x42, 0xc0, 0x00, 0x00,                          # 96.0
		0x3e, 0x4c, 0xcc, 0xcd,                          # 0.2 as float32
	])
	var result := OscDecoder.decode(packet)
	_expect(result.ok() and result.messages.size() == 1, "40-byte /music/beat decodes to one message")
	if result.messages.is_empty():
		return
	var m := result.messages[0]
	_expect(m.address == "/music/beat" and m.tags == "iiiff", "address /music/beat, tags iiiff")
	_expect(m.args.slice(0, 3) == [3, 1, 4] and m.args[3] == 96.0 and absf(m.args[4] - 0.2) < 1e-7 and m.args[4] != 0.2, "values 3 1 4 96.0 and %.10f (0.2 rounded to float32)" % m.args[4])
	_expect(m.timetag == 0.0, "a message outside a bundle has time tag 0")
	_expect(packet == OscEncoder.encode_message("/music/beat", [3, 1, 4, 96.0, 0.2]), "OscEncoder writes the same 40 bytes")


func _check_round_trips() -> void:
	var args := [-7, 2147483647, 1.5, "ionian", ""]
	var result := OscDecoder.decode(OscEncoder.encode_message("/round/trip", args))
	_expect(result.ok() and result.messages[0].tags == "iifss" and result.messages[0].args == args, "OscEncoder round trip: %s" % [result.messages[0].args if result.ok() else result.error])
	# Strings of every length mod 4 test the padding.
	var padding_ok := true
	for n in 9:
		var text := "abcdefghi".substr(0, n)
		var back := OscDecoder.decode(OscEncoder.encode_message("/s" + text, [text, 1]))
		padding_ok = padding_ok and back.ok() and back.messages[0].address == "/s" + text and back.messages[0].args == [text, 1]
	_expect(padding_ok, "addresses and strings of 0-8 characters: padding read back")

	var now := 1795385158.988703
	var beat := OscEncoder.encode_message("/music/beat", [8, 0, 4, 96.0, 0.2])
	var bar := OscEncoder.encode_message("/music/bar", [2, "IV", "dorian"])
	var elements: Array[PackedByteArray] = [beat, bar]
	var bundle := OscDecoder.decode(OscBundle.encode_bundle(now, elements))
	_expect(bundle.ok() and bundle.messages.size() == 2 and bundle.messages[0].address == "/music/beat" and bundle.messages[1].args == [2, "IV", "dorian"], "a bundle of /music/beat and /music/bar: both messages, in order")
	_expect(bundle.ok() and bundle.messages[0].timetag == bundle.messages[1].timetag and absf(bundle.messages[0].timetag - now) < 1e-6, "both carry the bundle's time tag; error %.3f µs" % ((bundle.messages[0].timetag - now) * 1e6 if bundle.ok() else INF))


func _check_other_types() -> void:
	var buffer := StreamPeerBuffer.new()
	buffer.big_endian = true
	buffer.put_data(OscEncoder.padded_string("/types"))
	buffer.put_data(OscEncoder.padded_string(",hdbTFNI"))
	buffer.put_64(-5000000000)
	buffer.put_double(0.1)
	buffer.put_32(3)
	buffer.put_data(PackedByteArray([7, 8, 9, 0]))  # 3 blob bytes and 1 zero of padding
	var result := OscDecoder.decode(buffer.data_array)
	var expected := [-5000000000, 0.1, PackedByteArray([7, 8, 9]), true, false, null, null]
	_expect(result.ok() and result.messages[0].args == expected, "h d b T F N I: %s" % [result.messages[0].args if result.ok() else result.error])
	var old := OscDecoder.decode(OscEncoder.padded_string("/old"))
	_expect(old.ok() and old.messages[0].address == "/old" and old.messages[0].args.is_empty(), "a message without a type tag string has no arguments")


func _check_timetags() -> void:
	_expect(OscDecoder.tag_to_unix(PackedByteArray([0, 0, 0, 0, 0, 0, 0, 1])) == 0.0, "tag 1 (immediately) gives 0")
	var tag := OscBundle.timetag_bytes(1.5)
	_expect(OscDecoder.tag_to_unix(tag) == 1.5, "tag of Unix 1.5 s gives 1.5")
	var message := OscEncoder.encode_message("/a", [1])
	var inner_elements: Array[PackedByteArray] = [message]
	var inner := OscBundle.encode_bundle(2000000000.25, inner_elements)
	var outer_elements: Array[PackedByteArray] = [message, inner]
	var result := OscDecoder.decode(OscBundle.encode_bundle(0.0, outer_elements))
	_expect(result.ok() and result.messages.size() == 2 and result.messages[0].timetag == 0.0 and absf(result.messages[1].timetag - 2000000000.25) < 1e-6, "a bundle tagged immediately holding a message (tag 0) and a bundle (its own tag)")


func _check_broken() -> void:
	var good := OscEncoder.encode_message("/ok", [1])
	var cases := {
		"empty": PackedByteArray(),
		"5 bytes": PackedByteArray([0x2f, 0x61, 0, 0, 0]),
		"first byte x": PackedByteArray([0x78, 0, 0, 0]),
		"address without zero": PackedByteArray([0x2f, 0x61, 0x62, 0x63]),
		"tags without comma": OscEncoder.padded_string("/a") + OscEncoder.padded_string("i") + PackedByteArray([0, 0, 0, 1]),
		"int past the end": OscEncoder.padded_string("/a") + OscEncoder.padded_string(",i"),
		"unknown tag q": OscEncoder.padded_string("/a") + OscEncoder.padded_string(",q"),
		"blob past the end": OscEncoder.padded_string("/a") + OscEncoder.padded_string(",b") + PackedByteArray([0, 0, 0, 100]),
		"string without zero": OscEncoder.padded_string("/a") + OscEncoder.padded_string(",s") + PackedByteArray([0x61, 0x62, 0x63, 0x64]),
	}
	var refused := 0
	for label: String in cases:
		var result := OscDecoder.decode(cases[label])
		if not result.ok() and result.messages.is_empty():
			refused += 1
		else:
			print("       not refused: ", label)
	_expect(refused == cases.size(), "%d broken messages refused with an error text" % refused)

	# A bundle whose second element claims more bytes than there are.
	var buffer := StreamPeerBuffer.new()
	buffer.big_endian = true
	buffer.put_data(OscEncoder.padded_string("#bundle"))
	buffer.put_data(OscBundle.timetag_bytes(0.0))
	buffer.put_32(good.size())
	buffer.put_data(good)
	buffer.put_32(64)
	buffer.put_data(good)
	var partial := OscDecoder.decode(buffer.data_array)
	_expect(not partial.ok() and partial.messages.size() == 1 and partial.messages[0].address == "/ok", "a bundle with a broken second element: error '%s', the first message kept" % partial.error)

	# Bundles nested MAX_DEPTH and MAX_DEPTH + 1 deep.
	var packet := good
	for depth in OscDecoder.MAX_DEPTH:
		var elements: Array[PackedByteArray] = [packet]
		packet = OscBundle.encode_bundle(0.0, elements)
	var deepest_ok := OscDecoder.decode(packet).ok()
	var elements: Array[PackedByteArray] = [packet]
	var too_deep := OscDecoder.decode(OscBundle.encode_bundle(0.0, elements))
	_expect(deepest_ok and not too_deep.ok(), "%d nested bundles read, %d refused: '%s'" % [OscDecoder.MAX_DEPTH, OscDecoder.MAX_DEPTH + 1, too_deep.error])


func _check_receiver() -> void:
	var receiver := OscReceiver.new()
	receiver.listen_on_ready = false
	root.add_child(receiver)
	var port := 9150
	while not receiver.listen(port) and port < 9200:
		port += 1
	_expect(receiver.bound, "OscReceiver bound to 127.0.0.1:%d" % port)
	if not receiver.bound:
		receiver.queue_free()
		return

	var beats: Array = []
	var everything: Array = []
	receiver.register("/music/beat", func(m: OscDecoder.Message) -> void: beats.append(m))
	receiver.message_received.connect(func(m: OscDecoder.Message) -> void: everything.append(m.address))
	var sender := OscSender.new()
	sender.set_destination("127.0.0.1", port)
	sender.send_bundle(Time.get_unix_time_from_system() + 0.2, [["/music/beat", [0, 0, 4, 96.0, 0.2]], ["/music/bar", [0, "I", "ionian"]]])
	sender.send("/music/beat", [0, 1, 4, 96.0, 0.2])
	sender.send("/other", [])
	var socket := PacketPeerUDP.new()
	socket.set_dest_address("127.0.0.1", port)
	socket.put_packet(PackedByteArray([0x78, 0, 0, 0]))

	# Wait until the four packets are in the socket's buffer, then read them.
	var waited := 0
	while waited < 100 and receiver.packets_received < 4:
		await process_frame
		waited += 1
	_expect(receiver.packets_received == 4 and receiver.messages_received == 4, "4 packets, 4 messages received after %d frames" % waited)
	_expect(beats.size() == 2 and beats[0].timetag > 0.0 and beats[1].timetag == 0.0 and beats[0].arrival_unix > 0.0, "the /music/beat handler got both beats: the bundled one with its tag, the plain one with 0")
	_expect(everything == ["/music/beat", "/music/bar", "/music/beat", "/other"], "message_received: every message in packet order")
	_expect(receiver.unhandled == 2 and receiver.malformed == 1 and not receiver.last_error.is_empty(), "unhandled 2 (/music/bar, /other), malformed 1: '%s'" % receiver.last_error)

	var second := OscReceiver.new()
	second.listen_on_ready = false
	root.add_child(second)
	var taken := second.listen(port)
	_expect(not taken and not second.bound and second.last_error.contains(str(port)), "a second receiver on port %d does not bind: '%s'" % [port, second.last_error])
	second.queue_free()
	receiver.stop()
	_expect(not receiver.bound, "stop() closes the socket")
	sender.free()
	receiver.queue_free()
	await process_frame


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok   ", message)
	else:
		_failures += 1
		print("  FAIL ", message)
