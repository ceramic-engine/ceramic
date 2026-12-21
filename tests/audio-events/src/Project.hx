package;

import assets.Banks;
import assets.Buses;
import assets.Mixers;
import assets.Params;
import assets.Snapshots;
import ceramic.App;
import ceramic.AudioBank;
import ceramic.AudioEvent;
import ceramic.AudioEventCarrier;
import ceramic.AudioEventId;
import ceramic.AudioEventInstance;
import ceramic.AudioBus;
import ceramic.AudioFilter;
import ceramic.AudioFilterTypes;
import ceramic.AudioMixer;
import ceramic.Entity;
import ceramic.Float32Array;
import ceramic.Sound;
import ceramic.SoundPlayer;
import ceramic.Quad;
import ceramic.InitSettings;
import ceramic.SoundPlayerState;
import ceramic.Timer;
import ceramic.Fragment;
import ceramic.Timeline;
import ceramic.TimelineAudioEventKeyframe;
import ceramic.TimelineAudioEventTrack;

/**
 * Checks of the audio events (see `check.sh`): a bank loaded from a `.audio`
 * file, its events played by constant and by name, the choice of a sound,
 * the limits, the delay and the fades, the priorities.
 *
 * Nothing is heard: on the headless backend time passes for the sounds, and
 * on the web the output of the runner is muted.
 */
class Project extends Entity {

    var checks = 0;

    var failures = 0;

    var steps:Array<(next:()->Void)->Void> = [];

    var bank:AudioBank;

    var seed:Int = 12345;

    var stepIndex:Int = 0;

    function new(settings:InitSettings) {

        super();

        settings.targetWidth = 320;
        settings.targetHeight = 240;

        App.app.onceReady(this, ready);

    }

    function ready() {

        // The same choices on every run
        AudioEvent.random = () -> {
            seed = (seed * 1103515245 + 12345) & 0x7fffffff;
            return (seed % 100000) / 100000;
        };

        steps = [
            loading,
            playing,
            cooldown,
            sequence,
            shuffle,
            randomNoRepeat,
            maxInstances,
            delayAndFades,
            completes,
            voices,
            instanceSettings,
            carriedByVisual,
            timelineTrack,
            fragmentSounds,
            reload,
            mixerLoading,
            snapshots,
            ducking,
            mixerParams,
            eventParams,
            position,
            mixerReload,
            mixerUnloading,
            unloading,
            timingClock,
            timingRegion,
            timingScheduled,
            timingBatch,
            timingLevels,
            musicLoop,
            musicSections,
            musicLayersAndPause,
            musicFinish,
            musicNearLoopEnd,
            seeking,
            seekingPlain,
            musicChain,
            filterTypes,
            busLevels,
            effectsSteady,
            effectsTails
        ];

        Timer.delay(this, #if unity 240.0 #else 180.0 #end, () -> {
            fail('timed out');
            finish();
        });

        #if unity
        // The first frames of the editor are long ones: a delay could be
        // over before a sound started in the same frame got to play
        Timer.delay(this, 1.0, runNext);
        #else
        runNext();
        #end

    }

    function runNext():Void {

        if (steps.length == 0) {
            finish();
            return;
        }

        final step = steps.shift();
        stepIndex++;
        App.app.logger.info('step $stepIndex');
        try {
            step(() -> App.app.onceImmediate(runNext));
        }
        catch (e:Dynamic) {
            fail('uncaught: $e');
            finish();
        }

    }

    inline function audio() return App.app.audio;

    inline function assets() return App.app.assets;

/// Steps

    function loading(next:()->Void):Void {

        check('no bank before loading', audio().banks.length == 0);
        check('an event of a bank that is not loaded plays nothing', audio().play(Banks.PLAYER.JUMP).state == STOPPED);

        assets().add(Banks.PLAYER);
        assets().onceComplete(this, success -> {

            check('the bank loads', success);

            bank = audio().bank('player');
            check('the bank is found by name', bank != null);
            check('the bank is the one of the assets', bank != null && assets().bank(Banks.PLAYER) == bank && assets().bank('player') == bank);
            if (bank == null) {
                finish();
                return;
            }

            check('the bank has its events, in the order of the file', bank.events.length == 10 && bank.events[0].name == 'footstep' && bank.events[9].name == 'high');
            check('an event is found by name', bank.event('jump') != null && audio().event('player', 'jump') == bank.event('jump'));
            check('an unknown event is null', bank.event('nope') == null && audio().event('nope', 'jump') == null);

            final id:AudioEventId = Banks.PLAYER.FOOTSTEP;
            check('the constant of an event carries its bank and its name', id.bank == 'player' && id.name == 'footstep');
            check('an id made by hand is the same', new AudioEventId('player', 'footstep') == id && bank.event('footstep').id == id);

            final footstep = bank.event('footstep');
            check('settings are read', footstep.bus == 'sfx' && near(footstep.volume, 0.8) && footstep.avoidLast == 2 && footstep.sounds.length == 4);
            check('ranges are read', near(footstep.volumeMin, 0.7) && near(footstep.volumeMax, 1) && near(footstep.pitchMin, 0.94) && near(footstep.pitchMax, 1.06));
            check('weights are read', near(footstep.sounds[2].weight, 2) && near(footstep.sounds[0].weight, 1));
            check('what the file does not give is the default', near(bank.event('jump').volume, 0.5) && bank.event('jump').maxInstances == 0 && !bank.event('jump').loop);

            check('the sounds of the bank are loaded', bank.sound('sounds/step_1') != null && bank.sound('sounds/tone') != null && bank.soundNames().length == 6);
            check('the sounds belong to the bank, not to the assets of the app', assets().sound('sounds/step_1') == null);
            check('a sound of the bank is never streamed', !bank.asset.assets.soundAsset('sounds/tone').stream);

            next();
        });
        assets().load();

    }

    function playing(next:()->Void):Void {

        check('the bus of the event does not exist yet', audio().bus('sfx') == null);

        final jump = audio().play(Banks.PLAYER.JUMP);
        check('an event plays', jump.state == PLAYING && jump.player != null && !jump.destroyed);
        check('its bus was created', audio().bus('sfx') != null && jump.player.bus == audio().bus('sfx'));
        check('it plays its sound at the volume of the event', jump.sound == bank.sound('sounds/jump') && near(jump.player.volume, 0.5));
        check('it is listed', audio().instances.length == 1 && bank.event('jump').instances.length == 1 && audio().instances[0] == jump);

        jump.stop();
        check('stopped: over and not listed', jump.state == STOPPED && jump.destroyed && audio().instances.length == 0 && bank.event('jump').instances.length == 0);
        check('stopped: its player is gone', audio().players.length == 0);

        final missing = audio().play(new AudioEventId('player', 'nope'));
        check('an unknown event gives an instance that is over', missing != null && missing.state == STOPPED && missing.destroyed);

        // Let the cooldown of jump pass before the next steps use it
        Timer.delay(this, 0.6, next);

    }

    function cooldown(next:()->Void):Void {

        final first = audio().play(Banks.PLAYER.JUMP);
        final second = audio().play(Banks.PLAYER.JUMP);
        check('played once', first.state == PLAYING);
        check('played again too soon: ignored', second.state == STOPPED && audio().players.length == 1);
        first.stop();

        Timer.delay(this, 0.6, () -> {
            final third = audio().play(Banks.PLAYER.JUMP);
            check('played again after the cooldown', third.state == PLAYING);
            third.stop();
            Timer.delay(this, 0.6, next);
        });

    }

    function indexOf(instance:AudioEventInstance):Int {

        final sounds = instance.event.sounds;
        for (i in 0...sounds.length) {
            if (bank.sound(sounds[i].sound) == instance.sound) return i;
        }
        return -1;

    }

    function sequence(next:()->Void):Void {

        final played = [];
        for (i in 0...7) {
            final instance = audio().play(Banks.PLAYER.SEQUENCE);
            played.push(indexOf(instance));
            instance.stop();
        }
        check('sequence: in the order of the list, then again (${played.join(',')})', played.join(',') == '0,1,2,0,1,2,0');

        next();

    }

    function shuffle(next:()->Void):Void {

        final played = [];
        for (i in 0...40) {
            final instance = audio().play(Banks.PLAYER.SHUFFLE);
            played.push(indexOf(instance));
            instance.stop();
        }

        var roundsOk = true;
        for (round in 0...10) {
            final seen = [false, false, false, false];
            for (i in 0...4) {
                final index = played[round * 4 + i];
                if (index < 0 || seen[index]) roundsOk = false;
                else seen[index] = true;
            }
        }
        check('shuffle: every sound once per round', roundsOk);

        var repeats = 0;
        for (i in 1...played.length) {
            if (played[i] == played[i - 1]) repeats++;
        }
        check('shuffle: never the same sound twice in a row ($repeats)', repeats == 0);

        var orders = new Map<String, Bool>();
        for (round in 0...10) {
            orders.set(played.slice(round * 4, round * 4 + 4).join(','), true);
        }
        check('shuffle: the order changes from a round to another', Lambda.count(orders) > 1);

        next();

    }

    function randomNoRepeat(next:()->Void):Void {

        final event = bank.event('footstep');
        final played = [];
        final counts = [0, 0, 0, 0];
        var volumesOk = true;
        var pitchesOk = true;
        var minVolume = 10.0;
        var maxVolume = 0.0;

        for (i in 0...400) {
            final instance = audio().play(Banks.PLAYER.FOOTSTEP);
            final index = indexOf(instance);
            played.push(index);
            if (index >= 0) counts[index]++;
            final volume = instance.player.volume;
            final pitch = instance.player.pitch;
            if (volume < 0.8 * 0.7 - 0.0001 || volume > 0.8 + 0.0001) volumesOk = false;
            if (pitch < 0.94 - 0.0001 || pitch > 1.06 + 0.0001) pitchesOk = false;
            if (volume < minVolume) minVolume = volume;
            if (volume > maxVolume) maxVolume = volume;
            instance.stop();
        }

        var repeats = 0;
        for (i in 2...played.length) {
            if (played[i] == played[i - 1] || played[i] == played[i - 2]) repeats++;
        }
        check('random, no repeat: none of the two sounds played last comes again ($repeats)', repeats == 0);
        check('random, no repeat: every sound comes (${counts.join(',')})', counts[0] > 0 && counts[1] > 0 && counts[2] > 0 && counts[3] > 0);
        check('random, no repeat: the heavier sound comes more often (${counts.join(',')})', counts[2] > counts[0] && counts[2] > counts[1] && counts[2] > counts[3]);
        check('the volume varies in its range ($minVolume to $maxVolume)', volumesOk && maxVolume - minVolume > 0.1);
        check('the pitch varies in its range', pitchesOk);
        check('nothing is left playing', audio().players.length == 0 && event.instances.length == 0);

        next();

    }

    function maxInstances(next:()->Void):Void {

        final a = audio().play(Banks.PLAYER.LIMITED);
        final b = audio().play(Banks.PLAYER.LIMITED);
        check('two instances play', a.state == PLAYING && b.state == PLAYING);
        final c = audio().play(Banks.PLAYER.LIMITED);
        check('a third one stops the oldest', a.state == STOPPED && b.state == PLAYING && c.state == PLAYING && bank.event('limited').instances.length == 2);
        bank.event('limited').stopAll();
        check('stopAll stops them', b.state == STOPPED && c.state == STOPPED && audio().players.length == 0);

        final d = audio().play(Banks.PLAYER.REFUSING);
        final e = audio().play(Banks.PLAYER.REFUSING);
        check('refuse: the first one keeps playing, the second one does not play', d.state == PLAYING && e.state == STOPPED && audio().players.length == 1);
        d.stop();

        final f = audio().play(Banks.PLAYER.QUIETEST);
        final g = audio().play(Banks.PLAYER.QUIETEST);
        g.volume = 0.2;
        final h = audio().play(Banks.PLAYER.QUIETEST);
        check('quietest: the one with the lowest volume is stopped', f.state == PLAYING && g.state == STOPPED && h.state == PLAYING);
        f.stop();
        h.stop();

        next();

    }

    function delayAndFades(next:()->Void):Void {

        var completed = false;
        final drone = audio().play(Banks.PLAYER.DRONE);
        drone.onceComplete(this, () -> completed = true);

        check('delay: the instance exists but its sound did not start', drone.state == PLAYING && drone.player == null && audio().players.length == 0);

        Timer.delay(this, 0.3, () -> {
            check('delay: the sound started', drone.player != null && audio().players.length == 1);
            if (drone.player == null) {
                next();
                return;
            }
            check('it plays on its bus and loops', drone.player.bus == audio().bus('music') && drone.player.loop);
            check('fade in: the volume is on its way (${drone.player.volume})', drone.player.volume > 0 && drone.player.volume < 0.6);

            Timer.delay(this, 0.4, () -> {
                check('fade in: the volume of the event is reached (${drone.player.volume})', near(drone.player.volume, 0.6));

                drone.stop();
                check('stop with a fade out: still there, on its way out', !drone.destroyed && drone.stopping && drone.state == PLAYING);

                Timer.delay(this, 0.15, () -> {
                    check('fade out: the volume goes down', !drone.destroyed && drone.player.volume < 0.6 && drone.player.volume > 0);

                    Timer.delay(this, 0.3, () -> {
                        check('fade out: over', drone.destroyed && drone.state == STOPPED && audio().players.length == 0);
                        check('a stopped instance does not complete', !completed);
                        next();
                    });
                });
            });
        });

    }

    function completes(next:()->Void):Void {

        var completed = 0;
        final jump = audio().play(Banks.PLAYER.JUMP);
        jump.onceComplete(this, () -> completed++);
        check('plays', jump.state == PLAYING);

        // The sound is 0.3 second long
        Timer.delay(this, 0.8, () -> {
            check('the end of the sound completes the instance', completed == 1);
            check('and the instance is over', jump.destroyed && jump.state == STOPPED && audio().instances.length == 0 && audio().players.length == 0);
            next();
        });

    }

    function voices(next:()->Void):Void {

        final previous = audio().maxVoices;
        audio().maxVoices = 3;

        final a = audio().play(Banks.PLAYER.HIGH);
        final b = audio().play(Banks.PLAYER.HIGH);
        final c = audio().play(Banks.PLAYER.HIGH);
        check('as many voices as allowed play', a.state == PLAYING && b.state == PLAYING && c.state == PLAYING);

        final low = audio().play(Banks.PLAYER.LOW);
        check('full: an event of a lower priority does not play', low.state == STOPPED && a.state == PLAYING && audio().players.length == 3);

        final d = audio().play(Banks.PLAYER.HIGH);
        check('full: an event of the same priority stops the oldest', d.state == PLAYING && a.state == STOPPED && audio().players.length == 3);

        b.stop();
        final low2 = audio().play(Banks.PLAYER.LOW);
        check('room again: the low priority plays', low2.state == PLAYING && audio().players.length == 3);

        final e = audio().play(Banks.PLAYER.HIGH);
        check('full: the lowest priority is the one that goes', e.state == PLAYING && low2.state == STOPPED && c.state == PLAYING && d.state == PLAYING);

        c.stop();
        d.stop();
        e.stop();
        audio().maxVoices = previous;
        check('nothing is left playing', audio().players.length == 0 && audio().instances.length == 0);

        next();

    }

    function instanceSettings(next:()->Void):Void {

        final tone = audio().play(Banks.PLAYER.HIGH);
        check('volume of the event', near(tone.player.volume, 0.5));

        tone.volume = 0.5;
        check('the volume of the instance multiplies it', near(tone.player.volume, 0.25));

        tone.pitch = 2;
        check('pitch of the instance', near(tone.player.pitch, 2));

        tone.pan = -0.5;
        check('pan of the instance', near(tone.player.pan, -0.5));

        tone.pause();
        check('paused', tone.paused && tone.state == PAUSED && tone.player.paused);
        tone.resume();
        check('resumed', !tone.paused && tone.state == PLAYING);

        Timer.delay(this, 0.3, () -> {
            check('its position goes on (${tone.position})', tone.position > 0.1);

            // Stopping the player from elsewhere ends the instance
            audio().bus('master').stopAll();
            check('its player was stopped: the instance is over', tone.destroyed && audio().instances.length == 0);
            next();
        });

    }

