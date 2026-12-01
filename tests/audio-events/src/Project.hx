package;

import assets.Banks;
import ceramic.App;
import ceramic.AudioBank;
import ceramic.AudioEvent;
import ceramic.AudioEventId;
import ceramic.AudioEventInstance;
import ceramic.Entity;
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
            unloading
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
