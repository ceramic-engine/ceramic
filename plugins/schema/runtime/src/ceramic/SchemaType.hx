package ceramic;

/**
 * A class or an enum of the project marked `@schema`, told by the name of
 * its type: `SchemaType<"Door">` is the class marked `@schema` whose type
 * is named `Door`, wherever it is.
 *
 * The classes generated from the schema files use it for a field that
 * points to a type written by hand: who generates them does not compile
 * the project, and does not know where its classes are. The compiler does,
 * and puts the class in the place of this type. A name no class has is an
 * error when the project is compiled.
 */
#if !macro
@:genericBuild(ceramic.macros.SchemaMacro.buildType())
#end
class SchemaType<Const> {}
