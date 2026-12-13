package game;

import ceramic.Component;
import ceramic.Entity;
import ceramic.Visual;

/** A component whose field points to another item of the fragment. */
@schema
class Follow extends Entity implements Component {

    @entity var owner:Visual;

    @field public var target:Visual = null;

    @field public var distance:Float = 8;

    public var targetWhenBound:Visual = null;

    public function new() {
        super();
    }

    function bindAsComponent():Void {
        targetWhenBound = target;
    }

}
