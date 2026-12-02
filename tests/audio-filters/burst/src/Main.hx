package;

import ceramic.AudioFilterBuffer;
import ceramic.AudioFilterWorklet;
import ceramic.CompressorFilterWorklet;
import ceramic.DistortionFilterWorklet;
import ceramic.EchoFilterWorklet;
import ceramic.HighPassFilterWorklet;
import ceramic.LimiterFilterWorklet;
import ceramic.LowPassFilterWorklet;
import ceramic.ReverbFilterWorklet;

/**
 * Runs the audio filter worklets of ceramic over a test signal and writes
 * the samples they give. The same code runs in the interpreter of Haxe and
 * as Burst C#: both must give the same samples (see check.sh).
 */
@:keep
class Main {

    static inline final SAMPLES = 256;

    static inline final CHANNELS = 2;

    static inline final SAMPLE_RATE = 44100.0;

    public static function run(out: Out): Int {
        var n = 0;
        final buffer = Buffers.create(SAMPLES * CHANNELS);

        // Low pass: cutoff, gain, resonance
        final lowPass = new LowPassFilterWorklet(1, 0);
        n = runFilter(lowPass, buffer, out, n, 800, 1.0, 0.707, 2500, 0.5, 4.0);

        // High pass
        final highPass = new HighPassFilterWorklet(2, 0);
        n = runFilter(highPass, buffer, out, n, 3000, 1.0, 0.707, 500, 2.0, 9.0);

        // Compressor: threshold, ratio, attack (decibels, logarithms and exponentials)
        final compressor = new CompressorFilterWorklet(4, 0);
        // (release and makeup: the runtime writes every param before the first block)
        @:privateAccess compressor.params[3] = 0.1;
        @:privateAccess compressor.params[4] = 1.5;
        n = runFilter(compressor, buffer, out, n, 0.2, 4.0, 0.002, 0.05, 8.0, 0.0005);

        // Echo: time, feedback, mix (a delay of about 90 samples, then 180)
        final echo = new EchoFilterWorklet(5, 0);
        n = runFilter(echo, buffer, out, n, 0.002, 0.6, 0.5, 0.004, 0.9, 0.3);

        // Reverb: room size, damping, mix
        final reverb = new ReverbFilterWorklet(6, 0);
        n = runFilter(reverb, buffer, out, n, 0.5, 0.5, 0.3, 0.9, 0.2, 0.6);

        // Limiter: ceiling, release, look-ahead (a sliding minimum, a moving average, a delay)
        final limiter = new LimiterFilterWorklet(7, 0);
        n = runFilter(limiter, buffer, out, n, 0.3, 0.05, 0.002, 0.2, 0.02, 0.004);

        // Distortion: drive, mix, level (antialiased curve)
        final distortion = new DistortionFilterWorklet(8, 0);
        n = runFilter(distortion, buffer, out, n, 8.0, 1.0, 0.7, 30.0, 0.5, 1.0);

        // A filter of a test, that gives a tone of its own
        final tone = new ToneFilterWorklet(3, 0);
        @:privateAccess tone.params[0] = 0.25;
        for(block in 0...3) {
            tone.process(buffer, SAMPLES, CHANNELS, SAMPLE_RATE, block * SAMPLES / SAMPLE_RATE);
            n = write(buffer, out, n);
        }

        out.set(n++, lowPass.numParams() + highPass.numParams() * 10 + tone.numParams() * 100);
        out.set(n++, lowPass.filterId + highPass.filterId + tone.filterId);

        return n;
    }

    /**
     * Six blocks of a sweep through a filter, its params changed after the
     * third one: the state of the filter carries on from a block to the next.
     */
    static function runFilter(filter: AudioFilterWorklet, buffer: AudioFilterBuffer, out: Out, n: Int,
        cutoff: Float, gain: Float, resonance: Float, cutoff2: Float, gain2: Float, resonance2: Float): Int {

        var phase = 0.0;
        for(block in 0...6) {
            if(block < 3) setParams(filter, cutoff, gain, resonance);
            else setParams(filter, cutoff2, gain2, resonance2);

            // A sweep from 100 Hz to 10 kHz, the right channel half as loud
            for(i in 0...SAMPLES) {
                final t = (block * SAMPLES + i) / (6.0 * SAMPLES);
                final frequency = 100.0 + 9900.0 * t * t;
                phase += 2.0 * Math.PI * frequency / SAMPLE_RATE;
                final value = 0.8 * Math.sin(phase);
                buffer[i] = value;
                buffer[SAMPLES + i] = value * 0.5;
            }

            filter.process(buffer, SAMPLES, CHANNELS, SAMPLE_RATE, block * SAMPLES / SAMPLE_RATE);
            n = write(buffer, out, n);
        }
        return n;
    }

    static function setParams(filter: AudioFilterWorklet, cutoff: Float, gain: Float, resonance: Float): Void {
        @:privateAccess filter.params[0] = cutoff;
        @:privateAccess filter.params[1] = gain;
        @:privateAccess filter.params[2] = resonance;
    }

    static function write(buffer: AudioFilterBuffer, out: Out, n: Int): Int {
        for(i in 0...SAMPLES * CHANNELS) {
            out.set(n++, buffer[i]);
        }
        return n;
    }

}
