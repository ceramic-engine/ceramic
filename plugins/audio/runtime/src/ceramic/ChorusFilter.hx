package ceramic;

import ceramic.AudioFilter;
import ceramic.AudioFilterBuffer;
import ceramic.AudioFilterWorklet;
import haxe.ds.Vector;

/**
 * A chorus: a copy of the sound, a little late and never by the same
 * amount, is added to it. One voice sounds like several.
 *
 * ```haxe
 * var chorus = new ChorusFilter();
 * audio.bus('music').addFilter(chorus);
 * ```
 *
 * How it is made: a delay line per channel, read at a time that moves
 * around `delay` by up to `depth`, following a sine at `rate` (a low
 * frequency oscillator). A read that falls between two samples is
 * interpolated linearly. The copy is added to the sound with `mix`, without
 * feedback. Linear interpolation is a one-zero filter that changes with the
 * fractional delay (Smith): halfway between two samples it removes the
 * highest frequencies, so the highs of the copy vary a little as it moves.
 * Allpass interpolation avoids that, at other costs.
 *
 * References:
 * - Julius O. Smith III, *Physical Audio Signal Processing*, "Chorus
 *   Effect": https://ccrma.stanford.edu/~jos/pasp/Chorus_Effect.html
 * - Julius O. Smith III, *Physical Audio Signal Processing*, "Linear
 *   Interpolation" as fractional delay filtering:
 *   https://ccrma.stanford.edu/~jos/pasp/Fractional_Delay_Filtering_Linear.html
 * - Jon Dattorro, "Effect Design, Part 2: Delay-Line Modulation and Chorus",
 *   *Journal of the Audio Engineering Society*, 1997:
 *   https://ccrma.stanford.edu/~dattorro/EffectDesignPart2.pdf
 * - Udo Zölzer (ed.), *DAFX: Digital Audio Effects*, 2nd edition, John Wiley
 *   & Sons, 2011, chapter 2, "Filters and delays" (delay-based audio
 *   effects: chorus): https://dafx.de/DAFX_Book_Page_2nd_edition/
 *
 * @see AudioFilter
 * @see AudioBus
 */
class ChorusFilter extends AudioFilter {

    public function workletClass() return ChorusFilterWorklet;

}

/**
 * The audio processing worklet of the chorus.
 */
class ChorusFilterWorklet extends AudioFilterWorklet {

    /** The longest delay of the copy, sweep included, in seconds */
    static inline final MAX_TIME:Float = 0.06;

    /**
     * How many times per second the delay of the copy goes back and forth.
     * Range: 0.05 to 10 Hz. Default: 0.8 Hz
     */
    @param var rate:Float = 0.8;

    /**
     * How far the delay of the copy moves, in seconds.
     * Range: 0 to 0.02. Default: 0.003
     */
    @param var depth:Float = 0.003;

    /**
     * The delay of the copy at the middle of its sweep, in seconds.
     * Range: 0.002 to 0.04. Default: 0.015
     */
    @param var delay:Float = 0.015;

    /**
     * Volume of the copy, added to the sound.
     * Range: 0 to 1. Default: 0.5
     */
    @param var mix:Float = 0.5;

    // The delay lines of two channels at 96 kHz, one after the other
    var lines:Vector<Float> = zeros(2 * 5761);

    var lineLength:Int = 5761;

    var lineChannels:Int = 2;

    var writeIndex:Int = 0;

    /** Where the sweep is, from 0 to 1 */
    var phase:Float = 0.0;

    public function process(buffer:AudioFilterBuffer, samples:Int, channels:Int, sampleRate:Float, time:Float) {

        final needed:Int = Std.int(MAX_TIME * sampleRate) + 1;
        if (needed > lineLength || channels > lineChannels) {
            lineLength = needed > lineLength ? needed : lineLength;
            lineChannels = channels > lineChannels ? channels : lineChannels;
            lines = zeros(lineLength * lineChannels);
            writeIndex = 0;
        }

        final length:Int = lineLength;
        final mix:Float = Math.max(0.0, this.mix);
        final depth:Float = Math.max(0.0, Math.min(this.depth, 0.02)) * sampleRate;
        var center:Float = Math.max(0.001, Math.min(this.delay, 0.04)) * sampleRate;
        // The copy is never ahead of the sound
        if (center < depth + 1.0) center = depth + 1.0;
        final step:Float = Math.max(0.01, Math.min(this.rate, 20.0)) / sampleRate;
        final start:Int = writeIndex;
        final startPhase:Float = phase;
        final twoPi:Float = 2.0 * Math.PI;

        for (channel in 0...channels) {
            final channelOffset:Int = channel * samples;
            final lineOffset:Int = channel * length;
            var write:Int = start;
            // A quarter of a turn between channels: the copies do not move together
            var p:Float = startPhase + channel * 0.25;
            p -= Math.ffloor(p);
            for (sample in 0...samples) {
                final index:Int = channelOffset + sample;
                final input:Float = buffer[index];
                lines[lineOffset + write] = input;

                final late:Float = center + depth * Math.sin(twoPi * p);
                var position:Float = write - late;
                if (position < 0.0) position += length;
                final whole:Int = Std.int(position);
                final fraction:Float = position - whole;
                var following:Int = whole + 1;
                if (following >= length) following = 0;
                final a:Float = lines[lineOffset + whole];
                final copy:Float = a + (lines[lineOffset + following] - a) * fraction;

                buffer[index] = input + copy * mix;

                write++;
                if (write >= length) write = 0;
                p += step;
                if (p >= 1.0) p -= 1.0;
            }
        }

        writeIndex = (start + samples) % length;
        var next:Float = startPhase + step * samples;
        next -= Math.ffloor(next);
        phase = next;

    }

    static function zeros(length:Int):Vector<Float> {

        final result = new Vector<Float>(length);
        for (i in 0...length) {
            result[i] = 0.0;
        }
        return result;

    }

}
