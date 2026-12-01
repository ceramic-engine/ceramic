package;

import assets.Banks;
import assets.Buses;
import assets.Mixers;
import assets.Params;
import assets.Snapshots;
import ceramic.App;
import ceramic.AudioBank;
import ceramic.AudioEvent;
import ceramic.AudioEventId;
import ceramic.AudioEventInstance;
import ceramic.AudioBus;
import ceramic.AudioMixer;
import ceramic.Entity;
import ceramic.Float32Array;
import ceramic.Sound;
import ceramic.SoundPlayer;
import ceramic.Quad;
import ceramic.InitSettings;
import ceramic.SoundPlayerState;
import ceramic.Timer;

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
            timingLevels
        ];

        Timer.delay(this, #if unity 120.0 #else 60.0 #end, () -> {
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
