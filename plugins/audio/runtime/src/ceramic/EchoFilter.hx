package ceramic;

import ceramic.AudioFilter;
import ceramic.AudioFilterBuffer;
import ceramic.AudioFilterWorklet;
import haxe.ds.Vector;

/**
 * An echo: the sound comes back after a delay, each time a little lower.
 *
 * ```haxe
 * var echo = new EchoFilter();
 * echo.time = 0.25;
 * echo.feedback = 0.5;
 * audio.bus('sfx').addFilter(echo);
 * ```
 *
 * How it is made: a delay line per channel with feedback (a feedback comb
 * filter). What comes out of the line after `time` is added to the sound
 * with `mix`, and fed back into the line with `feedback`: each repeat is
 * `feedback` times the one before. A value too small to be heard is set to
 * zero in the line, so that the repeats never end in subnormal numbers
 * (slow on some processors).
 *
 * A change of `time` is a cross-fade of 30 ms from the old read position to
 * the new one, as Smith describes for large delay changes, so it makes no
 * click (tests/audio-filters/effects checks it). It does not glide through
 * the times in between: no change of pitch. A time changed during a
 * cross-fade is taken once it ends.
 *
 * References:
 * - Julius O. Smith III, *Physical Audio Signal Processing*, "Feedback Comb
 *   Filters":
 *   https://ccrma.stanford.edu/~jos/pasp/Feedback_Comb_Filters.html
 * - Julius O. Smith III, *Physical Audio Signal Processing*, "Large Delay
 *   Changes": https://ccrma.stanford.edu/~jos/pasp/Large_Delay_Changes.html
 * - Udo Zölzer (ed.), *DAFX: Digital Audio Effects*, 2nd edition, John Wiley
 *   & Sons, 2011, chapter 2, "Filters and delays" (basic delay structures,
 *   delay-based audio effects: echo):
 *   https://dafx.de/DAFX_Book_Page_2nd_edition/
 *
 * @see AudioFilter
 * @see AudioBus
 */
class EchoFilter extends AudioFilter {

    public function workletClass() return EchoFilterWorklet;

}

/**
 * The audio processing worklet of the echo.
 */
class EchoFilterWorklet extends AudioFilterWorklet {

    /** Under this, a value kept in the delay is set to zero (about -360 dB) */
    static inline final TINY:Float = 0.000000000000000001;

    /** How long a change of `time` takes, in seconds: a cross-fade between the two read positions */
    static inline final FADE_TIME:Float = 0.03;

    /** The longest delay, in seconds */
    static inline final MAX_TIME:Float = 1.5;

    /**
     * Time between two repeats, in seconds.
     * Range: 0.01 to 1.5. Default: 0.3
     */
    @param var time:Float = 0.3;

    /**
     * How much of each repeat is fed back to give the next one: 0 gives
     * one repeat, values close to 1 give repeats that last.
     * Range: 0 to 0.95. Default: 0.4
     */
    @param var feedback:Float = 0.4;

    /**
     * Volume of the repeats, added to the sound.
     * Range: 0 to 1. Default: 0.35
     */
    @param var mix:Float = 0.35;

    // The delay lines of two channels at 48 kHz, one after the other. More
    // channels or a higher sample rate replace the vector in `process`, once.
    var lines:Vector<Float> = zeros(2 * 72000);

    /** How many samples a line holds */
    var lineLength:Int = 72000;

    var lineChannels:Int = 2;

    /** Where the next sample is written in each line */
    var writeIndex:Int = 0;

    /** The delay read now, in samples (-1 before the first block) */
    var currentDelay:Int = -1;

    /** During a fade to `currentDelay`: the delay faded from, and the samples left */
    var fadeFrom:Int = 0;

    var fadeLeft:Int = 0;

    public function process(buffer:AudioFilterBuffer, samples:Int, channels:Int, sampleRate:Float, time:Float) {

        final needed:Int = Std.int(MAX_TIME * sampleRate) + 1;
        if (needed > lineLength || channels > lineChannels) {
            lineLength = needed > lineLength ? needed : lineLength;
            lineChannels = channels > lineChannels ? channels : lineChannels;
            lines = zeros(lineLength * lineChannels);
            writeIndex = 0;
        }

        final length:Int = lineLength;
        var delay:Int = Std.int(Math.max(0.001, Math.min(this.time, MAX_TIME)) * sampleRate);
        if (delay < 1) delay = 1;
        if (delay >= length) delay = length - 1;
        if (currentDelay < 0) currentDelay = delay;
        // A new time is reached by a cross-fade from the old read position to
        // the new one (no jump, so no click)
        var fadeLength:Int = Std.int(FADE_TIME * sampleRate);
        if (fadeLength < 1) fadeLength = 1;
        final startDelay:Int = currentDelay;
        final startFrom:Int = fadeFrom;
        final startLeft:Int = fadeLeft;
        final feedback:Float = Math.max(0.0, Math.min(this.feedback, 0.98));
        final mix:Float = Math.max(0.0, this.mix);
        final start:Int = writeIndex;

        for (channel in 0...channels) {
            final channelOffset:Int = channel * samples;
            final lineOffset:Int = channel * length;
            var write:Int = start;
            // Every channel goes through the same fades: each starts from the
            // state of the block
            var reading:Int = startDelay;
            var from:Int = startFrom;
            var left:Int = startLeft;
            for (sample in 0...samples) {
                if (left == 0 && reading != delay) {
                    // (a time changed during a fade waits for its end)
                    from = reading;
                    reading = delay;
                    left = fadeLength;
                }
                var read:Int = write - reading;
                if (read < 0) read += length;
                final index:Int = channelOffset + sample;
                final input:Float = buffer[index];
                var delayed:Float = lines[lineOffset + read];
                if (left > 0) {
                    var readFrom:Int = write - from;
                    if (readFrom < 0) readFrom += length;
                    final t:Float = left / fadeLength;
                    delayed = delayed * (1.0 - t) + lines[lineOffset + readFrom] * t;
                    left--;
                }
                var kept:Float = input + delayed * feedback;
                // A value too small to be heard is set to zero: the repeats would
                // otherwise end in subnormal numbers, slow on some processors
                if (kept > -TINY && kept < TINY) kept = 0.0;
                lines[lineOffset + write] = kept;
                buffer[index] = input + delayed * mix;
                write++;
                if (write >= length) write = 0;
            }
        }

        writeIndex = (start + samples) % length;

        // (the state every channel ended with)
        var endDelay:Int = startDelay;
        var endFrom:Int = startFrom;
        var endLeft:Int = startLeft;
        for (sample in 0...samples) {
            if (endLeft == 0 && endDelay != delay) {
                endFrom = endDelay;
                endDelay = delay;
                endLeft = fadeLength;
            }
            if (endLeft > 0) endLeft--;
        }
        currentDelay = endDelay;
        fadeFrom = endFrom;
        fadeLeft = endLeft;

    }

    static function zeros(length:Int):Vector<Float> {

        final result = new Vector<Float>(length);
        for (i in 0...length) {
            result[i] = 0.0;
        }
        return result;

    }

}
