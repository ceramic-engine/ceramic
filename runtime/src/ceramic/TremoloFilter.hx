package ceramic;

import ceramic.AudioFilter;
import ceramic.AudioFilterBuffer;
import ceramic.AudioFilterWorklet;

/**
 * A tremolo: the volume goes up and down at a steady rate.
 *
 * ```haxe
 * var tremolo = new TremoloFilter();
 * tremolo.rate = 6;
 * tremolo.depth = 0.8;
 * audio.bus('voices').addFilter(tremolo);
 * ```
 *
 * How it is made: amplitude modulation by a raised cosine at `rate`. The
 * gain goes from 1 down to 1 - `depth` and back, the same on every channel.
 *
 * References:
 * - Udo Zölzer (ed.), *DAFX: Digital Audio Effects*, 2nd edition, John Wiley
 *   & Sons, 2011, chapter 3, "Modulators and demodulators" (amplitude
 *   modulator): https://dafx.de/DAFX_Book_Page_2nd_edition/
 *
 * @see AudioFilter
 * @see AudioBus
 */
class TremoloFilter extends AudioFilter {

    public function workletClass() return TremoloFilterWorklet;

}

/**
 * The audio processing worklet of the tremolo.
 */
class TremoloFilterWorklet extends AudioFilterWorklet {

    /**
     * How many times per second the volume goes down and up again.
     * Range: 0.1 to 20 Hz. Default: 5 Hz
     */
    @param var rate:Float = 5.0;

    /**
     * How far down the volume goes: 0 leaves the sound as it is, 1 takes
     * it down to silence at the lowest point.
     * Range: 0 to 1. Default: 0.5
     */
    @param var depth:Float = 0.5;

    /** Where the wave of the tremolo is, from 0 to 1 */
    var phase:Float = 0.0;

    public function process(buffer:AudioFilterBuffer, samples:Int, channels:Int, sampleRate:Float, time:Float) {

        final depth:Float = Math.max(0.0, Math.min(this.depth, 1.0));
        final rate:Float = Math.max(0.01, Math.min(this.rate, 100.0));
        final step:Float = rate / sampleRate;
        final startPhase:Float = phase;
        final twoPi:Float = 2.0 * Math.PI;

        for (channel in 0...channels) {
            final channelOffset:Int = channel * samples;
            var p:Float = startPhase;
            for (sample in 0...samples) {
                // From 1 down to 1 - depth and back
                final gain:Float = 1.0 - depth * (0.5 - 0.5 * Math.cos(twoPi * p));
                final index:Int = channelOffset + sample;
                buffer[index] = buffer[index] * gain;
                p += step;
                if (p >= 1.0) p -= 1.0;
            }
        }

        var next:Float = startPhase + step * samples;
        next -= Math.ffloor(next);
        phase = next;

    }

}
