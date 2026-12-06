class_name OscReceiver
extends Node
## Listens for OSC packets from SuperCollider on a UDP port (Lesson 28):
## the return channel that decision 0003 reserves on port 9000.
##
## How the files control each other:
##   PacketPeerUDP            bound to bind_address:port; holds the packets
##                            that arrived since the last poll
##   OscDecoder.decode()      turns each packet into messages
##   register(address, f)     callers (src/music/beat_follower.gd) ask for
##                            the messages of one address; f(message) runs
##                            for each, in packet order
##   signal message_received  every message, for callers that want all
##   audio/supercollider/28_score.scd   the sender: its beat clock sends
##                            /music/beat and /music/bar here
##
## Q: Why a node in the lesson scene and not an autoload like the "Osc"
##    sender (Lesson 04, decision 0005)?
## A: A port can be bound by one socket at a time. An autoload would bind
##    9000 in every scene and every test run, and two games started at once
##    would fight over it. As a node, only the scenes that want the music
##    listen, and a test can move the receiver to a free port with listen().
##    Lesson 04 R4 asked what makes a global receiver harder to reason about.
##
## Q: When are packets read?
## A: Once per frame, in _process(). A packet waits in the operating
##    system's buffer between frames, so the arrival time recorded here is
##    the poll time: up to one frame after the packet came in. Lesson 28 O4
##    measures what that adds to the latency; exercise E3 reads the socket
##    from a thread instead.

## The handler signature: func(message: OscDecoder.Message) -> void.
signal message_received(message: OscDecoder.Message)

## UDP port. 9000 is the return port of decision 0003.
@export_range(1, 65535) var port: int = 9000
## 127.0.0.1 accepts packets from this machine only; "*" from any address.
@export var bind_address := "127.0.0.1"
## When false, _ready() does not bind; call listen() later.
@export var listen_on_ready := true

## True while the socket is bound.
var bound := false
## Counters for the HUD and the tests.
var packets_received := 0
var messages_received := 0
## Packets that OscDecoder refused, and the last refusal's text.
var malformed := 0
var last_error := ""
## Messages whose address no handler registered.
var unhandled := 0

var _socket := PacketPeerUDP.new()
## address (String) -> Array of Callables
var _handlers := {}


func _ready() -> void:
	if listen_on_ready:
		listen(port)


func _exit_tree() -> void:
	stop()


## Binds the socket to a port (closing the old one first). Returns true on
## success. On failure (the port is taken, for example by a second game
## running) the node stays silent and `last_error` says why.
func listen(new_port: int) -> bool:
	stop()
	port = new_port
	var error := _socket.bind(port, bind_address)
	bound = error == OK
	if not bound:
		last_error = "cannot bind %s:%d (%s)" % [bind_address, port, error_string(error)]
		# Q: Why a warning and not an error?
		# A: A second copy of the game, or a test, may hold the port. The
		#    game works without the return channel; the HUD says so.
		push_warning("OscReceiver: " + last_error)
	return bound


func stop() -> void:
	if bound:
		_socket.close()
	bound = false


## Calls handler(message) for every message whose address equals `address`.
func register(address: String, handler: Callable) -> void:
	if not _handlers.has(address):
		_handlers[address] = []
	_handlers[address].append(handler)


func unregister(address: String, handler: Callable) -> void:
	if _handlers.has(address):
		_handlers[address].erase(handler)


func _process(_delta: float) -> void:
	poll()


## Reads every waiting packet and dispatches its messages. Returns the
## number of messages dispatched.
func poll() -> int:
	if not bound:
		return 0
	var count := 0
	while _socket.get_available_packet_count() > 0:
		var packet := _socket.get_packet()
		# Both clocks are read once per packet, right after it leaves the
		# socket's buffer.
		var arrival_unix := Time.get_unix_time_from_system()
		var arrival_usec := Time.get_ticks_usec()
		packets_received += 1
		var result := OscDecoder.decode(packet)
		if not result.ok():
			malformed += 1
			last_error = result.error
		for message in result.messages:
			message.arrival_unix = arrival_unix
			message.arrival_usec = arrival_usec
			dispatch(message)
			count += 1
	return count


## Hands one message to the registered handlers and the signal.
func dispatch(message: OscDecoder.Message) -> void:
	messages_received += 1
	var handlers: Array = _handlers.get(message.address, [])
	if handlers.is_empty():
		unhandled += 1
	for handler in handlers:
		handler.call(message)
	message_received.emit(message)
