// 32_dialogue.scd
// Typewriter blips of the dialogue box (Lesson 32), played on the voice
// family's bus of the Lesson 29 mix, so that they key the duck of music,
// ambience and wind as a spoken line does.
//
// How the files relate:
//   game/src/dialogue/dialogue_sound.gd   sends, while a line without a
//                       recorded voice is revealed and VoiceLine routes to
//                       SuperCollider, one message per blip_every visible
//                       characters (at most one per frame):
//     /dialogue/blip  freq      f      Hz, 440 times a step of the major
//                                      pentatonic scale chosen by the
//                                      character
//   29_mix.scd          block 4 builds the mix: ~mix[\route].(defName)
//                       gives the family bus of a SynthDef, ~mix.nodeGroups
//                       the groups. Block 2 here adds \dialogueBlip to the
//                       voice family (~mix.familyOf), so a blip passes the voice
//                       strip (fader -11.1 dB), writes the duck's key, and
//                       is sent to the zone reverbs like the voice line.
//                       Lines with a recorded voice need nothing here: the
//                       game sends /mix/voice, which 29_mix.scd plays.
//   tools/dialogue_nrt.sh   renders block 1 offline through the voice strip
//                       and the duck probe of 29_mix.scd and reports the
//                       blip's level and the duck's gain under a blip train
//
// Block 1 needs no server (it builds a SynthDef). Block 2 needs the mix:
// boot the server yourself (s.boot), run 29_mix.scd blocks 1-4, then
// block 2 here. Block 3 frees the responder.


// 1. The blip (no server).
(
var channels;
channels = (~mix !? { ~mix.channels }) ? ~speakers ? 2;

// A sine with a quieter octave above it, 2 ms rise, then a decay close
// to the exponential one of DialogueSound.make_blip() in Godot. The peak
// stays below amp: -7.2 dBFS at amp 0.5 (tools/dialogue_nrt.sh).
SynthDef(\dialogueBlip, { |out = 0, freq = 440, amp = 0.5, dur = 0.06|
	var env, sig;
	// Q: Why Env.perc with curve -4 and not an XLine?
	// A: The game's blip decays as exp(-t / (dur / 5)), 43 dB over dur.
	//    Env.perc's curve -4 bends the release segment toward that shape
	//    and ends at 0, where the synth frees itself.
	env = EnvGen.ar(Env.perc(0.002, dur, 1, -4), doneAction: Done.freeSelf);
	sig = (SinOsc.ar(freq) + (0.25 * SinOsc.ar(2 * freq))) / 1.25;
	Out.ar(out, (sig * env * amp) ! channels);
}).add;

"dialogue SynthDef added: % channels".format(channels).postln;
)


// 2. The responder, on the voice bus of the mix. Run 29_mix.scd blocks 1-4 first.
(
var mix;
mix = ~mix;
if(mix.isNil or: { mix.nodeGroups.isNil }) {
	"32_dialogue.scd: run 29_mix.scd blocks 1-4 first; blips go to the hardware outputs".warn;
};
mix !? { mix.familyOf[\dialogueBlip] = \voice };

OSCdef(\dialogueBlip, { |msg|
	var args;
	args = [freq: msg[1]];
	// Q: Why the source group?
	// A: The voice strip, in the strip group, reads the voice bus. A synth
	//    that writes the bus must run before it in each control block
	//    (29_mix.scd, block 4).
	// Q: Why mix[\route] and not mix.route?
	// A: mix is an Event. mix.route calls the stored function at once with
	//    the Event itself as its first argument, and route takes no self
	//    argument: it would look up the Event as a SynthDef name and
	//    return the ambience bus. mix[\route] returns the function, which
	//    then gets \dialogueBlip.
	if(mix.notNil and: { mix.nodeGroups.notNil }) {
		Synth(\dialogueBlip, args ++ mix[\route].(\dialogueBlip), mix.nodeGroups[\source]);
	} {
		Synth(\dialogueBlip, args);
	};
}, '/dialogue/blip');

"OSCdef(\\dialogueBlip) listens on /dialogue/blip".postln;
)


// 3. Stop.
(
OSCdef(\dialogueBlip).free;
~mix !? { ~mix.familyOf.removeAt(\dialogueBlip) };
"dialogue responder freed".postln;
)
