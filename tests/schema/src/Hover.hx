package;

import ceramic.Color;
import ceramic.Component;
import ceramic.Entity;
import ceramic.Visual;
import schema.Channel;

/**
 * A component written by hand, attached to fragment items by the checks.
 */
class Hover extends Entity implements Component {

    @entity var visual:Visual;

    public var scaleOver:Float = 1.0;

    public var tint:Color = Color.WHITE;

    public var channel:Channel = Channel.White;

    public var label:String = null;

    public var bound:Bool = false;

    public function new() {

        super();

    }

    function bindAsComponent():Void {

        bound = true;

    }

}
