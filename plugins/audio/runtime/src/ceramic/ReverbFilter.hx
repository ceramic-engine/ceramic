package ceramic;

import ceramic.AudioFilter;
import ceramic.AudioFilterBuffer;
import ceramic.AudioFilterWorklet;
import haxe.ds.Vector;

/**
 * A reverb: the sound is given a space, a room, a cave, a hall.
 *
 * ```haxe
 * var reverb = new ReverbFilter();
 * reverb.roomSize = 0.8;
 * reverb.mix = 0.3;
 * audio.bus('ambience').addFilter(reverb);
 * ```
 *
 * The first two channels get the reverb: a sound with more channels keeps
 * the others as they are.
 *
 * How it is made: Freeverb, the public domain reverb of Jezar at Dreampoint
 * (2000), which its readme calls an implementation of the standard
 * Schroeder/Moorer reverb model. The channels, summed and multiplied by
 * 0.015, feed for each output channel eight lowpass-feedback comb filters in
 * parallel, then four allpass filters in series (feedback of 0.5). The
 * delays have the lengths of the original at 44.1 kHz (combs of 1116 to
 * 1617 samples, allpasses of 556 to 225), the second channel 23 samples
 * longer, scaled to the sample rate. `roomSize` gives the feedback of the
 * combs (0.7 + 0.28 x roomSize), `damping` their lowpass (0.4 x damping),
 * and the wet sound is `mix` x 3: the constants of the original.
 *
 * Differences with the original: no width setting (each channel keeps its
 * own reverb, as with the default width of 1), no freeze mode, the dry sound
 * is left as it is, and above 96 kHz the delays are shortened to fit their
 * room. A value too small to be heard is set to zero in the delays, as the
 * original does in its combs and allpasses with its `undenormalise` macro:
 * the tail would otherwise end in subnormal numbers, slow on some
 * processors.
 *
 * References:
 * - Julius O. Smith III, *Physical Audio Signal Processing*, "Freeverb":
 *   https://ccrma.stanford.edu/~jos/pasp/Freeverb.html
 * - The original source (public domain), as kept in this repository:
 *   https://github.com/sinshu/freeverb (see `Components/tuning.h`)
 * - Manfred R. Schroeder, "Natural Sounding Artificial Reverberation",
 *   *Journal of the Audio Engineering Society*, vol. 10, no. 3, 1962:
 *   https://aes.org/publications/elibrary-page/?id=849
 *
 * @see AudioFilter
 * @see AudioBus
 */
class ReverbFilter extends AudioFilter {

    public function workletClass() return ReverbFilterWorklet;

}

/**
 * The audio processing worklet of the reverb: for each channel, eight
 * delays that feed themselves side by side, then four that smear what
 * they give (the design known as Freeverb).
 */
class ReverbFilterWorklet extends AudioFilterWorklet {

    /** Under this, a value kept in a delay is set to zero (about -360 dB) */
    static inline final TINY:Float = 0.000000000000000001;

    static inline final COMBS:Int = 8;

    static inline final ALLPASSES:Int = 4;

    /** Room for one delay of each kind, in samples: the longest ones at 96 kHz */
    static inline final COMB_ROOM:Int = 3600;

    static inline final ALLPASS_ROOM:Int = 1280;

    /** Room for one channel */
    static inline final CHANNEL_ROOM:Int = 8 * 3600 + 4 * 1280;

    /**
     * How large the space is: the larger, the longer the sound lasts.
     * Range: 0 to 1. Default: 0.5
     */
    @param var roomSize:Float = 0.5;

    /**
     * How fast the highs fade in the space: 0 is a bright space, 1 a dull one.
     * Range: 0 to 1. Default: 0.5
     */
    @param var damping:Float = 0.5;

    /**
     * Volume of the reverb, added to the sound.
     * Range: 0 to 1. Default: 0.3
     */
    @param var mix:Float = 0.3;

    // The delays of two channels, one channel after the other: its eight
    // combs, then its four allpasses
    var lines:Vector<Float> = zeros(2 * (8 * 3600 + 4 * 1280));

    // For each of the 2 * 12 delays: its length in samples, and where it is
    var lengths:Vector<Float> = zeros(24);

    var indexes:Vector<Float> = zeros(24);

    // What each comb keeps of its last output, to fade the highs
    var stores:Vector<Float> = zeros(16);

    var lastSampleRate:Float = -1.0;

