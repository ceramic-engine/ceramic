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
        final feedback:Float = Math.max(0.0, Math.min(this.feedback, 0.98));
        final mix:Float = Math.max(0.0, this.mix);
        final start:Int = writeIndex;

        for (channel in 0...channels) {
            final channelOffset:Int = channel * samples;
            final lineOffset:Int = channel * length;
            var write:Int = start;
            for (sample in 0...samples) {
                var read:Int = write - delay;
                if (read < 0) read += length;
                final index:Int = channelOffset + sample;
                final input:Float = buffer[index];
                final delayed:Float = lines[lineOffset + read];
                lines[lineOffset + write] = input + delayed * feedback;
                buffer[index] = input + delayed * mix;
                write++;
                if (write >= length) write = 0;
            }
        }

        writeIndex = (start + samples) % length;

    }

    static function zeros(length:Int):Vector<Float> {

        final result = new Vector<Float>(length);
        for (i in 0...length) {
            result[i] = 0.0;
        }
        return result;

    }

}
