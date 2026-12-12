package game;

import ceramic.Component;
import ceramic.Entity;

/**
 * A component of the game an entity of a level attaches to its object:
 * it is given its fields by the entity, and knows the object it is on.
 */
@schema
class Bob extends Entity implements Component {

    @entity var marker:Marker;

    @field public var height:Float = 1.0;

    /** An object of another entity of the level: the entity names it by its id. */
    @field public var keeper:Null<Keeper> = null;

    @field public var lamps:Array<Lamp> = [];

    /** The speed of the object it is on, as it was when the component was attached. */
    public var speedWhenAttached:Float = -1;

    public function new() {
        super();
    }

    function bindAsComponent():Void {

        speedWhenAttached = marker.speed;

    }

}