    public function process(buffer:AudioFilterBuffer, samples:Int, channels:Int, sampleRate:Float, time:Float) {

        if (sampleRate != lastSampleRate) {
            lastSampleRate = sampleRate;
            setLengths(sampleRate);
        }

        final feedback:Float = Math.max(0.0, Math.min(this.roomSize, 1.0)) * 0.28 + 0.7;
        final damp:Float = Math.max(0.0, Math.min(this.damping, 1.0)) * 0.4;
        final keep:Float = 1.0 - damp;
        final wet:Float = Math.max(0.0, this.mix) * 3.0;
        final used:Int = channels > 2 ? 2 : channels;

        for (sample in 0...samples) {
            // What goes into the space: every channel that has it, together
            var input:Float = 0.0;
            for (channel in 0...used) {
                input += buffer[channel * samples + sample];
            }
            input *= 0.015;

            for (channel in 0...used) {
                final base:Int = channel * CHANNEL_ROOM;
                final first:Int = channel * 12;
                var out:Float = 0.0;

                for (k in 0...COMBS) {
                    final d:Int = first + k;
                    final at:Int = base + k * COMB_ROOM;
                    var position:Int = Std.int(indexes[d]);
                    final output:Float = lines[at + position];
                    var store:Float = output * keep + stores[channel * 8 + k] * damp;
                    // A value too small to be heard is set to zero: the tail would
                    // otherwise end in subnormal numbers, slow on some processors
                    // (the original has its `undenormalise` macro for this)
                    if (store > -TINY && store < TINY) store = 0.0;
                    stores[channel * 8 + k] = store;
                    lines[at + position] = input + store * feedback;
                    position++;
                    if (position >= Std.int(lengths[d])) position = 0;
                    indexes[d] = position;
                    out += output;
                }

                for (k in 0...ALLPASSES) {
                    final d:Int = first + COMBS + k;
                    final at:Int = base + COMBS * COMB_ROOM + k * ALLPASS_ROOM;
                    var position:Int = Std.int(indexes[d]);
                    final delayed:Float = lines[at + position];
                    var kept:Float = out + delayed * 0.5;
                    if (kept > -TINY && kept < TINY) kept = 0.0;
                    lines[at + position] = kept;
                    out = delayed - out;
                    position++;
                    if (position >= Std.int(lengths[d])) position = 0;
                    indexes[d] = position;
                }

                final index:Int = channel * samples + sample;
                buffer[index] = buffer[index] + out * wet;
            }
        }

    }

    /**
     * The lengths of the delays for a sample rate: those of the original
     * design at 44.1 kHz, the second channel a little longer than the first
     * so that the two do not sound the same.
     */
    function setLengths(sampleRate:Float):Void {

        var scale:Float = sampleRate / 44100.0;
        // What the room of a delay allows
        if (scale > 2.18) scale = 2.18;

        for (channel in 0...2) {
            final spread:Int = channel * 23;
            final first:Int = channel * 12;
            setLength(first, 1116 + spread, scale, COMB_ROOM);
            setLength(first + 1, 1188 + spread, scale, COMB_ROOM);
            setLength(first + 2, 1277 + spread, scale, COMB_ROOM);
            setLength(first + 3, 1356 + spread, scale, COMB_ROOM);
            setLength(first + 4, 1422 + spread, scale, COMB_ROOM);
            setLength(first + 5, 1491 + spread, scale, COMB_ROOM);
            setLength(first + 6, 1557 + spread, scale, COMB_ROOM);
            setLength(first + 7, 1617 + spread, scale, COMB_ROOM);
            setLength(first + 8, 556 + spread, scale, ALLPASS_ROOM);
            setLength(first + 9, 441 + spread, scale, ALLPASS_ROOM);
            setLength(first + 10, 341 + spread, scale, ALLPASS_ROOM);
            setLength(first + 11, 225 + spread, scale, ALLPASS_ROOM);
        }

        // What the delays held was for other lengths
        for (i in 0...lines.length) {
            lines[i] = 0.0;
        }
        for (i in 0...stores.length) {
            stores[i] = 0.0;
        }

    }

    function setLength(delay:Int, length:Int, scale:Float, room:Int):Void {

        var scaled:Int = Std.int(length * scale);
        if (scaled < 1) scaled = 1;
        if (scaled > room) scaled = room;
        lengths[delay] = scaled;
        indexes[delay] = 0.0;

    }

    static function zeros(length:Int):Vector<Float> {

        final result = new Vector<Float>(length);
        for (i in 0...length) {
            result[i] = 0.0;
        }
        return result;

    }

}
