package ceramic;

import ceramic.AudioFilter;
import ceramic.AudioFilterBuffer;
import ceramic.AudioFilterWorklet;
import haxe.ds.Vector;

/**
 * A three band equalizer: the lows, the mids and the highs of a bus each
 * get their own volume.
 *
 * ```haxe
 * var equalizer = new EqualizerFilter();
 * equalizer.low = 1.5;
 * equalizer.high = 0.6;
 * audio.bus('music').addFilter(equalizer);
 * ```
 *
 * How it is made: three biquad filters in series (direct form I), a low
 * shelf at `lowFrequency`, a peak at the geometric mean of the two
 * frequencies (Q of 0.6) and a high shelf at `highFrequency`, with the
 * coefficients of the Audio EQ Cookbook (shelves with a slope S of 1, which
 * the cookbook gives as the steepest that keeps the gain monotonic). The
 * three overlap: it is not a crossover, and the volume of a band is fully
 * reached only away from the frequencies that bound it.
 *
 * References:
 * - Robert Bristow-Johnson, *Audio EQ Cookbook*, adapted as a W3C Working
 *   Group Note (Raymond Toy, editor, 2021):
 *   https://www.w3.org/TR/audio-eq-cookbook/
 * - Udo Zölzer (ed.), *DAFX: Digital Audio Effects*, 2nd edition, John Wiley
 *   & Sons, 2011, chapter 2, "Filters and delays" (equalizers: shelving and
 *   peak filters): https://dafx.de/DAFX_Book_Page_2nd_edition/
 *
 * @see AudioFilter
 * @see AudioBus
 */
class EqualizerFilter extends AudioFilter {

    public function workletClass() return EqualizerFilterWorklet;

}

/**
 * The audio processing worklet of the equalizer: a low shelf, a peak and
 * a high shelf, one after the other.
 */
class EqualizerFilterWorklet extends AudioFilterWorklet {

    /**
     * Volume of what is under `lowFrequency`.
     * Range: 0.05 to 4. Default: 1
     */
    @param var low:Float = 1.0;

    /**
     * Volume of what is between the two frequencies.
     * Range: 0.05 to 4. Default: 1
     */
    @param var mid:Float = 1.0;

    /**
     * Volume of what is above `highFrequency`.
     * Range: 0.05 to 4. Default: 1
     */
    @param var high:Float = 1.0;

    /**
     * Where the lows end, in Hz.
     * Range: 40 to 1000. Default: 250
     */
    @param var lowFrequency:Float = 250.0;

    /**
     * Where the highs start, in Hz.
     * Range: 1000 to 16000. Default: 4000
     */
    @param var highFrequency:Float = 4000.0;

    // For each of the three bands: b0, b1, b2, a1, a2
    var coefficients:Vector<Float> = zeros(15);

    // For each channel (8 at most without replacing the vector) and each
    // band: the two last inputs and the two last outputs
    var state:Vector<Float> = zeros(8 * 12);

    var stateChannels:Int = 8;

    var lastLow:Float = -1.0;

    var lastMid:Float = -1.0;

    var lastHigh:Float = -1.0;

    var lastLowFrequency:Float = -1.0;

    var lastHighFrequency:Float = -1.0;

    var lastSampleRate:Float = -1.0;

