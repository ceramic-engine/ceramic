package game;

import ceramic.Spawn;
import tracker.Model;

/**
 * A model of the game created from the `Chest` entities of a level, and
 * saved: its fields marked `@serialize` come back from a save, and the
 * level leaves them as the save gave them.
 */
@schema
class Chest extends Model implements Spawn {

    /** In the save: what the game made of it comes back, the level does not write it again. */
    @field @serialize public var gold:Int = 0;

    /** What the game changes while it runs. */
    @serialize public var opened:Bool = false;

    /** Not in the save: the level gives it again. */
    @field public var label:String = '';

    /** In the save, and yet always the one of the level. */
    @field({ restore: 'level' }) @serialize public var price:Int = 0;

    /** Not in the save, and yet left alone when the object comes back from one. */
    @field({ restore: 'save' }) public var note:String = '';

    /** Whether the object knew it came back from a save when `spawn()` was called. */
    public var restoredAtSpawn:Bool = false;

    public var spawnCalls:Int = 0;

    public function spawn():Void {

        spawnCalls++;
        restoredAtSpawn = spawnRestored;

    }

}
