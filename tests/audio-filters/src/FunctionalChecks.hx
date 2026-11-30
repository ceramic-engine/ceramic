package;

import ceramic.Entity;
import ceramic.Float32Array;
import ceramic.LowPassFilter;
import ceramic.Sound;
import ceramic.SoundPlayer;
import ceramic.Timer;

import TestFilters;

/**
 * Checks that filters act on the audio, by reading back what the engine
 * mixes (its output wave: 256 samples of the last mixed block, both
 * channels summed) while a tone plays on a bus:
 *
 * - a low pass filter far below the tone removes it, far above lets it through;
 * - a filter that writes a signature replaces the tone, and follows its parameter;
 * - a removed filter no longer processes;
 * - `ready` fires once for each filter.
 */
class FunctionalChecks extends Entity {

    /** The bus the tone plays on: not the master bus */
    var bus:ceramic.AudioBus;

    var test:AudioFiltersTest;

    var done:Void->Void;

    var sound:Sound;

    var player:SoundPlayer;

    var lpf:LowPassFilter;

    var sig:SignatureFilter;

    var collecting:Bool = false;

    var constValues:Array<Float> = [];

    var nonConstBlocks:Int = 0;

    var blocks:Int = 0;

    public function new(test:AudioFiltersTest, done:Void->Void) {

        super();

        this.test = test;
        this.done = done;

        app.onUpdate(this, update);

        // One second of a 6 kHz sine, stereo, interleaved
        final rate = 44100;
        final buffer = new Float32Array(rate * 2);
        for (i in 0...rate) {
            final v:Float = 0.5 * Math.sin(2.0 * Math.PI * 6000.0 * i / rate);
            buffer[i * 2] = v;
            buffer[i * 2 + 1] = v;
        }
        sound = Sound.fromSamplesBuffer(buffer, rate, 2, rate, true);

        bus = app.audio.bus('functional');
        if (bus == null) bus = app.audio.createBus('functional');

        Timer.delay(this, 0.3, step0);

    }

    function check(name:String, ok:Bool, detail:String) {
        test.check(name, ok, detail);
    }

    var waveA:Array<Float> = [for (i in 0...256) 0.0];

    var tornReads:Int = 0;

    /**
     * Peak, min and max of the output wave. The engine writes its wave data
     * outside of its audio mutex, so a read can catch a sample where only
     * one channel has been summed yet. The wave is read twice, and a window
     * that differs between the two reads (a mix was writing it) is skipped.
     */
    function wave(collectValues:Bool):Null<{peak:Float, min:Float, max:Float}> {
        final s = test.soloud();
        for (i in 0...256) {
            waveA[i] = untyped __cpp__('(double)({0}->getWave()[{1}])', s, i);
        }
        for (i in 0...256) {
            final v:Float = untyped __cpp__('(double)({0}->getWave()[{1}])', s, i);
            if (v != waveA[i]) {
                tornReads++;
                return null;
            }
        }
        var min:Float = 1e9;
        var max:Float = -1e9;
        var peak:Float = 0;
        for (i in 0...256) {
            final v:Float = waveA[i];
            if (v < min) min = v;
            if (v > max) max = v;
            final a = Math.abs(v);
            if (a > peak) peak = a;
            if (collectValues && constValues.length < 64) {
                final rounded = Math.round(v * 100000) / 100000;
                if (constValues.indexOf(rounded) == -1) constValues.push(rounded);
            }
        }
        return {peak: peak, min: min, max: max};
    }

    /** Highest peak seen over a few frames, as the wave is a short window */
    var peakWatch:Float = -1;

    function update(delta:Float) {

        TestNative.beat();

        if (peakWatch >= 0 || collecting) {
            final w = wave(collecting);
            if (w == null) return;
            if (peakWatch >= 0 && w.peak > peakWatch) peakWatch = w.peak;
            if (collecting) {
                blocks++;
                // A window can span two blocks, so two calls of process
                if (w.max - w.min >= 0.000001) {
                    nonConstBlocks++;
                }
            }
        }

    }

    function measurePeak(duration:Float, done:Float->Void) {
        peakWatch = 0;
        Timer.delay(this, duration, () -> {
            final p = peakWatch;
            peakWatch = -1;
            done(p);
        });
    }

