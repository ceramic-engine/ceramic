package ceramic;

import ceramic.AudioFilter;
import ceramic.AudioFilterBuffer;
import ceramic.AudioFilterWorklet;

/**
 * A compressor: what goes past a threshold is turned down, so the loud
 * parts of a bus get closer to the quiet ones. The whole can then be
 * turned up with `makeup`.
 *
 * Levels are the same as volumes: from 0 to 1.
 *
 * ```haxe
 * var compressor = new CompressorFilter();
 * compressor.threshold = 0.3;
 * compressor.ratio = 4;
 * audio.bus('sfx').addFilter(compressor);
 * ```
 *
 * @see AudioFilter
 * @see AudioBus
 */
class CompressorFilter extends AudioFilter {

    public function workletClass() return CompressorFilterWorklet;

}

/**
 * The audio processing worklet of the compressor.
 */
class CompressorFilterWorklet extends AudioFilterWorklet {

    /**
     * The level from which the sound is turned down.
     * Range: 0.01 to 1. Default: 0.5
     */
    @param var threshold:Float = 0.5;

    /**
     * How much what goes past the threshold is turned down: with 4, a
     * level that would be 0.4 above it ends 0.1 above it.
     * Range: 1 to 20. Default: 4
     */
    @param var ratio:Float = 4.0;

    /**
     * How long the compressor takes to turn the sound down, in seconds.
     * Range: 0.0005 to 0.5. Default: 0.01
     */
    @param var attack:Float = 0.01;

    /**
     * How long the compressor takes to let the sound back up, in seconds.
     * Range: 0.005 to 2. Default: 0.15
     */
    @param var release:Float = 0.15;

    /**
     * Volume applied after the compression.
     * Range: 0 to 4. Default: 1
     */
    @param var makeup:Float = 1.0;

    /** The level the compressor follows, smoothed by its attack and its release */
    var envelope:Float = 0.0;

    public function process(buffer:AudioFilterBuffer, samples:Int, channels:Int, sampleRate:Float, time:Float) {

        final threshold:Float = Math.max(0.0001, Math.min(this.threshold, 4.0));
        final ratio:Float = Math.max(1.0, this.ratio);
        final makeup:Float = Math.max(0.0, this.makeup);
        final up:Float = 1.0 - Math.exp(-1.0 / (Math.max(0.0001, this.attack) * sampleRate));
        final down:Float = 1.0 - Math.exp(-1.0 / (Math.max(0.0001, this.release) * sampleRate));
        var envelope:Float = this.envelope;

        for (sample in 0...samples) {
            var peak:Float = 0.0;
            for (channel in 0...channels) {
                final value:Float = Math.abs(buffer[channel * samples + sample]);
                if (value > peak) peak = value;
            }

            envelope += (peak - envelope) * (peak > envelope ? up : down);

            var gain:Float = makeup;
            if (envelope > threshold) {
                gain = makeup * (threshold + (envelope - threshold) / ratio) / envelope;
            }

            for (channel in 0...channels) {
                final index:Int = channel * samples + sample;
                buffer[index] = buffer[index] * gain;
            }
        }

        this.envelope = envelope;

    }

}
