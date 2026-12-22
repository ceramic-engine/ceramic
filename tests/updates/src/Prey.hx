package;

import ceramic.Sprite;

/** A sprite that can destroy another when it is updated. */
class Prey extends Sprite<String> {

    public var target:Prey = null;

    /** Updates received once destroyed. */
    public var late:Int = 0;

    public var updates:Int = 0;

    override function update(delta:Float):Void {

        updates++;
        if (destroyed) late++;
        else super.update(delta);
        if (target != null) target.destroy();
        target = null;

    }

}