/// Events carried by visuals and triggered by timelines

    function countOf(name:String):Int {

        var count = 0;
        for (instance in audio().instances) {
            if (!instance.destroyed && instance.event != null && instance.event.name == name) count++;
        }
        return count;

    }

    function carriedByVisual(next:()->Void):Void {

        final torch = new Quad();
        torch.size(10, 10);
        check('carried: a visual that carries nothing has no carrier', torch.audioEvent == null && AudioEventCarrier.of(torch) == null);

        torch.audioEvent = Banks.PLAYER.DRONE;
        final carrier = AudioEventCarrier.of(torch);
        check('carried: the event plays as soon as it is set', carrier != null && torch.audioEvent == Banks.PLAYER.DRONE && countOf('drone') == 1 && carrier.instance != null);
        check('carried: what plays follows the visual', carrier.instance != null && carrier.instance.followed == torch);

        torch.audioTrigger = Banks.PLAYER.HIGH;
        check('carried: a trigger plays an event once, from the visual', countOf('high') == 1 && torch.audioTrigger == Banks.PLAYER.HIGH && countOf('drone') == 1);
        torch.audioTrigger = Banks.PLAYER.HIGH;
        check('carried: and again each time it is set', countOf('high') == 2);

        // An event whose bank is not there starts when it arrives
        final late = new Quad();
        late.audioEvent = new AudioEventId('later', 'hum');
        final lateBank = new AudioBank('later');
        lateBank.assets = assets().bankAsset(Banks.PLAYER).assets;

        afterFrames(3, () -> {
            check('carried: still one instance after a few frames', countOf('drone') == 1);
            check('carried: an event that is not there plays nothing', AudioEventCarrier.of(late).instance == null);
            lateBank.apply({ events: [{ name: 'hum', loop: true, sounds: ['sounds/tone'] }] });

            torch.active = false;
            afterFrames(3, () -> {
                check('carried: the event of a bank that arrived started', AudioEventCarrier.of(late).instance != null && countOf('hum') == 1);
                check('carried: an inactive visual is silent (its event fades out)', carrier.instance == null);
                torch.active = true;
                sample(0.6, () -> countOf('drone'), counts -> {
                    check('carried: it plays again when the visual is active again', carrier.instance != null && !carrier.instance.stopping);

                    torch.audioEvent = Banks.PLAYER.LOW;
                    check('carried: another event takes the place of the first', countOf('low') == 1 && carrier.instance != null && carrier.instance.event.name == 'low');
                    final low = carrier.instance;

                    torch.audioEvent = null;
                    check('carried: nothing carried, nothing plays for it', carrier.instance == null && (low.destroyed || low.stopping));

                    torch.audioEvent = Banks.PLAYER.DRONE;
                    final drone = carrier.instance;
                    torch.destroy();
                    late.destroy();
                    check('carried: the event stops with its visual', carrier.destroyed && (drone == null || drone.destroyed || drone.stopping));
                    lateBank.destroy();
                    audio().bus('master').stopAll();
                    afterFrames(2, () -> {
                        check('carried: nothing is left', audio().instances.length == 0);
                        next();
                    });
                });
            });
        });

    }

    function timelineTrack(next:()->Void):Void {

        final timeline = new Timeline();
        timeline.autoUpdate = false;
        timeline.fps = 10;
        timeline.loop = true;

        final track = new TimelineAudioEventTrack();
        track.add(new TimelineAudioEventKeyframe('player#high', 0, NONE));
        track.add(new TimelineAudioEventKeyframe('player#low', 5, NONE));
        track.add(new TimelineAudioEventKeyframe('player#sequence', 10, NONE));
        timeline.add(cast track);
        timeline.size = 20;

        final heard:Array<String> = [];
        track.onTrigger(this, (_, keyframe) -> heard.push(keyframe.value + '@' + keyframe.index));

        timeline.update(0.25);
        check('track: playing from the start triggers the keyframe of the first frame (${heard.join(',')})', heard.join(',') == 'player#high@0');
        timeline.update(0.25);
        check('track: a keyframe is triggered when the timeline reaches its frame (${heard.join(',')})', heard.join(',') == 'player#high@0');
        timeline.update(0.1);
        check('track: once (${heard.join(',')})', heard.join(',') == 'player#high@0,player#low@5');
        timeline.update(0.2);
        check('track: not again (${heard.join(',')})', heard.length == 2);
        timeline.update(0.5);
        check('track: the keyframe of the last frame is triggered when the track gets there (${heard.join(',')})', heard.length == 3 && heard[2] == 'player#sequence@10');
        heard.pop();

        // A jump triggers nothing
        timeline.seek(15);
        check('track: a jump over a keyframe triggers nothing', heard.length == 2);

        // A turn of the loop: the start again
        timeline.update(0.7);
        check('track: a turn of the loop triggers what is at the start again (${heard.join(',')})', heard.length == 3 && heard[2] == 'player#high@0');

        // Playing on from the frame of a keyframe triggers it
        timeline.seek(5);
        timeline.update(0.05);
        check('track: playing on from a keyframe triggers it (${heard.join(',')})', heard.length == 4 && heard[3] == 'player#low@5');

        // A long frame goes over several
        timeline.seek(0);
        heard.resize(0);
        timeline.update(1.5);
        check('track: a long frame triggers every keyframe it went over, in order (${heard.join(',')})', heard.join(',') == 'player#high@0,player#low@5,player#sequence@10');

        timeline.destroy();
        next();

    }

    function fragmentSounds(next:()->Void):Void {

        final data:Dynamic = {
            id: 'sounds',
            width: 100,
            height: 100,
            fps: 10,
            items: [
                { id: 'torch', type: 'ceramic.Quad', fields: { x: 10, audioEvent: 'player#drone' } },
                { id: 'hero', type: 'ceramic.Quad', fields: { x: 50 } },
                { id: 'bell', type: 'ceramic.Quad', fields: { x: 80, audioTrigger: 'player#footstep' } }
            ],
            tracks: [
                { entity: 'hero', field: 'audioTrigger', loop: false, keyframes: [
                    { index: 2, easing: 'NONE', value: 'player#high' },
                    { index: 6, easing: 'NONE', value: 'player#low' }
                ] }
            ]
        };

        final footsteps = countOf('footstep');
        final fragment = new Fragment(assets());
        fragment.fragmentData = data;
        check('fragment: a field audioTrigger plays its event once when the fragment loads', countOf('footstep') == footsteps + 1);

        final torch:Quad = cast fragment.get('torch');
        final hero:Quad = cast fragment.get('hero');
        check('fragment: an item carries the event its file gives it', torch != null && torch.audioEvent == Banks.PLAYER.DRONE && countOf('drone') == 1);
        final track = fragment.timeline != null ? fragment.timeline.get('hero#audioTrigger') : null;
        check('fragment: a track on a field of audio event is a track of audio events', track != null && Std.isOfType(track, TimelineAudioEventTrack));
        check('fragment: nothing is triggered before the timeline plays', countOf('high') == 0 && countOf('low') == 0);

        if (fragment.timeline != null) {
            fragment.timeline.autoUpdate = false;
            fragment.timeline.loop = false;
            fragment.timeline.update(0.4);
            check('fragment: the timeline triggers the event of a keyframe on its visual', countOf('high') == 1 && hero.audioTrigger == Banks.PLAYER.HIGH && countOf('low') == 0);
            var followed = false;
            for (instance in audio().instances) if (instance.event.name == 'high' && instance.followed == hero) followed = true;
            check('fragment: what it plays follows the visual', followed);
            fragment.timeline.update(0.4);
            check('fragment: then the next one', countOf('low') == 1);
        }

        fragment.destroy();
        afterFrames(2, () -> {
            var droneLeft = false;
            for (instance in audio().instances) if (instance.event.name == 'drone' && !instance.stopping) droneLeft = true;
            check('fragment: the carried event stops with the fragment', !droneLeft);
            audio().bus('master').stopAll();
            afterFrames(2, () -> {
                check('fragment: nothing is left', audio().instances.length == 0);
                next();
            });
        });

    }

    function reload(next:()->Void):Void {

        final footstep = bank.event('footstep');
        final revision = bank.revision;
        final playing = footstep.play();
        final factor = playing.player.volume / 0.8;
        final gone = bank.event('high').play();

        // What a changed file would bring: footstep lower and on two sounds, "high" removed, "new" added
        bank.apply({
            version: 1,
            events: ([
                { name: 'footstep', bus: 'sfx', volume: 0.4, pitch: 2, sounds: ['sounds/step_1', 'sounds/step_2'] },
                { name: 'new', sounds: ['sounds/jump'] }
            ] : Array<Dynamic>)
        });

        check('reload: the revision of the bank goes up', bank.revision == revision + 1);
        check('reload: an event keeps its identity', bank.event('footstep') == footstep);
        check('reload: it has its new settings', near(footstep.volume, 0.4) && footstep.sounds.length == 2 && near(footstep.volumeMin, 1));
        check('reload: what plays takes the new volume and pitch', playing.state == PLAYING && near(playing.player.volume, 0.4 * factor) && playing.player.pitch > 1.8);
        check('reload: a removed event is gone and its instances are stopped', bank.event('high') == null && gone.state == STOPPED);
        check('reload: a new event can be played', bank.events.length == 2 && bank.event('new') != null && bank.event('new').play().state == PLAYING);

        bank.event('new').stopAll();
        playing.stop();

        next();

    }

