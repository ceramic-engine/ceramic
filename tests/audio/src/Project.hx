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
            webLevels,
            unityLevels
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
            check('position advances (${player.position})', player.position > 0);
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

    /**
     * On Unity, with real audio: what is heard is read where it leaves the
     * audio listener, while a tone plays.
     */
    function unityLevels(next:()->Void):Void {

        #if unity

        // One second of a 6 kHz sine
        final rate = 44100;
        final buffer = new Float32Array(rate);
        for (i in 0...rate) {
            buffer[i] = 0.5 * Math.sin(2.0 * Math.PI * 6000.0 * i / rate);
        }
        final tone = Sound.fromSamplesBuffer(buffer, rate, 1, rate, false);
        final bus = audio().createBus('levels');
        final other = audio().createBus('other');
        var player = tone.play(0, true, 1.0, null, null, bus);

        final data = new Float32Array(1024);
        var watching = false;
        var peak = 0.0;
        App.app.onUpdate(this, _ -> {
            if (!watching) return;
            untyped __cs__('UnityEngine.AudioListener.GetOutputData({0}, 0)', data);
            for (i in 0...1024) {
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

        final lowPass = new LowPassFilter();
        lowPass.cutoffFrequency = 100;

        final toneFilter = new UnityTestFilters.ToneFilter();
        toneFilter.level = 0.25;

        // What follows is a chain of measures: each one takes over half a second
        final chain:Array<(done:()->Void)->Void> = [];

        chain.push(done -> measure(p -> {
            p0 = p;
            check('unity: the tone reaches the output (peak=$p)', p > 0.05);
            bus.volume = 0.5;
            done();
        }));
        chain.push(done -> measure(p -> {
            check('unity: bus volume applies to a sound that is playing (peak=$p of $p0)', about(p, p0 * 0.5));
            audio().master.volume = 0.5;
            done();
        }));
        chain.push(done -> measure(p -> {
            check('unity: master volume applies on top (peak=$p of $p0)', about(p, p0 * 0.25));
            audio().master.volume = 1;
            bus.volume = 1;
            bus.mute = true;
            done();
        }));

        // A filter on the master bus processes the sounds of every bus
        var readyOn:AudioBus = null;
        chain.push(done -> measure(p -> {
            check('unity: a muted bus is silent (peak=$p)', p < p0 * 0.01);
            bus.mute = false;
            lowPass.onceReady(this, b -> readyOn = b);
            audio().master.addFilter(lowPass);
            Timer.delay(this, 0.5, done);
        }));
        chain.push(done -> measure(p -> {
            check('unity: ready is emitted with the master bus', readyOn == audio().master);
            check('unity: a low pass on master removes the tone of another bus (peak=$p of $p0)', p < p0 * 0.1);
            audio().master.removeFilter(lowPass);
            done();
        }));

        // A filter added to a bus processes the sound that is already playing on it
        var positionBefore = 0.0;
        chain.push(done -> measure(p -> {
            check('unity: the tone is back without the filter (peak=$p of $p0)', about(p, p0));
            positionBefore = player.position;
            bus.addFilter(lowPass);
            Timer.delay(this, 0.5, done);
        }));
        chain.push(done -> measure(p -> {
            check('unity: a low pass added to a bus removes the tone that was already playing on it (peak=$p of $p0)', p < p0 * 0.1);
            check('unity: that sound is still playing', player.state == PLAYING && !player.destroyed);
            check('unity: its position stays within the sound (${player.position})', player.position >= 0 && player.position < 1.0);
            // Wide open, the filter lets the tone through
            lowPass.cutoffFrequency = 20000;
            done();
        }));
        chain.push(done -> measure(p -> {
            check('unity: same level through the mixer of a bus with filters (peak=$p of $p0)', about(p, p0));
            bus.volume = 0.5;
            done();
        }));
        chain.push(done -> measure(p -> {
            check('unity: volume of a bus with filters (peak=$p of $p0)', about(p, p0 * 0.5));
            audio().master.volume = 0.5;
            done();
        }));
        chain.push(done -> measure(p -> {
            check('unity: master volume on top of a bus with filters (peak=$p of $p0)', about(p, p0 * 0.25));
            audio().master.volume = 1;
            bus.volume = 1;
            bus.removeFilter(lowPass);
            done();
        }));

        // A looping sound on a bus with filters: its position, and its end once it does not loop anymore
        var completed = 0;
        chain.push(done -> measure(p -> {
            check('unity: the tone is back once the filter of the bus is removed (peak=$p of $p0)', about(p, p0));
            player.onComplete(this, () -> completed++);
            Timer.delay(this, 1.3, done);
        }));
        chain.push(done -> {
            check('unity: the position of a looping sound stays within it (${player.position})', player.position >= 0 && player.position < 1.0);
            check('unity: a looping sound does not complete', completed == 0 && player.state == PLAYING);
            player.loop = false;
            Timer.delay(this, 1.5, done);
        });
        chain.push(done -> measure(p -> {
            check('unity: a sound that stops looping completes at its end (completed=$completed)', completed == 1 && player.destroyed);
            check('unity: silence once it is over (peak=$p)', p < p0 * 0.01);
            done();
        }));

        // The volume of a bus comes after its filters: a filter that gives
        // a tone of its own, whatever it receives, follows the bus volume
        chain.push(done -> {
            other.addFilter(toneFilter);
            Timer.delay(this, 0.5, done);
        });
        var t0 = 0.0;
        chain.push(done -> measure(p -> {
            t0 = p;
            check('unity: a filter is processed on a bus where nothing plays (peak=$p)', p > 0.1);
            other.volume = 0.5;
            done();
        }));
        chain.push(done -> measure(p -> {
            check('unity: bus volume comes after the filters of the bus (peak=$p of $t0)', Math.abs(p - t0 * 0.5) < t0 * 0.08);
            other.volume = 1;
            audio().master.volume = 0.5;
            done();
        }));
        chain.push(done -> measure(p -> {
            check('unity: master volume comes after the busses (peak=$p of $t0)', Math.abs(p - t0 * 0.5) < t0 * 0.08);
            audio().master.volume = 1;
            other.mute = true;
            done();
        }));
        chain.push(done -> measure(p -> {
            check('unity: a muted bus silences what its filters give (peak=$p)', p < t0 * 0.01);
            other.mute = false;
            other.removeFilter(toneFilter);
            // Same on the master bus: master volume comes after the master filters
            audio().master.addFilter(toneFilter);
            audio().master.volume = 0.5;
            Timer.delay(this, 0.5, done);
        }));
        chain.push(done -> measure(p -> {
            check('unity: master volume comes after the filters of master (peak=$p of $t0)', Math.abs(p - t0 * 0.5) < t0 * 0.08);
            audio().master.volume = 1;
            audio().master.removeFilter(toneFilter);
            done();
        }));

        // A sound that does not loop, on a bus that has had filters, and on master
        var shortCompleted = 0;
        chain.push(done -> measure(p -> {
            check('unity: silence without the tone filter (peak=$p)', p < t0 * 0.01);
            final a = tone.play(0, false, 1.0, null, null, bus);
            a.onceComplete(this, () -> shortCompleted++);
            final b = tone.play(0, false, 1.0);
            b.onceComplete(this, () -> shortCompleted++);
            final c = tone.play(0, false, 1.0);
            c.pause();
            Timer.delay(this, 1.6, () -> {
                check('unity: a sound reaches its end on both playback paths (completed=$shortCompleted)', shortCompleted == 2);
                check('unity: a paused sound does not complete', !c.destroyed && c.state == PAUSED);
                c.stop();
                done();
            });
        }));

        // A high pass, the other filter ceramic comes with
        final highPass = new ceramic.HighPassFilter();
        highPass.cutoffFrequency = 15000;
        var highPlayer:SoundPlayer = null;
        chain.push(done -> {
            highPlayer = tone.play(0, true, 1.0, null, null, bus);
            bus.addFilter(highPass);
            Timer.delay(this, 0.5, done);
        });
        chain.push(done -> measure(p -> {
            check('unity: a high pass above the tone lowers it (peak=$p of $p0)', p < p0 * 0.4 && p > p0 * 0.01);
            highPass.cutoffFrequency = 100;
            done();
        }));
        chain.push(done -> measure(p -> {
            check('unity: a high pass below the tone lets it through (peak=$p of $p0)', about(p, p0));
            highPlayer.stop();
            done();
        }));

        // More voices at once than the former mixer could play on a bus with filters
        final many:Array<SoundPlayer> = [];
        chain.push(done -> {
            for (i in 0...40) {
                many.push(tone.play(0, true, 1.0 / 40, null, null, bus));
            }
            done();
        });
        chain.push(done -> measure(p -> {
            check('unity: 40 voices play together on a bus with filters (peak=$p of $p0)', about(p, p0));
            for (player in many) player.stop();
            bus.removeFilter(highPass);
            done();
        }));

        // The samples given to the engine are the ones it gives back
        chain.push(done -> {
            final stereo = new Float32Array(8);
            for (i in 0...8) stereo[i] = (i - 4) / 8;
            // Planar: 4 samples of the left channel, then 4 of the right one
            final resource = App.app.backend.audio.createFromSamplesBuffer(stereo, 4, 2, 22050, false);
            App.app.backend.audio.getSamplesBuffer(resource, (samples, count, channels, sampleRate) -> {
                var same = samples != null && count == 4 && channels == 2 && sampleRate == 22050;
                if (same) {
                    for (i in 0...8) {
                        if (samples[i] != stereo[i]) same = false;
                    }
                }
                check('unity: samples are read back as they were given', same);
                check('unity: duration of a sound made from samples', near(App.app.backend.audio.getDuration(resource), 4 / 22050));
                App.app.backend.audio.destroy(resource);
                done();
            });
        });

        // The engine and the worklets are Burst code
        chain.push(done -> {
            check('unity: the audio engine was compiled by Burst', !backend.CeramicAudioApi.RanManaged());
            #if !ceramic_unity_audio_filter_host
            check('unity: the audio engine is hosted by a scriptable generator', backend.CeramicAudioApi.UsesGenerator());
            #else
            check('unity: the audio engine is hosted by OnAudioFilterRead', !backend.CeramicAudioApi.UsesGenerator());
            #end
            done();
        });

        // What the mix costs, as Unity reports it in the editor (a measure, not a check)
        function load(seconds:Float, done:Float->Void) {
            var sum = 0.0;
            var count = 0;
            var elapsed = 0.0;
            var handler:Float->Void = null;
            handler = delta -> {
                sum += backend.CeramicAudioApi.DspLoad();
                count++;
                elapsed += delta;
                if (elapsed >= seconds) {
                    App.app.offUpdate(handler);
                    done(count > 0 ? sum / count : 0);
                }
            };
            App.app.onUpdate(this, handler);
        }
        chain.push(done -> load(1.0, idle -> {
            final voices:Array<SoundPlayer> = [];
            for (i in 0...16) voices.push(tone.play(0, true, 0.01, null, 1.1));
            Timer.delay(this, 0.3, () -> load(1.5, with16 -> {
                for (i in 0...16) voices.push(tone.play(0, true, 0.01, null, 1.1));
                Timer.delay(this, 0.3, () -> load(1.5, with32 -> {
                    App.app.logger.info('audio: dsp load ' + (idle * 100) + '% idle, ' + (with16 * 100) + '% with 16 voices, ' + (with32 * 100) + '% with 32 voices');
                    for (player in voices) player.stop();
                    done();
                }));
            }));
        }));

        // The audio thread keeps mixing while the garbage collector works.
        // Measured with 16 voices that go through a filter of their bus and
        // a filter of master, so that the worklets run during the collections
        // too. Two measures: blocks mixed per second, and the longest time
        // between two blocks, which is where a hole in the sound would show.
        final gcVoices:Array<SoundPlayer> = [];
        var gcHeap:Array<Array<HeapNode>> = [];
        var quietRate = 0.0;
        var quietGap = 0.0;
        chain.push(done -> {
            lowPass.cutoffFrequency = 20000;
            highPass.cutoffFrequency = 100;
            bus.addFilter(lowPass);
            audio().master.addFilter(highPass);
            for (i in 0...16) gcVoices.push(tone.play(0, true, 1.0 / 16, null, null, bus));
            Timer.delay(this, 0.5, () -> {
                final blocks = backend.CeramicAudioApi.Blocks();
                final start = haxe.Timer.stamp();
                backend.CeramicAudioApi.ResetMaxBlockGap();
                Timer.delay(this, 2.0, () -> {
                    quietRate = (backend.CeramicAudioApi.Blocks() - blocks) / (haxe.Timer.stamp() - start);
                    quietGap = backend.CeramicAudioApi.MaxBlockGap();
                    done();
                });
            });
        });

        // Collections that stop the world, one after the other for 5 seconds,
        // on a heap grown until each of them lasts several blocks
        chain.push(done -> {
            var collectTime = 0.0;
            while (gcHeap.length < 80 && collectTime < 0.1) {
                gcHeap.push([for (i in 0...100000) new HeapNode()]);
                final t = haxe.Timer.stamp();
                untyped __cs__('global::System.GC.Collect()');
                collectTime = haxe.Timer.stamp() - t;
            }
            backend.CeramicAudioApi.ResetMaxBlockGap();
            final blocks = backend.CeramicAudioApi.Blocks();
            final start = haxe.Timer.stamp();
            var collections = 0;
            var minAdvance = 1000000.0;
            while (haxe.Timer.stamp() - start < 5.0) {
                final before = backend.CeramicAudioApi.Blocks();
                untyped __cs__('global::System.GC.Collect()');
                final advance = backend.CeramicAudioApi.Blocks() - before;
                if (advance < minAdvance) minAdvance = advance;
                collections++;
            }
            final elapsed = haxe.Timer.stamp() - start;
            final rate = (backend.CeramicAudioApi.Blocks() - blocks) / elapsed;
            final gap = backend.CeramicAudioApi.MaxBlockGap();
            final each = elapsed / collections;
            final period = quietRate > 0 ? 1000 / quietRate : 0;
            App.app.logger.info('audio: gc storm: $rate blocks per second during $collections collections of ${each * 1000} ms, $quietRate when quiet; longest time between two blocks $gap ms, $quietGap ms when quiet, a block lasts $period ms; at least $minAdvance blocks during a collection; heap of ${gcHeap.length * 100000} objects');
            #if !ceramic_unity_audio_filter_host
            check('unity: the audio thread is not held by the garbage collector ($rate blocks per second, $quietRate when quiet)', quietRate > 10 && rate > quietRate * 0.9);
            check('unity: no hole in the sound during collections of ${each * 1000} ms (longest time between two blocks: $gap ms, $quietGap ms when quiet)', gap < Math.max(quietGap * 2, period * 2));
            check('unity: blocks are mixed during every collection (at least $minAdvance)', minAdvance >= Math.floor(each * quietRate) - 1);
            #end
            done();
        });

        // Garbage made at every frame, for the collector to work when it
        // decides to, while the main thread keeps sending commands
        chain.push(done -> {
            backend.CeramicAudioApi.ResetMaxBlockGap();
            final blocks = backend.CeramicAudioApi.Blocks();
            final start = haxe.Timer.stamp();
            final collections0:Int = untyped __cs__('global::System.GC.CollectionCount(0)');
            var frames = 0;
            var longestFrame = 0.0;
            var last = start;
            var handler:Float->Void = null;
            handler = delta -> {
                frames++;
                var garbage:Array<HeapNode> = null;
                for (i in 0...200) garbage = [for (j in 0...1000) new HeapNode()];
                lowPass.cutoffFrequency = (frames % 2 == 0) ? 20000 : 19000;
                final now = haxe.Timer.stamp();
                if (now - last > longestFrame) longestFrame = now - last;
                last = now;
                if (now - start >= 5.0 && garbage != null) {
                    App.app.offUpdate(handler);
                    final rate = (backend.CeramicAudioApi.Blocks() - blocks) / (now - start);
                    final gap = backend.CeramicAudioApi.MaxBlockGap();
                    final collections:Int = untyped __cs__('global::System.GC.CollectionCount(0)');
                    final period = quietRate > 0 ? 1000 / quietRate : 0;
                    App.app.logger.info('audio: garbage at every frame: $rate blocks per second over $frames frames and ${collections - collections0} collections, longest frame ${longestFrame * 1000} ms; longest time between two blocks $gap ms');
                    #if !ceramic_unity_audio_filter_host
                    check('unity: the audio thread keeps its pace while garbage is collected at every frame ($rate blocks per second, $quietRate when quiet)', rate > quietRate * 0.9);
                    check('unity: no hole in the sound meanwhile (longest time between two blocks: $gap ms)', gap < Math.max(quietGap * 2, period * 2));
                    #end
                    check('unity: collections did happen (${collections - collections0})', collections - collections0 > 0);
                    lowPass.cutoffFrequency = 20000;
                    gcHeap = null;
                    done();
                }
            };
            App.app.onUpdate(this, handler);
        });

        // After all that, the sound is what it was
        chain.push(done -> measure(p -> {
            var playing = 0;
            for (voice in gcVoices) if (voice.state == PLAYING && !voice.destroyed) playing++;
            check('unity: the 16 voices still play after the collections ($playing)', playing == 16);
            check('unity: same level after the collections (peak=$p of $p0)', about(p, p0));
            check('unity: the engine is still Burst code after the collections', !backend.CeramicAudioApi.RanManaged());
            for (voice in gcVoices) voice.stop();
            bus.removeFilter(lowPass);
            audio().master.removeFilter(highPass);
            done();
        }));

        function runChain() {
            if (chain.length == 0) {
                highPass.destroy();
                lowPass.destroy();
                toneFilter.destroy();
                bus.destroy();
                other.destroy();
                tone.destroy();
                next();
                return;
            }
            final step = chain.shift();
            step(runChain);
        }
        runChain();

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
        #elseif unity
        // In a built player the app ends itself (in the editor, check.sh
        // stops it once the result is printed)
        Timer.delay(this, 0.2, () -> {
            untyped __cs__('if (!UnityEngine.Application.isEditor) UnityEngine.Application.Quit({0})', failures == 0 ? 0 : 1);
        });
        #elseif (web && clay)
        // In the Electron runner (see check.sh): the result is printed, the app can go
        Timer.delay(this, 0.2, () -> {
            final runner:Dynamic = backend.ElectronRunner.electronRunner;
            if (runner != null && runner.quitApp != null) runner.quitApp();
        });
        #end

    }

}

#if unity
private class HeapNode {
    public function new() {}
}
#end
