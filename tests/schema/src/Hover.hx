package;

import ceramic.Color;
import ceramic.Component;
import ceramic.Entity;
import ceramic.Visual;
import schema.Channel;

/**
 * A component written by hand, attached to fragment items by the checks:
 * a type of the schema, like any component a file describes.
 */
@schema
class Hover extends Entity implements Component {

    @entity var visual:Visual;

    @field public var scaleOver:Float = 1.0;

    @field public var tint:Color = Color.WHITE;

    @field public var channel:Channel = Channel.White;

    @field public var label:String = null;

    public var bound:Bool = false;

    public function new() {

        super();

    }

    function bindAsComponent():Void {

        bound = true;

    }

}
