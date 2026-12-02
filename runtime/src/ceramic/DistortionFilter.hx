package ceramic;

import ceramic.AudioFilter;
import ceramic.AudioFilterBuffer;
import ceramic.AudioFilterWorklet;
import haxe.ds.Vector;

/**
 * A distortion: the sound is pushed into a soft clipper, which adds
 * harmonics and flattens its peaks. A radio, a broken speaker, a robot.
 *
 * ```haxe
 * var distortion = new DistortionFilter();
 * distortion.drive = 8;
 * audio.bus('voices').addFilter(distortion);
 * ```
 *
 * How it is made: static waveshaping. The sound multiplied by `drive` goes
 * through the curve x / (1 + |x|), a soft clipper: close to the input when
 * it is low, never past 1, without the corner of a hard clipper. The result
 * is mixed with the dry sound by `mix`.
 *
 * The curve is antialiased at the first order: each output sample is the
 * mean of the curve between two input samples, (F(x[n]) - F(x[n-1])) /
 * (x[n] - x[n-1]) with F an antiderivative of the curve, and the curve at
 * their middle when the two are too close for the division. F is
 * |x| - ln(1 + |x|), worked out for this curve (its derivative is the
 * curve). What folds back past half the sample rate is much lower: about
 * 12 dB less for a sine of 7 kHz pushed with a drive of 20 at 48 kHz
 * (measured by tests/audio-filters/effects).
 *
 * The price: the distorted sound is half a sample late (the dry one is not,
 * which only shows in the highest frequencies with a `mix` between 0 and 1),
 * and its highs are lowered as by a mean of two samples, -2 dB at 10 kHz at
 * 48 kHz (measured too). Adding oversampling would reduce both, it is not
 * done here.
 *
 * References:
 * - Udo Zölzer (ed.), *DAFX: Digital Audio Effects*, 2nd edition, John Wiley
 *   & Sons, 2011, chapter 4, "Nonlinear processing" (musical distortion and
 *   saturation effects): https://dafx.de/DAFX_Book_Page_2nd_edition/
 * - Julian D. Parker, Vadim Zavalishin, Efflam Le Bivic, "Reducing the
 *   Aliasing of Nonlinear Waveshaping Using Continuous-Time Convolution",
 *   DAFx-16, Brno, 2016:
 *   https://dafx.de/paper-archive/details/vem_XXF5qBbfiWOH2RVVAA
 * - Jatin Chowdhury, notebook on antiderivative antialiasing (the first
 *   order formula, and the curve at the middle when two samples are too
 *   close): https://ccrma.stanford.edu/~jatin/Notebooks/adaa.html
 *
 * @see AudioFilter
 * @see AudioBus
 */
class DistortionFilter extends AudioFilter {

    public function workletClass() return DistortionFilterWorklet;

}

/**
 * The audio processing worklet of the distortion.
 */
class DistortionFilterWorklet extends AudioFilterWorklet {

    /**
     * How hard the sound is pushed into the clipper: 1 barely changes it.
     * Range: 1 to 50. Default: 4
     */
    @param var drive:Float = 4.0;

    /**
     * How much of the distorted sound is heard: 0 is the sound as it was,
     * 1 only the distorted one.
     * Range: 0 to 1. Default: 1
     */
    @param var mix:Float = 1.0;

    /**
     * Volume of the distorted sound, which the clipper keeps under 1.
     * Range: 0 to 2. Default: 0.7
     */
    @param var level:Float = 0.7;

    /**
     * Under this difference between two samples pushed into the curve, the
     * antialiased form is replaced by the curve at their middle (the
     * division would lose its precision)
     */
    static inline final TOLERANCE:Float = 0.00001;

    /** For each channel, the last sample pushed into the curve (8 channels without replacing the vector) */
    var previous:Vector<Float> = zeros(8);

    var previousChannels:Int = 8;

    public function process(buffer:AudioFilterBuffer, samples:Int, channels:Int, sampleRate:Float, time:Float) {

        final drive:Float = Math.max(1.0, Math.min(this.drive, 100.0));
        final mix:Float = Math.max(0.0, Math.min(this.mix, 1.0));
        final wet:Float = mix * Math.max(0.0, this.level);
        final dry:Float = 1.0 - mix;

        if (channels > previousChannels) {
            previous = zeros(channels);
            previousChannels = channels;
        }

        for (channel in 0...channels) {
            final channelOffset:Int = channel * samples;
            var last:Float = previous[channel];
            for (sample in 0...samples) {
                final index:Int = channelOffset + sample;
                final input:Float = buffer[index];
                final pushed:Float = input * drive;
                // The soft clipper x / (1 + |x|), antialiased (first order): the
                // difference of its antiderivative over the difference of its input,
                // which is the mean of the curve between the two samples
                final difference:Float = pushed - last;
                var shaped:Float;
                if (difference > TOLERANCE || difference < -TOLERANCE) {
                    shaped = (antiderivative(pushed) - antiderivative(last)) / difference;
                }
                else {
                    final middle:Float = (pushed + last) * 0.5;
                    shaped = middle / (1.0 + Math.abs(middle));
                }
                last = pushed;
                buffer[index] = input * dry + shaped * wet;
            }
            previous[channel] = last;
        }

    }

    /** An antiderivative of x / (1 + |x|): |x| - ln(1 + |x|) */
    static inline function antiderivative(x:Float):Float {

        final magnitude:Float = Math.abs(x);
        return magnitude - Math.log(1.0 + magnitude);

    }

    static function zeros(length:Int):Vector<Float> {

        final result = new Vector<Float>(length);
        for (i in 0...length) {
            result[i] = 0.0;
        }
        return result;

    }

}
