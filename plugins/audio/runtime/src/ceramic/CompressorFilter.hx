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
 * How it is made: a feed-forward compressor in the decibel domain, as in
 * the article of Giannoulis, Massberg and Reiss and in SPTK's implementation
 * of it. The peak of each sample, all channels together, is turned into
 * decibels; a static curve with a hard knee gives the gain reduction (over
 * the threshold T, a level x becomes T + (x - T) / ratio); the reduction goes
 * through a smooth decoupled peak detector (its peaks held and let go over
 * `release`, then reached over `attack`, with one-pole coefficients
 * exp(-1 / (time x sample rate))); the gain that results is applied with
 * `makeup`. The ratio is a ratio of decibels: with 4, a level 12 dB over the
 * threshold ends 3 dB over it. Letting the sound back up goes through both
 * smoothings, so it takes a little longer than `release` alone.
 *
 * Not in this one: a soft knee, and a level other than the peak of the
 * samples (RMS, for instance).
 *
 * References:
 * - Dimitrios Giannoulis, Michael Massberg, Joshua D. Reiss, "Digital
 *   Dynamic Range Compressor Design: A Tutorial and Analysis", *Journal of
 *   the Audio Engineering Society*, vol. 60, no. 6, pp. 399-408, 2012:
 *   https://www.aes.org/e-lib/browse.cfm?elib=16354
 * - SPTK (Apache License 2.0), `DynamicRangeCompression`, an implementation
 *   that cites the article above: a gain computer in decibels and four peak
 *   detectors, among them the smooth decoupled one used here:
 *   https://github.com/sp-nitech/SPTK/blob/master/src/compression/dynamic_range_compression.cc
 * - Udo Zölzer (ed.), *DAFX: Digital Audio Effects*, 2nd edition, John Wiley
 *   & Sons, 2011, chapter 4, "Nonlinear processing" (dynamic range control:
 *   compressor and expander): https://dafx.de/DAFX_Book_Page_2nd_edition/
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
     * How much what goes past the threshold is turned down, as a ratio of
     * decibels: with 4, a level 12 dB over the threshold ends 3 dB over it.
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

    /** The gain reduction wanted, in decibels, its peaks held by the release */
    var held:Float = 0.0;

    /** The gain reduction applied, in decibels (0 or more): what is held, smoothed by the attack */
    var reduction:Float = 0.0;

    public function process(buffer:AudioFilterBuffer, samples:Int, channels:Int, sampleRate:Float, time:Float) {

        // Decibels from a natural logarithm, and back
        final toDecibels:Float = 20.0 / Math.log(10.0);
        final fromDecibels:Float = Math.log(10.0) / 20.0;

        final threshold:Float = toDecibels * Math.log(Math.max(0.0001, Math.min(this.threshold, 4.0)));
        final slope:Float = 1.0 - 1.0 / Math.max(1.0, this.ratio);
        final makeup:Float = Math.max(0.0, this.makeup);
        // One-pole smoothing coefficients, exp(-1 / (time x sample rate))
        final attack:Float = Math.exp(-1.0 / (Math.max(0.0001, this.attack) * sampleRate));
        final release:Float = Math.exp(-1.0 / (Math.max(0.0001, this.release) * sampleRate));

        var held:Float = this.held;
        var reduction:Float = this.reduction;

        for (sample in 0...samples) {
            // The peak of this sample, all channels together
            var peak:Float = 0.0;
            for (channel in 0...channels) {
                final value:Float = Math.abs(buffer[channel * samples + sample]);
                if (value > peak) peak = value;
            }

            // Static curve, hard knee: what is over the threshold is divided by the ratio, in decibels
            final level:Float = peak > 0.000001 ? toDecibels * Math.log(peak) : -120.0;
            final wanted:Float = level > threshold ? (level - threshold) * slope : 0.0;

            // Smooth decoupled peak detector: the peaks of the reduction are held
            // and let go over the release, then what is held is reached over the
            // attack. (Following the reduction itself would let it fall back
            // between the peaks of a wave, and compress less than the curve says.)
            final released:Float = release * held + (1.0 - release) * wanted;
            held = wanted > released ? wanted : released;
            reduction = attack * reduction + (1.0 - attack) * held;
            // (values too small to matter are not left to become subnormal numbers)
            if (held < 0.000000001) held = 0.0;
            if (reduction < 0.000000001) reduction = 0.0;

            final gain:Float = reduction > 0.0 ? makeup * Math.exp(-reduction * fromDecibels) : makeup;

            for (channel in 0...channels) {
                final index:Int = channel * samples + sample;
                buffer[index] = buffer[index] * gain;
            }
        }

        this.held = held;
        this.reduction = reduction;

    }

}