    public function process(buffer:AudioFilterBuffer, samples:Int, channels:Int, sampleRate:Float, time:Float) {

        final low:Float = Math.max(0.01, Math.min(this.low, 16.0));
        final mid:Float = Math.max(0.01, Math.min(this.mid, 16.0));
        final high:Float = Math.max(0.01, Math.min(this.high, 16.0));
        final lowFrequency:Float = Math.max(10.0, Math.min(this.lowFrequency, sampleRate * 0.2));
        final highFrequency:Float = Math.max(lowFrequency * 1.5, Math.min(this.highFrequency, sampleRate * 0.45));

        if (low != lastLow || mid != lastMid || high != lastHigh || lowFrequency != lastLowFrequency || highFrequency != lastHighFrequency || sampleRate != lastSampleRate) {
            lastLow = low;
            lastMid = mid;
            lastHigh = high;
            lastLowFrequency = lowFrequency;
            lastHighFrequency = highFrequency;
            lastSampleRate = sampleRate;
            shelf(0, lowFrequency, low, sampleRate, true);
            peak(5, Math.sqrt(lowFrequency * highFrequency), mid, sampleRate);
            shelf(10, highFrequency, high, sampleRate, false);
        }

        if (channels > stateChannels) {
            stateChannels = channels;
            state = zeros(channels * 12);
        }

        for (band in 0...3) {
            final c:Int = band * 5;
            final b0:Float = coefficients[c];
            final b1:Float = coefficients[c + 1];
            final b2:Float = coefficients[c + 2];
            final a1:Float = coefficients[c + 3];
            final a2:Float = coefficients[c + 4];

            for (channel in 0...channels) {
                final channelOffset:Int = channel * samples;
                final s:Int = channel * 12 + band * 4;
                var x1:Float = state[s];
                var x2:Float = state[s + 1];
                var y1:Float = state[s + 2];
                var y2:Float = state[s + 3];

                for (sample in 0...samples) {
                    final index:Int = channelOffset + sample;
                    final input:Float = buffer[index];
                    final output:Float = b0 * input + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
                    x2 = x1;
                    x1 = input;
                    y2 = y1;
                    y1 = output;
                    buffer[index] = output;
                }

                state[s] = x1;
                state[s + 1] = x2;
                state[s + 2] = y1;
                state[s + 3] = y2;
            }
        }

    }

    /**
     * A shelf: what is under (or above) a frequency gets a volume, the
     * rest is left as it is.
     */
    function shelf(at:Int, frequency:Float, volume:Float, sampleRate:Float, lowShelf:Bool):Void {

        // A volume of 2 on a shelf is a factor of the square root of 2 on each side of it
        final a:Float = Math.sqrt(volume);
        final omega:Float = 2.0 * Math.PI * frequency / sampleRate;
        final sin:Float = Math.sin(omega);
        final cos:Float = Math.cos(omega);
        // A slope of 1: the steepest one that does not overshoot
        final alpha:Float = sin / 2.0 * Math.sqrt(2.0);
        final beta:Float = 2.0 * Math.sqrt(a) * alpha;

        var b0:Float;
        var b1:Float;
        var b2:Float;
        var a0:Float;
        var a1:Float;
        var a2:Float;

        if (lowShelf) {
            b0 = a * ((a + 1.0) - (a - 1.0) * cos + beta);
            b1 = 2.0 * a * ((a - 1.0) - (a + 1.0) * cos);
            b2 = a * ((a + 1.0) - (a - 1.0) * cos - beta);
            a0 = (a + 1.0) + (a - 1.0) * cos + beta;
            a1 = -2.0 * ((a - 1.0) + (a + 1.0) * cos);
            a2 = (a + 1.0) + (a - 1.0) * cos - beta;
        }
        else {
            b0 = a * ((a + 1.0) + (a - 1.0) * cos + beta);
            b1 = -2.0 * a * ((a - 1.0) + (a + 1.0) * cos);
            b2 = a * ((a + 1.0) + (a - 1.0) * cos - beta);
            a0 = (a + 1.0) - (a - 1.0) * cos + beta;
            a1 = 2.0 * ((a - 1.0) - (a + 1.0) * cos);
            a2 = (a + 1.0) - (a - 1.0) * cos - beta;
        }

        coefficients[at] = b0 / a0;
        coefficients[at + 1] = b1 / a0;
        coefficients[at + 2] = b2 / a0;
        coefficients[at + 3] = a1 / a0;
        coefficients[at + 4] = a2 / a0;

    }

    /**
     * A peak: what is around a frequency gets a volume.
     */
    function peak(at:Int, frequency:Float, volume:Float, sampleRate:Float):Void {

        final a:Float = Math.sqrt(volume);
        final omega:Float = 2.0 * Math.PI * frequency / sampleRate;
        final sin:Float = Math.sin(omega);
        final cos:Float = Math.cos(omega);
        // Wide enough to cover what is between the two shelves
        final alpha:Float = sin / (2.0 * 0.6);

        final a0:Float = 1.0 + alpha / a;

        coefficients[at] = (1.0 + alpha * a) / a0;
        coefficients[at + 1] = (-2.0 * cos) / a0;
        coefficients[at + 2] = (1.0 - alpha * a) / a0;
        coefficients[at + 3] = (-2.0 * cos) / a0;
        coefficients[at + 4] = (1.0 - alpha / a) / a0;

    }

    static function zeros(length:Int):Vector<Float> {

        final result = new Vector<Float>(length);
        for (i in 0...length) {
            result[i] = 0.0;
        }
        return result;

    }

}
