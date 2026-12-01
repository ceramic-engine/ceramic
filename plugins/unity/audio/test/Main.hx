package;

import ceramic.HighPassFilterWorklet;
import ceramic.LowPassFilterWorklet;

// What the unity build of ceramic generates with the worklets of an app
// (see tools/src/tools/AudioWorkletsExtract.hx): a worklet class is known
// by its number.
@:keep
class AudioWorkletFactory {

    public static function create(typeId: Int, filterId: Int, bus: Int): Null<ceramic.AudioFilterWorklet> {
        return switch typeId {
            case 0: new LowPassFilterWorklet(filterId, bus);
            case 1: new HighPassFilterWorklet(filterId, bus);
            case 2: new ToneFilterWorklet(filterId, bus);
            case _: null;
        }
    }

}
