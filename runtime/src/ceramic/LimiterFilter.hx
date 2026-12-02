package ceramic;

import ceramic.AudioFilter;
import ceramic.AudioFilterBuffer;
import ceramic.AudioFilterWorklet;

/**
 * A limiter: the sound never goes past a ceiling. Put on the master bus,
 * it keeps the output from clipping when many sounds add up.
 *
 * The volume is taken down at once when a peak goes past the ceiling, on
 * every channel together, then let back up over the release time.
 *
 * ```haxe
 * audio.master.addFilter(new LimiterFilter());
 * ```
 *
 * How it is made: a peak limiter without look-ahead, that is a compressor
 * with an infinite ratio and an instant attack. For each sample, the highest
 * level of all channels tells the gain that keeps it under `ceiling`; a
 * lower gain is applied at once, a higher one is reached over `release`
 * (one-pole smoothing). Nothing goes past the ceiling and nothing is
 * delayed, but a sudden peak is turned down within one sample, which
 * distorts its start a little. Limiters with look-ahead delay the sound by a
 * few milliseconds to turn it down smoothly instead.
 *
 * References:
 * - Udo Zölzer (ed.), *DAFX: Digital Audio Effects*, 2nd edition, John Wiley
 *   & Sons, 2011, chapter 4, "Nonlinear processing" (dynamic range control:
 *   limiter): https://dafx.de/DAFX_Book_Page_2nd_edition/
 *
 * @see AudioFilter
 * @see AudioBus
 */
class LimiterFilter extends AudioFilter {

    public function workletClass() return LimiterFilterWorklet;

}

/**
 * The audio processing worklet of the limiter.
 */
class LimiterFilterWorklet extends AudioFilterWorklet {

    /**
     * The level the sound never goes past.
     * Range: 0.05 to 1. Default: 0.95
     */
    @param var ceiling:Float = 0.95;

    /**
     * How long the volume takes to come back up after a peak, in seconds.
     * Range: 0.005 to 2. Default: 0.15
     */
    @param var release:Float = 0.15;

    /** The gain the limiter applies now: 1 when nothing is limited */
    var gain:Float = 1.0;

    public function process(buffer:AudioFilterBuffer, samples:Int, channels:Int, sampleRate:Float, time:Float) {

        final ceiling:Float = Math.max(0.001, Math.min(this.ceiling, 4.0));
        final release:Float = Math.max(0.001, this.release);
        // How much of the way back to 1 the gain does at each sample
        final recover:Float = 1.0 - Math.exp(-1.0 / (release * sampleRate));
        var gain:Float = this.gain;

        for (sample in 0...samples) {
            // The highest level of this sample on any channel
            var peak:Float = 0.0;
            for (channel in 0...channels) {
                final value:Float = Math.abs(buffer[channel * samples + sample]);
                if (value > peak) peak = value;
            }

            final wanted:Float = peak > ceiling ? ceiling / peak : 1.0;
            if (wanted < gain) {
                gain = wanted;
            }
            else {
                gain += (wanted - gain) * recover;
            }

            if (gain < 1.0) {
                for (channel in 0...channels) {
                    final index:Int = channel * samples + sample;
                    buffer[index] = buffer[index] * gain;
                }
            }
        }

        this.gain = gain;

    }

}
