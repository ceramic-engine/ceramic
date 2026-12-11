package game;

import ceramic.Color;
import ceramic.Entity;
import ceramic.Level;
import ceramic.LevelEntity;
import ceramic.Spawn;

/**
 * A model of the game created from the `Lamp` entities of a level.
 */
@schema
class Lamp extends Entity implements Spawn {

    @field public var power:Float = 1.0;

    @field public var range:Int = 2;

    @field public var tint:Color = Color.WHITE;

    @field public var label:String = null;

    @field public var neighbours:Array<Lamp> = [];

    @field public var keeper:Keeper = null;

    /** A point of the level, in pixels. */
    @field public var spot:ceramic.Point = null;

    /** A tile of a tileset. */
    @field public var sign:ceramic.SchemaTile = null;

    /** How many neighbours were there when `spawn()` was called: all of them should be. */
    public var neighboursAtSpawn:Int = -1;

    public var keeperNameAtSpawn:String = null;

    public var spawnCalls:Int = 0;

    public function new() {
        super();
    }

    public function spawn():Void {
        spawnCalls++;
        neighboursAtSpawn = neighbours.length;
        keeperNameAtSpawn = keeper != null ? keeper.name : null;
    }

}
