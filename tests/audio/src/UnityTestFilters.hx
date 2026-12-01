package;

#if unity

import ceramic.AudioFilter;
import ceramic.AudioFilterBuffer;
import ceramic.AudioFilterWorklet;

/**
 * Replaces what goes through it with a tone of a fixed level, whatever it
 * receives: what leaves a bus with this filter only depends on what comes
 * after the filter.
 */
class ToneFilter extends AudioFilter {

    public function workletClass() return ToneFilterWorklet;

}

class ToneFilterWorklet extends AudioFilterWorklet {

    @param var level:Float = 0.25;

    var phase:Float = 0.0;

    public function process(buffer:AudioFilterBuffer, samples:Int, channels:Int, sampleRate:Float, time:Float) {

        final level:Float = this.level;
        final step:Float = 2.0 * Math.PI * 1000.0 / sampleRate;
        final start:Float = phase;

        for (channel in 0...channels) {
            final offset = channel * samples;
            var p = start;
            for (sample in 0...samples) {
                buffer[offset + sample] = level * Math.sin(p);
                p += step;
            }
        }

        phase = start + step * samples;
        if (phase > 2.0 * Math.PI * 1000.0) phase -= 2.0 * Math.PI * 1000.0;

    }

}

#end
