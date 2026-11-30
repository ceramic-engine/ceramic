package;

import ceramic.AudioFilter;
import ceramic.AudioFilterBuffer;
import ceramic.AudioFilterWorklet;

/**
 * Test filter that leaves the audio untouched and tells the test what its
 * worklet sees: every `process` call reports the worklet instance, its
 * bus, its call count and its parameter values to `TestNative`, through a
 * plain C++ function that takes no lock and allocates nothing. The same
 * worklet source runs through hxcpp or as transpiled C++.
 *
 * `a`, `b` and `c` are only written in batches that keep `c == a + b`, so
 * a block that sees anything else has read half of a batch. `single` is
 * written one value at a time and is never 0 once the test has set it.
 */
class ProbeFilter extends AudioFilter {

    public function workletClass() return ProbeFilterWorklet;

}

class ProbeFilterWorklet extends AudioFilterWorklet {

    @param var a:Float = 0.0;

    @param var b:Float = 0.0;

    @param var c:Float = 0.0;

    @param var single:Float = 0.0;

    var calls:Int = 0;

    var instance:Int = 0;

    public function process(buffer:AudioFilterBuffer, samples:Int, channels:Int, sampleRate:Float, time:Float) {

        calls++;
        var id:Int = filterId;
        var busIndex:Int = bus;
        var va:Float = a;
        var vb:Float = b;
        var vc:Float = c;
        var vs:Float = single;
        untyped __cpp__("void audio_filters_test_report(int, int, int*, int, double, double, double, double)");
        untyped __cpp__("audio_filters_test_report({0}, {1}, &{2}, {3}, {4}, {5}, {6}, {7})", id, busIndex, instance, calls, va, vb, vc, vs);

    }

}

/**
 * Test filter that replaces the audio of its bus with a constant value per
 * block. The value depends on `level` (set from the main thread) and on
 * the number of `process` calls, so reading the output back tells both
 * that the parameter arrived and that the call counter is moving.
 */
class SignatureFilter extends AudioFilter {

    public function workletClass() return SignatureFilterWorklet;

}

class SignatureFilterWorklet extends AudioFilterWorklet {

    @param var level:Float = 0.0;

    var calls:Int = 0;

    public function process(buffer:AudioFilterBuffer, samples:Int, channels:Int, sampleRate:Float, time:Float) {

        calls++;
        var step:Int = calls % 8;
        var value:Float = level * (step + 1) / 8.0;
        var total:Int = samples * channels;
        for (i in 0...total) {
            buffer[i] = value;
        }

    }

}
