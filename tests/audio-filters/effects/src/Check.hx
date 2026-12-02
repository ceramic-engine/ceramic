package;

import ceramic.AudioFilterWorklet;
import ceramic.DistortionFilterWorklet;
import ceramic.EchoFilterWorklet;
import ceramic.LimiterFilterWorklet;

/**
 * See check.sh. Prints a line per measure, then `effects: OK` or
 * `effects: FAILED`.
 */
class Check {

    static inline final RATE:Float = 48000.0;

    static inline final BLOCK:Int = 256;

    static final problems:Array<String> = [];

    static function main() {
        limiter();
        distortion();
        echo();
        if (problems.length == 0) {
            Sys.println('effects: OK');
        }
        else {
            Sys.println('effects: FAILED: ' + problems.join(' / '));
            Sys.exit(1);
        }
    }

    static function expect(what:String, ok:Bool):Void {
        Sys.println((ok ? 'ok   ' : 'FAIL ') + what);
        if (!ok) problems.push(what);
    }

    /** Runs a mono signal through a worklet, block by block, `change` called before each block */
    static function run(filter:AudioFilterWorklet, input:Array<Float>, ?change:(block:Int) -> Void):Array<Float> {
        final output:Array<Float> = [];
        final buffer = new haxe.io.Float32Array(BLOCK);
        var at = 0;
        var block = 0;
        while (at < input.length) {
            final count = Std.int(Math.min(BLOCK, input.length - at));
            if (change != null) change(block);
            for (i in 0...count) buffer[i] = input[at + i];
            filter.process(buffer, count, 1, RATE, at / RATE);
            for (i in 0...count) output.push(buffer[i]);
            at += count;
            block++;
        }
        return output;
    }

    static function setParams(filter:AudioFilterWorklet, values:Array<Float>):Void {
        for (i in 0...values.length) @:privateAccess filter.params[i] = values[i];
    }

    /**
     * A quiet constant level, then a sudden one, twice over the ceiling:
     * with a constant signal, the gain applied is the output over the input.
     */
    static function limiter():Void {
        final quiet = 0.1;
        final loud = 1.0;
        final ceiling = 0.5;
        final stepAt = 4800;
        final input = [for (i in 0...9600) i < stepAt ? quiet : loud];

        for (lookahead in [0.0, 0.005]) {
            final filter = new LimiterFilterWorklet(1, 0);
            // ceiling, release, lookahead
            setParams(filter, [ceiling, 0.1, lookahead]);
            final output = run(filter, input);
            final delay = lookahead > 0 ? Std.int(lookahead * RATE) - 1 : 0;

            var highest = 0.0;
            for (value in output) if (Math.abs(value) > highest) highest = Math.abs(value);

            // Gain at each sample: the output over the input it comes from
            var largestStep = 0.0;
            var previousGain = 1.0;
            for (i in delay...output.length) {
                final gain = output[i] / input[i - delay];
                if (Math.abs(gain - previousGain) > largestStep) largestStep = Math.abs(gain - previousGain);
                previousGain = gain;
            }
            // The quiet sample right before the step, as it comes out
            final before = output[stepAt - 1 + delay] / quiet;

            final name = lookahead > 0 ? 'look-ahead of ${lookahead * 1000} ms' : 'no look-ahead';
            Sys.println('limiter, $name: highest $highest, largest gain step $largestStep, gain right before the peak $before');
            expect('limiter, $name: never past the ceiling', highest <= ceiling * 1.00001);
            if (lookahead > 0) {
                expect('limiter, $name: the gain goes down before the peak', before < 0.6);
                expect('limiter, $name: the gain never jumps (largest step $largestStep)', largestStep < 0.01);
            }
            else {
                expect('limiter, $name: the gain jumps at the peak (as documented)', largestStep > 0.4);
            }
        }
    }

