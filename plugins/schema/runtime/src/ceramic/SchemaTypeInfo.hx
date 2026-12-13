package ceramic;

/**
 * A type of the schema as the app knows it when it runs: its class, its
 * fields and what places its objects in a level. Made when the project is
 * compiled, the same way for a class written by hand and for a class
 * generated from a schema file.
 */
@:keep
class SchemaTypeInfo {

    /** The name of the type in data files: the path of its class (`game.Lamp`). */
    public var name(default, null):String;

    /** The class an object of the type is. */
    public var typeClass(default, null):Class<Dynamic>;

    /** Its fields, in declaration order, those of a parent class first. */
    public var fields(default, null):ReadOnlyArray<SchemaField>;

    /**
     * The fields whose value the constructor takes, in the order of its
     * arguments. Empty for a constructor without argument.
     */
    public var constructorArguments(default, null):ReadOnlyArray<String>;

    /** What places an object of the type in a level, or null when the type says nothing of it. */
    public var editor(default, null):SchemaEditorInfo;

    /** Whether an object of the type is a `Component`. */
    public var isComponent(default, null):Bool;

    /**
     * The fields the class gets from a class of Ceramic it extends (a
     * visual: `alpha`, `color`...) that it shows as its own where it is
     * placed in a level: `@schema({ expose: ['alpha'] })`. The others are
     * there too, and are only given a value entity by entity.
     */
    public var exposed(default, null):ReadOnlyArray<String>;

    var fieldsByName:Map<String,SchemaField> = new Map();

    public function new(name:String, typeClass:Class<Dynamic>, fields:Array<SchemaField>, ?constructorArguments:Array<String>, ?editor:SchemaEditorInfo, isComponent:Bool = false, ?exposed:Array<String>) {

        this.name = name;
        this.typeClass = typeClass;
        this.fields = fields != null ? fields : [];
        this.constructorArguments = constructorArguments != null ? constructorArguments : [];
        this.editor = editor;
        this.isComponent = isComponent;
        this.exposed = exposed != null ? exposed : [];
        for (field in this.fields) fieldsByName.set(field.name, field);

    }

    /** The field of that name, or null. */
    public function field(name:String):SchemaField {

        return fieldsByName.get(name);

    }

}
