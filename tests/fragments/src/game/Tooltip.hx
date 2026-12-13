package game;

import ceramic.Fragment;
import ceramic.Quad;
import ceramic.Spawn;
import ceramic.Visual;

/**
 * A visual of the project put in a fragment: a type of the schema, whose
 * fields point to other items of the fragment.
 */
@schema
class Tooltip extends Quad implements Spawn {

    /** Another item of the fragment: any visual. */
    @field public var pointsAt:Visual = null;

    /** A list of items, of one class. */
    @field public var targets:Array<Quad> = [];

    @field public var label:String = null;

    @spawnId public var cameFrom:String = null;

    @spawnName public var named:String = null;

    @spawnFragment public var fragment:Fragment = null;

    @spawnX public var placedX:Float = -1;

    public var spawnCalls:Int = 0;

    public var anchorAtSpawn:Visual = null;

    public var followAtSpawn:Bool = false;

    public function new() {
        super();
    }

    public function spawn():Void {
        spawnCalls++;
        anchorAtSpawn = pointsAt;
        followAtSpawn = hasComponent('follow');
    }

}
