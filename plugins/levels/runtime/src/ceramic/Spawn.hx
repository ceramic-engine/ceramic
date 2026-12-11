package ceramic;

/**
 * Implemented by a class whose objects are created from the entities of a
 * level (see `Level.spawnEntities()`).
 *
 * ```haxe
 * @schema
 * class Platform extends Quad implements Spawn {
 *
 *     @field public var speed:Float = 1.0;
 *
 *     @spawnCol var col:Int;
 *
 *     function spawn() {
 *         // Called once: every field is filled, references included
 *     }
 * }
 * ```
 *
 * The interface adds three fields to the class: `spawnEntity`, the entity
 * the object was created from, `spawnLevel`, the level it is in, and
 * `spawnRestored`, whether the object came back from a save instead of
 * being created (see `Levels.spawnRestore`).
 *
 * An object that came back from a save keeps its fields marked
 * `@serialize`: the save holds them, and the level does not write them
 * again. Its other fields are given by the level as for a new object. A
 * field says otherwise with `@field({ restore: 'level' })` (always the
 * value of the level) or `@field({ restore: 'save' })` (never written
 * again). `spawn()` is where the rest is decided, one object at a time:
 * `spawnRestored` tells the case, and `spawnEntity` still has every value
 * of the level.
 *
 * A field of the class marked with one of these gets a value of its own:
 * `@spawnEntity`, `@spawnLevel`, `@spawnRestored`, `@spawnX`, `@spawnY` (position in the
 * level, in pixels), `@spawnCol`, `@spawnRow` (position in the grid of its
 * layer), `@spawnWidth`, `@spawnHeight`. A field marked `@spawnEntity`,
 * `@spawnLevel` or `@spawnRestored` replaces the one the interface would add.
 */
#if !macro
@:autoBuild(ceramic.macros.SpawnMacro.build())
#end
@:keep
@:keepSub
interface Spawn {

    /**
     * Called once the object and every object created with it are filled:
     * their fields, their references to each other, and what tells where
     * they come from.
     */
    function spawn():Void;

    /**
     * Gives the object what tells where it comes from. Written by `SpawnMacro`.
     */
    @:noCompletion function _spawnContext(entity:LevelEntity, level:Level, restored:Bool):Void;

}