    function collect(duration:Float, done:Void->Void) {
        constValues = [];
        nonConstBlocks = 0;
        blocks = 0;
        collecting = true;
        Timer.delay(this, duration, () -> {
            collecting = false;
            constValues.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
            done();
        });
    }

    var p0:Float = 0;

    function step0() {
        measurePeak(0.3, p -> {
            check('silence before play', p == 0, 'peak=' + p);
            player = sound.play(0, true, 1.0, 0, 1, bus);
            Timer.delay(this, 0.3, step1);
        });
    }

    function step1() {
        measurePeak(0.5, p -> {
            p0 = p;
            check('tone reaches the mix', p > 0.05, 'peak=' + p);
            lpf = new LowPassFilter();
            lpf.cutoffFrequency = 100.0;
            lpf.gain = 1.0;
            lpf.resonance = 0.707;
            var readyCount = 0;
            lpf.onReady(this, bus -> {
                readyCount++;
            });
            bus.addFilter(lpf);
            Timer.delay(this, 0.7, () -> {
                check('low pass ready fired once', readyCount == 1, 'count=' + readyCount);
                step2();
            });
        });
    }

    function step2() {
        measurePeak(0.5, p -> {
            check('low pass at 100 Hz removes the 6 kHz tone', p < p0 * 0.05, 'peak=' + p + ' unfiltered=' + p0);
            lpf.cutoffFrequency = 20000.0;
            Timer.delay(this, 0.3, step3);
        });
    }

    function step3() {
        measurePeak(0.5, p -> {
            check('low pass at 20 kHz lets the tone through (param reached the worklet)', p > p0 * 0.7, 'peak=' + p + ' unfiltered=' + p0);
            sig = new SignatureFilter();
            sig.level = 0.1;
            var readyCount = 0;
            sig.onReady(this, bus -> {
                readyCount++;
            });
            bus.addFilter(sig);
            Timer.delay(this, 0.5, () -> {
                check('signature ready fired once', readyCount == 1, 'count=' + readyCount);
                step4();
            });
        });
    }

    var unit:Float = 0;

    function multiplesOf(u:Float):Bool {
        if (constValues.length == 0 || u <= 0) return false;
        for (v in constValues) {
            final k = v / u;
            final r = Math.round(k);
            if (r < 1 || r > 8 || Math.abs(k - r) > 0.02) return false;
        }
        return true;
    }

    function step4() {
        collect(2.0, () -> {
            unit = constValues.length > 0 ? constValues[0] : 0;
            check('signature replaces the tone: every sample is one of 8 levels', constValues.length > 0 && constValues.length <= 8 && multiplesOf(unit), 'distinct sample values=' + constValues.length + ' unit=' + unit + ' sample values=' + constValues);
            check('process call counter moves', constValues.length == 8, 'distinct levels=' + constValues.length);
            sig.level = 0.05;
            Timer.delay(this, 0.3, step5);
        });
    }

    function step5() {
        collect(1.0, () -> {
            final unit2 = constValues.length > 0 ? constValues[0] : 0;
            check('level param reached the worklet', constValues.length <= 8 && multiplesOf(unit * 0.5), 'unit=' + unit2 + ' expected=' + (unit * 0.5) + ' sample values=' + constValues);
            bus.removeFilter(sig);
            Timer.delay(this, 0.3, step6);
        });
    }

    function step6() {
        collect(1.0, () -> {
            check('removed signature filter no longer processes', blocks > 0 && nonConstBlocks == blocks, 'constant windows=' + (blocks - nonConstBlocks) + ' of ' + blocks);
            measurePeak(0.3, p -> {
                check('tone is back after removal', p > p0 * 0.7, 'peak=' + p + ' unfiltered=' + p0);
                bus.removeFilter(lpf);
                Timer.delay(this, 0.3, step7);
            });
        });
    }