/// Mixer

    inline function mixVolume(name:String):Float return @:privateAccess audio().bus(name).mixVolume;

    inline function mixPan(name:String):Float return @:privateAccess audio().bus(name).mixPan;

    inline function mixPitch(name:String):Float return @:privateAccess audio().bus(name).mixPitch;

    inline function close(a:Float, b:Float, tolerance:Float = 0.02):Bool return Math.abs(a - b) <= tolerance;

    /**
     * Reads a value at every frame for a while. Fixed delays are no way to
     * catch a value on its way: frames are not that regular.
     */
    function sample(seconds:Float, read:()->Float, done:(values:Array<Float>)->Void):Void {

        final values:Array<Float> = [read()];
        var left = seconds;
        var handler:Float->Void = null;
        handler = delta -> {
            left -= delta;
            values.push(read());
            if (left <= 0) {
                App.app.offUpdate(handler);
                done(values);
            }
        };
        App.app.onUpdate(this, handler);

    }

    /** A parameter that changed is followed at the next frame: lets a few of them pass */
    function afterFrames(frames:Int, done:()->Void):Void {

        var left = frames;
        var handler:Float->Void = null;
        handler = delta -> {
            left--;
            if (left <= 0) {
                App.app.offUpdate(handler);
                done();
            }
        };
        App.app.onUpdate(this, handler);

    }

    /** Whether one of the values is strictly between the two given ones */
    function passedBetween(values:Array<Float>, a:Float, b:Float):Bool {

        final low = Math.min(a, b) + 0.0005;
        final high = Math.max(a, b) - 0.0005;
        for (value in values) {
            if (value > low && value < high) return true;
        }
        return false;

    }

    /** Whether the values only go one way, from the first to the last */
    function oneWay(values:Array<Float>):Bool {

        final up = values[values.length - 1] >= values[0];
        for (i in 1...values.length) {
            if (up && values[i] < values[i - 1] - 0.0001) return false;
            if (!up && values[i] > values[i - 1] + 0.0001) return false;
        }
        return true;

    }

    function cutoff():Float {
        final filter = audio().mixer.filter('music', 'lowpass');
        return filter != null ? filter.getParam('cutoffFrequency') : -1;
    }

    function mixerLoading(next:()->Void):Void {

        check('no mixer before loading', audio().mixer == null && audio().bus('voices') == null);
        check('sfx and music exist already: events created them', audio().bus('sfx') != null && audio().bus('music') != null);
        check('a snapshot without a mixer changes nothing', !audio().snapshot('paused').active);

        check('constants of the mixer', Buses.MUSIC == 'music' && Buses.MASTER == 'master' && Snapshots.PAUSED == 'paused' && Snapshots.UNDERWATER == 'underwater');
        check('constants of the parameters, those of events included', Params.INTENSITY == 'intensity' && Params.HEALTH == 'health' && Params.RPM == 'rpm');

        // Set by the code before the mixer is loaded: kept
        audio().setParam(Params.INTENSITY, 0.25);

        assets().add(Mixers.MAIN);
        assets().add(Banks.WORLD);
        assets().onceComplete(this, success -> {

            check('the mixer and a second bank load', success && audio().banks.length == 2);

            final mixer = audio().mixer;
            check('the mixer is there', mixer != null && assets().mixer(Mixers.MAIN) == mixer && mixer.name == 'main');
            if (mixer == null) {
                finish();
                return;
            }

            check('its busses exist', audio().bus(Buses.MUSIC) != null && audio().bus('voices') != null && audio().bus('ambience') != null && mixer.busNames.length == 5);
            check('levels of the file', near(mixVolume('music'), 0.7) && near(mixVolume('sfx'), 0.9) && near(mixVolume('master'), 1));
            check('a muted bus of the file is silent', near(mixVolume('ambience'), 0));
            check('pan and pitch of the file', near(mixPan('voices'), 0.25) && near(mixPitch('voices'), 1.5));
            check('the volume of a bus stays to the code', near(audio().bus('music').volume, 1));

            #if headless
            final volumes = App.app.backend.audio.busVolumes;
            audio().bus('music').volume = 0.5;
            check('what is heard is both volumes multiplied', near(volumes[audio().bus('music').index], 0.35));
            audio().bus('music').volume = 1;
            #end

            check('filters of the file', audio().bus('music').filters.length == 1 && mixer.filter('music', 'lowpass') == audio().bus('music').filters[0]);
            check('params of a filter (${cutoff()})', near(cutoff(), 12000));

            check('parameters are declared', audio().param('intensity') != null && audio().param('health') != null && mixer.paramNames.length == 2);
            check('a parameter has its default', near(audio().getParam(Params.HEALTH), 100));
            check('a parameter set before the mixer keeps its value', near(audio().getParam(Params.INTENSITY), 0.25));
            audio().setParam(Params.HEALTH, 500);
            check('a parameter stays in its range', near(audio().getParam(Params.HEALTH), 100));
            audio().param('intensity').jump(0);

            check('snapshots are there', mixer.snapshots.length == 2 && mixer.snapshot('paused') != null && audio().snapshot(Snapshots.PAUSED) == mixer.snapshot('paused'));

            final sound = audio().play(Banks.WORLD.VOICE);
            check('a sound on a bus of the mixer gets its pan and pitch', near(sound.player.pan, 0) && sound.state == PLAYING);
            sound.stop(0);

            Timer.delay(this, 0.1, next);
        });
        assets().load();

    }

    function snapshots(next:()->Void):Void {

        final paused = audio().snapshot(Snapshots.PAUSED);
        final underwater = audio().snapshot(Snapshots.UNDERWATER);

        paused.apply();
        check('applied: active, on its way', paused.active && paused.weight < 1);

        var followed = true;
        sample(0.6, () -> {
            // At every frame the busses are where the weight of the snapshot puts them
            if (!close(mixVolume('music'), 0.7 + (0.2 - 0.7) * paused.weight, 0.001) || !close(mixVolume('sfx'), 0.9 * (1 - paused.weight), 0.001)) followed = false;
            return paused.weight;
        }, weights -> {
            check('its weight goes from 0 to 1 over its blend in time', passedBetween(weights, 0, 1) && oneWay(weights));
            check('the busses follow its weight', followed);

            App.app.onceImmediate(() -> {
                check('fully applied: its volume and its mute', near(paused.weight, 1) && near(mixVolume('music'), 0.2) && near(mixVolume('sfx'), 0));
                check('what it does not name is left alone', near(mixVolume('ambience'), 0) && near(mixPitch('voices'), 1.5));

                underwater.apply(0);
                afterFrames(3, () -> {
                    check('a second snapshot on top: the later one of the file wins where both speak', near(mixVolume('music'), 0.5) && near(mixPitch('music'), 0.8) && near(mixVolume('sfx'), 0));
                    check('a snapshot can unmute a bus', near(mixVolume('ambience'), 0.5));

                    paused.release();
                    check('released: not active anymore', !paused.active);
                    Timer.delay(this, 0.35, () -> {
                        check('released in any order: the other one stays', near(paused.weight, 0) && near(mixVolume('music'), 0.5) && near(mixVolume('sfx'), 0.9));

                        underwater.release(0);
                        afterFrames(3, () -> {
                            check('everything released: back to the file', near(mixVolume('music'), 0.7) && near(mixPitch('music'), 1) && near(mixVolume('ambience'), 0));
                            check('an unknown snapshot does nothing', !audio().snapshot('nope').active);
                            next();
                        });
                    });
                });
            });
        });

    }

    function ducking(next:()->Void):Void {

        final voice = audio().play(Banks.WORLD.VOICE);

        sample(0.45, () -> mixVolume('music'), down -> {
            check('ducking: goes down over its attack', passedBetween(down, 0.7, 0.7 * 0.35) && oneWay(down));

            App.app.onceImmediate(() -> {
                check('ducking: down while a sound plays on the other bus (${mixVolume('music')})', near(mixVolume('music'), 0.7 * 0.35));

                voice.pause();
                Timer.delay(this, 0.6, () -> {
                    check('ducking: a paused sound does not hold it down', near(mixVolume('music'), 0.7));

                    // A short sound on the other bus that commands it
                    final step = audio().play(Banks.PLAYER.FOOTSTEP);
                    check('a sound plays on sfx', step.state == PLAYING && step.player.bus == audio().bus('sfx'));
                    sample(0.15, () -> mixVolume('music'), dip -> {
                        check('ducking: any of the busses that command it', passedBetween(dip, 0.7, 0.7 * 0.35));
                        step.stop(0);
                        voice.resume();
                        Timer.delay(this, 0.45, () -> {
                        check('ducking: down again with the first bus', near(mixVolume('music'), 0.7 * 0.35));
                        voice.stop(0);

                        sample(0.7, () -> mixVolume('music'), up -> {
                            check('ducking: goes back up over its release', passedBetween(up, 0.7, 0.7 * 0.35) && oneWay(up));
                            check('ducking: back up', near(mixVolume('music'), 0.7));
                            next();
                        });
                        });
                    });
                });
            });
        });

    }

    function mixerParams(next:()->Void):Void {

        check('curve at the start of the parameter', near(mixVolume('voices'), 1));

        audio().setParam(Params.INTENSITY, 1);
        check('a parameter with a speed does not jump', near(audio().getParam(Params.INTENSITY), 1) && audio().param('intensity').current < 0.5);

        var followed = true;
        sample(0.75, () -> {
            final current = audio().param('intensity').current;
            if (!close(mixVolume('voices'), 1 - current * 0.5, 0.001)) followed = false;
            return current;
        }, currents -> {
            check('the parameter moves to its value at its speed', passedBetween(currents, 0, 1) && oneWay(currents));
            check('the bus follows the curve', followed);

            App.app.onceImmediate(() -> {
                check('the parameter arrived', near(audio().param('intensity').current, 1) && near(mixVolume('voices'), 0.5));

                audio().setParam(Params.HEALTH, 0);
                afterFrames(3, () -> {
                    check('a curve drives a param of a filter (${cutoff()})', near(cutoff(), 400));
                    audio().setParam(Params.HEALTH, 50);
                    afterFrames(3, () -> {
                        check('half way on the curve (${cutoff()})', close(cutoff(), 6200, 1));
                        audio().setParam(Params.HEALTH, 100);
                        audio().param('intensity').jump(0);
                        afterFrames(3, next);
                    });
                });
            });
        });

    }

    function eventParams(next:()->Void):Void {

        final engine = audio().play(Banks.WORLD.ENGINE);
        check('a parameter of the event at its default: start of the curves', near(engine.player.volume, 0.2) && near(engine.player.pitch, 0.5) && near(engine.get(Params.RPM), 0));

        engine.set(Params.RPM, 1);
        final other = audio().play(Banks.WORLD.ENGINE);

        final tension = audio().play(Banks.WORLD.TENSION);
        final apart = audio().play(Banks.WORLD.TENSION);
        check('a parameter of the mixer drives an event', near(tension.player.volume, 0));
        apart.set(Params.INTENSITY, 0.5);
        audio().setParam(Params.INTENSITY, 1);

        Timer.delay(this, 0.7, () -> {
            check('set on an instance: its volume and pitch follow', near(engine.player.volume, 1) && near(engine.player.pitch, 2) && near(engine.get(Params.RPM), 1));
            check('another instance keeps its own value', near(other.player.volume, 0.2) && near(other.player.pitch, 0.5));
            check('an event follows a parameter of the mixer (${tension.player.volume})', near(tension.player.volume, 1));
            check('an instance that was given its own value keeps it (${apart.player.volume})', near(apart.player.volume, 0.5) && near(apart.get(Params.INTENSITY), 0.5));

            engine.stop(0);
            other.stop(0);
            tension.stop(0);
            apart.stop(0);
            audio().param('intensity').jump(0);
            next();
        });

    }

    function position(next:()->Void):Void {

        final screen = App.app.screen;
        final cx = screen.width * 0.5;
        final cy = screen.height * 0.5;

        final enemy = new Quad();
        enemy.size(10, 10);
        enemy.anchor(0.5, 0.5);
        enemy.pos(cx, cy);

        final hero = new Quad();
        hero.size(10, 10);
        hero.anchor(0.5, 0.5);
        hero.pos(cx + screen.width * 0.25, cy);

        // The spread of a place on screen, and its older name in a file
        final older = new AudioBank('older');
        older.apply({ events: [{ name: 'growl', position: { pan: 0.25 } }] });
        check('the spread of the file', near(audio().bank('world').event('growl').spread, 0.5));
        check('the spread of an older file, named pan there', near(older.event('growl').spread, 0.25));
        older.destroy();

        final growl = audio().play(Banks.WORLD.GROWL);
        check('without a position: plain', near(growl.player.volume, 1) && near(growl.player.pan, 0));

        growl.follow(enemy);
        check('at the listener: full volume, centered', near(growl.player.volume, 1) && near(growl.player.pan, 0) && growl.followed == enemy);

        enemy.pos(cx + screen.width * 0.25, cy);
        Timer.delay(this, 0.1, () -> {
            final distance = screen.width * 0.25;
            var expected = 1 - (distance - 20) / 100;
            if (expected < 0) expected = 0;
            if (expected > 1) expected = 1;
            check('to the right: pan from the side, by the amount of the event (${growl.player.pan})', close(growl.player.pan, 0.5 * 0.5));
            check('further: volume from the distance (${growl.player.volume}, expected $expected)', close(growl.player.volume, expected));

            audio().listener.follow(hero);
            Timer.delay(this, 0.1, () -> {
                check('the listener follows a visual: heard from there', close(growl.player.pan, 0) && close(growl.player.volume, 1));

                audio().listener.pos(cx - screen.width * 0.25, cy);
                Timer.delay(this, 0.1, () -> {
                    check('the listener at a position: far to the right, silent (${growl.player.pan}, ${growl.player.volume})', close(growl.player.pan, 0.5) && close(growl.player.volume, 0));

                    audio().listener.reset();
                    growl.unfollow();
                    check('not following anymore: plain again', near(growl.player.volume, 1) && near(growl.player.pan, 0) && growl.followed == null);

                    growl.stop(0);
                    enemy.destroy();
                    hero.destroy();
                    next();
                });
            });
        });

    }

    function mixerReload(next:()->Void):Void {

        final mixer = audio().mixer;
        final revision = mixer.revision;
        final paused = mixer.snapshot('paused');
        final song = audio().play(Banks.WORLD.SONG);
        audio().setParam(Params.HEALTH, 40);
        paused.apply(0);

        // What a changed file would bring
        mixer.apply({
            version: 1,
            buses: ([
                { name: 'master' },
                { name: 'music', volume: 0.3, filters: ([
                    { id: 'highpass', type: 'HighPass' },
                    { id: 'lowpass', type: 'LowPass', params: { cutoffFrequency: 5000 } },
                    { id: 'off', type: 'LowPass', active: false }
                ] : Array<Dynamic>) },
                { name: 'sfx' },
                { name: 'voices' }
            ] : Array<Dynamic>),
            params: ([ { name: 'health', min: 0, max: 100, value: 100 } ] : Array<Dynamic>),
            snapshots: ([ { name: 'paused', buses: ([ { bus: 'music', volume: 0.1 } ] : Array<Dynamic>) } ] : Array<Dynamic>)
        });

        check('reload: the revision goes up', mixer.revision == revision + 1);
        check('reload: a snapshot keeps its identity and stays applied', mixer.snapshot('paused') == paused && paused.active && mixer.snapshots.length == 1);
        check('reload: what the snapshot says now is heard at once', near(mixVolume('music'), 0.1));
        check('reload: a parameter keeps its value, one that left is gone', near(audio().getParam(Params.HEALTH), 40) && audio().param('intensity') == null);
        check('reload: a bus that left the file is gone', audio().bus('ambience') == null && mixer.busNames.length == 4);
        check('reload: a sound keeps playing', song.state == PLAYING);

        final filters = audio().bus('music').filters;
        check('reload: filters in the order of the file, without the inactive one', filters.length == 2 && filters[0] == mixer.filter('music', 'highpass') && filters[1] == mixer.filter('music', 'lowpass'));
        check('reload: a filter has its new params (${cutoff()})', near(cutoff(), 5000));
        check('reload: levels', near(mixVolume('sfx'), 1) && near(mixPitch('voices'), 1));

        paused.release(0);
        song.stop(0);
        afterFrames(3, () -> {
            check('reload: released, the new level of the file', near(mixVolume('music'), 0.3));
            next();
        });

    }

    function mixerUnloading(next:()->Void):Void {

        final mixer = audio().mixer;
        assets().mixerAsset(Mixers.MAIN).destroy();

        check('unload: the mixer is gone', audio().mixer == null && mixer.destroyed && assets().mixerAsset(Mixers.MAIN) == null);
        check('unload: the busses it created are gone', audio().bus('voices') == null);
        check('unload: a bus that was there before stays, plain again and without the filters of the mixer', audio().bus('sfx') != null && near(mixVolume('sfx'), 1) && audio().bus('music') != null && near(mixVolume('music'), 1) && audio().bus('music').filters.length == 0);
        check('unload: its parameters are gone', audio().param('health') == null);

        assets().bankAsset(Banks.WORLD).destroy();
        check('unload: the second bank is gone', audio().banks.length == 1 && audio().bank('world') == null);

        next();

    }

