package game;

import ceramic.Level;
import ceramic.LevelEntity;
import ceramic.Quad;
import ceramic.Spawn;

/**
 * A visual created from the `Marker` entities of a level, with fields of
 * its own for where it comes from.
 */
@schema({ expose: ['alpha'] })
class Marker extends Quad implements Spawn {

    @field public var speed:Float = 1.0;

    /** A table: values by key, written as an object in the level. */
    @field public var scores:Map<String,Int> = null;

    @field public var switches:ceramic.IntBoolMap = null;

    @spawnEntity var source:LevelEntity;

    @spawnId public var cameFrom:String = null;

    @spawnName public var named:String = null;

    @spawnFragment public var fragment:ceramic.Fragment = null;

    @spawnCol public var col:Int = -1;

    @spawnRow public var row:Int = -1;

    @spawnX public var levelX:Float = -1;

    @spawnWidth public var entityWidth:Int = -1;

    public var spawned:Bool = false;

    /** Whether the component its entity attaches was there when `spawn()` was called. */
    public var componentAtSpawn:Bool = false;

    public function spawn():Void {
        spawned = true;
        componentAtSpawn = hasComponent('bob');
    }

    public function sourceId():String {
        return source != null ? source.id : null;
    }

}