    function step7() {
        measurePeak(0.3, p -> {
            check('tone unchanged without any filter', Math.abs(p - p0) < p0 * 0.05, 'peak=' + p + ' unfiltered=' + p0);
            // Added again after the bus lost its last filter
            lpf.cutoffFrequency = 100.0;
            var readyCount = 0;
            lpf.onReady(this, bus -> {
                readyCount++;
            });
            bus.addFilter(lpf);
            Timer.delay(this, 0.5, () -> {
                check('low pass ready fired once when added again', readyCount == 1, 'count=' + readyCount);
                measurePeak(0.4, p -> {
                    check('low pass added again removes the tone', p < p0 * 0.05, 'peak=' + p + ' unfiltered=' + p0);
                    bus.removeFilter(lpf);
                    Timer.delay(this, 0.3, step8);
                });
            });
        });
    }

    function step8() {
        measurePeak(0.3, p -> {
            check('tone unchanged after the second removal', Math.abs(p - p0) < p0 * 0.05, 'peak=' + p + ' unfiltered=' + p0);
            step9();
        });
    }

    function near(p:Float, expected:Float):Bool {
        return Math.abs(p - expected) < p0 * 0.05;
    }

    /** What is heard follows the volume of the player, of its bus and of the master bus */
    function step9() {
        // The same sound is as loud on the master bus as on another bus
        player.stop();
        player = sound.play(0, true, 1.0, 0, 1, app.audio.master);
        Timer.delay(this, 0.3, () -> measurePeak(0.3, p -> {
            check('a sound is as loud on the master bus as on another bus', near(p, p0), 'peak on master=' + p + ' on the bus=' + p0);
            player.stop();
            player = sound.play(0, true, 1.0, 0, 1, bus);
            step9b();
        }));
    }

    function step9b() {
        bus.volume = 0.5;
        Timer.delay(this, 0.3, () -> measurePeak(0.3, p -> {
            check('bus volume applies to a sound that is playing', near(p, p0 * 0.5), 'peak=' + p + ' expected=' + (p0 * 0.5));
            app.audio.master.volume = 0.5;
            Timer.delay(this, 0.3, () -> measurePeak(0.3, p -> {
                check('master volume applies on top of the bus volume', near(p, p0 * 0.25), 'peak=' + p + ' expected=' + (p0 * 0.25));
                player.volume = 0.5;
                Timer.delay(this, 0.3, () -> measurePeak(0.3, p -> {
                    check('player volume applies on top of both', near(p, p0 * 0.125), 'peak=' + p + ' expected=' + (p0 * 0.125));
                    player.volume = 1.0;
                    app.audio.master.volume = 1.0;
                    bus.volume = 1.0;
                    bus.mute = true;
                    Timer.delay(this, 0.3, () -> measurePeak(0.3, p -> {
                        check('a muted bus is silent', p < p0 * 0.01, 'peak=' + p);
                        check('a muted sound keeps playing', player.state == PLAYING, 'state=' + player.state);
                        bus.mute = false;
                        Timer.delay(this, 0.3, () -> measurePeak(0.3, p -> {
                            check('tone is back after unmute', near(p, p0), 'peak=' + p + ' unfiltered=' + p0);
                            step9c();
                        }));
                    }));
                }));
            }));
        }));
    }

    /** What is asked while audio is suspended (the app in the background) holds when it resumes */
    function step9c() {
        final clayAudio = clay.Clay.app.audio;
        clayAudio.suspend();
        bus.paused = true;
        player.volume = 0.5;
        clayAudio.resume();
        Timer.delay(this, 0.3, () -> measurePeak(0.3, p -> {
            check('a bus paused while audio was suspended stays paused', p < p0 * 0.01 && player.state == PAUSED, 'peak=' + p + ' state=' + player.state);
            clayAudio.suspend();
            bus.paused = false;
            clayAudio.resume();
            Timer.delay(this, 0.3, () -> measurePeak(0.3, p -> {
                check('a bus resumed while audio was suspended plays again, with the volume set meanwhile', near(p, p0 * 0.5), 'peak=' + p + ' expected=' + (p0 * 0.5));
                final stopped = sound.play(0, true, 1.0, 0, 1, bus);
                clayAudio.suspend();
                stopped.stop();
                clayAudio.resume();
                player.volume = 1.0;
                Timer.delay(this, 0.3, () -> measurePeak(0.3, p -> {
                    check('a sound stopped while audio was suspended does not come back', near(p, p0), 'peak=' + p + ' one tone=' + p0);
                    step10();
                }));
            }));
        }));
    }

