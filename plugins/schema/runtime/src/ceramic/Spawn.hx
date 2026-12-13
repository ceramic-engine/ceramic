package ceramic;

/**
 * Implemented by a class whose objects are created from a file: the
 * entities of a level (see `Level.spawnEntities()`), the items of a
 * fragment.
 *
 * ```haxe
 * @schema
 * class Platform extends Quad implements Spawn {
 *
 *     @field public var speed:Float = 1.0;
 *
 *     @spawnX var startX:Float;
 *
 *     function spawn() {
 *         // Called once: every field is filled, references included
 *     }
 * }
 * ```
 *
 * `spawn()` is called once the object and every object created with it
 * are filled: their fields, their references to each other, their
 * components, and what tells where they come from.
 *
 * A field of the class marked with one of these gets a value of its own,
 * wherever the object comes from: `@spawnId` (the id of the entity or of
 * the item), `@spawnName` (the name it was given, if any), `@spawnX`, `@spawnY`, `@spawnWidth`, `@spawnHeight` (where it
 * is placed, in pixels), `@spawnRestored`.
 *
 * The interface adds `spawnRestored` to the class: whether the object
 * came back from a save instead of being created (see
 * `Levels.spawnRestore`). It is false outside of a level.
 *
 * In a level (plugin `levels`), the interface also adds `spawnEntity`, the
 * entity the object was created from, and `spawnLevel`, the level it is
 * in. Both are null for an object created from something else. The marks
 * `@spawnEntity`, `@spawnLevel`, `@spawnCol` and `@spawnRow` (position in
 * the grid of its layer) give them to fields of the class. A field marked
 * `@spawnEntity`, `@spawnLevel` or `@spawnRestored` replaces the one the
 * interface would add.
 *
 * In a fragment, `@spawnFragment` gives the fragment that created the
 * object.
 *
 * An object that came back from a save keeps its fields marked
 * `@serialize`: the save holds them, and the level does not write them
 * again. Its other fields are given by the level as for a new object. A
 * field says otherwise with `@field({ restore: 'level' })` (always the
 * value of the level) or `@field({ restore: 'save' })` (never written
 * again). `spawn()` is where the rest is decided, one object at a time:
 * `spawnRestored` tells the case, and `spawnEntity` still has every value
 * of the level.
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
    @:noCompletion function _spawnContext(context:SpawnContext):Void;

}