/// End

    function unloading(next:()->Void):Void {

        final playing = bank.event('footstep').play();
        check('plays', playing.state == PLAYING);

        final asset = assets().bankAsset(Banks.PLAYER);
        asset.destroy();

        check('unload: what was playing is stopped', playing.state == STOPPED && audio().players.length == 0 && audio().instances.length == 0);
        check('unload: the bank is gone', audio().bank('player') == null && audio().banks.length == 0 && bank.destroyed && assets().bankAsset(Banks.PLAYER) == null);
        check('unload: its events play nothing', audio().play(Banks.PLAYER.FOOTSTEP).state == STOPPED);

        next();

    }

/// Timing

    /**
     * A sine of 441 Hz at 44100 Hz: 100 samples by period, so a delay of
     * a whole number of samples is a known part of a period.
     * `loud`: seconds of the part that is at full level, the rest being
     * five times lower (to tell the parts apart by their level).
     */
    function makeTone(seconds:Float, loudFrom:Float = -1, loudTo:Float = -1):Sound {

        final rate = 44100;
        final samples = Std.int(seconds * rate);
        final buffer = new Float32Array(samples);
        for (i in 0...samples) {
            final t = i / rate;
            final level = (loudFrom < 0 || (t >= loudFrom && t < loudTo)) ? 0.4 : 0.08;
            buffer[i] = level * Math.sin(2.0 * Math.PI * 441.0 * i / rate);
        }
        return Sound.fromSamplesBuffer(buffer, samples, 1, rate, false);

    }

    function timingClock(next:()->Void):Void {

        check('nothing is left from the steps before', audio().players.length == 0);
        check('the backend keeps time to the sample', audio().preciseTiming);

        final start = audio().time;
        Timer.delay(this, 0.5, () -> {
            final elapsed = audio().time - start;
            check('the audio clock moves forward with time ($elapsed)', elapsed > 0.3 && elapsed < 0.8);
            next();
        });

    }

    function timingRegion(next:()->Void):Void {

        final tone = makeTone(3.0);
        var completed = false;

        final player = tone.play(0, true);
        player.setLoopRegion(0.5, 1.0);
        player.onceComplete(this, () -> completed = true);
        check('the region is kept', near(player.loopStart, 0.5) && near(player.loopEnd, 1.0));

        // What an engine read ahead of what is heard
        final ahead = 0.08;

        var late = 0.0;
        var highest = 0.0;
        var lowestInLoop = 10.0;
        var elapsed = 0.0;
        var before = 0.0;
        var wrapped = false;
        sample(1.9, () -> {
            final position = player.position;
            if (position > highest) highest = position;
            if (position < before - 0.2) wrapped = true;
            if (wrapped && position < lowestInLoop) lowestInLoop = position;
            before = position;
            return position;
        }, positions -> {
            check('loop region: the sound never goes past the end of its loop ($highest)', highest <= 1.0 + ahead);
            check('loop region: it goes back to the start of its loop, not to the start of the sound ($lowestInLoop)', wrapped && lowestInLoop >= 0.5 - 0.001);
            check('loop region: it still plays', player.state == PLAYING && !completed);

            // Leaves the loop: plays on, and ends where it is told to
            player.loop = false;
            player.endPosition = 1.4;
            final from = player.position;
            var waited = 0.0;
            var handler:Float->Void = null;
            handler = delta -> {
                waited += delta;
                if (completed || waited > 2.0) {
                    App.app.offUpdate(handler);
                    final expected = 1.4 - from;
                    check('end position: the sound ends there, not at its own end (after $waited, expected about $expected)', completed && waited > expected - 0.15 && waited < expected + 0.3);
                    check('end position: the player is over', player.destroyed);
                    tone.destroy();
                    next();
                }
            };
            App.app.onUpdate(this, handler);
        });

    }

    function timingScheduled(next:()->Void):Void {

        final tone = makeTone(3.0);
        final startAt = audio().time + 0.5;
        final player = tone.playAt(startAt);
        check('scheduled: playing, at its start', player.state == PLAYING && player.position < 0.01);

        Timer.delay(this, 0.25, () -> {
            check('scheduled: not started before its time (${player.position})', player.position < 0.01);

            Timer.delay(this, 0.6, () -> {
                final expected = audio().time - startAt;
                check('scheduled: started at its time (${player.position}, expected about $expected)', Math.abs(player.position - expected) < 0.1 && player.position > 0.1);
                player.stop();
                tone.destroy();
                next();
            });
        });

    }

    function timingBatch(next:()->Void):Void {

        final tone = makeTone(3.0);
        var a:SoundPlayer = null;
        var b:SoundPlayer = null;
        var c:SoundPlayer = null;

        audio().batch(() -> {
            a = tone.play();
            b = tone.play();
            c = tone.play(0.5);
        });

        Timer.delay(this, 0.4, () -> {
            var pa = 0.0;
            var pb = 0.0;
            var pc = 0.0;
            // Read together, so that no block is mixed in between
            audio().batch(() -> {
                pa = a.position;
                pb = b.position;
                pc = c.position;
            });
            check('batch: sounds started together are at the same position ($pa, $pb)', pa > 0.1 && Math.abs(pa - pb) < 0.0005);
            check('batch: a sound started further is that much ahead (${pc - pa})', Math.abs(pc - pa - 0.5) < 0.0005);

            audio().batch(() -> {
                a.pause();
                b.pause();
            });
            Timer.delay(this, 0.2, () -> {
                check('batch: paused together, they stopped at the same position', Math.abs(a.position - b.position) < 0.0005);
                audio().batch(() -> {
                    a.resume();
                    b.resume();
                });
                Timer.delay(this, 0.3, () -> {
                    audio().batch(() -> {
                        pa = a.position;
                        pb = b.position;
                    });
                    check('batch: resumed together, they are still at the same position ($pa, $pb)', Math.abs(pa - pb) < 0.0005);
                    a.stop();
                    b.stop();
                    c.stop();
                    tone.destroy();
                    next();
                });
            });
        });

    }

    /**
     * The level of what leaves the master bus, read where each target lets
     * it be read without anything being heard. `-1` where it cannot.
     */
    function masterLevel():Float {

        #if (cpp && clay)
        final soloud = @:privateAccess (cast clay.Clay.app.audio : clay.soloud.SoloudAudio).soloud;
        if (!levelReady) {
            levelReady = true;
            untyped __cpp__('{0}->setVisualizationEnable(true)', soloud);
        }
        final left:Float = untyped __cpp__('(double)({0}->getApproximateVolume(0))', soloud);
        final right:Float = untyped __cpp__('(double)({0}->getApproximateVolume(1))', soloud);
        return left > right ? left : right;
        #elseif (web && clay)
        final webAudio:Dynamic = clay.Clay.app.audio;
        final context:Dynamic = webAudio.context;
        if (context == null) return -1;
        if (!levelReady) {
            levelReady = true;
            analyser = context.createAnalyser();
            analyser.fftSize = 2048;
            final masterBus:Dynamic = webAudio.busses.get(0);
            masterBus.outputNode.connect(analyser);
            // A node is only processed when it leads to the destination
            final silent:Dynamic = context.createGain();
            silent.gain.value = 0;
            analyser.connect(silent);
            silent.connect(context.destination);
            analyserData = new js.lib.Float32Array(2048);
        }
        analyser.getFloatTimeDomainData(analyserData);
        var peak = 0.0;
        for (i in 0...2048) {
            final value = Math.abs(analyserData[i]);
            if (value > peak) peak = value;
        }
        return peak;
        #elseif unity
        return backend.CeramicAudioApi.MasterPeak();
        #else
        return -1;
        #end

    }

    var levelReady:Bool = false;

    #if (web && clay)
    var analyser:Dynamic = null;

    var analyserData:js.lib.Float32Array = null;
    #end

    /** The highest and the lowest level read over a time, after letting what was just asked settle */
    function measure(settle:Float, seconds:Float, done:(highest:Float, lowest:Float)->Void):Void {

        Timer.delay(this, settle, () -> {
            masterLevel();
            var highest = 0.0;
            var lowest = 10.0;
            var skipped = 0;
            sample(seconds, () -> {
                final level = masterLevel();
                // The first reads may still hold what came before: where the
                // level is a peak kept until it is read, a read that comes
                // before the next audio block gets the same peak again
                if (skipped < 6) {
                    skipped++;
                    return level;
                }
                if (level > highest) highest = level;
                if (level < lowest) lowest = level;
                return level;
            }, values -> {
                App.app.logger.info('level: highest $highest, lowest $lowest over ${values.length} reads, audio time ${audio().time}');
                done(highest, lowest);
            });
        });

    }

    function timingLevels(next:()->Void):Void {

        if (masterLevel() < 0) {
            // Nothing is mixed on this target
            next();
            return;
        }

        final tone = makeTone(4.0);
        final period = 1.0 / 441.0;
        var reference = 0.0;

        final alone = tone.play(0, false, 0.4);
        measure(0.3, 0.4, (highest, lowest) -> {
            reference = highest;
            check('levels: a tone is read where it leaves the master bus ($highest)', highest > 0.02);
            alone.stop();

            // Eight sounds started in a batch, each at an eighth of the volume
            final voices:Array<SoundPlayer> = [];
            audio().batch(() -> {
                for (i in 0...8) voices.push(tone.play(0, false, 0.4 / 8));
            });
            measure(0.3, 0.4, (highest, lowest) -> {
                check('levels: sounds started in a batch add up as one (${highest / reference} of one sound)', highest > reference * 0.93 && highest < reference * 1.07);
                for (voice in voices) voice.stop();

                // The same tone twice, the second half a period later: they cancel each other
                var first:SoundPlayer = null;
                var second:SoundPlayer = null;
                final startAt = audio().time + 0.2;
                first = tone.playAt(startAt, 0, false, 0.4);
                second = tone.playAt(startAt + 10.5 * period, 0, false, 0.4);
                measure(0.6, 0.4, (highest, lowest) -> {
                    check('levels: a sound scheduled half a period after the same one cancels it (${highest / reference} of one sound)', highest < reference * 0.15);
                    first.stop();
                    second.stop();

                    // A whole number of periods later: they add up
                    final startAt = audio().time + 0.2;
                    first = tone.playAt(startAt, 0, false, 0.2);
                    second = tone.playAt(startAt + 10 * period, 0, false, 0.2);
                    measure(0.6, 0.4, (highest, lowest) -> {
                        check('levels: a sound scheduled whole periods after the same one adds to it (${highest / reference} of one sound)', highest > reference * 0.93 && highest < reference * 1.07);
                        first.stop();
                        second.stop();
                        tone.destroy();

                        // A sound that is loud between 0.5 and 1 second only, looping on that part
                        final parts = makeTone(3.0, 0.5, 1.0);
                        final looping = parts.play(0.5, true, 0.4);
                        looping.setLoopRegion(0.5, 1.0);
                        measure(0.3, 1.6, (highest, lowest) -> {
                            check('levels: a sound that loops on a part only gives that part (lowest ${lowest / reference}, highest ${highest / reference} of one sound)', lowest > reference * 0.85 && highest < reference * 1.07);
                            looping.stop();
                            parts.destroy();
                            next();
                        });
                    });
                });
            });
        });

    }