    /**
     * A sine of 7 kHz pushed hard: its odd harmonics above 24 kHz fold back
     * onto other multiples of 1 kHz. Power at 7 and 21 kHz (the real
     * harmonics under half the sample rate) against the power at the other
     * multiples of 1 kHz (what folded back).
     */
    static function distortion():Void {
        final skip = 480;
        final length = 4800; // 10 Hz per bin: every multiple of 1 kHz falls on a bin
        final input = [for (i in 0...(skip + length)) 0.8 * Math.sin(2 * Math.PI * 7000 * i / RATE)];

        final filter = new DistortionFilterWorklet(2, 0);
        // drive, mix, level
        setParams(filter, [20.0, 1.0, 1.0]);
        final antialiased = run(filter, input).slice(skip);

        // The plain curve, for comparison
        final plain = [for (i in skip...input.length) {
            final x = input[i] * 20.0;
            x / (1.0 + Math.abs(x));
        }];

        final aliasedPlain = aliasing(plain, length);
        final aliasedFiltered = aliasing(antialiased, length);
        Sys.println('distortion: folded back power ${Math.round(aliasedPlain * 10) / 10} dB with the plain curve, ${Math.round(aliasedFiltered * 10) / 10} dB antialiased (relative to the 7 kHz harmonic)');
        expect('distortion: at least 10 dB less aliasing', aliasedFiltered < aliasedPlain - 10.0);

        // The price: where the curve is almost a line (a low level), the
        // antialiased form is the mean of two samples, which lowers the highs
        // by cos(pi f / rate). Measured at 10 kHz, where it gives -2.0 dB.
        final quiet = [for (i in 0...(skip + length)) 0.001 * Math.sin(2 * Math.PI * 10000 * i / RATE)];
        final low = new DistortionFilterWorklet(4, 0);
        setParams(low, [1.0, 1.0, 1.0]);
        final out = run(low, quiet).slice(skip);
        var peak = 0.0;
        for (value in out) if (Math.abs(value) > peak) peak = Math.abs(value);
        final loss = 20 * Math.log(peak / 0.001) / Math.log(10);
        final expected = 20 * Math.log(Math.cos(Math.PI * 10000 / RATE)) / Math.log(10);
        Sys.println('distortion: a quiet 10 kHz comes out at ${Math.round(loss * 100) / 100} dB (expected ${Math.round(expected * 100) / 100} dB)');
        expect('distortion: the loss of the highs is the one of a mean of two samples', Math.abs(loss - expected) < 0.2);
    }

    /** Folded back power against the power at 7 kHz, in dB */
    static function aliasing(signal:Array<Float>, length:Int):Float {
        var fundamental = 0.0;
        var folded = 0.0;
        for (k in 1...24) {
            final bin = k * 100;
            var re = 0.0;
            var im = 0.0;
            for (n in 0...length) {
                final angle = 2 * Math.PI * bin * n / length;
                re += signal[n] * Math.cos(angle);
                im -= signal[n] * Math.sin(angle);
            }
            final power = re * re + im * im;
            if (k == 7) fundamental = power;
            else if (k != 21) folded += power;
        }
        return 10 * Math.log(folded / fundamental) / Math.log(10);
    }

    /**
     * A sine of 440 Hz through an echo whose time goes from 0.2 to 0.3 s
     * while it plays: the largest difference between two output samples
     * must stay what the signal itself gives.
     */
    static function echo():Void {
        final input = [for (i in 0...48000) 0.5 * Math.sin(2 * Math.PI * 440 * i / RATE)];

        function largestJump(change:Bool):Float {
            final filter = new EchoFilterWorklet(3, 0);
            // time, feedback, mix
            setParams(filter, [0.2, 0.5, 0.5]);
            final output = run(filter, input, block -> {
                if (change && block == 100) @:privateAccess filter.params[0] = 0.3011;
            });
            var largest = 0.0;
            for (i in 1...output.length) {
                final jump = Math.abs(output[i] - output[i - 1]);
                if (jump > largest) largest = jump;
            }
            return largest;
        }

        final steady = largestJump(false);
        final changed = largestJump(true);
        Sys.println('echo: largest jump between two samples ${steady} with a fixed time, ${changed} when the time changes');
        expect('echo: no jump when the time changes', changed <= steady * 1.2);
    }

}
