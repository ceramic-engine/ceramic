package ceramic;

/**
 * Defines an object of a fragment: what to create, and what to give it.
 *
 * An item is written the way an entity of a level is: an `id`, a `name`,
 * a `type`, the values of its `fields`, the `components` it attaches. Its type is
 * the path of a class: a visual of Ceramic, or a class of the project (a
 * type of the schema, see `Schema`), visual or not.
 *
 * @see Fragment
 * @see FragmentData
 * @see Schema
 */
typedef FragmentItem = {

    /**
     * The path of the class of the object to create.
     * Examples: "ceramic.Quad", "ceramic.Text", "ceramic.Fragment", "game.Lamp"
     *
     * A class of Ceramic extends `ceramic.Entity` and has a constructor
     * without argument. A class of the project that is a type of the
     * schema (marked `@schema`, or generated from a schema file) can be
     * anything: the arguments of its constructor are taken from the
     * fields they are named after.
     */
    var type:String;

    /**
     * The identifier of the item, unique in its fragment. It is what
     * the rest of the file designates the item by: the `parent` of
     * another item, a timeline track, a field that holds this object.
     *
     * The editor writes an identifier that is unique in the whole
     * project and never changes, so that renaming the item breaks
     * nothing (see `Schema.spawned()`). A fragment written by hand or
     * built in code can use any text.
     */
    var id:String;

    /**
     * The name given to the item, unique in its fragment: the one it is
     * found by from code, with `fragment.get('title')`. Optional: an item
     * without a name is found by its id.
     */
    @:optional var name:String;

    /**
     * Optional id of another item of the same fragment. When both items
     * are visuals, this one is displayed inside the other one
     * (it becomes one of its children) instead of the fragment itself.
     * Items can be listed in any order.
     */
    @:optional var parent:String;

    /**
     * Components to attach to this entity after creation.
     * Keys are component names, values describe the component to create:
     * `{ "type": "game.Hover", "fields": { ... } }` (see `Schema.createComponents()`).
     * Components are processed after all other properties are set.
     */
    var components:Dynamic<Dynamic>;

    /**
     * The values to give the fields of the object once it is created, by
     * name. `width` and `height` are always given last.
     *
     * A field that holds another object of the fragment is written as the
     * id of its item, or its name (a list of them, as a list of ids): every item is
     * created before any is filled, so two items can point to each other.
     * It works for a field marked `@field` of a class of the project, and
     * for the fields of its components.
     *
     * For an item of class `ceramic.Fragment`, `fragmentData` is either
     * the data of the fragment or the id of another fragment.
     */
    var fields:Dynamic<Dynamic>;

    /**
     * Where an object that is not a visual is placed, in pixels: a visual
     * has its place in its fields. Given to the object through `Spawn`
     * (`@spawnX`, `@spawnY`, `@spawnWidth`, `@spawnHeight`).
     */
    @:optional var x:Float;

    @:optional var y:Float;

    @:optional var width:Float;

    @:optional var height:Float;

    /**
     * Optional arbitrary data attached to this item.
     * Copied to the entity's data property if available.
     * Useful for storing custom metadata or configuration.
     */
    @:optional var data:Dynamic<Dynamic>;

}