/// Music

    /**
     * The sound of these events is four seconds of the same tone, a little
     * louder each second: 0.05, 0.10, 0.15 then 0.20. Which second is heard
     * shows in its level.
     */
    function musicLoop(next:()->Void):Void {

        assets().add(Banks.MUSIC);
        assets().onceComplete(this, success -> {

            check('the music bank loads', success && audio().bank('music') != null);
            check('constants of its events', Banks.MUSIC.LEVEL.name == 'level' && Banks.MUSIC.SIMPLE.bank == 'music');

            final event = audio().event('music', 'level');
            check('layers, sections and transitions are read', event.layers.length == 2 && event.sections.length == 4 && event.transitions.length == 3 && near(event.tempo, 480) && event.finishTo == 'outro');
            check('a section goes to the next one', event.sections[1].name == 'explore' && event.sections[1].loop && near(event.sections[1].start, 1) && event.sectionIndex('battle') == 2);
            check('a curve of a layer is read', event.layers[1].curves.length == 1 && event.layers[1].curves[0].param == 'intensity');
            check('the sounds of the layers are loaded once', audio().bank('music').soundNames().length == 1 && audio().bank('music').sound('sounds/music') != null);

            // An intro, then a loop on the second that follows it
            var completed = false;
            final music = audio().play(Banks.MUSIC.SIMPLE);
            music.onceComplete(this, () -> completed = true);
            check('plays', music.state == PLAYING && music.player != null);

            var highest = 0.0;
            var lowestAfterWrap = 10.0;
            var before = 0.0;
            var wrapped = false;
            sample(2.7, () -> {
                final position = music.position;
                if (position > highest) highest = position;
                if (position < before - 0.3) wrapped = true;
                if (wrapped && position < lowestAfterWrap) lowestAfterWrap = position;
                before = position;
                return position;
            }, _ -> {
                check('intro then loop: the intro is played, then the sound stays in its loop (up to $highest)', highest > 1.5 && highest <= 2.0 + 0.001);
                check('intro then loop: it goes back to the start of the loop, not to the intro ($lowestAfterWrap)', wrapped && lowestAfterWrap >= 1.0 - 0.001);

                final from = music.position;
                music.finish();
                check('finish: still playing', music.finishing && music.state == PLAYING && !completed);

                var waited = 0.0;
                var passedLoop = false;
                var handler:Float->Void = null;
                handler = delta -> {
                    waited += delta;
                    if (!music.destroyed && music.position > 2.2) passedLoop = true;
                    if (completed || waited > 5.0) {
                        App.app.offUpdate(handler);
                        final expected = 4.0 - from;
                        check('finish: the sound leaves its loop and plays what follows', passedLoop);
                        check('finish: it completes at the end of the sound (after $waited, expected about $expected)', completed && Math.abs(waited - expected) < 0.35);
                        next();
                    }
                };
                App.app.onUpdate(this, handler);
            });
        });
        assets().load();

    }

    var music:AudioEventInstance = null;

    var sectionsSeen:Array<String> = [];

    var beatsSeen:Int = 0;

    var musicCompleted:Bool = false;

    var outroPlayers:String = '';

    /** The level of the second section alone, with one layer: what the others are compared to */
    var exploreLevel:Float = 0;

    function musicSections(next:()->Void):Void {

        sectionsSeen = [];
        beatsSeen = 0;
        musicCompleted = false;
        var beatsInOrder = true;
        var lastBeat = -1;

        audio().setParam('intensity', 0);

        music = audio().play(Banks.MUSIC.LEVEL);
        music.onSection(this, name -> sectionsSeen.push(name));
        music.onBeat(this, index -> {
            beatsSeen++;
            if (index == lastBeat) beatsInOrder = false;
            lastBeat = index;
        });
        music.onceComplete(this, () -> musicCompleted = true);

        check('a layered event has a player for each layer', music.players.length == 2 && music.player == music.players[0] && music.sounds.length == 2);
        check('it starts in its first section', music.currentSection == 'intro');

        // Through the intro, then some time in the section that loops
        var highest = 0.0;
        sample(2.6, () -> {
            if (music.position > highest) highest = music.position;
            return music.position;
        }, _ -> {
            check('sections: the intro, then the next section by itself (${sectionsSeen.join(',')})', sectionsSeen.join(',') == 'intro,explore' && music.currentSection == 'explore');
            check('sections: a section that loops keeps the sound in it (up to $highest)', highest > 1.5 && highest <= 2.0 + 0.001 && music.position >= 1.0 - 0.001);
            check('beats are told, each one once ($beatsSeen)', beatsSeen > 15 && beatsInOrder);

            measure(0, 0.3, (high, low) -> {
                exploreLevel = high;
                if (masterLevel() >= 0) {
                    check('levels: one layer is heard, at the level of its section ($high)', high > 0.005 && low > high * 0.9);
                }

                // Asked in the middle of a bar: the change waits for the next one
                final askedAt = music.position;
                // What the engine has really read of the sound when the change is
                // asked (it reads ahead of what is heard), against the estimate
                final leaving = music.players.copy();
                final engineAt = leaving.length > 0 ? leaving[0].position : -1.0;
                music.goTo('battle');
                final boundary = @:privateAccess music.pendingBoundary;
                final lead = @:privateAccess music.pendingTime - App.app.audio.time;
                final trail:Array<String> = [];
                check('goTo with a rule that waits: not there yet', music.currentSection == 'explore' && music.nextSection == 'battle');

                var changedAt = -1.0;
                var positionAtChange = -1.0;
                var waited = 0.0;
                var lowest = 10.0;
                var highestLevel = 0.0;
                var reads = 0;
                var handler:Float->Void = null;
                handler = delta -> {
                    waited += delta;
                    final level = masterLevel();
                    reads++;
                    if (leaving.length > 0 && !leaving[0].destroyed && trail.length < 40) {
                        trail.push(Math.round(waited * 1000) + 'ms:' + Math.round(leaving[0].position * 1000) / 1000 + '@' + Math.round(level / exploreLevel * 100) / 100);
                    }
                    if (reads > 6) {
                        if (level < lowest) lowest = level;
                        if (level > highestLevel) highestLevel = level;
                    }
                    if (changedAt < 0 && music.currentSection == 'battle') {
                        changedAt = waited;
                        positionAtChange = music.position;
                    }
                    if (waited > 1.3) {
                        App.app.offUpdate(handler);

                        // The bars of this event are half a second long
                        var toBar = 0.5 - (askedAt % 0.5);
                        check('transition at the bar: the change comes at the next bar (after $changedAt, the bar was $toBar away)', changedAt >= toBar - 0.02 && changedAt < toBar + 0.5 + 0.12);
                        check('transition at the bar: the new section starts at its start ($positionAtChange)', positionAtChange >= 2.0 - 0.001 && positionAtChange < 2.2);
                        check('transition at the bar: told, and nothing waits anymore (${sectionsSeen.join(',')})', sectionsSeen.join(',') == 'intro,explore,battle' && music.nextSection == null);
                        check('transition at the bar: the new section loops too (${music.position})', music.position >= 2.0 - 0.001 && music.position <= 3.0 + 0.001);
                        if (masterLevel() >= 0) {
                            final pileUp = !(lowest > exploreLevel * 0.9 && highestLevel < exploreLevel * 1.5 * 1.1);
                            if (pileUp) {
                                // Where the engine had read the leaving player to, against the estimate, then frame by frame
                                App.app.logger.info('transition: asked at $askedAt (the engine had read up to $engineAt), boundary $boundary, $lead s ahead; leaving player: ' + trail.join(' '));
                            }

                            check('levels: no hole and no pile-up at the change (from ${lowest / exploreLevel} to ${highestLevel / exploreLevel} of the first section)', !pileUp);
                        }

                        measure(0, 0.3, (high, low) -> {
                            if (masterLevel() >= 0) {
                                check('levels: the new section is the one that is heard (${high / exploreLevel} of the first one)', close(high / exploreLevel, 1.5, 0.12) && low > high * 0.9);
                            }

                            // Back, with a rule that fades at once
                            music.goTo('explore');
                            check('transition with a fade: at once', music.currentSection == 'explore' && music.nextSection == null && sectionsSeen[sectionsSeen.length - 1] == 'explore');
                            Timer.delay(this, 0.6, () -> {
                                check('transition with a fade: the section that was left is gone', music.players.length == 2 && audio().players.length == 2);
                                check('transition with a fade: in the new section (${music.position})', music.position >= 1.0 - 0.001 && music.position <= 2.0 + 0.001);
                                measure(0, 0.3, (high, low) -> {
                                    if (masterLevel() >= 0) {
                                        check('levels: back at the level of the first section (${high / exploreLevel})', close(high / exploreLevel, 1, 0.1));
                                    }
                                    check('an unknown section is refused', !music.goTo('nope'));
                                    next();
                                });
                            });
                        });
                    }
                };
                App.app.onUpdate(this, handler);
            });
        });

    }

    function musicLayersAndPause(next:()->Void):Void {

        // The second layer comes in with the parameter: the same tone, so the level doubles if the layers are together
        audio().setParam('intensity', 1);

        measure(0.15, 0.3, (high, low) -> {
            check('layers: the parameter brought the second layer in', near(music.players[1].volume, music.players[0].volume) && music.players[0].volume > 0);
            if (masterLevel() >= 0) {
                check('levels: two layers of the same sound add up exactly, so they are together (${high / exploreLevel} of one layer)', close(high / exploreLevel, 2, 0.12) && low > high * 0.9);
            }

            audio().setParam('intensity', 0);

            final before = music.position;
            music.pause();
            check('paused', music.paused && music.state == PAUSED);
            Timer.delay(this, 0.4, () -> {
                check('paused: the position does not move (${music.position}, was $before)', Math.abs(music.position - before) < 0.05);
                check('paused: nothing is added to what plays', audio().players.length == 2);

                music.goTo('battle');
                check('asked while paused: not done yet', music.currentSection == 'explore');

                music.resume();
                check('resumed', !music.paused && music.state == PLAYING && music.players.length == 2);

                var changed = false;
                sample(1.2, () -> {
                    if (music.currentSection == 'battle') changed = true;
                    return music.position;
                }, positions -> {
                    check('resumed: goes on from where it was (${positions[2]}, was $before)', Math.abs(positions[2] - before) < 0.15);
                    check('resumed: what was asked while paused is done', changed && music.currentSection == 'battle');
                    next();
                });
            });
        });

    }

    function musicFinish(next:()->Void):Void {

        check('no player is left from the sections that were played before (${audio().players.length})', audio().players.length == 2);

        final from = music.position;
        final seenBefore = sectionsSeen.length;
        music.finish();
        check('finish: goes to the section the event finishes with, at the end of the one it is in', music.finishing && music.nextSection == 'outro' && music.currentSection == 'battle');

        var waited = 0.0;
        var outroAt = -1.0;
        var outroLevel = 0.0;
        var reads = 0;
        var handler:Float->Void = null;
        handler = delta -> {
            waited += delta;
            if (outroAt < 0 && !music.destroyed && music.currentSection == 'outro') {
                outroAt = waited;
                reads = 0;
            }
            if (outroAt >= 0 && !musicCompleted) {
                final level = masterLevel();
                reads++;
                if (reads > 6 && level > outroLevel) outroLevel = level;
                if (reads == 12) {
                    // What plays during the ending, for when its level is not the expected one
                    outroPlayers = [for (player in audio().players) 'volume ${player.volume} at ${player.position} loop ${player.loop} end ${player.endPosition}'].join(' | ');
                }
            }
            if (musicCompleted || waited > 4.0) {
                App.app.offUpdate(handler);
                var toEnd = 3.0 - from;
                // Asked too close to the end of the section for the engine to
                // get the change in time: it comes at the end of the next loop
                if (toEnd < 0.08 && outroAt > toEnd + 0.5) toEnd += 1.0;
                check('finish: the ending starts when the section ends (after $outroAt, its end was $toEnd away)', outroAt >= toEnd - 0.02 && outroAt < toEnd + 0.12);
                check('finish: told (${sectionsSeen.slice(seenBefore).join(',')})', sectionsSeen.slice(seenBefore).join(',') == 'outro');
                check('finish: completes at the end of the ending (after $waited)', musicCompleted && Math.abs(waited - (toEnd + 1.0)) < 0.2);
                check('finish: over, nothing is left playing', music.destroyed && audio().players.length == 0 && audio().instances.length == 0);
                if (masterLevel() >= 0) {
                    check('levels: the ending is what was heard (${outroLevel / exploreLevel} of the first section; asked at $from; playing: $outroPlayers)', close(outroLevel / exploreLevel, 2, 0.15));
                }
                next();
            }
        };
        App.app.onUpdate(this, handler);

    }

    /**
     * A change asked right before the end of the loop: too late for that
     * end, so it must come at the next bar, after the sound went back to
     * the start of its loop, and not a whole loop later.
     */
    function musicNearLoopEnd(next:()->Void):Void {

        audio().setParam('intensity', 0);
        final level = audio().play(Banks.MUSIC.LEVEL);

        var waited = 0.0;
        var askedAt = -1.0;
        var askedAfter = 0.0;
        var changedAfter = -1.0;
        var lowest = 10.0;
        var reads = 0;
        var handler:Float->Void = null;
        handler = delta -> {
            waited += delta;
            final position = level.position;

            if (askedAt < 0) {
                // In the section that loops (from 1 to 2 seconds), less than 45 ms before its end
                if (level.currentSection == 'explore' && position >= 1.955 && position < 1.995) {
                    askedAt = position;
                    askedAfter = waited;
                    level.goTo('battle');
                }
            }
            else {
                final value = masterLevel();
                reads++;
                if (reads > 6 && value < lowest) lowest = value;
                if (changedAfter < 0 && level.currentSection == 'battle') changedAfter = waited - askedAfter;
            }

            if ((askedAt >= 0 && waited - askedAfter > 1.3) || waited > 8.0) {
                App.app.offUpdate(handler);
                check('near the end of a loop: the moment was caught', askedAt >= 0);
                if (askedAt >= 0) {
                    // The end of the loop, then the first bar of the loop, half a second in
                    final expected = (2.0 - askedAt) + 0.5;
                    check('near the end of a loop: the change comes at the next bar after the loop started over (after $changedAfter, expected about $expected)', changedAfter >= expected - 0.02 && changedAfter < expected + 0.12);
                    check('near the end of a loop: in the new section (${level.position})', level.currentSection == 'battle' && level.position >= 2.0 - 0.001 && level.position <= 3.0 + 0.001);
                    if (masterLevel() >= 0) {
                        check('levels: no hole while waiting for it (lowest ${lowest / exploreLevel} of the first section)', lowest > exploreLevel * 0.9);
                    }
                }
                level.stop(0);
                next();
            }
        };
        App.app.onUpdate(this, handler);

    }

