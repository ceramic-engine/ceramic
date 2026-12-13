package game;

import ceramic.Spawn;

/**
 * An object that is no entity and no visual, put in a fragment like an
 * entity is put in a level: a type of the schema, with a place of its own.
 */
@schema
class Counter implements Spawn {

    @field public var start:Int = 0;

    @field public var tooltip:Tooltip = null;

    @field public var name:String = null;

    @spawnX public var x:Float = -1;

    @spawnY public var y:Float = -1;

    @spawnWidth public var width:Int = -1;

    public var spawnCalls:Int = 0;

    public var nameGivenToConstructor:String = null;

    public function new(name:String) {
        this.name = name;
        nameGivenToConstructor = name;
    }

    public function spawn():Void {
        spawnCalls++;
    }

}
