package ceramic;

import ceramic.AudioFilter;
import ceramic.AudioFilterBuffer;
import ceramic.AudioFilterWorklet;
import haxe.ds.Vector;

/**
 * A limiter: the sound never goes past a ceiling. Put on the master bus,
 * it keeps the output from clipping when many sounds add up.
 *
 * The volume is taken down a few milliseconds before a peak that would go
 * past the ceiling (`lookahead`, by which the sound is delayed), on every
 * channel together, then let back up over the release time.
 *
 * ```haxe
 * audio.master.addFilter(new LimiterFilter());
 * ```
 *
 * How it is made: a look-ahead peak limiter, as Geraint Luff designs it.
 * The gain each sample needs to stay under `ceiling` (all channels together)
 * goes through a sliding minimum over the look-ahead window, then a release
 * (down at once, back up over `release`), then a moving average over the
 * same window; the sound is delayed to meet it. The gain goes down smoothly,
 * before the peak, and since the average only covers gains at or under the
 * one the peak needs, nothing goes past the ceiling (tests/audio-filters/
 * effects checks both).
 *
 * The sound is delayed by `lookahead` (less one sample). With `lookahead` at
 * 0 there is no delay, and a sudden peak is turned down within one sample,
 * which distorts its start a little. Changing `lookahead` while a sound plays
 * makes it jump. Peaks between two samples (inter-sample peaks) are not
 * handled; the article handles them with oversampling.
 *
 * References:
 * - Geraint Luff, "Designing a straightforward limiter", Signalsmith Audio,
 *   2022: https://signalsmith-audio.co.uk/writing/2022/limiter/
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

    /** The longest look-ahead, in seconds */
    static inline final MAX_LOOKAHEAD:Float = 0.02;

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

    /**
     * How long before a peak the volume starts going down, in seconds: the
     * sound is delayed by as much. 0 turns a peak down within one sample,
     * which distorts its start a little.
     * Range: 0 to 0.02. Default: 0.005
     */
    @param var lookahead:Float = 0.005;

    /** Samples of look-ahead (the window of the minimum and of the average, and the delay) */
    var window:Int = -1;

    /** The sound of each channel, delayed: `capacity` samples per channel */
    var lines:Vector<Float> = zeros(2 * 1921);

    var capacity:Int = 1921;

    var lineChannels:Int = 2;

    var write:Int = 0;

    /** Sliding minimum of the gains wanted: a queue of values that only grow, with when each came */
    var minValues:Vector<Float> = zeros(1921);

    var minTimes:Vector<Float> = zeros(1921);

    var minHead:Int = 0;

    var minCount:Int = 0;

    /** Samples seen, modulo `TIME_MODULO` */
    var now:Float = 0.0;

    static inline final TIME_MODULO:Float = 1073741824.0;

    /** The gain after the release, before the average */
    var released:Float = 1.0;

    /** The last `window` released gains, and their sum */
    var averaged:Vector<Float> = zeros(1921);

    var averagedSum:Float = 0.0;

    var averagedAt:Int = 0;

    /** Without look-ahead: the gain applied now */
    var gain:Float = 1.0;

    public function process(buffer:AudioFilterBuffer, samples:Int, channels:Int, sampleRate:Float, time:Float) {

        final ceiling:Float = Math.max(0.001, Math.min(this.ceiling, 4.0));
        final release:Float = Math.max(0.001, this.release);
        // How much of the way back to 1 the gain does at each sample
        final recover:Float = 1.0 - Math.exp(-1.0 / (release * sampleRate));

        var wantedWindow:Int = Std.int(Math.max(0.0, Math.min(this.lookahead, MAX_LOOKAHEAD)) * sampleRate);

        if (wantedWindow <= 1) {
            if (window != 0) {
                window = 0;
                gain = 1.0;
            }
            processWithoutLookahead(buffer, samples, channels, ceiling, recover);
            return;
        }

        if (wantedWindow + 1 > capacity || channels > lineChannels) {
            // (once, for a high sample rate or many channels)
            capacity = wantedWindow + 1 > capacity ? wantedWindow + 1 : capacity;
            lineChannels = channels > lineChannels ? channels : lineChannels;
            lines = zeros(capacity * lineChannels);
            minValues = zeros(capacity);
            minTimes = zeros(capacity);
            averaged = zeros(capacity);
            window = -1;
        }

        if (wantedWindow != window) {
            // A new length: the gain starts again from 1 (the sound already
            // delayed is kept, read from its new delay)
            window = wantedWindow;
            minHead = 0;
            minCount = 0;
            released = 1.0;
            for (i in 0...window) averaged[i] = 1.0;
            averagedSum = window;
            averagedAt = 0;
        }
        else {
            // The running sum is made again at each block: no drift
            var sum:Float = 0.0;
            for (i in 0...window) sum += averaged[i];
            averagedSum = sum;
        }

        final length:Int = capacity;
        final delay:Int = window - 1;

        for (sample in 0...samples) {
            // The highest level of this sample on any channel, and the gain it wants
            var peak:Float = 0.0;
            for (channel in 0...channels) {
                final value:Float = Math.abs(buffer[channel * samples + sample]);
                if (value > peak) peak = value;
            }
            final wanted:Float = peak > ceiling ? ceiling / peak : 1.0;

            // Sliding minimum over the window: what is not lower than the new
            // value can never be the minimum again
            while (minCount > 0 && minValues[(minHead + minCount - 1) % length] >= wanted) {
                minCount--;
            }
            final last:Int = (minHead + minCount) % length;
            minValues[last] = wanted;
            minTimes[last] = now;
            minCount++;
            var age:Float = now - minTimes[minHead];
            if (age < 0.0) age += TIME_MODULO;
            if (age >= window) {
                minHead = (minHead + 1) % length;
                minCount--;
            }
            final lowest:Float = minValues[minHead];
            now += 1.0;
            if (now >= TIME_MODULO) now -= TIME_MODULO;

            // Release: down at once, back up over the release time
            released += (lowest - released) * recover;
            if (released > lowest) released = lowest;

            // Moving average over the window: every value it covers is under
            // the gain the coming peak wants, so the average is too
            averagedSum += released - averaged[averagedAt];
            averaged[averagedAt] = released;
            averagedAt++;
            if (averagedAt >= window) averagedAt = 0;
            var applied:Float = averagedSum / window;
            if (applied > 1.0) applied = 1.0;

            // The sound, delayed by the window less one sample
            var read:Int = write - delay;
            if (read < 0) read += length;
            for (channel in 0...channels) {
                final index:Int = channel * samples + sample;
                final lineOffset:Int = channel * length;
                lines[lineOffset + write] = buffer[index];
                buffer[index] = lines[lineOffset + read] * applied;
            }
            write++;
            if (write >= length) write = 0;
        }

    }

    function processWithoutLookahead(buffer:AudioFilterBuffer, samples:Int, channels:Int, ceiling:Float, recover:Float):Void {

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

    static function zeros(length:Int):Vector<Float> {

        final result = new Vector<Float>(length);
        for (i in 0...length) {
            result[i] = 0.0;
        }
        return result;

    }

}