/// Jumps

    function seeking(next:()->Void):Void {

        audio().setParam('intensity', 1);

        final seen:Array<String> = [];
        var completed = false;
        final jumper = audio().play(Banks.MUSIC.LEVEL);
        jumper.onSection(this, name -> seen.push(name));
        jumper.onceComplete(this, () -> completed = true);
        check('seek: starts in its first section', jumper.currentSection == 'intro' && jumper.players.length == 2);

        // Into the section that loops, a little after its start
        jumper.seek(1.3);
        check('seek: the position is the one asked for, at once (${jumper.position})', Math.abs(jumper.position - 1.3) < 0.001);
        check('seek: the instance is in the section that position is in', jumper.currentSection == 'explore' && jumper.nextSection == null);
        check('seek: every layer has a player again', jumper.players.length == 2 && jumper.state == PLAYING && !completed);

        measure(0.2, 0.3, (high, low) -> {
            check('seek: the section it landed in is told (${seen.join(',')})', seen.indexOf('explore') != -1);
            check('seek: the players that were left are gone (${audio().players.length})', audio().players.length == 2);
            check('seek: the sound goes on from there (${jumper.position})', jumper.position > 1.3 && jumper.position < 2.0);
            if (masterLevel() >= 0 && exploreLevel > 0) {
                check('seek: the layers jumped together, their tones still add up exactly (${high / exploreLevel} of one layer)', close(high / exploreLevel, 2, 0.12) && low > high * 0.9);
            }

            // It loops there, as if it had come by itself
            var highest = 0.0;
            var lowest = 10.0;
            sample(1.1, () -> {
                final position = jumper.position;
                if (position > highest) highest = position;
                if (position < lowest) lowest = position;
                return position;
            }, _ -> {
                check('seek: the section loops (from $lowest to $highest)', lowest >= 1.0 - 0.001 && highest <= 2.0 + 0.001 && highest > 1.9 && lowest < 1.15);

                // A change that was waiting is forgotten by a jump
                jumper.goTo('battle');
                check('seek: a change is waiting', jumper.nextSection == 'battle');
                jumper.seek(0.2);
                check('seek: back in the intro, and the change that waited is forgotten', jumper.currentSection == 'intro' && jumper.nextSection == null && Math.abs(jumper.position - 0.2) < 0.001);

                // Paused: it stays paused, and resumes from where it was put
                jumper.pause();
                jumper.seek(3.4);
                check('seek while paused: still paused, at the position asked for (${jumper.position})', jumper.paused && jumper.state == PAUSED && Math.abs(jumper.position - 3.4) < 0.001 && jumper.currentSection == 'outro');
                afterFrames(4, () -> {
                    check('seek while paused: the position does not move (${jumper.position})', Math.abs(jumper.position - 3.4) < 0.001);
                    jumper.resume();
                    var waited = 0.0;
                    var handler:Float->Void = null;
                    handler = delta -> {
                        waited += delta;
                        if (completed || waited > 3.0) {
                            App.app.offUpdate(handler);
                            check('seek while paused: resumes from there and plays to the end of the sound (after $waited, 0.6 was left)', completed && Math.abs(waited - 0.6) < 0.3);
                            // (two jumps made in the same frame tell the section of the last one only)
                            check('seek: the sections it was put in were told, the last one last (${seen.join(',')})', seen.indexOf('explore') != -1 && seen[seen.length - 1] == 'outro');
                            check('seek: nothing is left', audio().players.length == 0 && audio().instances.length == 0);
                            audio().setParam('intensity', 0);
                            next();
                        }
                    };
                    App.app.onUpdate(this, handler);
                });
            });
        });

    }

    function seekingPlain(next:()->Void):Void {

        // One plain sound, with no timeline: the engine moves it
        final plain = new AudioBank('plain');
        plain.assets = assets().bankAsset(Banks.MUSIC).assets;
        plain.apply({ events: [
            { name: 'one', volume: 0.5, sounds: ['sounds/music'] },
            { name: 'late', volume: 0.5, delay: 0.2, sounds: ['sounds/music'] }
        ] });
        var completed = false;
        final tone = plain.event('one').play();
        tone.onceComplete(this, () -> completed = true);
        final duration = tone.sound.duration;
        check('seek, plain sound: plays (${duration} s long)', tone.state == PLAYING && duration > 0.4);

        final target = duration - 1.0;
        tone.seek(target);
        afterFrames(3, () -> {
            check('seek, plain sound: the engine is where it was asked (${tone.destroyed ? -1 : tone.position}, asked $target)', !tone.destroyed && tone.position >= target - 0.02 && tone.position < target + 0.5);
            var waited = 0.0;
            var handler:Float->Void = null;
            handler = delta -> {
                waited += delta;
                if (completed || waited > 2.0) {
                    App.app.offUpdate(handler);
                    check('seek, plain sound: it ends when the rest of the sound is played (after $waited, 1 was left)', completed && waited > 0.4 && waited < 1.2);

                    // A jump past the end ends the sound
                    var ended = false;
                    final over = plain.event('one').play();
                    over.onceComplete(this, () -> ended = true);
                    over.seek(duration + 5);
                    // During the delay of an event: it starts from where it was put
                    final late = plain.event('late').play();
                    late.seek(0.3);
                    sample(0.5, () -> late.destroyed || late.player == null ? -1.0 : late.position, positions -> {
                        check('seek, plain sound: a jump past the end ends it', ended && over.destroyed);
                        var first = -1.0;
                        for (value in positions) if (first < 0 && value >= 0) first = value;
                        check('seek during the delay of an event: it starts from there ($first)', first >= 0.3 - 0.02 && first < 0.5);
                        late.stop(0);
                        audio().bus('master').stopAll();
                        plain.destroy();
                        afterFrames(2, () -> {
                            check('seek, plain sound: nothing is left', audio().instances.length == 0 && audio().banks.length == 1);
                            next();
                        });
                    });
                }
            };
            App.app.onUpdate(this, handler);
        });

    }

    function musicChain(next:()->Void):Void {

        final seen:Array<String> = [];
        var completed = false;
        var positionAtC = -1.0;
        final chain = audio().play(Banks.MUSIC.CHAIN);
        chain.onSection(this, name -> {
            seen.push(name);
            if (name == 'c') positionAtC = chain.position;
        });
        chain.onceComplete(this, () -> completed = true);
        check('the first section is told to who listens right after play', chain.currentSection == 'a');

        var waited = 0.0;
        var handler:Float->Void = null;
        handler = delta -> {
            waited += delta;
            if (completed || waited > 5.0) {
                App.app.offUpdate(handler);
                check('a section can name the one that follows it: the one in between is skipped (${seen.join(',')})', seen.join(',') == 'a,c,d');
                check('it starts at its start ($positionAtC)', positionAtC >= 2.0 - 0.001 && positionAtC < 2.2);
                check('then the sound goes on to its end (after $waited)', completed && Math.abs(waited - 3.0) < 0.3);

                assets().bankAsset(Banks.MUSIC).destroy();
                check('the music bank is unloaded', audio().banks.length == 0 && audio().players.length == 0);
                next();
            }
        };
        App.app.onUpdate(this, handler);

    }

