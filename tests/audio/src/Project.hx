package;

import ceramic.App;
import ceramic.AudioBus;
import ceramic.Entity;
import ceramic.Float32Array;
import ceramic.InitSettings;
import ceramic.LowPassFilter;
import ceramic.Sound;
import ceramic.SoundPlayer;
import ceramic.Timer;

/**
 * Checks of the audio runtime (see `check.sh`). They run on the headless
 * backend: nothing is heard, but time passes for the sounds, and what the
 * runtime asks the backend is kept and read back here.
 */
class Project extends Entity {

    var checks = 0;

    var failures = 0;

    var steps:Array<(next:()->Void)->Void> = [];

    /** A sound of 0.2 second */
    var short:Sound;

    /** A sound of 30 seconds */
    var long:Sound;

    function new(settings:InitSettings) {

        super();

        settings.targetWidth = 320;
        settings.targetHeight = 240;

        // Set before the backend is ready: must reach it once it is
        App.app.audio.master.volume = 0.9;

        App.app.onceReady(this, ready);

    }

    function ready() {

        short = makeSound(0.2);
        long = makeSound(30);

        steps = [
            defaults,
            busSettings,
            muteAndPause,
            complete,
            stopDoesNotComplete,
            looping,
            fades,
            filters,
            busDestroyed,
            soundDestroyed,
            webLevels
        ];

        Timer.delay(this, 60.0, () -> {
            fail('timed out');
            finish();
        });

        runNext();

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

    function makeSound(duration:Float):Sound {

        final sampleRate = 8000;
        final samples = Std.int(duration * sampleRate);
        return Sound.fromSamplesBuffer(new Float32Array(samples), samples, 1, sampleRate, false);

    }

    inline function audio() return App.app.audio;

    #if headless
    inline function backendAudio():backend.Audio return App.app.backend.audio;

    inline function handleOf(player:SoundPlayer):backend.AudioHandleImpl return @:privateAccess player.handle;

    function busVolume(bus:AudioBus):Float {
        final volumes = backendAudio().busVolumes;
        return bus.index < volumes.length ? volumes[bus.index] : 1.0;
    }
    #end

/// Steps

    function defaults(next:()->Void):Void {

        check('master exists', audio().master != null && audio().master.isMaster);
        check('master is the first bus', audio().buses.length == 1 && audio().buses[0] == audio().master);
        check('master by name', audio().bus('master') == audio().master);
        check('unknown bus is null', audio().bus('nope') == null);
        check('a sound plays on master by default', short.bus == audio().master);

        check('volume set before the backend was ready is kept', near(audio().master.volume, 0.9));
        #if headless
        check('volume set before the backend was ready reached it', near(busVolume(audio().master), 0.9));
        #end
        audio().master.volume = 1;

        #if headless
        check('master volume back to 1', near(busVolume(audio().master), 1));

        // Same level as before the busses: sound.volume 0.5, bus at 1
        final player = long.play();
        check('default volume sent to the backend is 0.5', near(handleOf(player).volume, 0.5));
        check('default bus volume is 1', near(busVolume(audio().master), 1));
        check('player volume reads back', near(player.volume, 0.5));
        check('player is playing', player.state == PLAYING);
        check('player is listed', audio().players.length == 1 && audio().master.players.length == 1);
        player.stop();
        check('stopped player is destroyed', player.destroyed && player.state == STOPPED);
        check('no player left', audio().players.length == 0 && audio().master.players.length == 0);
        check('backend has nothing playing', backendAudio().playing.length == 0);
        #end

        next();

    }

    function busSettings(next:()->Void):Void {

        final sfx = audio().createBus('sfx');
        check('bus by name', audio().bus('sfx') == sfx);
        check('bus is not master', !sfx.isMaster && sfx.index != 0);

        var threw = false;
        try { audio().createBus('sfx'); } catch (e:Dynamic) { threw = true; }
        check('a second bus with the same name is refused', threw);

        long.bus = sfx;
        final player = long.play(0, true);
        check('player is on its bus', player.bus == sfx && sfx.players.length == 1);
        check('master lists only its own players', audio().master.players.length == 0);
        check('audio lists every player', audio().players.length == 1);

        #if headless
        final handle = handleOf(player);
        check('played on the bus of the sound', handle.bus == sfx.index);

        // A change on the bus applies to a sound that is playing
        sfx.volume = 0.25;
        check('bus volume reaches the backend', near(busVolume(sfx), 0.25));
        check('bus volume leaves the player volume alone', near(player.volume, 0.5) && near(handle.volume, 0.5));

        player.volume = 0.8;
        check('player volume reads back what was written', near(player.volume, 0.8));
        check('player volume reaches the backend', near(handle.volume, 0.8));

        player.pan = 0.2;
        sfx.pan = 0.3;
        check('pans are added', near(handle.pan, 0.5));
        audio().master.pan = 0.4;
        check('master pan is added too', near(handle.pan, 0.9));
        audio().master.pan = 0.9;
        check('pan is kept under 1', near(handle.pan, 1.0));
        check('player pan reads back', near(player.pan, 0.2));
        audio().master.pan = 0;
        sfx.pan = 0;

        player.pitch = 2;
        sfx.pitch = 1.5;
        check('pitches are multiplied', near(handle.pitch, 3.0));
        audio().master.pitch = 0.5;
        check('master pitch is multiplied too', near(handle.pitch, 1.5));
        check('player pitch reads back', near(player.pitch, 2));
        audio().master.pitch = 1;
        sfx.pitch = 1;

        // A sound started later gets the settings of its bus
        sfx.pan = -0.5;
        final second = long.play(0, false, 0.5, 0.25);
        check('a new player gets the pan of its bus', near(handleOf(second).pan, -0.25));
        second.stop();
        sfx.pan = 0;
        #end

        player.stop();
        long.bus = null;
        check('bus set to null is master', long.bus == audio().master);
        sfx.volume = 1;

        next();

    }

    function muteAndPause(next:()->Void):Void {

        final sfx = audio().bus('sfx');
        final player = long.play(0, true, null, null, null, sfx);
        final other = long.play(0, true);

        #if headless
        sfx.volume = 0.6;
        sfx.mute = true;
        check('mute silences the bus', near(busVolume(sfx), 0));
        check('a muted sound keeps playing', player.state == PLAYING && !handleOf(player).paused);
        check('mute keeps the volume of the bus', near(sfx.volume, 0.6));
        sfx.volume = 0.7;
        check('volume set while muted is not heard', near(busVolume(sfx), 0));
        sfx.mute = false;
        check('unmute gives the volume back', near(busVolume(sfx), 0.7));
        sfx.volume = 1;

        sfx.paused = true;
        check('pausing a bus pauses its players', handleOf(player).paused && player.state == PAUSED);
        check('pausing a bus leaves the other busses alone', !handleOf(other).paused && other.state == PLAYING);
        check('a player paused by its bus is not paused by itself', !player.paused);

        final late = long.play(0, true, null, null, null, sfx);
        check('a sound started on a paused bus is paused', handleOf(late).paused);

        player.pause();
        sfx.paused = false;
        check('resuming a bus resumes its players', !handleOf(late).paused && late.state == PLAYING);
        check('a player paused by itself stays paused', handleOf(player).paused && player.state == PAUSED);
        player.resume();
        check('the player resumes', !handleOf(player).paused && player.state == PLAYING);

        audio().master.paused = true;
        check('pausing master pauses every bus', handleOf(player).paused && handleOf(other).paused && handleOf(late).paused);
        audio().master.paused = false;
        check('resuming master resumes every bus', !handleOf(player).paused && !handleOf(other).paused);

        audio().master.mute = true;
        check('master mute', near(busVolume(audio().master), 0));
        audio().master.mute = false;
        check('master unmute', near(busVolume(audio().master), 1));
        #end

        sfx.stopAll();
        check('stopAll on a bus stops its players only', sfx.players.length == 0 && audio().players.length == 1);
        audio().master.stopAll();
        check('stopAll on master stops everything', audio().players.length == 0);

        next();

    }

    function complete(next:()->Void):Void {

        final player = short.play();
        var completed = 0;
        var destroyedAtComplete = true;
        player.onComplete(this, () -> {
            completed++;
            destroyedAtComplete = player.destroyed;
        });

        Timer.delay(this, 0.1, () -> {
            check('not complete before the end', completed == 0 && !player.destroyed);
            check('position advances', player.position > 0);
        });

        Timer.delay(this, 0.6, () -> {
            check('complete is emitted once', completed == 1);
            check('the player is still there when complete is emitted', !destroyedAtComplete);
            check('the player is destroyed after', player.destroyed && player.state == STOPPED);
            check('no player left after the end', audio().players.length == 0);
            #if headless
            check('backend has nothing playing after the end', backendAudio().playing.length == 0);
            #end
            next();
        });

    }

    function stopDoesNotComplete(next:()->Void):Void {

        final player = short.play();
        var completed = 0;
        player.onComplete(this, () -> completed++);

        Timer.delay(this, 0.05, () -> player.stop());

        Timer.delay(this, 0.5, () -> {
            check('stop does not emit complete', completed == 0);
            next();
        });

    }

    function looping(next:()->Void):Void {

        final player = short.play(0, true);
        var completed = 0;
        player.onComplete(this, () -> completed++);

        Timer.delay(this, 0.5, () -> {
            check('a looping sound does not complete', completed == 0 && !player.destroyed);
            check('a looping sound wraps its position', player.position < 0.2);
            player.loop = false;
            #if headless
            check('loop change reaches the backend', !handleOf(player).loop);
            #end
        });

        Timer.delay(this, 1.0, () -> {
            check('it completes once it does not loop anymore', completed == 1 && player.destroyed);
            next();
        });

    }

    function fades(next:()->Void):Void {

        final sfx = audio().bus('sfx');
        final player = long.play(0, true, 1.0);
        final fading = long.play(0, true, 1.0);
        var completed = 0;
        fading.onComplete(this, () -> completed++);

        player.fadeTo(0.2, 0.2);
        fading.fadeOut(0.2);
        sfx.fadeTo(0.5, 0.2);

        Timer.delay(this, 0.1, () -> {
            check('a fade is on its way', player.volume < 1.0 && player.volume > 0.2);
            check('a bus fade is on its way', sfx.volume < 1.0 && sfx.volume > 0.5);
        });

        Timer.delay(this, 0.5, () -> {
            check('fadeTo reaches its volume', near(player.volume, 0.2));
            #if headless
            check('the faded volume reached the backend', near(handleOf(player).volume, 0.2));
            check('the bus fade reached the backend', near(busVolume(sfx), 0.5));
            #end
            check('the player is still playing after fadeTo', player.state == PLAYING);
            check('fadeOut stops the player', fading.destroyed);
            check('fadeOut does not emit complete', completed == 0);
            check('bus fadeTo reaches its volume', near(sfx.volume, 0.5));

            // Setting the volume replaces a fade
            player.fadeTo(1.0, 5.0);
            player.volume = 0.3;
            sfx.volume = 1;
        });

        Timer.delay(this, 0.7, () -> {
            check('setting the volume cancels a fade', near(player.volume, 0.3));
            player.stop();
            next();
        });

    }

    function filters(next:()->Void):Void {

        final sfx = audio().bus('sfx');
        final music = audio().createBus('music');
        final filter = new LowPassFilter();
        var readyOn:Array<AudioBus> = [];
        filter.onReady(this, bus -> readyOn.push(bus));

        check('a new filter is on no bus', filter.bus == null);

        sfx.addFilter(filter);
        check('the filter is on its bus', filter.bus == sfx && sfx.filters.length == 1 && sfx.filters[0] == filter);
        #if headless
        check('the backend got the filter', backendAudio().busFilterIds[sfx.index].indexOf(filter.filterId) != -1);
        #end

        Timer.delay(this, 0.1, () -> {
            #if headless
            check('ready is emitted with the bus', readyOn.length == 1 && readyOn[0] == sfx);
            #end

            // Moved to another bus
            music.addFilter(filter);
            check('a filter added to another bus leaves the first', sfx.filters.length == 0 && music.filters.length == 1 && filter.bus == music);
            #if headless
            check('the backend moved the filter', backendAudio().busFilterIds[sfx.index].length == 0 && backendAudio().busFilterIds[music.index].length == 1);
            #end

            final second = new LowPassFilter();
            music.addFilter(second);
            audio().master.addFilter(new LowPassFilter());
            check('filters keep their order', music.filters[0] == filter && music.filters[1] == second);
            check('master takes filters', audio().master.filters.length == 1);

            music.removeFilter(filter);
            check('a removed filter is on no bus', filter.bus == null && music.filters.length == 1);

            second.destroy();
            check('a destroyed filter leaves its bus', music.filters.length == 0);

            audio().master.clearFilters();
            check('clearFilters', audio().master.filters.length == 0);
            #if headless
            check('the backend has no filter left', backendAudio().busFilterIds[0].length == 0 && backendAudio().busFilterIds[music.index].length == 0);
            #end
        });

        Timer.delay(this, 0.3, next);

    }

    function busDestroyed(next:()->Void):Void {

        final music = audio().bus('music');
        final index = music.index;
        final filter = new LowPassFilter();
        music.addFilter(filter);
        music.volume = 0.4;

        long.bus = music;
        final player = long.play(0, true);
        var completed = 0;
        player.onComplete(this, () -> completed++);

        music.destroy();

        check('a destroyed bus stops its players', player.destroyed && audio().players.length == 0);
        check('a destroyed bus does not complete its players', completed == 0);
        check('a destroyed bus drops its filters', filter.bus == null);
        check('a destroyed bus is not listed', audio().bus('music') == null && audio().buses.indexOf(music) == -1);
        check('a sound whose bus is destroyed plays on master', long.bus == audio().master);
        #if headless
        check('the backend bus volume is reset', near(backendAudio().busVolumes[index], 1.0));
        #end

        final again = audio().createBus('music');
        check('a bus number is used again', again.index == index);
        check('a new bus starts at 1', near(again.volume, 1));
        again.destroy();

        audio().master.destroy();
        check('master cannot be destroyed', !audio().master.destroyed && audio().bus('master') == audio().master);
        final player2 = long.play();
        check('master still plays after a refused destroy', player2.state == PLAYING);
        player2.stop();

        long.bus = null;

        next();

    }

    function soundDestroyed(next:()->Void):Void {

        final sound = makeSound(10);
        final player = sound.play(0, true);
        final other = long.play(0, true);
        sound.destroy();
        check('a destroyed sound stops its players', player.destroyed);
        check('a destroyed sound leaves the other players', !other.destroyed && audio().players.length == 1);
        other.stop();

        next();

    }

    /**
     * On the web, with real audio: what is heard is measured at the output
     * of the master bus, while a tone plays on another bus.
     */
    function webLevels(next:()->Void):Void {

        #if (web && clay)

        final webAudio:Dynamic = clay.Clay.app.audio;
        final context:Dynamic = webAudio.context;
        if (context == null) {
            fail('no audio context');
            next();
            return;
        }

        // One second of a 6 kHz sine
        final rate = 44100;
        final buffer = new Float32Array(rate);
        for (i in 0...rate) {
            buffer[i] = 0.5 * Math.sin(2.0 * Math.PI * 6000.0 * i / rate);
        }
        final tone = Sound.fromSamplesBuffer(buffer, rate, 1, rate, false);
        final bus = audio().createBus('levels');
        final player = tone.play(0, true, 1.0, null, null, bus);

        // Reads what leaves the master bus
        final analyser:Dynamic = context.createAnalyser();
        analyser.fftSize = 2048;
        final masterBus:Dynamic = webAudio.busses.get(0);
        masterBus.outputNode.connect(analyser);
        // A node is only processed when it leads to the destination
        final silent:Dynamic = context.createGain();
        silent.gain.value = 0;
        analyser.connect(silent);
        silent.connect(context.destination);
        final data = new js.lib.Float32Array(2048);

        var watching = false;
        var peak = 0.0;
        App.app.onUpdate(this, _ -> {
            if (!watching) return;
            analyser.getFloatTimeDomainData(data);
            for (i in 0...2048) {
                final a = Math.abs(data[i]);
                if (a > peak) peak = a;
            }
        });

        function measure(done:Float->Void) {
            Timer.delay(this, 0.3, () -> {
                peak = 0;
                watching = true;
                Timer.delay(this, 0.3, () -> {
                    watching = false;
                    done(peak);
                });
            });
        }

        var p0 = 0.0;
        inline function about(p:Float, expected:Float) return Math.abs(p - expected) < p0 * 0.08;

        final filter = new LowPassFilter();
        filter.cutoffFrequency = 100;

        App.app.logger.info('audio: context state=' + context.state);

        measure(p -> {
            p0 = p;
            check('web: the tone reaches the output (peak=$p)', p > 0.05);
            bus.volume = 0.5;
            measure(p -> {
                check('web: bus volume applies to a sound that is playing (peak=$p of $p0)', about(p, p0 * 0.5));
                audio().master.volume = 0.5;
                measure(p -> {
                    check('web: master volume applies on top (peak=$p of $p0)', about(p, p0 * 0.25));
                    audio().master.volume = 1;
                    bus.volume = 1;
                    bus.mute = true;
                    measure(p -> {
                        check('web: a muted bus is silent (peak=$p)', p < p0 * 0.01);
                        bus.mute = false;
                        var readyOn:AudioBus = null;
                        filter.onceReady(this, b -> readyOn = b);
                        audio().master.addFilter(filter);
                        Timer.delay(this, 1.0, () -> measure(p -> {
                            check('web: ready is emitted with the master bus', readyOn == audio().master);
                            check('web: a low pass on master removes the tone of another bus (peak=$p of $p0)', p < p0 * 0.1);
                            audio().master.removeFilter(filter);
                            measure(p -> {
                                check('web: the tone is back without the filter (peak=$p of $p0)', about(p, p0));
                                player.stop();
                                measure(p -> {
                                    check('web: silence after stop (peak=$p)', p < p0 * 0.01);
                                    filter.destroy();
                                    bus.destroy();
                                    tone.destroy();
                                    next();
                                });
                            });
                        }));
                    });
                });
            });
        });

        #else

        next();

        #end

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

        App.app.logger.info('audio: $checks checks, $failures failed');
        #if (headless && nodejs)
        js.Node.process.exit(failures == 0 ? 0 : 1);
        #elseif (web && clay)
        // In the Electron runner (see check.sh): the result is printed, the app can go
        Timer.delay(this, 0.2, () -> {
            final runner:Dynamic = backend.ElectronRunner.electronRunner;
            if (runner != null && runner.quitApp != null) runner.quitApp();
        });
        #end

    }

}
