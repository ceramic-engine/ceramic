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

    static inline final BUS:Int = 1;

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
            player = sound.play(0, true, 1.0, 0, 1, BUS);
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
            app.audio.addFilter(lpf, BUS);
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
            app.audio.addFilter(sig, BUS);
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
            app.audio.removeFilter(sig, BUS);
            Timer.delay(this, 0.3, step6);
        });
    }

    function step6() {
        collect(1.0, () -> {
            check('removed signature filter no longer processes', blocks > 0 && nonConstBlocks == blocks, 'constant windows=' + (blocks - nonConstBlocks) + ' of ' + blocks);
            measurePeak(0.3, p -> {
                check('tone is back after removal', p > p0 * 0.7, 'peak=' + p + ' unfiltered=' + p0);
                app.audio.removeFilter(lpf, BUS);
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
            app.audio.addFilter(lpf, BUS);
            Timer.delay(this, 0.5, () -> {
                check('low pass ready fired once when added again', readyCount == 1, 'count=' + readyCount);
                measurePeak(0.4, p -> {
                    check('low pass added again removes the tone', p < p0 * 0.05, 'peak=' + p + ' unfiltered=' + p0);
                    app.audio.removeFilter(lpf, BUS);
                    Timer.delay(this, 0.3, step8);
                });
            });
        });
    }

    function step8() {
        measurePeak(0.3, p -> {
            check('tone unchanged after the second removal', Math.abs(p - p0) < p0 * 0.05, 'peak=' + p + ' unfiltered=' + p0);
            player.stop();
            Timer.delay(this, 0.3, () -> {
                measurePeak(0.3, p -> {
                    check('silence after stop', p == 0, 'peak=' + p);
                    lpf.destroy();
                    sig.destroy();
                    final cb = done;
                    done = null;
                    destroy();
                    cb();
                });
            });
        });
    }

}
