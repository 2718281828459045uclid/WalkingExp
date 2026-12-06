// 33_menu.scd
// The settings screen's audio levels and the pause menu (Lesson 33), on
// the Lesson 29 mix: a level stage at the head of the master group, and
// responders that move the family faders and lower the mix while the
// game is paused.
//
// How the files relate:
//   game/src/ui/game_settings.gd   sends, when an audio slider moves, when
//                       the settings load, and on every /mix/ready:
//     /mix/level  name level     s f    name: master, voice or music;
//                                       level: dB offset, -120 for muted
//   game/src/ui/pause_menu.gd   sends when the menu opens and closes:
//     /game/pause  paused        i      1 open (tree paused), 0 closed
//   29_mix.scd          block 4 builds the mix: ~mix.synths holds a
//                       \mixStrip per family (argument gainDb, the fader),
//                       ~mix.nodeGroups the groups, ~mix.busIndex[\master]
//                       the bus that \mixMaster limits. Block 2 here puts
//                       \menuLevel at the head of the master group, so it
//                       scales the master bus before the limiter reads it
//                       (README section 3.7). A family's level sets that
//                       strip's fader to the family's gainDb plus the
//                       offset, so 0 dB gives back the fader of Lesson 29.
//   tools/menu_nrt.sh   renders block 1 offline and measures the level
//                       stage: the pause fade and the return, a level step
//
// The pause rule: /game/pause 1 lowers the whole SuperCollider mix by
// pausedDb (12 dB) over fadeTime and does not stop it. The settings page
// changes levels while the game is paused; a silent mix would leave
// nothing to listen to. Godot's own players stop while the tree is paused
// (README section 3.2).
//
// Block 1 needs no server (it builds a SynthDef). Block 2 needs the mix:
// boot the server yourself (s.boot), run 29_mix.scd blocks 1-4, then
// block 2 here. Block 3 reports, block 4 stops and restores the faders.


// 1. The level stage (no server).
(
var channels;
channels = (~mix !? { ~mix.channels }) ? ~speakers ? 2;

// Replaces the bus with itself times a gain: the master level plus, while
// paused, pausedDb.
SynthDef(\menuLevel, { |bus = 0, levelDb = 0, paused = 0, pausedDb = -12, fadeTime = 0.25|
	var targetDb, gainDb;
	targetDb = levelDb + (paused * pausedDb);
	// Q: Why lag the dB value and not the amplitude?
	// A: Lag is a one-pole filter. In each instant it closes the same
	//    fraction of the distance left, in whatever unit it is given, and
	//    it is within 1/1000 of the step after fadeTime. The level moves
	//    fast at first and slow at the end: 9 of the pause's 12 dB in the
	//    first 0.05 s, the last 3 dB over the next 0.2 s. On dB, a drop
	//    and a rise of the same size take the same time: within 0.5 dB of
	//    the target after 0.115 s both ways (tools/menu_nrt.sh). On the
	//    amplitude, the drop would take 0.142 s and the return 0.094 s
	//    (computed from the same decay).
	// Q: And a fade even in loudness, the same dB per second throughout?
	// A: That is a straight ramp in dB: VarLag.kr(targetDb, fadeTime, 0)
	//    (curvature 0, a line) or Line. For a mute the dB lag is close to
	//    a cut (README P8(d)).
	gainDb = Lag.kr(targetDb, fadeTime);
	ReplaceOut.ar(bus, In.ar(bus, channels) * gainDb.dbamp);
}).add;

"menu SynthDef added: % channels".format(channels).postln;
)


// 2. The responders, on the mix. Run 29_mix.scd blocks 1-4 first.
(
var mix, menu;
mix = ~mix;
menu = ();
~menu = menu;
menu.offsets = ();
menu.paused = 0;
if(mix.isNil or: { mix.nodeGroups.isNil }) {
	"33_menu.scd: run 29_mix.scd blocks 1-4 first".warn;
} {
	// Q: Why the head of the master group?
	// A: \mixMaster, in the master group, reads the master bus. A synth at
	//    the head of the same group runs before it in each control block,
	//    after every strip and effect has written the bus.
	// The key is `stage`, not `synth`: Event has a method `synth`, and a
	// method name cannot serve as a key in the menu.key form.
	menu.stage = Synth.head(mix.nodeGroups[\master], \menuLevel, [bus: mix.busIndex[\master]]);
};

OSCdef(\mixLevel, { |msg|
	var name, levelDb, index;
	name = msg[1].asSymbol;
	levelDb = msg[2];
	menu.offsets[name] = levelDb;
	if(name == \master) {
		menu.stage !? { |stage| stage.set(\levelDb, levelDb) };
	} {
		index = mix !? { mix.familyIndex(name) };
		if(index.notNil and: { mix.synths.notNil }) {
			mix.synths[name].set(\gainDb, mix.families[index][\gainDb] + levelDb);
		} {
			"33_menu.scd: no family %".format(name).warn;
		};
	};
}, '/mix/level');

OSCdef(\gamePause, { |msg|
	menu.paused = msg[1].clip(0, 1);
	menu.stage !? { |stage| stage.set(\paused, menu.paused) };
}, '/game/pause');

"OSCdef(\\mixLevel) on /mix/level, OSCdef(\\gamePause) on /game/pause".postln;
)


// 3. Report: the offsets received and the faders they give.
(
var mix, menu;
mix = ~mix;
menu = ~menu;
"paused: %".format(menu !? { menu.paused }).postln;
"master offset: % dB".format((menu !? { menu.offsets[\master] }) ? 0).postln;
mix !? {
	mix.families.do { |f|
		var offset;
		offset = (menu !? { menu.offsets[f[\name]] }) ? 0;
		"%: fader % dB + offset % dB = % dB".format(f[\name], f[\gainDb], offset, f[\gainDb] + offset).postln;
	};
};
)


// 4. Stop: free the level stage and give the strips their Lesson 29 faders.
(
var mix, menu;
mix = ~mix;
menu = ~menu;
OSCdef(\mixLevel).free;
OSCdef(\gamePause).free;
menu !? { menu.stage !? { |stage| stage.free } };
if(mix.notNil and: { mix.synths.notNil }) {
	mix.families.do { |f| mix.synths[f[\name]].set(\gainDb, f[\gainDb]) };
};
~menu = nil;
"menu responders freed; faders restored".postln;
)