/// Filters, levels and effects

    function filterTypes(next:()->Void):Void {

        final names = AudioFilterTypes.all();
        check('the filters that come with ceramic are registered (${names.join(',')})', names.join(',') == 'LowPass,HighPass,Equalizer,Reverb,Echo,Compressor,Limiter,Distortion,Chorus,Tremolo');

        var allCreated = true;
        var allDescribed = true;
        for (name in names) {
            final filter = AudioFilterTypes.create(name);
            final params = AudioFilterTypes.params(name);
            if (filter == null) {
                allCreated = false;
                continue;
            }
            // Every param of the filter is described, in its order, with its starting value in its range
            final paramNames = filter.paramNames();
            if (params == null || params.length != paramNames.length || params.length == 0) allDescribed = false;
            else {
                for (i in 0...params.length) {
                    final info = params[i];
                    if (info.name != paramNames[i] || !near(info.defaultValue, filter.getParam(info.name)) || info.defaultValue < info.min || info.defaultValue > info.max) {
                        App.app.logger.error('param $name.${info.name}: described as ${info.defaultValue} in ${info.min} to ${info.max}, the filter has ${filter.getParam(info.name)} for ${paramNames[i]}');
                        allDescribed = false;
                    }
                }
            }
            filter.destroy();
        }
        check('each one can be created from its name', allCreated && AudioFilterTypes.create('Nope') == null);
        check('each one describes its params: range, unit, starting value', allDescribed && AudioFilterTypes.params('Nope') == null);
        check('a unit and a kind of scale', AudioFilterTypes.params('Echo')[0].unit == 's' && AudioFilterTypes.params('LowPass')[0].exponential && AudioFilterTypes.params('Reverb')[2].unit == '');

        // A filter set by the name of its params
        final echo = AudioFilterTypes.create('Echo');
        check('a param set by its name', echo.setParam('time', 0.2) && near(echo.getParam('time'), 0.2) && !echo.setParam('nope', 1));
        echo.destroy();

        // Filters at a given place
        final bus = audio().createBus('order');
        final a = AudioFilterTypes.create('Tremolo');
        final b = AudioFilterTypes.create('Distortion');
        final c = AudioFilterTypes.create('Limiter');
        bus.addFilter(a);
        bus.addFilter(b);
        bus.addFilter(c, 0);
        check('a filter added at a place', bus.filters.length == 3 && bus.filters[0] == c && bus.filters[1] == a && bus.filters[2] == b);
        bus.addFilter(b, 0);
        check('a filter moved to a place', bus.filters.length == 3 && bus.filters[0] == b && bus.filters[1] == c && bus.filters[2] == a);
        bus.addFilter(b, 9);
        check('a place past the end is the end', bus.filters.length == 3 && bus.filters[2] == b && bus.filters[0] == c);
        #if headless
        check('the backend has them in that order', App.app.backend.audio.busFilterIds[bus.index].join(',') == [c.filterId, a.filterId, b.filterId].join(','));
        #end
        bus.destroy();

        next();

    }

    /** The highest and the lowest level of a bus over a time, after letting what was just asked settle */
    function measureBus(bus:AudioBus, settle:Float, seconds:Float, done:(highest:Float, lowest:Float)->Void):Void {

        Timer.delay(this, settle, () -> {
            bus.level;
            var highest = 0.0;
            var lowest = 10.0;
            var skipped = 0;
            sample(seconds, () -> {
                final level = bus.level;
                if (skipped < 6) {
                    skipped++;
                    return level;
                }
                if (level > highest) highest = level;
                if (level < lowest) lowest = level;
                return level;
            }, _ -> done(highest, lowest));
        });

    }

    var fxTone:Sound = null;

    var fxBus:AudioBus = null;

    var fxPlayer:SoundPlayer = null;

    /** The level of the tone alone on its bus: what the effects are compared to */
    var fxLevel:Float = 0;

    function busLevels(next:()->Void):Void {

        fxTone = makeTone(4.0);
        fxBus = audio().createBus('fx');
        final quiet = audio().createBus('quiet');

        check('a bus where nothing plays has no level', near(fxBus.level, 0));

        fxPlayer = fxTone.play(0, true, 0.4, null, null, fxBus);

        #if headless
        // Nothing is mixed here: the level is the volume of what plays
        Timer.delay(this, 0.1, () -> {
            check('level of a bus: what plays on it (${fxBus.level}, quiet ${quiet.level}, master ${audio().master.level})', near(fxBus.level, 0.4) && near(quiet.level, 0) && near(audio().master.level, 0.4));
            fxBus.volume = 0.5;
            Timer.delay(this, 0.1, () -> {
                check('level of a bus: after its volume', near(fxBus.level, 0.2) && near(audio().master.level, 0.2));
                fxBus.volume = 1;
                fxLevel = 0.4;
                quiet.destroy();
                next();
            });
        });
        #else
        measure(0.3, 0.3, (masterHigh, masterLow) -> {
            measureBus(fxBus, 0, 0.3, (high, low) -> {
                fxLevel = high;
                check('level of a bus: what plays on it, the same as what leaves the master bus ($high, master $masterHigh)', high > 0.02 && close(high / masterHigh, 1, 0.08) && low > high * 0.85);
                check('level of a bus where nothing plays (${quiet.level})', quiet.level < high * 0.01);
                // (the first read of a level only asks the engine to keep it)
                audio().master.level;

                fxBus.volume = 0.5;
                measureBus(fxBus, 0.2, 0.3, (high, low) -> {
                    check('level of a bus: after its volume (${high / fxLevel})', close(high / fxLevel, 0.5, 0.06));
                    measureBus(audio().master, 0, 0.3, (masterHigh, masterLow) -> {
                    check('level of the master bus (${masterHigh / fxLevel})', close(masterHigh / fxLevel, 0.5, 0.06));
                    fxBus.volume = 1;

                    // A filter that halves the sound: the level is read after it
                    final half = AudioFilterTypes.create('LowPass');
                    half.setParam('cutoffFrequency', 18000);
                    half.setParam('gain', 0.5);
                    fxBus.addFilter(half);
                    measureBus(fxBus, 0.3, 0.3, (high, low) -> {
                        check('level of a bus: after its filters (${high / fxLevel})', close(high / fxLevel, 0.5, 0.08));
                        half.destroy();
                        quiet.destroy();
                        Timer.delay(this, 0.2, next);
                    });
                    });
                });
            });
        });
        #end

    }

    /** Puts a filter on the bus of the tone, measures what leaves the master bus, takes the filter off */
    function withEffect(type:String, params:Array<Dynamic>, seconds:Float, done:(highest:Float, lowest:Float)->Void):Void {

        final filter = AudioFilterTypes.create(type);
        var i = 0;
        while (i < params.length) {
            if (!filter.setParam(params[i], params[i + 1])) fail('$type has no param ${params[i]}');
            i += 2;
        }
        fxBus.addFilter(filter);
        var ready = false;
        filter.onceReady(this, _ -> ready = true);
        measure(0.4, seconds, (highest, lowest) -> {
            check('$type: the filter processes the bus', ready);
            filter.destroy();
            Timer.delay(this, 0.15, () -> done(highest, lowest));
        });

    }

    function effectsSteady(next:()->Void):Void {

        if (masterLevel() < 0) {
            // Nothing is mixed on this target
            next();
            return;
        }

        final r = fxLevel;

        // What a filter gets is not always at the scale of the output: an
        // engine may scale what leaves the master bus. A limiter with a
        // known ceiling tells by how much.
        withEffect('Limiter', ['ceiling', 0.01], 0.4, (high, low) -> {
            final scale = high / 0.01;
            check('the scale between what a filter gets and the output is a plain one ($scale)', scale > 0.4 && scale < 1.1);
            // The level of the tone, as its filters get it
            final inner = r / scale;

        withEffect('Tremolo', ['rate', 2, 'depth', 1], 1.2, (high, low) -> {
            check('Tremolo: the level goes down to silence and back (from ${low / r} to ${high / r} of the sound)', high > r * 0.9 && high < r * 1.05 && low < r * 0.35);

        withEffect('Distortion', ['drive', 20, 'mix', 1, 'level', 1], 0.4, (high, low) -> {
            final expected = scale * 20 * inner / (1 + 20 * inner);
            check('Distortion: the peaks are pushed into the clipper ($high, expected $expected)', close(high / expected, 1, 0.08));

        withEffect('Limiter', ['ceiling', inner * 0.5], 0.4, (high, low) -> {
            check('Limiter: the sound never goes past the ceiling (${high / r} of the sound for a ceiling at half of it)', high <= r * 0.5 * 1.02 && high > r * 0.5 * 0.9);

        withEffect('Compressor', ['threshold', inner * 0.25, 'ratio', 4, 'makeup', 1], 0.4, (high, low) -> {
            // In decibels, what is above the threshold is divided by the ratio:
            // 4 times the threshold is 12 dB over it, which ends 3 dB over it
            final compressed = 0.25 * Math.pow(10, 20 * Math.log(4) / Math.log(10) / 4 / 20);
            check('Compressor: what goes past the threshold is turned down (${high / r} of the sound, expected $compressed)', close(high / r, compressed, 0.05));

        withEffect('Compressor', ['threshold', inner * 0.25, 'ratio', 4, 'makeup', 2], 0.4, (high, low) -> {
            final compressed = 2 * 0.25 * Math.pow(10, 20 * Math.log(4) / Math.log(10) / 4 / 20);
            check('Compressor: then turned up by the makeup (${high / r} of the sound, expected $compressed)', close(high / r, compressed, 0.05));

        withEffect('Equalizer', ['lowFrequency', 1000, 'low', 0.25], 0.4, (high, low) -> {
            check('Equalizer: a low tone follows the volume of the lows (${high / r} of the sound)', high > r * 0.2 && high < r * 0.42);

        withEffect('Equalizer', ['highFrequency', 2000, 'high', 0.25, 'lowFrequency', 100], 0.4, (high, low) -> {
            check('Equalizer: and is left alone by the volume of the highs (${high / r} of the sound)', close(high / r, 1, 0.1));

        withEffect('Chorus', ['rate', 2, 'depth', 0.003, 'delay', 0.015, 'mix', 1], 1.2, (high, low) -> {
            // (how low it gets depends on how long a read of the level covers: the copy only cancels the sound for an instant)
            check('Chorus: a copy that moves adds to the sound, more or less as it moves (from ${low / r} to ${high / r} of the sound)', high > r * 1.6 && high - low > r * 0.5);

        withEffect('LowPass', ['cutoffFrequency', 60], 0.4, (high, low) -> {
            check('LowPass: still cuts what is above it (${high / r} of the sound)', high < r * 0.2);

        withEffect('HighPass', ['cutoffFrequency', 6000], 0.4, (high, low) -> {
            check('HighPass: still cuts what is under it (${high / r} of the sound)', high < r * 0.2);
            next();

        }); }); }); }); }); }); }); }); }); }); });

    }

    /** A short sound, then what is heard after it is over */
    function burst(seconds:Float, done:(levels:Array<Float>, times:Array<Float>)->Void):Void {

        final short = makeTone(0.1);
        final times:Array<Float> = [];
        var elapsed = 0.0;
        short.play(0, false, 0.4, null, null, fxBus);
        var handler:Float->Void = null;
        final levels:Array<Float> = [];
        handler = delta -> {
            elapsed += delta;
            levels.push(masterLevel());
            times.push(elapsed);
            if (elapsed >= seconds) {
                App.app.offUpdate(handler);
                short.destroy();
                done(levels, times);
            }
        };
        App.app.onUpdate(this, handler);

    }

    /** The highest level read between two times */
    function highestBetween(levels:Array<Float>, times:Array<Float>, from:Float, to:Float):Float {

        var highest = 0.0;
        for (i in 0...levels.length) {
            if (times[i] >= from && times[i] <= to && levels[i] > highest) highest = levels[i];
        }
        return highest;

    }

    function effectsTails(next:()->Void):Void {

        if (masterLevel() < 0) {
            next();
            return;
        }

        fxPlayer.stop();
        final r = fxLevel;

        Timer.delay(this, 0.3, () -> {

            // Without any filter: a short sound, then nothing
            burst(0.8, (levels, times) -> {
                check('a short sound alone: heard (${highestBetween(levels, times, 0, 0.3) / r}), then nothing (${highestBetween(levels, times, 0.45, 0.8) / r})', highestBetween(levels, times, 0, 0.3) > r * 0.8 && highestBetween(levels, times, 0.45, 0.8) < r * 0.02);

                final echo = AudioFilterTypes.create('Echo');
                echo.setParam('time', 0.5);
                echo.setParam('feedback', 0);
                echo.setParam('mix', 1);
                fxBus.addFilter(echo);
                Timer.delay(this, 0.3, () -> {
                    burst(1.5, (levels, times) -> {
                        check('Echo: the sound comes back after its time (${highestBetween(levels, times, 0.5, 0.85) / r} of the sound)', highestBetween(levels, times, 0.5, 0.85) > r * 0.8);
                        check('Echo: once, without feedback (${highestBetween(levels, times, 1.05, 1.5) / r})', highestBetween(levels, times, 1.05, 1.5) < r * 0.02);

                        echo.setParam('feedback', 0.5);
                        Timer.delay(this, 0.2, () -> {
                            burst(1.5, (levels, times) -> {
                                final second = highestBetween(levels, times, 1.05, 1.4) / r;
                                check('Echo: again and lower, with feedback ($second of the sound, expected 0.5)', close(second, 0.5, 0.12));
                                echo.destroy();

                                final reverb = AudioFilterTypes.create('Reverb');
                                reverb.setParam('roomSize', 0.9);
                                reverb.setParam('damping', 0.2);
                                reverb.setParam('mix', 1);
                                fxBus.addFilter(reverb);
                                Timer.delay(this, 1.2, () -> {
                                    burst(1.2, (levels, times) -> {
                                        final early = highestBetween(levels, times, 0.35, 0.6) / r;
                                        final late = highestBetween(levels, times, 0.9, 1.2) / r;
                                        check('Reverb: the sound lasts after it is over ($early of the sound)', early > 0.03);
                                        check('Reverb: and fades ($late later)', late < early && late > 0);
                                        reverb.destroy();
                                        fxBus.destroy();
                                        fxTone.destroy();
                                        next();
                                    });
                                });
                            });
                        });
                    });
                });
            });
        });

    }

/// Helpers

    inline function near(a:Float, b:Float):Bool {

        return Math.abs(a - b) < 0.0001;

    }

    function check(name:String, ok:Bool):Void {

        checks++;
        if (!ok) fail(name);

    }

    function fail(name:String):Void {

        failures++;
        App.app.logger.error('FAILED $name');

    }

    function finish():Void {

        App.app.logger.info('audio events: $checks checks, $failures failed');
        #if (headless && nodejs)
        js.Node.process.exit(failures == 0 ? 0 : 1);
        #elseif (cpp && clay)
        if (failures == 0) App.app.quit();
        else Sys.exit(1);
        #elseif (web && clay)
        // In the Electron runner (see check.sh): the result is printed, the app can go
        Timer.delay(this, 0.2, () -> {
            final runner:Dynamic = backend.ElectronRunner.electronRunner;
            if (runner != null && runner.quitApp != null) runner.quitApp();
        });
        #end

    }

}
