package ceramic;

import ceramic.AudioFilter;
import ceramic.AudioFilterBuffer;
import ceramic.AudioFilterWorklet;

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
 * Limit: there is no oversampling and no antialiasing. With a strong drive,
 * the harmonics the curve adds above half the sample rate fold back as
 * inharmonic ones (aliasing). Known remedies are oversampling, or applying
 * the waveshaper in continuous time as Parker, Zavalishin and Le Bivic
 * describe.
 *
 * References:
 * - Udo Zölzer (ed.), *DAFX: Digital Audio Effects*, 2nd edition, John Wiley
 *   & Sons, 2011, chapter 4, "Nonlinear processing" (musical distortion and
 *   saturation effects): https://dafx.de/DAFX_Book_Page_2nd_edition/
 * - Julian D. Parker, Vadim Zavalishin, Efflam Le Bivic, "Reducing the
 *   Aliasing of Nonlinear Waveshaping Using Continuous-Time Convolution",
 *   DAFx-16, Brno, 2016:
 *   https://dafx.de/paper-archive/details/vem_XXF5qBbfiWOH2RVVAA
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

    public function process(buffer:AudioFilterBuffer, samples:Int, channels:Int, sampleRate:Float, time:Float) {

        final drive:Float = Math.max(1.0, Math.min(this.drive, 100.0));
        final mix:Float = Math.max(0.0, Math.min(this.mix, 1.0));
        final wet:Float = mix * Math.max(0.0, this.level);
        final dry:Float = 1.0 - mix;
        final count:Int = samples * channels;

        for (index in 0...count) {
            final input:Float = buffer[index];
            final pushed:Float = input * drive;
            // A soft clipper: close to the input when it is low, never past 1
            final shaped:Float = pushed / (1.0 + Math.abs(pushed));
            buffer[index] = input * dry + shaped * wet;
        }

    }

}