    /** A filter on the master bus acts on the sounds of every bus, and the volume of a bus applies after its filters */
    function step10() {
        lpf.cutoffFrequency = 100.0;
        var readyBus:ceramic.AudioBus = null;
        lpf.onceReady(this, b -> {
            readyBus = b;
        });
        app.audio.master.addFilter(lpf);
        Timer.delay(this, 0.5, () -> {
            check('ready fired with the master bus', readyBus == app.audio.master, 'bus=' + (readyBus != null ? readyBus.name : 'null'));
            measurePeak(0.4, p -> {
                check('a low pass on the master bus removes the tone of another bus', p < p0 * 0.05, 'peak=' + p + ' unfiltered=' + p0);
                app.audio.master.removeFilter(lpf);
                // The signature filter writes its own level: the volume of
                // the bus, applied after it, must scale what it writes
                sig.level = 0.1;
                bus.addFilter(sig);
                Timer.delay(this, 0.5, () -> collect(1.0, () -> {
                    final full = constValues.length > 0 ? constValues[0] : 0;
                    bus.volume = 0.5;
                    Timer.delay(this, 0.3, () -> collect(1.0, () -> {
                        final half = constValues.length > 0 ? constValues[0] : 0;
                        check('the volume of a bus applies after its filters', full > 0 && Math.abs(half - full * 0.5) < full * 0.05, 'signature unit at volume 1=' + full + ' at volume 0.5=' + half);
                        bus.removeFilter(sig);
                        bus.volume = 1.0;
                        Timer.delay(this, 0.3, step11);
                    }));
                }));
            });
        });
    }

    /** A sound that reaches its end tells it, once; a stopped one does not; looping can be turned off */
    function step11() {
        player.stop();
        check('a stopped player is destroyed', player.destroyed, '');

        // 0.2 second of the tone
        final rate = 44100;
        final samples = Std.int(rate * 0.2);
        final buffer = new Float32Array(samples * 2);
        for (i in 0...samples) {
            final v:Float = 0.5 * Math.sin(2.0 * Math.PI * 6000.0 * i / rate);
            buffer[i * 2] = v;
            buffer[i * 2 + 1] = v;
        }
        final short = Sound.fromSamplesBuffer(buffer, samples, 2, rate, true);
        short.bus = bus;

        var completed = 0;
        var stoppedCompleted = 0;
        var loopCompleted = 0;

        final once = short.play();
        once.onComplete(this, () -> completed++);

        final stopped = short.play();
        stopped.onComplete(this, () -> stoppedCompleted++);
        Timer.delay(this, 0.05, () -> stopped.stop());

        final looping = short.play(0, true);
        looping.onComplete(this, () -> loopCompleted++);

        Timer.delay(this, 0.1, () -> {
            check('position advances', once.position > 0.02 && once.position < 0.2, 'position=' + once.position);
        });

        Timer.delay(this, 0.8, () -> {
            check('complete fires once at the end of a sound', completed == 1 && once.destroyed, 'count=' + completed + ' destroyed=' + once.destroyed);
            check('stop does not fire complete', stoppedCompleted == 0, 'count=' + stoppedCompleted);
            check('a looping sound does not complete', loopCompleted == 0 && !looping.destroyed, 'count=' + loopCompleted);
            check('only the looping player is left', app.audio.players.length == 1, 'players=' + app.audio.players.length);
            looping.loop = false;
            Timer.delay(this, 0.6, () -> {
                check('a sound whose loop is turned off completes', loopCompleted == 1 && looping.destroyed, 'count=' + loopCompleted);
                check('no player left', app.audio.players.length == 0, 'players=' + app.audio.players.length);
                short.destroy();
                measurePeak(0.3, p -> {
                    check('silence after the last sound', p == 0, 'peak=' + p);
                    lpf.destroy();
                    sig.destroy();
                    bus.destroy();
                    final cb = done;
                    done = null;
                    destroy();
                    cb();
                });
            });
        });
    }

}
